# AI-CLOUD-RERANKER-ACCESS-COORDINATOR-FAIL-CLOSED-20261208

 > Status: production correction and I/O-aware Widget regression committed; latest exact-head CI pending.
> Base: `master@31d98fcc8942cb3d990527d274053f272f63b323`.
> Owner: Remote owns the Assistant callsite correction, focused Widget regression, task card, license/ledger records, PR and CI. Local owns Find N2 device evidence only.
> Plan: `docs/ai-local-cloud-model-development-plan.md` §8, §10, §14 Stage 6/9 and §15.

## Defect

`LocalAiInterviewScreen._cloudRerankerForTurn()` returned `null` immediately when `AiRuntimeAccessCoordinatorScope` was absent. That made an explicitly persisted Cloud Reranker selection indistinguishable from an absent or `deterministic_unconfigured` selection. The Knowledge Context Builder then retained deterministic order instead of failing the selected Cloud task closed.

## Correction

- Always call the existing `AiCloudRerankerAppIntegration.createIfConfigured()`, passing the nullable shared coordinator through.
- The existing factory reads the persisted task selection first; no selection or explicit deterministic mode remains unchanged.
- An explicit Cloud selection with no coordinator returns the existing `AI_RUNTIME_ACCESS_COORDINATOR_UNAVAILABLE` failure before opening Credential Vault, tokenizer, transport or Provider.
- No new authorization, Gateway, Provider, settings, database schema, fallback, retry or replay.

## Regression

One focused Assistant Widget test opts into persisted Reranker selection, writes a valid explicit Cloud selection, mounts the screen without an Access Coordinator scope, and asserts no answer generation occurs and the existing Reranker failure surface is shown. The first exact-head CI exposed a ten-minute timeout because the test performed direct SQLite fixture setup/cleanup inside Flutter's fake-async zone. The fixture's SQLite/repository operations now run through `tester.runAsync`; the UI assertion and production call path remain unchanged. The fixture is removed in `finally`; no persistent user data or schema changes. Ordinary Assistant Widget suites keep the absent Reranker selection unconfigured.

## Latest exact-head CI diagnosis

- The previous tested HEAD `b049159e78fb7fed1b1bf6dcb8ea086d208fb1c8` had Fork License and Android arm64/JVM SUCCESS, but Flutter regression, Branch validation and PR required gate FAILED.
- The only reported code-test failure was this focused Widget regression: the SQLite-backed persisted task-selection read completed after `pumpAndSettle()`; CI then observed the failure widget only after the test had completed.
- The regression now waits for the expected failure UI through the existing real-I/O polling helper. The assertion remains strict: no answer generation, and the existing Reranker failure surface must appear.
- Fix commits: `90c341c3efc52529511f27021c81c6c85f2505c1` (real-I/O polling) and the current fake-recorder fixture correction. All §15 gates must rerun on the exact final HEAD; no prior SHA result transfers.

## Acceptance

All five §15 gates must be SUCCESS on the exact final PR HEAD. After merge, verify Push CI on the actual merge SHA. Live Provider E2E and Find N2 device evidence remain separate statuses and are not implied by this correction.
