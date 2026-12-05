# AI-CLOUD-TEXT-APP-RUNTIME-COMPOSITION-20261205 — Stage 3 Cloud text App composition

> Status: COMPOSITION AND CONTRACT TESTS ADDED; SCREEN CALLSITE PENDING
> Base branch: `master`
> Base SHA: `ed9d6b64f059c4bfd024b8938693267529d4de68`
> Owner: Remote
> Plan: `docs/ai-local-cloud-model-development-plan.md` §3, §9, §10.2, §13.2–13.3 and §14 Stage 3
> Dependency: Stage 1 config/Vault, Stage 2 access Coordinator/Gateway, existing text-only Dispatcher/Invocation/Adapters.

## Scope

Provide one reusable composition for the existing Cloud text reasoning path. This is a separate service/test slice; it deliberately does not edit `LocalAiInterviewScreen` while PR #709 owns that file. The later App callsite and shared documentation/license inventory are registered as a follow-up batch after PR #709 is integrated.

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

## Remaining integration

- Wire the runtime into the existing assistant screen only after the active PR #709 has relinquished ownership of `LocalAiInterviewScreen`; do not edit that shared file concurrently.
- Complete DEP5/Fork inventory and shared execution-ledger registration after PR #709's shared license metadata commit is integrated, then run exact-HEAD five-gate CI.
- No real Provider interoperability or Find N2 Cloud/Local runtime acceptance is claimed by this composition-only slice.
