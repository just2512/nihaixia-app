# AI-CLOUD-EMBEDDING-APP-RETRIEVAL-20261205 — Stage 7 App/Core-2 retrieval wiring

> Status: IMPLEMENTED; exact-HEAD five-gate CI and post-merge Push CI pending
> Base branch: `master`
> Base SHA: `2c100f1244a04ddc817d9888758ea88c1eae5997`
> Owner: Remote — App/Core-2 production callsite, tests, task card, shared ledger, DEP5/Fork inventory, PR and CI. Local owns Find N2 device execution and raw TRACE only.
> Plan: `docs/ai-local-cloud-model-development-plan.md` §14 Stage 7; §8, §9, §12 and §13
> Dependencies: completed Stage 7 source catalog, index generation/query, exact CandidateEvidence mapper and hybrid evidence ranking policy already present on the baseline.

## Objective

Connect the existing explicit Cloud Embedding vector-query service to the actual assistant knowledge retrieval path. Keep the existing deterministic keyword/entity/structured retrieval as the default whenever no Cloud Embedding task is explicitly configured. Do not change the Local runtime, database schema, user settings UI, model-selection policy or default provider.

## Implementation contract

- `AiCloudEmbeddingAppRetrieval` composes the existing persisted TaskSelection, exact model/tokenizer binding, `AiCredentialVault`, current `AiRuntimeAccessCoordinator`, `AiModelGateway`, provider adapter, userText consent and ACTIVE vector-generation query service.
- The production app service is created only for an explicit, enabled Cloud Embedding selection with the supported exact tokenizer identity. It is not created for a missing task selection or explicit `deterministic_unconfigured`; those cases retain the existing deterministic retrieval path.
- An explicit Local Embedding selection is not permission to call Cloud. Until a supported Local Embedding production invocation exists, it returns a stable failure and does not fall back to Cloud.
- A configured Cloud request is revalidated at the Gateway boundary. Current `ai_access`, AI user preference, Provider/model selection, credential availability and provider-scoped userText consent remain enforced by existing shared services. This task adds no authorization system and never reads or persists an API secret itself.
- Only the current user-authored text is supplied as the Cloud Embedding query. Earlier conversation turns may remain in the App-local contextual retrieval query but are not appended to the Cloud payload. Attachments, model-generated summaries, App tool output, source excerpts, local paths and conversation identifiers are not sent by this callsite.
- A valid ACTIVE index with zero vector matches is an expected empty result and preserves the exact legacy context/order. An explicitly configured but unavailable index, failed/partial/unknown batch, stale identity, Gateway/consent/credential failure or malformed result is an explicit retrieval failure; it is not silently converted into a successful deterministic fallback.
- The actual App callsite stops the current answer when configured Cloud Embedding retrieval or the subsequent mixed-context build fails. It records a failed retrieval trace and returns a visible failure response; it must not continue to the generation model or silently answer from the model's prior knowledge.
- CandidateEvidence is combined and ranked by the existing Stage 7 hybrid policy. The original local source IDs, sourceVersion, chunk identity, local backlink and verification state are preserved. `UNKNOWN` is not promoted to PASS or verified based on cosine similarity.
- The App owns the transport lifecycle and closes it when the interview route is disposed. No HTTP call occurs when the user has no explicit Cloud Embedding task selection.

## Scope

Production files:
- `lib/screens/local_ai_interview_screen.dart`
- `lib/services/assistant_knowledge_context.dart`
- `lib/services/ai_cloud_embedding_app_retrieval.dart`
- `lib/services/ai_cl100k_embedding_token_counter.dart`

Regression coverage:
- `test/assistant_knowledge_context_test.dart`
- `test/ai_cloud_embedding_app_retrieval_test.dart`
- `test/ai_cl100k_embedding_token_counter_test.dart`
- `test/local_ai_interview_screen_test.dart`

This slice does not alter the “使用 AI” settings entry or runtime selector, AI access entitlement, Credential Vault schema, Provider UI, vector index schema/generation algorithm, hybrid rank limits, Native LiteRT, Local runtime, or Find N2 build/signing workflow.

## Acceptance

1. Targeted tests prove the exact cl100k counter identity, explicit Cloud selection, no Local-to-Cloud fallback, unconfigured vs zero-match vs failed-index semantics, request/result identity and provenance-preserving hybrid context.
2. App/widget coverage proves conversation history remains App-local and only the current authored turn is sent to Cloud Embedding, including an elliptical follow-up.
3. A configured Cloud Embedding transport/context-build failure produces a failed retrieval response and does not invoke the text-generation service or fall back to deterministic retrieval.
4. No test is deleted, skipped, loosened, or replaced with a mocked PASS for production authorization/Gateway contracts.
5. Exact final PR HEAD must pass Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License inventory.
6. After merge, verify Push CI on the actual master merge SHA.
7. Find N2 Cloud/Local Embedding and Reranker runtime acceptance remains LOCAL ONLY / MISSING / UNKNOWN until Local supplies real device TRACE bound to the tested source SHA and package/model hashes. This Cloud app wiring does not claim device PASS.

## Known boundary

No live third-party Provider interoperability or Find N2 retrieval latency/resource result is claimed by the fake app-callsite test. The Cloud provider request contract, authorization, userText consent, exact TokenCounter, vector generation, model-space validation, source mapper and hybrid ranking are exercised by their own existing service/gateway tests and the required exact-HEAD CI gates.
