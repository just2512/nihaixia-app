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

## 2026-12-03 Knowledge scope / evidence traceability separation

- **原始基线：** `master@d0db3a2c6cd5532985dea315134f8bd7a5f3d66e`。PR #687 已合并为 `5ed1d1b8a324d348550989296b59d7a29e52dbbc`；本分支三条文件路径与 #687 不重叠，已在该新主线上重放。当前基线：`master@5ed1d1b8a324d348550989296b59d7a29e52dbbc`。独立分支：`fix/ai-cloud-knowledge-scope-evidence-separation-20261203`。
- **缺陷：** 请求构建器把 `modelContextText.isNotEmpty && rankedEvidence.isEmpty` 当作无条件拒绝条件（`AI_CLOUD_KNOWLEDGE_WITHOUT_RANKED_EVIDENCE`）。该条件不属于 Provider-bound Knowledge consent 合同，也与现有回答解码器“无 ranked evidence 时允许无引用 ANSWER”的行为不一致。
- **合同拆分：**
  - **Knowledge authorization：** 仅由当前已确认 Provider 的 `allowKnowledge` 控制知识正文能否进入云端请求。授权关闭时正文不得从显式知识字段或旧 `roleContext` 旁路发送；保留 PR #683 的 `AI_CLOUD_KNOWLEDGE_SCOPE_NOT_AUTHORIZED` fail-closed 检查。
  - **Evidence traceability：** `rankedEvidence` 是本轮可用来源引用的请求级追溯列表，不是资料真实性、权威性、置信度或事实正确性评分。引用列表为空，不得编造来源引用，但不能据此拒绝已经获准发送的知识正文；存在引用时仍验证其 source mapping，且仅允许引用列表中的 ID。
- **本次代码：** 删除无 ranked evidence 的正文拒绝分支；在模型响应合同中说明其追溯语义；保留 Provider consent、用户文本范围、知识范围、来源映射及 roleContext 旁路校验。
- **回归：** 将原“无 ranked evidence 必须拒绝”用例替换为正向测试：Provider 知识范围明确允许、知识正文非空、ranked/source refs 为空时，构建请求成功，正文进入请求且没有任何伪造证据 ID。既有 #683 未授权 roleContext 旁路测试、Knowledge scope 关闭时拒绝 ranked refs、source mapping 缺失测试继续保留。
- **明确不做：** 不更改 Ranker 算法、CandidateEvidence、来源核验字段、DB/DTO、Provider Adapter、Gateway、UI 或 Local Native 路径；不声称知识正文自动可信，不改变 Find N2 设备证据状态。
- **验证状态：** 本分支提交后，以最终 PR HEAD 重新执行全部五项门禁；未执行项不继承旧 SHA 状态。

- **引用来源绑定补强：** 如果请求包含 ranked references，每个 `evidenceId → sourceId` 必须与同一轮传入的 `AssistantKnowledgeContextResult.rankedEvidence` 精确匹配；请求的 knownEvidenceIds 必须是本轮 `knowledge.knownEvidenceIds` 的子集。仅仅存在一个合法 sourceId 不足以认可调用方自行拼造的 evidenceId。该校验只验证引用身份和本轮来源映射，不评估正文真实性或权威性。
- 新增回归覆盖伪造 evidenceId 复用真实 sourceId，以及请求携带本轮不存在的 knownEvidenceId；原先真实来源映射缺失仍保留原错误码。
