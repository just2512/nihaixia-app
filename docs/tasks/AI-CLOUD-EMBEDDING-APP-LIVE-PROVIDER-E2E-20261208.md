# AI-CLOUD-EMBEDDING-APP-LIVE-PROVIDER-E2E-20261208

- **Task ID:** `AI-CLOUD-EMBEDDING-APP-LIVE-PROVIDER-E2E-20261208`
- **Owner:** Remote owns the narrow App composition seams, manual live harness, workflow wiring, focused regression, task/ledger/license records, PR and CI. Local owns Find N2 device TRACE only.
- **Base:** `master@d4bb36cc3392560d416c34a63844e3c330ef701d`
- **Branch:** `feat/cloud-embedding-app-live-e2e-20261208`
- **Plan:** `docs/ai-local-cloud-model-development-plan.md` §14 Stages 6/7 and §15; `docs/ai-parallel-execution-protocol.md` §3–5.

## Gap

The existing manual Cloud Embedding Provider check executed the OpenAI Embedding Adapter directly. It proved the provider's vector response contract, but did not prove the production App composition, index generation, active-generation read, query embedding, similarity ranking and CandidateEvidence projection as one real Provider flow.

The production App path already composes the existing Task Resolver, Credential Vault, Access Coordinator, consent-bound Gateway, exact tokenizer, VectorIndexStore, retrieval service and provenance mapper. This task reuses those components; it does not add a second runtime or Gateway.

## Correction

- Add narrow dependency seams to `AiCloudEmbeddingAppRetrieval.createIfConfigured` for the existing Credential Vault, HTTP transport and source catalog. Production defaults remain the existing platform Vault, new bounded HTTP transport and bundled classic source catalog. App ownership/disposal of the selected transport is preserved.
- Add a manual-only App-path live Provider harness.
- Use two small synthetic source records only. The real bundled or user knowledge catalog is never loaded by this test.
- Build one active Cloud Embedding index generation through the existing `AiEmbeddingIndexBuildService`, `AiCloudEmbeddingInvocationService` and `AiModelGateway` under the existing `knowledge` consent scope.
- Query that generation through `AiCloudEmbeddingAppRetrieval.createIfConfigured` and the existing retrieval/mapper under the existing `userText` consent scope.
- Assert the active generation, two mapped source records, provenance, `UNKNOWN` verification, exact model/dimension contracts enforced by existing services, and exactly two real HTTPS `POST /embeddings` calls (one index batch, one query).
- Replace the old manual Adapter-only Embedding command with this App-level harness. Existing Adapter unit/security coverage remains in normal regression CI.

## Data and security boundaries

- Existing GitHub Secret names/values are reused; no new secret or permission is required.
- Normal PR/Push CI never receives Provider secrets and never executes this harness.
- The manual workflow remains owner-only, master-only, explicit-confirmation and exact-merged-SHA gated.
- The harness logs only endpoint/method metadata and stable error codes; it does not retain or print credentials, request headers/bodies or response bodies.
- The Provider receives only the two synthetic knowledge passages and the one synthetic query. It does not receive the App's bundled lectures, Guji books, conversation history or user knowledge base.
- No retry, fallback, replay, provider probing or additional API calls are introduced.

## Files

- `lib/services/ai_cloud_embedding_app_retrieval.dart`
- `test/ai_cloud_embedding_app_retrieval_test.dart`
- `tool/provider_e2e/cloud_embedding_app_live_provider_e2e_test.dart`
- `.github/workflows/cloud-text-provider-live-e2e.yml`
- This task card and execution/license records.

## Acceptance

1. Existing App composition defaults remain unchanged; injected dependencies are used only when explicitly supplied.
2. Focused App composition regression and the normal analyzer/Flutter regression pass.
3. The exact PR HEAD passes all five §15 gates: Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License.
4. After merge, verify Push CI on the actual merge SHA.
5. Cloud Embedding live Provider E2E remains **MISSING** until the repository owner manually dispatches task `embedding` against the exact merged SHA and the App-level harness succeeds. Ordinary CI/Mock success is not live Provider proof.
6. Find N2 Local Embedding / E4B / Reranker device acceptance remains separate and is not inferred from this Cloud test.

## Rollback

Revert this isolated App-test/workflow PR. No production user data, database schema, model selection, provider credentials, model runtime behavior or device signing state is changed.
