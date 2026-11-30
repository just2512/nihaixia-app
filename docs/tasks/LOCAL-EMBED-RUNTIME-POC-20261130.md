# LOCAL-EMBED-RUNTIME-POC-20261130 — LiteRT-LM Embedding API PoC

> Status: IN_PROGRESS / API compile-contract slice
> Owner: Local
> Baseline: master `8dcd6bbe9417ecd670e65f00891dd5b9357bb4ea`
> Depends on: Stage 0 audit (#626) and Stage 1 model configuration contract already present on master
> Does not depend on: Stage 2/3 Cloud PR merge
> Scope: Embedding only. Local Reranker remains separately BLOCKED.

## 1. Evidence baseline

- The repository pins `com.google.ai.edge.litertlm:litertlm-android:0.18.0`.
- The previous Local audit found `EmbeddingEngine`, `EmbeddingEngineConfig`, `EmbeddingOptions`, `EmbeddingResponse` in the AAR, but no project-side calls, no model bundle and no vector index adapter.
- The PoC is deliberately test-only first. It must not change `MainActivity.kt`, the E4B task queue, `AiModelAccessGate`, `AiRuntimeAccessCoordinator`, `AiModelGateway`, shared DTO/schema, `VectorIndexStore`, `AssistantKnowledgeContext`, Gradle dependencies or shared governance documents.
- CI evidence from the first run shows `EmbeddingEngine` in the pinned AAR is Java 21 bytecode (class-file 65), while the Android JVM test worker is Java 17 (maximum class-file 61). Keep LiteRT-LM API references in an unreferenced compile-only helper so Kotlin compilation checks signatures without JUnit loading those classes. Java 17 runtime tests cover only the independent vector contract; this does not claim runtime API construction or inference.
- The documented Kotlin API shape is `EmbeddingEngine(EmbeddingEngineConfig(...))`, `initialize()`, and `computeEmbedding(listOf(InputData.Text(...)), EmbeddingOptions(...))`. This PR compile-checks the public API surface without initializing a model.

## 2. Candidate model — not yet approved for runtime use

- Candidate: `litert-community/embeddinggemma-2-text-270m-litert-lm`, generic text-only artifact `embeddinggemma-2-text-270m.litertlm`. The repository lists this as a 270M-parameter text model with a 165 MB download size and supported output sizes 128/256/512/768.
- Exact artifact provenance now identified from the Hugging Face LFS pointer: file-introduction revision `8c9f652b5233a80313d5c848f3656e492cf0397f`; pointer SHA-256 `2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb`; pointer size `164626432` bytes. This is publisher metadata, **not** a locally downloaded and independently re-hashed artifact. The binary is not checked into this PR.
- Both the LiteRT Community repository metadata and Google's upstream `google/embeddinggemma-2` model card declare Apache-2.0. App redistribution review and preservation of upstream notices are still required before packaging or distributing the model.
- Source-model card's current asymmetric retrieval convention is query `task: search result | query: {query}`; document `title: none | text: {content}` (or `title: {title} | text: {content}`). This supersedes the earlier stale prefix examples in the source-model docs, but remains a **candidate preprocessing contract**, not yet validated against the exact LiteRT-LM binary through `EmbeddingEngine`. Keep runtime prefix configuration unfrozen until that test.
- Output dimension options are publisher-documented as 128/256/512/768; actual returned dimension, normalization behavior and Find N2 performance remain **UNKNOWN** until the exact artifact is loaded and measured on device.
- The repository also publishes SoC-specific builds for several newer Qualcomm platforms, but no SM8475/Find N2-specific package is listed; the generic artifact is therefore the current candidate, not a claim of device-optimized support.

## 3. Code delivered in this slice

- Add a test-only compile contract that directly references the pinned LiteRT-LM Embedding API classes and the text input / compute call.
- Add production-side `LocalAiModelIntegrityPolicy.validateEmbeddingBatch`: exact expected batch cardinality, positive expected dimension, finite values, declared `none`/`l2` normalization, optional bounded L2 tolerance, input-order preservation, and defensive copies. It does not normalize or reorder values and does not infer runtime metadata.
- Add JVM tests for valid ordered batches, defensive-copy behavior, count/dimension mismatch, non-finite values, unsupported normalization, non-unit L2 vectors, and zero-norm L2 vectors.
- No model initialization is attempted by CI because the model file is absent. Compile/contract tests cannot be represented as runtime or device PASS.

## 4. Next execution

1. Exact HEAD CI must complete Kotlin compilation and focused JVM contract tests; the new production validator is not accepted until those tests pass.
2. Obtain and independently hash the exact candidate model bundle; reconcile publisher LFS pointer metadata, license/NOTICE redistribution review, and model revision.
3. Resolve query/document prefix semantics against the exact `.litertlm` artifact before freezing tokenizer/preprocessing behavior.
4. Add an opt-in local/device probe using a user-supplied model path only after the model manifest and artifact integrity are verified. Do not add an automatic download path or ship the model in APK.
5. On Find N2, record CPU/GPU initialization, single/batch latency, output dimension, finite values, normalization, peak memory, temperature, release and failure recovery. Until those traces exist, keep device status MISSING / UNKNOWN / LOCAL ONLY.
6. Production scheduling remains a separately gated integration task: it must use the existing `AiModelAccessGate` and the same serialized Native execution queue as E4B. No parallel engine or authorization bypass.

## 5. Explicit non-goals

- No Local Reranker runtime; LiteRT-LM 0.18.0 audit found no Reranker API.
- No vector index, SQLite schema, chunking, retrieval fusion or AssistantKnowledgeContext changes.
- No changes to E4B model import, model hash, Native lifecycle, or Find N2 release signing.
- No claims of runtime availability or Find N2 acceptance.

## 6. Exit conditions

- Kotlin compile and focused JVM contract tests pass on the exact PR HEAD.
- Model provenance, license, revision, SHA-256, preprocessing/prefix and output contract are documented with evidence.
- Find N2 execution is separately evidenced by raw TRACE; absent traces remain MISSING / UNKNOWN.
- Submit as an independent Draft PR. Do not merge this PoC or touch shared license inventory while another PR owns the single-writer slot.
