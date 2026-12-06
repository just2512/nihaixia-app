# AI-CLOUD-IMAGE-APP-RUNTIME-20261206

- Plan: docs/ai-local-cloud-model-development-plan.md ?14, Stage 4
- File Owner: Remote (Local is not assigned this Cloud runtime slice)
- Branch: feat/ai-stage4-cloud-multimodal-20261206
- Base SHA: 3e2f860514030940a75509f305d54d3cab20475d
- Scope: Cloud image_understanding request DTO, OpenAI Responses image adapter, provider-scoped image consent, unified Gateway composition and focused tests.
- State: PARTIAL / DRAFT. This is not Stage 4 completion.

## Implemented in this batch

1. AiCloudImageRequest is immutable and contains only the current user-provided prompt and image bytes. It does not model or carry a file path, conversation/session identifier, prior turns, knowledge-base content, tool state or API credential. MIME must match JPEG, PNG or WebP file signatures. Image bytes are capped at 5 MiB to keep base64 expansion below the shared 8 MiB HTTP request-body boundary; the existing Local attachment limit is unchanged.
2. AiOpenAiResponsesImageAdapter implements the documented Responses image-input request and /responses/input_tokens preflight. It uses the exact same user input for token preflight and generation, sets store:false, requires a completed text response, and rejects malformed counts, incomplete responses, tool/function outputs and non-text output.
3. Explicit image_understanding model selection is supported. Under ?14, inheritTextReasoning is also supported using the exact currently selected Cloud Provider, Model and protocol. No model-name heuristics, protocol switching, Provider switching, Local fallback or Cloud-to-Cloud fallback are added. Unsupported inherited model capability is left to the selected Provider's actual rejection; only a validated, bounded Provider code/type identifier is projected into a safe error code.
4. Provider/model database-row snapshots are pinned in an in-memory dispatch envelope and compared against the Gateway's resolved selection before network traffic. The snapshot is never serialized into the vendor request.
5. Image scope is independently persisted in the existing Provider-bound consent record. New schema v2 keeps legacy v1 text/session/knowledge authorization readable, but legacy v1 grants image scope as false. The Provider settings dialog adds a default-off image switch. Both /responses/input_tokens and /responses independently re-read the current Provider consent immediately before sending; unknown or revoked consent prevents transmission.
6. The existing ai_access, AI global preference, Runtime Access Coordinator, Task Model Resolver, Credential Vault, HTTPS transport, Token Budget policy and unified Gateway remain the only authorization/routing infrastructure.

## Explicit non-scope / outstanding work

- audio_understanding: MISSING / UNKNOWN in this batch. No audio request format or Token Budget contract is claimed here.
- Chat/interview composer attachment-to-runtime call-site wiring: not included; this batch provides the Cloud image runtime API and Provider consent boundary, not an end-to-end screen interaction.
- Live Provider/account E2E: not run. Mock HTTP contract tests are not live-provider evidence.
- Find N2 device acceptance: not run and not required to validate this Cloud slice.
- Local Reranker runtime remains MISSING; Production Release restoration remains BLOCK under the separate trust-anchor/signature boundary.

## Focused verification added

- image DTO immutability, MIME/signature and byte/prompt bounds;
- Responses request shape and exact preflight/generation input parity;
- explicit and inherited model selection, Provider/model snapshot changes and protocol mismatch;
- safe Provider error projection and raw response-body redaction;
- default-off / provider-bound image scope, legacy v1 compatibility and revalidation before both network requests;
- Gateway typed-safe-error passthrough while arbitrary preflight failures remain TOKEN_BUDGET_UNKNOWN.

Local Flutter/Dart execution is unavailable on the current Remote machine (no SDK executable found). Exact-head GitHub Actions results are therefore the cloud acceptance evidence once this Draft PR is opened. Do not label tests or CI PASS until those runs complete.

## Exit conditions for this partial PR

- The three new focused test files and changed consent/Gateway suites pass on the exact PR HEAD.
- PR required gate and Fork license inventory and boundary pass on that same SHA.
- Review confirms no edits to the unrelated uncommitted .github/PULL_REQUEST_TEMPLATE.md.
- Keep this PR Draft until Stage 4 audio, the chat/interview call site and separate Provider integration evidence are complete.
