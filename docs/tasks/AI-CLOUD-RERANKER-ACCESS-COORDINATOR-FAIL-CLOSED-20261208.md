# AI-CLOUD-RERANKER-ACCESS-COORDINATOR-FAIL-CLOSED-20261208

> Status: production correction and focused regression committed; exact-head CI pending.
> Base: `master@a3587cb3b0fb37eb01d2731aacc34139e6b8b3f6`.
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

One focused Assistant Widget test opts into persisted Reranker selection, writes a valid explicit Cloud selection, mounts the screen without an Access Coordinator scope, and asserts no answer generation occurs and the existing Reranker failure surface is shown. The fixture is removed in `finally`; no persistent user data or schema changes. Ordinary Assistant Widget suites use the existing global test setup to mark absent Reranker selection unconfigured and avoid new SQLite reads in fake-async tests.

## Acceptance

All five §15 gates must be SUCCESS on the exact final PR HEAD. After merge, verify Push CI on the actual merge SHA. Live Provider E2E and Find N2 device evidence remain separate statuses and are not implied by this correction.
