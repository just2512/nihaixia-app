# AI-CLOUD-REASONING-CONSENT-STORE-20261203 — persist provider-bound Cloud data scopes

> Status: IN_PROGRESS / persistent consent repository
> Owner: Remote
> Base: master \`cdceef4da21f2a81617bba516c66ca64f7757fc9\`
> Branch: \`work/ai-cloud-reasoning-consent-store-master-09b444-20261203\`
> Plan: \`docs/ai-local-cloud-model-development-plan.md\` §§3, 10.2, 13, 14 Stage 3, 14.1, 15

## Goal

Persist the three existing Cloud reasoning data scopes for one exact Provider connection, then produce the existing \`AiCloudReasoningConsent\` value for the privacy request builder. This fills the explicit persistence gap documented by the Stage 3 privacy-boundary task without introducing a second Provider/Model/Gateway contract.

## Owned paths

- \`lib/models/ai_cloud_reasoning_consent.dart\`
- \`lib/data/ai_cloud_reasoning_consent_repository.dart\`
- \`lib/services/ai_cloud_reasoning_request_builder.dart\` (replace its local consent DTO with a backward-compatible type alias)
- \`test/ai_cloud_reasoning_consent_repository_test.dart\`
- \`docs/tasks/AI-CLOUD-REASONING-CONSENT-STORE-20261203.md\`
- Exact Fork License registration for the four added paths in DEP5 and both inventory reports.

No changes to DatabaseHelper schema/version, Settings UI, Provider/Model DTO, Gateway, token-budget policy/evidence provider, chat screen, LocalAiService, Native runtime or other open PR-owned paths.

## Persistence contract

- Reuse the existing \`user_settings\` key/value table; no migration or schema change.
- Store only schema version, Provider ID, protocol adapter ID, HTTPS Base URL, Provider creation timestamp, the three Boolean data scopes and grant timestamp.
- Never store API key, secret, credentialRef, prompt content, session state, knowledge text, evidence IDs or request history.
- User text scope is mandatory for a text-reasoning grant. Session-state and knowledge scopes are independent optional permissions.
- No record means no consent. Malformed/unsupported records load as absent/UNKNOWN and cannot authorize a request.
- Saving requires an enabled Provider row whose persisted ID, protocol, base URL and creation timestamp exactly match the caller's current snapshot.
- Loading rechecks the persisted Provider identity. Editing the base URL or protocol, deleting/recreating the Provider ID, or disabling it invalidates the old grant. Recreated Provider IDs cannot inherit historical consent.
- Revocation removes only that Provider's namespaced row.

## Tests

Eight focused FFI/SQLite tests cover no-consent default, scope round-trip, no credentialRef persistence, base URL/adapter changes, Provider recreation, stale-snapshot save rejection, disabled Provider/user-text requirement, malformed stored JSON and per-Provider revoke.

## Acceptance

Keep Draft until Branch validation including this new test, Flutter regression, Android arm64/JVM, PR required gate and Fork License all report SUCCESS on the exact final HEAD. This PR establishes persistent consent storage only. No Settings UI, production Chat caller, tokenizer/Provider preflight, live Provider E2E or Find N2 device acceptance is claimed.
