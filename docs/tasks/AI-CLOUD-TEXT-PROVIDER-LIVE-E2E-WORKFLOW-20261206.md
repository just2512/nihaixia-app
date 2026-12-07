# Cloud model real Provider E2E workflow — 2026-12-06

## Task
`AI-CLOUD-TEXT-PROVIDER-LIVE-E2E-WORKFLOW-20261206`

## Purpose
Run one explicitly selected live Provider contract (Cloud text, Cloud Embedding, Cloud Reranker or Cloud Image) on a GitHub-hosted Windows Runner with Flutter installed and task-specific Provider configuration injected from GitHub Actions Secrets. This is separate from ordinary Flutter regression CI and must never be inferred from its result.

## Scope
- Add a manual-only `workflow_dispatch` workflow. It does not run on `pull_request`, `pull_request_target`, or ordinary pushes.
- Require an explicit `yes` confirmation before the live request job runs.
- Require an explicit task choice (`text`, `embedding`, `reranking` or `image`); the four jobs are independent and only the selected task runs.
- Check out the selected ref, install the repository CI Flutter version (3.47.0), resolve dependencies, and execute the existing `tool/run_cloud_text_provider_live_e2e.ps1` harness.
- For `text`, inject only `YANJI_CLOUD_TEXT_E2E_BASE_URL`, `YANJI_CLOUD_TEXT_E2E_API_KEY`, `YANJI_CLOUD_TEXT_E2E_MODEL_ID`, and `YANJI_CLOUD_TEXT_E2E_CONTEXT_WINDOW_TOKENS`; the script itself sets `YANJI_CLOUD_TEXT_E2E=1`.
- For `embedding`, inject only `YANJI_CLOUD_EMBEDDING_E2E_BASE_URL`, `YANJI_CLOUD_EMBEDDING_E2E_API_KEY`, `YANJI_CLOUD_EMBEDDING_E2E_MODEL_ID`, `YANJI_CLOUD_EMBEDDING_E2E_MODEL_FINGERPRINT`, `YANJI_CLOUD_EMBEDDING_E2E_DIMENSION`, `YANJI_CLOUD_EMBEDDING_E2E_MAX_INPUT_TOKENS`, and `YANJI_CLOUD_EMBEDDING_E2E_MAX_BATCH_ITEMS`. The test uses the pinned exact cl100k tokenizer and requires the Provider to echo the selected model ID.
- Record only selected ref/SHA and job outcome in the workflow summary. Never print secret values, request headers, request bodies, or full response payloads.

## Security and execution boundary
- The workflow is manual-only because repository secrets must not be exposed to untrusted pull-request code through PR-triggered workflows.
- The workflow must be merged to the default branch before it can be dispatched. For the text task, select the exact trusted #720 head SHA. For Embedding or Reranker, select the exact trusted SHA containing the corresponding Adapter and opt-in test harness. Never dispatch repository secrets to an untrusted branch or fork.
- The text test makes one real Provider token-preflight request and one generation request. The Embedding test makes one real `/embeddings` request and validates exact model echo, vector count, configured dimension, finite values and L2 normalization. It is adapter-level Provider evidence, not Gateway/consent or index-activation evidence.
- A successful ordinary Flutter regression, Android CI, or Fork License workflow is not live Provider E2E evidence.
- Missing secrets, invalid configuration, missing Flutter, request failure, response validation failure, or a skipped confirmation are not PASS.

## Acceptance
1. Static analysis and changed tests pass on this PR's exact HEAD.
2. Flutter full regression, Android arm64/JVM, PR required gate, and Fork License all report SUCCESS on the exact HEAD.
3. After this workflow is merged to the default branch, dispatch each selected task with confirmation `yes` against its exact trusted target SHA.
4. Record the workflow run URL, checked-out SHA, task name, successful real request/response validation result, and sanitized logs. Do not include secret values.
5. Only then mark that task's real Provider E2E PASS. Otherwise retain MISSING/UNKNOWN with the exact failure reason.


## Cloud Embedding boundary

- A live Embedding run validates the OpenAI-compatible Embeddings adapter against the configured Provider endpoint only.
- The exact tokenizer is loaded from the pinned repository asset; token counts are not estimated from characters.
- A Provider response without an exact `model` echo is not accepted as live model-identity evidence.
- The run does not prove vector-space equivalence, retrieval quality, App Gateway/consent composition, index generation activation or Find N2 behavior. Those remain separate evidence items.


## Cloud Reranker boundary

- For `reranking`, the manual job injects only the task-specific `YANJI_CLOUD_RERANKER_E2E_*` secrets and runs the existing Adapter test file.
- The test uses the pinned exact cl100k tokenizer for the query and title/newline/text candidate projections, then makes one real `/rerank` request.
- The response must be a complete, unique permutation of the request-local candidate IDs. The provider receives no source IDs, local paths, verification state or session identifiers.
- This validates the Adapter protocol against the selected Provider only; production App Gateway registration/callsite and Find N2 runtime acceptance remain separate.


## Cloud Image boundary

- For `image`, the manual job injects only the task-specific `YANJI_CLOUD_IMAGE_E2E_*` secrets and runs the image Adapter test file at the exact target SHA.
- The live test uses a small generated geometric PNG fixture, performs one real `/responses/input_tokens` preflight and one `/responses` generation request, and requires positive provider-reported token evidence and non-empty assistant text.
- This validates the image Adapter protocol against the selected Provider only; persisted consent/Gateway composition, chat/interview attachment callsite wiring, audio understanding and Find N2 acceptance remain separate.


## 2026-12-07 Stage 3 Cloud Text live-harness correction

- **Defect:** the manual workflow referenced `tool/run_cloud_text_provider_live_e2e.ps1`, but neither that runner nor its Dart harness existed in the repository. The workflow also omitted the `YANJI_CLOUD_TEXT_E2E_CONTEXT_WINDOW_TOKENS` Secret documented by this task, so it could not create a valid Cloud text ModelConfig.
- **Code:** add `tool/run_cloud_text_provider_live_e2e.ps1` and `tool/provider_e2e/cloud_text_provider_live_e2e_test.dart`. The harness seeds a temporary FFI database, an in-memory test Vault, one explicitly selected Responses Provider/Model, and userText-only consent; it calls the existing `AiCloudReasoningAppRuntime` and validates one provider token-preflight plus one generation request against the strict ReasoningResponse v1 contract. Only endpoint/method metadata is retained.
- **Secrets:** the Text job now injects the exact context-window Secret required by ModelConfig. The runner validates HTTPS and a positive context window; no context-window estimate is substituted.
- **Trust boundary:** all live task jobs require manual dispatch from `master` by the repository owner. They check that the target SHA is an existing commit already merged into master before checking out it with no persisted checkout credentials. This prevents passing repository Secrets to unmerged PR/fork code. The real request remains opt-in and is not part of PR regression.
- **Status:** this correction makes the workflow executable; it does not make the actual Provider E2E PASS. Status remains MISSING until a manual `task=text`, `confirm_live_provider_call=yes` run completes against a trusted merged SHA. No image/audio functionality or UI entry is added.
