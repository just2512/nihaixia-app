package com.nihaisha.nihaisha_app

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LocalAiInferenceReadinessPolicyTest {
    @Test
    fun embeddingResidentAlwaysRequiresE4bReload() {
        assertTrue(
            LocalAiInferenceReadinessPolicy.shouldReloadE4b(
                hasEmbeddingRuntime = true,
                hasEngine = false,
                hasConversation = false,
                nativeSessionProbeSucceeded = false
            )
        )
    }

    @Test
    fun missingEngineOrConversationRequiresReload() {
        assertTrue(
            LocalAiInferenceReadinessPolicy.shouldReloadE4b(
                hasEmbeddingRuntime = false,
                hasEngine = false,
                hasConversation = false,
                nativeSessionProbeSucceeded = false
            )
        )
        assertTrue(
            LocalAiInferenceReadinessPolicy.shouldReloadE4b(
                hasEmbeddingRuntime = false,
                hasEngine = true,
                hasConversation = false,
                nativeSessionProbeSucceeded = false
            )
        )
    }

    @Test
    fun staleNativeConversationProbeRequiresReload() {
        assertTrue(
            LocalAiInferenceReadinessPolicy.shouldReloadE4b(
                hasEmbeddingRuntime = false,
                hasEngine = true,
                hasConversation = true,
                nativeSessionProbeSucceeded = false
            )
        )
    }

    @Test
    fun healthyE4bRuntimeDoesNotReload() {
        assertFalse(
            LocalAiInferenceReadinessPolicy.shouldReloadE4b(
                hasEmbeddingRuntime = false,
                hasEngine = true,
                hasConversation = true,
                nativeSessionProbeSucceeded = true
            )
        )
    }
}
