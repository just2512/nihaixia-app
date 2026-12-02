# AI-CLOUD-RERANKER-20261202 — Stage 6 Cloud Reranker Adapter

> Status: IN_PROGRESS / isolated protocol adapter implementation
> Owner: Remote
> Base: master `9c478066886f0c6bc572f56abe354484fef8c60a`
> Branch: `work/ai-cloud-reranker-adapter-master-8dcd6bb-20261202`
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

No Gateway registration, app call-site, index generation, CandidateEvidence transformation, UI, database migration, real provider account E2E, Find N2 runtime, local Reranker or claims of retrieval improvement. Remote-owned Fork License inventory and DEP5 are intentionally untouched and must be registered by Remote before merge.

## 6. Acceptance

Keep Draft. Bind Branch validation (including changed tests), Flutter regression, Android arm64/JVM, PR required gate and Fork License to the exact final PR HEAD. No previous SHA status is inherited. Do not merge until all five gates are SUCCESS and Remote has registered the exact new paths. After merge, verify master Push CI. Device acceptance remains separate and UNKNOWN until Local supplies real Find N2 TRACE.


## Rebase closeout — 2026-12-02

Rebased from the prior Stage 6 baseline to the post-#662 master `9c478066886f0c6bc572f56abe354484fef8c60a`. The existing #662 license entries are retained from master; only the three exact Reranker task/source/test paths are added by this PR. Prior SHA CI evidence does not carry forward.
