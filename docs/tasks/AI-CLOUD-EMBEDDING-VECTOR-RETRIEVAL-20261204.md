# AI-CLOUD-EMBEDDING-VECTOR-RETRIEVAL-20261204 - Stage 7 Batch 8

> Status: IN_PROGRESS / isolated Cloud query orchestration implemented; exact-HEAD CI pending
> Owner: Remote (query service, tests, task card, PR and CI); Local (Find N2 device execution only)
> Base: `master@b2ac7710bcdd4e1c4bd0f74da22c948aab53a77e` (post-PR #707 squash merge)
> Branch: `feat/ai-cloud-embedding-vector-query-master-20261204`
> Plan: `docs/ai-local-cloud-model-development-plan.md` ??5, 7.1, 7.3 steps 1-8, 13.4, 14 Stage 7, 15

## Scope

Compose the existing explicit Cloud Embedding selection/invocation, ACTIVE-generation snapshot, current local source catalog, deterministic chunking, exact query token counter, cosine search and Stage 7 Batch 7 CandidateEvidence mapper into one isolated query service. This batch still does not register a production App call site or alter default retrieval.

## Owned paths

- `lib/services/ai_cloud_embedding_vector_retrieval_service.dart`
- `test/ai_cloud_embedding_vector_retrieval_service_test.dart`
- `docs/tasks/AI-CLOUD-EMBEDDING-VECTOR-RETRIEVAL-20261204.md`

The branch is stacked on #707 because it consumes that PR's strict source-to-evidence mapper; it does not modify any path owned by #707 or #706.

## Call contract

1. Resolve only `taskKey=embedding` at call time and require an explicit, enabled Cloud model with complete fingerprint, dimension, normalization and tokenizer identity.
2. Load only the current ACTIVE generation. If none exists, return MISSING without dispatching a Cloud request.
3. Require exact generation/modelConfigId, fingerprint, dimension, normalization, tokenizer ID/revision and chunkingVersion equality.
4. Load the complete current local source catalog, recompute the canonical source-inventory hash and rebuild the exact current chunks. A stale inventory refuses the query before any network request.
5. Count the query with the injected exact tokenizer; tokenizer identity must equal the selected model's identity, and input budget must be within the selected ModelConfig limit.
6. Dispatch exactly one query string using `AiCloudEmbeddingInvocationService` with `dataScope=userText` and a pinned `expectedModelIdentity`. The service re-resolves selection and relies on Gateway for ai_access, entitlement, AI switch, credential and adapter checks. No candidate excerpts or indexed knowledge are sent to Cloud.
7. Require provider-reported model identity, response count, dimension, normalization and finite vector values to match the selected vector space. Missing model identity remains UNKNOWN and is rejected for query use.
8. Run cosine search only against that one ACTIVE snapshot, then pass ranked records and the current local chunks to Batch 7 Mapper. Mapper preserves sourceVersion/locators and keeps `verificationStatus=UNKNOWN` unless a source catalog later exposes an explicit status.

## Explicit exclusions

- No local runtime branch or automatic Cloud/Local fallback. This is an explicit Cloud query service only.
- No change to `AssistantKnowledgeContext`, `SourceAwareLegacyEvidenceRanker`, default App query composition, UI, database schema, source caps, score threshold or retrieval fusion.
- No Reranker call, Provider request retry or silent deterministic fallback.
- The actual query tokenizer remains caller-supplied; missing/mismatched tokenizer identity or counts fail closed. This PR does not invent a tokenizer implementation.
- Stage 5 Find N2 Local Embedding engine remains OBSERVED / PASS 6/6 on the recorded tested code/APK/model hashes; this service, Cloud query path and Local Reranker have no new device PASS claim.

## Automated coverage

- Query-only Cloud dispatch with userText consent, pinned selected model and no source excerpts in the request.
- Missing ACTIVE generation returns MISSING without network dispatch.
- Reject Local/deterministic/unconfigured selection, model-space/tokenizer/chunking mismatch, stale source inventory and query token overflow before dispatch.
- Reject missing/mismatched provider-reported model, response count, dimension, normalization and non-finite vector outputs.
- Consent/invocation errors propagate; no auto fallback or ranking success is fabricated.
- Ranked CandidateEvidence retains exact sourceVersion, local backlink, UNKNOWN verification state and vector retrieval tags.

## Acceptance

- Exact targeted Flutter tests/analyzer and all five required PR gates must pass on the final PR HEAD. SKIPPED is not PASS.
- PR #707 has been squash-merged into the base recorded above. This branch was rebuilt from that exact master SHA by cherry-picking only Batch 8 commit `e51e022051abe59f1cb878120079be885125a125`; its diff contains only this task card, query service and focused test. All five gates must pass on this clean master-based PR HEAD.
- No App production call site or Find N2 device query-path result is claimed.
