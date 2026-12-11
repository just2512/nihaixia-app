# AI-EMBEDDING-INDEX-BUILD-20261204 - Stage 7 Batch 5

> Status: IN_PROGRESS / deterministic generation builder implemented; exact-HEAD CI pending
> Owner: Remote (service, adapter contract, tests, task card, DEP5/Fork inventory, PR and CI); Local (Find N2 device TRACE only)
> Base: master@132eacbe03465263d170d3a120edbcee4e8f212d
> Depends on: merged Stage 7 Batch 2 VectorIndexStore, Batch 3 deterministic chunker, Batch 4 cosine ranker, and merged Cloud Embedding Adapter
> Plan: docs/ai-local-cloud-model-development-plan.md §§13.4, 14 Stage 7, 14.1, 14.2, 15

## Scope

Add the deterministic orchestration step from App-owned source snapshots through the existing chunker, exact-token counter, explicitly selected Cloud Embedding invocation, VectorIndexStore staging, manifest sealing and atomic activation.

This is a bounded Stage 7 build slice. It does not change the default retrieval path or invent a source reader.

## Owned paths

- lib/services/ai_embedding_index_build_service.dart
- lib/services/ai_cloud_embedding_adapter.dart
- test/ai_embedding_index_build_service_test.dart
- test/ai_cloud_embedding_adapter_test.dart
- docs/tasks/AI-EMBEDDING-INDEX-BUILD-20261204.md
- Exact registration of the new service, test and task card in .reuse/dep5 and both Fork License inventory reports.

No changes to DatabaseHelper/schema, AiVectorIndexStore, AiEmbeddingChunker, AiVectorSimilaritySearch, AssistantKnowledgeContext, source readers, CandidateEvidence, UI, Native runtime or Local device handoff.

## Contract

- The caller supplies already resolved AiEmbeddingSourceDocument snapshots. Source catalog discovery and source-text hydration remain separate Core-2 work.
- Source IDs must be unique within a generation. The generation sourceSnapshotHash is a deterministic SHA-256 over the sorted sourceId/sourceVersion/per-source-snapshot-hash manifest.
- Chunking uses the existing AiEmbeddingChunker and its explicit chunkingVersion. Source text is not trimmed, normalized, or persisted in the vector table.
- AiEmbeddingTokenCounter must declare the exact tokenizerId and tokenizerRevision pinned in the selected ModelConfig. No character-to-token estimate or default tokenizer exists.
- The selected Cloud Embedding model must have explicit, non-UNKNOWN modelFingerprint, tokenizer identity, dimension, normalization, maxInputTokens and maxBatchItems. Missing identity fails before a generation is created.
- Each batch is sent through AiCloudEmbeddingInvocationService with dataScope=knowledge. Provider consent and AiModelGateway remain mandatory.
- AiCloudEmbeddingRequest carries an immutable expected model-space identity, including Provider ID/base URL/protocol adapter and ModelConfig ID/API protocol/model identifier/fingerprint/dimension/normalization/tokenizer/limits. The invocation service checks it before consent; the Gateway-dispatched adapter checks it again against the resolved Provider/Model before HTTP. A changed selection fails closed.
- Per-input token counts must be positive and not exceed maxInputTokens. Batch size cannot exceed maxBatchItems.
- A Provider response without an explicit matching reported model remains UNKNOWN and cannot be written into an activatable generation.
- Every batch is persisted only to BUILDING. The complete vector manifest is sealed through AiVectorIndexStore.computeManifestChecksum, then the existing store atomically promotes the generation. Any failed batch/validation marks the staged generation FAILED and leaves the previous ACTIVE generation queryable.
- No retry, Provider/runtime fallback, alternate Cloud Provider, or silent deterministic success is added.

## Automated coverage

