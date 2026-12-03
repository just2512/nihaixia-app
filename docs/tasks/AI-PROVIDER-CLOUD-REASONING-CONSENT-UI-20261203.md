# AI-PROVIDER-CLOUD-REASONING-CONSENT-UI-20261203 — manage Provider-bound data scopes

> Status: IN_PROGRESS / Provider settings consent UI
> Owner: Remote
> Base: master \`29398651ea57b42b2917a297f295cc28940745f8\`
> Branch: \`feat/ai-provider-cloud-consent-ui-master-2939865-20261203\`
> Plan: \`docs/ai-local-cloud-model-development-plan.md\` §§3, 10.2, 13, 14 Stage 3, 14.1, 15

## Goal

Expose the Provider-bound Cloud reasoning consent already persisted by \`AiCloudReasoningConsentRepository\` in the existing AI Model Settings screen. The user must explicitly see the exact Provider identity and independently choose whether the current request may include the bounded session-state snapshot and this turn's retrieved knowledge.

## Owned paths

- \`lib/screens/ai_model_settings_screen.dart\`
- \`test/ai_model_settings_screen_test.dart\`
- \`docs/tasks/AI-PROVIDER-CLOUD-REASONING-CONSENT-UI-20261203.md\`
- Exact registration of the new task card in \`.reuse/dep5\` and both Fork License reports. The screen and its existing Widget test paths are already registered on master.

No changes to Provider/Model DTO, Consent Repository, Gateway, token budget, Invocation Service, reasoning screen, Native runtime or database schema.

## UI contract

- Each Provider card displays whether its Cloud reasoning data scope is UNAUTHORIZED, AUTHORIZED with the independent optional scopes, UNKNOWN, or disabled.
- The dialog displays Provider display name, protocol adapter ID and HTTPS base URL so the grant is visibly bound to the intended endpoint.
- Current user text is a mandatory scope for text reasoning and cannot be unchecked. Revoking is the way to stop this grant.
- Session-state and knowledge scopes are independent opt-in switches and default to OFF when no valid grant exists.
- Changing Provider protocol/base URL invalidates the previous grant through the existing repository identity checks.
- Revocation removes only this Provider's consent row.
- Saving/revoking consent performs local SQLite operations only; there is no test connection, network probe, model-list lookup, API-key read or inference request.
- API Key and credentialRef are never rendered or copied into consent state. Image/audio attachments and tool calls are not covered by this text-only grant.

## Tests

- Grant only session state: user-text remains mandatory, knowledge remains off, the Provider-scoped record round-trips and UI status reflects the exact scopes.
- Revoke the same Provider grant: repository returns absent and UI status returns to UNAUTHORIZED.
- Disabled Provider cannot open or save a consent grant.

## Acceptance

Keep Draft until Branch validation including the changed Widget test, Flutter regression, Android arm64/JVM, PR required gate and Fork License all report SUCCESS on this exact final HEAD. This PR provides consent settings UI only; it does not claim Provider connectivity, token preflight, Cloud Chat-screen wiring, real Provider E2E or Find N2 acceptance.
