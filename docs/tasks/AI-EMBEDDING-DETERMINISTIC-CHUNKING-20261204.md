# AI-EMBEDDING-DETERMINISTIC-CHUNKING-20261204 — Stage 7 Batch 3

> Status: IN_PROGRESS / source chunking, VectorIndexStore projection and current license inventory registered; exact-HEAD CI pending
> Owner: Remote (service, tests, task card, DEP5/Fork inventory, PR and CI)
> Baseline: master `10caed73d8856b157e4e81cb5a78206ee5b296c5` (post-#693 VectorIndexStore merge)
> Plan: `docs/ai-local-cloud-model-development-plan.md` §§13.4, 14 Stage 7, 14.1

## Scope

Close the explicit Stage 7 gap: `AiEmbeddingChunkIdentity` hashes an already segmented chunk but does not segment source text. This batch adds deterministic UTF-16-boundary segmentation, a source snapshot hash and a typed projection into the existing `AiVectorIndexStore` record contract.

## Owned paths

- `lib/services/ai_embedding_chunker.dart`
- `test/ai_embedding_chunker_test.dart`
- `docs/tasks/AI-EMBEDDING-DETERMINISTIC-CHUNKING-20261204.md`
- All three new paths are registered in .reuse/dep5 and both Fork License inventory formats on the current master-based PR branch; the exact-HEAD Fork License gate must still rerun.

## Behavior

- Source metadata includes sourceId, sourceVersion, materialKind, title, sourceKey/sourceLabel, optional assetId/chapterPath, backlink availability and completeness.
- The snapshot SHA-256 covers the exact source text plus all source identity/projection fields.
- The chunker does not resolve source records, normalize text, infer completeness, count tokenizer tokens or invoke an embedding model.
- Default strategy is `paragraph-boundary-v1`. It prefers newline/sentence punctuation in the latter half of a chunk, then uses a hard boundary.
- The size unit is UTF-16 code units, not model tokens. Surrogate pairs and CRLF pairs are not split.
- Chunks preserve exact content, contiguous source offsets and stable chunk identities. Each chunk can map its source metadata and caller-supplied vector into `AiEmbeddingVectorRecord`.
- Invalid/blank metadata, an unavailable backlink marked present and a whitespace-only oversized run fail closed.

## Explicit exclusions

- No production source reader or default retrieval path is wired to the chunker in this batch.
- No cloud/local embedding request, vector write, generation activation or similarity search is invoked.
- No `AssistantKnowledgeContext` or existing evidence pipeline is changed.
- No tokenizer budget, model fingerprint, output dimension, normalization or model quality is inferred.
- Source verification status is not synthesized. A later Core-2 integration must resolve it from the authoritative source record and preserve existing retrieval ordering/golden behavior.
- Find N2 runtime behavior remains Local-only evidence.

## Acceptance

- Run the focused tests, Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License on the exact final PR HEAD. SKIPPED is not PASS.
- Prove exact text reconstruction, stable IDs, sourceVersion/backlink/completeness snapshot projection and current golden retrieval regressions before any default-path enablement.
- Verify Push CI after merge. Device status remains UNKNOWN until actual Find N2 TRACE.
