# AI-CLOUD-CHAT-ADAPTER-PROVIDER-BINDING-20261207 — Stage 3 Adapter Boundary

> Status: IN_PROGRESS / final adapter contract validation implemented; exact-HEAD CI pending
> Owner: Remote (adapter, focused tests, task card, DEP5/license registration, PR and CI)
> Stacked base: PR #753 `fix/embedding-index-activation-cas-restack-20261207` @ `6b380cfec46d1904948e222bdd4ad50874e7e4fb`
> Plan: `docs/ai-local-cloud-model-development-plan.md` §§5.1, 5.2, 5.5, 14 Stage 3 and 15

## Problem

The Chat Completions adapter validates the task, explicit selection, Cloud runtime and protocol IDs, but its final protocol boundary did not re-check:
- `ModelConfig.enabled`;
- `ProviderConfig.enabled`;
- `ModelConfig.providerId == ProviderConfig.providerId`.

The Gateway and Resolver are the primary selection/authorization path, but the adapter must still reject an internally inconsistent or disabled resolved binding before opening the Provider request. Other Cloud adapters already perform these checks.

## Owned paths

- `lib/services/ai_openai_chat_completions_adapter.dart`
- `test/ai_openai_chat_completions_adapter_test.dart`
- `.github/workflows/flutter-tests.yml`
- `.github/workflows/fork-license-compliance.yml`
- `docs/tasks/AI-CLOUD-CHAT-ADAPTER-PROVIDER-BINDING-20261207.md`
- Exact DEP5 and Fork License inventory registration for this task card only

No changes to #720-owned chat/interview callsites, Cloud Text request assembly, Gateway, Resolver, Credential Vault, Local runtime, SSE parser/transport, other Provider adapters, or shared UI/settings.

## Change

Before token-limit checks, credential validation, request serialization or HTTP dispatch, the adapter now requires:
- the selected ModelConfig is enabled;
- the selected ProviderConfig is enabled;
- the ModelConfig is bound to the exact selected Provider ID.

Contract failures use the existing sanitized `AI_OPENAI_CHAT_MODEL_CONTRACT_MISMATCH` error. No credential is sent and no network request occurs.

## Tests

A focused adapter regression covers:
- disabled ModelConfig;
- disabled ProviderConfig;
- mismatched ModelConfig.providerId.

Each case asserts the stable contract error and zero transport calls. Existing explicit task/protocol, HTTPS, credential-header, SSE framing, completion, usage and no-retry tests remain unchanged.

## Non-goals

- No change to Provider protocol or request payload.
- No implicit Provider/Model fallback, credential lookup or model-list probing.
- No call-site modification and no live Provider E2E claim.
- No Find N2 device result.

## Acceptance

The final PR HEAD must pass Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License. SKIPPED/MISSING/UNKNOWN are not PASS. Because this PR is stacked on #753 (which is stacked on #742), retarget to master and rerun all five gates after its parent branches are integrated. Text Provider E2E remains separate and must use the real hosted-secret workflow.


## Stacked PR acceptance

The Flutter and Fork License workflows previously filtered `pull_request` base branches to `master/integration` and `master`, respectively. That prevented a PR targeting an independent feature branch from receiving exact-HEAD branch validation, full Flutter regression, Android arm64/JVM, PR required gate and Fork License results. The PR trigger filters are removed; push branch filters, workflow permissions, job conditions and every test/gate remain unchanged. This makes future stacked PRs eligible for the same automated acceptance without changing acceptance criteria.
