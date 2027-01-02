package com.nihaisha.nihaisha_app

import com.google.ai.edge.litertlm.BenchmarkInfo
import com.google.ai.edge.litertlm.Contents
import com.google.ai.edge.litertlm.Conversation
import com.google.ai.edge.litertlm.ConversationConfig
import com.google.ai.edge.litertlm.ExperimentalApi
import com.google.ai.edge.litertlm.ExperimentalFlags
import com.google.ai.edge.litertlm.ResponseFormat
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Compile-only LiteRT-LM 0.20.1 API contract used by the Native prefix/clone
 * path: fixed-preface prefill (`prefillPrefaceOnInit`), `Conversation.clone()`,
 * per-request structured send and benchmark read.
 *
 * The AAR ships Java 21 bytecode (class-file 65) while the JVM test worker runs
 * Java 17, so this unreferenced helper object only checks signatures at compile
 * time and is never loaded by the JUnit runtime.
 */
@Suppress("unused")
@OptIn(ExperimentalApi::class)
private object LiteRtBenchmarkApiCompileContract {
    fun enableSwitch(): Boolean {
        ExperimentalFlags.enableBenchmark = true
        return ExperimentalFlags.enableBenchmark
    }

    fun readBenchmark(conversation: Conversation): BenchmarkInfo =
        conversation.getBenchmarkInfo()

    fun fields(info: BenchmarkInfo): List<Double> = listOf(
        info.initTimeInSecond,
        info.timeToFirstTokenInSecond,
        info.lastPrefillTokenCount.toDouble(),
        info.lastDecodeTokenCount.toDouble(),
        info.lastPrefillTokensPerSecond,
        info.lastDecodeTokensPerSecond,
    )

    fun prefaceConfig(systemInstruction: String): ConversationConfig =
        ConversationConfig(
            systemInstruction = Contents.of(systemInstruction),
            prefillPrefaceOnInit = true,
            enableResponseFormat = true
        )

    fun cloneConversation(conversation: Conversation): Conversation =
        conversation.clone()

    /** 0.20.1 exposes cancellation only; no finish/stop reason is returned. */
    fun cancelGeneration(conversation: Conversation) {
        conversation.cancelProcess()
    }

    fun renderPreface(conversation: Conversation): String =
        conversation.renderPrefaceIntoString()

    fun sendStructured(
        conversation: Conversation,
        text: String,
        maxOutputToken: Int,
        schema: Map<String, Any?>
    ): String = conversation.sendMessage(
        text,
        maxOutputToken = maxOutputToken,
        responseFormat = ResponseFormat.json(schema)
    ).toString()
}

class LocalAiBenchmarkPolicyTest {
    @Test
    fun benchmarkSwitchIsOffByDefault() {
        assertFalse(
            LocalAiBenchmarkPolicy.shouldEnable(debuggableBuild = true, requested = false)
        )
    }

    @Test
    fun benchmarkSwitchIsNeverEnabledForNonDebuggableBuilds() {
        assertFalse(
            LocalAiBenchmarkPolicy.shouldEnable(debuggableBuild = false, requested = true)
        )
        assertFalse(
            LocalAiBenchmarkPolicy.shouldEnable(debuggableBuild = false, requested = false)
        )
    }

    @Test
    fun benchmarkSwitchRequiresExplicitRequestOnADebuggableBuild() {
        assertTrue(
            LocalAiBenchmarkPolicy.shouldEnable(debuggableBuild = true, requested = true)
        )
    }

    @Test
    fun benchmarkLogFormattingKeepsStageIdentityAndNumbersOnly() {
        val rendered = LocalAiBenchmarkPolicy.formatEvent(
            "native_send",
            listOf(
                "requestId" to "0123456789abcdef0123456789abcdef",
                "durationMs" to 1234,
                "attachment" to false,
                "missingOptional" to null
            )
        )
        assertEquals(
            "native_send requestId=0123456789abcdef0123456789abcdef " +
                "durationMs=1234 attachment=false",
            rendered
        )
        assertFalse(rendered.contains("missingOptional"))
    }

    @Test
    fun benchmarkTimingBreakdownMatchesTheR18CompleteTurn() {
        // r18 request 8257067f: prefill 1723 @ 68.62 tps, decode 271 @ 9.37 tps,
        // sendMs 54125. prefill + decode + unaccounted = sendMs within 90 ms.
        val breakdown = LocalAiBenchmarkTimingPolicy.breakdown(
            prefillTokens = 1723,
            prefillTokensPerSecond = 68.61991442051163,
            decodeTokens = 271,
            decodeTokensPerSecond = 9.368878180100257,
            maxOutputToken = 1024,
            sendMs = 54125
        )

        assertEquals(25109L, breakdown.prefillPhaseMs)
        assertEquals(28926L, breakdown.decodePhaseMs)
        assertEquals(90L, breakdown.sendUnaccountedMs)
        assertFalse(breakdown.decodeAtCap)
    }

    @Test
    fun benchmarkTimingBreakdownFlagsTheR18CapRunAndPreservesUnaccountedGap() {
        // r18 request 9ec2e9c3: prefill 1720 @ 69.63 tps, decode 1441 @ 10.20 tps
        // and the runtime started the send 65 ms outside the reported phases.
        val breakdown = LocalAiBenchmarkTimingPolicy.breakdown(
            prefillTokens = 1720,
            prefillTokensPerSecond = 69.62894259935366,
            decodeTokens = 1441,
            decodeTokensPerSecond = 10.199120351671109,
            maxOutputToken = 1024,
            sendMs = 166054
        )

        assertEquals(24702L, breakdown.prefillPhaseMs)
        assertEquals(141287L, breakdown.decodePhaseMs)
        assertEquals(65L, breakdown.sendUnaccountedMs)
        assertTrue(breakdown.decodeAtCap)
    }

