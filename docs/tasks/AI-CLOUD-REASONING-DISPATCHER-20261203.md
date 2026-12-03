# AI-CLOUD-REASONING-DISPATCHER-20261203 — compose the explicit Stage 3 text path

> Status: IN_PROGRESS / request-to-Gateway dispatch composition
> Owner: Remote
> Base: master \`c931028e11cc09afb749ad17d1136370a7749a66\`
> Branch: \`work/ai-cloud-reasoning-dispatcher-master-c931028-20261203\`
> Plan: \`docs/ai-local-cloud-model-development-plan.md\` §§3, 9, 13, 14, 14.1, 15

## Goal

Provide one production callable that composes the existing provider-bound request builder, unified model Gateway, OpenAI Chat Completions response envelope and strict request/evidence decoder for the Stage 3 text-only cloud reasoning path.

## Owned paths

- \`lib/services/ai_cloud_reasoning_dispatcher.dart\`
- \`test/ai_cloud_reasoning_dispatcher_test.dart\`
- \`docs/tasks/AI-CLOUD-REASONING-DISPATCHER-20261203.md\`
- Exact Fork License registration for the three actual new paths in \`.reuse/dep5\` and both inventory reports.

No modification to the shared Gateway, token-budget policy, Provider DTO, ReasoningRequest/Response codec, LocalAiService, Local Native channel, Settings UI, DB schema, or any other open PR-owned file.

## Contract

- The caller must explicitly supply the selected Provider ID, ModelConfig ID and an in-memory provider-bound data-scope confirmation.
- Request construction is delegated to \`AiCloudReasoningRequestBuilder\`; the exact Provider and Model IDs are forwarded to \`AiModelGateway.invoke\` as expected-selection bindings.
- The only dispatch task is \`textReasoning\`; the Gateway remains responsible for ai_access/AI-enabled checks, live task resolution, exact adapter registry selection, Vault secret access, token-budget preflight and re-checking access before dispatch.
- The only accepted adapter result is the typed \`AiOpenAiChatCompletionsResponse\`; arbitrary maps or untyped results are rejected.
- The final content is decoded by \`AiCloudReasoningResponseAdapter\` against the original immutable \`ReasoningRequest\`. Request mismatch or invalid evidence remains UNKNOWN/EMPTY/PARSE_FAILED according to the existing codec.
- Tool/capability requests and image/audio attachment requests fail closed before the Gateway is invoked.
- The dispatcher performs no retries, no provider fallback, no Local-to-Cloud automatic routing, no action authorization and no IO except the single injected Gateway invocation.
- Consent remains in-memory only in this task. It does not claim that the Settings UI has persisted or collected provider data-scope consent.
- The task does not supply a tokenizer or provider preflight. If Gateway token-budget evidence is missing or unverifiable, the Gateway must continue to return \`TOKEN_BUDGET_UNKNOWN\` and not send a request.
- Real Provider E2E and persisted user consent remain subsequent Stage 3/9 acceptance requirements; no external account availability is claimed.

## Tests

- Valid request/response composition binds provider/model IDs and exact task.
- Provider mismatch, denied data scope, tools/capability and attachments stop before Gateway invocation.
- Gateway error codes remain stable and safe.
- Unexpected adapter return type is rejected.
- Response request-ID mismatch remains UNKNOWN.
- Gateway is called at most once; no retry or alternate provider is attempted.

## Acceptance

Keep Draft until Branch validation including this test, Flutter regression, Android arm64/JVM, PR required gate and Fork License all report SUCCESS on the exact final HEAD. This PR provides the deterministic dispatch composition only; it does not claim persisted consent, real provider credentials, provider E2E, or Find N2 acceptance.
