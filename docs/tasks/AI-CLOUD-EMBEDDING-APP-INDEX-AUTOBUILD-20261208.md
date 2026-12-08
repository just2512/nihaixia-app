# AI-CLOUD-EMBEDDING-APP-INDEX-AUTOBUILD-20261208

- **Task ID:** `AI-CLOUD-EMBEDDING-APP-INDEX-AUTOBUILD-20261208`
- **Owner:** Remote owns the existing App factory, focused FFI regression, manual Provider harness, task/ledger/license records, PR and CI. Local owns Find N2 TRACE only.
- **Base:** `master@253582ccdb6a4a6828eb49966c50ee2ba7943820`
- **Branch:** `feat/cloud-embedding-app-index-build-20261208`
- **PR:** #802
- **Plan:** `docs/ai-local-cloud-model-development-plan.md` §14 Stage 6/7 and §15.

## Defect

The Assistant callsite already invokes `AiCloudEmbeddingAppRetrieval.retrieveIfConfigured()`, which calls its optional `_ensureIndex` before vector retrieval. The Local factory supplied an index ensurer, but the Cloud factory did not. Consequently an explicit Cloud Embedding selection could query only an already-active matching generation; it could not create a missing generation or refresh one after the classic source snapshot changed. The existing Cloud builder was otherwise disconnected from the production App factory.

## Correction

- Reuse the same existing `AiModelGateway`, `AiTaskModelResolver`, `AiCredentialVault`, HTTP transport, Provider consent repository, exact cl100k tokenizer/counter, `AiEmbeddingChunker`, `AiEmbeddingIndexBuildService`, `AiVectorIndexStore` and classic source catalog.
- Construct one `AiCloudEmbeddingInvocationService` and share it between Cloud index building and Cloud query retrieval; both remain behind the existing Gateway.
- Before each configured Cloud retrieval, check whether the active generation matches the selected model config/fingerprint, dimension, normalization, tokenizer identity, chunking version and current source snapshot hash.
- Build only when the active generation is missing or stale. The existing builder stages and validates the generation before atomic activation; the previous ACTIVE generation remains queryable until the replacement succeeds.
- Cloud index batches use the existing `knowledge` consent scope; user query embedding continues to use the separate `userText` scope. Missing/denied consent or access fails closed before Provider dispatch. No fallback, retry, replay or alternate runtime is added.
- Change the manual live Provider harness to call the production App factory and `retrieveIfConfigured()`; it no longer manually constructs a parallel index-builder/Gateway composition.

## Regression

- The focused FFI-backed App test uses two synthetic documents and a mocked HTTP transport.
- It proves first-use index build + query, reuse without redundant re-embedding when the source snapshot is unchanged, and rebuild + query when the source version changes.
- The owner-dispatched live harness sends only its two synthetic source passages and one synthetic query. It must observe one real Provider index batch plus one real App query and an ACTIVE generation. It never loads the bundled or user knowledge base.

## Boundaries

No database/schema migration, new Provider/Gateway/consent type, settings UI, model selector, runtime, source family, ranker, upload-on-default, automatic Cloud fallback or device change. An explicit Cloud selection and the existing Provider-scoped knowledge consent are still required. Local Embedding and E4B behavior are unchanged.

## Acceptance

1. Focused App regression and normal analysis/Flutter regression pass on the exact PR HEAD.
2. All five §15 gates are SUCCESS on that same HEAD; SKIPPED is not PASS.
3. After merge, verify Push CI on the exact merge SHA.
4. Cloud Embedding live Provider remains MISSING until the repository owner manually dispatches the workflow against the exact merged SHA and the production App path succeeds.
5. Find N2 Local Embedding/Reranker/E4B evidence remains separately LOCAL ONLY / MISSING / UNKNOWN or BLOCKED; this Cloud change cannot upgrade it.
