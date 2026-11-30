package com.nihaisha.nihaisha_app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertSame
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class LocalAiPendingTurnHolderTest {
    private fun pending(
        requestId: String = "0123456789abcdef0123456789abcdef",
        conversationId: Long = 42L
    ): LocalAiPendingReasoningTurn =
        LocalAiReasoningTurnPolicy.createPendingTurn(
            requestId = requestId,
            conversationId = conversationId,
            userText = "上一轮提问",
            previousHistory = LocalAiConversationHistory().snapshot()
        )

    @Test
    fun releaseInterruptionRecordsRejectedAndThenClearsPending() {
        val holder = LocalAiPendingTurnHolder()
        val turn = pending()
        holder.setPendingTurn(turn)

        assertTrue(holder.interruptPendingTurn())

        assertFalse(holder.hasPendingTurn())
        assertEquals(
            LocalAiReasoningTurnCompletionStatus.REJECTED,
            holder.completionStatus(turn.requestId, turn.conversationId)
        )
    }

    @Test
    fun finalizeRecordsFinalizedAndThenClearsPending() {
        val holder = LocalAiPendingTurnHolder()
        val turn = pending()
        holder.setPendingTurn(turn)

        holder.completePendingTurn(
            turn.requestId,
            turn.conversationId,
            LocalAiReasoningTurnCompletionStatus.FINALIZED
        )

        assertFalse(holder.hasPendingTurn())
        assertEquals(
            LocalAiReasoningTurnCompletionStatus.FINALIZED,
            holder.completionStatus(turn.requestId, turn.conversationId)
        )
    }

    @Test
    fun userRejectRecordsRejectedAndThenClearsPending() {
        val holder = LocalAiPendingTurnHolder()
        val turn = pending()
        holder.setPendingTurn(turn)

        holder.completePendingTurn(
            turn.requestId,
            turn.conversationId,
            LocalAiReasoningTurnCompletionStatus.REJECTED
        )

        assertFalse(holder.hasPendingTurn())
        assertEquals(
            LocalAiReasoningTurnCompletionStatus.REJECTED,
            holder.completionStatus(turn.requestId, turn.conversationId)
        )
    }

    @Test
    fun failedTerminalWriteKeepsTheOriginalPendingReference() {
        val store = FailingCompletionStore()
        val holder = LocalAiPendingTurnHolder(store)
        val turn = pending()
        holder.setPendingTurn(turn)

        assertThrows(IllegalStateException::class.java) {
            holder.interruptPendingTurn()
        }

        assertTrue(holder.hasPendingTurn())
        assertSame(
            turn,
            holder.requireMatchingPendingTurn(turn.requestId, turn.conversationId)
        )
        assertEquals(1, store.markAttempts)
    }

    @Test
    fun failedFinalizeTerminalWriteKeepsTheOriginalPendingReference() {
        val store = FailingCompletionStore()
        val holder = LocalAiPendingTurnHolder(store)
        val turn = pending()
        holder.setPendingTurn(turn)

        assertThrows(IllegalStateException::class.java) {
            holder.completePendingTurn(
                turn.requestId,
                turn.conversationId,
                LocalAiReasoningTurnCompletionStatus.FINALIZED
            )
        }

        assertTrue(holder.hasPendingTurn())
        assertSame(
            turn,
            holder.requireMatchingPendingTurn(turn.requestId, turn.conversationId)
        )
        assertEquals(1, store.markAttempts)
    }

    @Test
    fun finalizeRollbackCannotInterruptADifferentRequest() {
        val holder = LocalAiPendingTurnHolder()
        val turn = pending()
        holder.setPendingTurn(turn)

        assertThrows(IllegalArgumentException::class.java) {
            holder.completePendingTurn(
                "fedcba9876543210fedcba9876543210",
                turn.conversationId,
                LocalAiReasoningTurnCompletionStatus.REJECTED
            )
        }

        assertTrue(holder.hasPendingTurn())
        assertSame(
            turn,
            holder.requireMatchingPendingTurn(turn.requestId, turn.conversationId)
        )
        assertEquals(
            null,
            holder.completionStatus(turn.requestId, turn.conversationId)
        )
    }

    @Test
    fun interruptionWithoutPendingTurnIsANoop() {
        val store = FailingCompletionStore()
        val holder = LocalAiPendingTurnHolder(store)

        assertFalse(holder.interruptPendingTurn())
        assertFalse(holder.hasPendingTurn())
        assertEquals(0, store.markAttempts)
    }

    @Test
    fun duplicatePendingSetIsRejectedWithoutReplacingTheOriginal() {
        val holder = LocalAiPendingTurnHolder()
        val original = pending()
        val duplicate = pending(
            requestId = "fedcba9876543210fedcba9876543210",
            conversationId = 43L
        )
        holder.setPendingTurn(original)

        assertThrows(IllegalStateException::class.java) {
            holder.setPendingTurn(duplicate)
        }

        assertSame(
            original,
            holder.requireMatchingPendingTurn(original.requestId, original.conversationId)
        )
        assertTrue(holder.hasPendingTurn())
    }

    @Test
    fun terminalRequestIdCannotBeReusedForANewPendingTurn() {
        val holder = LocalAiPendingTurnHolder()
        val first = pending()
        holder.setPendingTurn(first)
        holder.completePendingTurn(
            first.requestId,
            first.conversationId,
            LocalAiReasoningTurnCompletionStatus.REJECTED
        )

        assertThrows(IllegalStateException::class.java) {
            holder.setPendingTurn(first)
        }
        assertFalse(holder.hasPendingTurn())
    }

    private class FailingCompletionStore : LocalAiReasoningTurnCompletionStore {
        var markAttempts = 0
            private set

        override fun status(
            requestId: String,
            conversationId: Long
        ): LocalAiReasoningTurnCompletionStatus? = null

        override fun markCompleted(
            requestId: String,
            conversationId: Long,
            status: LocalAiReasoningTurnCompletionStatus
        ) {
            markAttempts += 1
            throw IllegalStateException("completion ledger write failed")
        }
    }
}
