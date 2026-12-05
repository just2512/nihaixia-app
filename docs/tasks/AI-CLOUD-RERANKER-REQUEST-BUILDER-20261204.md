# AI-CLOUD-RERANKER-REQUEST-BUILDER-20261204 ? Stage 6 Request Projection

> Status: request projection, exact Provider/model binding and production cl100k counter are implemented in the combined PR #709; App Gateway registration/callsite remains MISSING
> Owner: Remote owns source, tests, task cards, DEP5/Fork inventory, ledger, PR and CI; Local owns Find N2 device TRACE only
> Base: master@2c100f1244a04ddc817d9888758ea88c1eae5997 (synchronized by merge d5c0096c176ac497040753f49ca0040f2d9405a8)
> Branch: feat/ai-cloud-reranker-pipeline-post-708-20261205
> Dependency: `AiCloudRerankerAdapter` + `AiCloudRerankerInvocationService` are included in this same combined Stage 6 branch
> Plan: `docs/ai-local-cloud-model-development-plan.md` sections 8, 13.5, 14 Stage 6, 14.1, 15

## Scope

Add the App-side request projection boundary between `CandidateEvidence` and the existing Cloud Reranker protocol. Only temporary request identifiers, title and retrieved excerpt may cross the Provider boundary. Source IDs, evidence IDs, local paths/backlinks, book/chapter locators, verification states and conversation/session identifiers remain local.

## Contract

- AiRerankerTokenCounter must expose an immutable AiTokenizerModelBinding covering task/runtime, Provider ID/base URL/protocol adapter, ModelConfig ID/API protocol/model identifier/model fingerprint, and tokenizer ID/revision. Every field must exactly match the explicit enabled Cloud model resolved for this request. Matching only the tokenizer label/revision is insufficient. Missing/UNKNOWN/mismatched identity fails closed.
- Query and each exact `title + newline + excerpt` projection are counted by that same tokenizer. Character counts and other task/model tokenizers are not substitutes.
- The request builder requires `AiTaskModelSelectionMode.explicit`, a selected enabled Cloud Reranker model and valid positive model limits.
- It enforces candidate count, per-candidate token limit and aggregate query+candidate token budget before an InvocationService can dispatch. It never truncates, samples, drops or silently falls back.
- Temporary IDs are ordinal request-local values (`candidate-1`, ...); the Provider sees no App source/evidence IDs or local locators.
- Prepared request retains an immutable App-local ID-to-`CandidateEvidence` map. The response must be an exact complete permutation; mapping returns the original objects unchanged so source metadata is not reconstructed or promoted.
- No HTTP, consent lookup, credential read, Provider switch or runtime fallback occurs in this builder.

## Local verification on the clean master-based worktree

- `flutter pub get --enforce-lockfile`: PASS.
- Linux x64 sqlite3 3.5.2 host hook cache: PASS after exact verification against the official release asset (1,801,592 bytes, SHA-256 `b17729184e5a2818055ecbddd5ed6642521bfe6e56aafa472330e483c0e2e0d2`); the normal hook reported `status=success`.
- `dart format --output=none --set-exit-if-changed`: PASS.
- Targeted `flutter analyze` for the Request Builder source and test: PASS, no issues found.
- `flutter test --reporter expanded test/ai_cloud_reranker_request_builder_test.dart`: PASS, 11/11.
- `git diff --check`: PASS.

## Remaining gaps (do not mark completed)

- The exact production counter is AiCl100kRerankerTokenCounter, implemented against the pinned AiCl100kBaseTokenizer and requiring an explicit enabled Cloud Reranker selection. A focused integration test passes this production counter through the existing request builder and verifies exact token counts.
- No production App Gateway adapter registration or real KnowledgeContextBuilder/Local AI interview callsite is added. The adapter/invocation foundation is present, but it is not a production App call chain.
- No default retrieval, legacy ranking, UI, DB schema, model runtime, E4B, Local Reranker or device acceptance is claimed.
- Find N2 Stage 5 Local Embedding is separately OBSERVED/PASS 6/6; this task does not change that evidence. Local Reranker remains LOCAL ONLY / MISSING / UNKNOWN.

