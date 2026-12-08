# AI-CLOUD-AUDIO-RESPONSES-RUNTIME-20261207

- Status: IN_PROGRESS / Cloud WAV runtime landed; Assistant attachment callsite and real Provider E2E remain outstanding
- Plan: `docs/ai-local-cloud-model-development-plan.md` §1.1, §3.3, §5.1–5.5, §9, §10, §12, §14 Stage 4, §15
- Owner: Remote for Cloud implementation/CI; Local for Find N2 device TRACE only
- Base: `master@b2da2e8aa7024a885e17b90c6490a766a98a7b22` (post-#780)
- Branch: `feat/cloud-audio-responses-v1-20261207`

## Implemented

- Immutable completed WAV request boundary; validates RIFF/WAVE chunks and unsigned byte values. Raw attachment limit is 5 MiB so Base64 JSON plus framing stays within the existing 8 MiB HTTP transport limit. Local recording/attachment limit is unchanged.
- Exact Provider/Model snapshot envelope; no binding metadata is serialized to Provider.
- Existing Provider-bound consent schema v3 carries a separate default-off `allowUserAudio` grant. Legacy v1 remains text-only; v2 image grants do not imply audio permission; malformed v3 audio scope fails closed.
- Existing Settings consent dialog exposes the independent audio switch; saving consent performs no network request.
- `AiOpenAiResponsesAudioAdapter` uses Responses `input_audio` with Base64 WAV, posts the same input to `/responses/input_tokens` and `/responses`, requires exact provider preflight evidence, and strictly accepts completed text output only.
- `AiCloudAudioInvocationService` pins the selected Audio model/provider and routes through the existing Gateway.
- `AiCloudAudioAppRuntime` composes the existing `AiRuntimeAccessCoordinator`, resolver, Credential Vault, consent repository, HTTP transport, Gateway and token budget policy. No new authorization, credential store, database or runtime framework.

## Scope boundary

- This slice supports WAV only because that is the current App recorder output. It does not claim arbitrary MP3 or other audio formats.
- Cloud context window may remain unset; exact Provider preflight is required. No context-window Secret is read or required.
- No automatic Provider/model switch, Local fallback, retry or replay.
- The Local transcript/recording path remains unchanged.
- Assistant `LocalAiInterviewScreen` attachment-to-Cloud callsite is not yet included; it will be a separate follow-up because #776 owns that screen in parallel.
- Real Provider Audio E2E and Find N2 device evidence are separate and currently MISSING.

## Focused regressions added/updated

- WAV structural validation and 5 MiB boundary.
- Provider/Model binding snapshot.
- Responses Adapter request shape, identical preflight/generation input, exact token evidence, context-window-unset support and consent/selection denial before HTTP.
- AppRuntime exact Gateway/Vault/preflight dispatch and AI preference/consent denial before network.
- Existing consent persistence and Settings Widget test cover v1/v2 compatibility, schema v3 default-off, explicit enable and revoke.

## Acceptance

- Exact final PR HEAD must pass the five §15 CI gates.
- Live Provider Audio E2E is not inferred from Mock/PR CI.
- Find N2 device status remains LOCAL/MISSING until a device trace is recorded.


## Manual real Provider Audio E2E

The existing `.github/workflows/cloud-text-provider-live-e2e.yml` now accepts `task=audio`, validates a 40-character target SHA and checks out that exact commit. Explicit dispatch inputs are:

- `task=audio`
- `confirm_live_provider_call=yes`
- `target_sha=<the exact #778 HEAD after all five CI gates pass>`

The Audio job requires only these GitHub Actions Secrets:

- `YANJI_CLOUD_AUDIO_E2E_BASE_URL`
- `YANJI_CLOUD_AUDIO_E2E_API_KEY`
- `YANJI_CLOUD_AUDIO_E2E_MODEL_ID`

No context-window Secret is read or required. The harness sends a generated synthetic WAV tone, not a user's recording, and verifies exactly two POSTs: matching `/responses/input_tokens` preflight followed by one `/responses` generation. It records only endpoint/method metadata and sanitized status. Live Audio Provider E2E remains MISSING until the workflow is manually dispatched and succeeds on the exact target SHA.

## 2026-12-08 Assistant App callsite

- `LocalAiInterviewScreen` now checks the explicit `audioUnderstanding` TaskSelection before routing a completed recording. Only a configured Cloud Audio selection dispatches through the existing `AiCloudAudioAppRuntime`; absent or Local selection preserves the existing Local recording path.
- The Cloud request contains only the selected WAV bytes. The current `AiCloudAudioRequest` contract has no prompt field, so a non-empty accompanying text prompt is explicitly rejected before dispatch rather than silently discarded; the user can remove the text and send the recording alone.
- Existing AppRuntime AI access/preference, Credential Vault, audio consent, selected Provider/Model, Gateway, transport and token-budget gates remain unchanged. No provider probing, retry, replay or Local fallback is added.
- The existing interview/structured TCM attachment boundary remains unchanged. Live Provider Audio E2E and Find N2 device acceptance remain independent MISSING/LOCAL evidence.

### 2026-12-08 Cloud-media-only readiness

- Cloud Audio selection independently enables recording/sending even when Local E4B is not ready. The app still reads Local status so ordinary text remains governed by its original Local/Cloud Text selection; Audio AppRuntime rechecks credentials, audio consent, selected model, Gateway and token budget at invocation.
- Normal text input remains disabled unless the Text task is configured or Local text runtime is ready. Audio is not a text fallback, and non-empty prompt text on a Cloud Audio attachment remains explicitly rejected by the current WAV-only request contract.

### 2026-12-08 Audio attachment Widget regression

- The Assistant Widget test verifies that a selected Cloud Audio task rejects non-empty accompanying prompt text before invoking the dispatcher, then accepts the unchanged completed WAV bytes after the prompt is cleared. The Local attachment inference service remains uncalled.
- This is a mocked App-callsite contract test only; it does not prove a live Provider Audio request or Find N2 device behavior.