    @Test
    fun benchmarkTimingBreakdownLeavesUnknownRatesUnresolved() {
        val zero = LocalAiBenchmarkTimingPolicy.breakdown(
            prefillTokens = 0,
            prefillTokensPerSecond = 0.0,
            decodeTokens = 0,
            decodeTokensPerSecond = 0.0,
            maxOutputToken = 1024,
            sendMs = 5000
        )
        val invalid = LocalAiBenchmarkTimingPolicy.breakdown(
            prefillTokens = 100,
            prefillTokensPerSecond = Double.NaN,
            decodeTokens = 10,
            decodeTokensPerSecond = Double.POSITIVE_INFINITY,
            maxOutputToken = 1024,
            sendMs = 5000
        )

        assertNull(zero.prefillPhaseMs)
        assertNull(zero.decodePhaseMs)
        assertNull(zero.sendUnaccountedMs)
        assertFalse(zero.decodeAtCap)
        assertNull(invalid.prefillPhaseMs)
        assertNull(invalid.decodePhaseMs)
        assertNull(invalid.sendUnaccountedMs)
        assertFalse(invalid.decodeAtCap)
    }

    @Test
    fun unknownFinishReasonIsExplicitAndNeverInvented() {
        assertEquals("UNKNOWN", LOCAL_AI_UNKNOWN_FINISH_REASON)
        assertEquals(
            "reasoning_actual requestId=req finishReason=UNKNOWN",
            LocalAiBenchmarkPolicy.formatEvent(
                "reasoning_actual",
                listOf(
                    "requestId" to "req",
                    "prefillPhaseMs" to null,
                    "finishReason" to LOCAL_AI_UNKNOWN_FINISH_REASON
                )
            )
        )
    }

    @Test
    fun generationBoundaryReportsCapAndNeverInventsFinishReason() {
        // r25 request 1efe5939 decoded exactly 1024 of 1024 output tokens.
        val atCap = LocalAiBenchmarkTimingPolicy.generationBoundary(
            decodeTokens = 1024,
            maxOutputToken = 1024
        )
        assertTrue(atCap.decodeAtCap)
        assertEquals(1024, atCap.decodeTokens)
        assertEquals(1024, atCap.maxOutputTokens)
        assertEquals(LOCAL_AI_UNKNOWN_FINISH_REASON, atCap.finishReason)
        assertEquals(
            mapOf<String, Any>(
                "decode_tokens" to 1024,
                "max_output_tokens" to 1024,
                "decode_at_cap" to true,
                "finish_reason" to "UNKNOWN"
            ),
            atCap.toChannelFields()
        )

        val belowCap = LocalAiBenchmarkTimingPolicy.generationBoundary(
            decodeTokens = 474,
            maxOutputToken = 1024
        )
        assertFalse(belowCap.decodeAtCap)
        assertEquals(LOCAL_AI_UNKNOWN_FINISH_REASON, belowCap.finishReason)

        // Missing/zero cap must never report decodeAtCap.
        assertFalse(LocalAiBenchmarkTimingPolicy.decodeAtCap(decodeTokens = 0, maxOutputToken = 0))
        assertFalse(LocalAiBenchmarkTimingPolicy.decodeAtCap(decodeTokens = 1024, maxOutputToken = 0))
        assertTrue(
            LocalAiBenchmarkTimingPolicy.decodeAtCap(
                decodeTokens = 1536,
                maxOutputToken = 1536
            )
        )
    }

    @Test
    fun sanitizesFreeTextFallbackReasonsIntoOneLogField() {
        assertEquals("none", LocalAiBenchmarkPolicy.sanitizeFieldValue(null))
        assertEquals("none", LocalAiBenchmarkPolicy.sanitizeFieldValue("   "))
        assertEquals(
            "GPU_初始化失败：OpenCL_不可用",
            LocalAiBenchmarkPolicy.sanitizeFieldValue("  GPU 初始化失败：OpenCL 不可用  ")
        )
    }

    @Test
    fun reasoningActualCarriesBackendAndRequestSourceObservability() {
        // r19 `reasoning_actual` logged only the active backend. r20 GPU/CPU
        // acceptance also needs the persisted preference, fallback state and
        // which source conversation (preface/clean) actually served the turn.
        val rendered = LocalAiBenchmarkPolicy.formatEvent(
            "reasoning_actual",
            listOf(
                "requestId" to "req",
                "backend" to "cpu",
                "preferredBackend" to "gpu",
                "fallbackReason" to LocalAiBenchmarkPolicy.sanitizeFieldValue(
                    "GPU 初始化失败：OpenCL 不可用"
                ),
                "requestSource" to "preface",
                "requestClone" to false,
                "finishReason" to LOCAL_AI_UNKNOWN_FINISH_REASON
            )
        )
        assertEquals(
            "reasoning_actual requestId=req backend=cpu preferredBackend=gpu " +
                "fallbackReason=GPU_初始化失败：OpenCL_不可用 requestSource=preface " +
                "requestClone=false finishReason=UNKNOWN",
            rendered
        )
    }
}
