# AI-GENERATIVE-TOKEN-BUDGET-POLICY-20261202 — fail-closed preflight policy

> Status: IN_PROGRESS / isolated deterministic policy and tests
> Owner: Remote
> Base: master \`9cc193775685a73ef20f8d8e90738bc585628a38\`
> Branch: \`work/ai-token-budget-policy-master-9cc1937-20261202\`
> Plan: \`docs/ai-local-cloud-model-development-plan.md\` §§9, 13, 14, 14.1, 15

## Goal

Implement the deterministic decision layer for the generation-model token budget described in plan §9. The caller must provide a preflight token count with verifiable provenance and an explicitly known protocol-overhead count. The policy reserves \`maxOutputTokens\` from the model's \`contextWindowTokens\` and returns ALLOWED, EXCEEDED or UNKNOWN.

## Owned paths

- \`lib/services/ai_token_budget_policy.dart\`
- \`test/ai_token_budget_policy_test.dart\`
- \`docs/tasks/AI-GENERATIVE-TOKEN-BUDGET-POLICY-20261202.md\`
- Exact Fork License registration for these paths in \`.reuse/dep5\` and both inventory reports.

No changes to \`AiModelConfig\`, Repository, Gateway, Provider Adapter, Native runtime, database schema or existing PR-owned files.

## Contract

- Supported preflight sources: pinned tokenizer ID + revision, an explicit cloud Provider preflight count, or the selected Local Runtime's own count.
- Tokenizer source without a pinned revision is UNKNOWN.
- Provider preflight is valid only for a cloud model; Local Runtime counts are valid only for a local model.
- Missing prompt-token count, unverified source or unknown protocol overhead returns \`TOKEN_BUDGET_UNKNOWN\`; no character-count ratio or implicit zero overhead is used.
- Available input budget is \`contextWindowTokens - maxOutputTokens - protocolOverheadTokens\`.
- Prompt tokens above that budget return \`TOKEN_BUDGET_EXCEEDED\`; fitting exact/preflight counts return ALLOWED.
- The policy does not tokenize, truncate, mutate the prompt, send network requests or integrate into Gateway. Dispatch integration is a subsequent Stage 3 task after the current Gateway/Provider PR batch is integrated.

## Tests

Covers exact-fit, one-over-budget, missing count, missing overhead, unpinned tokenizer revision, source/runtime mismatch, Local Runtime provenance, negative counts and rejection of non-generative task models.

## Acceptance

Keep Draft until Branch validation including the new test, Flutter regression, Android arm64/JVM, PR required gate and Fork License all report SUCCESS on the exact final HEAD. This PR supplies the deterministic preflight policy only; it does not claim end-to-end Gateway budget enforcement or real Provider/Find N2 acceptance.
