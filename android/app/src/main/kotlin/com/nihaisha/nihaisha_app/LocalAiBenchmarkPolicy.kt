package com.nihaisha.nihaisha_app

import android.util.Log

/**
 * Controls the Debug/local-only LiteRT-LM benchmark measurement switch.
 *
 * LiteRT-LM's ExperimentalFlags.enableBenchmark is a process-global flag read
 * when an Engine is created, so MainActivity sets it before any
 * Engine.initialize(); otherwise Conversation.getBenchmarkInfo() throws
 * "Benchmark is not enabled". The Gradle property `localAiBenchmark` defaults
 * to false and the build rejects CI / Release combinations; at runtime
 * [shouldEnable] additionally requires a debuggable build, so a Release APK can
 * never turn the switch on.
 *
 * MainActivity stays the sole owner of LiteRT-LM imports (native access gate
 * audit); this file only holds the pure decision, event formatting and the
 * logging gate.
 *
 * Enabling only collects BenchmarkInfo (init time, TTFT, prefill/decode token
 * counts and throughput). Model, prompt, schema, evidence gate, retry and
 * authorization semantics are unchanged. The flag is process-global: a
 * Local EmbeddingEngine has no benchmark getter and its embedding API
 * semantics are unchanged, though a LiteRT-LM engine created in the same
 * process after the flag is set may also record internal timings.
 */
internal object LocalAiBenchmarkPolicy {
    const val LOG_TAG = "LocalAiBenchmark"
    const val RESOURCE_NAME = "local_ai_benchmark_enabled"

    fun shouldEnable(debuggableBuild: Boolean, requested: Boolean): Boolean =
        debuggableBuild && requested

    /** Renders stage name plus numeric/identity fields only; never user content. */
    fun formatEvent(event: String, fields: List<Pair<String, Any?>>): String =
        buildString {
            append(event)
            for ((key, value) in fields) {
                if (value == null) continue
                append(' ')
                append(key)
                append('=')
                append(value)
            }
        }

    /**
     * Keeps a free-form diagnostic (for example a GPU fallback reason with
     * Chinese text and spaces) parseable as a single `key=value` log token.
     */
    fun sanitizeFieldValue(value: String?): String {
        val normalized = value?.trim().orEmpty()
        if (normalized.isEmpty()) return "none"
        return normalized.replace(Regex("\\s+"), "_")
    }
}

/**
 * LiteRT-LM 0.20.1 exposes no finish/stop reason through `BenchmarkInfo` or
 * `Message` (verified by API inspection: only init time, TTFT, prefill/decode
 * token counts and throughput are available). `Conversation.cancelProcess()`
 * exists only to abort an in-flight generation and surfaces no reason either;
 * there is no stop-sequence or finished-state API. Never fabricate one.
 */
internal const val LOCAL_AI_UNKNOWN_FINISH_REASON = "UNKNOWN"

/**
 * Native-reported generation boundary for one structured reply.
 *
 * `decodeTokens`/`maxOutputTokens` are the exact BenchmarkInfo values already
 * used by the reasoning_actual log. `decodeAtCap` is derived from them and is
 * the only reliable evidence that decoding stopped at the configured output
 * cap. `finishReason` is always [LOCAL_AI_UNKNOWN_FINISH_REASON] because
 * LiteRT-LM 0.20.1 exposes no finish/stop reason; it is never guessed from the
 * reply shape.
 */
internal data class LocalAiGenerationBoundary(
    val decodeTokens: Int,
    val maxOutputTokens: Int,
    val decodeAtCap: Boolean,
    val finishReason: String = LOCAL_AI_UNKNOWN_FINISH_REASON
) {
    /** Channel fields sent back to Dart for parse-failure classification. */
    fun toChannelFields(): Map<String, Any> = mapOf(
        "decode_tokens" to decodeTokens,
        "max_output_tokens" to maxOutputTokens,
        "decode_at_cap" to decodeAtCap,
        "finish_reason" to finishReason
    )
}

/**
 * Derived wall-time decomposition of one `Conversation.sendMessage` call.
 *
 * `BenchmarkInfo` reports per-request prefill/decode token counts and their
 * throughput. On Find N2 r18 (`0.20.1` + preface clone), `prefillTokens /
 * prefillTps + decodeTokens / decodeTps` matched the measured `native_send`
 * wall time within 19-90 ms on all five samples, while the runtime's
 * `timeToFirstTokenInSecond` stayed at the preface-prefill value
 * (12.4-13.1 s) and did not track the request prefill (~22.7-25.6 s). Logging
 * the derived phases alongside the raw runtime TTFT makes the real composition
 * measurable without trusting a clone-inherited field.
 */
internal data class LocalAiBenchmarkTimingBreakdown(
    val prefillPhaseMs: Long?,
    val decodePhaseMs: Long?,
    val sendUnaccountedMs: Long?,
    val decodeAtCap: Boolean
)

internal object LocalAiBenchmarkTimingPolicy {
    fun breakdown(
        prefillTokens: Int,
        prefillTokensPerSecond: Double,
        decodeTokens: Int,
        decodeTokensPerSecond: Double,
        maxOutputToken: Int,
        sendMs: Long
    ): LocalAiBenchmarkTimingBreakdown {
        val prefillMs = phaseMs(prefillTokens, prefillTokensPerSecond)
        val decodeMs = phaseMs(decodeTokens, decodeTokensPerSecond)
        val unaccountedMs =
            if (prefillMs != null && decodeMs != null) sendMs - prefillMs - decodeMs else null
        return LocalAiBenchmarkTimingBreakdown(
            prefillPhaseMs = prefillMs,
            decodePhaseMs = decodeMs,
            sendUnaccountedMs = unaccountedMs,
            decodeAtCap = decodeAtCap(decodeTokens, maxOutputToken)
        )
    }

    fun decodeAtCap(decodeTokens: Int, maxOutputToken: Int): Boolean =
        maxOutputToken > 0 && decodeTokens >= maxOutputToken

    fun generationBoundary(
        decodeTokens: Int,
        maxOutputToken: Int
    ): LocalAiGenerationBoundary = LocalAiGenerationBoundary(
        decodeTokens = decodeTokens,
        maxOutputTokens = maxOutputToken,
        decodeAtCap = decodeAtCap(decodeTokens, maxOutputToken)
    )

    private fun phaseMs(tokens: Int, tokensPerSecond: Double): Long? {
        if (tokens <= 0) return null
        if (!tokensPerSecond.isFinite() || tokensPerSecond <= 0.0) return null
        return Math.round(tokens / tokensPerSecond * 1000.0)
    }
}

/** Process-global runtime switch and bounded benchmark-only logger. */
internal object LocalAiBenchmarkRuntime {
    @Volatile
    var enabled: Boolean = false
        private set

    /** Called by MainActivity only after ExperimentalFlags.enableBenchmark is set. */
    fun markEnabled() {
        enabled = true
    }

    /**
     * Emits one benchmark-only event. Only stage names, request IDs, elapsed
     * milliseconds and token counts are allowed; never user text or replies.
     */
    fun log(event: String, vararg fields: Pair<String, Any?>) {
        if (!enabled) return
        Log.i(
            LocalAiBenchmarkPolicy.LOG_TAG,
            LocalAiBenchmarkPolicy.formatEvent(event, fields.toList())
        )
    }

    fun elapsedMs(startedNanos: Long): Long = (System.nanoTime() - startedNanos) / 1_000_000L
}
