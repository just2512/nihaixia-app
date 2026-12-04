# AI-CLOUD-RERANKER-20261202 — Stage 6 Cloud Reranker Adapter

> Status: IN_PROGRESS / protocol adapter + Gateway invocation composition
> Owner: Remote
> Base: master `f424516af96f194c73acbf35095afd7f2166c66d`
> Branch: `feat/ai-cloud-reranker-gateway-invocation-20261204`
> Plan: `docs/ai-local-cloud-model-development-plan.md` §8, §13.5, §14, §14.1, §15

## 1. Goal and dependency boundary

Implement one isolated cloud Reranker adapter for an explicitly configured provider protocol. It accepts only the current request's bounded query and CandidateEvidence projections, and returns a complete ordered list of the supplied temporary candidate IDs.

This batch is independent of Stage 3 text generation, Stage 5 local runtime and Stage 7 VectorIndexStore integration. It reuses the existing AiHttpTransport, AiResolvedTaskModel, AiModelTaskAdapter, ProviderConfig and ModelConfig contracts. It does not register the adapter in the app Gateway or claim an end-to-end retrieval path. Stage 2 authorization/Gateway integration remains owned by its existing task/PR.

## 2. Owned paths

Remote owns exactly:
- `lib/services/ai_cloud_reranker_adapter.dart`
- `test/ai_cloud_reranker_adapter_test.dart`
- `docs/tasks/AI-CLOUD-RERANKER-20261202.md`

No changes to shared DTOs, schema/migrations, `main.dart`, Gateway/Coordinator, VectorIndexStore, AssistantKnowledgeContext, legacy deterministic ranking, Local Native files, architecture docs, Remote ledger or Fork License metadata.

## 3. Explicit wire contract

- Adapter ID: `ordered-candidate-ids`; protocol ID: `ordered-candidate-ids-v1`.
- Endpoint: append `/rerank` to the configured HTTPS Base URL path.
- Request body contains only the exact selected model ID, query, and candidate projections `{id,title,text}`; no source IDs, local paths, file URIs, verification state, user/session IDs, scores or persisted identifiers.
- Candidate IDs are request-scoped opaque IDs. They must be non-empty and unique before dispatch.
- Exact tokenizer counts are supplied by the caller. Query + all candidate projection counts must fit the aggregate `maxInputTokens`; each candidate projection (title + text) must fit `maxCandidateTokens`; candidate count must fit `maxCandidates`. No character-based token estimates or adapter-side truncation. The adapter rejects over-budget requests rather than truncating evidence.
- Response JSON must be an object with `ordered_candidate_ids`, a string array that is a complete, unique permutation of the input IDs. Unknown, duplicate, missing, empty or malformed IDs are rejected.
- Provider scores and all additional response fields are ignored; the adapter returns IDs only and never returns or mutates CandidateEvidence/source metadata.
- No retry, redirect following, probing, model discovery, provider switching, fallback, or response-body/credential logging. HTTP failures expose stable status classes only.

## 4. Tests

Cover exact endpoint/model/query/candidate projection; arbitrary user provider/base path; insecure HTTP, embedded userinfo, query and fragment Base URL rejection by the shared provider contract; output permutation; wrong task/protocol/provider/model/credential rejection before dispatch; query/candidate/candidate-count limits; duplicate/empty input IDs; malformed JSON/schema; unknown/duplicate/missing/empty response IDs; HTTP status mapping without body leakage; redirect rejection; CR/LF credential header rejection before dispatch; and transport timeout/network error mapping where deterministic with the shared transport.

- Missing or whitespace-only credentials are rejected before HTTP dispatch; nonblank credential contents are passed unchanged. A focused test must include leading/trailing whitespace around a nonblank value and assert the Authorization header retains the exact original contents.

## 5. Explicit exclusions

