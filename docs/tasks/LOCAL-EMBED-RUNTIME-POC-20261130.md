# LOCAL-EMBED-RUNTIME-POC-20261130 — LiteRT-LM Embedding API PoC

> Status: IN_PROGRESS / instrumentation wiring delivered; CI and Find N2 TRACE pending
> Owner: Local
> Baseline: master `8dcd6bbe9417ecd670e65f00891dd5b9357bb4ea`
> Depends on: Stage 0 audit (#626) and Stage 1 model configuration contract already present on master
> Does not depend on: Stage 2/3 Cloud PR merge
> Scope: Embedding only. Local Reranker remains separately BLOCKED.

## 1. Evidence baseline

- The repository pins `com.google.ai.edge.litertlm:litertlm-android:0.18.0`.
- The previous Local audit found `EmbeddingEngine`, `EmbeddingEngineConfig`, `EmbeddingOptions`, `EmbeddingResponse` in the AAR, but no project-side calls, no model bundle and no vector index adapter.
- This PoC is test-only. Local owns the probe scenarios and real Find N2 execution/TRACE. Remote owns Android Gradle build wiring, the instrumentation runner and AndroidX test dependencies, CI validation, Fork License inventory/DEP5 and PR integration. These are normal Remote duties; no third-party assignment or waiting slot exists.
- The PoC must not change production `MainActivity.kt`, the E4B task queue, `AiModelAccessGate`, `AiRuntimeAccessCoordinator`, `AiModelGateway`, shared DTO/schema, `VectorIndexStore` or `AssistantKnowledgeContext`.
- CI evidence from the first run shows `EmbeddingEngine` in the pinned AAR is Java 21 bytecode (class-file 65), while the Android JVM test worker is Java 17 (maximum class-file 61). Keep LiteRT-LM API references in an unreferenced compile-only helper so Kotlin compilation checks signatures without JUnit loading those classes. Java 17 runtime tests cover only the independent vector contract; this does not claim runtime API construction or inference.
- The documented Kotlin API shape is `EmbeddingEngine(EmbeddingEngineConfig(...))`, `initialize()`, and `computeEmbedding(listOf(InputData.Text(...)), EmbeddingOptions(...))`. This PR compile-checks the public API surface without initializing a model.

## 2. Candidate model — not yet approved for runtime use

- Candidate: `litert-community/embeddinggemma-2-text-270m-litert-lm`, generic text-only artifact `embeddinggemma-2-text-270m.litertlm`. The repository lists this as a 270M-parameter text model with a 165 MB download size and supported output sizes 128/256/512/768.
- Exact artifact provenance identified from the Hugging Face LFS pointer: file-introduction revision `8c9f652b5233a80313d5c848f3656e492cf0397f`; pointer SHA-256 `2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb`; pointer size `164626432` bytes. The binary is not checked into this PR.
- **Local verification (OBSERVED):** the artifact is already present on the Local machine and has now been independently re-hashed, so the integrity check no longer rests on publisher pointer metadata alone. Path `C:\Users\Jerry\Downloads\embeddinggemma-2-text-270m.litertlm`. Command `sha256sum /mnt/c/Users/Jerry/Downloads/embeddinggemma-2-text-270m.litertlm` → `2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb`; `stat -c %s` → `164626432` bytes; leading bytes `4c49 5445 5254 4c4d` = `LITERTLM` magic. All three match the publisher pointer. Verified 2026-12-01T02:02:31Z.
- **Bundle structure (OBSERVED):** the file is a `LITERTLM` container (magic `4c49 5445 5254 4c4d`, version `0x01`) wrapping exactly two flatbuffer sub-models, `tf_lite_text_encoder` and `tf_lite_embedder` (`TFL3` identifiers), with no vision or audio encoder — confirming a text-only bundle. Metadata strings include `creation_timestamp 2026-09-30T18:56:28.714497Z` and `author The ODML Authors`; the shared Gemma SentencePiece vocabulary carries inherited `<|image>`, `<image|>`, `<|audio>`, `<audio|>`, `<mask>`, `[multimodal]` special tokens that this text-only bundle does not activate. The output dimension is not exposed as a readable field (it lives in the `tf_lite_embedder` output tensor shape), so it remains UNKNOWN pending `EmbeddingCapability.dimension()` on device.
- Both the LiteRT Community repository metadata and Google's upstream `google/embeddinggemma-2` model card declare Apache-2.0. App redistribution review and preservation of upstream notices are still required before packaging or distributing the model.
- Source-model card's current asymmetric retrieval convention is query `task: search result | query: {query}`; document `title: none | text: {content}` (or `title: {title} | text: {content}`). This supersedes the earlier stale prefix examples in the source-model docs, but remains a **candidate preprocessing contract**, not yet validated against the exact LiteRT-LM binary through `EmbeddingEngine`. Keep runtime prefix configuration unfrozen until that test.
- Output dimension options are publisher-documented as 128/256/512/768; actual returned dimension, normalization behavior and Find N2 performance remain **UNKNOWN** until the exact artifact is loaded and measured on device.
- The repository also publishes SoC-specific builds for several newer Qualcomm platforms, but no SM8475/Find N2-specific package is listed; the generic artifact is therefore the current candidate, not a claim of device-optimized support.

## 3. Code delivered in this slice

- Add a test-only compile contract that directly references the pinned LiteRT-LM Embedding API classes and the text input / compute call.
- Validate only the app-side vector contract: positive expected dimension, exact dimension, finite values, and optional L2 norm check. This validator is test-only and is not production retrieval logic.
- No model initialization is attempted by CI because the model file is absent. Compile/contract tests cannot be represented as runtime or device PASS.

## 4. Next execution

1. Compile-check the pinned 0.18.0 API from the isolated helper. Keep Java 17 JUnit tests free of LiteRT-LM class references because the AAR's EmbeddingEngine bytecode is Java 21. If API signatures fail Kotlin compilation, fix only against the pinned AAR/API source; do not upgrade the dependency speculatively.
2. Obtain and verify the exact candidate model bundle and license/revision metadata; resolve task-prefix discrepancy before selecting preprocessing.
3. Run the opt-in instrumentation probe using the verified user-supplied model bundle. Keep the binary outside the APK and use an app-readable path under `targetContext.getExternalFilesDir(null)`; do not pass `/data/local/tmp` as an app-process input.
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
- Remote wiring is delivered in replacement PR #667: `AndroidJUnitRunner`, AndroidX test runner/JUnit dependencies, and exact registration of the three paths present in this PR diff in `.reuse/dep5` and the Fork License inventory. The latest PR HEAD still requires fresh five-gate validation.
- Local executes the instrumented suite on Find N2 with the already verified model artifact and records raw TRACE. CI compile success does not count as device PASS.
- Keep the PoC Draft until exact-HEAD CI is complete; then Remote evaluates mergeability and post-merge master Push CI.


## 7. Local Find N2 invocation

The probe reads the bundle from the target app's external files directory, not `/data/local/tmp` (a shell-side staging path that is not a reliable app-process read location). With the model at the verified Local Downloads path, run from the repository's `android` directory:

```powershell
adb shell mkdir -p /sdcard/Android/data/com.nihaisha.nihaisha_app/files
adb push "$env:USERPROFILE\Downloads\embeddinggemma-2-text-270m.litertlm" /sdcard/Android/data/com.nihaisha.nihaisha_app/files/
.\gradlew.bat :app:connectedDebugAndroidTest -Pandroid.testInstrumentationRunnerArguments.modelPath=/sdcard/Android/data/com.nihaisha.nihaisha_app/files/embeddinggemma-2-text-270m.litertlm
```

Local must preserve the raw instrumentation output and bind it to device/build/App SHA/APK SHA/model SHA. CI compilation is not device acceptance.
