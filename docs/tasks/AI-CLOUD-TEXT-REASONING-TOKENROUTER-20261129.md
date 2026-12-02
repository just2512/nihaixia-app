# AI-CLOUD-TEXT-REASONING-20261129 — TokenRouter OpenAI Chat Completions

> Status: IN_PROGRESS / Batch 2A (provider-neutral OpenAI Chat Completions adapter; Gateway wiring NOT_STARTED)
> Owner: Remote (runtime, adapter, shared ledger and Fork License inventory single-writer)
> Current batch baseline: `master@8dcd6bbe9417ecd670e65f00891dd5b9357bb4ea`
> Current branch: `work/ai-openai-chat-protocol-adapter-master-8dcd6-20261130`
> Batch 1 PR #648 merged at `8dcd6bbe9417ecd670e65f00891dd5b9357bb4ea`; original Batch 1 baseline was `master@08141fd9882a7047e42a96e442646f99f095330e`.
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
- This task card only; Remote owns and updates the execution ledger separately.

Batch 1 requirements:
1. HTTP streaming must retain HTTPS-only, no userinfo/fragment, no redirects, no credential forwarding, request and response byte caps, one total bounded deadline, safe typed errors, and no retry.
2. SSE framing must survive arbitrary network chunk boundaries, UTF-8 code-point splits, CR/LF/CRLF boundaries, comments, multi-line data fields, empty events, usage-only final events and the terminal `[DONE]` marker.
3. The OpenAI Chat parser must accept only the selected text delta contract; reject malformed JSON, unexpected event content, multiple choices, tool/function calls, missing/empty content, truncation (`finish_reason=length`), interrupted streams and missing terminal completion. Do not silently turn partial output into a successful response.
4. The adapter must use the configured Base URL and exact configured Model ID; send only the necessary Chat Completions fields; use the Vault secret only in the call-scoped Authorization header; never log headers, credentials, prompt text or raw provider bodies.
5. Stable error codes must distinguish authorization, rate limit, provider server failure, unsupported response/content type, malformed event/JSON, empty output, output truncation, timeout, network/TLS failure and interrupted/unknown stream.
6. No model probing, model-list discovery, provider switching, local/cloud fallback, automatic retry, tool execution or image/audio capability registration.
7. Mock tests must cover success, chunk fragmentation, arbitrary UTF-8 split, malformed/empty/interrupted streams, HTTP errors, redirects, caps, timeouts, secret redaction and no replay.

### Batch 2A — Provider-neutral OpenAI Chat Completions protocol adapter

This is a deliberately isolated protocol slice. It is independent of the Stage 2 Cloud/Native Gate correction at the code-contract level because it does not call or assemble Gateway, Coordinator or Native runtime. The current-master Stage 2 Cloud/Native Gate correction is tracked by PR #658; this provider-neutral adapter slice is tracked by PR #659. Its purpose is to make the already-merged TokenRouter fixture implementation replaceable by a protocol-level adapter before App wiring begins.

Branch for this slice: `work/ai-openai-chat-protocol-adapter-master-8dcd6-20261130`, based on `master@8dcd6bbe9417ecd670e65f00891dd5b9357bb4ea`.

Owned paths:
- `lib/services/ai_openai_chat_completions_adapter.dart` (new generic adapter)
- `test/ai_openai_chat_completions_adapter_test.dart` (new protocol contract regressions)
- This task card only; Remote owns Fork License inventory and ledger updates.

