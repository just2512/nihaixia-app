# AI-MODEL-SETTINGS-UI-20261129 — Stage 8 模型设置 UI（Batch 1）

> 状态：IN_PROGRESS / Batch 1 implementation
> Owner：Remote/UI；Integration 单写执行台账与 Fork License inventory
> Baseline：master `08141fd9882a7047e42a96e442646f99f095330e`
> 依据：完整模型开发方案 §10、§14、§14.1、§14.2；Stage 1 配置合同与 Stage 2 Gateway 已合并。

## 1. 任务目标

在现有设置页增加唯一的“AI 模型与供应商”入口，消费已冻结的 ProviderConfig、ModelConfig、TaskModelSelection、Credential Vault 和 AiModelConfigRepository。该 UI 子批次不建立第二份配置 DTO、Repository、Vault、Gateway 或模型状态库。

## 2. 本批交付范围

- Provider：新增/编辑/删除名称、协议适配器标识、HTTPS base URL、启用状态；API Key 只存 Credential Vault，SQLite 只保存 opaque credentialRef。
- Model：按五种 taskKind 手工配置云端 ModelConfig；生成类模型配置 context/max output，Embedding 配置 max input/dimension/normalization/batch，Reranker 配置 max input/candidate count/candidate token/output protocol。
- TaskSelection：展示五个全局任务槽；文本推理必须显式选择；图片/音频可显式选择或继承文本推理；Embedding/Reranker 只允许显式选择或 deterministic_unconfigured，绝不继承聊天模型。
- 现有本地资产只读展示；本批不实现模型文件导入、Tokenizer、Native runtime 或 Reranker runtime。

## 3. 严格行为边界

- 页面打开、保存 Provider/Model、切换 Tab/分配任务都不发网络请求，不拉取模型列表、不执行供应商探测。
- `READY_BY_CONFIG` 不能解释为在线或能力已验证；界面明确显示未进行连通性探测。
- 用户手动填写模型 ID 与协议标识；不提供自动路由、能力探针、模型推荐、助手级模型覆盖或失败后切换。
- API Key 不回显、不进入 DTO/SQLite/日志；编辑时空输入保持现有凭证，新凭证写入失败必须失败关闭。
- Provider 删除前检查引用 Model；Model 删除由 Repository 检查 TaskSelection 引用；取消文本默认模型前不能遗留图片/音频继承关系。
- 禁止把 E4B 文本模型用作 Embedding 或 Reranker；本地资产导入 UI 等待 Stage 5 的运行时/manifest/设备证据。

## 4. 文件所有权

Remote/UI：
- `lib/screens/settings_screen.dart`
- `lib/screens/ai_model_settings_screen.dart`
- `lib/data/ai_model_config_repository.dart`（仅补充安全删除 task selection 的操作，不改变 schema/DTO）
- `test/ai_model_settings_screen_test.dart`

Architecture DTO、数据库 schema、Credential Vault、Gateway/transport 与 Native E4B 不是本任务写入范围。Integration 单写 Fork License inventory/DEP5 和执行台账。

## 5. 验收

- Provider/API Key 测试证明 secret 仅进入 Vault，SQLite 仅保存 credentialRef。
- 五类 TaskSelection 约束测试：图片/音频继承文本；Embedding/Reranker 无继承选项并保留 deterministic fallback。
- 页面无网络探测；模型配置静态有效不代表服务连通。
- 当模型绑定的 Provider 后续被停用，编辑表单仍必须显示当前 Provider（标记“已停用”且不可选）；用户必须改绑到启用 Provider 才能保存。Widget 行为测试覆盖保存模型、停用原 Provider、打开编辑、改绑另一 Provider 并确认 Repository 持久化。
- 删除/取消选择时保留 Repository 约束，引用中的 Provider/Model 不得误删。
- 最终 PR HEAD 五项门禁全部 SUCCESS：Branch validation、Flutter regression、Android arm64/JVM、PR required gate、Fork License；合并后单独验证 master Push CI。

## 6. 未包含/后续缺口

- 本地模型导入 UI：MISSING，等待 Stage 5 runtime/manifest/tokenizer 和实际设备验证。
- Provider Adapter/SSE/真实云端调用：Stage 3。
- Cloud Embedding/Reranker 真实 Adapter：Stage 6。
- UI 显示最近请求的完整运行状态：当前没有本批实现的真实请求执行链，不能伪造完成/在线状态。
- Find N2 本地验收：UNKNOWN / LOCAL ONLY；本批不产生设备 PASS。