## Acceptance

Keep this combined PR Draft until the production tokenizer and App callsite are ready, unless the next bounded integration slice explicitly resolves those dependencies in the same review. All five required CI gates must be SUCCESS on the exact final PR HEAD. SKIPPED is not PASS. Verify master Push CI after merge.


## Post-PR #708 clean baseline ? 2026-12-05

- Rebuilt from exact current master `9cd33b8b525d13ebef044d9e96cab54772c63445` after Cloud Embedding query orchestration PR #708 merged.
- The original Stage 6 commits were transplanted without force-updating the prior PR branch. Current branch: `feat/ai-cloud-reranker-pipeline-post-708-20261205`.
- The current branch contains only the Reranker adapter/invocation, exact request projection, focused tests and these task records; no Cloud Embedding query code is duplicated.
- All five required gates must be re-run on this new exact PR HEAD. Earlier PR #706 gate results are historical and do not authorize this rebased SHA.
- Keep Draft: production tokenizer registration and production App Gateway/call-site wiring remain MISSING. No end-to-end Reranker availability or Find N2 Reranker PASS is claimed.

## Exact tokenizer binding hardening ? 2026-12-05

AiTokenizerModelBinding is an App-side immutable identity contract. It refuses non-explicit, non-Cloud, disabled, missing-Provider, Provider/model mismatch, missing fingerprint, and missing/UNKNOWN tokenizer metadata. A Reranker counter must expose this full binding, not just a tokenizer label and revision. The request builder compares the full Provider/model/protocol/tokenizer tuple before counting or constructing a request.

Focused regressions prove that the same tokenizerId and tokenizerRevision cannot be reused across a different Provider or a different model fingerprint. This is a binding contract only: it does not register a production BPE tokenizer or make any model request available.


## Current exact-binding batch closeout ? 2026-12-05

- Base: master@ad34718e60e0e6f7bb43b573ea0d555e37781ff9.
- Code commit: 208ca683e530689fc386947106e35fd06f64ddc5.
- This batch adds the exact Cloud model/provider/tokenizer binding and two focused mismatch regressions. The connected Windows environment has no Flutter/Dart CLI; no local format, analyze or Dart test result is claimed for this batch.
- Local checks executed: staged diff whitespace check PASS; Fork inventory/DEP5 checker PASS after commit at the exact code HEAD (1,145 changed paths, 15 deletions).
- The earlier targeted request-builder test result belongs to its earlier source SHA and is not inherited by this batch. Cloud CI on the current PR HEAD is required.


## Post-PR #713 synchronization ? 2026-12-05

- Current combined branch now contains the exact tokenizer implementation from PR #713 through master and is based on master@2c100f1244a04ddc817d9888758ea88c1eae5997 via merge d5c0096c176ac497040753f49ca0040f2d9405a8.
- The four request-builder / exact Provider-model binding paths remain preserved; no duplicate or overlapping source tree was introduced. The combined Fork inventory contains 1,149 changed paths and the repo-owned checker confirms exact DEP5 path/expression coverage.
- The production counter wrapper and its integration regression are now included in this same PR #709 combined branch; no separate PR #714 code dependency remains.
- Keep PR #709 Draft pending the production App Gateway registration and actual assistant retrieval callsite. Reranker E2E and Find N2 Local Reranker remain MISSING / UNKNOWN.
- All five required CI gates must pass on the new exact PR HEAD; older request-builder, #706 and pre-sync #709 results are not inherited.


## Exact counter integration ? 2026-12-05

The combined PR #709 branch now contains AiCl100kRerankerTokenCounter and a direct regression through AiCloudRerankerRequestBuilder. The counter is bound to the exact selected Cloud Provider/Model/protocol/fingerprint/tokenizer identity and returns counts from the pinned cl100k BPE implementation. Candidate ID mapping still points to the original local evidence objects. This is still a builder/adapter foundation; no App retrieval callsite or Find N2 Local Reranker evidence is claimed.
