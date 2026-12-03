# AI-GATEWAY-PIN-CLOUD-SELECTION-20261202 — provider/model binding for scoped cloud requests

> Status: IN_PROGRESS / Stage 3 dispatch-boundary hardening
> Owner: Remote
> Base: master \`d4a82f6dbccd43ad195ddceb96117053708f411a\`
> Branch: \`fix/ai-gateway-pin-provider-selection-master-d4a82f6-20261202\`
> Plan: \`docs/ai-local-cloud-model-development-plan.md\` §§3, 5, 10, 13, 14, 15

## Goal

Bind provider-scoped prompt consent and model-specific request assembly to the exact Provider and ModelConfig that the Gateway resolves immediately before dispatch. If the user changes the selected Provider or ModelConfig between request assembly and Gateway invocation, fail closed instead of silently sending the request to the new selection.

## Owned paths

- \`lib/services/ai_model_gateway.dart\`
- \`test/ai_model_gateway_test.dart\`
- \`docs/tasks/AI-GATEWAY-PIN-CLOUD-SELECTION-20261202.md\`
- Exact Fork License registration for the new task card in \`.reuse/dep5\` and both inventory reports. Gateway and Gateway test paths are already registered on master.

## Contract

- \`expectedProviderId\` is optional for existing callers. When supplied it must exactly match the resolved cloud Provider ID.
- \`expectedModelConfigId\` is optional for existing callers. When supplied it must exactly match the resolved ModelConfig ID.
- Provider mismatch returns \`AI_PROVIDER_SELECTION_CHANGED\`; model mismatch returns \`AI_MODEL_SELECTION_CHANGED\`.
- Both checks run after task selection resolution but before Adapter dispatch and before \`readCredential()\`; the resolver's reference-existence check does not expose the secret value.
- No automatic re-resolution, provider fallback, or silent rerouting is added. Existing callers that do not supply expectations retain current behavior.
- The successful path test now supplies both expected IDs to prove the binding contract.

## Tests

- Provider changes after consent: fail before Vault secret read and before adapter call.
- Model changes under the same Provider: fail before secret read and adapter call.
- Exact expected Provider and ModelConfig: continue through normal adapter dispatch.
- Existing Local Native gate, cloud entitlement, Vault, adapter ambiguity and post-Vault access recheck tests remain intact.

## Explicit exclusions

No UI persistence or consent storage, no provider account call, no prompt builder or response codec changes, no database migration, no Native runtime changes and no Find N2 claim. The caller still owns provider-specific consent and passes the expected IDs; this PR makes the Gateway enforce those expectations.

## Acceptance

Keep Draft until Branch validation including changed tests, Flutter regression, Android arm64/JVM, PR required gate and Fork License are SUCCESS on this exact HEAD. SKIPPED/CANCELLED is not PASS.


## Rebase after PR #671

- Updated base: `master@5bffdd8f085850eaa63c678250d1cd11755ae476`, which includes PR #671 merge `5bffdd8f085850eaa63c678250d1cd11755ae476`.
- Preserved this task's Gateway and Gateway test changes on top of the new base; no #671-owned request-builder files are modified.
- Shared DEP5 and Fork inventory were reconstructed from current master and then extended only with this PR's task-card path. The three #671 paths remain registered.
- All five gates must be re-run on the new final HEAD; the prior `e292a45b...` results are historical only.
