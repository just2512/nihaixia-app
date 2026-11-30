# FIX-B5 — Native bounded history must not reject a validated oversized turn

> Status: IN_PROGRESS / latest-master correction
> Baseline: master@21909089bb32d21ed0a6d6e4eab50e795f28e979
> Branch: fix/B5-native-history-omission-semantics-master-latest-20261130
> Scope owner: Native Kotlin runtime + JVM regression; Integration owns ledger and Fork License inventory.

## 1. Verified current contract

- LocalAiReasoningTurnPolicy.maxValidatedAnswerCharacters = 12,000.
- LocalAiConversationHistoryPolicy.maxRetainedCharacters = 10,000 UTF-16 code units for the bounded Native recovery transcript. This is not a tokenizer or model-token budget.
- MainActivity.finalizeReasoningTurn validates the answer against the 12,000-character response contract, then calls conversationHistory.appendSuccessfulTurn, rebuilds the Native conversation from the bounded snapshot, and only afterwards marks the request FINALIZED and clears the pending turn.
- The current history policy adds the completed turn and evicts oldest whole turns until both the turn-count and character budgets hold. If the newly completed turn alone exceeds the character budget, it is evicted whole. successfulTurnCount and omission metadata remain updated; the Native finalize path can continue rather than throwing because the answer is valid under its own response contract.
- The complete Flutter conversation transcript is a separate persistence/UI concern. Native recovery history is only a bounded replay context. An omitted Native transcript turn must not be described as a failed generation or a deleted user-visible message.

## 2. Defect in the superseded #630 patch

The prior PR #630 added a pre-append require(characterCount(turn) <= maxRetainedCharacters). That makes a response permitted by the 12,000-character Native answer contract throw during finalizeReasoningTurn solely because the separate recovery transcript budget is 10,000. It converts a validated generated answer into a Native finalize error and leaves the request incomplete. This is not an acceptable compatibility policy.

Do not lower the 12,000-character answer contract, reject otherwise valid output, silently truncate an answer, or persist a partial turn.

## 3. Correct bounded-history semantics

1. Preserve the existing complete-turn eviction algorithm. A turn is kept whole or omitted whole; never split user or model text.
2. When a newly completed turn exceeds the Native recovery budget by itself, omit the whole turn from the recovery snapshot while retaining its successful-turn accounting and omitted-character metadata. This keeps the Native replay structure bounded and lets Native finalization complete.
3. Make the system instruction accurate: it must say that complete successful turns were omitted from the Native recovery context, without claiming they are necessarily older turns. The omitted set can include the most recently completed turn when that turn alone exceeds the cap.
4. Do not claim the omitted answer was not generated. The Flutter/App conversation store remains the owner of the user-facing conversation record; Native recovery is a separate bounded context.
5. Keep successfulTurnCount semantics, which prevent the GPU first-turn fallback policy from misclassifying a conversation merely because all Native recovery turns were evicted.

## 4. Allowed paths

- android/app/src/main/kotlin/com/nihaisha/nihaisha_app/LocalAiConversationHistoryPolicy.kt
- android/app/src/test/kotlin/com/nihaisha/nihaisha_app/LocalAiConversationHistoryPolicyTest.kt
- This task card.
- Integration-only metadata: docs/fork-license-file-inventory.json, docs/fork-license-file-inventory.md, .reuse/dep5, and the execution ledger.

Do not change MainActivity flow, MethodChannel contracts, LiteRT dependencies, DB schema, Dart response limits, GPU fallback semantics or Native two-phase finalize/reject identity.

## 5. Required regression

- A valid answer within the 12,000-character contract but larger than the 10,000-character recovery budget is accepted by the history policy without an exception.
- The whole latest turn is omitted; no prefix or suffix is retained.
- Omitted turn count and UTF-16 character count are exact.
- successfulTurnCount increments and hasSuccessfulTurn() remains true.
- The resulting system instruction says the omitted turns may include the latest completed turn and does not falsely say only earlier turns were omitted.
- Existing tests for ordinary oldest-whole-turn eviction, snapshot restore, omission accounting, answer quality rejection, and session isolation remain intact.
- No test is deleted or weakened to obtain a pass.

## 6. Acceptance

The replacement PR must be based on the then-current master and include Integration-owned license metadata. Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License must all be SUCCESS for the exact final PR HEAD. SKIPPED is not PASS. Re-check master Push CI after merge.

This task does not produce Find N2 device PASS. Device status remains under the unique Local acceptance handoff.
