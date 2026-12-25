package com.nihaisha.nihaisha_app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class LocalAiMessageInputPolicyTest {
    private val tokenizer: LocalAiTokenCounter get() = LocalAiTestTokenizers.gemma

    /** 8000 CJK characters: comfortably over the legacy 7000-character bound. */
    private val evidence = "方剂资料".repeat(2000)

    @Test
    fun omitsRetrievedContextWhenNativeTokenObservationIsUnknown() {
        val prepared = LocalAiMessageInputPolicy.prepare(
            userText = "桂枝汤的组成",
            context = evidence,
            tokenCounter = tokenizer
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
            currentConversationTokens = 0,
            tokenCounter = tokenizer
        )

        assertTrue(prepared.modelInput.length < evidence.length)
        assertTrue(prepared.modelInput.contains("桂枝汤的组成"))
        assertTrue(prepared.inputTokenCount <= LocalAiMessageInputPolicy.enforcedContextTokens)
    }

    @Test
    fun dropsRetrievedContextWhenTheBudgetIsExhausted() {
        val userText = "麻黄汤的组成"
        val remainingConversationTokens =
            LocalAiMessageInputPolicy.enforcedContextTokens -
                LocalAiMessageInputPolicy.templateOverheadReserveTokens -
                LocalAiMessageInputPolicy.outputReserveTokens -
                tokenizer.countTokens(userText)
        val prepared = LocalAiMessageInputPolicy.prepare(
            userText = userText,
            context = evidence,
            maxContextTokens = 4096,
            currentConversationTokens = remainingConversationTokens,
            tokenCounter = tokenizer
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
            currentConversationTokens = 0,
            tokenCounter = tokenizer
        )
        val enforced = LocalAiMessageInputPolicy.prepare(
            userText = "问题",
            context = evidence,
            maxContextTokens = LocalAiMessageInputPolicy.enforcedContextTokens,
            currentConversationTokens = 0,
            tokenCounter = tokenizer
        )

        assertEquals(enforced.modelInput, declaredHuge.modelInput)
    }

    @Test
    fun additionalReserveShrinksTheRetrievedContextFurther() {
        val base = LocalAiMessageInputPolicy.prepare(
            userText = "问题",
            context = evidence,
            maxContextTokens = 4096,
            currentConversationTokens = 0,
            tokenCounter = tokenizer
        )
        val reserved = LocalAiMessageInputPolicy.prepare(
            userText = "问题",
            context = evidence,
            maxContextTokens = 4096,
            currentConversationTokens = 0,
            additionalReservedTokens = 512,
            tokenCounter = tokenizer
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
                currentConversationTokens = 4242,
                tokenCounter = tokenizer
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
            tokenizer.countTokens(userText)

        val accepted = LocalAiMessageInputPolicy.prepare(
            userText = userText,
            context = "",
            maxContextTokens = 4096,
            currentConversationTokens = remaining,
            tokenCounter = tokenizer
        )
        assertEquals(4096, accepted.totalReservedTokenCount)
        assertEquals(4096, accepted.estimatedInputTokens)
        assertTrue(accepted.inputTokenCount <= LocalAiMessageInputPolicy.enforcedContextTokens)

        val rejected = assertThrows(LocalAiInputBudgetException::class.java) {
            LocalAiMessageInputPolicy.prepare(
                userText = userText,
                context = "",
                maxContextTokens = 4096,
                currentConversationTokens = remaining + 1,
                tokenCounter = tokenizer
            )
        }
        assertEquals("AI_INPUT_BUDGET_EXCEEDED", rejected.code)
    }

    @Test
    fun missingRealTokenizerFailsClosedBeforeNativeCall() {
        val error = assertThrows(LocalAiInputBudgetException::class.java) {
            LocalAiMessageInputPolicy.prepare(
                userText = "中医",
                context = "",
                maxContextTokens = 4096,
                currentConversationTokens = 0
            )
        }
        assertEquals("AI_INPUT_BUDGET_TOKENIZER_UNAVAILABLE", error.code)
        assertTrue(error.message!!.contains("未调用本地模型"))
    }

    @Test
    fun reportsExactTokenizerCompositionForEveryBudgetSection() {
        val userText = "请解释桂枝汤的组成与配伍"
        val sessionState = "{\"sessionId\":7,\"status\":\"RESTORED\"}"
        val protocol = "{\"schemaVersion\":1,\"requestId\":\"0123456789abcdef0123456789abcdef\"}"
        val context = "【方剂】桂枝汤\n组成：桂枝、芍药、生姜、大枣、甘草。"
        val prepared = LocalAiMessageInputPolicy.prepare(
            userText = userText,
            context = context,
            sessionStateContext = sessionState,
            reasoningContext = protocol,
            maxContextTokens = 4096,
            currentConversationTokens = 0,
            systemInstruction = fixedSystemInstruction,
            tokenCounter = tokenizer
        )
        val budget = prepared.budget!!
        assertEquals(tokenizer.countTokens(fixedSystemInstruction), budget.systemInstructionTokens)
        assertEquals(tokenizer.countTokens(sessionState), budget.sessionStateTokens)
        assertEquals(tokenizer.countTokens(protocol), budget.protocolMetadataTokens)
        assertEquals(tokenizer.countTokens(userText), budget.userTextTokens)
        assertEquals(
            budget.modelInputTokens,
            tokenizer.countTokens(prepared.modelInput)
        )
        assertEquals(LocalAiMessageInputPolicy.templateOverheadReserveTokens, budget.conversationTemplateReserveTokens)
        assertEquals(LocalAiMessageInputPolicy.outputReserveTokens, budget.outputReserveTokens)
        assertEquals(
            prepared.inputTokenCount,
            budget.systemInstructionTokens + budget.historyTokens + budget.modelInputTokens +
                budget.conversationTemplateReserveTokens
        )
        assertEquals(
            prepared.totalReservedTokenCount,
            prepared.inputTokenCount + budget.outputReserveTokens
        )
        assertEquals(512, LocalAiMessageInputPolicy.outputReserveTokens)
    }

    @Test
    fun nearLimitLegalInputPreservesQuestionAndTrimsOnlyRetrievedContext() {
        val prepared = LocalAiMessageInputPolicy.prepare(
            userText = "中医",
            context = "本地证据".repeat(2000),
            maxContextTokens = 4096,
            currentConversationTokens = 0,
            systemInstruction = fixedSystemInstruction,
            tokenCounter = tokenizer
        )

        assertTrue(prepared.totalReservedTokenCount <= LocalAiMessageInputPolicy.enforcedContextTokens)
        assertTrue(prepared.inputTokenCount <= LocalAiMessageInputPolicy.enforcedContextTokens)
        assertTrue(prepared.modelInput.contains("中医"))
        assertTrue(prepared.contextTruncated)
        assertTrue(prepared.modelInput.length < 8000)
        assertTrue(prepared.keptHistoryTurns.isEmpty())
    }

    @Test
    fun longHistoryPlusChineseRetrievalDropsOldestHistoryInOrderAndKeepsNewestTurn() {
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
            historyTurns = turns,
            tokenCounter = tokenizer
        )

        assertTrue(prepared.totalReservedTokenCount <= LocalAiMessageInputPolicy.enforcedContextTokens)
        assertTrue(prepared.modelInput.contains("请解释中医条文"))
        assertTrue(prepared.keptHistoryTurns.size < turns.size)
        assertEquals(turns.last(), prepared.keptHistoryTurns.last())
        // Oldest turns are evicted first; retained turns are an ordered suffix.
        assertEquals(
            turns.takeLast(prepared.keptHistoryTurns.size),
            prepared.keptHistoryTurns
        )
    }

    @Test
    fun keepsNewestToolResultTurnAndTrimsContextBeforeDroppingIt() {
        val newestTurn = LocalAiCompletedTurn(
            userText = "打开五运六气推算",
            modelText = "【五运六气推算执行结果】" + "推算结果".repeat(80)
        )
        val prepared = LocalAiMessageInputPolicy.prepare(
            userText = "请总结并解释刚才返回的五运六气推算执行结果",
            context = "【五运六气推算执行结果】工具返回内容\n" + "本地证据".repeat(1200),
            maxContextTokens = 4096,
            currentConversationTokens = 0,
            systemInstruction = fixedSystemInstruction,
            historyTurns = listOf(newestTurn),
            tokenCounter = tokenizer
        )

        assertEquals(listOf(newestTurn), prepared.keptHistoryTurns)
        assertTrue(prepared.contextTruncated)
        assertTrue(prepared.modelInput.contains("请总结并解释"))
        assertTrue(prepared.modelInput.contains("五运六气推算执行结果"))
        assertTrue(prepared.totalReservedTokenCount <= LocalAiMessageInputPolicy.enforcedContextTokens)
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
            historyTurns = listOf(hugeTurn),
            tokenCounter = tokenizer
        )

        assertTrue(prepared.keptHistoryTurns.isEmpty())
        assertTrue(prepared.contextTruncated)
        assertTrue(prepared.modelInput.contains("请总结并解释"))
        assertTrue(prepared.modelInput.contains("本地检索证据"))
        assertTrue(prepared.totalReservedTokenCount <= LocalAiMessageInputPolicy.enforcedContextTokens)
    }

    @Test
    fun trimsRetrievedContextAtCompleteLineBoundariesWithExplicitOmissionMarker() {
        val context = (0 until 60).joinToString("\n") { index ->
            "第${index}条证据：" + "方剂组成与配伍解释".repeat(8)
        }
        val prepared = LocalAiMessageInputPolicy.prepare(
            userText = "请解释",
            context = context,
            maxContextTokens = 4096,
            currentConversationTokens = 0,
            systemInstruction = fixedSystemInstruction,
            tokenCounter = tokenizer
        )

        assertTrue(prepared.contextTruncated)
        assertTrue(prepared.modelInput.contains(LocalAiMessageInputPolicy.contextOmissionMarker))
        val contextStart = prepared.modelInput.indexOf("第0条证据：")
        assertTrue(contextStart > 0)
        val beforeMarker = prepared.modelInput.substring(
            contextStart,
            prepared.modelInput.indexOf(
                "\n" + LocalAiMessageInputPolicy.contextOmissionMarker
            )
        )
        for (line in beforeMarker.split("\n")) {
            // Every retained line is a complete original line, never a mid-line slice.
            assertTrue(line.startsWith("第") && line.contains("方剂组成与配伍解释"))
        }
        assertTrue(prepared.totalReservedTokenCount <= LocalAiMessageInputPolicy.enforcedContextTokens)
    }

    @Test
    fun oversizedRetrievedSnippetIsCompressedRatherThanPassedToNative() {
        val prepared = LocalAiMessageInputPolicy.prepare(
            userText = "解释这条内容",
            context = "超长检索片段".repeat(3000),
            maxContextTokens = 4096,
            currentConversationTokens = 0,
            systemInstruction = fixedSystemInstruction,
            tokenCounter = tokenizer
        )

        assertTrue(prepared.contextTruncated)
        assertTrue(prepared.totalReservedTokenCount <= LocalAiMessageInputPolicy.enforcedContextTokens)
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
                systemInstruction = "约束".repeat(5000),
                tokenCounter = tokenizer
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
                systemInstruction = fixedSystemInstruction,
                tokenCounter = tokenizer
            )
        }

        assertEquals("AI_INPUT_BUDGET_EXCEEDED", error.code)
    }

    @Test
    fun preservesProtocolMetadataEvidenceAndToolExecutionResultsWhenContextIsTrimmed() {
        val executionResults =
            "{\"capabilityId\":\"yuxiaji_omen\",\"status\":\"SUCCEEDED\"," +
                "\"resultValues\":{\"当前时辰\":\"午时\"}}"
        val rankedEvidence =
            "{\"evidenceId\":\"ev-00000000000000000000000000000001\"}"
        val protocol = "{\"schemaVersion\":1,\"requestId\":\"0123456789abcdef0123456789abcdef\"," +
            "\"rankedEvidence\":[$rankedEvidence],\"executionResults\":[$executionResults]}"
        val prepared = LocalAiMessageInputPolicy.prepare(
            userText = "请总结并解释刚才返回的工具结果",
            context = "第一行检索资料\n" + "检索正文".repeat(2000),
            reasoningContext = protocol,
            maxContextTokens = 4096,
            currentConversationTokens = 0,
            systemInstruction = fixedSystemInstruction,
            tokenCounter = tokenizer
        )

        assertTrue(prepared.contextTruncated)
        assertTrue(prepared.modelInput.contains(protocol))
        assertTrue(prepared.modelInput.contains("ev-00000000000000000000000000000001"))
        assertTrue(prepared.modelInput.contains("yuxiaji_omen"))
        assertTrue(prepared.modelInput.contains("当前时辰"))
        assertTrue(prepared.modelInput.contains("请总结并解释刚才返回的工具结果"))
        assertTrue(prepared.totalReservedTokenCount <= LocalAiMessageInputPolicy.enforcedContextTokens)
    }

    @Test
    fun includesHistoryOmissionBoundaryTextInExactSystemTokenCount() {
        val turns = listOf(
            LocalAiCompletedTurn("旧问题", "旧回答"),
            LocalAiCompletedTurn("新问题", "新回答")
        )
        val prepared = LocalAiMessageInputPolicy.prepare(
            userText = "继续",
            context = "",
            maxContextTokens = 4096,
            currentConversationTokens = 0,
            systemInstruction = fixedSystemInstruction,
            historyTurns = turns,
            omittedHistoryTurnCount = 3,
            omittedHistoryCharacterCount = 120L,
            tokenCounter = tokenizer
        )
        val effectiveSystem = LocalAiConversationHistoryPolicy.systemInstruction(
            fixedSystemInstruction,
            LocalAiConversationHistorySnapshot(
                turns = emptyList(),
                omittedTurnCount = 3,
                omittedCharacterCount = 120L,
                successfulTurnCount = 3L
            )
        )
        assertEquals(
            tokenizer.countTokens(effectiveSystem),
            prepared.budget!!.systemInstructionTokens
        )
    }

    @Test
    fun requiredContextFailsClosedWhenCompleteEvidenceCannotFit() {
        val error = assertThrows(LocalAiInputBudgetException::class.java) {
            LocalAiMessageInputPolicy.prepare(
                userText = "请基于当前方剂条目深入解读：桂枝汤",
                context = "必需证据".repeat(2000),
                maxContextTokens = 4096,
                currentConversationTokens = 0,
                systemInstruction = fixedSystemInstruction,
                requiredContext = true,
                tokenCounter = tokenizer
            )
        }

        assertEquals("AI_INPUT_BUDGET_REQUIRED_EVIDENCE_EXCEEDED", error.code)
        assertTrue(error.message!!.contains("未调用本地模型"))
        assertTrue(error.message!!.contains("必需证据="))
        assertTrue(error.message!!.contains("不会基于被截断的证据猜测"))
    }

    @Test
    fun requiredContextRefusesUnknownConversationTokenFloor() {
        val error = assertThrows(LocalAiInputBudgetException::class.java) {
            LocalAiMessageInputPolicy.prepare(
                userText = "请基于当前方剂条目深入解读：桂枝汤",
                context = "必需证据",
                maxContextTokens = 4096,
                currentConversationTokens = null,
                systemInstruction = fixedSystemInstruction,
                requiredContext = true,
                tokenCounter = tokenizer
            )
        }

        assertEquals("AI_INPUT_BUDGET_REQUIRED_EVIDENCE_EXCEEDED", error.code)
    }

    @Test
    fun requiredContextKeepsWholeEvidenceAndDropsOlderHistoryFirst() {
        val evidence = "【桂枝汤】组成：桂枝、芍药、生姜、大枣、炙甘草。"
        val olderTurn = LocalAiCompletedTurn("上一轮问题", "上一轮回答。".repeat(1000))
        val prepared = LocalAiMessageInputPolicy.prepare(
            userText = "请基于当前方剂条目深入解读：桂枝汤",
            context = evidence,
            maxContextTokens = 4096,
            currentConversationTokens = 0,
            systemInstruction = fixedSystemInstruction,
            historyTurns = listOf(olderTurn),
            requiredContext = true,
            tokenCounter = tokenizer
        )

        assertTrue(prepared.modelInput.contains(evidence))
        assertFalse(prepared.contextTruncated)
        assertEquals(0, prepared.keptHistoryTurns.size)
        assertTrue(prepared.totalReservedTokenCount <= LocalAiMessageInputPolicy.enforcedContextTokens)
    }

    @Test
    fun repeatedSameSessionRequiredRequestsDoNotInflateTheSystemInstruction() {
        val baseSystem = "你是本地助手。"
        val history = LocalAiConversationHistory()
        val earlierAnswer = buildString {
            append("上一轮回答：")
            for (index in 1..60) {
                append("第${index}段说明桂枝汤配伍与营卫关系。")
            }
        }
        history.appendSuccessfulTurn("上一轮问题", earlierAnswer)
        val piece = "桂枝汤方剂组成与配伍证据。"
        val pieceTokens = tokenizer.countTokens(piece)
        val emptySnapshot = LocalAiConversationHistorySnapshot(
            turns = emptyList(),
            omittedTurnCount = 0,
            omittedCharacterCount = 0L,
            successfulTurnCount = 0L
        )
        fun prepareWith(
            snapshot: LocalAiConversationHistorySnapshot,
            context: String
        ) = LocalAiMessageInputPolicy.prepare(
            userText = "请基于当前方剂条目深入解读：桂枝汤",
            context = context,
            maxContextTokens = 4096,
            currentConversationTokens = 0,
            systemInstruction = baseSystem,
            historyTurns = snapshot.turns,
            omittedHistoryTurnCount = snapshot.omittedTurnCount,
            omittedHistoryCharacterCount = snapshot.omittedCharacterCount,
            requiredContext = true,
            tokenCounter = tokenizer
        )

        val withoutContext = prepareWith(emptySnapshot, "")
        val room = LocalAiMessageInputPolicy.enforcedContextTokens -
            withoutContext.totalReservedTokenCount
        var repeats = room / pieceTokens
        assertTrue(repeats > 0)
        lateinit var baseline: LocalAiPreparedMessage
        while (true) {
            try {
                baseline = prepareWith(emptySnapshot, piece.repeat(repeats))
                break
            } catch (_: LocalAiInputBudgetException) {
                repeats -= 1
                assertTrue(repeats > 0)
            }
        }
        val slack = LocalAiMessageInputPolicy.enforcedContextTokens -
            baseline.totalReservedTokenCount
        val boundarySystem = LocalAiConversationHistoryPolicy.systemInstruction(
            baseSystem,
            LocalAiConversationHistorySnapshot(
                turns = emptyList(),
                omittedTurnCount = 1,
                omittedCharacterCount = 0L,
                successfulTurnCount = 1L
            )
        )
        val boundaryTokens =
            tokenizer.countTokens(boundarySystem) - tokenizer.countTokens(baseSystem)
        assertTrue(boundaryTokens > 0)
        // The old code added this restore-boundary note for a budget-dropped
        // turn and pushed the same-session request over 4096 tokens.
        assertTrue(slack < boundaryTokens)

        val first = prepareWith(history.snapshot(), piece.repeat(repeats))
        assertTrue(first.keptHistoryTurns.isEmpty())
        assertEquals(baseline.totalReservedTokenCount, first.totalReservedTokenCount)
        assertEquals(
            tokenizer.countTokens(baseSystem),
            first.budget!!.systemInstructionTokens
        )

        history.retainNewestTurns(first.keptHistoryTurns.size)
        val afterEviction = history.snapshot()
        assertEquals(1, afterEviction.budgetEvictedTurnCount)
        assertEquals(0, afterEviction.omittedTurnCount)
        assertEquals(1L, afterEviction.successfulTurnCount)
        assertEquals(
            tokenizer.countTokens(baseSystem),
            tokenizer.countTokens(
                LocalAiConversationHistoryPolicy.systemInstruction(baseSystem, afterEviction)
            )
        )

        val second = prepareWith(history.snapshot(), piece.repeat(repeats))
        assertEquals(
            first.budget!!.systemInstructionTokens,
            second.budget!!.systemInstructionTokens
        )
        assertEquals(first.totalReservedTokenCount, second.totalReservedTokenCount)
    }
}
