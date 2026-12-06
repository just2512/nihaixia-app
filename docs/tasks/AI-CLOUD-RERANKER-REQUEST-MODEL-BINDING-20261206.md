# AI-CLOUD-RERANKER-REQUEST-MODEL-BINDING-20261206

> Status: core binding fix merged by PR #726; full-field no-dispatch regression added in this follow-up PR; exact-HEAD CI pending
> Base: master@48a9980f48b30bb14d67260cf0a49d5888d88b00
> Branch: test/ai-cloud-reranker-binding-coverage-20261206
> Owner: Remote owns code, tests, task card, Fork inventory/DEP5, PR and CI. Local owns Find N2 device TRACE only.
> Plan: docs/ai-local-cloud-model-development-plan.md Sections 8, 9, 13 and 14 Stage 6

## Problem

The App request builder counts tokens and projects candidate text against one exact Provider/Model/tokenizer binding. The subsequent invocation service resolves the persisted Reranker selection again. A Provider base URL, protocol, model identifier or fingerprint can change between request preparation and the Gateway's final adapter resolution while retaining the same Provider ID and ModelConfig ID.

The Gateway's expected Provider/ModelConfig IDs alone do not prove that the prepared token counts and payload were built for the exact configuration used by the final adapter.

## Implementation

- Add the immutable AiTokenizerModelBinding snapshot to AiCloudRerankerRequest as App-local request metadata.
- AiCloudRerankerRequestBuilder binds the exact selection that was used by the pinned CL100K counter.
- AiOrderedCandidateIdsRerankerAdapter reconstructs the binding from the actual AiResolvedTaskModel supplied by the Gateway and compares every binding field before payload serialization/HTTP dispatch.
- Any missing or changed binding returns AI_CLOUD_RERANKER_MODEL_BINDING_CHANGED and sends no HTTP request.
- The binding is never serialized to the Provider. The wire payload remains exactly model, query, and request-local candidates.
- Existing authorization, consent, credential, routing and Gateway boundaries remain unchanged. No Local/Cloud/provider fallback, retry, replay, schema or UI change is introduced.

## Regression

- Builder test proves the prepared request retains the full binding used for token counting.
- Adapter test pins a request and then simulates changed Provider ID, ModelConfig ID, Provider base URL, model identifier, model fingerprint, tokenizer ID and tokenizer revision. Every variant must fail before the HTTP client is called.
- Existing request projection, budget, response permutation, consent and Gateway tests remain enabled and unchanged except that request fixtures now include an explicit binding.

## Owned paths

- lib/services/ai_cloud_reranker_adapter.dart
- lib/services/ai_cloud_reranker_request_builder.dart
- test/ai_cloud_reranker_adapter_test.dart
- test/ai_cloud_reranker_request_builder_test.dart
- docs/tasks/AI-CLOUD-RERANKER-REQUEST-MODEL-BINDING-20261206.md
- .reuse/dep5
- docs/fork-license-file-inventory.json
- docs/fork-license-file-inventory.md

No changes to lib/screens/local_ai_interview_screen.dart, lib/services/assistant_knowledge_context.dart, lib/services/ai_model_gateway.dart, database schema, Settings UI, or Local Native/Find N2 code.

## Acceptance

1. Exact request-builder/adapter regressions pass on the final PR SHA.
2. git show --check and tool/check_fork_license_inventory.py pass.
3. Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License are all SUCCESS on the exact final PR SHA. SKIPPED/CANCELLED is not PASS.
4. After merge, verify master Push CI on the actual merge SHA.
5. No Live Provider or Find N2 Reranker execution is claimed. Device runtime stays LOCAL ONLY / MISSING / UNKNOWN until Local records a real TRACE bound to source/package/model hashes.

## Follow-up regression coverage

- The first merged patch proved Provider base URL, model identifier and model fingerprint drift. This follow-up expands the same no-dispatch adapter regression to Provider ID, ModelConfig ID, tokenizer ID and tokenizer revision as well.
- The test keeps the prepared request immutable and verifies the HTTP transport receives zero calls for every changed binding field.
- This is test-only hardening. It does not change runtime behavior, Provider payload, consent, Gateway, schema, Settings UI or Local device code.