Protocol contract:
1. Adapter ID is `openai-chat-completions`; API protocol ID is `openai-chat-completions-v1`. ProviderConfig.providerId remains arbitrary user identity and is never used as adapter identity.
2. Use the selected ProviderConfig HTTPS Base URL, appending `/chat/completions` to its configured base path, and the exact selected ModelConfig.modelIdentifier. No fixed vendor host, provider ID or model slug.
3. This adapter supports the OpenAI Chat Completions SSE contract with call-scoped `Authorization: Bearer` credentials. Providers requiring a different auth header, request schema, response schema or endpoint contract require their own adapter; do not coerce those into this protocol.
4. Preserve HTTPS-only, query/userinfo/fragment rejection, no redirects, request/response caps, one total deadline, typed redacted errors, cancel semantics, no retries and no provider fallback from the already-merged transport/parser.
5. Keep text_reasoning only, one choice, text-only content. Reject tool/function calls, refusal, malformed/incomplete/truncated output and unsupported finish reasons. Do not register image/audio/embedding/reranking capability.
6. Return typed content plus optional provider-reported prompt/completion/total token usage. Missing/malformed usage remains UNKNOWN; never infer token counts from character count.
7. Tests must exercise the TokenRouter sample as one fixture **and** a distinct providerId, display name, HTTPS host/base path, model ID and credential, plus unsafe URL rejection, usage-present/usage-missing, chunked UTF-8, HTTP failures, stream errors, truncation, no retry and secret redaction.
8. This slice does not register the adapter in main.dart, instantiate Gateway, change UI or claim an in-App cloud request. Those remain Batch 2B and require the current-master Stage 2 replacement PR #658 to be merged first.

### Batch 2B — Gateway assembly and explicitly selected Cloud text path

Batch 2B must start from a fresh latest-master baseline only after BOTH current replacement PRs have merged and their post-merge master Push CI has been checked: (1) PR #658 Cloud/Native Gate independence, and (2) PR #659 provider-neutral protocol adapter. Neither PR alone is sufficient because Batch 2B must register/use the protocol-level adapter behind the corrected Stage 2 Gateway gate. Re-audit the complete call graph from that exact master SHA. It may be prepared in parallel with Stage 8 UI, but must not duplicate the settings surface. It owns:
- `lib/main.dart` (assemble one repository, Vault, task resolver, adapter registry, the protocol-level adapters, Gateway and scoped access; reuse the single existing `AiRuntimeAccessCoordinator`)
- the smallest required assistant request/service seam and its tests (expected to include `lib/screens/local_ai_interview_screen.dart` and/or a narrowly scoped service)
- `test/main_test.dart` or a focused runtime-scope test, plus request-path behavior tests
- Cloud-specific prompt assembly, runtime-aware idempotent persistence, token-budget preflight and revocation-safe commit boundary
- this task card only if new evidence requires an update; ledger remains Remote-owned.

Batch 2B requirements:
1. Call `AiModelGateway.invoke(taskKind: textReasoning, ...)` for the user's explicitly selected cloud text model; do not call adapter/transport directly from UI.
2. The Gateway must dispatch by the saved ProviderConfig's `protocolAdapterId` and ModelConfig's `apiProtocolId`, using the provider-neutral protocol adapter from Batch 2A. Never encode TokenRouter as the only registered/allowed provider or as a default selection.
3. Providers with non-OpenAI-compatible protocols may be selected only when their corresponding adapter and authentication contract are implemented and registered. Do not claim universal protocol support from one adapter.
4. The actual App request must carry the original user text, current mode, current validated session state, bounded App knowledge/evidence context and the existing response schema in a Cloud-specific prompt assembly. Do not reuse the Native prompt envelope's `NATIVE_SESSION_STATE_CONTEXT` marker or pretend Cloud receives Native-only `session_state_context`; include `SessionStateSnapshotPromptFormatter` output inside actual Chat messages with a Cloud-specific transport marker.
5. Decode and validate the returned structured response through existing App contracts, then resolve citations back to App-owned sources. Model-generated source IDs remain untrusted.
6. Keep Native E4B's two-phase finalize/reject handshake exclusive to Native requests. Cloud requests must not call Native finalize/reject. Give Cloud success/failure/UNKNOWN an explicit idempotent persistence contract in the existing turn ledger/conversation store; do not create a second ledger/table or replay an uncertain provider request. Recovery must distinguish Cloud from Native and must not emit inaccurate Native-specific terminal text.
7. A configured Cloud selection must fail as Cloud failure/UNKNOWN when unavailable; never silently fall back to Native E4B or another provider. Image/audio attachments must not be silently dropped or sent through the text adapter; until a matching multimodal adapter exists, fail closed. Tool/action proposals must go through App's existing proposal decoder/gate, explicit user confirmation and deterministic App execution; never execute provider tool_calls or treat model text as execution.
8. The user-selected provider/model must be re-resolved on every request. A settings change or AI/entitlement revocation during async preparation must prevent dispatch. If access is revoked while a provider request is in flight, do not persist the returned answer as current success; record the correct non-success/UNKNOWN terminal state and never replay.
9. Implement the plan §9.1 input-budget preflight: use the exact selected model tokenizer or a documented provider estimate endpoint. Character counts must be labelled CHARACTERS and tokenCount remains UNKNOWN; never convert characters to guessed tokens. If the request cannot be proven to fit, conservatively omit whole messages/evidence blocks at source boundaries or reject before dispatch; preserve omitted IDs and reasons. Capture provider-returned token usage from Batch 2A; if absent or malformed, leave usage UNKNOWN.
10. Test no-token, disabled AI, invalid/unknown entitlement, disabled/deleted provider/model, missing credential, Vault errors, unregistered adapter, selected Cloud success, structured-response rejection, timeout/interrupted stream UNKNOWN, revocation during preparation and in-flight response, repeated taps/no duplicate request, persistence failure and no automatic fallback.
11. Do not add a second repository, provider registry, credential store, entitlement feature, model catalogue or background polling service. Reuse the existing user-defined ProviderConfig, ModelConfig and TaskSelection contracts. UI work remains coordinated with the Stage 8 settings PR; do not create a parallel settings surface.

