package com.nihaisha.nihaisha_app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertThrows
import org.junit.Test

class LocalAiModelResourceReleasePolicyTest {
    @Test
    fun closesConversationReasoningEngineAndEmbeddingEngineInOrder() {
        val events = mutableListOf<String>()
        LocalAiModelResourceReleasePolicy.closeAll(
            closeConversation = { events += "conversation" },
            closeReasoningEngine = { events += "reasoning" },
            closeEmbeddingEngine = { events += "embedding" }
        )
        assertEquals(listOf("conversation", "reasoning", "embedding"), events)
    }

    @Test
    fun attemptsAllClosesAndPreservesEveryFailure() {
        val events = mutableListOf<String>()
        val first = IllegalStateException("conversation close failed")
        val second = IllegalArgumentException("embedding close failed")
        val error = assertThrows(IllegalStateException::class.java) {
            LocalAiModelResourceReleasePolicy.closeAll(
                closeConversation = {
                    events += "conversation"
                    throw first
                },
                closeReasoningEngine = { events += "reasoning" },
                closeEmbeddingEngine = {
                    events += "embedding"
                    throw second
                }
            )
        }
        assertEquals(listOf("conversation", "reasoning", "embedding"), events)
        assertSame(first, error.cause)
        assertEquals(1, error.cause?.suppressed?.size)
        assertSame(second, error.cause?.suppressed?.single())
    }
}
