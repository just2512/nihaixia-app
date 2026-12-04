# AI-EMBEDDING-CANDIDATE-EVIDENCE-MAPPER-20261204 - Stage 7 Batch 7

> Status: IN_PROGRESS / isolated mapper and regression suite implemented; exact-HEAD CI pending
> Owner: Remote (mapper, source-snapshot hash contract, tests, task card, ledger, DEP5/Fork inventory, PR and CI); Local (Find N2 device execution only)
> Base: master@7586851012142863ed4399fc67929b7be6a9b384
> Dependencies: Stage 7 source catalog, deterministic chunker, active-generation store, cosine search and CandidateEvidence provenance DTO (#700, #702, #705)
> Plan: docs/ai-local-cloud-model-development-plan.md sections 7.2, 7.3 steps 5-8, 14 Stage 7 and 15

## Scope

Map already-ranked hits from one ACTIVE embedding generation into the existing CandidateEvidenceBatch DTO. This batch provides a strict pure projection seam only; it does not enable the production query path or change existing retrieval behavior.

## Owned paths

- lib/services/ai_embedding_candidate_evidence_mapper.dart
- lib/services/ai_embedding_chunker.dart - host the canonical source-inventory hash beside AiEmbeddingSourceDocument, shared by build and query-time freshness validation
- lib/services/ai_embedding_index_build_service.dart - reuse the shared source-inventory hash helper
- test/ai_embedding_candidate_evidence_mapper_test.dart
- docs/tasks/AI-EMBEDDING-CANDIDATE-EVIDENCE-MAPPER-20261204.md
- docs/tasks/AI-EMBEDDING-CLASSIC-SOURCE-CATALOG-20261204.md - correct Stage 5 device status after the committed 6/6 report
- docs/tasks/AI-EMBEDDING-COSINE-SEARCH-20261204.md - distinguish observed Local Embedding engine from untested vector query path
- .reuse/dep5
- docs/fork-license-file-inventory.json
- docs/fork-license-file-inventory.md
- docs/ai-modernization-execution-ledger.md

## Mapping contract

- Accept only an ACTIVE generation and ranked matches that are exact vector records from that snapshot.
- Require current source chunks to reproduce the generation source-inventory hash and chunkingVersion.
- Verify sourceId, sourceSnapshotHash, chunkingVersion, ordinal-derived chunkId, exact UTF-16 source slice and SHA-256 contentHash.
- Verify every vector record's sourceVersion, source identity, metadata, locator, contentCompleteness and vector dimension against the current chunk/source snapshot.
- Fail the entire projection on any stale/missing source, chunk, record, content hash, dimension, score or backlink. No silent dropping or fabricated source metadata.
- Preserve cosine rank order; cosine similarity remains a ranking score and is not exposed as confidence or a clinical/source-truth score.
- Construct CandidateEvidence with retrievalMethod=AI_EMBEDDING_VECTOR and matchBasis=EMBEDDING_SIMILARITY; sourceVersion comes from the exact vector record.
- Current ClassicSourceCatalog has no explicit verificationStatus field, so mapped candidates remain verificationStatus=UNKNOWN. No content completeness, index membership or TRACE result upgrades source verification.
- Preserve source asset/chapter locators. Asset paths must match the sourceId and localBacklink; Guji bookId/chapterIndex must parse from the canonical sourceId/chapterPath/backlink tuple.
- Return an immutable CandidateEvidenceBatch with a request-local evidenceId and exact derived queryId. Empty matches return MISSING with an explicit diagnostic.

## Explicit exclusions

- No App composition registration, query Embedding invocation, task resolver, Provider call, AI Gate change, UI or production call site.
- No default AssistantKnowledgeContext or Core-2 retrieval path change. Existing deterministic keyword/entity/structured retrieval and golden snapshots remain untouched.
- No change to SourceAwareLegacyEvidenceRanker policy. AI_EMBEDDING_VECTOR is not yet a registered production ranking policy; this mapper must not be fed into the existing ranker until that separate task is completed.
- No vector-store schema or migration, generation build/activation, cloud/local model choice, reranker or score threshold/fusion weight.
- The Local Find N2 Stage 5 Embedding engine is OBSERVED / PASS (6/6), recorded in docs/evidence/find-n2-embedding-trace-20261204.md. This report does not test this mapper, production scheduling, query retrieval, E4B or Local Reranker.
- Local Reranker remains LOCAL ONLY / MISSING / UNKNOWN. Release restoration remains blocked until the production license trust anchor and a current matching Release artifact are verified; no uninstall is authorized by this task.

## Automated coverage

- Exact lecture and Guji source mapping, sourceVersion, candidate identity and default UNKNOWN verification state.
- Ranked-order preservation with no score-as-confidence field.
- Empty-result MISSING state and derived-query provenance.
- Stale source snapshot/version, missing chunk, source-slice/contentHash mismatch, invalid chunk identity/chunkingVersion, missing/invalid backlink and invalid Guji locator.
- Foreign snapshot records, mismatched stored metadata, vector dimension/non-finite values, invalid cosine scores and duplicate IDs.
- Deterministic source snapshot hashing independent of source enumeration order and duplicate source rejection.

## Acceptance

- Local targeted Flutter test/analyze is executed if the connected workspace has Flutter/Dart; absence is recorded, not converted to PASS.
- Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License must all report SUCCESS on the exact final PR HEAD. SKIPPED is not PASS.
- Verify master Push CI after merge.
- No Find N2 result is claimed for this mapping code. Stage 5 engine TRACE remains OBSERVED / PASS 6/6 on its bound code/APK/model SHA; production retrieval and Local Reranker have separate gates.
