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
- Exact-HEAD Branch validation, Flutter regression, Android arm64/JVM, Fork License and PR required gate remain mandatory. Earlier SHA results do not carry forward.
- No local Flutter/Dart test execution is claimed. Find N2 acceptance remains a separate later step.

## Integration order

PR #719 was merged at `3e2f860514030940a75509f305d54d3cab20475d`. This branch was rebased onto that exact master SHA; PR #720 is now an independent callsite change. Merge only after all five gates pass on the final PR HEAD.
