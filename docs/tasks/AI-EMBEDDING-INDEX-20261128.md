# AI-EMBEDDING-INDEX-20261128 — deterministic chunk identity sub-slice

> Status: IN_PROGRESS / IndexGeneration immutable domain model and lifecycle contract implemented; persistence and VectorIndexStore remain pending
> Owner: Remote (all repository code, tests, build, docs, DEP5/license inventory, PR and CI); Local (Find N2 device TRACE only)
> Base: master `a0d8a475d14ee6a14d4ebddfb5e617c28e24bf18`
> Branch: \`work/ai-embedding-chunk-identity-master-5bffdd8-20261203\`
> Plan: \`docs/ai-local-cloud-model-development-plan.md\` §§11, 12, 13.4, 14 Stage 7, 14.1, 14.2, 15

## This PR's bounded scope

Implement a deterministic identity contract for a chunk that has already been produced by an upstream source/chunking owner. It is the first isolated Stage 7 slice; it is not the VectorIndexStore, IndexGeneration persistence or Core-2 retrieval integration.

## Owned paths

- \`lib/models/ai_embedding_chunk_identity.dart\`
- \`test/ai_embedding_chunk_identity_test.dart\`
- \`docs/tasks/AI-EMBEDDING-INDEX-20261128.md\`
- Exact registration of those three new paths in \`.reuse/dep5\` and both Fork License inventory reports.

No changes to \`DatabaseHelper\`, schema version/migrations, \`AssistantKnowledgeContext\`, existing retrieval pipelines, Provider/Gateway/Adapter, Local runtime, Native code or Find N2 handoff.

## Contract

- \`contentHash\` is SHA-256 over the exact UTF-8 bytes of chunk content; this class never trims, normalizes or splits text.
- \`chunkId\` is a versioned SHA-256 over the canonical JSON tuple \`[schemaVersion, sourceId, sourceSnapshotHash, chunkingVersion, ordinal, contentHash]\`.
- Source snapshot hash must be a canonical lowercase 64-hex SHA-256; source ID and chunking version must be non-empty canonical values; ordinal must be non-negative; whitespace-only chunks are rejected.
- Chunk identity deliberately excludes embedding model fingerprint. The later IndexGeneration must bind modelConfigId/fingerprint, task, dimension, normalization and runtime/provider provenance, so a model change creates a distinct generation without pretending the source chunk itself changed.
- Exact byte identity means newline normalization and text segmentation are the responsibility of a separately versioned source/chunking step. This slice does not invent a tokenizer or character-to-token estimate.

## Tests

Eleven tests cover stable repeatability, exact UTF-8 content hash, source identity/snapshot/version/ordinal separation and invalid metadata/content rejection.

## Remaining Stage 7 work (not claimed complete)

1. Freeze and test chunk segmentation/source snapshot hashing against a real Core-2 source inventory and golden fixture.
2. Add IndexGeneration model and schema migration with source snapshot, model fingerprint, embedding dimension/normalization, chunking version, status and timestamps.
3. Add a VectorIndexStore with staged generation writes, integrity validation, atomic active-generation switch and rollback.
4. Connect AssistantKnowledgeContext to one active generation only, preserve existing sourceId/backlinks/verification metadata and keep current retrieval golden snapshots.
5. Prove crash, disk-full, source-change, model-change, stale-generation and rollback cases before enabling the new index in the default retrieval path.

## Acceptance

Keep Draft until Branch validation including this test, Flutter regression, Android arm64/JVM, PR required gate and Fork License all report SUCCESS on the exact final HEAD. No schema migration or retrieval path has been activated by this slice, so existing app retrieval behavior is unchanged. No Local device acceptance is claimed.


## Rebase after PR #672

- Updated base: `master@40fb8f227a76c4209f00f72ac60bff00830a57f4`, including the merged Gateway Provider/Model pin behavior.
- This PR remains a deterministic source-chunk identity slice only; no DatabaseHelper/schema migration, IndexGeneration table, VectorIndexStore, active-generation switch or Core-2 retrieval wiring was added.
- Shared DEP5 and Fork inventory were rebuilt from current master and extended only with the three paths owned by this PR.
- All five gates must be re-run on the final rebased HEAD; prior SHA results are historical only.


## Rebase after PR #673

- Updated base: `master@5523d9ae93888f368c6bd17b4a8a20c53cbbde57`, including Gateway Provider/Model pinning and generative Token budget preflight integration.
- This PR remains the deterministic source-chunk identity foundation only; it does not add DatabaseHelper/schema migration, IndexGeneration persistence, VectorIndexStore, active-generation switching or Core-2 retrieval wiring.
- Shared DEP5 and inventory reports were rebuilt from current master and extended only with the three files owned by this PR.
- All five gates must be re-run on this exact final HEAD; prior results are historical only.


## 2026-12-03 Stage 7 Batch 1 — immutable IndexGeneration domain model

Base: `master@a0d8a475d14ee6a14d4ebddfb5e617c28e24bf18`.

### Implemented

- Added `lib/models/ai_embedding_index_generation.dart` as an immutable, persistence-agnostic model. It freezes generationId, modelConfigId/modelFingerprint, vector dimension/normalization, paired tokenizerId/tokenizerRevision, chunkingVersion, canonical lowercase SHA-256 sourceSnapshotHash, indexSchemaVersion, status and UTC createdAt.
- Lifecycle transitions are explicit and fail closed: BUILDING -> VALIDATING -> ACTIVE; BUILDING/VALIDATING may become FAILED; ACTIVE may become RETIRED. EMPTY remains absence of a stored generation, not a persisted status.
- ACTIVE requires a concrete model fingerprint and pinned tokenizer identity; UNKNOWN or incomplete tokenizer identity cannot become ACTIVE.
- Added strict JSON serialization/deserialization and 15 focused tests for identity preservation, UTC timestamps, metadata validation, JSON round-trip, legal/illegal lifecycle transitions and activation preconditions.
- Added the new model and test to `.reuse/dep5` and both Fork License inventory formats.

### Deliberately not included in this slice

- No database schema/migration changes.
- No VectorIndexStore implementation, active-generation pointer, transaction, rollback or crash-recovery logic.
- No edits to shared `AssistantKnowledgeContext` or current Local/Cloud retrieval paths.

### Next batch

Define and migrate the durable IndexGeneration row schema, then implement staged-generation writes and atomic active-generation promotion in VectorIndexStore. The old ACTIVE generation must remain queryable while a new generation is BUILDING/VALIDATING. Add crash, disk-full, model-change, source-change and rollback tests before any retrieval integration.

Local Find N2 runtime/device acceptance remains LOCAL ONLY / UNKNOWN and is not inferred from this pure model test suite.