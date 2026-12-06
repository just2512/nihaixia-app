# AI-CLOUD-TEXT-APP-RUNTIME-COMPOSITION-20261205 — Stage 3 Cloud text App composition

> Status: composition and contract tests submitted; production Assistant callsite remains pending
> Base: `master@fa05811a7e8b01839b526b212fe48d82e60f8e75`
> Branch: `test/ai-cloud-text-explicit-local-no-fallback-20261205`
> Owner: Remote (Local supports device execution only)
> Plan: `docs/ai-local-cloud-model-development-plan.md` §3, §9, §10.2, §13.2–13.3 and §14 Stage 3

## Delivered in this batch

- `lib/services/ai_cloud_reasoning_app_runtime.dart`: reusable composition over the existing access coordinator, task resolver, credential vault, Provider-bound consent, Gateway, text Dispatcher and Invocation service.
- `test/ai_cloud_reasoning_app_runtime_test.dart`: Responses exact-token preflight, Chat Completions fail-closed token-budget behavior, AI-switch denial before credential reads, no-selection behavior, and explicit Local selection without Cloud runtime, credential reads or network dispatch.
- The explicit Local regression closes a routing ambiguity: selecting Local is not permission to create a Cloud runtime or read Cloud credentials.

## Runtime and privacy boundary

- Existing `ai_access` and AI master-switch gates are synchronized before credential-vault construction/reads.
- Explicit Cloud selection remains pinned to its persisted Provider/Model and existing consent scope. No alternate Provider, Local fallback, retry or request replay is introduced.
- Text-only invocation rejects attachments and tool/action proposals.
- Responses input-token preflight uses the same normalized payload as generation. Chat Completions remains rejected as `TOKEN_BUDGET_UNKNOWN` until a matching exact preflight exists.
- No secrets, prompts or provider exception bodies are added to logs or task documentation.

## Tests and acceptance

The focused tests are added to the PR and must run on its exact final HEAD. Local Flutter/Dart execution is not claimed in this handoff. Require all five repository CI gates on the exact PR HEAD, then verify both Push workflows on the actual merge SHA.

## Still pending

- Production wiring into `LocalAiInterviewScreen` is not included in this batch. It must be a separate owner-serialized follow-up that explicitly routes only the persisted `textReasoning` Cloud selection, avoids Native status/inference/finalize calls for Cloud, and preserves FINALIZED / REJECTED / UNKNOWN semantics without replay.
- No real Provider interoperability or Find N2 Cloud/Local runtime acceptance is claimed.
