# AI-CLOUD-TEXT-REASONING-20261129 — TokenRouter OpenAI Chat Completions

> Status: IN_PROGRESS / Batch 1 (SSE + provider adapter contract)
> Owner: Remote (runtime + adapter); Integration (ledger and Fork License inventory single-writer)
> Baseline: `master@08141fd9882a7047e42a96e442646f99f095330e`
> Branch: `work/ai-cloud-tokenrouter-chat-20261129`
> Test fixture supplied by user: TokenRouter / OpenAI-compatible / `deepseek/deepseek-v4.1-flash-1017-free` (validation fixture only; not a product default or long-term provider decision)
> Plan: `docs/ai-local-cloud-model-development-plan.md` §§13, 14, 14.1, 14.2, 15, 16, 18

## 1. TokenRouter test fixture (not a frozen product provider)

The following values describe one test connection used to validate the OpenAI-compatible Chat Completions + SSE path. They do **not** select TokenRouter as the App's default, preferred, bundled, or permanent provider.

- Test fixture provider ID: `tokenrouter`
- Test fixture display name: `TokenRouter`
- Batch 1 fixture adapter ID: `tokenrouter` (isolated validation adapter; it must not become the only product adapter)
- Protocol ID under test: `openai-chat-completions-v1`
- Fixture Base URL: `https://api.tokenrouter.com/v1`
- Fixture route: `POST /chat/completions` relative to the configured Base URL
- Fixture authentication: `Authorization: Bearer <API_KEY>`
- Fixture model ID: `deepseek/deepseek-v4.1-flash-1017-free`
- Fixture task: `text_reasoning` only
- Fixture request style: OpenAI Chat Completions SSE, one choice, no tool calls, no automatic retry or provider fallback.

**Product-level provider selection contract**

1. Provider/model selection is user-owned configuration. The user may create/configure multiple providers, add the model IDs they choose, and select a model independently for each supported task. No provider or model in this task is a product default.
2. `providerId` identifies one saved connection; `protocolAdapterId` identifies the implementation capable of speaking that provider's API protocol. They must not be conflated. The generic Gateway resolves the user's current saved selection and dispatches through the matching registered protocol adapter.
3. Any user-configured provider that conforms to a supported protocol and its authentication/endpoint contract may be selected. For OpenAI Chat Completions-compatible providers, the product path should use a protocol-level adapter driven by the saved Base URL and Model ID, not a hard-coded vendor host or model slug.
4. Providers with a different request/response protocol or authentication contract require a corresponding adapter. “User can choose the provider” does not mean an arbitrary proprietary API can be called safely without a matching adapter.
5. No automatic model discovery, provider probing, provider ranking, hidden default selection, provider switching, or local/cloud fallback. A provider/model is used only after the user explicitly selects it.

Official references reviewed on 2026-11-29 for this fixture:
- Model page: https://www.tokenrouter.com/models/deepseek/deepseek-v4.1-flash-1017-free/
- OpenAI-compatible setup: https://docs.tokenrouter.com/en/integrations/openai-compatible
- The catalogue identifies this fixture model as Text and lists OpenAI Chat Completions. This verifies the test target, not a product-level vendor preference.

Important unverified fixture facts:
- A model slug containing `free` is not evidence that every account has access or that usage is unconditionally free. The catalogue labels the billing type Pay as you go and shows a zero listed rate at review time; account eligibility, actual billing and quotas require a real account request.
- The public model page did not establish a dependable context-window/tokenizer contract, maximum output, account-specific rate limit, or complete SSE edge-case behavior. Do not invent values. `contextWindowTokens`, `maxOutputTokens`, and tokenizer metadata remain explicit user-configured model metadata until an authoritative limit is available.
- No API key is included in this task card, source, fixtures, PR body, TRACE or chat. The user must enter it into the in-app Credential Vault. Do not ask the user to paste it into chat.

## 2. Existing code to reuse (confirmed on baseline)

