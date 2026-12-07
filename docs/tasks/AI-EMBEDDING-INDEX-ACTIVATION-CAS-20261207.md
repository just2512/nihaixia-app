# AI-EMBEDDING-INDEX-ACTIVATION-CAS-20261207 — Stage 7 Concurrency Guard

> Status: IN_PROGRESS / activation compare-and-swap implemented; exact-HEAD CI pending
> Owner: Remote (store, builder, regression tests, task card, license metadata, PR and CI); Local (Find N2 device TRACE only)
> Stacked base: PR #742 `feat/ai-stage4-cloud-audio-contract-restack-20261207` @ `d3ce266727129efd6c0c918b46939774a924fe6d`
> Code inspection baseline: `master@081450c3a5711551e92fce4271dda36c031abcef`
> Plan: docs/ai-local-cloud-model-development-plan.md §§7, 13.4, 14 Stage 7, 14.1, 14.2, 15, 16

## Problem

The Stage 7 builder may overlap across requests. Each build stages its own immutable source snapshot and performs asynchronous token counting and Provider batches. The store's previous activation transaction validated the candidate manifest, retired whichever generation was ACTIVE at commit time, and then activated the candidate unconditionally.

That allows an older build to finish after a newer build and replace the newer ACTIVE generation with an older source snapshot. Both manifests can be internally valid; the stale replacement is a concurrency-ordering defect, not a checksum defect.

## Owned paths

- lib/services/ai_vector_index_store.dart
- lib/services/ai_embedding_index_build_service.dart
- test/ai_vector_index_store_test.dart
- test/ai_embedding_index_build_service_test.dart
- docs/tasks/AI-EMBEDDING-INDEX-ACTIVATION-CAS-20261207.md
- Exact DEP5 and Fork License inventory registration for this task card only

No DatabaseHelper/schema migration, source catalog, chunker, retrieval query path, AssistantKnowledgeContext, CandidateEvidence, UI, Native/Local runtime, Gateway, Provider Adapter, or shared settings changes.

## Change

- Adds a light-weight `getActiveGenerationId()` read that returns only the current ACTIVE generation ID (or null when no generation is active). It does not load vectors.
- The builder captures the active pointer before tokenizer/provider I/O.
- The activation API requires the expected active generation ID.
- Inside the same SQLite activation transaction, the store compares the persisted active pointer with the captured expected ID before retiring anything.
- A mismatch returns `AI_EMBEDDING_ACTIVE_GENERATION_CHANGED`; the candidate is not activated and the prior ACTIVE generation remains untouched.
- The builder's existing failure path marks that stale candidate FAILED. It does not retry, silently rebuild, or change Provider/runtime.

This is a conservative compare-and-swap policy: concurrent builds that both started from the same active pointer cannot both activate. The first successful activation wins; another build must be explicitly restarted from the new active snapshot.

## Automated coverage

- Store test proves a stale expected pointer is rejected without changing the current ACTIVE generation; the same candidate can activate only when supplied the actual current pointer.
- Builder test overlaps two builds using a controlled completer: the newer build activates first, then the older build resumes and must fail with the stable conflict code. The newer ACTIVE generation remains the only active generation and the older staging row becomes FAILED.
- Existing single-build activation, failure preservation, manifest, dimension, normalization and schema migration tests remain in place.

## Non-goals

- No DB schema change or timestamp-based ordering heuristic.
- No assumption that wall-clock time or caller generation IDs establish snapshot freshness.
- No implicit retry of an obsolete build.
- No change to active-generation read/query semantics or default retrieval routing.
- No Find N2 result is claimed.

## Acceptance

The final PR HEAD must pass Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License. SKIPPED/MISSING/UNKNOWN are not PASS. After merge, verify master Push CI. Local device acceptance remains separately UNKNOWN until real Find N2 TRACE is supplied.