## 4. Explicit exclusions

- No changes to Native `MainActivity.kt`, `AiModelAccessGate.kt`, E4B prompts, native history/replay semantics or Native Channel contracts.
- No changes to schema version, ProviderConfig/ModelConfig/TaskSelection DTO contracts, License Token format or `ai_access`.
- No image/audio adapter; model catalogue currently establishes only Text for this task. Stage 4 remains separate.
- No Embedding/Reranker, VectorIndexStore, index generation, retrieval algorithm or Golden snapshot change.
- No settings UI duplication. Stage 8 PR #657 owns its existing UI paths; coordinate rather than edit those paths concurrently.
- No Find N2 device PASS. Device/credential secure-storage validation remains a separate real-device handoff after cloud code and CI close.
- No source changes to the execution ledger or shared architecture/audit normative docs in this adapter code slice; Remote retains and exercises single-writer ownership in dedicated governance slices.

## 5. Acceptance and status semantics

Each PR is a small independently reviewable slice. The final PR HEAD must pass all five required gates: Branch validation, Flutter regression, Android arm64/JVM, PR required gate, Fork License. SKIPPED is not PASS. Re-check post-merge master Push CI after each merge.

Provider-contract mock tests do not prove account access. The overall Stage 3 cannot be marked PASS until a real request through the in-app Gateway with the selected model and Vault-held key produces a validated response and a redacted TRACE; the actual account request is currently BLOCKED on the user's secure in-app credential entry. Do not claim real E2E before that evidence exists.

Historical CI snapshot (2026-11-30; not a current status assertion): Batch 1 PR #648 is MERGED. Batch 2A provider-neutral adapter is PR #659 (OPEN / DRAFT): Flutter regression, Branch validation, Android arm64/JVM and PR required gate are SUCCESS on HEAD `1284b6931d9b27d9a085b0918a3cdb314600086b`; At that historical snapshot Fork License awaited registration of the two adapter paths; Remote performs that registration on the PR branch. There is no third-party metadata-writer slot. Stage 2 Cloud/Native Gate correction is PR #658 (OPEN / DRAFT): the same four code gates are SUCCESS on HEAD `4f257f3da2e0269426719e6c58a5164a75deb415`; At that historical snapshot Fork License awaited the task-card registration; Remote performs that registration on the PR branch. Both PRs remain unmergeable by policy until their metadata and all five gates are SUCCESS on their exact final HEADs. Batch 2B Gateway/App request wiring remains BLOCKED until PR #658 and PR #659 are each merged and their post-merge master Push CI is verified; only then create a fresh branch from the latest master. Real provider call remains UNKNOWN/BLOCKED pending the user's in-app Vault credential entry and account availability; device validation remains UNKNOWN.


## Responsibility correction (2026-12-02)

Only Remote and Local are execution actors. Remote owns this adapter's Fork License DEP5/inventory registration, shared architecture/plan/ledger documents, PR and CI integration. Local owns Find N2 device execution and TRACE. Do not wait for Integration or Architecture as a separate actor; these are Remote activities. The current PR SHA and CI evidence must be re-read after every push.
