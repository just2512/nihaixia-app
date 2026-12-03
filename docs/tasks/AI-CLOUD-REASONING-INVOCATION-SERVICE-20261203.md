# AI-CLOUD-REASONING-INVOCATION-SERVICE-20261203 — explicit task selection, consent and dispatcher

> Status: IN_PROGRESS / isolated Stage 3 invocation coordinator
> Owner: Remote
> Base: master \`cdceef4da21f2a81617bba516c66ca64f7757fc9\`
> Branch: \`work/ai-cloud-reasoning-invocation-master-cdceef-20261203\`
> Plan: \`docs/ai-local-cloud-model-development-plan.md\` §§3, 9, 10.2, 13, 14 Stage 3, 14.1, 15

## Goal

Provide one narrow callable that resolves the explicitly selected \`textReasoning\` task at call time, loads consent for the resolved Provider, and invokes the existing Cloud reasoning Dispatcher with the exact Provider/Model IDs. This is an isolated orchestration seam for the later \`LocalAiInterviewScreen\` integration; it does not change the screen send state machine.

## Owned paths

- \`lib/services/ai_cloud_reasoning_invocation_service.dart\`
- \`test/ai_cloud_reasoning_invocation_service_test.dart\`
- \`docs/tasks/AI-CLOUD-REASONING-INVOCATION-SERVICE-20261203.md\`
- Exact Fork License registration for the three actual new paths in DEP5 and both inventory reports.

No modification to \`LocalAiInterviewScreen\`, \`LocalAiService\`, Native channel, Gateway, Dispatcher, Task Resolver, Provider/Model DTO, consent repository, Settings UI, DB schema, or existing PR-owned files.

## Contract

- The invocation service always resolves \`AiTaskKind.textReasoning\`; it never infers a Provider from a model name or chooses a default.
- A resolved Local model is rejected by this Cloud-only entry point. No Cloud failure, missing consent or Token Budget UNKNOWN triggers a Local fallback.
- The exact enabled Provider and enabled Cloud text Model must be present and the Model's Provider ID must match the resolved Provider.
- Consent is loaded against that exact Provider. Missing consent, Provider-ID mismatch or absent user-text scope fails before Dispatcher/Gateway.
- The existing Dispatcher binds both exact IDs to the unified Gateway; Gateway still re-resolves TaskSelection, checks ai_access/entitlement, reads the Vault secret only after its fail-closed budget preflight, and invokes exactly one registered adapter.
- The service is text-only: attachment, placeholder attachment prompt, tools mode and capability requests fail before task resolution.
- Gateway errors such as \`TOKEN_BUDGET_UNKNOWN\` remain typed and unchanged; the service does not retry, change providers, or choose a Local runtime.
- The consent loader is injected so production composition binds it to the provider-specific persisted consent repository. This service does not fabricate or persist user consent.
- No Chat screen/LocalAiService integration is claimed by this PR.

## Tests

Covers explicit Cloud selection and exact ID forwarding, missing consent, Provider consent mismatch, Local selection rejection without fallback, disabled Provider, tools/attachments blocked before selection or dispatch, and preservation of \`TOKEN_BUDGET_UNKNOWN\` without retry.

## Acceptance

Keep Draft until Branch validation including the new test, Flutter regression, Android arm64/JVM, PR required gate and Fork License all report SUCCESS on the exact final HEAD. The service is a composed call seam only; no real Token preflight, live Provider E2E or Find N2 acceptance is claimed.
