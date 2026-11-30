# FIX-NATIVE-PENDING-TURN-HOLDER — Single owner for pending reasoning state

> Status: IN_PROGRESS / rebuilt on post-B5 master; exact-HEAD CI pending
> Base: master@d28a5c34cce847e5825efeb2dfa6e98229f9eb03
> Branch: work/native-pending-turn-holder-master-d28a5c3-20261130
> Owner: Remote — Native runtime, Kotlin behavior tests and MainActivity wiring
> Integration: Fork License metadata, execution ledger, PR gates and merge
> Local: Find N2 device acceptance only; no local Kotlin build task

## 1. Invariant

MainActivity must not own a pending-turn reference separately from its completion ledger. One production holder owns both. Every transition from pending to empty must first persist an in-process terminal status.

- FINALIZED: successful Native finalize after history recreation and user-input recording.
- REJECTED: user rejection, model/runtime release interruption, or finalize rollback interruption.
- A terminal-ledger write failure propagates and leaves the exact pending reference intact.
- No pending turn: release interruption is a no-op.
- Duplicate pending assignment and request-ID reuse after a terminal state are rejected.
- The ledger remains process-local; process death does not create a fabricated terminal result.

## 2. Scope

- Add `LocalAiPendingTurnHolder` and a narrow `LocalAiReasoningTurnCompletionStore` contract.
- Adapt the existing `LocalAiReasoningTurnCompletionLedger` to that contract without changing its status semantics or bounded eviction behavior.
- Replace MainActivity's separate `pendingReasoningTurn` and `reasoningTurnCompletions` fields with the single holder.
- Route pending creation, lookup, FINALIZED, explicit REJECTED, release interruption and finalize rollback interruption through that holder.
- Add pure JVM behavior tests for all holder transitions and write-failure retention.
- Keep MethodChannel names/payloads, request/session validation, model inference, Native history policy, SQLite, Flutter UI and LiteRT dependencies unchanged.

## 3. Required behavior evidence

- Release interruption writes REJECTED and clears pending only after the write succeeds.
- Successful finalize writes FINALIZED and then clears.
- User rejection writes REJECTED and then clears.
- Ledger write failure leaves the identical pending object available for retry.
- No pending release is a no-op and does not write the ledger.
- Duplicate set cannot replace the original pending request.
- Terminal request IDs cannot be reused for new pending turns.
- Existing Native completion-ledger idempotency, session conflict and bounded eviction tests remain.

## 4. Integration order

This replacement branch is rebuilt directly from post-B5 master@d28a5c34cce847e5825efeb2dfa6e98229f9eb03. The B5 whole-turn omission policy and its behavior regression remain inherited from master; the holder integration is applied without reverting or rewriting either B5 file. The finalize-rollback path is request-scoped and records REJECTED for the matching request only.

## 5. Acceptance

Branch validation (including actual Kotlin test execution), Flutter regression, Android arm64/JVM, PR required gate and Fork License must all be SUCCESS for the exact final PR HEAD. Confirm Android test XML contains the new holder tests and non-zero test totals. SKIPPED, zero tests and Gradle compilation-only success are not PASS. Recheck master Push CI after merge.

No Find N2 device acceptance is claimed by this code PR.
