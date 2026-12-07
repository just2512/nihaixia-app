# LOCAL-EMBED-RUNTIME-PRODUCTION-20261205 — Stage 5 Local Embedding runtime slice

> Status: Stage 5 production importer/runtime/Gateway and exact SentencePiece tokenizer implemented; prior CI results belong to predecessor SHAs; synchronized HEAD requires fresh five-gate CI; Find N2 TRACE and retrieval/index activation remain MISSING/UNKNOWN
> Owner: Local
> Baseline: master f18cfa0653a0aa9497b16c1e83a50145a633be95 (synchronized after PR #778)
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

- **Exact SentencePiece tokenizer: IMPLEMENTED; exact-HEAD CI PASS on `6105644de5faee2f4a23eb7d0b79d33dff381f6e`.** The default Gateway adapter now constructs AiLocalEmbeddingGemmaSentencePieceTokenCounter. It reads only the pinned tokenizer byte range through the existing Native ai_access gate, verifies the 4,689,013-byte length and tokenizer SHA-256, parses the exact BPE vocabulary off the UI isolate, validates vocabulary size/special IDs/byte fallback, and counts the final asymmetric model input with Gemma BOS/EOS. Missing/corrupt bytes, invalid counts, tokenizer ID/revision mismatch or parser errors still fail closed as TOKEN_BUDGET_UNKNOWN; no character estimate, cl100k substitution, network fetch or runtime fallback is permitted. The implementation's reference-token, Unicode, prefix, mismatch, default Gateway and runtime-release tests passed on the exact PR HEAD above. The concurrent-load/cache-reuse regression in commit `b8aab4dfd026a96c45e656fdffb4b5eaece26481` is included in predecessor HEAD `5ef63029cf1ce5b4f7ec13592812c81f31db7ae3`, whose five required gates all completed SUCCESS. This update adds a separate failure-recovery regression: after invalid tokenizer bytes produce `TOKEN_BUDGET_UNKNOWN`, the failed load must be evicted so a later successful asset read can retry.
- **Find N2 production execution: MISSING / UNKNOWN.** No device execution is claimed by this PR. The model bundle, device, App commit, APK hash, runtime/backend, output contract, performance and release traces still require a real Find N2 run.
- **Tokenization golden tests: ADDED; CI PENDING.** Tests pin reference token IDs/counts for query/document prefixes, English, CJK, Unicode normalization boundaries, whitespace and astral byte-fallback text. They do not claim vector retrieval quality or Find N2 A/B acceptance. The adapter remains outside the default assistant retrieval path and does not activate an index generation.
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
- asymmetric prefix serialization and reference query/document token IDs/counts from the pinned tokenizer model;
- Unicode identity-normalizer behavior, whitespace preservation, astral characters/byte fallback, BPE vocabulary and special-token IDs;
- tokenizer byte length/SHA mismatch rejection and fail-closed behavior for identity mismatch or inputs above the selected token budget;
- a default Gateway invocation that obtains the tokenizer bytes, sends exact counts to Native, executes both query and document paths, and releases each runtime lease;
- failure recovery: a corrupt initial tokenizer read remains fail-closed, but does not permanently cache the failed Future and block a later valid read.

Exact-HEAD CI for `6105644de5faee2f4a23eb7d0b79d33dff381f6e` completed PASS: Flutter full regression, Branch validation (static analysis + changed tests), Android arm64 APK/JVM unit tests, PR required gate, and Fork License inventory/boundary. The concurrent-load/cache-reuse regression is covered by the exact-HEAD five-gate PASS on `5ef63029cf1ce5b4f7ec13592812c81f31db7ae3`. The newly added failed-load recovery regression must be validated on the new final PR HEAD; no earlier result transfers. The connected Windows environment has no Flutter/Dart/JDK/Gradle CLI; no local Kotlin/Flutter PASS is claimed.

## 5. Non-goals

- No vector index migration or `AssistantKnowledgeContext` integration.
- No default retrieval callsite or automatic Local/Cloud routing.
- No changes to E4B model bytes, model identity, transcript semantics, SQLite user history or License Token.
- No automatic model download, backend fallback or cloud fallback.
- No Find N2 or Production Release PASS claims.

## 6. Next bounded work

1. Run all five required gates on the current failed-load recovery test HEAD; fix any failure without weakening the contract.
2. Validate the selected input signature, asymmetric prefixes and vector contract against the exact model on Find N2; record raw TRACE, APK/App SHA, backend, memory/latency and golden-query A/B results. Device state remains UNKNOWN until measured.
3. Only after exact tokenizer CI and device evidence, connect the Local adapter to a Local query/index path under the existing Gateway. Keep this adapter isolated from the default retrieval path until that evidence exists.


## 7. Exact SentencePiece tokenizer implementation ? 2026-12-06

- Model revision: 8c9f652b5233a80313d5c848f3656e492cf0397f.
- Model container SHA-256: 2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb.
- Embedded tokenizer offset: 32768; length: 4689013; tokenizer SHA-256: e594c8a90eb08d8bda498ff4747977dc827ae0c3c56b5c0d41a605a22d02ef03.
- Model contract: BPE, vocabulary 262144, PAD=0, EOS=1, BOS=2, UNK=3, byte fallback enabled, identity normalizer with no whitespace collapsing.
- Implementation: dart_sentencepiece_tokenizer 1.4.1; the default counter reads the byte range from the imported private .litertlm bundle over the authorized Native MethodChannel, verifies the pinned SHA, initializes parsing on a worker isolate, and counts the exact prefixed input including configured BOS/EOS.
- Golden query task: search result | query: ?????: 14 IDs ? [2, 8071, 236787, 3927, 1354, 1109, 7609, 236787, 236743, 242140, 240986, 241319, 57762, 1].
- Golden document title: ?? | text: ?????: 14 IDs ? [2, 3250, 236787, 52534, 240397, 1109, 1816, 236787, 236743, 242140, 240986, 241319, 57762, 1].
- English golden Hello world: [2, 9259, 1902, 1], count 4. Full-width/half-width, composed/decomposed accents, repeated whitespace and astral emoji cases are also pinned in tests.
- Test fixture: test/fixtures/embeddinggemma2-tokenizer.model.gz; decompressed bytes must match the tokenizer SHA above. It is excluded from Fork ownership claims in the license inventory.
- Code commit before master synchronization: e818fa2e589331175730e25e3f3c7f3196f07264. Final synchronized PR HEAD and its five gates remain pending; this section records implementation/test inputs, not PASS.
- TOKEN_BUDGET_UNKNOWN is not globally cleared: it remains the fail-closed outcome for missing/corrupt tokenizer bytes, identity/version mismatch and indeterminate counting. No Find N2 device PASS is claimed.


## 2026-12-07 synchronization after Cloud Audio merge

- Updated base to `master@f18cfa0653a0aa9497b16c1e83a50145a633be95` after PR #778 merged.
- Stage 5 production source files remain independent from Stage 3/4 Cloud Text and Audio files. Shared DEP5 and Fork inventory entries were unioned with current master; existing Cloud Audio/Text classifications are preserved.
- Prior predecessor-HEAD CI PASS is not reused. All five §15 gates must be evaluated on this synchronized HEAD.
- Find N2 final App-path TRACE and query/index activation remain MISSING/UNKNOWN. No emulator or CI result is promoted to device acceptance.