No production Gateway adapter registration or app call-site, index generation, CandidateEvidence transformation, UI, database migration, real provider account E2E, Find N2 runtime, local Reranker or claims of retrieval improvement. Remote-owned Fork License inventory and DEP5 are intentionally untouched and must be registered by Remote before merge.

## 6. Acceptance

Keep the PR in Draft while production adapter registration and the App call site remain out of scope. Bind Branch validation (including changed tests), Flutter regression, Android arm64/JVM, PR required gate and Fork License to the exact final PR HEAD. No previous SHA status is inherited. Do not merge until all five gates are SUCCESS and Remote has registered the exact new paths. After merge, verify master Push CI. Device acceptance remains separate and UNKNOWN until Local supplies real Find N2 TRACE.


## Rebase closeout — 2026-12-02

Rebased from the prior Stage 6 baseline to the post-#662 master `9c478066886f0c6bc572f56abe354484fef8c60a`. The existing #662 license entries are retained from master; only the three exact Reranker task/source/test paths are added by this PR. Prior SHA CI evidence does not carry forward.


## 7. Gateway invocation and Provider consent composition — 2026-12-04

The same adapter module now contains `AiCloudRerankerInvocationService`:

- Resolves only the explicit `AiTaskKind.reranking` selection; it rejects missing, wrong-task, disabled and non-Cloud selections instead of switching runtime.
- Requires the selected Provider to be enabled and bound to the exact selected ModelConfig.
- Accepts only `ordered-candidate-ids` / `ordered-candidate-ids-v1` for both Provider adapter and model API/output protocol.
- Loads persisted consent for that exact Provider. Because a rerank request contains both the user's query and knowledge excerpts, both `allowUserText` and `allowKnowledge` must be true, and both consent Provider identifiers must equal the selected Provider ID.
- Dispatches only through `AiModelGateway.invoke`, pinning both Provider ID and ModelConfig ID. Gateway remains responsible for `ai_access`, the AI switch, Credential Vault, live selection revalidation and adapter dispatch.
- Requires an `AiCloudRerankerResponse`; it does not accept a text/embedding or arbitrary object as a valid rerank result. It does not read secrets, perform HTTP, retry, log payloads, alter CandidateEvidence or fall back to deterministic/local/other-provider execution.

### Added invocation tests

Seven tests cover exact Provider/Model pinning and request preservation, user-text consent, knowledge consent, absent/mismatched consent, unsupported protocol rejection before consent/dispatch, stable task-resolution failure and invalid Gateway result type. Existing wire-protocol tests are retained.

### Scope and remaining acceptance

- `AiCloudRerankerAdapter` is still not registered in the app's production Gateway composition and no App call site/UI invokes this service yet.
- No live provider account E2E, actual knowledge-retrieval integration, ranking behavior improvement or Find N2 local Reranker TRACE is claimed.
- The existing adapter, test and task-card paths were already present in DEP5 and the Fork License inventory; this batch changes no shared license metadata, AI execution ledger, schema, `AssistantKnowledgeContext`, `VectorIndexStore` or Native code.
- Local Find N2 evidence remains LOCAL ONLY / MISSING / UNKNOWN until an actual device TRACE.

All five CI gates must succeed on the exact final PR HEAD before merge; after merge, verify the exact master Push CI. Previous SHA results do not transfer.


## Current rebase closeout — 2026-12-04

The branch was rebased onto the exact current master baseline f424516af96f194c73acbf35095afd7f2166c66d after PR #689 merged. The 2026-12-04 commit SHA and prior-base CI evidence do not transfer; all five required gates must be green on the final PR head. The PR stays Draft because production Gateway adapter registration and the App invocation path remain unimplemented.


## Current master rebase — 2026-12-04

After PR #696 merged, this branch was rebased directly onto master@f424516af96f194c73acbf35095afd7f2166c66d. Prior-base CI evidence does not transfer. The PR remains Draft because production App Gateway adapter registration and the actual invocation call site are still not implemented. No App availability is claimed.
