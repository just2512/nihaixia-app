# AI-CLOUD-AUDIO-CONSENT-SCOPE-20261207

- Status: IN_PROGRESS / consent model, persistence and settings slice
- Plan: `docs/ai-local-cloud-model-development-plan.md` §9, §12, §14 Stage 4, §15
- Owner: Remote
- Base: stacked on PR #743, which carries the latest-master Stage 4 Audio request and dispatch contracts
- Scope: Provider-bound audio attachment consent only

## Owned files

- `lib/models/ai_cloud_reasoning_consent.dart`
- `lib/data/ai_cloud_reasoning_consent_repository.dart`
- `lib/screens/ai_model_settings_screen.dart`
- `test/ai_cloud_reasoning_consent_repository_test.dart`
- `test/ai_model_settings_screen_test.dart`
- This task card and the required Fork License records

## Contract

- Audio permission is an independent, default-off Provider-bound scope; text/image grants do not imply audio permission.
- Consent schema advances from v2 to v3. Existing v1 text consent remains text-only. Existing v2 image consent retains its image grant but receives `allowUserAudio=false`.
- Schema v3 requires explicit boolean values for both image and audio scopes. Missing or malformed values fail closed.
- Provider ID, adapter ID, HTTPS base URL and provider creation identity remain bound to the grant.
- Credential references and API keys are never written to consent storage.
- UI exposes a separate audio attachment switch, default-off, and does not issue a network request when saving consent.

## Exclusions

- No Audio Provider endpoint, adapter, token preflight, or model capability is selected here.
- No Assistant attachment callsite, shared Gateway, Local Native runtime, or Find N2 device test is changed.
- No legacy consent is silently upgraded to audio permission.

## Acceptance

- Repository tests cover v1 and v2 compatibility, v3 round-trip, default-off audio and secret exclusion.
- Settings widget test covers default-off, explicit enable and persisted scope.
- Exact final PR HEAD must pass all five required CI gates; no skipped gate counts as PASS.
- Live Provider E2E and Find N2 device acceptance remain separate.
