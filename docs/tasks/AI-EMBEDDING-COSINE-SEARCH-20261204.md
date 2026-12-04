# AI-EMBEDDING-COSINE-SEARCH-20261204 — Stage 7 Batch 4

> Status: IN_PROGRESS / pure ACTIVE-generation cosine ranker implemented; exact-HEAD CI pending
> Owner: Remote (service, tests, task card, DEP5/Fork inventory, PR and CI)
> Baseline: PR #696 HEAD f424516af96f194c73acbf35095afd7f2166c66d (Stage 7 deterministic chunking)
> Plan: docs/ai-local-cloud-model-development-plan.md §§13.4, 14 Stage 7, 14.1, 15

## Scope

Implement the isolated query-side similarity calculation for one already-loaded AiActiveEmbeddingIndexSnapshot. This batch does not change AiVectorIndexStore or the existing retrieval/Core-2 path.

## Owned paths

- lib/services/ai_vector_similarity_search.dart
- test/ai_vector_similarity_search_test.dart
- docs/tasks/AI-EMBEDDING-COSINE-SEARCH-20261204.md
- .reuse/dep5
- docs/fork-license-file-inventory.json
- docs/fork-license-file-inventory.md

## Contract

- Only a snapshot whose generation status is ACTIVE is accepted.
- Query model fingerprint, vector dimension and normalization must exactly match the generation. Missing/UNKNOWN or mismatched identity fails closed.
- Query and stored vectors are rounded to IEEE-754 Float32 before scoring, matching the precision persisted by VectorIndexStore.
- Non-finite, Float32-overflow, zero-norm, dimension mismatch, duplicate chunk ID and invalid L2 normalization inputs in both query and stored vectors are rejected.
- Cosine similarity is an internal ranking score, not confidence. Original sourceId, sourceVersion, chunkId, title, backlink and completeness metadata are returned unchanged.
- Sorting is descending cosine similarity with deterministic sourceId/sourceVersion/chunkId tie-breakers; topK is applied after sorting.
- The store's atomic loadActiveSnapshot() remains the required production source of a single-generation snapshot.

## Exclusions

- No query embedding Adapter invocation or production query-model selection is added.
- No source-text hydration or verification-status inference is added.
- No AssistantKnowledgeContext, CandidateEvidence, deterministic evidence pipeline, legacy retrieval, or default app path is changed.
- This ranker does not generate or infer a model fingerprint. The separate Stage 5 Local Embedding engine has OBSERVED / PASS (6/6), including dimension 768 and L2 normalization; that TRACE does not validate the vector index/query path or this ranker on Find N2.
- The current adapter must supply exact, evidenced model fingerprint/dimension/normalization before this ranker is invoked.

## Acceptance

- Focused unit tests plus Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License must pass on the exact final PR HEAD. SKIPPED is not PASS.
- After upstream PR #689/#696 prerequisites land, rebase this stacked PR to current master and rerun all five gates.
- Existing retrieval golden snapshot remains unchanged because no existing retrieval path is called.
- Stage 5 Local Embedding engine: OBSERVED / PASS (6/6) at `docs/evidence/find-n2-embedding-trace-20261204.md`; production query/vector retrieval remains LOCAL ONLY / NOT RUN, and Local Reranker remains MISSING / UNKNOWN.
