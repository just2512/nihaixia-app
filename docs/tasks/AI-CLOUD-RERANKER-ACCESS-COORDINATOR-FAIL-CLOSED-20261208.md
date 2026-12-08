# AI-CLOUD-RERANKER-ACCESS-COORDINATOR-FAIL-CLOSED-20261208

 > Status: production correction and fake-async fixture correction committed; exact-head CI rerunning.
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

## Acceptance

All five §15 gates must be SUCCESS on the exact final PR HEAD. After merge, verify Push CI on the actual merge SHA. Live Provider E2E and Find N2 device evidence remain separate statuses and are not implied by this correction.
