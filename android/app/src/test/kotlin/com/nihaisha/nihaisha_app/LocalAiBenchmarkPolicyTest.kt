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
}
