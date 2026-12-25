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