- `AiModelGateway` and `AiModelTaskAdapter`: only dispatch boundary; exact adapterId/protocolId/taskKind matching; it checks the current AI access snapshot and resolves the selected task again.
- `AiTaskModelResolver`: current Provider/Model/TaskSelection and opaque credentialRef resolution.
- `AiCredentialVault`: secure storage only; Gateway supplies the transient secret to the adapter at call time.
- `AiHttpTransport`: existing HTTPS-only, redirect-rejecting, bounded request/response transport with stable errors and no retries. Extend this boundary for streaming; do not create a second HTTP client/transport stack.
- `ReasoningRequest`, `ReasoningKnowledgeAnswerAdapter`, `ReasoningResponseCodec` and `ReasoningRequestPromptFormatter`: reuse the existing App-owned structured response and evidence/source validation contracts. A cloud adapter must not trust model-provided source IDs or bypass the codec/adapter.
- `AiModelConfigRepository`: reuse existing SQLite tables and frozen schema. No new provider/model database or duplicate DTOs.

A material integration gap was found on the current baseline: `main.dart` assembles the single `AiRuntimeAccessCoordinator` but does not yet assemble an `AiModelGateway`, and the existing assistant text request path does not call that Gateway. A provider adapter by itself is therefore not an end-to-end feature. Batch 2 explicitly owns Gateway assembly and the selected-cloud-text call path.

## 3. Batch boundaries

### Batch 1 — Provider adapter and streaming contract

Allowed paths:
- `lib/services/ai_http_transport.dart` (add bounded streaming POST; preserve current buffered API behavior)
- `lib/services/ai_openai_sse_parser.dart` (new pure SSE framing/content parser)
- `lib/services/ai_tokenrouter_chat_adapter.dart` (new TokenRouter text adapter)
- `lib/models/ai_cloud_text_request.dart` (new typed request, only if existing contracts cannot express the necessary prompt sections without misrepresenting Native-only transport fields)
- `test/ai_http_transport_test.dart`
- `test/ai_openai_sse_parser_test.dart` (new)
- `test/ai_tokenrouter_chat_adapter_test.dart` (new)
- This task card only; Integration owns the execution ledger separately.

Batch 1 requirements:
1. HTTP streaming must retain HTTPS-only, no userinfo/fragment, no redirects, no credential forwarding, request and response byte caps, one total bounded deadline, safe typed errors, and no retry.
2. SSE framing must survive arbitrary network chunk boundaries, UTF-8 code-point splits, CR/LF/CRLF boundaries, comments, multi-line data fields, empty events, usage-only final events and the terminal `[DONE]` marker.
3. The OpenAI Chat parser must accept only the selected text delta contract; reject malformed JSON, unexpected event content, multiple choices, tool/function calls, missing/empty content, truncation (`finish_reason=length`), interrupted streams and missing terminal completion. Do not silently turn partial output into a successful response.
4. The adapter must use the configured Base URL and exact configured Model ID; send only the necessary Chat Completions fields; use the Vault secret only in the call-scoped Authorization header; never log headers, credentials, prompt text or raw provider bodies.
5. Stable error codes must distinguish authorization, rate limit, provider server failure, unsupported response/content type, malformed event/JSON, empty output, output truncation, timeout, network/TLS failure and interrupted/unknown stream.
6. No model probing, model-list discovery, provider switching, local/cloud fallback, automatic retry, tool execution or image/audio capability registration.
7. Mock tests must cover success, chunk fragmentation, arbitrary UTF-8 split, malformed/empty/interrupted streams, HTTP errors, redirects, caps, timeouts, secret redaction and no replay.

### Batch 2 — User-selected provider through a protocol-level adapter

Batch 2 must start from the latest master after Batch 1 is merged and re-audit the call graph. It owns:
- `lib/main.dart` (assemble one repository, Vault, task resolver, adapter registry, Gateway and scoped access; do not create another coordinator)
- the smallest required assistant request/service seam and its tests (expected to include `lib/screens/local_ai_interview_screen.dart` and/or a narrowly scoped service)
- a protocol-level OpenAI Chat Completions adapter contract (adapter identity is protocol-based, not TokenRouter/provider-ID-based)
- `test/main_test.dart` or a focused runtime-scope test, plus request-path behavior tests
- this task card only if new evidence requires an update; ledger remains Integration-owned.