- Successful multi-batch build, exact model identity propagation, knowledge-scope dispatch, deterministic source snapshot hash and active-generation replacement.
- Missing/UNKNOWN model fingerprint, tokenizer mismatch, token-limit violation and duplicate source ID fail before persistence/dispatch as appropriate.
- Missing Provider-reported model identity and a later-batch failure mark the staged generation FAILED while preserving the previous ACTIVE generation.
- Cloud Embedding adapter/invocation regressions prove model-space drift is rejected before consent/HTTP dispatch.

## Explicit exclusions

- No production source catalog is added; the caller still supplies source documents from an App-owned reader.
- No query embedding, source hydration, vector candidate conversion, AssistantKnowledgeContext or default retrieval path is connected.
- No actual Provider account E2E, model-space equivalence claim, retrieval-quality claim or Find N2 runtime result is made.
- The Local Embedding runtime remains separate; this batch explicitly exercises the Cloud Embedding invocation path only.

## Acceptance

- Run the focused FFI-backed builder tests and Cloud Embedding adapter tests.
- Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License must all report SUCCESS on the exact final PR HEAD. SKIPPED is not PASS.
- After merge, verify master Push CI.
- Source reader/Core-2 retrieval integration remains the next bounded Stage 7 batch. Find N2 remains LOCAL ONLY / MISSING / UNKNOWN until actual device TRACE.


## CI correction from exact failing HEAD (2026-12-04)

- Superseded failing PR HEAD: `222e724af83c435475b4a78bb788d57e03a00745`. Its Branch validation and Flutter regression failed; Android arm64 CI verification succeeded; PR required gate failed as a consequence; Fork License succeeded.
- Static analysis identified a redundant non-null assertion in `AiCloudEmbeddingModelIdentity.fromResolved` and an unused optional tokenizer-revision test parameter. The assertion is removed; tokenizer-revision drift now has an explicit regression test.
- The Cloud Embedding adapter regression incorrectly matched the returned `Future` as if it were the thrown exception. It now uses `throwsA(...)`, preserving the negative HTTP-dispatch assertion.
- No tests, thresholds, or gate requirements were removed or relaxed. All five gates must run against the updated final PR HEAD; prior SHA results do not transfer.

## 2026-12-07 Local Embedding generation + Assistant query integration

