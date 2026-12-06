# AI-CLOUD-EMBEDDING-20261201 — Stage 6 Cloud Embedding Adapter

> Status: IN_PROGRESS / Adapter and provider-bound Gateway invocation service implemented; opt-in live Provider harness added in PR #736; real Provider call MISSING
> Owner: Remote
> Base: master \`b6aa3edfbd7babb21ef6a2ca0ed0a93530c56892\`
> Branch: \`fix/ai-cloud-embedding-response-model-binding-20261204\`
> Plan: \`docs/ai-local-cloud-model-development-plan.md\` §7, §13.4, §14, §14.1, §15

## 1. Goal and dependency boundary

Implement one provider-neutral adapter for the OpenAI-compatible Embeddings HTTP protocol. Stage 6 Cloud Embedding is independently implementable after the Stage 1 configuration contract and Stage 2 Gateway/transport contracts; it does not depend on Stage 3 text generation or Local Stage 5 runtime completion.

This change retains the provider-neutral protocol Adapter and adds `AiCloudEmbeddingInvocationService`. The invocation service resolves only `AiTaskKind.embedding`, loads Provider-bound consent from the existing consent repository, checks the exact data scope (`userText` or `knowledge`), and calls the single `AiModelGateway` boundary with expected Provider and ModelConfig IDs. The Gateway remains responsible for entitlement/AI switch, credential access, current-selection revalidation and Adapter dispatch. This prevents the protocol Adapter from becoming a parallel dispatch path. The Stage 2 Cloud/Native Gate correction remains separately tracked by PR #658.

## 2. Owned paths

Remote owns exactly:
- \`lib/services/ai_cloud_embedding_adapter.dart\`
- \`test/ai_cloud_embedding_adapter_test.dart\`
- \`docs/tasks/AI-CLOUD-EMBEDDING-20261201.md\`

No changes to shared DTOs, schema/migrations, \`main.dart\`, Gateway/Coordinator, VectorIndexStore, AssistantKnowledgeContext, E4B Native files, Local-owned handoff, shared architecture docs, execution ledger or Fork License metadata in this adapter code slice; Remote owns those shared files and registers the exact paths in this PR branch before acceptance.

## 3. Protocol contract

- Adapter ID: \`openai-embeddings\`; API protocol ID: \`openai-embeddings-v1\`.
- Provider identity, display name, HTTPS host and base path are user-defined. No fixed vendor host, provider ID or model identifier.
- Endpoint: append \`/embeddings\` to the configured HTTPS Base URL path.
- Send the exact selected \`ModelConfig.modelIdentifier\`, input array and \`encoding_format=float\`; do not infer capabilities from model names.
- API key is call-scoped Bearer authorization only. No retry, redirect following, provider switching, fallback, probing, model discovery or logging of secrets/prompt text/raw response bodies.
- Input token counts must be supplied by an exact tokenizer or another documented source. This adapter does not estimate tokens from characters. Each input must fit the configured \`maxInputTokens\`; batch size must fit \`maxBatchItems\`.
- Response data must contain exactly one vector for every input. The adapter validates unique in-range indexes, restores original input order, requires exact configured dimension and finite numeric values, and rejects zero-norm vectors when L2 normalization is requested.
- \`embeddingNormalization=none\` preserves provider values; \`l2\` applies deterministic L2 normalization to each returned vector. No unrequested dimension truncation or projection is performed.
- Provider usage is optional. Missing or malformed token usage remains UNKNOWN; no character-based estimate is permitted.
- Stable typed errors must distinguish model contract mismatch, input/batch limits, HTTP auth/rate/server failures, unsupported content type, malformed JSON/data/index/dimension/value/norm and transport failures.

## 4. Tests

Adapter tests cover exact request host/path/model/input, arbitrary provider identity, index-order restoration, L2 normalization, no-normalization preservation, adapter/protocol mismatch before dispatch, batch and token limits, missing/duplicate/out-of-range indexes, dimension mismatch, non-finite/zero vectors, HTTP 429 without retry/body leakage, unsupported content type and missing/malformed usage UNKNOWN. Invocation-service tests cover exact task selection, Provider/Model ID pinning, Provider-bound consent, independent userText/knowledge scopes, unsupported protocol rejection before consent/dispatch, stable resolver errors, absent/mismatched consent and invalid Gateway result types.

- Missing or whitespace-only credentials are rejected before HTTP dispatch; nonblank credential contents are passed unchanged. A focused test must include leading/trailing whitespace around a nonblank value and assert the Authorization header retains the exact original contents.

## 5. Explicit exclusions

- No App screen/DI caller registration, UI changes, database migration or shared DTO changes. `AiOpenAiEmbeddingAdapter` must still be registered in the injected `AiModelTaskAdapterRegistry` by the owning App composition before a real call can succeed.
- When the provider returns `model`, the adapter requires exact equality with the selected `ModelConfig.modelIdentifier`; a different returned model is rejected before vectors leave the adapter. If `model` is omitted, `reportedModel` remains null/UNKNOWN and is not proof of provider-side model-space identity. No Cloud Embedding real-account E2E or proof of provider model-space equivalence is claimed.
- No VectorIndexStore, chunking, index generation, retrieval fusion or Golden snapshot changes.
- No Cloud Reranker adapter; it remains a separate Task ID/PR.
- No Local Embedding/Reranker runtime or Find N2 device claim.
- No modifications to Remote-owned \`.reuse/dep5\`, Fork License inventory JSON/Markdown or execution ledger.

## 6. Acceptance

Final PR HEAD must pass all five gates on the exact SHA: Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License. SKIPPED/CANCELLED is not PASS. After merge, recheck latest master SHA and master Push CI. Provider protocol mocks do not establish a real provider account request or a reusable vector space. The invocation service is the Gateway/consent composition boundary; App DI registration and a real provider call remain separate acceptance items.


## 2026-12-04 — provider-reported model identity guard

The OpenAI-compatible Embeddings response may include a `model` field. The adapter now rejects a non-empty returned model identifier unless it exactly matches the selected `ModelConfig.modelIdentifier`, using `AI_CLOUD_EMBEDDING_RESPONSE_MODEL_MISMATCH`. This prevents an explicit provider-side alias/routing mismatch from being silently accepted into the selected generation's model space.

A missing `model` field remains accepted as a protocol response only with `reportedModel == null` (UNKNOWN); this is not model-identity evidence and cannot independently authorize a generation fingerprint. Tests cover exact match, mismatch rejection and omitted-model UNKNOWN. No live Provider request or index activation is claimed.


## Current rebase closeout — 2026-12-04

The branch was rebased onto exact current master baseline b6aa3edfbd7babb21ef6a2ca0ed0a93530c56892 after PR #689 and PR #696 merged. Previous-base CI evidence does not transfer. Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License must all pass on the final PR head. This patch does not claim real Provider E2E, model-space equivalence, index activation or Find N2 runtime evidence.


## 2026-12-06 — manual real Provider E2E harness

The existing adapter test file now includes an opt-in live Provider test, registered only when `YANJI_CLOUD_EMBEDDING_E2E_CONFIRM=yes`. The manual-only hosted workflow injects the Provider configuration from Actions Secrets and checks out the exact requested target SHA.

The live test uses the repository's pinned exact `cl100k_base` tokenizer for both inputs, performs one real `/embeddings` request, and requires the Provider to echo the exact configured model identifier. It validates response count, configured dimension, finite values and L2 normalization. It does not log credentials or payloads.

Required Actions Secrets:
- `YANJI_CLOUD_EMBEDDING_E2E_BASE_URL`
- `YANJI_CLOUD_EMBEDDING_E2E_API_KEY`
- `YANJI_CLOUD_EMBEDDING_E2E_MODEL_ID`
- `YANJI_CLOUD_EMBEDDING_E2E_MODEL_FINGERPRINT`
- `YANJI_CLOUD_EMBEDDING_E2E_DIMENSION`
- `YANJI_CLOUD_EMBEDDING_E2E_MAX_INPUT_TOKENS`
- `YANJI_CLOUD_EMBEDDING_E2E_MAX_BATCH_ITEMS`

This harness is adapter-level live Provider evidence only. It does not prove Gateway/consent production composition, provider model-space equivalence beyond the returned model identifier, index activation, retrieval quality or Find N2 behavior. Until the manual workflow succeeds on the exact target SHA, live Provider E2E remains MISSING/UNKNOWN.
