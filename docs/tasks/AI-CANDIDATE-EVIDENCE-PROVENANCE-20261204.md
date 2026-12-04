# AI-CANDIDATE-EVIDENCE-PROVENANCE-20261204 - Stage 7 provenance contract

> Status: IN_PROGRESS / DTO fields and propagation regression tests implemented; exact-HEAD cloud CI pending
> Base: `master@a5e5107c03f3d18dd03bf58a9f16927286e3ea7b`
> Branch: `feat/ai-evidence-provenance-post-704-20261204`
> Owner: Remote (model, tests, task card, DEP5/Fork inventory, ledger, PR and CI); Local (Find N2 device TRACE only)
> Plan: `docs/ai-local-cloud-model-development-plan.md` section 7.3 and Section 14 Stage 7

## Objective

Preserve the source provenance required by Stage 7 when a retrieved candidate is copied or namespaced into a multi-source request. Vector retrieval metadata must not be allowed to replace source identity or upgrade source verification state.

## Implemented contract

- Add nullable `CandidateEvidence.sourceVersion`. `null` means the existing reader did not expose a version; it is not a synthetic stable version and must not be treated as a match for an indexed snapshot.
- Add `CandidateEvidence.verificationStatus`, defaulting to `UNKNOWN` for legacy readers. Only an actual local source record may provide another status; retrieval and similarity never upgrade it.
- Extend `CandidateEvidence.copyWith()` to preserve both provenance fields unchanged while rewriting request-local evidence/query IDs. The method does not accept provenance overrides; only a source mapper may assign provenance when constructing a new candidate.
- Add regression tests for legacy defaults, explicit field preservation and `MultiSourceEvidencePipeline.combine()` namespacing without loss or promotion of sourceVersion/verificationStatus.

## Explicit exclusions

- No vector query/recall path or `AiVectorSimilaritySearch` callsite is enabled.
- No `CandidateEvidence` mapper from embedding matches is included in this slice; it must be a separate bounded batch that validates active generation, sourceVersion, chunk identity/contentHash and local backlinks before producing evidence.
- No source is marked VERIFIED by default. Existing data with no explicit verification field stays UNKNOWN.
- No `AssistantKnowledgeContext`, deterministic legacy ranking, source caps, UI, DB schema, model invocation or runtime behavior is changed.
- The separate Find N2 Stage 5 Local Embedding trace is recorded as OBSERVED / PASS (6/6) in `docs/evidence/find-n2-embedding-trace-20261204.md`; this DTO-only slice neither changes device runtime code nor claims new device testing.

## Local verification on current master base

- `flutter pub get --enforce-lockfile`: PASS.
- Linux x64 sqlite3 3.5.2 host hook cache was seeded only after verifying the official release asset size (1,801,592 bytes) and SHA-256 (`b17729184e5a2818055ecbddd5ed6642521bfe6e56aafa472330e483c0e2e0d2`); the normal native hook completed with `status=success`. No dependency version or hook behavior was changed.
- `dart format --output=none --set-exit-if-changed`: PASS after formatting the two changed Dart files.
- `flutter analyze lib/models/ai_evidence.dart test/ai_evidence_provenance_test.dart`: PASS, no issues found.
- `flutter test test/ai_evidence_provenance_test.dart`: PASS, 3/3.
- `flutter test test/multi_source_evidence_pipeline_test.dart`: PASS, 7/7.
- `flutter test test/assistant_provenance_integration_test.dart`: PASS, 1/1.
- `git diff --check`: PASS.

## Tests and acceptance

- Focused tests cover default UNKNOWN/null values, copyWith preservation and MultiSourceEvidencePipeline request-local ID namespacing while retaining the original verification state.
- Existing evidence and multi-source regression tests must remain unchanged and pass.
- `git diff --check` must pass; then Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License must all report SUCCESS on the exact final PR HEAD. SKIPPED is not PASS.
- Find N2 Local Embedding has six raw Stage 5 device observations recorded in `docs/evidence/find-n2-embedding-trace-20261204.md`; this DTO task does not add retrieval wiring or device runtime claims. Local Reranker remains LOCAL ONLY / MISSING / UNKNOWN.
