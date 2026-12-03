# AI-CLOUD-REASONING-PRIVACY-BOUNDARY-20261202 — provider-bound data-scope request assembly

> Status: IN_PROGRESS / isolated Stage 3 request boundary
> Owner: Remote
> Base: master \`9c478066886f0c6bc572f56abe354484fef8c60a\`
> Branch: \`work/ai-cloud-reasoning-privacy-boundary-master-9c47806-20261202\`
> Plan: \`docs/ai-local-cloud-model-development-plan.md\` §§3, 9, 10, 13, 14, 14.1, 15

## Goal

Provide a typed, testable request-assembly boundary between the existing \`ReasoningRequest\` / \`AssistantKnowledgeContextResult\` contracts and the existing provider-neutral \`AiCloudTextRequest\`. Cloud request content must be explicitly scoped to the selected Provider. The request builder performs no network call and does not select a model or bypass \`AiModelGateway\`.

## Owned paths

- \`lib/services/ai_cloud_reasoning_request_builder.dart\`
- \`test/ai_cloud_reasoning_request_builder_test.dart\`
- \`docs/tasks/AI-CLOUD-REASONING-PRIVACY-BOUNDARY-20261202.md\`
- Exact Fork License registration for these three paths in \`.reuse/dep5\` and both inventory reports.

No edits to Gateway, Provider Adapter, ModelConfig DTO, database schema, existing LocalAiService, Native runtime, Settings UI or current open PR-owned files.

## Contract

- Consent is bound to the exact selected Provider ID; mismatched vendor confirmation fails closed.
- User text scope is required for a text request. Session-state facts are projected from `SessionStateSnapshot` only when their scope is enabled. The projection excludes session IDs, fact IDs, source IDs, versions, chunk/evidence IDs, active task IDs, diagnostics and source-reference facts.
- Knowledge content is omitted when its scope is disabled; if the request contains ranked evidence, that state is rejected instead of silently stripping text while leaving citations available.
- App-owned source IDs, local backlinks, file paths and session/evidence locator metadata are not copied into model-visible text. The session projection keeps only fact key, provenance category and value. Request-local evidence IDs are included only when knowledge scope is enabled and the source mapping exists.
- Tool-capable requests and image/audio attachments are rejected by this text-only boundary. They must use separate, explicitly supported adapters and scope permissions.
- The builder preserves the original user text and reuses the existing response metadata formatter after removing local session identifiers; no parallel DTO, prompt framework or response codec is introduced.

## Explicit exclusions

No persistent consent storage, UI toggles, Gateway registration, live provider request, model/tokenizer capability claim, automatic fallback, Find N2 device claim or end-to-end Stage 3 acceptance. Production call-site integration must load provider-bound consent from user settings and invoke the existing Gateway; until then this PR only establishes and tests the request privacy boundary.

## Acceptance

Keep Draft until Branch validation including the new tests, Flutter regression, Android arm64/JVM, PR required gate and Fork License are SUCCESS on this exact HEAD. SKIPPED/CANCELLED is not PASS. No prior SHA status is inherited.


## Session-state privacy correction — 2026-12-02

The input is a structured `SessionStateSnapshot`, not a preformatted Native prompt string. The cloud projection drops session/fact identifiers, all source/evidence/version/chunk pointers, active task IDs, diagnostics and `sourceReference` facts before serialization. A mismatched conversation snapshot fails closed. The Native prompt formatter remains unchanged.


## Validation-order correction — 2026-12-02

The first exact-HEAD run executed 8 tests successfully and found one test-ordering issue: an unrelated knowledge-budget guard could fire before the conversation-owner mismatch. The provider builder now validates the structured snapshot's session ownership before assembling scope-dependent prompt content; no fail-open path was added.


## Rebase closeout — 2026-12-02

Rebased to master after Cloud Reranker integration at `d4a82f6dbccd43ad195ddceb96117053708f411a`. The cloud request boundary remains an assembly-only helper; it does not send data or connect a provider until persistent provider-specific consent and data-scope settings are available. Only the three exact files owned by this PR are added beyond current master.


## Provider-scope role-context correction — 2026-12-03

A follow-up source review found that the legacy Local screen places the sanitized retrieval block (`knowledge.modelContextText`) inside its composed `roleContext`. The Cloud builder separately suppresses the explicit knowledge message when `allowKnowledge` is false, but an unranked retrieval result could still arrive through `roleContext`. The builder now treats `roleContext` as role instructions only and fails closed when it contains the complete sanitized retrieval block without Knowledge consent.

The regression uses a knowledge result with no ranked evidence, so it exercises the exact gap not covered by the existing ranked-evidence guard. No content is silently stripped, and no fallback is introduced. The future Cloud screen call site must pass role instructions without embedding retrieval text; allowed Knowledge content is supplied through the separately scoped knowledge argument.

## Final verification — merged PR #683 (2026-12-03)

PR #683 merged to `master` as `e4120b38850eae03c0db3ed97a1957cc161049c5`. Exact PR HEAD `0ac0cadc43c4141175b4e2626809b5ca9d104202` passed Branch validation job `144298090162`, Flutter regression job `144298089347`, Android arm64/JVM job `144302365479`, PR required gate job `144305608117`, and Fork License job `144298087826` (run `47119125746`). The added unranked-knowledge / duplicated-roleContext test was included in the focused 10/10 request-builder suite. This is code-level/CI evidence only; no live Provider E2E or Find N2 device TRACE is claimed.