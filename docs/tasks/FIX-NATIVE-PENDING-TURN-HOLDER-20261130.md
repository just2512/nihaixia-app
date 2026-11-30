# FIX-NATIVE-PENDING-TURN-HOLDER — Single owner for pending reasoning state

> Status: IMPLEMENTATION PREPARED / WAITING FOR B5 MERGE BASELINE
> Base: master@21909089bb32d21ed0a6d6e4eab50e795f28e979
> Branch: work/native-pending-turn-holder-master-2190908-20261130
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

This branch intentionally starts from master before the B5 replacement PR merges. It must be reconstructed onto the post-B5 current master before PR creation. B5 and this task must not be merged by an integration commit that overwrites either side. After reconstruction, verify no B5 file/test regression and run all gates on the exact final HEAD.

## 5. Acceptance

Branch validation (including actual Kotlin test execution), Flutter regression, Android arm64/JVM, PR required gate and Fork License must all be SUCCESS for the exact final PR HEAD. Confirm Android test XML contains the new holder tests and non-zero test totals. SKIPPED, zero tests and Gradle compilation-only success are not PASS. Recheck master Push CI after merge.

No Find N2 device acceptance is claimed by this code PR.
