# AI-AUDIO-TOKEN-EVIDENCE-CLASSIFICATION-20261206

> Status: PARTIAL / token-evidence safety contract only; no Cloud audio Adapter is claimed
> Owner: Remote
> Local boundary: Find N2 device execution and TRACE only; no Local files are changed
> Base: master@d06f51145733b1e2e2954ba9dae5d125c6723085
> Branch: feat/ai-audio-token-estimate-evidence-20261206
> Post-#727 synchronization: merge commit will preserve the audio-owned changes and the latest Stage 6 master inventory/DEP5 entries; no shared Gateway test file is claimed.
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
