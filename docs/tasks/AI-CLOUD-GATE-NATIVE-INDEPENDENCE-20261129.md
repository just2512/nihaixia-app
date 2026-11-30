# AI-CLOUD-GATE-NATIVE-INDEPENDENCE-20261129 — Cloud 授权与 Native Gate 解耦

> 状态：IN_PROGRESS / Stage 2 correction / rebased to latest master after Stage 3 Batch 1 merge
> Owner：Remote（Coordinator/Gateway/测试）；Integration 单写执行台账与 Fork License inventory
> Baseline：`master@8dcd6bbe9417ecd670e65f00891dd5b9357bb4ea`
> Branch：`fix/ai-cloud-gate-native-independence-master-8dcd6-20261130`
> 依据：`docs/ai-local-cloud-model-development-plan.md` §§6、14、15；`docs/ai-layered-runtime-architecture.md` §10.2；`docs/ai-capability-audit.md` §18.2

## 1. 已证实问题

当前主线 `AiRuntimeAccessSnapshot.canUseAi` 要求 `nativeEnabled == true`；`AiModelGateway._requireCurrentAccess()` 又无条件拒绝 `nativeEnabled != true`。该 Gateway 同时承担 Cloud 与 Local dispatch，形成了跨运行时的错误耦合。Gateway 同时服务本地和云端任务，因此云端 HTTP 请求也被 Native LiteRT Gate 确认状态绑住。

这与当前规范的职责边界冲突：

- 所有本地/云端模型请求共同检查有效签名 `ai_access`、用户 AI 总开关和当前授权状态。
- Native LiteRT 由 `AiModelAccessGate` 在 Native 模型访问边界最终 fail-closed。
- Cloud HTTP 由受控 `AiModelGateway` 检查同一授权状态；不能要求 Cloud 请求先成功开启 Android Native Engine。
- 不因修复 Cloud 路径而弱化 Local/Native Gate。

这会让 Native Gate 确认失败/未知的桌面环境错误拒绝 Cloud 请求，并混淆“没有 Native runtime”与“用户没有 AI 权益”。

## 2. 目标行为

1. 在现有单一 `AiRuntimeAccessCoordinator` 中提供 Cloud 可用性判断；不得新增第二个 Coordinator、EntitlementService、授权快照或 AI 总开关。
2. Cloud 可用条件：AI 总开关开启、entitlement 当前为 active、签名 `ai_access` 为 true，且本轮 entitlement refresh 没有失败。Cloud 判断不依赖 `nativeEnabled` 或 Native Gate acknowledgement。
3. Local/Native 可用条件保持现状：上述共同条件全部满足，且 `nativeEnabled == true` / Native Gate 已确认开启。
4. `AiModelGateway` 在调用前解析所选任务运行时，再按 Cloud/Local 选择对应的访问条件；读取 Vault 凭证前和所有异步准备后都必须复核。
5. Native Gate 同步失败不能否定有效 Cloud 授权；entitlement refresh 进行中必须先同步撤销 Cloud access。显式 retry 不一定处于 App-resume lifecycle future 中，因此不能只依赖 Gateway.synchronize() 等待刷新；只有刷新结果已核验并重新发布后才能恢复 Cloud。App resume 与手动 retry 若重叠必须共享同一个 in-flight refresh Future，防止其中一个先完成而提前清除另一个仍未完成的刷新门禁。entitlement refresh 失败、entitlement checking/temporarilyUnavailable、`ai_access=false`、AI 总开关关闭必须拒绝 Cloud。若 refresh 失败与 Native Gate close acknowledgement 同时失败，entitlement failure 必须保持主拒绝原因，不得被 `NATIVE_GATE_SYNC_FAILED` 覆盖而放行 Cloud。
6. 用户显式选择 Cloud 后不能退回 Native；本任务不增加 provider/model fallback。
7. Cloud 不调用 Native `finalize/reject`；本任务不改 Native Engine、License Token、DB schema 或 Credential Vault。

## 3. 允许文件

- `lib/services/ai_runtime_access_coordinator.dart`
- `lib/services/ai_model_gateway.dart`
- `test/ai_runtime_access_coordinator_test.dart`
- `test/ai_model_gateway_test.dart`
- 本任务卡
- Integration 单写 `docs/fork-license-file-inventory.json`、`docs/fork-license-file-inventory.md`、`.reuse/dep5` 和 `docs/ai-modernization-execution-ledger.md`

## 4. 必需回归

- Active entitlement + AI 开关开启 + Native Gate 明确关闭/确认失败：Cloud adapter 可调用；Local adapter 必须拒绝。
- Active entitlement + Native Gate acknowledgement UNKNOWN：Cloud adapter 可调用；Local adapter 必须拒绝。
- entitlement checking、temporarilyUnavailable、刷新进行中和刷新异常：Cloud 与 Local 均拒绝；显式 retry 进行中即使 Gateway.synchronize() 不等待 lifecycleRefresh，也必须通过同步失效快照阻止请求；App resume + 手动 retry 并发时必须共用一个 Future、只执行一次 revalidation，并在整个等待期间保持拒绝；刷新异常 + Native close ack failure 同时发生时，Cloud 仍必须拒绝，保留 `ENTITLEMENT_REFRESH_FAILED`。
- `ai_access=false` 或 AI 总开关关闭：Cloud 与 Local 均拒绝。
- Native Gate close acknowledgement 与 entitlement refresh 同时失败：Cloud 不得因为错误码被覆盖而放行；恢复成功的显式 retry 才能清除 UNKNOWN。
- Vault 读取期间 AI 开关关闭或 entitlement 被撤销：请求不得 dispatch。
- Native gate failure 仅影响 Local，不得被映射为 entitlement failure。
- 不读出/记录凭证，不做重试，不做 provider/local fallback。

## 5. 验收与状态

- 不改变任何授权权益或 Token wire format；不新增配置表、migration、依赖或 Native platform bridge。
- Branch validation、Flutter regression、Android arm64/JVM、PR required gate、Fork License 最终 HEAD 五项全部 SUCCESS；SKIPPED 不算 PASS。
- 合并后确认 master Push CI。
- 该修正自身通过并合并后，Stage 3 Batch 2 才能在最新 master 上独立建立；Batch 2 不再修改 Coordinator/Gateway 门禁语义。
- 本任务不产生 Find N2 设备 PASS；设备状态仍按唯一 Local handoff 记录。
