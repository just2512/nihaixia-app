# AI-CLOUD-IMAGE-APP-RUNTIME-20261206 - Stage 4 Cloud image slice

> Status: IN_PROGRESS / Cloud image adapter and App runtime slice only
> Owner: Remote
> Local boundary: Find N2 device execution/TRACE only; this task does not request a Local device run
> Base: master 0a3bf691fa880564b4c88ff989751c1fe7d203a5 (post-#735 merge)
> Branch: feat/ai-stage4-cloud-multimodal-20261206
> Code commits: 05b8a8cd240e20fe12a23b1b5620857f6d12915f (runtime); a06365c2382a4fcc8c43f5e13ff50a97fbf2ceff (byte-range validation)
> Plan: docs/ai-local-cloud-model-development-plan.md Sections 5, 9, 10, 12, 13, 14, 14.1, 14.2, 15

## Goal

Implement a bounded Cloud image-understanding request path as the image slice of Stage 4, reusing the existing ai_access + AI master-switch coordinator, persisted Provider/Model selection, Credential Vault, Provider-bound data-scope consent, and AiModelGateway.

This task does not claim Stage 4 complete. Audio understanding and the user-facing Assistant/chat attachment callsite remain separate unfinished slices.

## Owned paths

- lib/models/ai_cloud_image_request.dart
- lib/models/ai_cloud_reasoning_consent.dart
- lib/models/ai_cloud_image_dispatch_request.dart
- lib/data/ai_cloud_reasoning_consent_repository.dart
- lib/services/ai_cloud_image_app_runtime.dart
- lib/services/ai_cloud_image_invocation_service.dart
- lib/services/ai_openai_responses_image_adapter.dart
- lib/services/ai_model_gateway.dart
- lib/screens/ai_model_settings_screen.dart
- test/ai_cloud_image_request_test.dart
- test/ai_cloud_image_invocation_service_test.dart
- test/ai_openai_responses_image_adapter_test.dart
- test/ai_cloud_reasoning_consent_repository_test.dart
- test/ai_model_gateway_test.dart
- test/ai_model_settings_screen_test.dart
- docs/tasks/AI-CLOUD-IMAGE-APP-RUNTIME-20261206.md

DEP5 and the Fork inventory record the exact Stage 4 paths, including this task card. The shared execution ledger is intentionally deferred: open PR #720 also owns Section 186 from the same master baseline. After #720's ledger update is integrated, Remote will append the Stage 4 entry as the next sequential section on the updated master. This branch does not modify the execution ledger or either PR-template file.

## Implementation contract

- Task key is imageUnderstanding. An explicit image-task model is honored; when no dedicated image selection exists, the existing resolver's configured text-model inheritance is honored without model-name heuristics or capability probes.
- Only the current user prompt and the explicitly attached in-memory image bytes are representable in the request. No local path, URI, attachment ID, session snapshot, knowledge excerpt, tool output, or hidden Assistant context enters the Provider payload.
- Accepted images are JPEG, PNG, and WebP with matching leading format signatures. Prompt UTF-8 length is capped at 32 KiB and image bytes at 5 MiB to remain within the existing 8 MiB HTTP request limit after Base64 encoding.
- The OpenAI Responses adapter is selected only by the exact registered openai-responses adapter / openai-responses-v1 protocol contract. The endpoint is derived from the selected HTTPS Provider base URL. No default Provider, alternate protocol, model-name inference, probe, retry, or fallback is added.
- Token preflight sends the same pinned prompt/image content as inference to /responses/input_tokens. Unknown/malformed token evidence fails closed before generation.
- The image data scope is a separate Provider-bound consent field, default-off. Consent persistence advances to schema v2; a legacy v1 text grant remains usable for its prior scopes but maps allowUserImage=false. The selected Provider identity and endpoint must still match the stored consent.
- The UI exposes the image scope separately from text/session/knowledge scope and states that image attachment data is not authorized until explicitly enabled. API keys and credentialRef are never written to the consent record.
- All requests continue through the existing AiModelGateway and AiRuntimeAccessCoordinator; each request rechecks the single signed ai_access entitlement and AI master switch. Native AiModelAccessGate is not changed.
- Responses are strict: incomplete, refused, malformed, non-text, tool/action, or unexpected payloads are not executed or treated as successful answers. Provider errors expose stable sanitized codes only.
- The preflight path preserves typed sanitized Provider errors, while untyped failures remain TOKEN_BUDGET_UNKNOWN; no raw Provider response body or credential is surfaced.
- Execution uses only the existing Local and Remote workstreams. Remote owns this Cloud code, tests, task card, ledger, DEP5, inventory, PR and CI. Local owns Find N2 device execution and raw TRACE. No Integration/Architecture actor or third-party review dependency is introduced.

## Explicit exclusions

- Audio understanding / ASR adapters and consent scope.
- Assistant, interview-screen, or chat attachment callsite wiring.
- Provider live-account E2E; no API key is requested in chat, added to source, or placed in CI.
- Local image runtime, Local Reranker, Find N2 execution, release-signing/trust-anchor restoration, model installation, DB schema changes, and user AI master-switch redesign.
- No claim that image understanding or Stage 4 as a whole is production-complete.

## Automated coverage

- Image prompt/byte bounds, supported MIME/signature validation, immutable byte ownership, and unsigned-byte validation.
- Explicit/inherited task selection, Provider identity binding, text+image consent checks, Local/unconfigured denial, and Gateway denial.
- Exact image payload parity between token preflight and generation, exact endpoint/model pinning, and no network dispatch for invalid contracts.
- Consent migration v1 -> v2 without silently granting image scope; consent revocation/UNKNOWN blocks preflight and generation.
- Strict response decoding, unsupported tool/non-text output rejection, sanitized Provider errors, and UNKNOWN token preflight behavior.
- Existing Settings/Gateway regression suites retain AI master-switch and entitlement enforcement.

## Verification at registration

- Connected Windows session has Python but no flutter, dart, or java executable in PATH. No local Dart/Flutter test or analyzer result is claimed.
- git diff --check is required before commit.
- Exact final PR HEAD must report SUCCESS for Branch validation, Flutter regression, Android arm64/JVM, PR required gate, and Fork License. SKIPPED is not PASS.
- After merge, check the actual merge SHA and master Push Flutter, Android, and Fork License workflows independently.
- No Find N2 device PASS is claimed by CI or desktop execution.

## Current close-out

Stage 4 image slice remains partial until exact-HEAD CI is green and a separately recorded real Provider test is available. Audio and Assistant attachment callsite work remain open. Device-only states remain MISSING/UNKNOWN unless supported by a real Find N2 TRACE.


## AppRuntime test follow-up branch

- Branch: test/ai-stage4-cloud-image-runtime-20261206
- Base: current #723 head 3810957411a41c8d92e8e6c2a48d712159904b48
- Added: test/ai_cloud_image_app_runtime_test.dart
- Coverage: real SQLite repository + test Credential Vault + Runtime Access Coordinator + AiCloudImageAppRuntime + MockClient, covering AI preference/ai_access denial before secret/network access, explicit image selection, §14 inherited current text-model selection, exact token-preflight and generation calls, and Provider image-scope denial before network dispatch.
- This branch is stacked on #723 because it tests code introduced there. It does not change the #720-owned chat/interview call-site files.
- Local Flutter/Dart execution remains unavailable; exact PR-head CI is the automated test evidence. MockClient coverage is not live Provider E2E.

## 2026-12-06 AppRuntime authorization-race regression

- Commit: `f255ffef8af67a5c8bb8dd4bb53bac86bcc74247`.
- Added end-to-end AppRuntime tests over the real SQLite repositories, test Credential Vault, `AiRuntimeAccessCoordinator`, Gateway and MockClient.
- The first race disables the AI master switch while `/responses/input_tokens` is in flight; the test expects `AI_DISABLED` and asserts that `/responses` is never called.
- The second race revokes the verified `ai_access` entitlement during the same preflight; the test expects `AI_ACCESS_DENIED` and asserts that `/responses` is never called.
- These tests exercise the existing Gateway's post-preflight access recheck. They do not add a second authorization mechanism, use real credentials, or claim live Provider E2E.
- A third AppRuntime regression changes the persisted Provider HTTPS base URL while token preflight is in flight; the Gateway must return `AI_PROVIDER_SELECTION_CHANGED`, with no generation request sent.
- Local Dart/Flutter execution is unavailable on the connected Windows host. Exact-final-HEAD Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License remain mandatory.

## 2026-12-06 strict response-envelope regression

- Added a focused Adapter test matrix for multiple assistant messages, a non-assistant role, an incomplete message, and an explicit refusal block.
- The test asserts the exact sanitized rejection code for each malformed/unsupported envelope and confirms exactly one generation HTTP request was made for each scenario; no ambiguous content is accepted as an answer.
- Production parser behavior is unchanged. This closes a direct assertion gap in the existing strict-response contract and does not wire the chat/interview attachment callsite or claim live Provider E2E.


## 2026-12-06 post-#728 synchronization and response-envelope coverage

- Latest base: `master@22068975d3ca6302a2096644d670229d0e794108`.
- Parent implementation/restack SHA before this task-card-only update: `8326c42a00693f274957380479b798906d8be5be`; branch `feat/ai-stage4-cloud-multimodal-20261206`.
- The branch contains the strict response-envelope test commit `eaafd27e51b2032e41ba8a0bb3e52839a588b617` and a normal merge commit from post-#728 master. The PR diff remains restricted to the Stage 4 image-owned paths; no #720-owned Assistant callsite file is included.
- New response-envelope regression rejects multiple assistant messages, non-assistant role, incomplete message and explicit refusal with stable codes; production parser behavior is unchanged.
- Local `git diff --check`: PASS. `tool/check_fork_license_inventory.py`: PASS ? 1173 changed paths, 15 deletions, exact DEP5 path/expression coverage.
- Previous-parent-SHA CI (not transferable to this task-card update): Fork License SUCCESS (`47610943851`); Branch validation SUCCESS and Flutter full regression IN_PROGRESS (`47610943850`); Android arm64/JVM and PR required gate have not yet reported.
- Live Provider E2E remains MISSING. Chat/interview image attachment call-site wiring remains blocked by #720 ownership/dependency. Audio remains UNKNOWN; no Find N2 result is claimed.


## 2026-12-06 malformed credential no-dispatch regression

- Added an Adapter regression covering null, empty, whitespace-only, carriage-return and newline-containing credentials.
- Both token preflight and image generation must return the sanitized `AI_CREDENTIAL_INVALID` code before any HTTP request; the recording client must remain at zero requests for every invalid value.
- Test-only change; production credential handling, consent, model selection and network transport are unchanged.
- Commit: `4a7ba8f34df6146fba98f6ce31535c6de48e03d3`. All five required CI gates must pass on the resulting exact PR HEAD. No live Provider E2E or Assistant attachment callsite is claimed.


## Post-#732 master synchronization — 2026-12-06

- Latest master baseline: 8c03e414463832d7f7f16d84cc4051e5fc935f2c (PR #732 merged).
- Regular merge commit: 8dbd9992d6891bf84d3fcb86c9059fd6d750b17a; shared DEP5 and license inventory retain both the image-owned entries and #732 live Provider workflow entries.
- tool/check_fork_license_inventory.py: PASS — 1,175 changed paths, 15 deletions, exact DEP5 path/expression coverage.
- Image runtime and AppRuntime tests remain in this slice. Assistant attachment callsite remains blocked by #720 ownership of lib/screens/local_ai_interview_screen.dart. Audio remains UNKNOWN; no live Provider or Find N2 evidence is inferred.


## 2026-12-06 — manual real Provider E2E harness

The existing image Adapter test file now includes an opt-in live Provider test, registered only when `YANJI_CLOUD_IMAGE_E2E_CONFIRM=yes`. The manual-only hosted workflow checks out the exact target SHA and injects Provider configuration from Actions Secrets.

The live test uses a small generated geometric PNG fixture (no user data), performs one real `/responses/input_tokens` preflight and one real `/responses` generation request, and requires verified positive preflight token evidence plus a non-empty assistant text response. It exercises the exact configured Provider base URL and model identifier. It does not log credentials, headers, image bytes, request payloads or response bodies.

Required Actions Secrets:
- `YANJI_CLOUD_IMAGE_E2E_BASE_URL`
- `YANJI_CLOUD_IMAGE_E2E_API_KEY`
- `YANJI_CLOUD_IMAGE_E2E_MODEL_ID`
- `YANJI_CLOUD_IMAGE_E2E_CONTEXT_WINDOW_TOKENS`
- `YANJI_CLOUD_IMAGE_E2E_MAX_OUTPUT_TOKENS`

This is adapter-level live Provider evidence only. It does not prove production App Gateway/consent composition, Assistant/chat attachment callsite wiring, audio understanding, Find N2 behavior or full Stage 4 completion. Until the manual workflow succeeds on the exact target SHA, live Cloud Image Provider E2E remains MISSING/UNKNOWN.


## 2026-12-06 current baseline and independent image close-out

- Current master baseline: `0a3bf691fa880564b4c88ff989751c1fe7d203a5`; current PR branch: `feat/ai-stage4-cloud-multimodal-20261206`. The PR checks, not this task card, are the source of truth for the current exact HEAD.
- The branch is synchronized with current master by merge commit `78a9877ecfa79969f79f38ce26a9ee1f354230a5`. The shared DEP5 and Fork inventory union retains both the Stage 4 image entries and the #725/#734/#735 master entries; current Fork License CI on this exact HEAD is SUCCESS.
- Added a manual-only image live Provider test harness using a generated PNG fixture, provider token preflight and generation. This is a harness, not a completed live Provider run.
- The image Adapter/AppRuntime slice is independent of #720's Assistant/chat attachment callsite. The callsite remains unfinished in its own owner branch; it does not block this adapter-only code slice from integration once this slice's own CI and live Provider acceptance pass.
- Every new commit requires all five gates to rerun on its exact SHA; earlier SHA results do not transfer. No Find N2 device PASS is claimed.
- Stage 4 as a whole remains partial: audio understanding and Assistant/chat attachment callsite are still open; no live Provider or device evidence is inferred from mocks or CI.


## 2026-12-06 exact-head CI refresh and master delta

- Latest master after PR #737 merge: `a407e84495a984c7edbcb5fd0b811e96736ee8d9`.
- Last verified #723 branch head before this task-card refresh: `0af6d8e0ad5c59a3399d776354ace8b15b8db7ad`; it is based on `65f4c525406b35e081169979a4c6a6dfcc31fecb` and is now one commit behind master.
- The only master delta after that base is PR #737's test-only correction in `test/ai_cloud_reranker_adapter_test.dart`; no Image-owned production file changed.
- Exact #723 head `0af6d8e0ad5c59a3399d776354ace8b15b8db7ad` completed all five required PR gates: Branch validation run `47662564486`, Flutter regression `47662564486`, Android arm64/JVM `47662564486`, PR required gate `47662564486`, and Fork License run `47662564437` — all SUCCESS.
- This task-card update is a new commit and invalidates the previous exact-head CI as final acceptance evidence. The branch must be synchronized with latest master and all five gates must pass on the resulting final HEAD before merge.
- Cloud Image live Provider E2E remains MISSING because the required `YANJI_CLOUD_IMAGE_E2E_*` repository secrets are not configured. Audio and #720-owned Assistant attachment callsite remain separate Stage 4 gaps. No Find N2 device PASS is claimed.

## 2026-12-08 Assistant App callsite

- `LocalAiInterviewScreen` now checks the explicit `imageUnderstanding` TaskSelection before routing a selected photo. Only a configured Cloud Image selection dispatches through the existing `AiCloudImageAppRuntime`; absent or Local selection preserves the existing Local attachment path.
- The Cloud request is built from the App-owned selected image bytes, detected supported MIME type and the current user prompt. File paths, conversation history, RAG/knowledge snapshots and tool state are not fields in the request DTO and are not sent.
- Existing AppRuntime authorization, AI preference, Credential Vault, consent, selected Provider/Model, Gateway, transport and token-budget gates remain the only Cloud execution path. No provider probing, retry, replay or Local fallback is added.
- The existing interview/structured TCM attachment boundary remains unchanged; this callsite is for ordinary Assistant attachments only.
- Widget regression verifies that the current selected image bytes and prompt enter the Cloud Image dispatcher and that the Local service does not receive the attachment. Live Provider Image E2E and Find N2 device acceptance remain independent MISSING/LOCAL evidence.

### 2026-12-08 Cloud-media-only readiness

- Assistant readiness now resolves Text, Image and Audio TaskSelection independently. An explicit Cloud Image/Audio model bypasses only the Local E4B status prerequisite for its matching attachment route; ordinary text remains disabled unless Cloud Text or Local text runtime is ready.
- Camera/Image actions require the Image selection; recording requires the Audio selection. `ai_access` and AI-enabled state remain required by the shared access coordinator and AppRuntime. No media TaskSelection means the existing Local path is unchanged.
- Widget regression asserts the Cloud Image route sends the selected bytes even when Local `getStatus` reports E4B not ready; this is not a real-provider or Find N2 device acceptance result.
