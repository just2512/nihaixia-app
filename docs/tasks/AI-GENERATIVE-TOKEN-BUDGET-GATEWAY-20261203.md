# AI-GENERATIVE-TOKEN-BUDGET-GATEWAY-20261203 — enforce token budget before dispatch

> Status: GATEWAY ENFORCEMENT MERGED (#673) / CONCRETE MODEL-BOUND TOKEN COUNTER MISSING
> Owner: Remote
> Historical base: master \`13256a56452cdcc5f10d6e4fad9f606d12dc6668\`
> Historical merged branch: \`work/ai-gateway-token-budget-preflight-master-13256-20261203\`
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

## Original acceptance gate — satisfied by merged PR #673

The original Gateway-enforcement acceptance required the focused Gateway tests, Flutter regression, Android arm64/JVM, PR required gate and Fork License all to report SUCCESS on one exact final HEAD. All five were satisfied on PR #673 final HEAD `75273aac1b2ebe1ce248d07a9ebe783f8816797c`; the exact job/run evidence is recorded in the 2026-12-03 closeout section below.

This acceptance completes only the deterministic Gateway enforcement slice. It does not claim a concrete tokenizer implementation, a real Provider preflight endpoint, live Provider E2E or Find N2 device acceptance.


## Historical rebase before PR #673

- Updated base: `master@40fb8f227a76c4209f00f72ac60bff00830a57f4`, now includes the Provider/Model selection pin checks from PR #672.
- This branch retains its injected token-evidence preflight and fail-closed generation budget behavior; the Gateway `invoke` API and tests now also preserve the exact Provider/Model selection snapshot contract.
- Added regression coverage proving changed Provider or Model selections fail before the Vault secret read and before Adapter dispatch.
- Shared DEP5 and inventory reports were rebuilt from current master and extended only with this PR's task card. The prior #672 task entry and all earlier master records remain present.
- All five gates must be re-run on the new combined Gateway HEAD; prior #673 SHA results are historical only.


## 2026-12-03 current closeout — Gateway enforcement merged

- PR [#673](https://github.com/just2512/nihaixia-app/pull/673) is MERGED at `5523d9ae93888f368c6bd17b4a8a20c53cbbde57`; final PR HEAD `75273aac1b2ebe1ce248d07a9ebe783f8816797c`.
- Exact final HEAD gates: Branch validation job `143981636269` SUCCESS; Flutter regression job `143981635928` SUCCESS; Android arm64/JVM job `143985320692` SUCCESS; PR required gate job `143987347721` SUCCESS; Fork License run `47026809476` SUCCESS.
- Gateway now fails generative dispatch with `TOKEN_BUDGET_UNKNOWN` before Vault read / Adapter dispatch when no `AiTokenBudgetEvidenceProvider` is registered. With a provider, evidence is verified against the exact selected model and explicit protocol overhead, then access is rechecked before dispatch.
- **Not implemented:** there is still no production `AiTokenBudgetEvidenceProvider`, concrete pinned Tokenizer runtime/asset, or provider-specific preflight adapter. Tests use an injected fake evidence provider only. The App chat screen has no Cloud invocation wiring. The Chat Completions response `usage` is post-hoc and cannot be used as pre-dispatch evidence.
- Do not create another Gateway enforcement PR. The next code task is a concrete, version-pinned token-count source for an explicitly supported model/provider. Until such a source has a verifiable tokenizer or published preflight contract, keep affected generative calls blocked as `TOKEN_BUDGET_UNKNOWN`; do not estimate from characters, silently truncate, default to a provider, or fallback to Local.
- Once a real preflight source is merged and covered, wire the Cloud invocation to the explicit user-selected task model in `LocalAiInterviewScreen` as a separate change; pass role instructions and provider-scoped knowledge/session data independently, and keep attachments/tools excluded from the text-only path.