# AI-CLOUD-TEXT-ASSISTANT-CALLSITE-20261205 — Stage 3 production Assistant wiring

> Status: implementation and regression test added on a dedicated branch; exact-HEAD CI and merge are pending
> Base: `master@fa05811a7e8b01839b526b212fe48d82e60f8e75`
> Scope: AI local/cloud model development plan v1.0 §3, §9, §10.2, §13.2–13.3 and §14 Stage 3
> Ownership: Local + Remote; one active modifier per file

## Production path

- Read the persisted `textReasoning` TaskModelSelection and ModelConfig to determine whether the user explicitly selected Cloud. An absent or `deterministicUnconfigured` selection and an explicit Local selection keep the existing Local path.
- Cloud screen initialization does not query Native E4B model status. Text input and send readiness are derived from the existing `AiRuntimeAccessCoordinator`; its `ai_access` entitlement and user AI master switch are synchronized before Cloud runtime creation and rechecked by the existing composition on dispatch.
- Reuse `AiCloudReasoningAppRuntime`, existing Provider-bound consent, credential vault, Gateway, token-budget preflight and strict response decoder. No second authorization, credential store, Provider router, retry loop or fallback path is added.
- Cloud is a text-only task route. Attachments are not accepted on this route; tool/action proposals are not submitted to the text model. Existing deterministic App tool entrypoints remain separate.
- A Cloud answer does not call Native pending/finalize/reject methods and does not claim Native inference success. The existing `AssistantReasoningTurnLedger` records FINALIZED or REJECTED; an ambiguous transport outcome records UNKNOWN and is never replayed.
- Cloud turn completion does not read or depend on Native model readiness. Native E4B may remain absent or unloaded and the next Cloud text turn remains available while the shared access gate remains valid.

## Regression and acceptance

- Assistant screen widget regression injects a test-only Cloud dispatcher, verifies no Native model-status call or Local inference, and verifies a validated Cloud answer is rendered.
- Stage 3 composition contract tests cover authorization-before-vault, absent task selection, exact Responses token preflight, and Chat Completions token-budget rejection without transport.
- The connected Windows machine was unavailable during this change and no local Flutter/Dart execution is claimed. Exact-commit GitHub Actions gates are authoritative; a green result on an earlier SHA does not accept a later SHA.
- Required PR gates: Branch validation, Flutter regression, Android arm64/JVM, PR required gate, and Fork License. SKIPPED is not PASS. Post-merge Push CI must be checked on the actual merge SHA.
- No Find N2 device acceptance, Provider live interoperability, Local Reranker runtime, or production release signing restoration is claimed by this task.