- **Task extension:** `AI-LOCAL-EMBEDDING-ASSISTANT-RETRIEVAL-20261207`; this is a Stage 5 Local runtime → Stage 7 existing index/Core-2 wiring slice, not a second index architecture.
- **Code baseline:** `master@2fa1625158f332171d613fcd561d2ed16d8c7e9b`. Implementation is being delivered in PR #788 on one independent branch. No DB schema change or new index store is introduced.
- **Existing components reused:** `AiLocalEmbeddingGatewayAdapter`, the exact `AiLocalEmbeddingGemmaSentencePieceTokenCounter`, `AiTaskModelResolver`, the single `AiModelGateway`, `AiEmbeddingChunker`, `AiVectorIndexStore`, generation checksum/atomic activation, `AiVectorSimilaritySearch`, `AiEmbeddingCandidateEvidenceMapper`, `AiEmbeddingClassicSourceCatalog`, and the existing Assistant `AiCloudEmbeddingAppRetrieval` entry point (extended to support the explicitly selected Local runtime).
- **Build contract:** Local identity is pinned to the explicit embedding TaskSelection, enabled Local ModelConfig, installed Local asset ID/SHA, model revision, SentencePiece tokenizer ID/revision, dimension, normalization, max input and batch limits. The Builder counts the exact `title: none | text: ...` model input, dispatches document-purpose batches through the existing Gateway, validates response asset/model-space identity, finite vector values and L2 normalization, then stages and atomically activates the same VectorIndexStore generation. Any identity drift or failed batch leaves the prior ACTIVE generation untouched.
- **Query contract:** The query path counts the exact `task: search result | query: ...` input and invokes the same Gateway with query purpose. It requires an ACTIVE generation matching the exact Local model-space identity and current source snapshot, validates one returned vector and normalization, then uses the existing cosine ranker and source mapper. CandidateEvidence retains local source IDs, backlinks and verification state; vector similarity does not promote `UNKNOWN`.
- **App contract:** With no explicit Embedding task selection or explicit `deterministic_unconfigured`, the legacy deterministic retrieval path is unchanged. With explicit Local selection, the App synchronizes the existing Native access gate, verifies the installed asset and tokenizer, builds a missing/stale Local generation from the existing source catalog, then runs Local query retrieval. No Cloud Provider, HTTP transport, consent or automatic fallback is used for this Local branch. If the Local gate, model, tokenizer, index build or query fails, the retrieval fails closed and the current answer is not silently routed to Cloud.
- **Changed production/test paths:** `lib/services/ai_embedding_index_build_service.dart`, `lib/services/ai_cloud_embedding_vector_retrieval_service.dart`, `lib/services/ai_cloud_embedding_app_retrieval.dart`, `lib/screens/local_ai_interview_screen.dart`; focused tests in the corresponding Builder, vector retrieval, App retrieval and Assistant screen test files.
- **Product boundary:** no new settings UI, model/provider registry, Provider/Vault/Gateway, DB migration, image/audio behavior or user feature entry is added. Local Reranker remains a separate MISSING/UNKNOWN task and is not simulated by Embedding.
- **Acceptance:** exact PR HEAD must pass all five §15 CI gates; after merge, verify Push CI on the actual master SHA. Find N2 final App-path Local Embedding TRACE, repeated-call resource use and real latency remain LOCAL ONLY / MISSING / UNKNOWN until Local runs the installed package and exact model SHA on the device. CI does not replace that evidence.


## 2026-12-11 First-answer path: defer fixed Local Embedding setup and full index construction

This extension supersedes the earlier exclusion that kept the existing Assistant retrieval entry point unchanged. The user-visible requirement is that the first answer must not wait for EmbeddingGemma provisioning, tokenizer initialization, full source-catalog loading, or full-corpus vector construction.

- The current Assistant turn stays on the existing classic retrieval/evidence path. The first turn does not create the Local Embedding App retrieval runtime and does not dispatch an Embedding query while the full index is absent or stale.
- Only after the current Assistant turn has completed its E4B/Cloud generation, persistence and final-render path does the App initialize the fixed Local Embedding runtime. The existing Pro `ai_access` and global-AI gates remain mandatory; without access the existing deterministic/Legacy retrieval path remains in use and no model download/load/inference is started.
- App-managed provisioning remains pinned to the §218 EmbeddingGemma 2 Text 270M asset and existing tokenizer/model-space identity. The user still does not select, import, or configure an Embedding model or token limit.
- After the current turn, the App checks the active generation against model fingerprint, dimension, normalization, tokenizer identity/revision, chunking version and source snapshot. A matching ACTIVE generation is reused. A missing/stale generation is queued and started after the answer, using the existing `AiEmbeddingIndexBuildService` and `AiVectorIndexStore` staged-generation/atomic-activation contract.
- While preparation or generation is pending, each subsequent question continues through the existing classic retrieval path. Only after the exact generation becomes ACTIVE do subsequent turns use Local query embedding and vector retrieval. No Cloud Embedding replacement or silent model fallback is introduced.
- The Assistant shows preparation, Embedding completed/total batches, sealing, completion and failure. The batch count is authoritative progress; no remaining-time estimate is claimed until measured on Find N2.
- A failed/incomplete generation cannot become ACTIVE. The previous ACTIVE generation remains available. The failure remains visible, and a later turn re-evaluates the prerequisites without adding a new retry loop or alternate model.

No new model, Reranker, database schema, provider/configuration surface, entitlement, fallback, Native dispatch type or product entry point is added. Local ranking remains `SourceAwareLegacyEvidenceRanker`.
