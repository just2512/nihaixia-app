# AI-GENERATIVE-TOKEN-BUDGET-POLICY-20261202 — fail-closed preflight policy

> Status: IN_PROGRESS / isolated deterministic policy and provenance-bound tests
> Owner: Remote
> Base: master \`423082e57400de7bb952545f8144fff1a0bb8194\`
> Branch: \`work/ai-token-budget-policy-master-9cc1937-20261202\`
> Plan: \`docs/ai-local-cloud-model-development-plan.md\` §§9, 13, 14, 14.1, 15

## Goal

Implement the deterministic decision layer for the generation-model token budget described in plan §9. The caller must provide token-count evidence bound to the exact selected model and an explicitly known protocol-overhead count. The policy reserves \`maxOutputTokens\` from \`contextWindowTokens\` and returns ALLOWED, EXCEEDED or UNKNOWN.

## Owned paths

- \`lib/services/ai_token_budget_policy.dart\`
- \`test/ai_token_budget_policy_test.dart\`
- \`docs/tasks/AI-GENERATIVE-TOKEN-BUDGET-POLICY-20261202.md\`
- Exact Fork License registration for these paths in \`.reuse/dep5\` and both inventory reports.

No changes to \`AiModelConfig\`, Repository, Gateway, Provider Adapter, Native runtime, database schema or existing PR-owned files.

## Contract

- Every count evidence item carries \`modelConfigId\` and \`modelIdentifier\`; both must match the currently selected model.
- Tokenizer evidence must match both the model's pinned \`tokenizerId\` and \`tokenizerRevision\`.
- Provider preflight evidence is valid only for a cloud model and its exact \`providerId\`; the model identifier is checked independently.
- Local runtime evidence is valid only for a local model and the selected \`localAssetId\`; when the model config declares a fingerprint, the evidence must match it.
- Missing count evidence, mismatched provenance, unpinned tokenizer, unknown source or unknown protocol overhead returns \`TOKEN_BUDGET_UNKNOWN\`; no character-count ratio or implicit zero overhead is used.
- Available input budget is \`contextWindowTokens - maxOutputTokens - protocolOverheadTokens\`.
- Prompt tokens above that budget return \`TOKEN_BUDGET_EXCEEDED\`; fitting model-bound counts return ALLOWED.
- The policy does not tokenize, truncate, mutate the prompt, send network requests or integrate into Gateway. Dispatch integration is a subsequent Stage 3 task after the current Gateway/Provider PR batch is integrated.

## Tests

Covers exact fit, provider preflight overflow, missing count, unknown overhead, tokenizer ID/revision mismatch, Provider mismatch, model config/model ID mismatch, Local asset/fingerprint mismatch, runtime/source mismatch, negative counts and non-generative task rejection.

## Acceptance

Keep Draft until Branch validation including the new tests, Flutter regression, Android arm64/JVM, PR required gate and Fork License all report SUCCESS on the exact final HEAD. This PR supplies the deterministic preflight policy only; it does not claim end-to-end Gateway budget enforcement or real Provider/Find N2 acceptance.


## Rebase closeout — 2026-12-02

Rebased from the pre-#662 baseline to post-#662 master `9c478066886f0c6bc572f56abe354484fef8c60a`. Existing #658–#662 license entries are retained from master; this PR adds only its three token-budget paths. Prior SHA CI evidence does not carry forward.


## Rebase closeout — 2026-12-02

Rebased to master after Cloud Reranker integration at `d4a82f6dbccd43ad195ddceb96117053708f411a`. Existing Stage 2/3/6 inventory entries are retained; this PR adds only the three token-budget paths. All CI must pass again on the resulting HEAD.
