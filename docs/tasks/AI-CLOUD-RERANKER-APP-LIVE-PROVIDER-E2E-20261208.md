# AI-CLOUD-RERANKER-APP-LIVE-PROVIDER-E2E-20261208 — Stage 9 full App-path Provider acceptance

> Status: HARNESS AND WORKFLOW CODE ADDED; exact-head CI and real Provider request are pending.
> Base: `master@a3587cb3b0fb37eb01d2731aacc34139e6b8b3f6 (clean restack after PR #792)` (post-#790).
> Owner: Remote for harness, workflow, focused regression, task/license/ledger records, PR and CI. Local owns Find N2 device TRACE only.
> Restack: original PR #793 head 9bdc9464769f0105f2ce813ecdc5028e42c65ff1 is replayed onto the exact current master base above; the new exact HEAD must rerun all §15 gates.
> Plan: `docs/ai-local-cloud-model-development-plan.md` §8, §13.5, §14 Stage 6/9, §15 and §18.

## Defect / acceptance gap

The existing manual `task=reranking` workflow ran only `test/ai_cloud_reranker_adapter_test.dart`. That proved the wire adapter against a configured endpoint but did not exercise persisted task selection, App composition, the shared Access Coordinator, Provider-bound dual consent, Credential Vault or Gateway as one production request path.

## Scope

- Add one manual-only App-level real Provider harness under `tool/provider_e2e/`.
- Reuse the existing `AiCloudRerankerAppIntegration.createIfConfigured`, `AiRuntimeAccessCoordinator`, `AiModelConfigRepository`, `AiCredentialVault`, `AiCloudReasoningConsentRepository`, `AiModelGateway`, exact `cl100k_base` tokenizer, request builder and ordered-candidate-ID adapter.
- Add only narrow dependency-injection seams for the existing Vault and bounded HTTP transport so the App-level composition can be tested with an in-memory Vault and fake HTTP client in ordinary regression.
- No new Provider protocol, adapter, authorization subsystem, credential store, consent schema, database migration, UI, retry, replay or fallback.

## Live request contract

- Require the existing `YANJI_CLOUD_RERANKER_E2E_*` GitHub Actions Secrets and explicit dispatch confirmation `yes`.
- Dispatch only from `master`, by the repository owner, against an exact commit already merged to master.
- Use exactly two synthetic CandidateEvidence objects. No user query, user knowledge, session history, real source excerpts or local paths are used.
- Execute one real `POST /rerank` through App Integration and Gateway.
- The Provider receives only the current synthetic query plus temporary request-local candidate IDs, titles and excerpts. It does not receive source IDs, evidence IDs, local backlinks, verification state, user identity or session identifiers.
- The existing adapter enforces a complete, unique permutation of the exact submitted candidate IDs. App maps the response back to the original CandidateEvidence objects.
- Retain only sanitized endpoint/method and job outcome metadata; never print secrets, Authorization headers, request payloads or Provider response bodies.

## Regression

- The new App Integration Widget-independent test uses a temporary SQLite FFI database, test-only in-memory Vault and fake HTTP transport. It asserts the persisted explicit Cloud Reranker selection, access coordinator, both consent scopes, Gateway dispatch, exact candidate projection, one request, and original evidence-object/provenance preservation.
- The manual live harness uses the same production App composition and a real HTTPS Provider endpoint.
- Existing adapter contract tests remain unchanged in ordinary PR regression.

## Explicit non-goals

- No Local Reranker runtime/import/model discovery or Find N2 claim.
- A successful Cloud Provider request does not establish Local device readiness, retrieval quality or source correctness.
- No changes to CandidateEvidence ranking policy or the default deterministic path.

## Acceptance

1. Exact final PR HEAD passes all five §15 gates.
2. After the workflow code is merged to master, repository owner dispatches `task=reranking`, confirmation `yes`, and the exact merged target SHA.
3. Record the workflow run URL, target SHA, one real `/rerank` request, response permutation validation and sanitized result.
4. Until the manual real Provider run succeeds, live Cloud Reranker E2E remains MISSING.
5. Find N2 Local Reranker remains LOCAL ONLY / MISSING / UNKNOWN until real device TRACE is separately captured.
