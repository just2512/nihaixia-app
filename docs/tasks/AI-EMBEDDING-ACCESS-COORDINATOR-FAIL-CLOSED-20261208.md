# AI-EMBEDDING-ACCESS-COORDINATOR-FAIL-CLOSED-20261208

> Status: CODE AND FOCUSED REGRESSION IMPLEMENTED; EXACT-HEAD CI PENDING
> Owner: Remote
> Baseline: `master@75cc57c68c5b7466b3f1cc412b4ab352fa2e0927`
> Plan: `docs/ai-local-cloud-model-development-plan.md` §14 Stage 7; §15
> Parent work: Stage 7 Cloud/Local Embedding App retrieval wiring

## Defect

`AiCloudEmbeddingAppRetrieval.createIfConfigured()` currently returns `null` immediately when `AiRuntimeAccessCoordinator` is absent, before reading the persisted Embedding TaskSelection. An explicitly selected Cloud or Local Embedding task can therefore be mistaken for an unconfigured task, allowing the Assistant to continue through the legacy deterministic retrieval route.

This violates the existing Stage 7 contract: absence or explicit `deterministic_unconfigured` preserves the legacy path; an explicit selection whose shared access gate is unavailable must fail closed.

## Scope

- `lib/services/ai_cloud_embedding_app_retrieval.dart`
- `test/ai_cloud_embedding_app_retrieval_test.dart`
- this task card

No changes to Assistant Screen, AssistantKnowledgeContext, Gateway, RuntimeAccessCoordinator, Credential Vault, DB schema, Settings UI, Local Native code, shared execution ledger, or PR #790-owned files.

## Required behavior

- Read only the persisted Embedding TaskSelection first; this is non-secret configuration.
- Missing selection or explicit `deterministic_unconfigured` returns `null` and keeps the exact legacy deterministic behavior, even when the coordinator is absent.
- A malformed explicit selection fails with its existing selection error.
- Any valid explicit Local or Cloud selection with a missing coordinator throws `AI_RUNTIME_ACCESS_COORDINATOR_UNAVAILABLE`; it must not be treated as unconfigured.
- Do not read a ModelConfig, open Credential Vault, load a tokenizer, create a transport, or dispatch a Provider request when the coordinator is absent.
- When the coordinator exists, preserve the current authorization, Local/Cloud selection, Gateway, Vault and retrieval behavior unchanged.

## Focused regression

Use the existing injectable `AiModelConfigRepository` seam to prove:
1. no selection + null coordinator returns null;
2. explicit `deterministic_unconfigured` + null coordinator returns null;
3. explicit Embedding selection + null coordinator fails closed before ModelConfig/Vault/runtime access.

No database migration or new service is introduced.

## Acceptance

The exact final PR HEAD must pass Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License. After merge, verify master Push CI against the actual merge SHA. Find N2 acceptance remains separate and is not affected by this cloud-side correction.

## Implementation

- Code commit: `9c81f374376ef7eccf4cac30dc0727279ed04554`.
- The service now reads the non-secret persisted Embedding TaskSelection before checking whether the shared coordinator is available.
- Missing selection and explicit `deterministic_unconfigured` still return null with the same legacy behavior.
- Any explicit Embedding selection with a missing coordinator now returns `AI_RUNTIME_ACCESS_COORDINATOR_UNAVAILABLE`; no ModelConfig, Vault, tokenizer, transport or Provider call is reached.
- Focused tests cover absent selection, deterministic-unconfigured selection, and explicit selection using both Cloud/Local model identifiers. The fake repository verifies ModelConfig is not read on the missing-coordinator path.
