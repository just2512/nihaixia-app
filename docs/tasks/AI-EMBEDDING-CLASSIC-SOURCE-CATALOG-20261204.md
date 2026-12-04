# AI-EMBEDDING-CLASSIC-SOURCE-CATALOG-20261204 ? Stage 7 Batch 6

> Status: IN_PROGRESS / full generated classic-index catalog projection implemented; exact-HEAD CI pending
> Owner: Remote (source adapter, tests, task card, DEP5/Fork inventory, ledger, PR and CI); Local (Find N2 device TRACE only)
> Base: `master@a68d7b72fde2be8d1e49d737c858cc74690a9dcc` (post-PR #700 squash merge)
> Branch: `feat/ai-embedding-classic-source-catalog-master-20261204`
> Dependency: PR #700 Stage 7 Batch 5 `AiEmbeddingSourceDocument` + deterministic generation builder contract
> Plan: `docs/ai-local-cloud-model-development-plan.md` ??13.4, 14 Stage 7, 14.1, 14.2, 15

## Scope

Expose a complete read-only source catalog from the existing generated `assets/guji/classic_index.json.gz` and project those entries into the existing `AiEmbeddingSourceDocument` contract. The catalog does not build or activate a generation; it supplies stable, complete source snapshots to the Stage 7 Batch 5 builder.

The generated index is built by `tool/build_classic_search_index.py` from five lecture collections (`shanghan`, `jingui`, `neijing`, `zhenjiu`, `bencao`) and the two bundled Guji books (`lingshu`, `zhenjiudacheng`). For Markdown lectures, the index stores complete normalized body text plus a separate title. For Guji, it stores complete normalized chapter bodies plus title/book/chapter identity. Source text is therefore the existing searchable representation, not byte-for-byte original Markdown/TXT content.

## Owned paths

- `lib/services/classic_search_service.dart` ? public immutable catalog-entry projection and uncapped full-index enumeration; existing search API and ordering remain unchanged.
- `lib/services/ai_embedding_classic_source_catalog.dart` ? conversion into `AiEmbeddingSourceDocument`.
- `test/ai_embedding_classic_source_catalog_test.dart` ? projection, identity, determinism, invalid-input and bundled-index coverage.
- `docs/tasks/AI-EMBEDDING-CLASSIC-SOURCE-CATALOG-20261204.md`.
- Exact DEP5/Fork License registration for the three new paths; the existing ClassicSearchService path remains registered as a modified mixed-license file.

## Contract

- Enumerates the complete generated classic index, not the query-filtered `search()` result and not the 40-hit UI cap.
- Canonical `sourceId` values match `ClassicHit.sourceId`: `<source>:<asset>` for lecture Markdown assets and `guji:<bookId>:<chapterIndex>` for Guji chapters.
- Local backlinks are preserved verbatim: the exact asset path for Markdown sources and `guji:<bookId>#chapter:<index>` for Guji.
- `assetId` and `chapterPath` are carried into the existing source projection without deriving print-edition, page, or verification claims.
- Content is title-prefixed complete normalized text from the generated index. `sourceVersion` is SHA-256 of that exact projected content; `AiEmbeddingSourceDocument` computes the full metadata/content snapshot hash.
- Output is immutable and sorted by canonical sourceId. Duplicate IDs, unsupported/missing backlinks, empty content or empty catalog fail closed.
- `contentCompleteness=complete` means the generated index entry contains the full normalized searchable body according to its build script; it does not mean bibliographic/edition verification.

## Explicit exclusions

- No `AssistantKnowledgeContext`, `CandidateEvidence`, retrieval ranker, classic search query path, default retrieval fusion, or golden snapshot behavior is changed.
- No query embedding, VectorIndexStore writes, generation activation, provider request, or model selection is invoked.
- Structured Formula/Herb/Acupuncture/MedicalCase repositories, Yi Jing/Minggua sources and the future USER Markdown bookshelf are not included. Their absence from this catalog is explicit, not inferred coverage.
- No source verification status, print edition, volume/page or original-file byte equivalence is synthesized.
- Find N2 Stage 5 Local Embedding engine is OBSERVED / PASS (6/6), recorded in `docs/evidence/find-n2-embedding-trace-20261204.md`; this does not validate production index build/query mapping. Local Reranker remains LOCAL ONLY / MISSING / UNKNOWN.

## Automated coverage

- Full index load includes all five lecture source keys and `guji`; each sourceId is unique and has a resolvable existing backlink.
- Lecture and Guji projections preserve source identity, labels, title, asset/chapter locators and complete normalized body text.
- Stable sorting, content-version/snapshot changes, duplicate IDs, missing backlink and blank content are covered.
- Existing `classic_search_test.dart` and golden retrieval tests remain unchanged and must continue to pass.

## Acceptance

- Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License must all report SUCCESS on the exact final PR HEAD. SKIPPED is not PASS.
- PR #700 has been squash-merged into the base recorded above. This branch was rebuilt from that master SHA by cherry-picking only the Stage 7 Batch 6 source-catalog commit; it contains no duplicate Batch 5 diff. All five gates must pass on this branch exact HEAD.
- Verify master Push CI after merge. No Find N2 runtime result is claimed.
