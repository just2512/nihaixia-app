# AI-CLOUD-EMBEDDING-20261128 — Cloud Embedding protocol adapter

> Status: REGISTERED / BLOCKED ON Stage 2 correction
> Owner: Remote (adapter + contract tests); Integration (Fork License inventory/DEP5 + execution ledger)
> Baseline: master `b89448d8b1c2d0425e262a11ab7100db6b145eea`
> Authority: `docs/ai-local-cloud-model-development-plan.md` §§4.2, 5.1–5.3, 7, 9, 14; `docs/ai-layered-runtime-architecture.md` §10; `docs/ai-capability-audit.md` §18.
> This commit only registers the bounded task and ownership. It does not start runtime implementation.

## 1. Purpose and dependency

Implement the independent Stage 6 Cloud Embedding adapter using the existing Stage 1 ModelConfig/ProviderConfig/TaskSelection/Vault contracts and Stage 2 Gateway/transport boundary.

Stage 1 is merged. Stage 2 Cloud/Native Gate correction is still in PR #650 and is a hard prerequisite. Do not implement, register, or dispatch through the Gateway until #650 has merged and its post-merge master Push CI has been checked. Start implementation only from a fresh latest-master branch after that gate.

This task is independent of Local Stage 5 runtime work, but it may not modify Local Native runtime, shared embedding index/store/schema, or AssistantKnowledgeContext. It is also separate from Cloud Reranker.

## 2. Protocol boundary

- Protocol candidate: OpenAI-compatible Embeddings API.
- Adapter ID: `openai-embeddings`.
- Protocol ID: `openai-embeddings-v1`.
- Route: POST `/embeddings`, appended to the user-selected ProviderConfig HTTPS Base URL.
- Request: selected ModelConfig.modelIdentifier plus a bounded batch of text inputs; `encoding_format=float`; pass `dimensions` only as an explicit configured value where supported by the selected endpoint.
- Response: parse the `data` vector list and each record's explicit `index`; preserve original input order by index, never by incidental response order.
- A provider-neutral protocol adapter must use only the selected ProviderConfig Base URL, selected model ID and Vault credential passed at call time. No TokenRouter hostname, providerId or model alias may be hard-coded into production code.

TokenRouter is only a documented compatibility fixture, not a product default or binding. Its current public documentation describes `POST /v1/embeddings`, string or array input, response `data[index].embedding`, and forwarding of `dimensions` / `encoding_format` when the underlying provider supports them. The documented example base URL is `https://api.tokenrouter.io/v1`; this must not silently rewrite any existing saved ProviderConfig or replace a user-selected Base URL.

References:
- https://www.tokenrouter.io/docs/embeddings
- https://www.tokenrouter.io/docs/from-openai
- https://www.tokenrouter.com/models/

## 3. Model limits and provenance

Use only the existing Stage 1 fields: `maxInputTokens`, `embeddingDimension`, `embeddingNormalization`, `maxBatchItems`, `modelRevision`, `modelFingerprint`, `tokenizerId` and `tokenizerRevision`.

- Do not invent generic limits, dimensions, tokenizer identities, revisions or fingerprints.
- Values must come from the selected model's official specification or traceable provider response/docs and remain UNKNOWN when absent.
- Do not estimate tokens from characters. Provider-reported usage may be recorded when present; missing usage remains UNKNOWN.
- The configured dimension must exactly match every returned vector. Unknown or inconsistent dimensions are a hard failure and cannot enter an index generation.
- Apply only the explicitly configured normalization (`none` or `l2`) consistently to query and document vectors. Reject non-finite values and zero-norm vectors where L2 normalization is required.
- A model ID alone is not a verified immutable model fingerprint. Do not synthesize a fingerprint from providerId/modelIdentifier or infer a revision.

No model can be called as a valid Embedding configuration unless the existing ModelConfig contains the required task-specific limits. Do not loosen DTO validation or Resolver fail-closed behavior to make an unknown model callable.

## 4. Owned implementation paths — only after Stage 2

Remote:
- `lib/services/ai_openai_embeddings_adapter.dart`
- `test/ai_openai_embeddings_adapter_test.dart`

Shared contracts owned elsewhere and explicitly out of scope:
- `lib/models/ai_model_config.dart`, ProviderConfig and TaskSelection DTOs
- Repository, DatabaseHelper/schema, Credential Vault
- AiRuntimeAccessCoordinator, AiModelGateway, transport policy and main.dart assembly
- VectorIndexStore/schema, IndexGeneration, chunking and AssistantKnowledgeContext
- all Native E4B / Embedding / Reranker lifecycle files

The adapter must implement the existing `AiModelTaskAdapter` contract; do not create a second Gateway, registry, Vault, resolver, repository or model DTO set.

## 5. Contract tests

The focused adapter tests must include:
1. At least two different Provider IDs, HTTPS Base URLs and model IDs using the same protocol adapter; prove no provider/model hard-coding.
2. Batch request serialization and exact input-count preservation.
3. Response arrays delivered out of order but correctly mapped through unique contiguous indices.
4. Missing, duplicate, negative, out-of-range or non-integer indices rejected.
5. Missing vectors, non-numeric values, NaN/Infinity, zero norm under L2, and dimension mismatch rejected.
6. Exact configured normalization behavior; no implicit normalization changes.
7. Missing/malformed usage preserved as UNKNOWN, not estimated.
8. HTTP non-2xx, unsupported content type, oversized response, timeout, cancellation and malformed JSON mapped to stable non-sensitive errors.
9. Credential appears only in the Authorization header at invocation time; never in stored adapter/request state, logs, exception messages or traces.
10. No automatic retry, provider/model switching, local fallback or deterministic-success substitution.

Mock/fixture tests prove the protocol contract only; they do not prove real provider access, actual model dimensions, limits, billing or account entitlement.

## 6. Explicitly excluded / unresolved

- Cloud Reranker is a separate Stage 6 task with its own protocol and provider decision. No selected reranker protocol/provider is recorded in this task. Do not infer a `/rerank` endpoint from Embeddings support.
- No vector index, generation migration, retrieval integration, chunking, ranking or AssistantKnowledgeContext changes belong here.
- No Provider model discovery, capability probe, auto-selection, auto-routing, cross-provider switch or fallback.
- No real account API key may be placed in chat, source, PR, CI secrets or committed fixtures. User-entered in-app Vault credential is required for any actual account E2E.

## 7. Exit conditions

- Stage 2 correction #650 merged and post-merge master Push CI verified before implementation branch creation.
- Adapter code and focused tests pass; final PR HEAD passes all five required gates: Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License.
- Merge is followed by master Push CI verification.
- A real request through the selected provider with a user-entered Vault key proves stable vector count, order and configured dimension before the Cloud Embedding runtime is marked E2E PASS.
- Until then: protocol contract may be tested, but real provider E2E, model fingerprint, tokenizer and device/index performance remain UNKNOWN or MISSING.

