# AI-MODEL-SETTINGS-UI-20261129 — Stage 8 模型设置 UI（Batch 1）

> 状态：IN_PROGRESS / Batch 1 implementation
> Owner：Remote（设置 UI、共享执行台账与 Fork License inventory 单写者）
> Baseline: master `d06f51145733b1e2e2954ba9dae5d125c6723085` (post-#727)
> 依据：完整模型开发方案 §10、§14、§14.1、§14.2；Stage 1 配置合同与 Stage 2 Gateway 已合并。

## 1. 任务目标

在现有设置页增加唯一的“AI 模型与供应商”入口，消费已冻结的 ProviderConfig、ModelConfig、TaskModelSelection、Credential Vault 和 AiModelConfigRepository。该 UI 子批次不建立第二份配置 DTO、Repository、Vault、Gateway 或模型状态库。

## 2. 本批交付范围

- Provider：新增/编辑/删除名称、协议适配器标识、HTTPS base URL、启用状态；API Key 只存 Credential Vault，SQLite 只保存 opaque credentialRef。
- Model：按五种 taskKind 手工配置云端 ModelConfig；新建模型必须由用户显式选择 Provider，不默认第一条或任何推荐供应商；生成类模型必须配置 max output，Cloud context window 可留空（无窗口配置时由 Gateway 要求精确 Provider preflight），Local 生成模型仍必须配置 context window；Embedding 配置 max input/dimension/normalization/batch，Reranker 配置 max input/candidate count/candidate token/output protocol。
- TaskSelection：展示五个全局任务槽；文本推理必须显式选择；图片/音频可显式选择或继承文本推理；Embedding/Reranker 只允许显式选择或 deterministic_unconfigured，绝不继承聊天模型。
- 现有本地资产只读展示；本批不实现模型文件导入、Tokenizer、Native runtime 或 Reranker runtime。

## 3. 严格行为边界

- 页面打开、保存 Provider/Model、切换 Tab/分配任务都不发网络请求，不拉取模型列表、不执行供应商探测。
- `READY_BY_CONFIG` 不能解释为在线或能力已验证；界面明确显示未进行连通性探测。
- 用户手动填写模型 ID 与协议标识；用户明确选择 Provider 和 Model；新建 Model 不可隐式选中第一条 enabled Provider。多个 Provider 只按用户选择绑定，不提供自动路由、能力探针、模型推荐、助手级模型覆盖或失败后切换。
- Provider/Model 候选不能因当前配置顺序而被隐式默认；当前 adapter 未实现/未知时，不将其显示为在线或 Ready，实际 dispatch 仍由 Gateway 对未注册 Adapter fail closed。
- API Key 不回显、不进入 DTO/SQLite/日志；编辑时空输入保持现有凭证，新凭证写入失败必须失败关闭。
- 新建模型的必需限制必须从该 Model 的官方规格或可追溯资料明确填写，不得预填通用猜测值。Cloud 生成模型的 contextWindowTokens 允许留空；留空不代表无限容量，Gateway 仅在精确匹配 Provider/Model 的 Token preflight 成功后允许 dispatch。Local 生成模型仍必须配置 context window；maxOutputTokens、Embedding dimension/batch、Reranker candidate 数量/token 上限等其余必需限制仍按原合同填写。Tokenizer ID/revision 等未取得证据的元数据继续为 null/UNKNOWN。编辑已有配置必须保留已保存值，不因打开表单重置。
- Embedding normalization 必须由用户显式选择；不默认替用户推断模型/索引契约。
- Provider 删除前检查引用 Model；Model 删除由 Repository 检查 TaskSelection 引用；取消文本默认模型前不能遗留图片/音频继承关系。
- 禁止把 E4B 文本模型用作 Embedding 或 Reranker；本地资产导入 UI 等待 Stage 5 的运行时/manifest/设备证据。

## 4. 文件所有权

Remote/UI：
- `lib/screens/settings_screen.dart`
- `lib/screens/ai_model_settings_screen.dart`
- `lib/data/ai_model_config_repository.dart`（仅补充安全删除 task selection 的操作，不改变 schema/DTO）
- `test/ai_model_settings_screen_test.dart`

Architecture DTO、数据库 schema、Credential Vault、Gateway/transport 与 Native E4B 不是本任务写入范围。Remote 单写 Fork License inventory/DEP5 和执行台账；本任务代码切片不另改这些共享文件，Remote 在本 PR diff 中同步维护。

## 5. 验收

- Provider/API Key 测试证明 secret 仅进入 Vault，SQLite 仅保存 credentialRef。
- 五类 TaskSelection 约束测试：图片/音频继承文本；Embedding/Reranker 无继承选项并保留 deterministic fallback。
- 页面无网络探测；模型配置静态有效不代表服务连通。选择不同 Provider 不得引入隐式供应商偏好或默认。
- 当模型绑定的 Provider 后续被停用或其记录缺失，编辑表单仍必须显示失效的当前 Provider（标记原因且不可选）；用户必须改绑到启用 Provider 才能保存。TaskSelection 禁止选择 disabled Model、disabled/missing Provider 或不可用 Local Asset；已有失效引用保留为禁用当前项，不自动改写数据库。图片/音频只有在文本 Model 与其 Provider 有效时才提供新的文本继承入口；已保存的失效继承保留但禁用，允许用户改选/清除。
- Widget 行为测试覆盖多个 Provider、无默认 Provider、新建必须明确选择、停用/缺失 Provider 的 TaskSelection 与编辑表单、改绑其他 Provider 并确认 Repository 持久化。
- 删除/取消选择时保留 Repository 约束，引用中的 Provider/Model 不得误删。
- Widget regression 必须证明新建三类模型时不会预填任何未有来源的模型限制；未填写必需值不能保存，用户输入明确规格后写入对应字段；编辑已有模型保持原始值。未知 tokenizer 继续 UNKNOWN/null。
- 最终 PR HEAD 五项门禁全部 SUCCESS：Branch validation、Flutter regression、Android arm64/JVM、PR required gate、Fork License；合并后单独验证 master Push CI。

## 6. 未包含/后续缺口

- 本地模型导入 UI：MISSING，等待 Stage 5 runtime/manifest/tokenizer 和实际设备验证。
- Provider Adapter/SSE/真实云端调用：Stage 3。
- Cloud Embedding/Reranker 真实 Adapter：Stage 6。
- UI 显示最近请求的完整运行状态：当前没有本批实现的真实请求执行链，不能伪造完成/在线状态。
- Find N2 本地验收：UNKNOWN / LOCAL ONLY；本批不产生设备 PASS。


## 2026-11-30 post-Native-holder rebuild

- Rebuilt from latest master after PR #656 merge; Native/B5 history policy and current license metadata are preserved.
- Widget test assertions and timeout are preserved. Direct Repository SQLite reads/writes in the inheritance test now execute through `tester.runAsync`; the Vault credential read remains outside fake-async as well.
- The Vault test's post-save `listProviders()` read also runs through `tester.runAsync`, avoiding a real SQLite Future being awaited inside the widget test fake-async zone.
- Temporary `AI_SETTINGS_DIAG` instrumentation has been removed from the test source. This is a targeted test-harness correction; it does not alter production behavior or claim CI success before the new HEAD is revalidated.

### 2026-12-02 provider deletion race regression

- Added a Widget regression for a stale settings snapshot: the delete dialog opens while the Provider has no model references, then another writer creates a ModelConfig referencing that Provider before confirmation.
- The repository transaction rejects the deletion; the UI must restore the original opaque credential reference, and the Credential Vault must still return the unchanged secret.
- This tests the existing DB/Vault compensation path without changing Provider/Model schema, credential storage or production routing.


## CI closeout diagnosis — 2026-12-02

The previous exact HEAD `f61b784e7c181e72e42ef962383b2fb8dc855469` did not show a test assertion failure before cancellation. GitHub Actions terminated Branch validation at its 30-minute job limit and the full Flutter regression at its 35-minute job limit; PR required gate then failed and Android verification was skipped downstream. This update raises both job windows to 60 minutes and switches changed/full test commands to the expanded reporter so individual test progress is visible. The test inventory and assertions are unchanged; this is not an acceptance result.


## 2026-12-03 post-#670 rebase and bounded test diagnostics

- Rebuilt on `master@13256a56452cdcc5f10d6e4fad9f606d12dc6668`, preserving the merged Stage 1/2/3/6 implementation and this PR's seven exact UI/workflow paths.
- The previous exact HEAD `d09231776cf409880156b69196a081ecf4a18ffb` completed static analysis and its pre-existing focused regressions, but Branch validation's changed-test step and the full Flutter regression were cancelled at the configured 60-minute job timeout. This was a timeout/cancellation, not a captured assertion failure.
- Added a two-minute per-test timeout wrapper to all 11 `AiModelSettingsScreen` Widget tests. This does not skip or weaken any assertion; it converts an indefinitely pending widget/SQLite/Vault operation into a named test failure so the blocking case can be isolated.
- The five required gates must be rerun on the final rebased HEAD. Until then this task remains IN_PROGRESS; no Local Find N2 device acceptance is claimed.


## 2026-12-03 exact-HEAD CI regression and harness correction

- On pre-fix HEAD `2c663e8fac9c3079b45cda858ca6e00ecb471535`, PR run `47009788884` reported a real two-minute timeout in `provider API key is stored in Vault, not Provider SQLite row`. Its log showed the initial SQLite read operation had completed, but the test's drain barrier never resumed; the underlying hang was the custom long-lived `tester.runAsync` worker completing a separate `Completer` across the FakeAsync zone boundary. The workflow job was later cancelled at its job limit; Android was SKIPPED and PR required gate failed. This was a test-harness deadlock, not a production assertion failure.
- Replaced the custom worker/Completer with a serialized queue of the actual `WidgetTester.runAsync` futures. Pending operations are drained while preserving caller-visible errors; teardown catches already-observed operation errors only so it can still close the SQLite database and temporary directory.
- Retained every existing assertion and the two-minute per-test timeout. Restored Branch validation and full-regression job limits to the repository defaults (30 / 35 minutes); kept the expanded reporter for precise progress diagnostics. No timeout was increased and no test was skipped.
- This fix requires fresh exact-HEAD Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License results. Until all required results are SUCCESS, the PR remains Draft.


## Rebase after PR #671

- Updated base: `master@5bffdd8f085850eaa63c678250d1cd11755ae476`, including PR #671 provider-bound cloud request privacy integration.
- This branch retains the Stage 8 Provider/Model UI, Vault and Repository implementation; it does not modify #671 request-builder files.
- `.reuse/dep5` and both Fork inventory reports are rebuilt from current master, preserving all #671 paths and registering only this PR's three UI paths.
- The Widget test harness uses serialized `WidgetTester.runAsync` futures without a long-lived FakeAsync-crossing worker. A previous static-analysis attempt caught and removed stale worker cleanup references; fresh exact-HEAD CI is required.


## 2026-12-03 CI FakeAsync completion-barrier follow-up

- The first serialized Future queue still deferred `WidgetTester.runAsync` through `Future.then`; the changed-test CI on exact HEAD `2418c6f771bc76fe384154812c306cc1c5d32dad` timed out at `_pumpUntilUiSettled` on all 11 widget tests after 2 minutes. The test runner log confirmed the hang at the first async screen load, not a production assertion.
- This correction invokes `tester.runAsync(operation)` synchronously from the screen executor and records that exact returned Future for teardown draining. No custom worker, completer, tail Future or deferred callback remains. Caller-visible operation errors are preserved; teardown continues cleanup.
- Existing per-test timeout and all 11 Widget assertions remain unchanged. Fresh exact-HEAD analysis and changed tests are required before acceptance.


## 2026-12-03 repository wrapper preservation

- The next exact-HEAD Branch validation confirmed the worker removal but caught that the range replacement had also removed the existing `_runRepositoryRead` and `_runRepositoryWrite` wrappers used by the 11 UI tests. Both wrappers are now restored unchanged and delegate to the direct synchronous `WidgetTester.runAsync` executor. No UI assertions or tests were removed.


## 2026-12-03 dynamic-drain follow-up

- Exact-HEAD CI on `558e5d73be163f5ed0faf84b358ed33edd2559e6` proved `WidgetTester.runAsync` starts operations synchronously. It then found `ConcurrentModificationError` in `_drainPendingOutsideFakeAsync`: awaiting one Future allowed the screen to append follow-up SQLite/Vault Futures while a `for-in` iterator was active.
- The drain now uses an index and re-reads the live list length after each awaited Future, so chained operations are included before the list is cleared. No custom worker, queue scheduler, Completer, test skip or timeout increase is used.
- Fresh changed-test and full Flutter CI is required on the new commit.


## 2026-12-03 UI continuation and chained-operation barrier

- Exact-HEAD test logs on `6af02fe4762dd5d237c46a7d2a8843d856cc68f3` showed the live SQLite/Vault Futures were completing, but `_pumpUntilUiSettled` did not pump after those Futures settled unless a progress spinner was still present. That left a just-closed provider dialog mounted (the API key `EditableText` still existed) and allowed provider-delete error handling / credential-reference restoration to run after the test read persisted state.
- `_pumpUntilUiSettled` now uses a bounded 12-pass drain/pump loop: drain all currently registered Futures, pump one UI frame to deliver completion continuations, then repeat if those continuations enqueue more SQLite/Vault operations or the loading indicator remains. It fails explicitly if the screen does not converge within the bound.
- No assertion was removed, no per-test timeout was increased, and no production screen/repository logic was modified.


## 2026-12-03 deterministic FakeAsync handoff

- Exact-HEAD run on \`7562f7649a449183ab4f787b49742159a81ae65f\` showed that directly sharing one \`tester.runAsync\` Future between screen state code and the test drain could let screen error/rollback continuations arrive after the assertion read, and \`pumpAndSettle\` advanced the success SnackBar beyond its assertion window.
- Test-owned direct Repository/Vault reads continue to call and await \`tester.runAsync\`. Screen-injected executor operations now enter a FIFO queue; \`_pumpUntilUiSettled\` runs each operation with \`tester.runAsync\`, completes its \`Completer\` back inside the FakeAsync test zone, pumps one frame, and repeats for any queued reload/credential rollback. There is no background worker and no completion from a foreign zone.
- Removed the helper final \`pumpAndSettle\` so result SnackBars remain observable. Existing screen assertions and per-test two-minute timeouts are unchanged. Fresh exact-HEAD changed tests and full regression are required.


## 2026-12-03 exact-HEAD harness repair

The CI run on `1de1f593982d168c0af47c8f6cb46eda79aac03e` failed static analysis because `_runRepositoryRead` and `_runRepositoryWrite` call sites remained after those helpers were removed during the async-harness refactor. Remote restored explicit wrappers over `WidgetTester.runAsync`: reads require a non-null result and writes are awaited. No assertions, test timeout, or production behavior was changed. Fresh exact-HEAD five-gate validation is required.


## 2026-12-03 follow-up UI-frame regression

The first restored repository helpers removed the static-analysis errors, but Widget regression showed that `_pumpUntilUiSettled` could return after the final loading state cleared, before the SnackBar/AlertDialog scheduled by that callback was attached to the widget tree. It now pumps one additional zero-duration frame before the settled assertions. Existing assertions are unchanged; this validates post-save notification and delete/edit dialog rendering.


## 2026-12-03 PopupMenu and save-notification test correction

The exact-HEAD Widget run after the final overlay-frame pump exposed three test-sequencing/expectation issues:
- The provider save UI emits `供应商配置已保存；尚未进行网络探测。`; the old assertion was checking a different model-status string. The assertion now checks the actual provider-save notification while keeping the Vault/database secret-exclusion assertions intact.
- The three PopupMenu tests attempted to hit menu items before the PopupMenu route transition completed. Each now advances the 300 ms menu transition before selecting 编辑/删除. All edit/delete behavior, provider-disable state assertions and race checks remain unchanged.
No production behavior, test assertions about the contract, or per-test timeout was weakened.


## 2026-12-03 provider-delete race correction

The exact-HEAD Widget run found that `_deleteProvider` cleared the stored `credentialRef` before attempting the transactional Provider delete, then relied on a second write to restore it if a concurrent ModelConfig appeared. That unnecessary intermediate mutation created the failure observed in the race test. The flow now attempts the repository's atomic `deleteProvider` first. If the transaction rejects because a ModelConfig references the provider, the original Provider row and credential reference have never been changed; the Vault secret is untouched. Only after the Provider delete succeeds does the flow attempt Vault cleanup. The race test is named for preservation (rather than a compensating restore) and continues to assert the row reference and original secret remain intact.


## 2026-12-03 Vault backing-store assertion in the delete-race test

The exact-HEAD run on `ae5881f61cac4bb1118042cb5f48eafd853ea7e5` showed the Provider database row and its original opaque `credentialRef` were preserved, but the test's second `WidgetTester.runAsync` after the queued screen operations returned `null` while attempting another Vault read. That read path is already covered by the earlier provider-save test. The race test now inspects the injected `AiCredentialVaultStorage` synchronously after all queued UI operations have completed and asserts the original secret is still present. Together with the unchanged Provider-row reference assertion and the independent Vault API read test, this verifies that the delete race did not delete either side of the credential binding without relying on a second runAsync zone handoff.


## 2026-12-03 runAsync error-boundary correction and Vault ownership

- PR #677 was merged as `09b4446fdda9c570f45abfc4263bd949f94a429e`; the shared-store FIFO queue is now the single Vault serialization implementation. This Stage 8 PR does not modify `lib/services/ai_credential_vault.dart`.
- The previous exact HEAD `7049de4bc1f321ff7fd9b8e600859c4404254d00` exposed two distinct failures: the provider-delete race's expected `AI_PROVIDER_IN_USE_BY_MODELS` rejection escaped from the `WidgetTester.runAsync` zone, and the full suite's cross-instance Vault serialization test observed concurrent operations. The latter is fixed by the merged #677 queue.
- The screen-operation test executor now captures both result and error inside the `tester.runAsync` callback, returns a success flag across the zone boundary, then completes the UI-facing Future with the captured result/error. The expected repository rejection therefore reaches the screen's own `catch` handler rather than FlutterTest's unhandled-async error channel.
- The provider-delete race test keeps all existing assertions: provider row retained, original opaque `credentialRef` retained, injected Vault secret retained, and user-visible deletion failure shown. No assertion or timeout is removed or weakened.


## 2026-12-05 explicit AI runtime panel choice correction

- The authorized `使用 AI` switch still enables immediately and remains governed by the existing `ai_access` entitlement.
- Enabling AI now shows only the `AI 运行方式` selector and a short instruction. Neither Local nor Cloud configuration panel is preselected or rendered automatically.
- Local configuration appears only after the user selects `本地 AI`; Cloud Provider/Model configuration appears only after `云端 AI` is selected. Clearing the segmented selection hides both panels.
- Turning AI off still hides all AI subsettings. Provider rows, ModelConfig rows, Credential Vault references and Local model assets remain untouched; no schema migration or runtime authorization implementation is introduced.
- Widget regressions cover the unselected initial state after authorized enable, each explicit runtime selection, and the existing off-state preservation of Local/Cloud model records and the local asset.
- Scope is limited to `SettingsScreen`, its existing editorial Widget test, and this task card. No new license-inventory path is introduced.

- **Exact-HEAD test-harness correction:** initial Branch validation static analysis passed and the new explicit runtime-choice assertions passed. The existing `_scrollToSettingsEntry` helper then timed out in `pumpAndSettle()` after a Local panel was revealed because `LocalAiBackendSettingsTile` exposes an indeterminate loading animation. The helper now pumps the finite scroll duration instead of waiting for all tickers to stop; product code and assertions are unchanged.


## 2026-12-05 AI switch helper copy alignment

- The authorized switch subtitle is `启用 AI 学习与辅助功能；关闭后保留模型配置、本地模型和凭证。`.
- Added an exact Widget assertion for this copy. Unauthorized entitlement reasons remain unchanged.

## 2026-12-06 post-#727 runtime-scoped model editor slice

- Rebuilt from the latest master after #727. The PR diff remains limited to `lib/screens/ai_model_settings_screen.dart` and `test/ai_model_settings_screen_test.dart`; unrelated master changes are inherited, not re-authored here.
- Added an optional runtime scope to the model settings screen. The unscoped screen continues to show both Local and Cloud configurations; a scoped view filters model choices and shows only its corresponding configuration section.
- If a persisted TaskSelection points to a model outside the current scope, the existing selection is retained as a disabled current item. Opening a scoped editor must not rewrite or silently clear the persisted selection.
- Image/audio inheritance is offered only when the text model belongs to the active runtime scope. Embedding/Reranker remain independent and retain deterministic selection semantics.
- Regression now verifies Local/Cloud labels, selection persistence, per-scope candidate filtering, and preservation/disabled rendering of an out-of-scope persisted selection.
- This slice does not add provider probing, automatic routing, model import, tokenizer inference, or device acceptance.
- Exact-HEAD CI is required after the synchronized branch is pushed; no local Flutter result is claimed unless the SDK is actually available.

## 2026-12-08 Local Embedding 资产导入 UI slice

- Stage 5 的固定 EmbeddingGemma Native 导入器、Manifest/Tokenizer 读取和现有资产仓储已经落地；Settings 页不再将 Embedding 导入整体显示为“尚未开放”。
- 本批只开放 Android 上固定版本 EmbeddingGemma 2 Text 270M 的导入入口，复用 LocalAiEmbeddingAssetImportService、LocalAiService.importEmbeddingModel、现有 ai_access Native 门禁和 AiModelConfigRepository.saveLocalAsset。
- 用户需要明确填写模型编译支持的 maxInputTokens；界面不猜测、不从字符数推算。Native 导入器解析实际 LiteRT-LM 元数据并拒绝不在签名列表中的值。
- 导入只负责文件 SHA-256/长度/模型元数据校验与资产登记；成功提示明确不等于推理、Assistant App 路径或 Find N2 验收通过。
- Local Reranker 导入继续 MISSING；没有添加 Reranker runtime、Provider、Gateway、数据库结构、模型发现或自动路由。
- Widget 回归覆盖输入空值拒绝、参数透传及资产登记。Find N2 真机导入与最终 App-path TRACE 仍交 Local 验收，不由云端 CI 升级状态。

## 2026-12-08 导入后本地 ModelConfig 注册闭环

- 文件导入成功后，使用返回的已校验资产元数据创建对应的本地 Embedding ModelConfig，并保存到现有 AiModelConfigRepository；模型指纹、版本、Tokenizer、输入上限、维度、Normalization 和 Batch 上限必须逐字段绑定同一资产。
- 不自动创建或修改 Embedding TaskSelection。用户仍需在全局 Embedding 任务槽显式选择该模型；取消/未配置状态保持原样。
- 仅补齐当前固定 EmbeddingGemma 导入路径，不开放通用 Local 模型编辑器，不新增 Local Reranker。
