# AI-EMBEDDING-INDEX-BUILD-20261204 - Stage 7 Batch 5

> Status: IN_PROGRESS / deterministic generation builder implemented; exact-HEAD CI pending
> Owner: Remote (service, adapter contract, tests, task card, DEP5/Fork inventory, PR and CI); Local (Find N2 device TRACE only)
> Base: master@b0da6b123652c3cb95f613829efa7db1b8f5e591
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
