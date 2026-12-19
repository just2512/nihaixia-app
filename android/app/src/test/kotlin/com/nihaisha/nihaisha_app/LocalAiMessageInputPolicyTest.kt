package com.nihaisha.nihaisha_app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LocalAiMessageInputPolicyTest {
    /** 8000 CJK characters: comfortably over the legacy 7000-character bound. */
    private val evidence = "方剂资料".repeat(2000)

    @Test
    fun omitsRetrievedContextWhenNativeTokenObservationIsUnknown() {
        val prepared = LocalAiMessageInputPolicy.prepare(
            userText = "桂枝汤的组成",
            context = evidence
        )

        assertEquals("桂枝汤的组成", prepared.historyUserText)
        assertEquals("桂枝汤的组成", prepared.modelInput)
        assertFalse(prepared.modelInput.contains("方剂资料"))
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
        val userText = "麻黄汤的组成"
        val remainingConversationTokens =
            LocalAiMessageInputPolicy.enforcedContextTokens -
                LocalAiMessageInputPolicy.templateOverheadReserveTokens -
                LocalAiMessageInputPolicy.outputReserveTokens -
                LocalAiPromptTokenEstimator.estimate(userText)
        val prepared = LocalAiMessageInputPolicy.prepare(
            userText = userText,
            context = evidence,
            maxContextTokens = 4096,
            currentConversationTokens = remainingConversationTokens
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

    private val fixedSystemInstruction = "系统约束与角色边界。".repeat(300)

    @Test
    fun rejectsConversationAlreadyOver4242TokensBeforeNativeCall() {
        val error = assertThrows(LocalAiInputBudgetException::class.java) {
            LocalAiMessageInputPolicy.prepare(
                userText = "中医",
                context = "",
                maxContextTokens = 4096,
                currentConversationTokens = 4242
            )
        }

        assertEquals("AI_INPUT_BUDGET_EXCEEDED", error.code)
        assertTrue(error.message!!.contains("未调用本地模型"))
    }

    @Test
    fun acceptsThe4096TokenBoundaryAndRejectsOneTokenOver() {
        val userText = "问题"
        val remaining = LocalAiMessageInputPolicy.enforcedContextTokens -
            LocalAiMessageInputPolicy.templateOverheadReserveTokens -
            LocalAiMessageInputPolicy.outputReserveTokens -
            LocalAiPromptTokenEstimator.estimate(userText)

        val accepted = LocalAiMessageInputPolicy.prepare(
            userText = userText,
            context = "",
            maxContextTokens = 4096,
            currentConversationTokens = remaining
        )
        assertEquals(4096, accepted.estimatedInputTokens)

        val rejected = assertThrows(LocalAiInputBudgetException::class.java) {
            LocalAiMessageInputPolicy.prepare(
                userText = userText,
                context = "",
                maxContextTokens = 4096,
                currentConversationTokens = remaining + 1
            )
        }
        assertEquals("AI_INPUT_BUDGET_EXCEEDED", rejected.code)
    }

    @Test
    fun nearLimitLegalInputPreservesQuestionAndTrimsOnlyRetrievedContext() {
        val prepared = LocalAiMessageInputPolicy.prepare(
            userText = "中医",
            context = "本地证据".repeat(2000),
            maxContextTokens = 4096,
            currentConversationTokens = 0,
            systemInstruction = fixedSystemInstruction
        )

        assertTrue(prepared.estimatedInputTokens <= LocalAiMessageInputPolicy.enforcedContextTokens)
        assertTrue(prepared.modelInput.contains("中医"))
        assertTrue(prepared.contextTruncated)
        assertTrue(prepared.modelInput.length < 8000)
        assertTrue(prepared.keptHistoryTurns.isEmpty())
    }

    @Test
    fun longHistoryPlusChineseRetrievalDropsOldestHistoryAndKeepsNewestTurn() {
        val turns = (0 until 12).map { index ->
            LocalAiCompletedTurn(
                userText = "历史用户问题$index：" + "症状描述".repeat(40),
                modelText = "历史模型回答$index：" + "分析内容".repeat(40)
            )
        }
        val prepared = LocalAiMessageInputPolicy.prepare(
            userText = "请解释中医条文",
            context = "检索证据".repeat(100),
            reasoningContext = "{\"schemaVersion\":1,\"requestId\":\"0123456789abcdef0123456789abcdef\"}",
            maxContextTokens = 4096,
            currentConversationTokens = 0,
            systemInstruction = fixedSystemInstruction,
            historyTurns = turns
        )

        assertTrue(prepared.estimatedInputTokens <= LocalAiMessageInputPolicy.enforcedContextTokens)
        assertTrue(prepared.modelInput.contains("请解释中医条文"))
        assertTrue(prepared.keptHistoryTurns.size < turns.size)
        assertEquals(turns.last(), prepared.keptHistoryTurns.last())
    }

    @Test
    fun keepsNewestToolResultTurnAndTrimsContextBeforeDroppingIt() {
        val newestTurn = LocalAiCompletedTurn(
            userText = "打开五运六气推算",
            modelText = "【五运六气推算执行结果】" + "推算结果".repeat(80)
        )
        val prepared = LocalAiMessageInputPolicy.prepare(
            userText = "请总结并解释刚才返回的五运六气推算执行结果",
            context = "【五运六气推算执行结果】工具返回内容" + "本地证据".repeat(500),
            maxContextTokens = 4096,
            currentConversationTokens = 0,
            systemInstruction = fixedSystemInstruction,
            historyTurns = listOf(newestTurn)
        )

        assertEquals(listOf(newestTurn), prepared.keptHistoryTurns)
        assertTrue(prepared.contextTruncated)
        assertTrue(prepared.modelInput.contains("请总结并解释"))
        assertTrue(prepared.estimatedInputTokens <= LocalAiMessageInputPolicy.enforcedContextTokens)
    }

    @Test
    fun dropsNewestHistoryOnlyWhenEvenEmptyContextCannotFitIt() {
        val hugeTurn = LocalAiCompletedTurn(
            userText = "请解释工具结果",
            modelText = "工具结果".repeat(2000)
        )
        val prepared = LocalAiMessageInputPolicy.prepare(
            userText = "请总结并解释",
            context = "本地检索证据".repeat(500),
            maxContextTokens = 4096,
            currentConversationTokens = 0,
            systemInstruction = fixedSystemInstruction,
            historyTurns = listOf(hugeTurn)
        )

        assertTrue(prepared.keptHistoryTurns.isEmpty())
        assertTrue(prepared.contextTruncated)
        assertTrue(prepared.modelInput.contains("请总结并解释"))
        assertTrue(prepared.modelInput.contains("本地检索证据"))
        assertTrue(prepared.estimatedInputTokens <= LocalAiMessageInputPolicy.enforcedContextTokens)
    }

    @Test
    fun oversizedRetrievedSnippetIsCompressedRatherThanPassedToNative() {
        val prepared = LocalAiMessageInputPolicy.prepare(
            userText = "解释这条内容",
            context = "超长检索片段".repeat(3000),
            maxContextTokens = 4096,
            currentConversationTokens = 0,
            systemInstruction = fixedSystemInstruction
        )

        assertTrue(prepared.contextTruncated)
        assertTrue(prepared.estimatedInputTokens <= LocalAiMessageInputPolicy.enforcedContextTokens)
        assertTrue(prepared.modelInput.contains("解释这条内容"))
    }

    @Test
    fun oversizedFixedSystemInstructionReturnsRecoverableErrorInsteadOfTrimmingIt() {
        val error = assertThrows(LocalAiInputBudgetException::class.java) {
            LocalAiMessageInputPolicy.prepare(
                userText = "中医",
                context = "",
                maxContextTokens = 4096,
                currentConversationTokens = 0,
                systemInstruction = "约束".repeat(5000)
            )
        }

        assertEquals("AI_INPUT_BUDGET_EXCEEDED", error.code)
    }

    @Test
    fun oversizedProtocolMetadataFailsClosedBeforeNativeCall() {
        val error = assertThrows(LocalAiInputBudgetException::class.java) {
            LocalAiMessageInputPolicy.prepare(
                userText = "中医",
                context = "",
                reasoningContext = "{\"x\":\"" + "a".repeat(20000) + "\"}",
                maxContextTokens = 4096,
                currentConversationTokens = 0,
                systemInstruction = fixedSystemInstruction
            )
        }

        assertEquals("AI_INPUT_BUDGET_EXCEEDED", error.code)
    }
}
