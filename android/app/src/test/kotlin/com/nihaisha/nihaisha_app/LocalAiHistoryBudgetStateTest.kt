package com.nihaisha.nihaisha_app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class LocalAiHistoryBudgetStateTest {
    private val tokenizer: LocalAiTokenCounter get() = LocalAiTestTokenizers.gemma
    private val productionSystem: String get() = LocalAiTestTokenizers.productionSystemInstruction()

    /** Distinct CJK clauses so the real tokenizer does not collapse repeated text. */
    private fun variedText(prefix: String, units: Int): String =
        (1..units).joinToString("，") { "${prefix}第${it}条说明" }

    @Test
    fun classifyDistinguishesFullPartialAllEvictedAndOverBudget() {
        assertEquals(
            LocalAiHistoryBudgetState.FULL_HISTORY_KEPT,
            LocalAiHistoryBudgetPolicy.classify(historyTurnCount = 0, keptHistoryTurnCount = 0)
        )
        assertEquals(
            LocalAiHistoryBudgetState.FULL_HISTORY_KEPT,
            LocalAiHistoryBudgetPolicy.classify(historyTurnCount = 3, keptHistoryTurnCount = 3)
        )
        assertEquals(
            LocalAiHistoryBudgetState.PARTIAL_HISTORY_KEPT,
            LocalAiHistoryBudgetPolicy.classify(historyTurnCount = 3, keptHistoryTurnCount = 2)
        )
        assertEquals(
            LocalAiHistoryBudgetState.ALL_HISTORY_EVICTED,
            LocalAiHistoryBudgetPolicy.classify(historyTurnCount = 3, keptHistoryTurnCount = 0)
        )
        assertEquals(
            LocalAiHistoryBudgetState.REQUEST_OVER_BUDGET,
            LocalAiHistoryBudgetPolicy.classify(
                historyTurnCount = 3,
                keptHistoryTurnCount = 3,
                requestOverBudget = true
            )
        )
        // Over-budget wins even when history would otherwise have been evicted.
        assertEquals(
            LocalAiHistoryBudgetState.REQUEST_OVER_BUDGET,
            LocalAiHistoryBudgetPolicy.classify(
                historyTurnCount = 3,
                keptHistoryTurnCount = 0,
                requestOverBudget = true
            )
        )
    }

    @Test
    fun classifyRejectsImpossibleTurnCounts() {
        assertThrows(IllegalArgumentException::class.java) {
            LocalAiHistoryBudgetPolicy.classify(historyTurnCount = -1, keptHistoryTurnCount = 0)
        }
        assertThrows(IllegalArgumentException::class.java) {
            LocalAiHistoryBudgetPolicy.classify(historyTurnCount = 2, keptHistoryTurnCount = 3)
        }
        assertThrows(IllegalArgumentException::class.java) {
            LocalAiHistoryBudgetPolicy.classify(historyTurnCount = 2, keptHistoryTurnCount = -1)
        }
    }

    @Test
    fun prepareReportsFullHistoryKeptWhenEveryTurnFits() {
        val turns = listOf(
            LocalAiCompletedTurn("问题一", "回答一"),
            LocalAiCompletedTurn("问题二", "回答二")
        )
        val prepared = LocalAiMessageInputPolicy.prepare(
            userText = "继续",
            context = "",
            maxContextTokens = 4096,
            currentConversationTokens = 0,
            systemInstruction = "base",
            historyTurns = turns,
            tokenCounter = tokenizer
        )

        assertEquals(turns, prepared.keptHistoryTurns)
        assertEquals(LocalAiHistoryBudgetState.FULL_HISTORY_KEPT, prepared.historyBudgetState)
        assertTrue(prepared.totalReservedTokenCount <= LocalAiMessageInputPolicy.enforcedContextTokens)
    }

    @Test
    fun prepareReportsPartialHistoryKeptWhenOldestTurnsAreEvicted() {
        val turns = (0 until 12).map { index ->
            LocalAiCompletedTurn(
                userText = "历史用户问题$index：" + variedText("症状描述", 18),
                modelText = "历史模型回答$index：" + variedText("分析内容", 18)
            )
        }
        val prepared = LocalAiMessageInputPolicy.prepare(
            userText = "请解释中医条文",
            context = "",
            maxContextTokens = 4096,
            currentConversationTokens = 0,
            systemInstruction = productionSystem,
            historyTurns = turns,
            tokenCounter = tokenizer
        )

        assertTrue(prepared.keptHistoryTurns.isNotEmpty())
        assertTrue(prepared.keptHistoryTurns.size < turns.size)
        assertEquals(turns.takeLast(prepared.keptHistoryTurns.size), prepared.keptHistoryTurns)
        assertEquals(LocalAiHistoryBudgetState.PARTIAL_HISTORY_KEPT, prepared.historyBudgetState)
        assertTrue(prepared.totalReservedTokenCount <= LocalAiMessageInputPolicy.enforcedContextTokens)
    }

    @Test
    fun prepareReportsAllHistoryEvictedWhenEvenNewestTurnCannotFit() {
        val oversizedNewestTurn = LocalAiCompletedTurn(
            userText = "请解释",
            modelText = variedText("工具结果", 400)
        )
        val prepared = LocalAiMessageInputPolicy.prepare(
            userText = "继续",
            context = "",
            maxContextTokens = 4096,
            currentConversationTokens = 0,
            systemInstruction = productionSystem,
            historyTurns = listOf(oversizedNewestTurn),
            tokenCounter = tokenizer
        )

        assertTrue(prepared.keptHistoryTurns.isEmpty())
        assertEquals(LocalAiHistoryBudgetState.ALL_HISTORY_EVICTED, prepared.historyBudgetState)
        assertTrue(prepared.totalReservedTokenCount <= LocalAiMessageInputPolicy.enforcedContextTokens)
    }

    @Test
    fun preparedStateMatchesTheEvictionThatRetainNewestTurnsExecutes() {
        val history = LocalAiConversationHistory()
        repeat(3) {
            history.appendSuccessfulTurn(
                "较早问题$it：" + variedText("历史用户", 40),
                "较早回答$it：" + variedText("历史回答", 100)
            )
        }
        val before = history.snapshot()
        val prepared = LocalAiMessageInputPolicy.prepare(
            userText = "继续",
            context = "",
            maxContextTokens = 4096,
            currentConversationTokens = 0,
            systemInstruction = productionSystem,
            historyTurns = before.turns,
            tokenCounter = tokenizer
        )
        assertTrue(prepared.keptHistoryTurns.isNotEmpty())
        assertTrue(prepared.keptHistoryTurns.size < before.turns.size)

        history.retainNewestTurns(prepared.keptHistoryTurns.size)
        val after = history.snapshot()
        val log = LocalAiHistoryBudgetPolicy.logSnapshot(
            historyTurnCount = before.turns.size,
            keptHistoryTurnCount = prepared.keptHistoryTurns.size,
            budgetEvictedTurnCountAfterRetain = after.budgetEvictedTurnCount
        )

        assertEquals(prepared.historyBudgetState, log.historyBudgetState)
        assertEquals(LocalAiHistoryBudgetState.PARTIAL_HISTORY_KEPT, log.historyBudgetState)
        assertEquals(3, log.totalTurns)
        assertEquals(prepared.keptHistoryTurns.size, log.keptTurns)
        assertEquals(before.turns.size - prepared.keptHistoryTurns.size, log.budgetEvictedTurns)
    }

    @Test
    fun logSnapshotReportsPostRetainEvictionCountInsteadOfPreRetainBaseline() {
        val history = LocalAiConversationHistory()
        repeat(10) {
            history.appendSuccessfulTurn("较早问题$it", "较早回答$it")
        }
        val before = history.snapshot()
        assertEquals(0, before.budgetEvictedTurnCount)

        history.retainNewestTurns(0)
        val after = history.snapshot()
        val log = LocalAiHistoryBudgetPolicy.logSnapshot(
            historyTurnCount = before.turns.size,
            keptHistoryTurnCount = 0,
            budgetEvictedTurnCountAfterRetain = after.budgetEvictedTurnCount
        )

        // The pre-retain snapshot stays at 0 on the eviction turn; the executed
        // outcome is the post-retain counter (the r24 B1 0/10 log bug).
        assertEquals(0, before.budgetEvictedTurnCount)
        assertEquals(10, log.budgetEvictedTurns)
        assertEquals(0, log.keptTurns)
        assertEquals(10, log.totalTurns)
        assertEquals(LocalAiHistoryBudgetState.ALL_HISTORY_EVICTED, log.historyBudgetState)
        assertThrows(IllegalArgumentException::class.java) {
            LocalAiHistoryBudgetPolicy.logSnapshot(
                historyTurnCount = 1,
                keptHistoryTurnCount = 0,
                budgetEvictedTurnCountAfterRetain = -1
            )
        }
    }

    @Test
    fun requestOverBudgetIsReportedWhenTheRequestItselfCannotFit() {
        val history = LocalAiConversationHistory()
        history.appendSuccessfulTurn("问题", "回答")
        val error = assertThrows(LocalAiInputBudgetException::class.java) {
            LocalAiMessageInputPolicy.prepare(
                userText = variedText("当前问题", 600),
                context = "",
                maxContextTokens = 4096,
                currentConversationTokens = 0,
                systemInstruction = productionSystem,
                historyTurns = history.snapshot().turns,
                tokenCounter = tokenizer
            )
        }

        assertEquals("AI_INPUT_BUDGET_EXCEEDED", error.code)
        assertEquals(LocalAiHistoryBudgetState.REQUEST_OVER_BUDGET, error.historyBudgetState)
    }

    @Test
    fun requiredEvidenceOverBudgetIsReportedAsRequestOverBudget() {
        val error = assertThrows(LocalAiInputBudgetException::class.java) {
            LocalAiMessageInputPolicy.prepare(
                userText = "请基于当前方剂条目深入解读：桂枝汤",
                context = "必需证据".repeat(2000),
                maxContextTokens = 4096,
                currentConversationTokens = 0,
                systemInstruction = productionSystem,
                requiredContext = true,
                tokenCounter = tokenizer
            )
        }

        assertEquals("AI_INPUT_BUDGET_REQUIRED_EVIDENCE_EXCEEDED", error.code)
        assertEquals(LocalAiHistoryBudgetState.REQUEST_OVER_BUDGET, error.historyBudgetState)
    }

    @Test
    fun unknownConversationTokenGuardIsReportedAsRequestOverBudget() {
        val error = assertThrows(LocalAiInputBudgetException::class.java) {
            LocalAiMessageInputPolicy.prepare(
                userText = "请基于当前方剂条目深入解读：桂枝汤",
                context = "必需证据",
                maxContextTokens = 4096,
                currentConversationTokens = null,
                systemInstruction = productionSystem,
                requiredContext = true,
                tokenCounter = tokenizer
            )
        }

        assertEquals("AI_INPUT_BUDGET_REQUIRED_EVIDENCE_EXCEEDED", error.code)
        assertEquals(LocalAiHistoryBudgetState.REQUEST_OVER_BUDGET, error.historyBudgetState)
    }

    @Test
    fun finalNativeSendGateKeepsRequestOverBudgetState() {
        val prepared = LocalAiMessageInputPolicy.prepare(
            userText = "继续",
            context = "",
            maxContextTokens = 4096,
            currentConversationTokens = 0,
            systemInstruction = "base",
            tokenCounter = tokenizer
        )
        val overLimit = prepared.copy(
            totalReservedTokenCount = LocalAiMessageInputPolicy.enforcedContextTokens + 1
        )
        val error = assertThrows(LocalAiInputBudgetException::class.java) {
            LocalAiMessageInputPolicy.requireReadyForNativeSend(overLimit)
        }

        assertEquals("AI_INPUT_BUDGET_EXCEEDED", error.code)
        assertEquals(LocalAiHistoryBudgetState.REQUEST_OVER_BUDGET, error.historyBudgetState)
    }

    @Test
    fun nonCapacityBudgetFailuresDoNotClaimHistoryEvictionState() {
        val error = assertThrows(LocalAiInputBudgetException::class.java) {
            LocalAiMessageInputPolicy.prepare(
                userText = "问题",
                context = "",
                currentConversationTokens = 0,
                tokenCounter = null
            )
        }

        assertEquals("AI_INPUT_BUDGET_TOKENIZER_UNAVAILABLE", error.code)
        assertNull(error.historyBudgetState)
        assertFalse(error.historyBudgetState == LocalAiHistoryBudgetState.REQUEST_OVER_BUDGET)
    }
}
