# AI-GENERATIVE-TOKEN-BUDGET-GATEWAY-20261203 — enforce token budget before dispatch

> Status: IN_PROGRESS / Gateway enforcement and regression coverage
> Owner: Remote
> Base: master \`13256a56452cdcc5f10d6e4fad9f606d12dc6668\`
> Branch: \`work/ai-gateway-token-budget-preflight-master-13256-20261203\`
> Plan: \`docs/ai-local-cloud-model-development-plan.md\` §§9, 14 Stage 3, 15

## Goal

Wire the existing pure \`AiTokenBudgetPolicy\` into the only model-dispatch boundary, \`AiModelGateway.invoke()\`. A generation request must have exact token evidence bound to its resolved ModelConfig and explicit protocol overhead before any Adapter is invoked.

## Owned paths

- \`lib/services/ai_model_gateway.dart\`
- \`test/ai_model_gateway_test.dart\`
- \`docs/tasks/AI-GENERATIVE-TOKEN-BUDGET-GATEWAY-20261203.md\`
- Exact Fork License registration for the task card; the existing Gateway/test code paths are already present in the master Fork inventory.

## Contract

- Adds an injected \`AiTokenBudgetEvidenceProvider\` contract that receives the exact resolved model, request and short-lived credential; it must not log or retain request contents or credentials.
- The provider returns \`AiTokenCountEvidence\` plus an explicitly known \`protocolOverheadTokens\`. The existing \`AiTokenBudgetPolicy\` verifies evidence identity against the selected ModelConfig and computes the remaining input budget.
- Generative calls without a registered evidence provider return \`TOKEN_BUDGET_UNKNOWN\` before Gateway reads the secret or dispatches an Adapter.
- Provider errors, malformed evidence, missing token counts, missing/negative overhead and model-identity mismatches fail closed as \`TOKEN_BUDGET_UNKNOWN\`.
- A proven prompt over budget returns \`TOKEN_BUDGET_EXCEEDED\`; the Adapter is not called.
- After asynchronous preflight, the Gateway rechecks current AI access before dispatch. A settings/entitlement change during preflight prevents the request.
- The generation policy is not applied to Embedding/Reranker task keys; those use their independent \`maxInputTokens\`, \`maxBatchItems\`, \`maxCandidates\` and \`maxCandidateTokens\` contracts.

## Important implementation boundary

This PR adds the enforcement contract and Gateway gate only. It does not invent a tokenizer or Provider token-count endpoint. The current Chat Completions adapter's response \`usage\` is post-hoc and cannot prove pre-dispatch budget. Until a concrete pinned-tokenizer / Provider-preflight / Local-runtime counter is wired, generative dispatch without one remains UNKNOWN and is blocked. No character-ratio estimate, silent truncation, retry or alternate-provider fallback is introduced.

## Tests

- Existing successful Gateway tests use an injected test-only exact evidence provider.
- No evidence provider: fail closed before reading the secret and before Adapter dispatch.
- Exact prompt evidence over the remaining budget: \`TOKEN_BUDGET_EXCEEDED\`, no Adapter call.
- Missing count evidence or overhead: \`TOKEN_BUDGET_UNKNOWN\`, no Adapter call.
- AI access disabled while asynchronous token preflight is pending: final access recheck blocks dispatch.

## Acceptance

Keep Draft until Branch validation including \`test/ai_model_gateway_test.dart\`, Flutter regression, Android arm64/JVM, PR required gate and Fork License all report SUCCESS on the exact final HEAD. This PR does not claim a concrete tokenizer implementation, a real Provider preflight endpoint, live Provider E2E or Find N2 device acceptance.


## Rebase after PR #672

- Updated base: `master@40fb8f227a76c4209f00f72ac60bff00830a57f4`, now includes the Provider/Model selection pin checks from PR #672.
- This branch retains its injected token-evidence preflight and fail-closed generation budget behavior; the Gateway `invoke` API and tests now also preserve the exact Provider/Model selection snapshot contract.
- Added regression coverage proving changed Provider or Model selections fail before the Vault secret read and before Adapter dispatch.
- Shared DEP5 and inventory reports were rebuilt from current master and extended only with this PR's task card. The prior #672 task entry and all earlier master records remain present.
- All five gates must be re-run on the new combined Gateway HEAD; prior #673 SHA results are historical only.
