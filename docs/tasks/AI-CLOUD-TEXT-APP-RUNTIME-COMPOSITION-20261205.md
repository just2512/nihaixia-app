# AI-CLOUD-TEXT-APP-RUNTIME-COMPOSITION-20261205 — Stage 3 Cloud text App composition

> Status: COMPOSITION AND CONTRACT TESTS IN THIS TASK; PRODUCTION ASSISTANT CALLSITE TRACKED BY THE STAGE 3 FOLLOW-UP
> Base branch: `master`
> Base SHA: `ed9d6b64f059c4bfd024b8938693267529d4de68`
> Owner: Remote
> Plan: `docs/ai-local-cloud-model-development-plan.md` §3, §9, §10.2, §13.2–13.3 and §14 Stage 3
> Dependency: Stage 1 config/Vault, Stage 2 access Coordinator/Gateway, existing text-only Dispatcher/Invocation/Adapters.

## Scope

Provide one reusable composition for the existing Cloud text reasoning path. This task remains the separate service/test slice. The production `LocalAiInterviewScreen` callsite and shared documentation/license inventory are implemented by the follow-up task `AI-CLOUD-TEXT-ASSISTANT-CALLSITE-20261205.md`, after the earlier PR #709 file-ownership conflict was no longer active.

New files:
- `lib/services/ai_cloud_reasoning_app_runtime.dart`
- `test/ai_cloud_reasoning_app_runtime_test.dart`
- this task card

## Runtime contract

- The composition reuses the existing `AiRuntimeAccessCoordinator`, `AiTaskModelResolver`, `AiCredentialVault`, Provider-bound consent repository, `AiModelGateway`, text-only Dispatcher and Invocation Service. No new authorization, Provider selection, consent or secret-storage subsystem is created.
- The factory first synchronizes the current coordinator and requires the existing `ai_access` entitlement plus user AI switch before constructing/reading the Credential Vault.
- No text TaskSelection or an explicit Local task selection returns no Cloud runtime; the caller must keep the existing deterministic/Local route. An invalid or unavailable explicit Cloud selection is a stable error and never triggers a Local or alternate-Provider fallback.
- Text calls are strictly text-only. Attachment requests, generated attachment prompts and tool/action capability requests remain rejected by the existing Invocation/Dispatcher contract.
- The Responses adapter is registered as both adapter and token-budget evidence provider. Its `/responses/input_tokens` preflight counts the same Responses input before generation, and the request then enters the same Gateway.
- The Chat Completions adapter remains registered for protocol discovery, but it has no matching exact preflight provider in this composition. The Responses preflight rejects a Chat Completions selection before network dispatch; Gateway returns `TOKEN_BUDGET_UNKNOWN`. No character/byte estimate or Responses-to-Chat token substitution is allowed.
- Provider consent remains loaded by exact persisted Provider identity and the existing user-text/session-state/knowledge data scopes. No per-call hidden confirmation or consent synthesis is introduced.
- No retries, request replay, cross-provider switching or Local fallback is added.

## Tests

- Explicit Responses model: the Responses input-token endpoint is called before `/responses`; the same normalized input payload is supplied to both; a valid strict App response is decoded.
- Explicit Chat Completions model with no matching preflight: fails `TOKEN_BUDGET_UNKNOWN` and makes zero network calls.
- AI switch disabled: runtime creation fails before Credential Vault reads.
- No configured task: no Cloud runtime is created and no credential is read.

## Follow-up boundary

- The production Assistant callsite is tracked in `AI-CLOUD-TEXT-ASSISTANT-CALLSITE-20261205.md` and is submitted as a separate change against the current `master` baseline.
- The follow-up change updates the shared Fork inventory and execution ledger; exact-HEAD five-gate CI remains the acceptance requirement.
- No real Provider interoperability or Find N2 Cloud/Local runtime acceptance is claimed by this composition-only slice.
