package com.nihaisha.nihaisha_app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LocalAiMessageInputPolicyTest {
    /** 8000 CJK characters: comfortably over the legacy 7000-character bound. */
    private val evidence = "方剂资料".repeat(2000)

    @Test
    fun keepsLegacyCharacterBoundWhenBudgetIsUnknown() {
        val prepared = LocalAiMessageInputPolicy.prepare(
            userText = "桂枝汤的组成",
            context = evidence
        )

        assertTrue(prepared.modelInput.contains(evidence.take(7000)))
        assertFalse(prepared.modelInput.contains(evidence.take(7000) + "方"))
    }

    @Test
    fun clipsRetrievedContextToTheModelContextBudget() {
        val prepared = LocalAiMessageInputPolicy.prepare(
            userText = "桂枝汤的组成",
            context = evidence,
            maxContextTokens = 4096,
            currentConversationTokens = 0
        )

        assertTrue(prepared.modelInput.length < evidence.length)
        assertTrue(prepared.modelInput.contains("桂枝汤的组成"))
    }

    @Test
    fun dropsRetrievedContextWhenTheBudgetIsExhausted() {
        val prepared = LocalAiMessageInputPolicy.prepare(
            userText = "麻黄汤的组成",
            context = evidence,
            maxContextTokens = 4096,
            currentConversationTokens = 4000
        )

        assertEquals("麻黄汤的组成", prepared.historyUserText)
        assertTrue(prepared.modelInput.endsWith("麻黄汤的组成"))
        assertFalse(prepared.modelInput.contains("方剂资料"))
    }

    @Test
    fun clampsDeclaredLimitToTheEnforcedRuntimeCeiling() {
        val declaredHuge = LocalAiMessageInputPolicy.prepare(
            userText = "问题",
            context = evidence,
            maxContextTokens = 131072,
            currentConversationTokens = 0
        )
        val enforced = LocalAiMessageInputPolicy.prepare(
            userText = "问题",
            context = evidence,
            maxContextTokens = LocalAiMessageInputPolicy.enforcedContextTokens,
            currentConversationTokens = 0
        )

        assertEquals(enforced.modelInput, declaredHuge.modelInput)
    }

    @Test
    fun additionalReserveShrinksTheRetrievedContextFurther() {
        val base = LocalAiMessageInputPolicy.prepare(
            userText = "问题",
            context = evidence,
            maxContextTokens = 4096,
            currentConversationTokens = 0
        )
        val reserved = LocalAiMessageInputPolicy.prepare(
            userText = "问题",
            context = evidence,
            maxContextTokens = 4096,
            currentConversationTokens = 0,
            additionalReservedTokens = 512
        )

        assertTrue(reserved.modelInput.length < base.modelInput.length)
    }
}