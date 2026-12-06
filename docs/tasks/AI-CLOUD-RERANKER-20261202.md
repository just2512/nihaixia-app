# AI-CLOUD-RERANKER-20261202 ? Stage 6 Cloud Reranker Adapter + Invocation Foundation

> Status: Stage 6 Cloud adapter, consent/Gateway invocation, request projection and exact cl100k production counter implemented in PR #709; production App Gateway registration/callsite remains MISSING; exact-head five-gate CI pending
> Owner: Remote owns source, tests, task cards, DEP5/Fork inventory, ledger, PR and CI; Local owns Find N2 device TRACE only
> Base: master@2c100f1244a04ddc817d9888758ea88c1eae5997 (synchronized by merge d5c0096c176ac497040753f49ca0040f2d9405a8)
> Branch: feat/ai-cloud-reranker-pipeline-post-708-20261205
> Plan: `docs/ai-local-cloud-model-development-plan.md` sections 8, 13.5, 14 Stage 6, 14.1, 15

## Scope

Provide a bounded Cloud Reranker adapter and explicit invocation foundation, plus a privacy-safe request builder. The adapter consumes a selected Reranker model and a complete ordered list of temporary candidate IDs. It returns a complete permutation of those IDs only. The request builder maps local `CandidateEvidence` records to a Provider-safe projection and maps a valid response permutation back to the original local evidence objects.

## Wire and privacy contract

- Adapter ID: `ordered-candidate-ids`; protocol ID: `ordered-candidate-ids-v1`.
- Endpoint: append `/rerank` to the configured HTTPS Provider Base URL path.
- Provider request contains the exact selected model identifier, query and candidate projections `{id,title,text}` only. It never receives sourceId, evidenceId, local paths/backlinks, book/chapter locators, verification state, user/session/conversation IDs or local retrieval scores.
- Candidate request IDs are ordinal, request-scoped opaque IDs (`candidate-1`, ...), unique within one invocation.
- Response `ordered_candidate_ids` must be a complete, unique permutation of the request IDs. Unknown, duplicate, missing, empty or malformed IDs fail closed.
- Provider scores and unknown response fields are ignored. The adapter never constructs, rewrites or verifies source evidence.
- No retry, redirect following, probing, model discovery, provider switching, fallback or payload/credential logging.

## Exact token budget contract

- The adapter receives caller-supplied exact query and candidate token counts and checks aggregate `maxInputTokens`, per-candidate `maxCandidateTokens` and `maxCandidates`.
- `AiCloudRerankerRequestBuilder` requires an `AiRerankerTokenCounter` whose `tokenizerId` and `tokenizerRevision` exactly match the selected Reranker ModelConfig.
- Query and the exact `title + newline + excerpt` projection are counted by that counter. Character counts, another task's tokenizer and guessed estimates are prohibited.
- Missing/UNKNOWN/mismatched tokenizer identity, non-positive counts, tokenizer errors or any limit overflow rejects before invocation. No silent truncation, sampling, dropped evidence or fallback.
- The App-local mapping from temporary ID to original `CandidateEvidence` is immutable. A valid response reorders the exact original objects, preserving sourceVersion, verificationStatus, source identity and backlinks.

## Consent and Gateway invocation contract

- Resolve only the explicit `AiTaskKind.reranking` selection; reject absent, wrong-task, disabled, non-Cloud and non-explicit selection rather than switching runtime.
- Require the selected Provider to be enabled and bound to the exact ModelConfig.
- Require the exact `ordered-candidate-ids` / `ordered-candidate-ids-v1` adapter and output protocol.
- Persisted consent must match the selected Provider and allow both user text and knowledge excerpts.
- Dispatch through `AiModelGateway.invoke`, pinning Provider ID and ModelConfig ID. Gateway remains responsible for `ai_access`, global AI switch, Credential Vault and live selection revalidation.
- No invocation-layer secrets, direct HTTP, retries, payload logging or Local/other-Provider fallback.

## Owned code and regression coverage

- `lib/services/ai_cloud_reranker_adapter.dart`: wire adapter plus invocation service.
- `test/ai_cloud_reranker_adapter_test.dart`: protocol, validation, consent, Gateway pinning and failure behavior.
- `lib/services/ai_cloud_reranker_request_builder.dart`: exact token-count request projection and local evidence mapping.
- `test/ai_cloud_reranker_request_builder_test.dart`: 11 tests for privacy projection, tokenizer identity, explicit selection, Cloud/enabled model, candidate and token budgets, malformed response permutations and metadata preservation.

## Remaining gaps (do not mark completed)

- AiCl100kRerankerTokenCounter now implements the production request-builder counter contract using the pinned exact cl100k_base tokenizer. It requires one explicit, enabled Cloud Reranker selection and retains the complete Provider/model/protocol/fingerprint/tokenizer binding. Unknown or mismatched identity and reserved-token input fail closed; no estimate or fallback is used.
- The adapter is not registered in the production App Gateway composition and no `AssistantKnowledgeContextBuilder`/Local AI interview callsite invokes this service yet. This PR does not claim end-to-end Reranker availability or retrieval behavior change.
- No live Provider account E2E or Find N2 Local Reranker TRACE is claimed. Local Embedding Stage 5 is separately OBSERVED/PASS 6/6 in `docs/evidence/find-n2-embedding-trace-20261204.md`; Local Reranker remains LOCAL ONLY / MISSING / UNKNOWN.
- No default ranking, deterministic legacy retrieval, source cap, AssistantKnowledgeContext result shape, DB schema, UI, Local Native runtime or E4B path changes.

