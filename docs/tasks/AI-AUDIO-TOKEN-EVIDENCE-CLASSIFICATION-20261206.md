# AI-AUDIO-TOKEN-EVIDENCE-CLASSIFICATION-20261206

> Status: PARTIAL / token-evidence safety contract only; no Cloud audio Adapter is claimed
> Owner: Remote
> Local boundary: Find N2 device execution and TRACE only; no Local files are changed
> Base: master@22068975d3ca6302a2096644d670229d0e794108 (post-#728 merge)
> Branch: feat/ai-audio-token-estimate-evidence-20261206
> Post-#732 synchronization: merge commit preserves the audio-owned policy/tests and the latest master workflow/license inventory/DEP5 entries; no shared Gateway test file is claimed.
> Plan: Sections 5.1-5.3, 9.1, 13.2-13.3, 14, 14.1, 15

## Goal

Prevent a Provider-reported estimate from being mislabeled as an accepted pre-dispatch input-token count. This is a prerequisite guardrail for Stage 4 audio work, not an audio feature implementation.

## Owned paths

- `lib/services/ai_token_budget_policy.dart`
- `test/ai_token_budget_policy_test.dart`
- `test/ai_provider_estimate_gateway_test.dart`
- `docs/tasks/AI-AUDIO-TOKEN-EVIDENCE-CLASSIFICATION-20261206.md`
- `.reuse/dep5`
- `docs/fork-license-file-inventory.json`

No changes to the shared Gateway, Provider DTOs, task resolver, image request path, `local_ai_interview_screen.dart`, Android/Native code, database schema, or Local device handoff.

## Implementation

- Adds `AiTokenCountSource.providerEstimate` as a distinct evidence classification.
- `AiTokenBudgetPolicy` always treats `providerEstimate` as UNKNOWN and returns `TOKEN_BUDGET_UNKNOWN`, even when its model ID, Provider ID and numeric estimate match the selected configuration.
- Adds a dedicated Gateway regression for an explicitly persisted `audioUnderstanding` selection. A test-only Adapter is registered to prove a Provider estimate below the configured input budget still returns `TOKEN_BUDGET_UNKNOWN` and no Adapter invocation occurs.
- The token-budget policy regression separately proves `providerEstimate` remains UNKNOWN for a selected Cloud text model. Neither test establishes production audio protocol support.
- Retains existing `providerPreflight` behavior for a protocol contract that the selected adapter is allowed to use as request-budget evidence. Existing exact OpenAI Responses image/text preflight behavior is not changed.
- Adds a focused policy regression with a deliberately small estimated count, proving the estimate cannot authorize dispatch merely because it is below the configured input budget.

## Audio protocol evidence and boundary

- OpenAI's current audio guide documents audio through Chat Completions, Realtime, and dedicated transcription workflows. The current CLI Responses resource schema also exposes a `response_input_audio` type, so Responses audio is a candidate that must be checked rather than ruled out.
- The `/responses/input_tokens` reference currently describes its `input` as text, image, or file and does not document `response_input_audio`. Until the generate and count endpoints have a matching, model-specific contract (or an exact live contract test), do not assume the image adapter's existing preflight payload is valid for audio.
- OpenAI's `POST /audio/transcriptions` returns usage in the response; that is post-request accounting, not pre-dispatch token evidence. A transcription endpoint is ASR, not automatically equivalent to semantic audio understanding.
- Gemini documents `countTokens` before inference and a fixed audio rate of 32 tokens/second. Google support explicitly states that this count cannot guarantee the request fits `inputTokenLimit`, provides no published maximum safety margin, omits `responseSchema`, and has additional per-request token overhead. It therefore remains an estimate unless a separately validated conservative upper-bound contract is established.
- A raw byte cap or an unverified duration field is not a substitute for a token upper bound. Do not send audio and then rely on response usage, a 400 response, or retry to repair the preflight decision.

Reference material:
- OpenAI audio input guide: https://developers.openai.com/api/docs/guides/audio-chat-completions
- OpenAI Responses resource schema (includes `response_input_audio`): https://developers.openai.com/api/reference/cli/resources/responses
- OpenAI Responses input-token preflight contract: https://developers.openai.com/api/reference/cli/resources/responses/subresources/input_tokens/methods/count
- OpenAI transcription reference: https://developers.openai.com/api/reference/resources/audio/subresources/transcriptions/methods/create
- Gemini token counting (updated 2026-12-03): https://firebase.google.com/docs/ai-logic/count-tokens
- Google support answer on the lack of a countTokens fit guarantee (2026-10-29): https://discuss.ai.google.dev/t/need-authoritative-preflight-fit-guarantee-for-counttokens-vs-generatecontent-with-audio/191312

## Not implemented / not claimed

- No Gemini, OpenAI Chat Completions, or transcription Adapter is registered for `audioUnderstanding`.
- No audio format/duration/byte contract, request serializer, response parser, or stable audio error map is claimed.
- No live Provider call, audio capability evidence, or Find N2 device acceptance is claimed.
- No Local-to-Cloud, Provider-to-Provider, or model fallback/retry behavior is added.
- The Stage 4 audio exit condition remains MISSING until a real protocol adapter, a provable pre-dispatch budget bound, contract tests, and separately recorded live Provider evidence exist.

## Acceptance

- The estimate-classification policy regression must pass on the exact final PR HEAD.
- `git show --check` and `tool/check_fork_license_inventory.py` must pass.
- Branch validation, Flutter regression, Android arm64/JVM, PR required gate, and Fork License must all be SUCCESS on the exact final HEAD; SKIPPED is not PASS.
- After merge, verify the actual merge SHA and master Push CI. Local device-only states remain independently MISSING/UNKNOWN until backed by Find N2 TRACE.


## Post-#728 baseline synchronization

- Latest base: `master@22068975d3ca6302a2096644d670229d0e794108`.
- Parent implementation/restack SHA before this task-card-only update: `bd0ded125a3dfb87b147f24f4d85daa73d355bd5`; branch `feat/ai-audio-token-estimate-evidence-20261206`.
- Regular merge commit incorporates #728's scoped model editor regression; audio token policy/source/tests and no-dispatch behavior are unchanged.
- Local `git diff --check`: PASS. `tool/check_fork_license_inventory.py`: PASS ? 1165 changed paths, 15 deletions, exact DEP5 path/expression coverage.
- Previous-parent-SHA CI (not transferable to this task-card update): Fork License SUCCESS (`47611034004`); Branch validation and Flutter full regression IN_PROGRESS (`47611034020`); Android arm64/JVM and PR required gate have not yet reported.
- This remains a token-evidence safety prerequisite only. No Cloud audio Adapter, validated generation/preflight audio protocol pair, real Provider E2E or Find N2 audio result is claimed. `audioUnderstanding` remains UNKNOWN.


## 2026-12-06 text Gateway regression extension

- Extends the recording test Adapter to accept both textReasoning and audioUnderstanding, while keeping dispatch count observable.
- Adds an explicit persisted Cloud textReasoning selection and a Gateway-level test proving a matching Provider estimate still returns TOKEN_BUDGET_UNKNOWN before Adapter invocation.
- The existing audioUnderstanding Gateway regression remains unchanged in intent. Both task paths now prove the shared Gateway cannot promote an estimate into dispatch authorization.
- No production adapter, live audio request, protocol capability, or Find N2 result is added.


## 2026-12-06 missing-count Provider estimate regression

- Adds a policy test for `providerEstimate` evidence with no numeric `promptTokens`.
- The decision must remain UNKNOWN with `TOKEN_BUDGET_UNKNOWN` and `canDispatch=false`; a missing number cannot be interpreted as zero or an accepted budget.
- This is a contract regression only. No audio adapter, provider preflight guarantee, live request, or Find N2 result is claimed. The new exact HEAD requires all five gates again.


## 2026-12-06 Gateway missing-count no-dispatch regression

- Extends the test-only Provider estimate evidence fixture to support a missing numeric prompt-token count.
- Adds an audioUnderstanding Gateway regression proving that missing numeric Provider estimate evidence returns TOKEN_BUDGET_UNKNOWN before the Adapter is invoked (dispatch count remains zero).
- No production Gateway/Adapter behavior changes; no audio capability or live Provider evidence is claimed.
- Exact commit: 721af680f3c429311ad7781af38f0beb88240e3a. All five required gates must pass on the final PR HEAD.


## Exact-HEAD acceptance close-out — 2026-12-06

- Final PR HEAD: `64fb9fbfb98b87ace7975e207229c20b8c88c597`.
- Branch validation / static analysis / changed tests: SUCCESS (run `47635497665`, job `146037614397`).
- Flutter full regression: SUCCESS (run `47635497665`, job `146037614655`).
- Android arm64 APK + JVM: SUCCESS (run `47635497665`, job `146039787073`).
- PR required gate: SUCCESS (run `47635497665`, job `146041202523`).
- Fork License inventory/boundary: SUCCESS (run `47635497514`, job `146037571553`).
- All five required gates are PASS on this exact HEAD. No result is inherited from an earlier SHA.
- Audio capability remains UNKNOWN: this PR proves no-dispatch on unverified/missing token estimates only; it does not add a production Audio Adapter, a matched generation/preflight upper-bound contract, live Provider evidence, or Find N2 evidence.


## Post-#732 master synchronization — 2026-12-06

- Latest master baseline: 8c03e414463832d7f7f16d84cc4051e5fc935f2c (PR #732 merged).
- Regular merge commit: 37e9e19f25e3db3cc1d5903d499ae76670fea9e9; no force-push or Native/Gateway ownership changes.
- Resolved only the additive shared .reuse/dep5 and license-inventory conflicts; both the audio-owned entries and #732 live-E2E workflow entries are retained.
- tool/check_fork_license_inventory.py: PASS — 1,167 changed paths, 15 deletions, exact DEP5 path/expression coverage.
- The current exact HEAD still requires all five §15 gates. Audio remains UNKNOWN; this synchronization does not add an Audio Adapter or live audio evidence.
