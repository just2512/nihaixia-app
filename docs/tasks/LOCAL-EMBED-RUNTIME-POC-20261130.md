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

- Candidate: `embeddinggemma-2-text-270m.litertlm` (text-only bundle).
- Google AI Edge currently documents this as a 165 MB text model and lists EmbeddingGemma 2 under Apache-2.0.
- Model file, exact revision, downloaded byte count, SHA-256 and redistributability evidence are **MISSING**. No model is checked into this PR.
- Task prefix remains **UNKNOWN / NOT FROZEN**: the LiteRT-LM Embedding Models guide and the model card have conflicting prefix examples, tracked in upstream issue #3929. Do not hardcode a prefix until the exact bundle revision and official model contract are reconciled.
- Output dimension, normalization default and Find N2 performance remain **UNKNOWN** until actual model execution.

## 3. Code delivered in this slice

- Add a test-only compile contract that directly references the pinned LiteRT-LM Embedding API classes and the text input / compute call.
- Validate only the app-side vector contract: positive expected dimension, exact dimension, finite values, and optional L2 norm check. This validator is test-only and is not production retrieval logic.
- No model initialization is attempted by CI because the model file is absent. Compile/contract tests cannot be represented as runtime or device PASS.

## 4. Next execution

1. Compile-check the pinned 0.18.0 API from the isolated helper. Keep Java 17 JUnit tests free of LiteRT-LM class references because the AAR's EmbeddingEngine bytecode is Java 21. If API signatures fail Kotlin compilation, fix only against the pinned AAR/API source; do not upgrade the dependency speculatively.
2. Obtain and verify the exact candidate model bundle and license/revision metadata; resolve task-prefix discrepancy before selecting preprocessing.
3. Add an opt-in local/device probe using a user-supplied model path only after the model manifest is verified. Do not add a download path or ship the model in APK.
4. On Find N2, record CPU/GPU initialization, single/batch latency, output dimension, finite values, normalization, peak memory, temperature, release and failure recovery. Until those traces exist, keep device status MISSING / UNKNOWN / LOCAL ONLY.
5. Production scheduling is a separate task: it must use the existing `AiModelAccessGate` and the same serialized Native execution queue as E4B. No parallel engine or authorization bypass.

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
