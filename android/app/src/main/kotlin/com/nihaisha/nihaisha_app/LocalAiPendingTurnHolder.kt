package com.nihaisha.nihaisha_app

/**
 * Narrow storage contract so the pending-turn owner can be tested against a
 * terminal-ledger write failure without replacing the production owner logic.
 */
internal interface LocalAiReasoningTurnCompletionStore {
    fun status(
        requestId: String,
        conversationId: Long
    ): LocalAiReasoningTurnCompletionStatus?

    fun markCompleted(
        requestId: String,
        conversationId: Long,
        status: LocalAiReasoningTurnCompletionStatus
    )
}

/**
 * Owns the pending reasoning turn and its completion ledger as one state unit.
 *
 * The pending reference is cleared only after the terminal state has been
 * recorded successfully. A ledger failure propagates and leaves the exact
 * pending object available for a safe retry. All calls are made on the
 * serialized Native AI task executor owned by MainActivity.
 */
internal class LocalAiPendingTurnHolder(
    private val completionStore: LocalAiReasoningTurnCompletionStore =
        LocalAiReasoningTurnCompletionLedger()
) {
    private var pendingTurn: LocalAiPendingReasoningTurn? = null

    fun hasPendingTurn(): Boolean = pendingTurn != null

    fun setPendingTurn(turn: LocalAiPendingReasoningTurn) {
        check(pendingTurn == null) {
            "REASONING_PENDING_TURN_ALREADY_EXISTS"
        }
        check(completionStore.status(turn.requestId, turn.conversationId) == null) {
            "REASONING_PENDING_REQUEST_ALREADY_TERMINAL"
        }
        pendingTurn = turn
    }

    fun requireMatchingPendingTurn(
        requestId: String,
        conversationId: Long
    ): LocalAiPendingReasoningTurn =
        LocalAiReasoningTurnPolicy.requireMatchingPendingTurn(
            pendingTurn,
            requestId,
            conversationId
        )

    fun completionStatus(
        requestId: String,
        conversationId: Long
    ): LocalAiReasoningTurnCompletionStatus? =
        completionStore.status(requestId, conversationId)

    /**
     * Records FINALIZED or user-requested REJECTED before clearing the pending
     * reference. If the ledger rejects the write, pending remains unchanged.
     */
    fun completePendingTurn(
        requestId: String,
        conversationId: Long,
        status: LocalAiReasoningTurnCompletionStatus
    ) {
        requireMatchingPendingTurn(requestId, conversationId)
        completionStore.markCompleted(requestId, conversationId, status)
        pendingTurn = null
    }

    /**
     * Records REJECTED for a turn interrupted by release or finalize rollback.
     * No pending turn is a no-op. A failed ledger write propagates and retains
     * the pending reference.
     */
    fun interruptPendingTurn(): Boolean {
        val pending = pendingTurn ?: return false
        completionStore.markCompleted(
            pending.requestId,
            pending.conversationId,
            LocalAiReasoningTurnCompletionStatus.REJECTED
        )
        pendingTurn = null
        return true
    }
}
