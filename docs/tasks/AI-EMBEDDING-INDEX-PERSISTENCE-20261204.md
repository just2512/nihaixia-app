# AI-EMBEDDING-INDEX-PERSISTENCE-20261204 — Stage 7 Batch 2

> Status: IN_PROGRESS / schema v10, generation/vector persistence and atomic activation implemented; exact-HEAD CI pending
> Owner: Remote (all repository code, tests, schema migration, docs, DEP5/license inventory, PR and CI); Local (Find N2 device TRACE only)
> Parent contract: PR #690 immutable IndexGeneration merge `9019d4398c663d864de4b37744c59712765241f3`; current implementation base includes subsequent PR #692 merge
> Replacement branch: `fix/ai-vector-index-store-ast-20261204`
> Exact implementation base: `master@70a28d7f4b686ecd9b8949b621ba0f86f608c44e` (post-#692 Cloud Embedding merge)
> Plan: `docs/ai-local-cloud-model-development-plan.md` §§11, 13.4, 14 Stage 7, 14.1, 14.2, 15

## Scope and dependency

This is the persistence half of Stage 7. PR #690 supplied the immutable `AiEmbeddingIndexGeneration` domain contract and was squash-merged at `9019d4398c663d864de4b37744c59712765241f3`. PR #692 subsequently merged the Cloud Embedding Adapter at `70a28d7f4b686ecd9b8949b621ba0f86f608c44e`. The failed first attempt #691 was superseded and closed; PR #693 is a replacement rebuilt directly on this latest master, carrying the eight Stage 7 persistence paths plus three existing schema-compatibility regression files.

Before implementation, the current master database schema was verified as version 9. No other currently open PR owns `lib/data/database_helper.dart`. This task advances it sequentially to version 10 and does not rewrite prior migrations.

## Owned paths

- `lib/data/database_helper.dart` — schema version 10 and the v9-to-v10 additive migration.
- `lib/services/ai_vector_index_store.dart` — generation/vector persistence, validation and atomic active-generation switching.
- `test/ai_vector_index_store_test.dart` — FFI-backed schema, migration, vector and lifecycle regressions.
- `test/ai_model_config_repository_test.dart` — keep fresh-schema and v8-to-v10 migration expectations aligned with the current schema.
- `test/ai_runtime_access_coordinator_architecture_test.dart` — keep the no-extra-schema assertion aligned with the schema version introduced by Stage 7.
- `test/assistant_tool_invocation_ledger_storage_test.dart` — retain transcript migration coverage against the current schema version.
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

The new FFI test file contains 13 tests covering schema creation, v9 migration with sentinel data preservation, SQLite refusal of unsealed VALIDATING state, Float32 little-endian encoding/decoding, empty/incomplete manifest rejection, same-count source/chunk rebinding rejection, batch rollback, NaN/Infinity and L2 rejection, writes after VALIDATING, atomic active-generation replacement, failed-stage preservation, UNKNOWN activation refusal, source metadata round-trip and terminal-generation deletion rules.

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


## Replacement PR #693 and current acceptance status — 2026-12-04

- The original PR #691 was closed as superseded after its exact HEAD failed the Dart import-graph AST parser: the service file contained a truncated SHA-256 RegExp and a duplicated second copy of the snapshot/store classes.
- Replacement PR #693 is on branch \`fix/ai-vector-index-store-ast-20261204\`, based exactly on \`master@70a28d7f4b686ecd9b8949b621ba0f86f608c44e\`. Its eight changed paths are the database migration, corrected single-copy store, 13 FFI tests, task card and existing license/ledger records.
- The corrected store has one declaration each for \`AiEmbeddingVectorRecord\`, \`AiActiveEmbeddingIndexSnapshot\` and \`AiVectorIndexStore\`; the SHA-256 RegExp and canonical-text validator are restored inside the record class. Its replacement commit was \`b3f54ae8315d58f68bee465145d6f79feade4af7\`; the test file commit was \`051e976a11e32fab769de33f349a96e3101d5a0b\`.
- On PR #693 HEAD \`051e976a11e32fab769de33f349a96e3101d5a0b\`, Branch validation passed and Fork License passed; Flutter regression was still running at the observation point. Those statuses are historical for that exact SHA only. The ledger/task-card closeout commits change PR HEAD, so all five gates must be freshly checked on the final PR HEAD.
- No PR #690 parent branch or third actor is awaited. Remote owns the source, tests, migration, task card, ledger, license metadata, PR and CI. Local owns only Find N2 device TRACE. The default retrieval path is still not connected to this persistence store.
- Merge only after Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License all report SUCCESS on the exact final HEAD; then verify master Push CI. Device acceptance remains LOCAL ONLY / MISSING / UNKNOWN.


## 2026-12-04 — schema v10 dependent-regression correction

The first full Flutter run on PR #693 HEAD `f41679b53b84a17681fa8b9ed52e0427864f8986` failed exactly four pre-existing regression cases because they hard-coded schema version 9 after this task correctly advanced DatabaseHelper to version 10:

- `ai_model_config_repository_test.dart`: fresh schema and v8-to-current migration expected 9 instead of 10.
- `ai_runtime_access_coordinator_architecture_test.dart`: source assertion expected the literal `version: 9`.
- `assistant_tool_invocation_ledger_storage_test.dart`: transcript migration expected version 9.

The production v9-to-v10 migration is unchanged. The three affected tests now assert v10; the config migration checks that both index-generation and vector tables exist after the v8-to-v10 upgrade. No tests were removed, skipped, weakened or renamed to evade the failures. All acceptance results must be re-run on the new final PR HEAD.


## 2026-12-04 — Float32 storage representability guard

The store validates finite source doubles before encoding, but IEEE-754 Float32 has a narrower finite range. In `normalization=none`, a finite double such as `double.maxFinite` could otherwise encode as Float32 infinity and leave an unusable row in a BUILDING generation until seal-time validation rejected it.

`_encodeVector` now reads back each just-encoded Float32 value and rejects any non-finite stored representation with `AI_EMBEDDING_VECTOR_FLOAT32_NON_FINITE`. Because `addVectors` runs inside one SQLite transaction, the batch is rolled back before any unusable BLOB is committed. A focused FFI regression verifies zero rows remain and the generation stays BUILDING. All five CI gates must be rerun on the updated final HEAD.
