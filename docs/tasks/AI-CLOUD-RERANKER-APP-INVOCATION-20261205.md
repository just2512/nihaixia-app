# AI-CLOUD-RERANKER-APP-INVOCATION-20261205 — Stage 6 production App invocation

> Status: CODE AND REGRESSION TESTS ADDED; EXACT-HEAD CI PENDING
> Base branch: `master`
> Base SHA: `ed9d6b64f059c4bfd024b8938693267529d4de68`
> Owner: Remote
> Plan: `docs/ai-local-cloud-model-development-plan.md` §8, §13.5, §14 Stage 6 and Stage 9
> Parent PR: #709, current pre-integration HEAD `4409d7ee6f202773753ae00ae50daca1b1f71c81`

## Scope

Connect the existing Cloud Reranker foundation to the production assistant retrieval path. This task does not add a new authorization mechanism, Provider protocol, tokenizer, database schema, task-selection model, settings page or Local runtime.

Allowed new files:
- `lib/services/ai_cloud_reranker_app_integration.dart`
- this task card

Modified existing files:
- `lib/services/assistant_knowledge_context.dart`
- `lib/screens/local_ai_interview_screen.dart`
- `test/assistant_knowledge_context_test.dart`
- `test/local_ai_interview_screen_test.dart`
- `.reuse/dep5`, Fork inventory JSON/summary and the shared execution ledger

## Runtime contract

- Only an explicit, enabled Cloud `reranking` TaskModelSelection is eligible. An absent selection or explicit `deterministic_unconfigured` retains the exact existing App ranking path.
- Explicit Local selection, invalid configuration, disabled model, unknown/mismatched tokenizer identity, missing provider consent, missing `ai_access`, disabled AI, Gateway failure, transport/parse error or invalid response must fail closed. No Local/Cloud/provider fallback, retry, replay or silent deterministic success is allowed after an explicit Cloud selection fails.
- Reuse the single `AiRuntimeAccessCoordinator`, `AiModelGateway`, Credential Vault, existing Provider-consent repository, ordered-candidate-ID adapter, request builder and pinned exact `cl100k_base` counter. No task-specific entitlement gate is introduced.
- The App applies its current source limits and hybrid KEEP/DROP decisions before building the request. Only that bounded retained CandidateEvidence set is reranked.
- The Provider receives the current user-authored turn as query, temporary request-local candidate IDs, titles and excerpts. It does not receive sourceId/evidenceId, local paths/URIs, source verification metadata, user identity or conversation/session identifiers. Provider-level `userText` and `knowledge` consent are both required.
- The response must be a complete, unique permutation of the exact submitted IDs. App maps the result back to the original CandidateEvidence objects; source identity, local backlinks, sourceVersion and verificationStatus remain unchanged. Scores are not exposed as confidence and UNKNOWN is never promoted.
- A missing Reranker selection preserves existing deterministic ranking exactly. Reranker failure remains an explicit retrieval failure and stops the assistant turn before text-generation inference.

## Acceptance

1. App composition resolves only the persisted explicit Cloud Reranker task and binds the exact selected Provider/Model/tokenizer tuple.
2. Authorization and both Provider-consent scopes are rechecked through the existing Gateway/invocation contract.
3. Only the current authored turn is passed as query; history-enriched retrieval text remains local.
4. Candidate count/token budget and response permutation are enforced; original evidence objects and provenance are retained.
5. No-selection golden behavior is unchanged; configured failure cannot be represented as a successful fallback.
6. Exact Tokenizer binding regression rejects reuse when Provider ID/Base URL/adapter protocol or ModelConfig ID/API protocol/model identifier/fingerprint differs.
7. Focused builder/widget tests, all five repository PR gates on the exact final HEAD, and post-merge master Push CI pass.
8. Find N2 Reranker execution is a separate Local device acceptance. Until a real device TRACE binds device, build SHA, model manifest/SHA and backend, it remains LOCAL ONLY / MISSING / UNKNOWN.

## Non-goals

- No Local Reranker implementation or Find N2 runtime claim.
- No live Provider interoperability claim without a real endpoint run.
- No settings UI, authorization, Provider/Model schema, migration or `nihaisha.db` change.
- No weakening/deletion/skipping of existing tests or privacy/consent checks.


## Follow-up correction — explicit selection cancellation (2026-12-08)

- The Assistant may retain an already-created Cloud Reranker App integration across turns. Each rerank call re-reads the persisted task selection.
- When the user explicitly changes the slot to `deterministic_unconfigured` (or removes the row), the integration returns `null`; the existing `AssistantKnowledgeContextBuilder` preserves its deterministic evidence order for that turn.
- An explicit Local selection, invalid/unavailable selection, access failure, consent failure, token-budget failure or Provider failure still remains an error. A single Cloud failure is never translated into user cancellation or deterministic success.
- No new runtime, selection state, Provider, Gateway, authorization mechanism, database schema or user-facing feature is introduced.
- Implementation branch: `fix/cloud-reranker-selection-cancel-restack-20261208`, based on `master@e120f546a1362858846fd50c2580142a6853b163`. Focused regression reuses the existing App integration fixture and verifies no second HTTP request is sent after cancellation.
