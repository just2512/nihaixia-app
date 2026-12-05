# LOCAL-EMBED-RUNTIME-PRODUCTION-20261205 — Stage 5 Local Embedding runtime slice

> Status: PARTIAL / production import and Native/Gateway boundary implemented; exact tokenizer, device TRACE and retrieval activation remain MISSING
> Owner: Local
> Baseline: master `3e2f860514030940a75509f305d54d3cab20475d`
> Branch: `feat/ai-stage5-local-embedding-production-20261205`
> Scope: Local Embedding only. Local Reranker remains MISSING.

## 1. Implemented in this slice

- Pin the user-imported EmbeddingGemma 2 Text 270M LiteRT-LM artifact to model revision `8c9f652b5233a80313d5c848f3656e492cf0397f`, byte length `164626432`, SHA-256 `2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb`, and private path `filesDir/ai_models/embeddinggemma-2-text-270m.litertlm`.
- Import through Android's system document picker. The Native importer streams to a temporary sibling file, verifies byte length/SHA-256/LITERTLM magic, parses LiteRT-LM model metadata, validates the output dimension, selected input signature and CPU support, then atomically replaces the target with backup restoration on failure.
- Persist the returned asset metadata using the existing `AiModelConfigRepository.saveLocalAsset`; model bytes remain outside SQLite and outside the APK. Import does not create a TaskModelSelection or silently select the model.
- Add a Local LiteRT-LM runtime and `AiModelTaskAdapter` implementation for the existing `AiModelGateway`. The adapter validates the exact ModelConfig/asset/revision/fingerprint/tokenizer identity and validates response count, vector dimensions, finite values and L2 normalization.
- Native load, batch inference and release run only through the existing `LocalAiActivityTaskLifecycle` process-wide serial executor and the existing `AiModelAccessGate`. The Dart adapter treats each call as a runtime lease and releases the Native Embedding engine before returning; Native still protects E4B/Embedding mutual exclusion and Activity/AI-disable cleanup. No second executor, thread, authorization right or credential path is introduced.
- The imported asset is pinned to CPU only. The Native runtime verifies that the exact model metadata lists CPU support; it does not auto-fallback to GPU/NPU. Batch size remains 1 until Find N2 memory/latency traces justify changing it.

## 2. LiteRT-LM metadata contract

The pinned LiteRT-LM 0.18.0 API distinguishes:
- `ModelInfo.Embedding.dimension()`: the model's output vector dimension.
- `ModelInfo.Embedding.signatureSelection()`: supported Embedding encoder **input sequence lengths**, extracted from the encoder input tensor shapes.
- `ModelInfo.maxContextTokens()`: maximum input context length derived from the supported sequence lengths.

The implementation does not treat output dimensions as input token limits. The selected `maxInputTokens` must be one of the model's reported input signature lengths. LiteRT-LM does not expose a public exact per-string SentencePiece token-count API.

## 3. Explicit gaps — not accepted as PASS

- **Exact SentencePiece tokenizer: MISSING.** Asset metadata identifies `embeddinggemma_sentencepiece`, but this PR does not ship a matching SentencePiece implementation. The Gateway adapter requires an injected counter with the exact tokenizer ID and revision; absent counter, it returns `TOKEN_BUDGET_UNKNOWN` before Native load/inference. When supplied, its count is passed through the MethodChannel and checked again by both Native request validation and the runtime before inference. Character counts, cl100k and heuristic ratios are not substitutes.
- **Find N2 production execution: MISSING / UNKNOWN.** No device execution is claimed by this PR. The model bundle, device, App commit, APK hash, runtime/backend, output contract, performance and release traces still require a real Find N2 run.
- **Prefix/golden retrieval validation: NOT COMPLETE.** This adapter uses the current EmbeddingGemma model-card asymmetric format: query `task: search result | query: {query}`; document `title: {title or none} | text: {content}`. No golden-query A/B comparison on Find N2 is claimed. It does not register Local Embedding into the default assistant retrieval path or activate a new index generation.
- **Local Reranker: MISSING.** This work adds no local reranking model or runtime.
- **Production Release signing: BLOCKED separately.** This work does not change release signing, trust anchors or YANJI_LICENSE_KEY_RING.

## 4. Automated tests

New JVM tests cover:
- streaming byte length, digest and container magic validation;
- atomic replacement, preservation of the old asset and interrupted-import recovery;
- model identity/path, supported input sequence metadata, CPU support, batch bounds, vector finiteness/dimension/normalization and official asymmetric prefix formatting;
- ordered release of Conversation, E4B Engine and Embedding Engine with failure retention.

New Flutter tests cover:
- exact model/asset/fingerprint/purpose response binding;
- response count, dimensions, finite values and L2 validation;
- asymmetric prefix serialization for the token counter;
- fail-closed behavior when the exact tokenizer counter is absent, tokenizer identity mismatches, or the input exceeds the selected token budget.

CI must execute these tests on the exact final PR HEAD. This task card does not record local Kotlin/Flutter test PASS where the local Windows worktree lacks the JDK/Flutter toolchains.

## 5. Non-goals

- No vector index migration or `AssistantKnowledgeContext` integration.
- No default retrieval callsite or automatic Local/Cloud routing.
- No changes to E4B model bytes, model identity, transcript semantics, SQLite user history or License Token.
- No automatic model download, backend fallback or cloud fallback.
- No Find N2 or Production Release PASS claims.

## 6. Next bounded work

1. Implement or integrate a tokenizer whose SentencePiece ID/revision matches the imported asset, with reference-vector/token-count contract tests. Until then, `TOKEN_BUDGET_UNKNOWN` remains fail-closed.
2. Validate the selected input signature, asymmetric prefixes and vector contract against the exact model on Find N2; record raw TRACE and golden-query A/B results.
3. Only after tokenizer and device evidence, connect the Local adapter to a Local query/index path under the existing Gateway. Keep this PR's adapter isolated from the default retrieval path until that evidence exists.
