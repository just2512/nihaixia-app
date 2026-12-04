# AI-CLOUD-RERANKER-REQUEST-BUILDER-20261204 \u2014 Stage 6 bounded projection

> Status: IN_PROGRESS / request projection and deterministic tests implemented; exact-HEAD CI pending
> Owner: Remote owns source, tests, task card, license metadata, ledger, PR and CI; Local owns Find N2 device TRACE only
> Base: master@b6f05c71147bc5eef86540ad7f11709478b6f5e9
> Branch: feat/ai-cloud-reranker-request-builder-20261204
> Dependency: existing `AiCloudRerankerAdapter` + `AiCloudRerankerInvocationService` in PR #694
> Plan: `docs/ai-local-cloud-model-development-plan.md` \u00a7\u00a78, 13.5, 14 Stage 6, 14.1, 15

## Scope

Add the missing App-side request projection boundary between `CandidateEvidence` and the existing Cloud Reranker invocation service. Only temporary request identifiers, title and retrieved excerpt may cross the Provider boundary. Source IDs, evidence IDs, local paths/backlinks, book/chapter locators, verification states and conversation/session identifiers remain local.

## Contract

- `AiRerankerTokenCounter` must report exact `tokenizerId` and `tokenizerRevision`; both must exactly equal the selected Reranker ModelConfig metadata. Missing/UNKNOWN/mismatched identity fails closed.
- Query and every `title + newline + excerpt` projection are counted by that exact counter. Character counts and other model tokenizers are not substitutes.
- The request builder enforces selected Cloud task/model, enabled state, candidate count, per-candidate token limit and aggregate query+candidate token budget before the invocation can dispatch. It never truncates, samples, drops or silently falls back.
- Temporary IDs are ordinal request-local values (`candidate-1`, ...); the Provider sees no App source/evidence IDs or local locators.
- Prepared request retains an immutable App-local ID\u2192CandidateEvidence map. The response must be an exact complete permutation; mapping returns the original objects unchanged so source metadata is not reconstructed or promoted.
- No HTTP, consent lookup, credential read, Provider switch or runtime fallback occurs in this builder.

## Explicit non-claims / remaining dependency

- This PR does not provide a production tokenizer implementation. The repository has no registered Reranker tokenizer yet; production App invocation must remain unavailable/UNKNOWN until an implementation is bound to the selected model's exact tokenizer identity and revision.
- No App Gateway composition, KnowledgeContextBuilder callsite, retrieval default change, source ranker change, UI, DB schema or device runtime is added here. These remain a separate Stage 6 integration slice.
- Local Embedding Stage 5 is separately OBSERVED/PASS 6/6 in `docs/evidence/find-n2-embedding-trace-20261204.md`; this task claims no Reranker device result.

## Tests

Covers request projection privacy, exact tokenizer identity/revision, missing/UNKNOWN tokenizer, local/disabled/wrong-task models, candidate count, per-candidate and aggregate budgets, duplicate evidence IDs, missing local backlinks, tokenizer errors/non-positive counts, exact response permutation and identity-preserving mapping.

## Acceptance

Run Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License on the exact final SHA. The PR stays Draft while the production tokenizer and App callsite are absent. SKIPPED is not PASS. Verify master Push CI after merge.


## Local verification on clean master base

- `flutter pub get --enforce-lockfile`: PASS.
- Linux x64 sqlite3 3.5.2 host hook cache was seeded only after exact verification against the official release asset (1,801,592 bytes, SHA-256 `b17729184e5a2818055ecbddd5ed6642521bfe6e56aafa472330e483c0e2e0d2`); the normal hook output reported `status=success`.
- `dart format --output=none --set-exit-if-changed`: PASS.
- `flutter analyze lib/services/ai_cloud_reranker_request_builder.dart test/ai_cloud_reranker_request_builder_test.dart`: PASS, no issues found.
- `flutter test --reporter expanded test/ai_cloud_reranker_request_builder_test.dart`: PASS, 11/11.
- `git diff --check`: PASS.
- One initial test fixture used a title different from the helper's actual title and therefore did not exercise the intended per-candidate budget. The fake tokenizer key was corrected to the exact title/newline/excerpt input; the final 11/11 run is after that correction.

## Current limitations

- This is a bounded request projection contract, not a production Reranker runtime. A production exact Reranker tokenizer implementation and App-level Gateway/Consent/Vault composition plus a real KnowledgeContextBuilder callsite remain separate Stage 6 work. Until those exist, Cloud Reranker availability must remain MISSING/UNKNOWN; this builder does not dispatch HTTP or claim provider execution.
- The PR stays Draft until the production tokenizer and the next integration slice are ready to be reviewed together or as explicitly sequenced follow-up work.
