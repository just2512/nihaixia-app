# AI-CLOUD-TEXT-ASSISTANT-CALLSITE-20261205 — Stage 3 production Assistant wiring

> Status: implementation submitted; rebased onto current master; exact-HEAD CI is running
> Base: `master@3e2f860514030940a75509f305d54d3cab20475d` (PR #719 merge)
> Branch: `feat/ai-cloud-text-assistant-callsite-post719-20261205`
> Owner: Local + Remote; one active modifier per file
> Plan: `docs/ai-local-cloud-model-development-plan.md` §3, §9, §10.2, §13.2–13.3 and §14 Stage 3

## Production path

- Read only the persisted `textReasoning` TaskModelSelection and its ModelConfig to determine whether the user explicitly selected Cloud. Absent selection or explicit Local remains on the existing Local path.
- Cloud screen initialization and send readiness do not query Native E4B model status. Cloud readiness uses the existing `AiRuntimeAccessCoordinator`; its `ai_access` entitlement and AI master switch remain the only access gate.
- Reuse `AiCloudReasoningAppRuntime`, Provider-bound consent, Credential Vault, Gateway, token-budget preflight and strict response decoder. No second authorization, credential store, Provider router, retry loop or fallback path is added.
- Cloud is a text-only task route. Attachments are blocked from dispatch; tool/action proposals are not submitted to the Cloud text model. Existing deterministic App tool entrypoints remain separate.
- A Cloud answer does not call Native pending/finalize/reject methods and does not claim Native inference success. The existing AssistantReasoningTurnLedger records FINALIZED or REJECTED; ambiguous transport outcomes record UNKNOWN and are never replayed.
- Cloud turn completion does not read or depend on Native model readiness. Native E4B may remain absent or unloaded while the explicitly selected Cloud text route remains available, subject to the shared access gate.

## Regression

- Adds a test-only Cloud dispatcher seam to the Assistant screen widget.
- The widget regression asserts Cloud dispatch occurs with zero Native status calls and zero Local inference calls, and that a validated Cloud answer is rendered.
- The decoded-answer resolver accepts an explicit evidence requirement so the Cloud response follows the same mode-specific evidence policy as the existing Local response path.

## Acceptance and failure history

- The first callsite CI attempt exposed one Dart type-promotion error: reading `error.code` from a union of unrelated exception types. The helper now narrows each exception type independently; no analyzer rule is relaxed.
- Follow-up commit `8c0a0fc33f986be0331c839145c0ace52b6d2455` fixes the Assistant startup state while persisted task selection resolves. The page uses a static status prompt during resolution; Native status is queried only after Local is explicitly selected. A controlled delayed-selection widget test proves the screen settles without an early Native query.
- The next exact-HEAD run confirmed the delayed-selection test passed but showed that the Local-only widget suite had not pinned its intended runtime. Commit `08f0f250d13e9099fbab14d229661e15b14123f5` sets the test-only default to Local in that suite's setUp and resets it in tearDown. Per-widget Cloud override and delayed resolver retain precedence; production routing is unchanged.
- The following exact-HEAD run exposed the same missing test precondition in `assistant_history_resume_test.dart`: its Local history fixtures had no TaskModelSelection database, so asynchronous selection lookup prevented restoreConversation from running. Commit `f3c689c7a8913ff96f4decf8b2a68a570ab2f0ca` explicitly pins Local for that suite and resets the test-only override after each test. No history tests were removed, skipped, renamed or weakened.
- Commit chain for the callsite follow-ups: `8c0a0fc33f986be0331c839145c0ace52b6d2455`, `08f0f250d13e9099fbab14d229661e15b14123f5`, `f3c689c7a8913ff96f4decf8b2a68a570ab2f0ca`.
- On current PR HEAD `f3c689c7a8913ff96f4decf8b2a68a570ab2f0ca`, Branch validation is SUCCESS and Fork License is SUCCESS. Flutter regression has passed its focused contracts and history/TCM regressions and is running the full repository regression. Android arm64/JVM and PR required gate remain pending the Flutter job. Recheck exact HEAD before recording final acceptance; earlier SHA results do not carry forward.
- The connected Windows work session has no Flutter/Dart CLI, so no local Flutter/Dart test execution is claimed. Find N2 acceptance remains a separate later step.
- Stage 3 still requires one real configured Provider end-to-end call under the §14 exit condition. No live Provider call has been executed in this round; Stage 3 must not be marked complete and PR #720 remains Draft until that evidence and all five final-HEAD gates exist.

## Integration order

PR #719 was merged at `3e2f860514030940a75509f305d54d3cab20475d`. This branch was rebased onto that exact master SHA; PR #720 is now an independent callsite change. Merge only after all five gates pass on the final PR HEAD.