Batch 2 requirements:
1. Call `AiModelGateway.invoke(taskKind: textReasoning, ...)` for the user's explicitly selected cloud text model; do not call adapter/transport directly from UI.
2. The Gateway must dispatch by the saved ProviderConfig's `protocolAdapterId` and ModelConfig's `apiProtocolId`. Do not encode TokenRouter as the only registered/allowed provider or as a default selection.
3. For OpenAI Chat Completions-compatible providers, the protocol adapter must use the selected ProviderConfig's HTTPS Base URL and the selected ModelConfig's exact Model ID. It must not hard-code `api.tokenrouter.com`, the TokenRouter provider ID, or the DeepSeek fixture model ID. Add tests using at least one alternate test host/provider ID and a different model identifier so vendor lock-in is detected.
4. Providers with non-OpenAI-compatible protocols may be selected only when the corresponding protocol adapter is implemented and registered. Do not claim universal protocol support from one adapter.
5. The actual app request must carry the original user text, current mode, current validated session state, bounded App knowledge/evidence context and the existing response schema in a Cloud-specific prompt assembly. Do not pretend cloud transport receives the Native-only `session_state_context` channel.
6. Decode and validate the returned structured response through existing App contracts, then resolve citations back to App-owned sources. Model-generated source IDs remain untrusted.
7. Keep Native E4B's two-phase finalize/reject handshake exclusive to Native requests. Cloud requests must not call Native finalize/reject. Give cloud success/failure/UNKNOWN an explicit idempotent persistence contract; do not replay an uncertain provider request.
8. A configured Cloud selection must fail as Cloud failure/UNKNOWN when unavailable; never silently fall back to Native E4B or another provider. A legacy unconfigured Native path may remain only as a documented compatibility behavior until the product selection migration is resolved; it must never be used after an explicit cloud selection.
9. The user-selected provider/model must be re-resolved on every request. A settings change or AI/entitlement revocation during async preparation must prevent dispatch or prevent a result being committed as current success.
10. Test no-token, disabled AI, invalid/unknown entitlement, disabled/deleted provider/model, missing credential, Vault errors, unregistered adapter, selected Cloud success, structured-response rejection, timeout/interrupted stream UNKNOWN, repeated taps/no duplicate request, persistence failure and no automatic fallback.
11. Do not add a second repository, provider registry, credential store, entitlement feature, model catalogue or background polling service. Reuse the existing user-defined ProviderConfig, ModelConfig and TaskSelection contracts. UI work remains coordinated with the Stage 8 settings PR; do not create a parallel settings surface.

## 4. Explicit exclusions

- No changes to Native `MainActivity.kt`, `AiModelAccessGate.kt`, E4B prompts, native history/replay semantics or Native Channel contracts.
- No changes to schema version, ProviderConfig/ModelConfig/TaskSelection DTO contracts, License Token format or `ai_access`.
- No image/audio adapter; model catalogue currently establishes only Text for this task. Stage 4 remains separate.
- No Embedding/Reranker, VectorIndexStore, index generation, retrieval algorithm or Golden snapshot change.
- No settings UI duplication. Stage 8 PR #645 owns its existing UI paths; coordinate rather than edit those paths concurrently.
- No Find N2 device PASS. Device/credential secure-storage validation remains a separate real-device handoff after cloud code and CI close.
- No source changes to execution ledger or architecture/audit normative docs by Remote; Integration/Architecture/Audit retain their documented single-writer ownership.

## 5. Acceptance and status semantics

Each PR is a small independently reviewable slice. The final PR HEAD must pass all five required gates: Branch validation, Flutter regression, Android arm64/JVM, PR required gate, Fork License. SKIPPED is not PASS. Re-check post-merge master Push CI after each merge.

Provider-contract mock tests do not prove account access. The overall Stage 3 cannot be marked PASS until a real request through the in-app Gateway with the selected model and Vault-held key produces a validated response and a redacted TRACE; the actual account request is currently BLOCKED on the user's secure in-app credential entry. Do not claim real E2E before that evidence exists.

At task creation: Batch 1 IN_PROGRESS; Batch 2 NOT_STARTED; real provider call UNKNOWN/BLOCKED on credential and account availability; device validation UNKNOWN.
