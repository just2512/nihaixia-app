# AI-EMBEDDING-INDEX-PERSISTENCE-20261204 — Stage 7 Batch 2

> Status: IN_PROGRESS / schema v10, generation/vector persistence and atomic activation implemented; exact-HEAD CI pending
> Owner: Remote (all repository code, tests, schema migration, docs, DEP5/license inventory, PR and CI); Local (Find N2 device TRACE only)
> Parent: PR #690 squash merge `9019d4398c663d864de4b37744c59712765241f3`
> Branch: `feat/ai-embedding-vector-index-store-v1-20261204`
> Parent master baseline: `9019d4398c663d864de4b37744c59712765241f3`
> Plan: `docs/ai-local-cloud-model-development-plan.md` §§11, 13.4, 14 Stage 7, 14.1, 14.2, 15

## Scope and dependency

This is the persistence half of Stage 7. PR #690 supplied the immutable `AiEmbeddingIndexGeneration` domain contract and is already squash-merged into `master@9019d4398c663d864de4b37744c59712765241f3`. This PR was rebuilt on that post-merge master as a child-only change. The current master also contains the Cloud Embedding Adapter (`AiOpenAiEmbeddingAdapter`); Stage 7's required Stage 5/6 adapter dependency is present.

Before implementation, the current master database schema was verified as version 9. No other currently open PR owns `lib/data/database_helper.dart`. This task advances it sequentially to version 10 and does not rewrite prior migrations.

## Owned paths

- `lib/data/database_helper.dart` — schema version 10 and the v9-to-v10 additive migration.
- `lib/services/ai_vector_index_store.dart` — generation/vector persistence, validation and atomic active-generation switching.
- `test/ai_vector_index_store_test.dart` — FFI-backed schema, migration, vector and lifecycle regressions.
- `docs/tasks/AI-EMBEDDING-INDEX-PERSISTENCE-20261204.md`.
- Exact Fork License and DEP5 registration for the three new paths; the existing DatabaseHelper path remains under its existing mapping.

No other task may concurrently change `DatabaseHelper`, these store files or the shared Stage 7 Core-2 surface while this PR is active.

## Production behavior

- Adds `ai_embedding_index_generations` and `ai_embedding_vectors` tables through both fresh-database creation and the v9-to-v10 migration. Existing user tables and rows are not cleared or rewritten.
- Persists vectors as Float32 little-endian BLOBs with source ID/version, material kind, title, source key/label, optional asset/chapter locator, local backlink plus its availability flag, content completeness, chunk ID, content hash and generation identity. Original source text remains in the existing local source store and is not duplicated in the vector table.
- Enforces vector dimension, finite numeric values, and L2 unit normalization when that normalization is declared.
- Accepts vector writes only while the generation is BUILDING. Batch inserts run in a transaction; an invalid row or duplicate chunk ID rolls back the entire batch.
- BUILDING -> VALIDATING requires the expected vector count and a SHA-256 manifest computed from the complete source/chunk snapshot. The persisted count must match exactly; the checksum covers generation/model/tokenizer/chunking identity, source IDs/versions, source locator metadata, chunk/content hashes and exact Float32 little-endian vector bytes. Duplicate chunk IDs are rejected by the primary key and checksum builder. The expected count/checksum are stored with VALIDATING and rechecked at activation; SQLite also rejects VALIDATING/ACTIVE/RETIRED rows without a persisted seal. A missing, unexpected, rebound or modified source/chunk row leaves the generation unactivated.
- VALIDATING -> ACTIVE is one SQLite transaction. The previous ACTIVE generation becomes RETIRED in the same transaction before the new generation is promoted. The partial unique index prevents multiple ACTIVE generations.
- Activation requires the immutable model fingerprint and tokenizer identity already enforced by `AiEmbeddingIndexGeneration`. UNKNOWN cannot replace an existing active index.
- Failed staged generations remain isolated; the previous active generation stays queryable. Only FAILED or RETIRED generations may be deleted.
- Active snapshot reads use one database transaction and bind every vector query to exactly one generation ID. The snapshot restores the stored local source projection fields without inventing verification status; any future verification state must be resolved from the existing source record.

## Focused automated coverage

The new FFI test file covers schema creation, v9 migration with sentinel data preservation, SQLite refusal of unsealed VALIDATING state, Float32 little-endian encoding/decoding, empty/incomplete manifest rejection, same-count source/chunk rebinding rejection, batch rollback, NaN/Infinity and L2 rejection, writes after VALIDATING, atomic active-generation replacement, failed-stage preservation, UNKNOWN activation refusal, source metadata round-trip and terminal-generation deletion rules.

The final count and result are taken from the workflow on this PR's final HEAD; no local Flutter command is claimed.

## Explicitly outside this PR

- No chunk segmentation/source snapshot algorithm changes; `AiEmbeddingChunkIdentity` remains the existing identity contract.
- No embedding HTTP call is added here; this store receives already-validated vectors from its caller.
- No `AssistantKnowledgeContext`, VectorIndex query/retrieval path, ranking behavior, golden retrieval fixture, UI, Provider/Gateway or Native code is changed.
- No Local Embedding/Reranker runtime is claimed; Find N2 hardware acceptance remains LOCAL ONLY / MISSING / UNKNOWN until Local supplies actual device TRACE.
- This PR does not complete Stage 7 Core-2 integration. A subsequent bounded PR must connect the store to the existing source/chunking and retrieval contract, prove source/backlink preservation and run the plan's golden retrieval regressions before enabling the new index by default.

## CI correction record

The first post-rebase CI attempt failed at Dart parse time in `ai_vector_index_store.dart`: malformed SHA-256 RegExp declarations and duplicate trailing source fragments were found. Remote replaced the service with one complete 598-line class implementation in commit `adaf99acabb56f7652e7950448f392c94cf6801a`. The preceding CI SHA is FAIL; the corrected source requires fresh exact-HEAD analysis and tests.

A second Branch validation attempt on HEAD `d7fd4d31c7242f0b1ddecd26b716fb2b9e09d1a9` then found that the reconstructed `AiEmbeddingVectorRecord` constructor used initializing formals but the class omitted its 14 backing field declarations. Remote added the explicit source/locator/hash/vector fields in commit `84bec75ed9483caee12c076a9f0ac00b5401c222`. The prior Branch validation result remains FAIL for its own SHA; fresh exact-HEAD analysis and tests are required.

## Acceptance

Keep this PR unmerged until Branch validation (analysis + changed tests), Flutter regression, Android arm64/JVM, PR required gate and Fork License all report SUCCESS on the exact final HEAD. SKIPPED is not PASS. This PR is already based on post-#690 master. Rerun all five gates on its exact final HEAD, merge only after all SUCCESS, then verify post-merge master Push CI. Device work remains separate and cannot be substituted with CI or UNKNOWN relabeling.