## Acceptance

Keep Draft while the production tokenizer, Gateway registration and real App callsite are absent. Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License must be SUCCESS on the exact final PR HEAD before any merge. SKIPPED is not PASS. After merge, verify master Push CI.


## Post-PR #708 clean baseline ? 2026-12-05

- Rebuilt from exact current master `9cd33b8b525d13ebef044d9e96cab54772c63445` after Cloud Embedding query orchestration PR #708 merged.
- The original Stage 6 commits were transplanted without force-updating the prior PR branch. Current branch: `feat/ai-cloud-reranker-pipeline-post-708-20261205`.
- The current branch contains only the Reranker adapter/invocation, exact request projection, focused tests and these task records; no Cloud Embedding query code is duplicated.
- All five required gates must be re-run on this new exact PR HEAD. Earlier PR #706 gate results are historical and do not authorize this rebased SHA.
- Keep Draft: production tokenizer registration and production App Gateway/call-site wiring remain MISSING. No end-to-end Reranker availability or Find N2 Reranker PASS is claimed.


## Post-PR #713 master synchronization ? 2026-12-05

- Refreshed from the actual latest master@2c100f1244a04ddc817d9888758ea88c1eae5997; merge commit: d5c0096c176ac497040753f49ca0040f2d9405a8.
- The merge retains the Stage 6 Reranker adapter/invocation and request builder, and also brings in the exact pinned cl100k tokenizer from merged PR #713. It adds no App Gateway registration or Local runtime.
- The request-builder, Provider/model binding and exact counter files are registered under the same Fork Commercial classification and DEP5 expression; the combined inventory checker verifies exact path/expression coverage (1,152 paths, 15 deletions).
- The exact counter implementation and its Builder integration regression are now included in this same PR #709 branch; the former PR #714 work is no longer a separate code dependency. Production Reranker App invocation remains unavailable until App Gateway registration and an actual assistant retrieval callsite are implemented.
- Five required gates must run on the new final PR HEAD; all prior #709/#706 results belong to older SHAs. No Find N2 Reranker device PASS is claimed.


## Post-counter integration in PR #709 ? 2026-12-05

- AiCl100kRerankerTokenCounter and its exact tokenizer rejection tests were transplanted from the #714 counter work onto this master-based PR branch as commits 656d04cc and 2ba9a321.
- The counter implements the existing AiRerankerTokenCounter contract and is bound to the complete immutable Cloud Provider/Model/tokenizer tuple. It does not change the request builder, adapter protocol, model schema or routing.
- ai_cl100k_reranker_token_counter_test.dart also exercises the production counter through the existing AiCloudRerankerRequestBuilder, proving the exact query and title/newline/excerpt counts flow through the interface and the resulting candidate mapping retains the original CandidateEvidence object.
- Combined Fork inventory is 1,152 paths (987 added, 165 modified, 15 deleted); the repository checker passes exact DEP5 path/expression coverage.
- The former PR #714 counter change is now part of PR #709's combined Stage 6 batch. Keep PR #709 Draft until the remaining App Gateway registration/callsite decision is resolved; do not represent the adapter/counter foundation as end-to-end production availability.
- All five mandatory checks must run on the exact final PR HEAD. No live Provider account E2E or Find N2 Local Reranker PASS is claimed.


## 2026-12-06 — manual real Provider E2E harness

The existing adapter test file now includes an opt-in live Provider test, registered only when `YANJI_CLOUD_RERANKER_E2E_CONFIRM=yes`. The manual-only hosted workflow injects the Provider configuration from Actions Secrets and checks out the exact requested target SHA.

The live test uses the pinned exact `cl100k_base` tokenizer for the query and each exact `title + newline + text` projection, sends one real `/rerank` request, and requires the response to be a complete, unique permutation of the two request-local candidate IDs. No source IDs, local paths, verification state or session identifiers are included in the request.

Required Actions Secrets:
- `YANJI_CLOUD_RERANKER_E2E_BASE_URL`
- `YANJI_CLOUD_RERANKER_E2E_API_KEY`
- `YANJI_CLOUD_RERANKER_E2E_MODEL_ID`
- `YANJI_CLOUD_RERANKER_E2E_MODEL_FINGERPRINT`
- `YANJI_CLOUD_RERANKER_E2E_MAX_INPUT_TOKENS`
- `YANJI_CLOUD_RERANKER_E2E_MAX_CANDIDATES`
- `YANJI_CLOUD_RERANKER_E2E_MAX_CANDIDATE_TOKENS`

This harness is adapter-level live Provider evidence only. The production App Gateway registration/callsite remains MISSING, and no Find N2 Local Reranker TRACE is claimed. Until the manual workflow succeeds on the exact target SHA, live Provider E2E remains MISSING/UNKNOWN.
