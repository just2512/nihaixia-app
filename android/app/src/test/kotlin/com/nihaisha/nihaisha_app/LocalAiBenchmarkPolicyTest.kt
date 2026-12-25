package com.nihaisha.nihaisha_app

import com.google.ai.edge.litertlm.BenchmarkInfo
import com.google.ai.edge.litertlm.Conversation
import com.google.ai.edge.litertlm.ExperimentalApi
import com.google.ai.edge.litertlm.ExperimentalFlags
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Compile-only LiteRT-LM 0.18.0 benchmark API contract.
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
