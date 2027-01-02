# AI 改造执行台账（约束性跟踪文件）

> 本文件与 [全局 AI 能力审计与改造执行约束](ai-capability-audit.md) 配套使用。
> [产品定位与开发边界](product-positioning-and-boundaries.md) 是产品定义的权威依据；`ai-capability-audit.md` 将其转化为工程边界与验收标准；本台账记录每一工作流的当前状态、证据、阻塞和下一步。
> 若历史台账条目与产品定位文件冲突，以产品定位文件及审计规范当前有效章节为准。历史条目保留为当时决策轨迹，不自动构成当前待办。
> 状态必须由实际源码、测试、CI 或设备记录更新。不得根据计划、代码文件存在或模型回复推定完成。

> **2026-11-27 当前范围纠偏：** 本台账第 1–119 节按时间保留历史状态；其中临床 RedFlag detector、医学词表/阈值/处置文案医学签审、医生审批记录、五模式临床门禁及相关 `PARTIAL / RELEASE BLOCKED` 结论均已由第 120 节撤销。旧行即使仍保留原文，也不是当前缺口、待办、依赖或发布条件。当前项目是中医学习辅助工具，不是医疗诊断或临床分诊软件；不建设临床 detector、不安排医学背景人员审核、不恢复原 B 项。当前产品范围以第 120 节为准，当前五层云端集成状态以第 129 节为准。

## 1. 当前核验基线

| 项目 | 当前值 | 说明 |
|---|---|---|
| 仓库 | `just2512/nihaixia-app` | Fork 独立仓库 |
| 主分支 | `master` | 集成基线；每个实现切片从 master 派生独立工作分支，按小批量 PR 集成 |
| 本台账建立时 HEAD | `78f8f2bda9adb3adcb74ff46984c9a06284a2f58` | 约束文件更新提交 |
| AI 五层运行时代码集成基线 | `805f006ed502c5cbf10dba4ad30428ee9761eb42` | PR #622 Core-1 SessionState SQLite 有界投影合并点；之后 PR #623/#624/#625/#627 均为文档任务，不改变此运行时代码锚点 |
| 本轮 Integration 文档基线 | `c0dbf72cebc8345fc58163b9fe4cf30ee353820d` | PR #625 将专业版架构 v1.4 合入 master；同 SHA 的 Flutter tests run `46134367859` / regression job `140946259549` SUCCESS、Android arm64/JVM job `140948192923` SUCCESS、Fork License run `46134367761` / job `140946259607` SUCCESS；Push 事件 Branch validation job `140946261093` 与 PR required gate job `140949224193` 为 SKIPPED，不计 PASS。该文档基线相对 AI 运行时代码锚点 `805f006e` 只增加架构规范文档，不改变 Native/Dart 运行时代码。PR #627 在该完整主线基线上同步五层架构、AI 审计、授权协议及本台账；合并后主线 SHA/CI 由后续收尾记录更新。 |
| 应用版本 | `2.0.0+8054` | 以 `pubspec.yaml` 为准；新版本主线与 CI 证据将在 §67 记录 |
| README 版本说明 | `2.0.0+8054` | 与 `pubspec.yaml` / `docs/versioning-policy.md` 同步；由 `tool/check_version_source.sh` 持续检查 |
| AI 约束文件 | `docs/ai-capability-audit.md` | 本项目最高优先级 AI 改造约束 |
| AI 能力盘点 | `docs/ai-capability-inventory.md` | 现状材料；其中部分内容早于最新审计，必须按新证据更新 |
| 本地/云端模型完整开发方案 | `docs/ai-local-cloud-model-development-plan.md` | Provider、Model、Task 配置、Credential Vault、Gateway、本地/云端 Embedding/Reranker、索引、迁移、阶段和验收的强制实施标准 |
| 静态/动态审计报告 | `docs/ai-capability-audit-report.md` | 与约束文件分离，不得覆盖约束 |
| 多轮稳定性审计 | `docs/local-ai-multiturn-audit.md` | 只读审计交付物 |

**核验基线说明：** 本轮 Integration 任务从 `master@c0dbf72cebc8345fc58163b9fe4cf30ee353820d` 建立；该提交是 PR #625 的文档合并点，未改 Dart/Kotlin/Native 运行时代码。当前五层 AI 运行时代码锚点为 PR #622 merge `805f006ed502c5cbf10dba4ad30428ee9761eb42`。在 `c0dbf72` 上的 master Push Flutter regression run `46134367859` / job `140946259549` SUCCESS、Android arm64/JVM job `140948192923` SUCCESS、Fork License run `46134367761` / job `140946259607` SUCCESS；Push 事件 Branch validation job `140946261093` 与 PR required gate job `140949224193` 为 SKIPPED，不计 PASS。PR #627 通过独立分支同步四份共享约束文件，未合并前不改变 master。当前已合并的架构决策为专业版 v1.4 §18；它只冻结本地/云端双运行时、任务模型选择、统一 ai_access+AI 总开关、上下文配置及 Embedding/Reranker 的架构边界，不代表任何云端 Provider、Credential Vault、Model Gateway、本地 Embedding/Reranker runtime 或 Find N2 实测已完成。Native KV Cache token 数与 E4B 模型声明上下文长度仍只是只读观测；`conversationKvCacheBudgetStatus=NOT_CONFIGURED_DEVICE_CALIBRATION_REQUIRED`，Find N2 GPU/CPU、多媒体、进程恢复、真实 Token/context、数据清理和 TRACE 仍为 LOCAL ONLY / MISSING / UNKNOWN。任何本地执行前必须重新读取届时最新 `origin/master` SHA、CI、APK 和签名信息，不能沿用本表 SHA 直接构建。

## 2. 状态定义

| 状态 | 含义 | 转换条件 |
|---|---|---|
| `NOT_STARTED` | 尚未执行 | 只有明确开始并产生证据后才能变更 |
| `IN_PROGRESS` | 正在执行 | 必须记录当前工作范围和最新证据 |
| `PASS` | 验收通过 | 满足该项全部硬性验收条件，证据可复核 |
| `PARTIAL` | 部分实现/部分验证 | 必须列出已完成部分和剩余断点 |
| `FAIL` | 已执行且不满足要求 | 记录复现条件、失败证据和修复项 |
| `BLOCKED` | 有明确外部依赖阻塞 | 写清阻塞原因；无依赖的工作流继续推进 |
| `UNKNOWN` | 证据不足，不能判断 | 不得用推测补齐，不得计为 PASS |

每个任务同时记录证据类型：
- `CODE`：源码路径、类/函数和当前行号或稳定定位。
- `TEST`：测试文件、测试名称、断言内容和实际运行结果。
- `CI`：workflow、run ID、commit SHA、结论及失败步骤。
- `TRACE`：设备、系统、App SHA、模型版本、backend、场景 ID、轮次和日志关联。
- `REVIEW`：医学背景人员对红旗词表、处置文案或其他专业内容的审核记录。

## 3. 总体工作流状态

| ID | 工作流 | 当前状态 | 允许并行关系 | 完成定义 |
|---|---|---|---|---|
| A | P0 本地模型多轮稳定性与生命周期 | `PARTIAL`（云端代码/自动化/CI 已收口；剩余 GPU/CPU 多轮、多媒体、Native 生命周期与进程恢复均为 `UNKNOWN / LOCAL ONLY`） | 与 B/C/E 并行 | 多轮审计报告和自动化回归已交付；Find N2 GPU/CPU 各至少 20 轮实测由本地执行 |
| B | 问诊助手结果解释 | `IN_PROGRESS`（按审计 §14.2 / §16 区分 App 确定性规则结果与 AI 教学解释；完整问诊闭环仍须按对应代码、自动化和本地场景证据判定） | 与 A/C/D 并行 | 既有规则执行结果可追溯到知识库；AI 完整解释辨病辨证、病机、治法、方剂和针灸并支持追问 |
| C | 知识检索与本地条目引用 | `PARTIAL`（sourceId、本地条目定位与直接打开链路已接通；检索覆盖/相关性仍按黄金集核验） | 与 A/B/E 并行 | 桂枝汤组成 + 《伤寒论》条文黄金用例保留 query、召回顺序、来源 ID、App 内条目定位及展示；不要求普通学习资料外部卷页考证 |
| D | Headless Capability 盘点与最小适配器 | `PARTIAL`（18/23 项 Headless；5 项 Page-only；结构化问诊独立内联） | 已接入 `yunqi/ziwei/bazi/yijing/xiaoliuren/meihua/dosage/ziwu_liuzhu/almanac/solar_terms/dream/guansha/sanshan_lingqian/chenggu/shousheng_debt/huangdi_siji/saved_charts/yuxiaji_omen`；保留各自 Page builder | 每项能力按真实用途定义输入/输出契约、权限、错误及副作用语义；不以覆盖数量为目标，也不把 Headless 注册等同于模型提案授权 |
| E | AI 数据清理 | `PARTIAL`（沿用单库和现有清理实现；只保留针对性清理/非 AI 数据保留验证） | 与 A/B/C 并行 | 清除 AI 会话、任务、附件缓存和 TRACE；保留非 AI 数据与已安装模型；不拆库、不增加加密或备份体系 |
| F | 统一 TRACE 与审计证据 | `PARTIAL`（代码/CI 有覆盖；完整端到端设备 TRACE 为 LOCAL ONLY） | 与 A-E 按需并行 | Find N2 本地记录 trace_id、实际 backend 和各阶段事件 |
| G | 文档与版本一致性 | `PARTIAL` | 可独立执行 | README 与 pubspec 一致；审计报告/规范文件分离；文档状态不与代码事实冲突 |
| H | AI 五层核心职责解耦与模型运行时扩展 | `PARTIAL`（Core-0～Core-5 既有五层云端核心范围有代码/自动化/CI 证据；PR #625 已冻结 v1.4 本地/云端统一模型架构，PR #627 正同步五层/审计/授权/台账；新一轮运行时代码尚未启动。本地 Embedding/Reranker 为 MISSING / NEEDS LOCAL AUDIT；云端 Provider/Gateway/凭证/各任务 Adapter/AI 总开关/上下文 Token 预算端到端接线为 NOT_STARTED / MISSING；Find N2 E4B GPU/CPU/媒体/恢复仍 LOCAL ONLY / UNKNOWN） | Local 审计与 Remote 供应商/云端 Adapter 可以在不重叠文件范围内并行；公共 DTO/授权/任务配置先冻结 | 新增的双运行时能力必须实际接线并经过最终 HEAD CI；本地模型另需 Find N2 TRACE，不可用文档、Mock 或 CI 替代 |
| I | 用户 Markdown 书架本地知识库（未来能力） | `DEFERRED / NOT_AUTHORIZED`（设计已冻结，当前非优先级） | 等待核心五层 Core-0～Core-2 与多轮/证据边界稳定，之后须用户明确恢复书架事项 | 只有核心架构放行后才按书架专项文档实施；其交付不得阻塞核心主线，Find N2 仍需独立 TRACE |

> A 的云端工作已完成，当前剩余项仅为 Find N2 / E4B 本地实测，因此总状态从 `IN_PROGRESS` 校准为 `PARTIAL`，不得把设备未测记作云端阻塞。B/C/D/E/F/G 是全局 AI 改造的独立工作流，其状态不等同于本协议“情境问 AI”云端收尾状态；本轮不擅自把它们升级为 PASS，也不将其扩大为本次情境入口收尾的阻塞项。D 的适配器实现不得先于对应能力的行为基线，但其目录审计不受此限制。

## 4. 分工作流任务与验收清单

### A. P0 多轮稳定性与 Native 生命周期

- [ ] 只读完成 `docs/local-ai-multiturn-audit.md`，逐结论附源码行号。
- [ ] 画出 Engine 与 Conversation 独立状态迁移图，标出 null、半初始化、已释放引用和重入状态。
- [ ] 逐条审计 GPU 首轮失败 fallback、非首轮异常、空回复重试、Conversation-only 重建、Engine 重建及二次失败。
- [ ] 核对 Native Conversation 重建后历史回放；对比 SQLite transcript、Flutter UI messages、Native model context。
- [ ] 核对用户取消、Dart Future 超时、Native 仍运行、Activity 销毁、Engine 释放和 Conversation 复用。
- [ ] 核对 user/assistant 消息写入顺序、仅 user 落库的未完成轮次、重复发送与幂等性。
- [ ] 对 state:7 和无有效文本分别记录证据；无设备日志时根因标 `UNKNOWN`。
- [ ] 完成最小修复与 Kotlin/Flutter 自动化回归。
- [ ] Find N2 GPU 连续至少 20 轮；CPU 连续至少 20 轮；覆盖文字、图片、语音输入及进程中断/恢复。

**A 验收：** 不允许状态错乱、并发重入导致会话污染、空回复被当作成功、恢复后静默丢失上下文、取消后错误复用旧 Conversation。Native 执行状态未知时不自动重放。真机每轮可追溯；未实测保持 `UNKNOWN`。

### B. 全模式红旗安全门禁

- [ ] 列出自动、问诊、学习、工具、玄学五种模式所有模型调用入口。
- [ ] 覆盖 initialPrompt、历史续聊、附件转写/图像描述、工具结果回流等旁路。
- [ ] 对明确红旗在模型调用和普通业务路由之前确定性拦截。
- [ ] 区分本人、他人、知识性提问、假设句、引用、既往史、否定表达和时间信息。
- [ ] 歧义输入先澄清；不得让模型 prompt 决定安全放行。
- [ ] 医学词表、阈值和处置文案经医学背景人员审核并留存版本/审核记录。
- [ ] 为每个入口建立红旗正向、否定、他人、历史、知识性提问和歧义测试。

**B 验收：** 所有入口无绕过；明确高危输入在任何模型调用前命中；歧义不误判为安全放行；知识讨论/他人症状不会被静默当作用户本人急症；所有安全测试通过。任何红旗门禁缺口阻断相关发布。

### C. 检索黄金行为基线

- [ ] 建立黄金请求：“查桂枝汤组成，并找《伤寒论》对应条文”。
- [ ] 记录检索 query、命中条目 ID、排序、来源、原文定位、上下文注入和最终回答。
- [ ] 保存可复现测试夹具，不把一次模型自由生成文本当作唯一基线。
- [ ] 测试当前内存经典检索的召回与排序；明确漏召回、错排序和来源断链。
- [ ] 先锁定行为，再抽取 Headless adapter；对比前后输出与来源。
- [ ] FTS5 保持暂缓，除非黄金集证明现有检索存在可复现问题并有对照实验支持。

**C 验收：** 黄金输入可重复；召回 ID、排序、原文定位与上下文内容有记录；适配器重构不改变既有正确行为，或所有有意变化有原因、测试和用户可见说明。无实证不更换检索技术。

### D. Page Tool 与 Headless Capability

- [ ] 逐项盘点 AssistantToolRouter 注册能力。
- [ ] 标明 Page Tool、Headless Capability、Executed Capability，禁止混称。
- [ ] 只有页面 builder 的项目继续标记 Page Tool，不得标为 AI 可执行。
- [ ] 每个 Headless 接口定义 typed args/result、必填参数、单位、权限、来源、错误、取消和超时语义。
- [ ] 对医疗、个人生辰、健康历史等敏感数据设置显式授权和领域隔离。
- [ ] 通过工具执行 trace 证明模型/调度层实际触发业务函数，并验证结果回流。

**D 验收：** 页面打开不算执行；工具名出现在 prompt 不算执行；模型口头声称成功不算执行。必须有实际函数调用、参数校验、结果验证、source ID 和会话回传证据。

### E. 低成本数据保护

- [ ] 核对 `allowBackup`、`fullBackupContent`、`dataExtractionRules` 与最终合并 Manifest。
- [ ] 清点 SQLite 会话/消息/问诊任务、附件原件、转写文本、缩略图、临时文件和中间缓存。
- [ ] 增加清除全部 AI 数据入口及二次确认。
- [ ] 清除时处理数据库记录、文件、关联引用和孤儿缓存；记录部分失败。
- [ ] 清除后强制重启 App，验证数据不可恢复。
- [ ] SQLCipher 单独评估，不与本轮低成本保护混做。

**E 验收：** 备份策略在 Android 版本范围内有配置和合并结果证据；清除范围完整；清除后重启无会话、消息、问诊快照、附件原件、转写与缓存残留。数据库加密若未立项，明确记录为未实施，不得宣称已加密。

### F. TRACE 与隐私

- [ ] trace_id 从输入贯穿安全、路由、检索、上下文、模型、工具、结果、展示、持久化。
- [ ] 默认关闭；显式审计开关开启。
- [ ] 普通日志不保存健康正文、生辰、图片、音频和个人身份信息。
- [ ] TRACE 关闭时证明业务结果与执行顺序不变。
- [ ] 日志写入失败不阻断业务。
- [ ] 执行状态区分 NOT_STARTED / SUCCEEDED / FAILED / UNKNOWN。

**F 验收：** 已执行场景可从输入追到最终展示；关键节点缺失即不通过；敏感数据不进入公共 CI 日志或仓库。

### G. 文档与版本一致性

- [ ] README 版本从 `pubspec.yaml` 单一来源同步为 `1.11.30+8039`（若版本有更新，以更新后的 pubspec 为准）。
- [ ] `docs/ai-capability-audit.md` 只放规范与硬门槛。
- [ ] `docs/ai-capability-audit-report.md` 放静态/动态审计报告。
- [ ] `docs/local-ai-multiturn-audit.md` 放 Native 多轮专项审计。
- [ ] `docs/ai-capability-inventory.md` 逐次更新现状，注明审计 SHA 与日期。
- [ ] 增加文档版本一致性检查，避免 README 与 pubspec 再次漂移。

**G 验收：** 文档命名无覆盖冲突；所有状态均注明证据日期和 commit SHA；历史审计与当前状态分开，不能将旧报告误当最新。

## 5. 统一验收记录格式

每次更新任务状态必须使用以下格式：

| 字段 | 必填内容 |
|---|---|
| Task ID | A/B/C/D/E/F/G + 子项编号 |
| Status | NOT_STARTED / IN_PROGRESS / PASS / PARTIAL / FAIL / BLOCKED / UNKNOWN |
| Commit | 对应源码/文档 SHA |
| CODE | 文件、类/函数、行号 |
| TEST | 测试文件、测试名称、实际结果 |
| CI | Workflow、run ID、head SHA、结论 |
| TRACE | 场景 ID、设备、系统、模型、backend、轮次、日志 |
| Gap | 尚未满足的验收条件 |
| Next action | 可执行的下一步，不写泛化口号 |

未执行测试不得写 PASS；测试通过但真机未测，整体能力不能标 IMPLEMENTED；设备不可用写 UNKNOWN，不得用模拟器结果代替。

## 6. 发布硬门槛（不可豁免）

以下任一项 FAIL，阻断相关功能发布；任一项 UNKNOWN，不能宣称该能力完成：

1. 全模式红旗前置安全门禁。
2. 问诊与玄学领域隔离，规则引擎结果不可被模型覆盖。
3. 工具执行状态安全；未知执行状态不盲目重放。
4. 来源可信；不伪造原文、诊断、计算值和业务执行结果。
5. 会话隔离、跨轮历史一致性和恢复可验证。
6. “清除全部 AI 数据”真实删除数据库与附件/缓存。
7. Find N2 目标设备的关键多轮 GPU/CPU 场景有真实 TRACE。

## 7. 变更控制

- 本台账和 `docs/ai-capability-audit.md` 是后续 AI 改造的执行依据。
- 新增抽象、依赖、数据库表、会话体系、向量检索、DAG 或 Agent 平台必须先给出失败证据、收益/风险、替代方案和回滚路径；未经项目决策不得引入。
- 任何降低安全门槛、改变数据模型、改变检索语义或扩大模型权限的修改，必须单独说明并经用户明确决策。
- 每次改造提交都要更新本台账对应项；只改代码不更新证据台账，不视为完成交付。
- 后续复核必须读取最新 master，不沿用旧 SHA、旧行号和过期 CI 结果。

## 8. 多分支并行执行协议（跨对话强制续接）

本项目后续执行必须遵循 [AI 改造多分支并行执行协议](ai-parallel-execution-protocol.md)。该协议是执行方法的持久化依据，优先用于分支创建、文件所有权、并行调度、小批量集成、CI 分层验收和跨对话恢复；不得仅依赖聊天上下文。

每轮继续时必须先读取最新 master、本台账、`docs/ai-capability-audit.md` 和并行协议，再刷新分支/PR/CI 状态。应主动推进所有无依赖的未完成任务，不等待用户逐项点名。分支验证通过不等于全量回归或真机验收通过；PR 不得在质量门槛未满足时合并。

本次复核记录（2026-11-10）：
- master 基线：`60011c4d237cd8d80659038beb6a3a7257228e01`；本次并行协议已提交 master：`4504a5bfee3b7193989a968485ec66b7f567e5cf`。后续以更新后的 master SHA 为准。
- A 多轮审计报告已提交独立分支；审计交付存在，但修复与 Find N2 GPU/CPU 各 20 轮 TRACE 未完成。
- B 全入口红旗审计报告已提交独立分支；策略实现、入口接入、医学审核与完整测试矩阵未完成。
- C 黄金基线规范已提交独立分支；真实检索快照仍 UNKNOWN，不能启动检索行为重构。
- E Android 备份限制 PR #19 已打开；PR-level Flutter regression run `42845985076` 正在执行，当前多个专项步骤已通过，后续全量回归尚未开始；Android merged manifest/build 证据仍缺失。不得合并。
- 主线全量 Flutter 测试的既有失败原因尚未取得完整日志，保持 UNKNOWN；不得把它归因于本轮文档变更。
- 下一项自动执行：继续 A 最小 transcript rehydration 修复前的 LiteRT-LM API/Native 生命周期核验；并行启动 B 纯 Dart 红旗 preflight 状态契约与语义单测；C 生成真实黄金检索快照；E 完成 merged manifest/build 与 AI 数据/附件清除范围盘点。各项按协议使用独立分支/文件所有权。


## 10. 2026-11-12 当前主线增量复核（基线：`28b6bbf5928c44e2befb85b3fbaa6220827634e7`）

> 本节只记录本轮重新读取的 master 代码、已合并 PR 和当前 CI 证据。未合并 PR 不计入 master 已实现；CI 运行中/失败不得写 PASS；Find N2 真机没有本轮 TRACE，相关能力仍为 PARTIAL/UNKNOWN。

### 10.1 当前主线与集成状态

| 对象 | 状态 | 当前证据 / 处理 |
|---|---|---|
| master | 当前审计基线 | `28b6bbf5928c44e2befb85b3fbaa6220827634e7`；由 PR #73 合并后形成 |
| PR #71 红旗 provenance 契约 | MERGED | 合并至 master；Flutter regression + Android arm64 CI run `43143105547` SUCCESS。仅证明策略契约，不证明自然语言 detector、生产入口门禁或医学审核完成 |
| PR #73 TRACE 清理生命周期协调 | MERGED | 合并至 master；run `43143105547` Flutter regression SUCCESS、Android arm64 CI SUCCESS；Branch validation 为 SKIPPED |
| PR #74 旧附件迁移分支 | CLOSED / SUPERSEDED | 旧 base `bc29aef2` 已过期；实现从当前 master 重建为 PR #78。旧 CI 不继承 |
| PR #76 设置页清除入口 | OPEN / CI RE-RUN PENDING | 最新 head `3d8c02448d580ea2758c373e36536e8bdbbf3d93`；首次全量回归 run `43144522461` 1325 passed / 1 failed / 15 skipped。唯一失败为本 PR 新增直接 `showDialog` 违反 fold-aware navigation contract；已改为 `showFoldAwareDialog`，新 run `43145157603` pending，未验收 |
| PR #77 SQLite 原子轮次故障注入测试 | OPEN / IN_PROGRESS | head `f52ecfbd8dd0627fe608f3152744ed146a205dec`；run `43144699629` 全量回归执行中。新测试通过 SQLite trigger 注入 assistant insert 失败，验证 user insert 同事务回滚 |
| PR #78 生产附件归属迁移 | OPEN / IN_PROGRESS | head `e6935ce45e7499ceac5f7bb7d3903692234684eb`；run `43144948665` 正在执行录音重试 Widget 回归。未通过前不合并 |

### 10.2 A-G 当前核验结果

| ID | 状态 | 当前已核验事实 | 未闭环 / 下一项 |
|---|---|---|---|
| A 多轮稳定性与 Native 生命周期 | PARTIAL | `MainActivity.runAiTask` 使用单线程 `aiExecutor`；Native 多轮失败恢复此前成功轮次，不自动重放当前 UNKNOWN 请求；`DatabaseHelper.saveAssistantTurn` 已用 SQLite transaction 写入 user/assistant pair；`LocalAiInterviewScreen._persistSuccessfulTurn` 对历史持久化失败显示可见错误 | PR #77 故障注入测试待 CI；`onDestroy` 只排队释放并 shutdown executor，未等待 teardown 完成；Find N2 GPU/CPU 各 20 轮和跨层 TRACE UNKNOWN |
| B 全模式红旗安全门禁 | PARTIAL / RELEASE BLOCKED | `RedFlagPreflight` 已有 source、detector/rule-set version provenance 与 subject/time/polarity 状态契约；PR #71 已合并，测试在 run `43143105547` 通过 | 没有自然语言 detector；尚未接入所有模型调用/普通业务路由入口；没有医学词表、阈值和处置文案审核记录。不得用人工构造的 `RedFlagAssessment` 单测替代真实 detector |
| C 检索黄金行为基线 | PARTIAL | `test/ai_retrieval_golden_snapshot_test.dart` 与 `test/fixtures/ai_retrieval_golden_metadata.json` 已形成可版本控制基线；run `43143105547` 的 golden snapshot 步骤成功，artifact `13911060760` 可复核 | 本轮快照：原始自然语言 query 命中 0；派生 query “桂枝汤” 196、“桂枝” 294、“伤寒论” 121；上下文 RETRIEVED、9 个 source IDs、纸本/卷页定位 9 项均 MISSING。上下文含 4 个方剂 ID，其中 3 个并非用户直接点名；当前实现会按组成药名扩展方剂候选，需评估相关性，但在完成对照测试前不改变排序/检索语义 |
| D Headless Capability | PARTIAL | `AssistantToolRouter` 当前 24 项注册；结构化辨证在统一对话内联执行，其余 23 项仍为 Widget/page builder；参数验证目前为 date/integer/choice/text 基础校验 | 未发现统一 Headless execute/result 协议、统一权限/取消/超时和结果回传证据；先逐项盘点真实业务函数及现有行为基线，再选最小适配器，不以页面打开冒充执行 |
| E 本地 AI 数据保护 | PARTIAL | PR #73 已提供 TRACE 停止/flush、清理期间生命周期协调；PR #76 增加设置入口；PR #78 将新建图片/录音迁移到 AI-owned 目录。SQLite 清理测试覆盖 AI 会话表清理和非 AI 数据保留 | #76/#78 CI 未通过前不合并；旧共享 temp 孤儿附件没有可靠归属证据；Android Manifest 当前未显式声明 `allowBackup`、`fullBackupContent` 或 `dataExtractionRules`，合并 Manifest/备份行为尚未核验。不得未经独立决策全局禁用 Android backup |
| F TRACE 与隐私 | PARTIAL | TRACE writer/recorder 默认关闭；事件字段白名单、失败不阻断业务、关闭后拒绝新事件等已有单测；PR #73 将 writer/recorder 进程级共享并与清理生命周期协调 | trace_id 尚未贯穿 Dart 输入、MethodChannel、Native 推理、检索/工具、最终展示和 SQLite 持久化；未完成设备级端到端 TRACE |
| G 文档与版本一致性 | PARTIAL | README 与 `pubspec.yaml` 均显示 `1.11.30+8039` | 本次新增审计报告和台账更新仍在独立文档 PR；能力盘点文件需继续按最新审计 SHA 维护 |

### 10.3 当前执行顺序（不等待用户逐项点名）

1. 完成 PR #76 的 fold-aware dialog 修复后全量 Flutter 回归与 Android arm64 验收；失败则按失败测试继续修复。
2. 完成 PR #77 原子事务故障注入测试；若失败，核对真实 SQLite transaction 和 test factory 隔离，不弱化回滚断言。
3. 完成 PR #78 录音重试及全量 Flutter/Android CI；若失败，查路径注入、录音状态与测试等待条件，不通过跳过测试处理。
4. 小批量集成上述通过的独立切片；每次集成后刷新 master 基线并重新校验后续分支。
5. E：核查旧共享 temp 附件的历史命名和持久化引用；只对可证明属于 AI 的路径制定清理策略。补充 Android merged manifest / backup 行为证据；备份策略变更单独评估。
6. A：补 Native Activity destroy / executor teardown 可注入测试；继续核对 SQLite、Flutter UI、Native 成功轮次的一致性。真机 GPU/CPU TRACE 必须由 Find N2 实测提供。
7. F：冻结跨层 trace_id 契约后，再按输入→门禁→路由→检索→模型→工具→展示→持久化逐段接入；TRACE 默认关闭且不记录敏感正文。
8. B：在没有医学审核记录前，不引入未经审核的词表/阈值/处置文案；先完成 detector 入口清单和 fail-closed 接入设计，避免静默放行。
9. C：围绕当前黄金快照中方剂候选扩展行为补相关性对照用例；保持原始基线，任何检索语义变化必须显式更新 golden fixture 并说明影响。
10. D：按 24 项工具逐项建立输入/输出、参数、权限、取消、错误和执行证据表；只对已有确定性业务函数建立 Headless adapter。
11. 每个已合并代码切片立即更新本台账；真机未测、merged manifest 未核验、医学审核缺失等项目继续保持 PARTIAL/UNKNOWN。



## 11. 2026-11-12 PR #77 集成后复核（当前 master：`e279d7a4ce65edc5a32d7521231f57c413db6895`）

PR #77 已 squash merge。其 Flutter full regression `43144699629` SUCCESS（1326 passed / 15 skipped / 0 failed）；Android arm64 APK/ABI build 与 unit tests SUCCESS；Branch validation SKIPPED。合并后当前 master 为 `e279d7a4ce65edc5a32d7521231f57c413db6895`。

### 11.1 最新未合并切片

| PR | Head SHA | CI run | 当前状态 |
|---|---|---|---|
| #76 设置页清理入口 | `daf8cc732b902540089be8173e9df726075c38ae` | `43146455398` | Flutter regression IN_PROGRESS；前一修复版 run `43145157603` Flutter SUCCESS（1326 passed / 15 skipped），Android arm64 job仍在该旧head上执行；当前 head包含清理范围文案修订，必须等新head完整验收 |
| #78 生产附件归属迁移 | `bddf71287b499edb807ec90e8c6b635d7ca76798` | `43146481834` | Flutter regression IN_PROGRESS；已增加固定泵帧等待，测试临时目录IO使用 tester.runAsync；仍待录音重试和图片归属回归通过 |
| #79 审计/台账/能力/TRACE 契约文档 | head 随本 PR 文档提交持续更新 | `43146991805` 为较早 head 的 run | 较早 head Flutter SUCCESS；Android arm64 job IN_PROGRESS；当前 head 必须重新触发并验收 |

### 11.2 E 清理范围增量

PR #78 现在同时包括：
- 图片/录音进入 `local_ai_attachments` AI-owned 目录；
- 成功复制后，仅在来源路径位于 app temp root 内时删除 image_picker 的缓存副本；外部 provider 路径不删除；
- `LocalAiAttachmentStore.clearAll` 除专属目录外，只额外清理共享 temp root 下精确匹配 `local_ai_<digits>.wav` 的旧版录音；不递归子目录，不删除泛化图片文件或其他 temp 文件；
- 对上述 allowlist 新增单测，验证旧录音被清除、普通文件与嵌套目录文件保留。

因此 E 的旧附件边界更新为：已知旧版录音有精确清理策略；旧版共享 temp 图片缺少稳定归属标识，仍不清理。Android backup 行为仍 UNKNOWN，不禁用全局备份。

### 11.3 A-G 状态更新

- A：原子轮次事务故障注入测试已合并并通过 Flutter/Android CI；Native Activity teardown 与 Find N2 真机一致性仍 PARTIAL/UNKNOWN。
- B：仍 PARTIAL / RELEASE BLOCKED。已定位所有 Flutter 生产入口：活动结构化问诊答案、工具路由、文本 sendMessage、图片 sendImage、录音 sendAudio、症状整理 extractSymptoms；Native 对应 MethodChannel 入口仍无真实自然语言/多模态 detector。
- C：黄金基线不变；候选相关性问题继续待对照用例，不直接改排序。
- D：24 项注册表完整清单已追加至能力盘点；23 项仍是页面 builder，Headless 协议缺失。
- E：#76/#78 当前 head 的 CI 未结束，不合并；旧版精确录音清理已加入 #78。
- F：trace_id 端到端契约仍未实现。
- G：README/pubspec 版本一致；审计报告和台账仍待文档 PR #79 最新 head 验收。

### 11.4 下一步

1. 完成 #76 当前 head Flutter/Android CI，成功后合并并验证主线。
2. 完成 #78 当前 head 录音重试、图片复制/安全清理、旧录音 allowlist 测试及全量 Flutter/Android CI；成功后合并。
3. 合并后重新读取 master，更新 #79 文档基线和 PR/CI 状态。
4. 继续 A Native teardown 矩阵、F trace_id 契约、B detector 入口门禁设计、C 检索相关性对照、D Headless 适配。
5. 真机、医学审核、Android merged manifest/backup 未取得证据的项目继续保持 UNKNOWN / RELEASE BLOCKED。


## 12. F：trace_id 端到端契约已冻结为文档基线（尚未实现）

新增 `docs/ai-trace-contract.md`，基于当前 `AiTraceRecorder`、`AiTraceEvent`、`LocalAiTraceFileWriter` 和 `assistant_messages.metadata` 现状定义传播契约。

关键约束：
- TRACE 关闭时不生成 ID、不传递、不写 SQLite metadata；开启时每个用户轮次只生成一个 32 位小写十六进制 trace_id。
- trace context 必须显式贯穿结构化问诊、工具路由、文本、图片、录音、症状整理、Native MethodChannel、最终展示和 SQLite。
- MethodChannel 增加可选 `trace_id`，Native 原样回传；缺失/错配标记 UNKNOWN，不重新生成 ID。
- SQLite 复用现有 `assistant_messages.metadata TEXT`，user/assistant 两条消息写入相同 trace_id；不增加 conversation table/schema column。
- 复用已有 AiTraceStage/AiTraceStatus；只写 allowlisted metadata，不记录用户原文、prompt、response、症状、附件路径、ASR/OCR 或身份信息。
- writer 现有 500 events / 7 days 限额保持；清理仍由 process-wide runtime disableAndFlush → clear → restore 负责。

实施按文档第 7 节逐层推进：Flutter context → Dart MethodChannel → Kotlin 原样回传 → SQLite metadata → 跨层故障注入/隐私测试 → Find N2 真机 TRACE。当前 F 仍 PARTIAL；文档冻结不等于代码实现完成。


## 13. 2026-11-12 最新 CI 纠偏记录

本节覆盖第 11 节之后的新提交，防止台账继续引用旧 head 或把失败写成运行中：

| PR | 最新 head | 最新 CI | 处理 |
|---|---|---|---|
| #76 设置页清理入口 | `5ee908134f27e15caf907a0751c580fbed92a13a` | run `43147357775` PENDING | 前一 head run `43146455398` 的 1327 tests 中仅 1 项失败：测试仍查找旧警告文案；已同步更新断言。更早 head `43145157603` Flutter 1326 passed / 15 skipped，但不是当前 head 结论 |
| #78 附件归属迁移 | `23efe6b625b88eabeae475c5374a8cea8dd8b9a4` | run `43147189070` PENDING | 旧 head run `43146732341` Flutter FAIL：附件存储文件 raw RegExp 字符串损坏、widget test 在 fakeAsync 中做真实文件系统操作且产生两个不必要非空断言 warning；已重建完整 store 文件，测试改用 fake recording store，清理 allowlist 由非-widget SQLite/文件系统单测覆盖 |
| #79 审计/台账/能力/TRACE 契约文档 | head 随本 PR 文档提交持续更新 | run `43146991805` 为较早 head | 较早 head Flutter regression IN_PROGRESS；本轮更新后需验收新 head |

### 当前执行约束

- #76/#78 当前 head 的 CI 必须从头通过 Flutter regression 和 Android arm64；不能沿用旧 head 的部分成功。
- #78 的生产代码保留图片来源清理：仅当来源路径位于 app temp root 内才删除；外部 provider 路径不删除。
- #78 的旧录音清理严格使用 `local_ai_[0-9]+.wav` 文件名 allowlist，单层枚举，不递归；未知图片/普通文件/子目录均保留。
- #76 警告文案区分“已知旧录音会清理”与“无法可靠归属的旧共享临时图片不清理”。
- #79 只在其最新文档 head CI 完成后合并；合并前再次更新本台账中的当前 master SHA 和所有 PR/CI 状态。


## 14. PR #76 集成后当前执行快照（2026-11-12）

PR #76 已 squash merge，提交 `eaa83b440ddb1299a7eac58b70067de38ad44ea2`；Flutter full regression SUCCESS，Android arm64 APK/ABI + unit tests SUCCESS。当前 master 为 `eaa83b440ddb1299a7eac58b70067de38ad44ea2`。

| PR | 最新 head | CI | 当前状态 |
|---|---|---|---|
| #76 | 已合并 | run `43147357775` | MERGED；Flutter + Android SUCCESS |
| #78 附件归属/旧录音 allowlist | `6c3fb70bba38bff3831fea27dfcdadba5994dc48` | run `43148511074` | PENDING；前一 head targeted recorder test 已通过，full regression 因另一录音文件检查测试未注入 fake store失败，已补注入并改为固定帧等待 |
| #80 Native Activity teardown 序列化 | `fc640d431eb58a62a81d507e663674fd1a746e28` | run `43148298845` | Flutter full regression IN_PROGRESS；Android job 尚未启动 |
| #79 审计/台账/能力/TRACE 契约文档 | head 随本 PR 更新 | run `43147546530` | 该 run 的 Flutter + Android SUCCESS；本次台账更新后必须按新 head 重新验收 |

### 14.1 A / E 当前状态

- A：SQLite 原子轮次测试已合并；Native teardown 改为进程级单线程队列，Activity destroy 后拒绝未开始旧任务并将 release 排入共享队列，新 Activity 的模型任务排在 release 后。PR #80 仍待 CI；真机折叠屏/Activity recreation 和 GPU/CPU TRACE UNKNOWN。
- E：设置页清理入口、二次确认、逐域结果和失败域中文说明已合并。附件归属迁移、旧版精确录音清理和 image_picker app-temp 缓存副本清理仍在 PR #78，未通过当前 head CI 前不合并。
- #78 录音重试 UI 测试和文件存储测试分层：Widget 测试用 fake store 验证录音状态恢复；文件系统测试验证 AI-owned 目录与精确 legacy allowlist，不在 fakeAsync 中执行真实目录创建。
- PR #80 的 process executor 是进程级 daemon 单线程队列，不在 Activity onDestroy 时 shutdown；这是为了确保旧 Activity release 先于新 Activity load。若模型调用永久不返回，新 Activity 也会等待旧任务结束；不能通过并行加载绕过该安全边界。

### 14.2 下一步

1. 完成 #78 当前 head 全量 Flutter regression 与 Android arm64；通过后小批量合并。
2. 完成 #80 Flutter/Android CI；失败按真实日志修复，不降低队列顺序断言。
3. #78/#80 合并后刷新 master，再更新 #79 的最终基线/PR 状态并合并文档。
4. 继续 F trace_id 跨层实现；B 仍等待医学审核 detector；C 做检索相关性对照；D 做确定性 Headless adapter；真机证据由 Find N2 本地 TRACE 提供。


---

## 9. 2026-11-12 11:42（UTC+8）主线续接复核

本节覆盖此前 2026-11-10 记录及 2026-11-12 早间增量记录；如状态冲突，以本节对应 SHA 的最新远端证据为准。

### 9.1 当前主线与 CI

- 当前 master：`eaa83b440ddb1299a7eac58b70067de38ad44ea2`。
- Flutter 全量回归：run `43148541339`，job `130952021084`，SUCCESS。
- Android arm64 APK/ABI 构建与 Native unit tests：run `43148541339`，job `130953844163`，SUCCESS。该 job 是 ABI/build 验证，不是 Find N2 真机运行。
- `Analyze and test`：job `130952020768` 在本次记录时仍 IN_PROGRESS；因此 master CI 总状态不能标为全绿。
- Branch validation 在主线事件中 CANCELLED/SKIPPED，不计 PASS。

### 9.2 PR 与集成状态

| PR | 工作流 | 当前状态 | 基线 / head | 证据与下一步 |
|---|---|---|---|---|
| #71 | B 红旗 provenance 契约 | MERGED | merge 已进入主线历史 | 仅证明结构化 provenance 契约；自然语言 detector、全入口 fail-closed、医学审核仍缺失 |
| #73 | F TRACE runtime 与清理协调 | MERGED | merge commit `28b6bbf5928c44e2befb85b3fbaa6220827634e7` | 仅证明 recorder 生命周期协调；端到端 trace_id 仍 PARTIAL |
| #76 | E 设置页清理入口 | MERGED | merge 已进入当前主线 | 入口/二次确认已存在；删除边界和重启后不可恢复尚未证明 |
| #77 | A SQLite assistant turn 原子持久化测试 | MERGED | merge commit `e279d7a4ce65edc5a32d7521231f57c413db6895` | 测试覆盖 assistant insert 失败时 user insert 同事务回滚；不替代真机 transcript 一致性 |
| #78 | E 生产附件归属 | OPEN | base `eaa83b44...`；head `7a03023aab43ac3fcae6af744fd94c571a8f92ae` | 已从旧基线重放到当前 master；Flutter regression 与 branch validation 仍运行。此前旧基线 Flutter/Android 通过不能替代新 head 验收 |
| #79 | G 审计报告/能力盘点/台账/TRACE 契约 | OPEN | base `eaa83b44...`；head `5ecdfe8511aee825b2676541f2d3188acd29855f`（本台账更新前） | 已重放到当前 master；本次追加记录后 head 将变化，需以 GitHub 最新 head/CI 为准 |
| #80 | A Native Activity teardown 串行化 | OPEN | base `eaa83b44...`；head `46ad1bb4c9c10a793b1d8808b7b6870fd00567d5` | 已从旧基线重放到当前 master；Flutter regression 与 branch validation 仍运行，等待新 head CI |
| #81 | C 精确方剂查询避免无关候选扩展 | OPEN | base `eaa83b44...`；head `bff30502a261ecbc67b519991808cdeb39168a12` | Flutter regression FAIL，Android arm64 SUCCESS；失败见 9.3，修复并更新黄金快照前禁止合并 |
| #74/#75 | 旧附件分支 / 旧台账分支 | CLOSED, NOT MERGED | base 为 `bc29aef2...` | 不再作为集成候选；对应工作已分别由 #78/#79 当前基线分支承接 |

### 9.3 C 精确方剂检索失败基线（PR #81）

- CI run `43148982819` Flutter job `130953417214`：失败；Android arm64 job `130954217277`：成功。
- 新增的“单味药查询仍按方剂组成匹配相关方剂”测试在 `test/assistant_knowledge_context_test.dart:40` 失败：查询“桂枝”时，受 `maxFormulaEntries = 4` 上限影响，结果没有包含测试硬编码期待的“桂枝汤”。这是候选排序/上限与测试断言的冲突，不能通过扩大上限来掩盖。
- `test/ai_retrieval_golden_snapshot_test.dart:183` 失败：精确方剂过滤后上下文构成变化，新增来源 ID `herb:桂枝`，与旧黄金快照不同。该变化必须基于实际输出审核并更新快照；不能删除快照断言或把变化默认为正确。
- 下一步：分别审查“精确方名查询”与“单味药成分查询”的业务契约；保留精确方名不扩展无关方剂的目标，修正不合理测试前先确认候选截断行为；记录新旧来源 ID、排序和上下文差异，再更新黄金快照并跑完整回归。

### 9.4 A-G 当前状态与可执行缺口

- A：PARTIAL。SQLite 成功轮次原子写入测试已合并；PR #80 在当前 master 上重新验收。Find N2 GPU/CPU 各至少 20 轮、图片/语音和进程恢复 TRACE 仍 UNKNOWN。
- B：PARTIAL / RELEASE BLOCKED。结构化 preflight 与 provenance 存在，但当前代码没有经医学审核的自然语言 detector；不能将无 detector 的输入当作 CLEAR，也不能自行编造医学词表/阈值/处置文案。下一步是全入口调用图和 fail-closed 接入设计，正式词表等待医学审核。
- C：PARTIAL。黄金快照 CI 可执行；PR #81 当前行为变化未通过快照回归，暂停合并。
- D：PARTIAL。按审计报告，24 项注册能力中 23 项为页面 builder；需继续逐项确认 Page Tool / Headless / Executed，不能将页面打开计作工具执行。
- E：PARTIAL。设置入口已合并；PR #78 当前基线附件归属迁移正在 CI。旧共享临时目录中无法可靠归属的图片、Android 备份副本及外部导出副本不在可证明清理边界；SQLite 数据库混合 AI 与非 AI 数据，禁止直接排除整个数据库备份或全局关闭备份。
- F：PARTIAL。writer/recorder 默认关闭且清理协调已合并；trace_id 尚未贯穿输入、安全、路由、检索、模型、工具、结果展示和 SQLite。
- G：PARTIAL。PR #79 更新审计报告、能力盘点、TRACE 契约和本台账；README 与 pubspec 当前版本仍需自动一致性检查。

### 9.5 当前并行调度

1. 等待 #78/#80/#79 当前 master head 的 CI 完成；逐项读取失败日志，不用旧基线 CI 代替。
2. #81 保持未合并，先修候选截断测试契约和黄金快照差异。
3. E 下一切片：核对清理 coordinator 的每个数据域与 Android merged manifest；数据库/附件/Native runtime/TRACE 的清理结果分别报告，重启验证缺失时保持 UNKNOWN。
4. B 在不修改 Native 共享文件的前提下，推进纯 Dart 入口清单、调用边界测试和 fail-closed 契约；不启用未经医学审核的 detector。
5. D 完成 24 项 ToolRouter 注册表逐项分类，优先只读盘点，不抽取未有行为基线的 Headless adapter。
6. F 先冻结跨层 trace_id 传递契约，再按文件所有权分批接入；不得将 #73 生命周期协调等同于端到端完成。

### 9.6 证据边界

本次状态只依据 GitHub master/PR、源码、测试文件和 Actions job/log。未执行 Find N2 真机测试；未取得用户设备的 GPU/CPU、图片/语音、进程恢复 TRACE。所有相关设备验收继续标记 UNKNOWN。


## 10. 2026-11-12 后续增量：当前主线并行验收续接

- PR #78 附件归属迁移已重放到 master `eaa83b440ddb1299a7eac58b70067de38ad44ea2`，当前 head `7a03023aab43ac3fcae6af744fd94c571a8f92ae`；Flutter regression 仍 IN_PROGRESS，branch validation changed tests 已 SUCCESS，另一轮 branch validation SKIPPED。Android arm64 job 尚未在该 head 上执行成功，不得标完整 CI PASS。
- PR #80 Native Activity teardown 串行化已重放到同一 master，当前 head `46ad1bb4c9c10a793b1d8808b7b6870fd00567d5`；Flutter regression 和 branch validation 均 IN_PROGRESS；Android arm64 仅旧 head 有 SUCCESS，新 head 尚待验证。
- PR #81 精确方剂检索当前 head 已更新为 `f26455f0ec1bcabaf04c5fa91ab4c8821274f827`。针对前次失败做了两项修订：成分匹配测试改用当前方剂库中唯一包含“白蜜”的“大半夏汤”，避免把前 4 条截断结果写成固定方剂排序契约；黄金 metadata 按 CI 实际观察到的差异更新为 sourceIds `formula:guizhi_tang`、`herb:桂枝` 和四条伤寒条目，context textLength 2199、MISSING locator 6。新 head Flutter regression 尚在 QUEUED/IN_PROGRESS，不能标 PASS。
- PR #82 新增 `test/local_ai_data_clear_database_boundary_test.dart`，head `6089c4bcc73a00e749b7dfc413d15f87f42f5275`，从当前 master 创建。该测试使用真实 SQLite FFI，验证 assistant_conversations、assistant_messages、tcm_interview_tasks、legacy chat_history 清空，同时 bookmarks、diagnosis_history、search_history、user_settings 保留，并在关闭/重开数据库后复验。该测试只覆盖数据库边界，不替代附件、Native cache、TRACE、Android 备份和真机清理验收；CI 尚未结束。
- PR #79 本台账分支在本节追加后会产生新 head，必须在 GitHub 上重新读取最终 SHA 和 CI，不得继续引用更新前 head `601606aa...`。

### 后续执行约束

1. #78/#80/#81/#82 的新 head CI 全部结束前不合并；每个失败必须读具体 job/step/log。
2. #82 若通过，数据库清理子项可记为 CODE+TEST+CI 的 PARTIAL 证据；清理后重启仅由 FFI 文件重开证明数据库持久化结果，不代表 Android 进程重启或全数据不可恢复。
3. #81 只有在新 head 的检索专项、黄金快照和完整 Flutter regression 通过后，才可进入小批量集成。
4. 当前主线 Android arm64 build/Native unit tests 已 SUCCESS；主线 `Analyze and test` 仍以 Actions 最新状态为准，不沿用早前 IN_PROGRESS 记录。


## 11. 2026-11-12 12:05（UTC+8）D 目录审计与 E 备份边界增量

### 11.1 D：24 项工具注册表已完成源码逐项分类（审计完成，不等于功能改造完成）

- 在 `docs/ai-capability-inventory.md` 新增 24 项逐项清单，按 `lib/screens/assistant_tool_router.dart` 的实际常量和 `_all` 列表核对。
- 结论：24 项注册能力中，23 项是 Widget Page Tool；`structured_diagnosis` 是由 `LocalAiInterviewScreen` 特殊接管的内联问诊流程，其注册 builder 主动抛出 StateError；该注册表没有可证明的通用 Headless Capability。
- 注册参数目前只有 `yunqi.date` 一个可选日期字段；没有统一 typed result、cancel、timeout、来源 ID 或通用执行状态协议。
- 这完成的是代码盘点，不是 D 完成。下一步按页面逐项检查纯计算函数、输入、结果回传、持久化，再选一个低风险纯计算能力做最小 Headless adapter；不一次性改造 23 个页面。

### 11.2 E：Android 备份规则的最小安全切片

- PR #83：`work/ai-targeted-backup-exclusions-2026-11-12`，当前 head `f1f196ce0651cf37aea23a2739891d4ac47ea891`。
- 配置 `fullBackupContent` 与 Android 12+ `dataExtractionRules`，只排除 `files/ai_models/`、`ai_trace.jsonl`、`ai_trace.jsonl.tmp`；不设置 `allowBackup=false`，不排除数据库 domain。
- 清理确认页同步披露：AI 会话与非 AI 业务数据共用 SQLite，数据库备份副本仍可能保留。
- 新增静态契约测试，锁定 manifest 两个规则引用、AI 文件排除项和“不全局关闭备份/不排除混合数据库”的约束。
- 这只是降低模型/TRACE 进入系统备份的风险。最终 merged manifest 与 Android build 验收仍需当前 PR head 的 Android CI；AI 会话数据库备份问题保持 PARTIAL。

### 11.3 E：SQLite 清理范围回归

- PR #82：`work/ai-database-clear-boundary-test-2026-11-12`，当前 head `6089c4bcc73a00e749b7dfc413d15f87f42f5275`。
- 新增 SQLite FFI 测试：写入 assistant_conversations、assistant_messages、tcm_interview_tasks、legacy chat_history；同时写入 bookmarks、diagnosis_history、search_history、user_settings。
- 断言清理后 AI 表为空、非 AI 表保留，并关闭/重开同一数据库文件后复验。
- 当前 Flutter 全量回归仍 IN_PROGRESS；测试通过前不标记数据库清理边界 PASS。即使通过，也只证明数据库行级范围和重开持久性，不证明 Android 进程重启、文件取证不可恢复或其他数据域已清理。

### 11.4 当前并行 CI（本节记录时）

| PR | 当前 head | Flutter regression | Android arm64 | Branch validation |
|---|---|---|---|---|
| #78 | `7a03023a...` | SUCCESS | IN_PROGRESS | 最新完整 changed-test 检查 SUCCESS；另有 SKIPPED |
| #79 | `68fc10b2...` | IN_PROGRESS | SKIPPED（文档变更） | SUCCESS |
| #80 | `46ad1bb4...` | SUCCESS | IN_PROGRESS | SUCCESS |
| #81 | `f26455f0...` | SUCCESS（修订后） | IN_PROGRESS | SUCCESS |
| #82 | `6089c4bc...` | IN_PROGRESS | SKIPPED（Dart 测试切片） | SUCCESS |
| #83 | `f1f196ce...` | SKIPPED | SKIPPED | IN_PROGRESS |

- 当前 master `eaa83b44...` 的 Flutter regression、Android arm64 build/Native unit tests、Analyze and test 均已 SUCCESS；branch validation CANCELLED/SKIPPED 不计 PASS。
- 表内每个 PR 的 CI 都绑定具体 head；任何新 commit 都必须重新核对该 SHA 的 Actions。

### 11.5 下一项自动推进

1. #78/#80/#81 等待当前 head Android arm64；不以 Flutter 单项 SUCCESS 代替完整验收。
2. #82 等待完整 Flutter regression；若失败读取 SQLite FFI 日志修复。
3. #83 需要确保 Android manifest merge/build 真正执行；若 PR 工作流不触发 Android job，不能用静态契约测试代替，需通过可用 CI 入口补充 build 证据。
4. #81 全量 Flutter 已 SUCCESS，Android arm64 完成后进入小批量集成候选。
5. #79 审计文档 PR 本次继续追加了 D/E 证据，必须读取更新后的最新 head 和 CI。


## 12. 2026-11-12 当前主线合并台账（master b786f84）

### 12.1 已合并且有 CI 证据的切片

| PR | 合并提交 | 内容 | 状态 |
|---|---|---|---|
| #80 | `f59e66fa11c2b69c960f0dc6e4aa8d24dc28e647` | Native Activity teardown 串行化 | MERGED；Flutter/Android/Native tests PASS |
| #78 | `7562c637c97c961e1690d31be7e925e6403c55db` | 生产附件归属 | MERGED；Flutter/Android PASS |
| #81 | `2c1d363633b215e07135c827f282867e983c501c` | 精确方剂匹配与黄金快照更新 | MERGED；Flutter/Android PASS |
| #82 | `021eecf00ce98e5118b6b77f6974375b911784b5` | SQLite 清理范围、非 AI 数据保留、事务回滚测试 | MERGED；Flutter/Android PASS |
| #83 | `9fcc7b82e7e8a66b3f8b42d47caff4850af03eef` | 模型/TRACE 备份排除与 merged manifest 验证 | MERGED；Flutter/Android PASS，merged manifest step PASS |
| #84 | `b786f84df0452b9771e341c818e0d06a12451ef3` | Dart/Native trace_id bridge | MERGED；Flutter/Android/Native tests PASS |

当前 master：`b786f84df0452b9771e341c818e0d06a12451ef3`。该合并后的 master 全量 Flutter regression 与 Analyze and test 在本节记录时仍 IN_PROGRESS；完成前不把主线 CI 标为 PASS。

### 12.2 当前唯一代码 PR

- PR #85：`work/ai-headless-yunqi-executor-2026-11-12`。
- Base：master `b786f84...`；head：`21470fd5a14c3cee4b9ff4245f6c1cd59a3093c3`。
- 目标：复用既有 `YunQiEngine`，给 `yunqi` 增加 Headless + Page 双入口。
- 显式日期才自动执行；无日期继续打开页面确认。无效日期、越界日期、未知参数均拒绝执行。
- 测试覆盖 executor、router、原始日期参数校验、助手直接执行和消息 metadata 持久化。
- 当前 Flutter regression/branch validation IN_PROGRESS；尚未合并，不能将 Headless 数量计入主线。

### 12.3 A-G 主线状态

- A PARTIAL：Native 生命周期和生产附件归属已合并；真机多轮、媒体和进程重启证据 UNKNOWN。
- B PARTIAL / RELEASE BLOCKED：provenance 契约存在；自然语言 detector 与医学审核缺失。
- C PARTIAL：精确方剂检索与黄金快照已合并；候选身份、来源和原始位置的逐条人工/规则审查继续。
- D PARTIAL：24 项目录已逐项分类；PR #85 是第一个 Headless 候选，待完整 CI/合并。
- E PARTIAL：入口、附件、SQLite 范围测试、模型/TRACE 备份排除已合并；混合数据库备份、旧共享临时图片和外部副本未闭环。
- F PARTIAL：TRACE 生命周期和 Native bridge 已合并；per-turn UI 生成、SQLite trace_id、阶段事件尚未接入。
- G PARTIAL：本审计文档正在刷新；README/pubspec/CI 版本一致性仍待自动检查。

### 12.4 后续顺序

1. 完成 PR #85 当前 head 的 Flutter regression、Android arm64 和 branch validation；失败按具体日志修复，不绕过。
2. PR #85 合并后立即推进 F2：统一聊天每轮 trace context、Native traced API 调用、assistant message metadata 持久化和清理测试。
3. E 继续审查清理 coordinator 的各域结果、Native cache、TRACE 文件和 Android 重启行为；不排除混合 SQLite 数据库。
4. B 继续做生产入口调用图和 fail-closed 契约；正式 detector 仍需医学审核，不编造规则。
5. D 继续从纯计算、无敏感数据页面挑选第二项 Headless 候选；不批量迁移 22 个页面。
6. Find N2 真机验收仍由本地设备执行，未收到真实 TRACE 前保持 UNKNOWN。


## 13. 2026-11-12 当前主线与并行执行续接（基线：`5f7bf738ad5894e2de7fd5903d8d6002e3fe6502`）

> 本节覆盖第 12 节之后的实际合并和当前 PR 状态。CI 只按精确 head SHA 认定；旧 head 失败/取消不能覆盖新 head，运行中不能标 PASS。

### 13.1 主线基线与已集成切片

- PR #85 已 squash merge：`yunqi` 增加 Headless executor，保留 Page builder；合并后的代码提交为 `b786f84df0452b9771e341c818e0d06a12451ef3`。
- PR #79 已 squash merge：审计报告、执行台账、能力清单和 TRACE 契约刷新；当前 master 为 `5f7bf738ad5894e2de7fd5903d8d6002e3fe6502`。
- PR #85 的 Flutter regression run `43156803669` SUCCESS；Android arm64 build/native unit tests SUCCESS；Branch validation SKIPPED。此处按完整 Flutter + Android 证据集成，SKIPPED 不单独计 PASS。
- PR #79 文档切片已合并；其代码基线没有替代主线测试。合并后 master workflows：Flutter Quality Gate run `43161470395` IN_PROGRESS；Flutter tests run `43161470467` PENDING。不得把旧 SHA 的成功结果冒充当前 master 全量 CI。

### 13.2 当前代码 PR 与 CI

| PR | 目标 | 最新 head | 当前 CI | 处理 |
|---|---|---|---|---|
| #86 | D：每日黄历 `almanac` Headless + Page | `18ecc81a4ff6a18757386d39632b9a8567ae8b37` | changed-test Branch validation run `43162555492` SUCCESS；PR Flutter regression run `43162562989` PENDING；Android arm64 尚待对应 job 结论 | 前一 head 的日期正则双重转义、测试 const map 编译错误已在当前 head 修正；等待新 head 全量验收，不跳过失败测试 |
| #87 | F：统一助手 per-turn trace_id、Native traced API 与 SQLite metadata | `abef4bb9dc09ed6f2e690a06bdc76669067b7432` | changed-test Branch validation run `43162523644` SUCCESS；PR Flutter regression run `43162529437` IN_PROGRESS；Android arm64 尚待对应 job 结论 | 等待当前 head 分析、Flutter 全量回归和 Android arm64；不继承旧 head 结论 |

PR #86 当前 base 仍记录为 `4100f153...`，master 已推进到 `5f7bf738...`；GitHub 当前 mergeable=true，changed-test 验证已通过，合并前仍须等待最新 PR 全量回归与 Android arm64。PR #87 直接以 `5f7bf738...` 为 base，changed-test 验证已通过。

### 13.3 D：Headless 能力当前状态

- 主线 Headless = 1：`yunqi`；主线 Executed = 1；其 Page builder 保留。
- PR #86 为第二个候选：复用 `getDailyAlmanac`，不复制历法算法、不读取用户命盘；显式日期/相对日由设备本地日历解析，日期与未知字段 fail closed；结果包含结构化字段、`local-engine:almanac` source ID 和民俗免责声明。
- #86 未合并前，主线仍只有 1 个 Headless。其余 Page-only 工具不得计为已执行。

### 13.4 F：TRACE per-turn 当前状态

- PR #87 复用默认关闭的 `AiTraceRuntime.recorder`；关闭时不生成 ID、不传 traced 参数、不在 SQLite metadata 增加 trace_id。
- TRACE 开启时，普通文本、图片、语音调用已有 traced Native API；Native 响应由 `LocalAiService` 验证回传 ID。
- 同一 ID 写入 user/assistant message metadata；未新增表/列；记录 input、native_inference、model_output、persistence、final_render 阶段。
- 独立症状提取入口也已使用 traced API 并记录 Native 结果，但草稿不持久化 trace_id。
- PR #87 尚未通过当前 head CI；结构化问诊、澄清/工具分支、检索阶段细分和设备 TRACE 仍未闭环。

### 13.5 A-G 当前状态与后续自动推进

| ID | 当前状态 | 下一步，不等待用户逐项点名 |
|---|---|---|
| A Native 多轮与生命周期 | PARTIAL / 真机 UNKNOWN | 复核 Activity teardown 串行队列和任务终态；继续 Find N2 GPU/CPU、图片/语音、多轮、重启实机 TRACE，不能用 CI 替代 |
| B 红旗安全 | PARTIAL / RELEASE BLOCKED | 完成所有调用入口旁路矩阵与 fail-closed 集成设计；自然语言 detector 词表、阈值和处置文案必须有医学审核，未审核不自行编造或放行 |
| C 检索来源与黄金行为 | PARTIAL | 按 subject/object/sourceId/原始位置/来源逐条审查候选身份与谓词分布；保持黄金快照，不为增加数量改排序 |
| D Headless 工具 | PARTIAL | 先完成 #86；之后只挑一个无敏感数据、已有确定性函数的工具继续，不批量抽象 |
| E 数据清理与备份 | PARTIAL | 继续审查旧共享 temp 图片无法归属的边界、混合 SQLite 的 AI 行备份影响及清理后进程重启；不误删非 AI 数据、不全局禁用备份 |
| F TRACE | PARTIAL | 完成 #87；之后接入 structured diagnosis / clarification / tool dispatch / retrieval / result presentation，保持默认关闭和正文零记录 |
| G 治理 | PARTIAL | 本次更新 inventory/ledger/report；补 README/pubspec/CI 版本单一来源检查，所有状态绑定最新 SHA 与 CI |

### 13.6 本轮集成硬门槛

1. #86/#87 均按各自最新 head 重新核对；任何失败先定位并修复，不得跳过或只跑 changed tests 后声称全量通过。
2. 每个代码 PR 合并后刷新 master SHA，再对后续 PR 重新核对 base、mergeability、CI。
3. 仅代码 + 自动化测试 + 目标设备 TRACE 三者齐全才可将设备相关能力标为 IMPLEMENTED。
4. 医学审核、Find N2 真机、旧附件归属和混合数据库备份边界未完成前继续标记 PARTIAL / UNKNOWN / RELEASE BLOCKED。


---

## 14. 2026-11-12 #86/#87/#88 集成后执行快照（master `eefa56e9cf159c5533de1c35556f82aa4c873a4f`）

### 14.1 本轮集成记录

| PR | 合并提交 | 交付 | 当前证据 |
|---|---|---|---|
| #86 | `870362ae8ba92e25b195c62d9fc0be653d19600f` | `almanac` Headless + Page | head `18ecc81a...`；Flutter run `43162562989` SUCCESS；Android arm64/merged manifest/Native unit tests SUCCESS；Branch validation SKIPPED |
| #87 | `34c1fa11c61b83d75b0c01ac6272a39d0cbf4537` | per-turn TRACE ID、Native traced API、message metadata | head `abef4bb9...`；Flutter run `43162529437` SUCCESS；Android arm64/merged manifest/Native unit tests SUCCESS；Branch validation SKIPPED |
| #88 | `eefa56e9cf159c5533de1c35556f82aa4c873a4f` | 审计报告、能力清单、台账更新 | head `68e4e9cc...`；Flutter run `43162775931` SUCCESS；Android arm64/merged manifest/Native unit tests SUCCESS；Branch validation run `43162770440` SUCCESS（文档专属 workflow） |

### 14.2 当前主线 CI

- master：`eefa56e9cf159c5533de1c35556f82aa4c873a4f`
- Flutter tests：run `43164417582`，IN_PROGRESS（本次记录时）。
- Flutter Quality Gate：run `43164416766`，IN_PROGRESS（本次记录时）。
- 父 SHA `5f7bf738...` 的旧 SUCCESS 不代替当前 SHA 验收；新主线两个 workflow 结束后更新本节，不得把 IN_PROGRESS 提前改为 PASS。

### 14.3 A-G 状态与下一步

- A PARTIAL：Native teardown 串行化、原子轮次持久化已有 CI；Find N2 GPU/CPU 各 20 轮、图片/语音、进程重启/Activity recreation TRACE UNKNOWN。下一步补 Native teardown 状态矩阵与真实设备验收。
- B PARTIAL / RELEASE BLOCKED：结构化 provenance 契约存在；自然语言 detector、所有模型/工具入口前置 fail-closed 和医学审核缺失。下一步完成全入口旁路矩阵、无审核规则时不返回 CLEAR 的纯 Dart gate contract；不自造医学词表。
- C PARTIAL：精确方剂检索和黄金快照已合并；按候选 subject/object ID、类型、文本、谓词、sourceId、原始位置、来源逐条审查，不以候选数量增加作为目标。
- D PARTIAL：主线 Headless = 2 / Executed = 2（`yunqi`、`almanac`）；其余 22 项仍 Page-only，结构化问诊为独立内联流程。下一步逐项核实确定性函数后每次只抽取一个 adapter。
- E PARTIAL：清理入口、AI-owned 附件、SQLite 清理边界与回滚测试、模型/TRACE 备份排除已合并；混合 SQLite 中 AI 行仍可能被备份、旧共享图片无法可靠归属、Android 清理后进程重启不可恢复证据缺失。
- F PARTIAL：per-turn trace_id 覆盖普通文本/图片/语音统一助手及 user/assistant metadata；structured diagnosis、clarification/tool dispatch、retrieval、result validation/render、失败轮次和真机 TRACE 未闭环。
- G PARTIAL：治理文档已刷新；README/pubspec 自动版本一致性 guard 未实现。

### 14.4 当前工作会话内的执行顺序

1. B：只读核验并建立五模式/所有入口旁路矩阵，先实现 fail-closed 状态契约和测试；医学规则等待审核。
2. F：在不改 B 的 Native 共享文件前提下，推进 Dart per-turn trace context 至 structured diagnosis/clarification/tool dispatch/retrieval/result validation。
3. E：审计清理 coordinator 的数据库、附件、Native cache、TRACE 清理结果；验证进程重启边界，不删除无法归属的旧共享图片。
4. C：继续候选身份/关系/来源逐条审查；黄金快照保留，任何语义变化必须对照记录。
5. A：补 Activity teardown 可注入状态测试；真实设备 GPU/CPU/媒体/恢复 TRACE 单独验收。
6. D：盘点剩余 22 个 Page-only 工具的确定性函数，按行为基线挑选一个最小 adapter。
7. G：增加 README/pubspec 单一版本来源检查和审计证据一致性检查。

### 14.5 约束

- 本轮未运行 Find N2 真机；设备相关项目继续 UNKNOWN。
- B 医学审核缺失，保持 RELEASE BLOCKED；不得自行生成医学规则。
- E 混合数据库备份与旧共享临时文件归属仍有风险；不得全局禁用备份或误删非 AI 数据。
- F 的已合并 per-turn TRACE 不是全链路完成证明。


---

## 15. 2026-11-12 #92/#97/#99/#100/#101/#102 集成后执行快照

### 15.1 主线与集成证据

当前主线基线：`master @ 2d2df1393cc5e77e6a7a8ce71f4fb52f11bf603c`。

| PR | 状态 | 交付 | 当前 head CI 证据 |
|---|---|---|---|
| #92 | MERGED | 修复玄学模式普通文本绕过 traced Native API 的路径 | head `bf7cefae...`；run `43165079874`：Flutter SUCCESS、Android arm64/ABI/Native unit tests SUCCESS；Branch validation SKIPPED |
| #97 | MERGED，merge commit `776a1e7af2c19815cf9d5d772e0bb7bb6720bf1d` | Orchestrator route/dispatch、Headless 参数校验/执行/结果校验/持久化/展示 TRACE | run `43167373011`：Flutter SUCCESS、Android arm64/ABI/Native unit tests SUCCESS；Branch validation SKIPPED |
| #99 | MERGED | 原始图片/录音来源 fail-closed，提示文字不能冒充附件已检查 | run `43168152545`：Flutter SUCCESS、Android arm64/ABI/Native unit tests SUCCESS；Branch validation SKIPPED |
| #100 | MERGED，merge commit `f4188927df3b15d3edfc553d3b113cbdfd5a68c9` | README/pubspec 版本检查进入 Flutter/Android CI；Release tag 与 pubspec 版本一致性门禁 | run `43168612465`：Flutter SUCCESS、Android arm64/ABI/Native unit tests SUCCESS；Branch validation SKIPPED |
| #101 | MERGED，merge commit `2d2df1393cc5e77e6a7a8ce71f4fb52f11bf603c` | structured diagnosis 启动、选项回答、舌脉提交和消息 metadata per-turn TRACE | run `43169514825`：Flutter SUCCESS、Android arm64/ABI/Native unit tests SUCCESS；Branch validation SKIPPED |
| #102 | MERGED，merge commit `cbd6ffc4973a6734856880ac64143a9a1d3d7e2d` | 83 个检索候选 Markdown 内容核验记录 | 文档 PR；不把它计为代码 CI 验收 |

- 以上 PR 的 Branch validation 均为 SKIPPED；不得把 SKIPPED 记为 PASS。对应代码 PR 的 Flutter regression 与 Android arm64/Native tests 均 SUCCESS。
- PR #90 的旧文档分支因主线文档已更新而关闭；以本次在最新 master 上追加的台账/报告为准，未用旧基线覆盖新内容。
- squash merge 后没有取得 `master` 独立 workflow run 证据；当前主线合并后 CI 状态记为 **UNKNOWN**，不能用 PR head CI 代替。

### 15.2 F：TRACE 当前覆盖

- 已有检索阶段与上下文组装阶段事件（`retrieval`、`contextAssembly`），以及统一助手 Native inference/model output 事件。
- PR #97 增加 Orchestrator route/dispatch；Headless 执行路径记录 argument validation、business execution、result validation、persistence、final render。Page Tool 记录 `NOT_STARTED`，不冒充业务执行。
- PR #101 为结构化问诊启动、每次选项回答、舌脉输入、结构化澄清分别建立/继承 per-turn trace context；新增消息 metadata 关联 trace_id；业务执行与持久化失败分别记录。
- Headless `cancelled` 现在记录 FAILED + `BUSINESS_EXECUTION_CANCELLED`，不再误记 SUCCEEDED。
- TRACE 仍默认关闭；未将正文、prompt、模型回复、症状、附件路径写入 trace events。
- F 仍为 PARTIAL：`persistedState`/恢复链路、模型响应结构验证、失败轮次完整持久化关联、历史恢复后的 trace 关联，以及 Find N2 真机 TRACE 尚未形成完整证据。

### 15.3 A-G 当前状态

| ID | 状态 | 已完成证据 | 未闭环项 |
|---|---|---|---|
| A Native 多轮与生命周期 | PARTIAL / 设备 UNKNOWN | 既有 teardown/原子轮次保护与 Android arm64 CI | Find N2 GPU/CPU 多轮、图片/语音、Activity recreation、进程杀死/重启恢复的真实 TRACE |
| B 红旗安全 | PARTIAL / RELEASE BLOCKED | fail-closed gate contract；原始 image/audio 即使有 prompt text 也返回 `RAW_ATTACHMENT_NOT_ASSESSED`；必须先有独立 `attachmentTranscript` 来源 | 经医学审核的自然语言 detector/规则集；所有生产模型入口旁路矩阵和模型调用前 fail-closed 集成证据。不得自造词表、阈值或处置文案 |
| C 检索来源 | PARTIAL | 83/83 source asset 存在且已逐项读文件；标题/正文命中层次记录于 `docs/classic-retrieval-golden-review.md` | 83/83 仍为 `bookId/chapterIndex` 缺失、locator MISSING；需逐条建立经人工核验的经典原文/版本/卷页来源 manifest |
| D Headless | 当前主线 2 项 Headless / 2 项 Executed | `yunqi`、`almanac`；两项均复用既有确定性函数并保留 Page builder | 不以数量为目标；剩余 Page-only 工具逐项审计，未找到满足边界的确定性候选前不新增 adapter |
| E 数据清理与备份 | PARTIAL | AI 数据清理范围审计、混合数据库边界和 Android backup manifest CI 检查 | 混合 SQLite 中 AI 行备份边界、旧共享临时图片归属、外部导出副本、Find N2 清理后进程重启与不可恢复证据 |
| F TRACE | PARTIAL | 普通文本/图片/语音、检索/上下文、Orchestrator/Headless、结构化问诊 per-turn TRACE | persistedState/恢复/失败关联、模型结果验证、Find N2 真机 TRACE |
| G 版本治理 | IMPLEMENTED（版本一致性子目标） | README 当前仓库版本与 pubspec 一致性脚本；Flutter regression 和 Android CI 执行；Release tag `vX.Y.Z` 必须匹配 pubspec `X.Y.Z+N` | 需要主线独立 CI 证据；不将历史 changelog 版本强行改成开发版本 |

### 15.4 下一阶段只保留必要工作

1. **F**：先完成 persistedState/恢复和失败轮次 trace 关联，再补模型响应结构验证；不再扩展新工具平台。
2. **A/E**：设备验收集中在 OPPO Find N2，验证 GPU/CPU、媒体输入、Activity recreation、进程中断/恢复、AI 数据清理后重启；CI 不能替代真机。
3. **B**：继续只读审计所有生产模型调用入口；无医学审核 detector 时保持 RELEASE BLOCKED，不允许通过默认 CLEAR 绕过。
4. **C**：仅补书目/底本 locator manifest；不改排序、召回上限或引入 FTS5。
5. **D**：当前两项 Headless 保持稳定；不为数量目标新增 adapter。
6. **G**：版本源 guard 已落地；后续只维护，不另造版本系统。


---

## 16. 2026-11-12 PR #93-#96 / #104 集成后执行快照

### 16.1 当前主线与 CI

- master：`d2d1250807a55a4912f9bda4aa65964d068a5896`（PR #104 squash merge）。
- PR #104：`feat(ai): trace structured persisted state and presentation`，merge commit `d2d1250807a55a4912f9bda4aa65964d068a5896`。
- PR #104 head `b47f27cc5dbc0679136940fb43fe3a354dc99d43`，run `43171252541`：Flutter regression SUCCESS；Android arm64 APK/ABI、merged backup manifest、Native unit tests SUCCESS；Branch validation SKIPPED。
- master push Flutter run `43175683193`：Flutter regression SUCCESS；Android arm64 job在本次记录时仍 IN_PROGRESS（仅剩 job 收尾步骤）。
- master Flutter Quality Gate run `43175683140`：Analyze and test / Find N2 arm64 build 在本次记录时仍 IN_PROGRESS。master post-merge CI 尚未全部结束，不写整体 PASS。

### 16.2 补齐此前遗漏的 #93-#96 主线证据

| PR | 合并提交 | 已集成范围 | 自动验收 |
|---|---|---|---|
| #93 | `9f995a30b38ecf171295615f10d09b5074836ac6` | fail-closed RedFlagGate contract、detector interface、source types | run `43165576958` Flutter + Android SUCCESS；Branch validation `43165568953` SUCCESS |
| #94 | `ce0d5fa650872559dfe3b15e8cd524e2c6ca3162` | retrieval/contextAssembly/modelInput TRACE；修复玄学普通文本 traced API 旁路 | run `43165512584` Flutter + Android SUCCESS；Branch validation `43165481369` SUCCESS |
| #95 | `b4cd3a91a10426e9c825188dd5e344e3bb4c48b3` | E 数据清除范围审计刷新 | run `43165925272` Flutter + Android SUCCESS |
| #96 | `b47397922d9348f89cc7a5586b7ca1b0659a63f5` | C 检索黄金 artifact 与候选身份结构核验 | run `43166311719` Flutter + Android SUCCESS |

### 16.3 A-G 当前状态

| 工作流 | 状态 | 已落地事实 | 尚未闭环 |
|---|---|---|---|
| A 多轮与 Native 生命周期 | PARTIAL / 设备 UNKNOWN | Activity teardown 串行化、SQLite 原子轮次、Native bridge 有自动化证据 | Find N2 GPU/CPU 长轮次、图片/语音、Activity recreation、进程中断/重启 TRACE |
| B 红旗安全 | PARTIAL / RELEASE BLOCKED | #93 的 fail-closed gate 在 detector 缺失、异常、超时、assessment/source 不完整时返回 REVIEW_REQUIRED | gate 未接入所有生产入口；无经医学审核的自然语言 detector/词表/阈值/处置文案；不得默认 CLEAR |
| C 检索来源 | PARTIAL | #96 真实 CI artifact：4 个 query、120 条 top-40 hits、83 个 distinct sourceId；sourceId 与 asset 一致；context 2199 字符、6 个 source IDs（formula 1、herb 1、lecture 4） | 120 条 locator 均 MISSING；仍需逐条核验古籍底本/版本/卷页。不得把讲稿资产当作古籍原文 |
| D Headless | PARTIAL | 主线 Headless/Executed = 2：`yunqi`、`almanac` | 其余 Page-only 能力不计 Headless；没有新的确定性候选前不扩展 |
| E 数据清理与备份 | PARTIAL | AI 清理 coordinator、AI-owned attachments、Native runtime cache、TRACE 文件、设置 UI、SQLite AI 四表事务及 Android 模型/TRACE 备份排除已有代码/CI 证据 | 混合 SQLite 中 AI 行仍可能备份；旧共享图片/外部导出副本归属未知；Find N2 清理后强制停止/重启不可恢复验收缺失 |
| F TRACE | PARTIAL | #94 retrieval/contextAssembly/modelInput；#97 route/dispatch/Headless stages；#101 structured per-turn；#104 structured persistedState/presentation。TRACE 默认关闭，正文不入事件 | 失败轮次与消息持久化关联、失败/恢复终态关联、完整模型结果验证审计和 Find N2 TRACE 仍未闭环 |
| G 版本/证据治理 | PARTIAL（版本源子目标已完成） | README/pubspec 版本一致性 guard、Flutter/Android CI 检查、Release tag 校验已合并 | 当前 master 的 post-merge CI 收尾；本轮文档证据同步 |

### 16.4 F 的当前代码边界

- #104 将结构化问诊任务快照/诊断历史写入阶段记录为 `persistedState`，消息行保存仍单独记录 `persistence`，界面追加/滚动后记录 `presentation`。
- #104 没有改变辨证规则、问诊结果、SQLite schema 或用户流程。
- 历史 `restoreConversation` 明确不是新的用户轮次；按 `docs/ai-trace-contract.md` 第 2.3 节恢复时保留原消息 metadata，不生成新 trace_id。违反该约束的尝试 PR #105 已关闭，未合并。
- 下一项 F 只处理真实用户轮次的失败状态与持久化关联；不得自动重放 Native 状态 UNKNOWN 的请求，不得把历史恢复伪装成新轮次。

### 16.5 下一批执行顺序

1. **F：失败轮次关联**：先锁定失败用户消息是否进入历史、`replayable` 语义和 UNKNOWN/FAILED 的持久化表示；只复用现有 metadata，不自动重放，不记录正文到 TRACE。
2. **B：生产入口门禁**：先完成所有调用入口注入顺序测试；detector 未经医学审核前保持 REVIEW_REQUIRED/RELEASE BLOCKED，不启用自造规则，也不静默阻断全部模式。
3. **C：来源 manifest**：仅补可由原始底本证据确认的书目/卷页定位；证据不足继续 MISSING，不改召回和排序。
4. **A/E：Find N2 设备验收**：GPU/CPU、媒体、多轮、Activity/进程恢复、清理后重启；CI 不能替代设备 TRACE。
5. **D/G**：Headless 维持 2 项；版本 guard 只维护，不另造系统。

### 16.6 本轮 PR 队列

- PR #104：MERGED。
- PR #105：CLOSED / NOT MERGED。原因：为 `restoreConversation` 新建 trace_id 违反 `ai-trace-contract.md` 第 2.3 节；该路径是历史上下文恢复，不是用户轮次。
- PR #98：仍是基于旧 master 的文档分支，behind 当前主线；本轮后续文档刷新应从最新 master 重建，不合并旧基线。
- 本轮不创建定时任务或会话外周期性监控。


---

## 17. 2026-11-12 PR #106/#107 集成后执行台账

### 17.1 主线基线与 CI

- 当前 master：5a9d2c7fccd4b291982d39699fe929eaa968a6fe。
- PR #106：merge commit fb315306bf76dd1a3545b50758e92214e888cac0（台账刷新）。
- PR #107：merge commit 5a9d2c7fccd4b291982d39699fe929eaa968a6fe。
- PR #107 head：db6309d29e847fe9c4bad3c53921d240f681fcdd；run 43187508718：Flutter regression SUCCESS；Android arm64 APK/ABI、merged backup manifest、Native unit tests SUCCESS；Branch validation SKIPPED。
- master push runs：Flutter Quality Gate 43195424227、Flutter tests 43195424259；本次记录时均 IN_PROGRESS。必须等待这两个 run 结束，不能用 PR head SUCCESS 代替。

### 17.2 本轮 F 工作完成项

PR #107 修复失败轮次阶段误归因：
1. 成功 Native inference 与 resultValidation 分开记录。
2. EMPTY_REPLY 记录 Native 已完成、resultValidation FAILED；trace ID mismatch 保持 UNKNOWN。
3. Native 失败时 persistence 记录 NOT_STARTED 和 conversationId；不将未持久化的输入写入历史。
4. persistence 已开始但状态不确定时记录 UNKNOWN；明确返回失败记录 FAILED。
5. 症状整理路径分别记录 Native inference 与 resultValidation 状态。
6. 手动重试仍生成独立 trace_id；不自动重放 UNKNOWN 请求。
7. 未改 SQLite schema、用户流程或历史 restore 语义。

### 17.3 A-G 最新状态

| ID | 状态 | 当前结论 / 未闭环 |
|---|---|---|
| A | PARTIAL / 设备 UNKNOWN | Find N2 GPU/CPU、多轮、媒体、Activity recreation、进程重启真实 TRACE 缺失 |
| B | PARTIAL / RELEASE BLOCKED | Gate contract/test 已有；无自然语言 detector、医学审核规则集、生产入口调用和 Native 纵深门禁 |
| C | PARTIAL | 83/83 lecture assets 存在可读，但 83/83 bibliographic locator MISSING；12 条 combinedPatterns 来源记录与代码中的 12 个 conditionKey 精确一一对应、无重复；其中 7 online text cross-checked、3 conditions cross-checked、2 MISSING；纸本版次/卷页/影像 12/12 缺失 |
| D | 2 Headless / 2 Executed | yunqi、almanac；不为数量扩展 |
| E | PARTIAL | 混合 SQLite AI 行备份、旧共享图片归属、外部副本、清理后真机重启不可恢复证据缺失 |
| F | PARTIAL | #107 已补失败轮次 Native/resultValidation/persistence 状态；结构化问诊、工具、恢复全链路及设备 TRACE 仍缺 |
| G | 版本源子目标 IMPLEMENTED | 当前 master 的独立 post-merge workflows 尚未结束 |

### 17.4 下一批仅保留以下必要工作

1. **B：安全入口**：完成 Flutter/Native 入口调用顺序矩阵和可注入 gate seam 测试；不创建未经医学审核的 detector，不默认 CLEAR，也不擅自全局阻断现有产品能力。医学审核与设备验收未完成前继续 RELEASE BLOCKED。
2. **C：来源核验**：对 83 个 sourceId 保留 ASSET_EXISTS 与 BIBLIOGRAPHIC_LOCATOR_MISSING 的区分；为 12 条规则逐条核验可取得的底本/版本/卷页/影像；证据不足保持 MISSING。检索行为冻结，不改 query/排序/top-40/去重。
3. **A/E：设备和数据边界**：Find N2 真机验证 GPU/CPU 多轮、图片/语音、Activity/进程恢复、清理后强停重启；同时核实混合 SQLite 备份和旧共享附件归属，不误删、不全局关闭备份。
4. **F：TRACE**：后续只补真实用户轮次缺失节点；历史 restore 不生成新 trace_id；不扩展通用 Agent/工作流平台。
5. **D/G**：保持当前能力和版本 guard，不新增无证据 adapter 或第二套版本系统。

### 17.5 执行约束

- 每次代码 PR 以最新 master 为基线，先核对 compare/mergeability，再按最新 head 检查 Flutter 全量回归与 Android arm64/Native CI。
- master 合并后独立 workflow 未完成前，状态为 IN_PROGRESS/UNKNOWN，不写 PASS。
- CI、模拟设备、静态代码不能替代 Find N2 真机 TRACE。
- 医学审核、真机硬件、纸本底本/原始影像属于外部证据依赖；不能由代码或模型自我生成。
- 不创建定时任务；本轮只在实际执行时检查 CI。

---

## 18. 2026-11-12 PR #109 红旗门禁调用顺序契约集成

### 18.1 主线与自动验收

- 基线：PR #109 以 master `cf83cf03478ea4fede960d16b903630a466d1253` 为 base。
- PR #109：`feat(ai): add red-flag gate operation sequencing seam`，已 squash merge。
- 合并提交：`00258671cf87188ac7ef82f5121c6f5bea48ef7e`。
- PR head：`591d9b9c25d2c62d41e8a0b3b1ffb91180650f50`。
- Flutter 全量回归与 Android arm64 APK/ABI、merged backup manifest、Native unit tests：run `43200924284`，必要 job 均 SUCCESS。
- 独立 branch validation（静态分析 + changed tests）：run `43200883925`，SUCCESS。
- PR run 内 Branch validation job 为 SKIPPED；该 job 不计 PASS。独立 branch validation run 已成功。
- 合并提交的独立 push workflow run 尚未取得可核验证据；post-merge CI 状态保持 UNKNOWN，不以 PR head CI 替代。

### 18.2 本次代码交付与边界

- `lib/services/red_flag_gate.dart` 新增泛型 `RedFlagGateRun<T>`，显式区分 blocked/executed，并提供 `RedFlagGateExecution.runBefore`。
- `test/red_flag_gate_test.dart` 覆盖 gate 先于副作用、detector 缺失时不执行副作用、原始图片附件不能绕过评估。
- 本次未增加医学词表、阈值、detector 或急救文案；未接入任何 Flutter/Native 生产入口；未改变现有用户流程。
- 该 PR 只证明可复用的调用顺序契约，不证明真实入口已受保护，不证明自然语言红旗识别准确性。

### 18.3 B 工作流当前状态

- Gate sequencing contract：CODE + TEST + PR CI 已通过。
- 自然语言 detector 与医学审核：MISSING。
- Flutter 生产入口（普通发送、结构化问诊、工具分发、附件、症状整理）：未接入，MISSING。
- Native MethodChannel 纵深入口：未接入，MISSING。
- Find N2 真机入口 TRACE：UNKNOWN。
- B 继续 PARTIAL / RELEASE BLOCKED。

### 18.4 下一步与明确阻塞

1. B2 继续核对并设计统一可注入 seam，覆盖 `_send`、结构化问诊选项、工具分发、文本/图片/语音、症状整理和 Native MethodChannel；测试必须断言门禁严格早于 route/tool/model side effect。
2. 不允许把可选 Gate 缺省为空后继续执行作为“已接入”；这会形成安全旁路。
3. 当前 Gate 在 detector 缺失时返回 REVIEW_REQUIRED。若直接接入所有生产入口，将阻断现有 AI 流程；在没有医学审核 detector 和明确产品影响决策前，不得擅自全局启用，也不得默认 CLEAR。
4. 因此 B2 的生产行为接入暂 BLOCKED；可继续做不改变产品行为的调用链审计、测试 seam 设计和独立工作，但发布状态维持 RELEASE BLOCKED。
5. A/E 真机验收仍依赖 Find N2；C 的普通学习来源回链已有证据，只有指定原文/诊断规则来源需要继续核验；D/G 不扩展。旧的红旗入口审计分支和策略测试分支分别落后当前 master 56 commits，禁止直接合并；如复用内容，必须在最新 master 上重新审查和移植。



---

## 19. 2026-11-12 PR #113/#114/#115 集成后执行快照

### 19.1 当前主线与代码集成

- 当前主线：`master @ bfb518ef68bfc674d1af9699e410f4729dbbc3bc`。
- PR #113：`test(ai): cover rejected Headless result TRACE terminal states`，merge commit `1b13dea7d1b239089d7d14e2810febf9a6f343bf`。
- PR #114：`fix(ai): trace Page Tool result continuation`，merge commit `bb7d2897105c0a52577924ea3d35ccee8ea735cf`。
- PR #115：`fix(ai): close send and symptom TRACE final states`，merge commit `bfb518ef68bfc674d1af9699e410f4729dbbc3bc`。
- 三项均以当时最新 master 为 base，按独立分支、小批量集成；没有改写 `ai-capability-audit.md` 的约束条文。

### 19.2 PR 与 CI 证据

| PR | 独立分支验证（push） | PR 全量验收 | 结果 |
|---|---|---|---|
| #113 | run `43217158541` SUCCESS | run `43214895957`：Flutter regression、Android arm64 APK/ABI、merged backup manifest、Native unit tests SUCCESS | MERGED |
| #114 | run `43217978870` SUCCESS | run `43217988520`：Flutter regression、Android arm64 APK/ABI、merged backup manifest、Native unit tests SUCCESS | MERGED |
| #115 | run `43219357882` SUCCESS | run `43219648145`：Flutter regression、Android arm64 APK/ABI、merged backup manifest、Native unit tests SUCCESS | MERGED |

说明：上述 PR workflow 中 Branch validation job 为 `SKIPPED`，不计作分支验证通过；表中的独立 push run 才是静态分析与 changed-tests 的分支验证证据。

当前最新主线 `bfb518e` 的独立 post-merge workflow：
- Flutter Quality Gate：run `43221099813`，本次台账更新时 `IN_PROGRESS`。
- Flutter tests：run `43221099907`，本次台账更新时 `PENDING`。
- 必须以这两个 run 对应 `bfb518e` 的终态更新主线 CI；不得用 PR head CI 替代 post-merge CI。若后续有新 master commit，改查新 SHA 的两条 workflow。

### 19.3 F：本轮 TRACE 断点修复

1. **PR #113 — Headless 结果契约负向路径**
   - 通过注入 toolId 不匹配的 typed result，直接执行 `RESULT_CONTRACT_INVALID` 分支。
   - 断言 `resultValidation=FAILED`、`persistence=NOT_STARTED`、`finalRender=SUCCEEDED`，并确认无错误结果写入会话。
   - 本项补的是失败分支证据，不以既有成功路径测试代替。

2. **PR #114 — Page Tool 延续同一用户轮次**
   - Page Tool 请求按钮回调携带原请求 `trace_id`；页面返回的结构化结果、结果消息 metadata 继续使用同一 ID。
   - 记录页面执行、业务执行、结果契约验证、SQLite persistence、persisted state 与 final render。
   - 历史恢复时仅复用消息中已有的 `trace_id`；旧消息没有 ID 时保持 TRACE disabled，不为历史恢复伪造新用户轮次。
   - 区分 SQLite 消息持久化与 Native `restoreConversation` 上下文重建；上下文恢复成功不能冒充 SQLite 已持久化。

3. **PR #115 — 普通发送与症状整理终态**
   - 症状整理的空结果、用户取消、确认成功、Native 异常、输出格式错误及页面卸载路径均记录 `finalRender` 终态。
   - 普通发送的模型未就绪提前退出、页面卸载、Native 平台异常和通用异常路径补齐最终展示状态；不改变模型路由、对话写入或业务结果。
   - 自动回归覆盖症状整理空结果与确认成功、Native 发送异常的最终错误展示；模型未就绪按钮在当前 UI 会禁用，保留 race-safe 代码门禁，不伪造不可达的按钮交互测试。

**F 当前结论：** 本轮已补齐上述可复现的 Headless 结果拒绝、Page Tool 结果延续、普通发送/症状整理终态断点，并有 CODE + TEST + PR CI 证据。但 F 仍为 `PARTIAL`：Find N2 真机 TRACE、GPU/CPU 多轮、媒体输入、Activity/进程恢复以及完整场景集的逐场景 trace 仍未取得；不能因为自动化通过就标记 `IMPLEMENTED`。

### 19.4 A-G 当前状态

| ID | 当前状态 | 已有证据 | 未闭环项 |
|---|---|---|---|
| A Native 多轮与生命周期 | PARTIAL / 设备 UNKNOWN | teardown、轮次状态、历史恢复与 Native bridge 有自动化回归；当前 master Flutter/Android CI 持续验收 | Find N2 GPU/CPU 多轮、图片/语音、Activity recreation、进程杀死/重启后 transcript 一致性真实 TRACE |
| B 红旗安全 | PARTIAL / RELEASE BLOCKED | `RedFlagGate` fail-closed contract、gate-before-operation sequencing contract 与 raw attachment 边界已测试 | 经医学背景人员审核的自然语言 detector/规则集；Flutter/Native 所有生产入口强制调用；真实入口顺序 TRACE。不得默认 CLEAR |
| C 检索来源 | PARTIAL / NOT VERIFIED | 83/83 本地讲稿资产存在且已逐项读取；sourceId 与 asset 一致；12 条 combinedPatterns 来源行与 conditionKey 对应 | 83/83 bibliographic locator 仍 MISSING；12 条规则的纸本底本/版次/卷页/影像仍缺；讲稿不得冒充古籍原文 |
| D Headless Capability | 2 项 Headless / 2 项 Executed | `yunqi`、`almanac` 复用确定性业务函数 | 保持现状；没有可验证的新确定性业务函数与行为基线前不增加 adapter |
| E 数据保护 | PARTIAL | AI 数据清除 coordinator、AI-owned attachments、Native runtime cache、TRACE 文件、SQLite AI 表边界和 Android 模型/TRACE backup manifest 有代码/测试证据 | 混合 SQLite AI 行备份、旧共享图片归属、用户外部导出/备份副本及 Find N2 清理后强停/重启不可恢复实测 |
| F TRACE | PARTIAL | #113 Headless 负向结果终态；#114 Page Tool 结果延续；#115 普通发送与症状整理 finalRender 终态；既有检索/上下文、Orchestrator、结构化问诊 per-turn TRACE | Find N2 场景集全链路 TRACE、多轮/恢复/媒体真实设备证据；任何未执行场景保持 UNKNOWN |
| G 版本/证据治理 | 版本源子目标 IMPLEMENTED | README/pubspec 版本一致性 guard、Flutter/Android CI、Release tag 校验已合并 | 当前 `bfb518e` 的独立 post-merge Flutter tests 与 Quality Gate 尚在执行，按 19.2 记录终态 |

### 19.5 下一阶段：只推进剩余硬门槛

1. **先收尾当前主线 CI**：等待 `bfb518e` 的 run `43221099813` 与 `43221099907` 结束；如失败，只修复失败 job 实际指向的问题，不扩大范围。
2. **A/E 真机验收**：按 `docs/local-ai-e4b.md` 和数据清除验收约束，在 OPPO Find N2（PGU110，16 GB）执行内外屏、GPU/CPU、连续多轮、图片/语音、Activity/进程恢复、AI 数据清除后强停/重启复查；没有设备记录、模型/backend 版本和 trace_id 的场景标 UNKNOWN。
3. **B 医学审核阻塞**：继续保持 RELEASE BLOCKED。需要医学审核 detector/规则集和产品对 REVIEW_REQUIRED 影响的明确决策；完成前不接入会默认阻断现有全部 AI 流程的生产 gate，也不允许 optional gate 缺失时跳过。
4. **C 原始来源核验**：仅接受可回链到真实底本、版次、卷页或原始影像的证据；证据缺失继续 MISSING，不调整 query 派生、top-40、排序、去重或引入 FTS5。
5. **D/G 不扩展**：Headless 保持 2 项；版本 guard 仅维护，不另建系统。

### 19.6 执行边界

- CI、静态代码和模拟环境不能替代 Find N2 真机 TRACE。
- 医学审核、原始纸本/影像、物理设备和外部备份副本属于外部证据依赖；不得由代码或模型自我生成。
- 不把本轮 F 的局部断点修复夸大成 P0–P5 全部关闭；整体仍受 A/B/C/E/F 的真机或外部证据门槛约束。
- 本轮没有增加 Agent/DAG、数据库表、模型/API、检索引擎或新的 Headless adapter。


---

## 20. 2026-11-12 PR #117 结构化问诊批量原子持久化集成

### 20.1 主线与 CI 证据

- 主线基线：`master @ 872a715a3817a57c8b4dd708a33f6b3a13c428c0`。
- PR #117：`fix(ai): persist structured interview transcript atomically`；merge commit `872a715a3817a57c8b4dd708a33f6b3a13c428c0`。
- 独立分支 push run `43237866155`：静态分析与 changed tests SUCCESS。
- PR run `43238225000`：Flutter regression SUCCESS；Android arm64 APK/ABI、merged backup manifest、Native unit tests 及证据上传 SUCCESS。PR workflow 的 Branch validation job 为 SKIPPED，不单独计为 PASS。
- 合并后的主线独立 workflow：Flutter tests run `43239874217`、Flutter Quality Gate run `43239874208`。本节初次更新时两者均为 IN_PROGRESS；必须等待这两个 run 对应 `872a715` 的终态，不用 PR head CI 代替 post-merge CI。

### 20.2 本次代码交付与证据

1. `AssistantMessageDraft` 定义有序消息草稿；`AssistantConversationStore.saveAssistantMessagesAtomically()` 作为现有接口的批量持久化边界。
2. `DatabaseHelper.saveAssistantMessagesAtomically()` 在一个 SQLite transaction 中完成全部 `assistant_messages` 插入以及 `assistant_conversations` 的 title/preview/updated_at 更新；后续任意一条插入或元数据更新失败，整批回滚。
3. 既有 `saveAssistantTurn()` 改为调用批量事务，保持原有 user/assistant 双消息原子写入语义；没有 schema migration、没有新表。
4. 结构化问诊 `_appendTcmInterviewMessages()` 将本次新增 transcript 一次提交；批次失败时不留下前几条消息的半轮历史，并向用户显示历史记录可能不完整的明确提示。
5. 任务快照与 transcript 消息持久化分别处理、分别记录：批量消息保存失败不伪装为消息已持久化；若任务快照本身成功，`persistedState=SUCCEEDED` 可以与 `persistence=FAILED` 同时存在。

**测试证据：**
- `test/assistant_history_persistence_test.dart`：批量成功路径验证消息顺序、metadata trace_id、conversation title 和最终 preview；SQLite trigger 在后续消息插入时注入失败，断言前序消息与 conversation metadata 全部回滚。
- `test/local_ai_interview_screen_test.dart`：注入消息批次失败，断言没有半轮消息、问诊 task snapshot 独立保存、UI 有可见警告，TRACE 为 `persistence=FAILED`、`persistedState=SUCCEEDED`、`finalRender=SUCCEEDED`。
- PR #117 全量 Flutter regression 和 Android arm64/Native CI 均 SUCCESS；合并后的主线 post-merge CI 仍以 20.1 的 run 终态为准。
- 本次没有修改 DiagnosticEngine、DiagnosticRules、方剂规则、问诊提示词、检索排序、红旗策略、Native 模型行为或数据库 schema。

### 20.3 A-G 当前状态

| 工作流 | 当前状态 | 已新增证据 | 未关闭项 |
|---|---|---|---|
| A 多轮与持久化 | PARTIAL | 结构化问诊 transcript 批次原子写入；assistant user/assistant turn 复用事务；SQLite trigger 回滚测试；PR/Android CI 通过 | Find N2 GPU/CPU 多轮、媒体、Activity recreation、进程终止/恢复后的真实 TRACE；不能用 SQLite FFI 或 CI 替代真机 |
| B 红旗安全 | PARTIAL / RELEASE BLOCKED | `RedFlagGate`/`RedFlagPreflight` 的纯策略与 fail-closed contract 存在；PR #109 的 `runBefore` 只证明通用 operation 顺序 | 自然语言 detector、医学审核规则/阈值/文案、实际 Flutter/Native 生产入口覆盖均 MISSING |
| C 检索来源 | PARTIAL / NOT VERIFIED | 83 个本地资产可存在性回链；12 条规则来源 manifest 有状态分类 | 83/83 bibliographic locator 仍 MISSING；纸本版本、卷页和原始影像未核验；不得改 query、top-40、排序、去重 |
| D Headless | 2 Headless / 2 Executed | `yunqi`、`almanac` | 保持 2 项；无独立行为基线前不新增 adapter |
| E 数据保护 | PARTIAL | AI 数据清理和 Android backup manifest 有自动化证据 | 混合 SQLite AI 行备份边界、旧共享附件归属、外部副本、Find N2 清理后强停/重启不可恢复实测 |
| F TRACE | PARTIAL | #113 Headless reject、#114 Page Tool continuation、#115 send/symptom finalRender、#117 structured transcript persistence failure 状态区分 | Find N2 完整场景集、多轮/媒体/Activity/进程恢复真实 TRACE 仍缺 |
| G 版本治理 | VERSION GUARD IMPLEMENTED | README/pubspec/Flutter/Android/Release tag 一致性 guard；#117 主线正在运行新的 post-merge CI | 以 `872a715` 的 run `43239874217` 与 `43239874208` 终态更新 |

### 20.4 B2 全入口静态复核（基线 `872a715`）

这部分是源码调用图复核，不代表红旗门禁已接入：

| 输入/执行入口 | 当前源码定位 | 当前执行顺序 | RedFlagGate/Preflight 生产调用 |
|---|---|---|---|
| `initialPrompt` | `LocalAiInterviewScreen.initState()` 约 286 行 | 只预填输入框；用户提交后进入 `_send()` | 无；它不是自动模型调用入口 |
| 普通文本/五模式 | `_send()` 约 3079 行 | 活动结构化问诊分支 → `AssistantConversationOrchestrator.resolve()` 约 3202 行 → 澄清/工具/模型 | 无 |
| 结构化问诊选项 | `_handleTcmInterviewOption()` 约 1571 行；`_send()` 的活动任务分支直接调用 | `controller.answerOption()` → `_appendTcmInterviewMessages()` → transcript/task-state persistence | 无 |
| 结构化问诊启动 | `_requestTool()` 约 2135 行 → `_startInlineTcmInterview()` 约 1130 行 | 进入既有确定性问诊 controller | 无 |
| Headless 工具 | `_executeHeadlessTool()` 约 1977 行 | 业务 executor → typed result → 结果校验/持久化/展示 | 无 |
| Page Tool | `_requestTool()` → `_openTool()` 约 2382 行 | 用户点击后打开既有 Widget 页面 | 无 |
| 图片/语音 | `_send()` 约 3317/3327 行；`LocalAiService` `_sendAttachment()` 约 154 行 | Dart MethodChannel → Native `sendImage`/`sendAudio` handler（`MainActivity.kt` 约 105/122 行）→ `sendLocalImage`/`sendLocalAudio`（约 677/704 行） | 无 |
| 症状整理 | `_extractSymptoms()` 约 3622 行；`LocalAiService._extractSymptoms()` 约 218 行 | MethodChannel `extractSymptoms` → Native handler 约 94 行 → `extractSymptoms()` 约 729 行 | 无 |
| 文本模型调用 | `_sendTextWithKnowledgeContext()` 约 900 行；`LocalAiService._sendTextMessage()` 约 55 行、`_sendMessageWithContext()` 约 94 行 | Orchestrator/检索完成后 MethodChannel `sendMessage` → Native handler 约 139 行 → `sendLocalMessage()` 约 487 行 | 无 |
| 历史恢复 | `_restoreVisibleConversationToModel()` 约 2247 行；`LocalAiService.restoreConversation()` 约 270 行 | 历史 transcript 回放到 Native Conversation；不是新用户轮次 | 无；历史来源/主体/时间必须保持 provenance，不能重标为当前本人症状 |

静态复核同时确认：
- `local_ai_interview_screen.dart`、`local_ai_service.dart`、`MainActivity.kt` 均没有 `RedFlagGate`、`RedFlagPreflight` 或 `RedFlagDetector` 生产引用。
- `RedFlagGate.runBefore()` 目前只定义通用 fail-closed operation seam；它不证明上述生产入口已经经过 gate。
- Native MethodChannel 是独立模型调用边界；仅在 Flutter 页面层做检查不足以覆盖 Native 直接入口。
- 原始 image/audio attachment 不能用 prompt 文本冒充已评估；`restoreConversation` 是历史上下文恢复，不应当作新的当前症状输入。
- 不得在 detector 未配置时把 `REVIEW_REQUIRED` 改成 `CLEAR`，也不得通过可选 gate 缺失静默跳过。医学审核及产品对 REVIEW_REQUIRED 影响的决策完成前，不接入会无差别阻断现有全部模式的生产 Gate。

### 20.5 下一阶段执行顺序

1. **收尾 `872a715` 主线 CI**：等待 Flutter tests `43239874217` 与 Flutter Quality Gate `43239874208`；如失败，只定位失败 job，不扩展范围。
2. **B2**：基于 20.4 的实际调用图继续完成可注入入口顺序 seam 的设计与测试；不能用可选/null gate 形成旁路，也不能在无医学审核时伪造 detector。生产行为接入继续 BLOCKED，直到医学审核与产品影响决策有记录。
3. **A/E**：Find N2 实机验证 GPU/CPU、连续多轮、图片/语音、Activity/进程恢复，以及 AI 数据清除后强停/重启不可恢复。没有真实设备、模型/backend、App SHA 和 trace_id 的场景维持 UNKNOWN。
4. **C**：只接受可回链到真实底本、版本、卷页或原始影像的书目证据；没有证据继续 MISSING。
5. **D/G**：保持两项 Headless 和当前版本 guard，不增加无证据支持的 adapter 或新的版本治理。

### 20.6 执行边界

- PR #117 提升了结构化问诊消息持久化的一致性，不代表 Find N2 多轮/进程恢复已验收。
- PR/主线 Android arm64 APK 是 ABI/build 证据，不是 OPPO Find N2 实机运行证据。
- B 的 Gate policy tests 不等于医学 detector 准确性或生产入口覆盖。
- 本轮没有引入新的 Agent/DAG、数据库表、模型/API、检索引擎或医疗规则。


---

## 21. 2026-11-13 PR #117/#119/#120 集成后执行快照

### 21.1 当前主线与代码集成

- 当前主线：master @ 849ec817f6e11f154ea662316b32b2fbfa230ffc。
- PR #117：结构化问诊 transcript 原子批量持久化，merge 872a715a3817a57c8b4dd708a33f6b3a13c428c0。
- PR #118：执行台账更新和 B2 全入口静态调用图，merge 2ddbd43b14f4c90d3a328eb53108e2d90d894d03。
- PR #119：transcript 与 task snapshot TRACE 分离，merge 5d73161b49fd3f38ffada31c0da1b06e7d24bec0。
- PR #120：Native Activity release failure fail-closed，merge 849ec817f6e11f154ea662316b32b2fbfa230ffc。
- 四个 PR 均使用独立分支、小范围集成和自动验收；没有直接推送 master，没有修改 ai-capability-audit.md 约束文件。

### 21.2 PR #120 关闭的确定性故障

旧 Activity 销毁时，releaseLocalModel() 若在 Conversation/Engine close 时失败，异常虽被 lifecycle 捕获，但 MainActivity 未提供 release error handler，也没有进程级健康状态。新 Activity 随后仍可能在同一单线程 executor 中创建另一套 Engine，而旧 Native 资源是否释放已经 UNKNOWN。

本次最小修复：
1. 新增 LocalAiProcessHealth，首次 Native release failure 会将当前进程标记为不可用。
2. LocalAiProcessExecutor 持有进程级共享 health；每个 Activity 的 lifecycle 都使用同一状态。
3. LocalAiActivityTaskLifecycle.submit() 在入队前和任务真正出队执行前各检查一次 health，覆盖新 Activity 已排队、旧 Activity release 随后失败的竞态。
4. 后续模型操作/模型导入返回 LOCAL_AI_RUNTIME_RELEASE_FAILED；teardown error 写入 Native log。
5. 用户被明确提示：在系统设置中强行停止 App 进程，再重新打开。当前进程不会通过重新创建 Activity 自动清除 unavailable 状态。
6. 正常释放路径保持单线程串行顺序和 exactly-once release；没有更改 GPU/CPU fallback、推理参数、模型文件、history policy 或数据库 schema。

新增 Kotlin 回归 LocalAiActivityTaskLifecycleTest.releaseFailureBlocksWorkQueuedByARecreatedActivity 使用 latch 固定竞态：阻塞旧 Activity release，确认新 Activity task 已入队后再触发 release failure；断言 queued task 未执行、收到 unavailable 回调、后续提交立即被拒绝。既有正常 teardown 顺序和 exactly-once 测试继续通过。

### 21.3 PR #120 CI 证据

最新 PR head：9ed99aa66f2047b985682ff4df9dd425647600b5。

- Flutter regression run 43342006102 / job 131612308210：SUCCESS。
- Android arm64 CI job 131614130546：SUCCESS。
- arm64 Debug APK build、merged backup manifest、ABI/SHA-256：SUCCESS。
- Android Native unit tests、XML 报告校验、APK/测试报告上传：SUCCESS。
- Branch validation job：SKIPPED，不单独计为 PASS。
- PR #120 已合并，merge commit 849ec817f6e11f154ea662316b32b2fbfa230ffc。

早期 head 43ebdb5931111ae75631a4a2942514f65e32371f 曾因 Kotlin constructor 参数顺序与既有 trailing-lambda 调用不兼容而在 compileDebugUnitTestKotlin 失败。已将可选 processHealth 参数放在 release lambda 之前，最终 head 9ed99aa 的完整 Flutter/Android 验收成功。早期失败 head 不作为最新验收结果。

合并后的主线 post-merge CI：
- Flutter tests：run 43343151516，head 849ec817f6e11f154ea662316b32b2fbfa230ffc。
- Flutter Quality Gate：run 43343151619，head 同上。
- 本节初次更新时两条 run 均为 IN_PROGRESS；必须按终态回填，不能用 PR head CI 代替 post-merge CI。

### 21.4 A-G 当前状态

| 工作流 | 当前状态 | 已有代码/自动化证据 | 未关闭项 |
|---|---|---|---|
| A Native 多轮与持久化 | PARTIAL | #117 普通成功轮次和结构化问诊 transcript 使用 SQLite 原子 batch；#119 分离 transcript 与 task snapshot TRACE；#120 Native release failure fail-closed；PR/Android CI 通过 | Find N2 GPU 至少 20 轮、CPU 至少 20 轮、图片/语音、Activity recreation、进程强停/重启、SQLite/UI/Native history 逐轮对照仍无实机 TRACE；state:7 根因 UNKNOWN；context budget 不得凭猜测设阈值 |
| B 红旗安全 | PARTIAL / RELEASE BLOCKED | RedFlagGate / RedFlagPreflight 策略及 fail-closed contract 有测试；B2 入口调用图已静态盘点 | 自然语言 detector、医学审核后的规则/阈值/文案、所有 Flutter/Native 生产入口强制覆盖、真实入口 TRACE、产品对 REVIEW_REQUIRED 的影响决策均 MISSING |
| C 检索来源 | PARTIAL / NOT VERIFIED | 83 个本地讲稿资产存在并有 sourceId 回链；12 条 combinedPatterns 来源 manifest 已分类 | 83/83 bibliographic locator 仍 MISSING；12 条规则真实底本、版次、卷页/影像仍缺；讲稿不得冒充古籍原文；不改 query/top-40/排序/去重 |
| D Headless Capability | 2 项 Headless / 2 项 Executed | yunqi、almanac | 保持 2 项；无独立行为基线前不新增 adapter；Page Tool 导航不等于 Headless execution |
| E 数据保护 | PARTIAL | 本地 AI data clear coordinator、SQLite AI 表清理事务、reopen tests、Android backup manifest contract tests | AI 与非 AI 业务行共用 nihaisha.db；当前不能排除整个 database domain，否则会一并丢失 bookmarks、diagnosis history、settings、search history；系统备份中的 AI 行副本、旧共享附件、孤儿文件和外部导出副本仍未闭环 |
| F TRACE | PARTIAL | #113 Headless reject、#114 Page Tool continuation、#115 普通发送/症状整理终态、#117 transcript batch failure、#119 message/task snapshot 独立状态、#120 lifecycle error fail-closed | Find N2 全场景链路 TRACE、多轮/媒体/Activity/进程恢复真机证据缺失 |
| G 版本与证据治理 | VERSION GUARD IMPLEMENTED | README/pubspec/Flutter/Android/Release tag guard；PR 与主线 CI 分开记录 | 849ec817 的 post-merge runs 43343151516 与 43343151619 待终态回填 |

### 21.5 B2 当前结论不变

PR #118 的全入口静态调用图仍是当前红旗接入边界基线。PR #120 只改变 Native Activity lifecycle，不涉及 red-flag：
- local_ai_interview_screen.dart、local_ai_service.dart 和 MainActivity.kt 仍没有 RedFlagGate / RedFlagPreflight / reviewed detector 的生产调用。
- Native MethodChannel 是独立执行边界；只在 Flutter 页面层检查不足以覆盖 Native 直接入口。
- 原始图片/音频不能用 prompt 文本冒充已评估；历史恢复必须保留历史主体和时间来源。
- detector 未配置、超时或覆盖不足时不得 CLEAR；未经医学审核的规则不得成为 production detector。
- 不把 REVIEW_REQUIRED 静默接入全部现有模式，也不允许 optional gate 缺失后静默旁路。
- B 继续 PARTIAL / RELEASE BLOCKED。

### 21.6 下一阶段：只推进剩余硬门槛

1. 等待当前 master 的 43343151516 和 43343151619 两条 post-merge CI；失败时只修复失败 job 实际指向的问题。
2. A/E 真机验收：按 local-ai-e4b.md、find-n2-ai-trace-acceptance-plan.md 和数据清除约束，在 Find N2 完成 GPU/CPU、至少 20 轮、多媒体、Activity recreation、进程强停/重启和清除后复查。每个场景记录设备、Android、App SHA、模型/backend、轮次和 trace_id；缺记录保持 UNKNOWN。
3. B 医学审核阻塞：取得医学背景审核记录、detector 覆盖与产品 REVIEW_REQUIRED 影响决策前，不接入 production gate，不生成医学词表、阈值或处置文案。
4. C 原始来源核验：只接受真实底本、版次、卷页或原始影像回链；83/83 locator 缺失时不能宣称文献来源闭环。
5. E 备份边界：评估 AI conversation 数据与非 AI 业务数据分离或可验证的自定义备份方案；不能通过排除整个数据库来解决 AI 行备份问题。
6. D/G 不扩展：维持 2 项 Headless 和现有版本 guard；不增加无行为基线的新 adapter 或新的治理系统。

### 21.7 执行边界

- #117/#119/#120 关闭了三个由代码与自动化精确复现的故障，不等于 A 整体 PASS。
- arm64 APK/ABI 和 JVM unit tests 不等于 OPPO Find N2 真机 GPU/CPU、多轮和生命周期验收。
- B 的纯策略测试不等于自然语言 detector 准确性、医学审核或 Flutter/Native 全入口覆盖。
- E 的应用内清除不等于系统备份和外部副本已删除；混合数据库备份边界仍未闭环。
- C 不允许推测或补造书名版本、卷页和底本证据。
- 本轮没有引入新数据库表、Agent/DAG、模型/API、检索引擎、FTS5 或额外 Headless adapter。

---

## 22. 2026-11-13 最新主线复核（PR #121 与 master 07cae681）

### 22.1 基线与集成事实

- 原运行时代码复核基线：`07cae6810db412e608ff0d3e2c0dcf1c872105be`；后续 PR #122/#123/#124 只更新执行台账、审计报告和来源 manifest，已依次合并，当前 master 文档集成基线为 `a2450f12220444225a33c4882d65ce4e4b9b3eab`。
- PR #121 `docs(ai): reconcile multiturn audit and execution ledger with merged fixes` 已合并，merge commit 即上述 SHA。
- PR #121 将 #117/#119/#120 的持久化与 Native Activity 生命周期修复纳入审计；PR #122/#123/#124 后续只更新文档和来源登记，没有新增业务行为。
- 本节以前的历史快照保留，不再把其中标记为 IN_PROGRESS/PENDING 的旧 CI 状态当作当前状态。

### 22.2 当前 master CI 终态

| Workflow | Run | Head SHA | 结果 | 说明 |
|---|---:|---|---|---|
| Flutter tests | 43344902200 | 07cae6810db412e608ff0d3e2c0dcf1c872105be | SUCCESS | Flutter regression、Dart/Flutter static analysis、全量 regression、SQLite persistence/reopen、assistant history、AI contract 与 retrieval golden snapshot 均通过 |
| Flutter Quality Gate | 43344902148 | 07cae6810db412e608ff0d3e2c0dcf1c872105be | SUCCESS | static analysis、Dart tests、Android Native unit tests、Find N2 arm64 Debug APK build 均通过 |

- Flutter tests run 的 Android arm64 CI job同时完成 APK/ABI、merged backup manifest、Native unit tests 与报告校验；全部 SUCCESS。
- Flutter tests workflow 内的 Branch validation job 为 SKIPPED，不计为通过；该 run 是 master push 验收，不以该 job 的跳过状态否定已完成的 regression/Android jobs。
- 两条主线 workflow 均已完成，当前 master 自动化 CI 可记录为 PASS。
- arm64 APK build、merged manifest 检查和 JVM/Kotlin tests 只证明构建与自动化行为；均不能替代 OPPO Find N2 真机运行 TRACE。

### 22.3 A-G 当前硬门槛

| 工作流 | 当前状态 | 已闭环事实 | 仍未闭环的硬门槛 |
|---|---|---|---|
| A Native 多轮与持久化 | PARTIAL / DEVICE UNKNOWN | #117 成功轮次与结构化问诊 transcript 原子持久化；#119 transcript 与 task snapshot TRACE 分离；#120 Activity release failure 后进程级 fail-closed；最新 master CI PASS | Find N2 GPU 至少 20 轮、CPU 至少 20 轮；图片/语音；Activity recreation；强制停止/进程重启；SQLite、Flutter UI、Native history 逐轮一致性；`state:7` 根因仍 UNKNOWN |
| B 红旗安全 | PARTIAL / RELEASE BLOCKED | Gate fail-closed、来源 provenance、gate-before-operation 顺序契约及测试；B2 全入口静态调用图已有记录 | 经医学背景人员审核的规则/阈值/处置文案；可审计的自然语言 detector；Flutter 与 Native 所有生产入口强制调用；真实入口 TRACE；对 `REVIEW_REQUIRED` 产品影响的明确决策 |
| C 知识来源 | PARTIAL（学习来源回链已实现；原文/规则来源分层） | 83 个讲稿 sourceId 与 83 个本地 Markdown 资产对应；检索上下文/引用尾注带 sourceLabel、sourceKind、sourceId 和本地回链；12 个 conditionKey 与规则来源 manifest 对应 | 一般学习资料不要求逐本逐页校勘；仍需对明确声称“古籍原文”或被 DiagnosticEngine 使用的规则来源保持核验。12 条规则当前 7 条 ONLINE_TEXT_CROSS_CHECKED、3 条 CONDITIONS_CROSS_CHECKED、2 条 MISSING；不得把讲稿观点当作规则来源。医案仅作为本地整理资料，不作为疗效证据 |
| D Headless Capability | 2 项 Headless / 2 项 Executed | `yunqi`、`almanac` 复用确定性业务逻辑 | 无新能力的行为基线与实际需求；保持现状，不以数量为目标 |
| E 数据保护 | PARTIAL | 应用内 AI 数据清除 coordinator、AI 专属新附件目录、Native runtime cache 与 TRACE 清除、SQLite AI 表事务、Android 模型/TRACE backup exclusion 均有代码与测试证据 | AI 与非 AI 业务行仍共用 `nihaisha.db`；Android XML 不能按表/行选择性排除；旧共享图片所有权 UNKNOWN；系统备份/迁移副本、外部导出副本及 Find N2 清除后强停/重启不可恢复证据缺失 |
| F TRACE | PARTIAL | #113/#114/#115/#117/#119/#120 已补齐 Headless 拒绝、Page Tool 延续、发送/症状整理终态、transcript 原子批量失败、task snapshot 独立状态及 Native lifecycle 失败终态 | Find N2 场景集完整链路、多轮、媒体、Activity/进程恢复真实 TRACE |
| G 版本与证据治理 | VERSION GUARD IMPLEMENTED | README/pubspec/Flutter/Android/Release tag 一致性门禁；当前 master 两条 post-merge workflow SUCCESS | 仅维护既有 guard，不新增第二套版本治理 |

### 22.4 下一阶段执行顺序（只处理硬门槛）

1. **A/F 真机验收**：在 OPPO Find N2 按 `docs/local-ai-e4b.md` 与 `docs/find-n2-ai-trace-acceptance-plan.md` 执行 GPU/CPU 各至少 20 轮，覆盖文字、图片、语音、Activity recreation、请求中断、强停/重启和历史恢复。每条记录设备型号、Android 版本、App SHA、模型版本/SHA、backend、轮次和 trace_id；缺任何关键证据的场景保持 UNKNOWN。不得用 CI、模拟器或 arm64 APK 代替。
2. **B2/B4/B5 安全闭环**：先取得医学审核记录（规则 ID、适用范围、阈值、例外、处置文案、规则版本及审核责任），再确定 detector 覆盖和 `REVIEW_REQUIRED` 对产品流程的影响；之后才允许在独立分支接入 Flutter/Native 门禁并验证每条入口均先 gate、后 route/tool/model side effect。审核前不得生成医学规则、不得把 Gate 接入生产、不得默认 CLEAR，也不得用 optional/null gate 形成旁路。
3. **C 学习来源与原文分层**：普通学习检索以实际 sourceId、来源类别/标题和本地回链为最低标准；现有83个讲稿资产已具备该回链，不再把83条逐本逐页校勘作为知识库完成条件。只有明确声称引用某版古籍原文、或该来源被用于 DiagnosticEngine 诊断规则时，才逐条核对可用的原文出处、规则适用条件与必要版本定位；缺失项仍标 MISSING，不猜测补齐。
4. **E 备份边界决策**：先明确是接受当前 Android 系统备份中可能包含 AI 会话，还是批准将 AI 对话迁移至独立数据库文件并制定迁移/回滚/恢复方案。Android XML 不能选择性排除 SQLite 表/行；不得排除整个 `nihaisha.db`，不得全局关闭 backup 来冒充 AI-only exclusion。
5. **E 真机清除验收**：按合成数据执行模型运行中/空闲、附件存在、TRACE 开关开启/关闭、清除成功/部分失败、强制停止和重启复查；确认 AI 数据不可恢复，同时收藏、设置、诊断历史及模型文件保留。旧共享图片无法证明归属时保留，不扫描清空共享临时目录。
6. **D/G 冻结**：保持 2 项 Headless 与现有版本 guard；除非出现可复现失败证据，不增加 adapter、Agent/DAG、数据库表、检索引擎或治理模块。

### 22.5 验收与停止条件

- 本次复核未发现需要重跑的 master CI；后续只对实际修改的代码运行对应 changed tests，并按影响范围执行 Flutter regression、Android Native/arm64 与 post-merge CI。
- B 的医学审核、A/E 的 Find N2、C 中具体原文/诊断规则的来源依据，以及 E 的备份产品决策属于不同性质的硬条件。一般学习讲稿无需纸本/影像校勘；对外声称指定版本原文或将来源用于诊断规则时，缺失证据必须保持 MISSING。不得以文档更新或自动化测试代替真机、医学审核或原文核验。
- 本节只同步已核实的主线状态和下一阶段硬门槛；不改变业务行为、不新增医学规则、不触碰数据库迁移或备份策略。


---

## 23. 2026-11-13 C：古籍馆藏见证补充（不提升条目来源状态）

### 23.1 基线与新增证据

- 核验基线：`master @ 3363a29d94fa0c9e0c87587d71553fc870fcede7`。
- 更新文件：`docs/classic-rule-source-manifest.json`；仅新增 `archivalWitnesses` 与 `researchUpdatedAt`，不修改12条规则的既有来源/校勘状态。
- 本节内容已随 PR #124 合并到 master `a2450f12220444225a33c4882d65ce4e4b9b3eab`；馆藏见证一：国家图书馆“中华古籍智慧化服务平台”资源记录 `1047540`，著录《仲景全书》二十六卷，为明万历二十七年（1599）赵开美刻本；馆藏单位上海中医药大学，索书号 `94014-23`，线装10册。记录列出第一册卷前、卷一至二以及后续册卷结构。
- 馆藏见证二：国家图书馆数字古籍扫描文件 `NLC892-1244-209199`，著录为《仲景全书》第1册，馆藏机构国家图书馆，善本书号 `CBM1499`；扫描文件为122页，元数据列出卷首、目录及《伤寒论》卷第一至卷第四。该文件记录的出版年代只到“明万历”，未在文件元数据中确认1599具体年。
- 两项是不同馆藏见证，不得合并成同一册、同一索书号或同一数字文件；公开记录也没有证明现有三芦书屋转录直接据上述任一馆藏抄录。

### 23.2 状态边界

- 这两项仅是可选的古籍馆藏/扫描参考资源，供将来需要核对指定版本原文时使用；不是一般学习资料检索、引用或知识库上线的前置条件。
- 12条 `records[]` 的 `baseEdition`、`volume`、`page` 和 `primaryImageVerification` 均保持 `MISSING`；其中第32、33、36、172、256、268条的 `ONLINE_TEXT_CROSS_CHECKED` 仍只代表在线文本交叉核对。
- 当前 `articleNumber` 使用 `1955-chongqing-398` 编号体系。赵开美本须按其原书册、卷、叶/面重新定位；不得把1955年条文编号直接写成赵本页码或卷号。
- 83个讲稿 `sourceId` 的书目定位仍为 `MISSING`；本次两项馆藏目录记录不能替代83条逐项映射。
- 本次未修改检索 query、排序、去重、上下文注入、规则适用条件或任何运行时代码；未引入新依赖、数据库表、检索引擎或 Headless adapter。

### 23.3 后续动作

1. 日常学习场景继续使用已经可反查的本地讲稿 sourceId 与回链；不开展83条讲稿的逐页/逐影像映射工程。
2. 只有具体回答需要声称某一指定版本的仲景原文，或某一条被用于诊断规则的来源时，再对该条做定点核验，记录可取得的数字文本/版本/卷页/影像信息。
3. 馆藏见证仅作为可选研究线索；没有实际使用到的版本定位，不要求填入12条规则的 `baseEdition`、`volume`、`page` 或 `primaryImageVerification`。

---

## 24. 2026-11-13 C：学习知识库来源分层决策（用户产品定位确认）

### 24.1 决策理由

- 产品定位是中医学习与知识检索，不是古籍版本校勘或学术影印数据库。来源工作应保证用户知道资料是什么、内容来自哪里、能否回到实际资料；不把“每条讲稿都找到纸本卷页/原始影像”作为一般学习检索的前置门槛。
- 该决策不改变 `docs/ai-capability-audit.md` 第4.3节的来源区分要求：原文、规则结果、App数据、AI归纳仍必须分开；引用仍需能回链到真实 sourceId/业务结果；缺失不得伪造。
- 本决策只调整不同资料用途所需的来源粒度，不降低医学安全、诊断规则审核、原文真实性声明或真机 TRACE 门槛。

### 24.2 来源分层与允许用途

| 来源层 | 最低可用来源信息 | 允许用途 | 仍需保留的限制 |
|---|---|---|---|
| 课程讲稿/整理讲义（`sourceKind=lecture`） | sourceLabel、title、稳定 sourceId、本地 Markdown 回链 | 一般学习检索、知识解释、按讲稿观点进行归纳 | 明确标注为课程讲稿/整理资料；不得冒充已校勘的仲景原文，不单独作为 DiagnosticEngine 规则来源或临床证据 |
| App 古籍文本资产（`sourceKind=classic_text`） | 书名/篇章、sourceId、本地章节回链 | 学习性阅读、内容检索 | 未核验时不声称特定版本、卷页或异文；需要精确原文引用时再核对该条文本 |
| 规则来源（12个 `conditionKey`） | 条件键、引用条文/数字文本来源、规则条件与来源状态 | 为确定性辨证规则提供可审查依据 | 仍按条目核实原文条件；当前7条在线文本交叉核对、3条条件交叉核对、2条 MISSING；讲稿不能替代规则依据 |
| 本地医案整理记录 | 医案 sourceId、内部回链、来源账本状态 | 作为学习案例/检索线索 | 不把内部序号冒充原始出处，不把病例内容当作疗效证据；来源状态如实显示 |
| App 方剂/本草/针灸等结构化数据 | 数据类型、条目 ID/sourceId、本地数据文件或仓储回链 | 查询 App 内已维护数据 | 不把 App 数据说成已核验的古籍版本或临床指南 |

### 24.3 本轮代码和测试调整

- `AssistantKnowledgeContextBuilder` 继续输出来源类别、标题、sourceId 与本地回链；课程讲稿引用尾注显示为“课程讲稿/整理讲义（学习资料）”，不再把缺少纸本页码显示成讲稿条目的检索失败。
- 讲稿上下文明确提示：实际引用来源是本地课程讲稿/整理讲义；其中所引古籍文字未自动等同于指定版本原文。古籍文本资产和医案仍保留各自的来源核验状态。
- `docs/classic-rule-source-manifest.json` 新增 `learningMaterialCollections`，登记伤寒讲稿集合的 sourceId 模式、本地资产模式、Golden Snapshot 中83个 distinct sourceId 到83个本地资产的回链证据及使用边界。12条诊断规则的原有状态未被升级。
- 自动化回归只验证上述来源文案/结构化引用契约；不增加无关的全量测试，不宣称完成纸本校勘或 Find N2 真机验收。

### 24.4 C 项新的完成定义

1. **一般学习检索来源：** 返回的来源能区分讲稿、古籍文本、医案和 App 数据；每条命中可通过 sourceId 回到实际本地资料；不把二次讲稿标成原文。当前83条 golden source 的资产身份/本地回链和引用测试已满足这一层要求。
2. **指定古籍原文引用：** 只有在回答明确声称某条是某一古籍原文或指定版本原文时，才需要该条文本的可靠数字文本/版本定位；无法核实时改为“讲稿所引/本地文本摘录”或明确 MISSING。
3. **诊断规则来源：** 12条规则继续按各自 `sourceVerificationStatus` 管理；要成为诊断规则依据，必须验证原文前提和规则适用边界，不能用讲稿解释代替条文证据。
4. **医案学习：** 1256条本地医案可以作为整理案例检索，但逐案原始出处和来源统计差异不再是一般学习检索的上线阻断项；不得据此形成疗效证明、个体治疗建议或虚构原始出处。

**明确不做：** 不开展83个讲稿的逐册逐页考古映射；不为一般学习答案追逐纸本影印坐标；不因`locatorStatus=MISSING`就把有稳定本地回链的讲稿资料判成“没有来源”。

### 24.5 本轮主线基线与 CI

- PR #123 已合并：`e5932a2ecf59167c7456d9348bcc61d68e473799`；PR #124 已合并：`a2450f12220444225a33c4882d65ce4e4b9b3eab`。两者均为文档/来源登记改动，PR head 的 Flutter regression 与 Android arm64/Native job 均 SUCCESS，Branch validation SKIPPED。
- 当前 master：`a2450f12220444225a33c4882d65ce4e4b9b3eab`。合并后的 Flutter tests run `43350618944` 与 Flutter Quality Gate run `43350618932` 当前 IN_PROGRESS；在终态完成前不把新 master post-merge CI 记为 PASS。
- 本工作分支以 `a2450f1` 为基线，只修改学习资料来源展示、对应测试和来源分层文档；没有改检索算法、诊断规则、模型 prompt、Android 配置或数据库 schema。

---

## 25. 2026-11-13 AI 结果理解、知识综合与术数排盘解释能力

### 25.1 本轮确认的产品目标

本 App 定位为以本地中医学习资料与确定性领域功能为基础的学习助手，不是医学诊断软件。本轮按以下目标复核 AI 能力：

1. **知识库综合：** AI 必须调取 App 本地知识条目，对检索命中内容做总结、比较、归纳与解释；回答标示实际来源类型、标题、sourceId/本地回链和缺失项，不把模型记忆当成检索证据。
2. **已有问诊结果解释：** 六经、证型、方剂等结果由 App 的 DiagnosticEngine 和现有任务状态生成。AI 可以解释、归纳、比较该结果与本地知识依据；不得另起一套诊断、改写规则输出、补出未确认症状或给出个体处方/剂量。
3. **八字/紫微结果解释：** 排盘由 App 确定性引擎执行。AI 接收已计算的结构化结果，再总结关系、分层解释与时间脉络；不得重新排盘、改写四柱/宫位/四化或补造 MISSING。
4. **职责分层：** App 负责数据检索、来源定位、规则执行和确定性计算；AI 负责理解用户追问、跨字段关联、语言化归纳和解释。输出应区分 App 原始字段、App 规则/模板、AI 归纳。

医学审核不是所有 AI 功能的总门槛。它限于健康风险、红旗识别与规则依据/处置文案；不得以医学审核未完成为由阻断普通中医知识学习或八字/紫微文化结果解释。红旗安全边界仍须保持：没有经审核的 detector 时不得默认 CLEAR，也不得把一般学习提问直接升级为个体诊断。

### 25.2 已有链路与本轮代码落地

| 能力 | 当前链路 | 本轮核验/改动 |
|---|---|---|
| 本地中医知识检索 | `AssistantKnowledgeContextBuilder.buildAsync` 按模式取本地公式、本草、经络穴位、经典文本/讲稿等资料，按来源元数据构建上下文 | 学习模式提示改为围绕命中资料总结、比较、归纳与解释；清楚区分讲稿、古籍文本、医案、App 数据和 AI 归纳；未命中或缺依据保持 MISSING |
| 已完成结构化辨证 | `LocalAiInterviewScreen` 保存 transcript 与问诊 task snapshot；恢复会话时由 `_restoreVisibleConversationToModel` 把可见历史交给 `LocalAiService.restoreConversation` | 问诊提示明确允许解释已有 DiagnosticEngine 结果，并结合本轮本地知识来源说明依据；新增恢复回归，断言模型恢复 transcript 包含六经、证型、方剂结果 |
| 八字排盘 | `BaZiPaipanScreen(returnResultOnComplete: true)` → 工具结果回传 → 助手时间线持久化 → 恢复 Native 模型上下文 | 新增 `formatBaZiChartForAssistant`，输出四柱、十神、纳音、旬空、刑冲合害、十二长生、藏干十神、日主、格局、强弱依据、五行状态、用忌神、建议、神煞、大运及每步大运所辖流年 |
| 紫微排盘 | `ZiweiChartScreen(returnResultOnComplete: true)` → 工具结果回传 → 助手时间线持久化 → 恢复 Native 模型上下文 | 新增 `formatZiweiChartForAssistant`，输出十二宫星曜、命/身宫、命主/身主、生年四化、整体规则模板解读、大限区间及逐限解读；并把用户当前选择的流年、流月、流日和流曜落宫一起回传 |
| 工具结果解释 | Page Tool 完成后返回字符串结果；`_openTool` 将结果加入助手消息并恢复本地模型上下文 | 工具模式提示明确：实际计算由 App 工具完成，回传后 AI 基于结果字段总结和解释，不猜算；区分 App 确定性计算与 AI 解释 |

### 25.3 解释数据边界

- 八字与紫微格式化层只读 App 已产生的数据；强弱权重内部数值不暴露给模型，仅传递可读判断依据。
- 紫微仅传递排盘、流曜定位及页面已有非健康规则模板；不向 AI 传递 `analyzeHealthWatch` 健康提醒清单，也不把疾厄宫/身体部位文本作为医学结论。
- 若没有选择流年/流月/流日，不为用户自动补选日期；若选择了，回传当前页面实际计算结果。
- 所有字段如缺失则输出 MISSING/未选择，不由 AI 补造。
- 普通知识答案仍依来源状态区分课程讲稿、古籍文本、医案与 App 结构化数据；83 个学习讲稿的本地 sourceId 回链口径按第 21、24 节执行，不重新开启逐册逐页考古映射。
- 不改 DiagnosticEngine 规则、问诊流程、红旗门禁实现、检索排序、数据库 schema、模型下载/配置或 Android backup policy。

### 25.4 针对性自动化验收

本轮新增或补强以下回归，不扩展成全新测试框架：

- `test/assistant_chart_result_formatter_test.dart`：用真实本地八字/紫微计算样例核对关键字段；核对大运所辖流年和已选流年/流月/流日；核对紫微健康提醒未进入回传文本。
- `test/assistant_tool_result_handoff_test.dart`：从统一助手触发八字/紫微 Page Tool，真实走页面本地计算和“返回 AI 助手”，再核对完整摘要进入会话消息并进入 `restoreConversation` transcript。
- `test/local_ai_interview_screen_test.dart`：核对问诊模式上下文包含“解释和归纳已有结果”指令；恢复已完成的结构化问诊会话后，模型 transcript 包含六经、证型和方剂结果。
- `test/assistant_tool_router_test.dart`：锁定学习、问诊、工具、玄学四种角色的知识综合/结果解释提示，防止后续回归成仅导航或原样复述。

这些测试证明**来源/结果数据确实被组织并交给本地模型上下文**，不等于证明 E4B 在 Find N2 上对每类问题都能生成正确、充分的自然语言解释。语义回答质量仍需设备实测；未实测场景保持 UNKNOWN。

### 25.5 A-G 状态与下一阶段

| 项目 | 状态 | 当前边界 |
|---|---|---|
| A Native 稳定性 | PARTIAL / DEVICE UNKNOWN | GPU/CPU 多轮、图片/语音、Activity/进程恢复与真实设备 transcript 一致性仍需 Find N2 验收 |
| B 健康风险与规则边界 | PARTIAL / 健康风险路径受限 | 只对健康红旗、潜在个体诊疗输出及规则依据实施相应审核；不把医学审核泛化为全部学习/术数解释的前置条件。自然语言 detector 与 Flutter/Native 全入口红旗门禁仍不能默认为已完成 |
| C 知识来源 | 一般学习资料回链已满足当前口径；规则来源 PARTIAL | 83 条讲稿按本地学习资料回链使用；12 条规则来源仍为 7 ONLINE_TEXT_CROSS_CHECKED、3 CONDITIONS_CROSS_CHECKED、2 MISSING |
| D Headless Capability | 2 项 Headless / 2 项 Executed | 保持冻结，不为增加数量而扩展 |
| E 数据保护 | PARTIAL | 混合 SQLite 备份边界决策、旧共享图片归属及 Find N2 清除后强停/重启不可恢复仍未闭环 |
| F TRACE | PARTIAL / DEVICE UNKNOWN | Debug-only 本地采集入口已实现；完整场景 TRACE 与设备采证仍未完成 |
| G 版本治理 | VERSION GUARD IMPLEMENTED | 维持现有版本源 guard，不增加第二套治理 |

**接下来优先顺序：** 完成当前独立分支的最新 head changed tests；创建 PR 后执行完整 Flutter regression、Android arm64 APK/Manifest/Native CI；合并后核验 master post-merge CI。随后在 Find N2 上用合成/非敏感测试数据完成实际 E4B 回答验证，检查知识来源引用、结构化问诊结果解释、八字详批、紫微命盘/大限/已选流层的总结质量。未执行的真实设备场景不写 PASS。



---

## 26. 2026-11-13 PR #128 集成与主线验收状态

### 26.1 集成事实

- PR #128「feat(ai): synthesize knowledge and explain returned domain results」已 squash 合并。
- Merge commit / 当前 master：`5edba1ea894a435536430640f575f395c42f932e`。
- PR head：`d4a0351fe6216887d1507af0be11c1237708d835`。
- PR 修改 11 个文件，包含知识/问诊/术数提示、八字/紫微完整结果格式化与回传、四组针对性回归及本执行台账/审计报告。
- PR 本身 CI run `43359969709`：Flutter regression SUCCESS；Android arm64 Debug APK、合并 Manifest、ABI/SHA-256 和 Native unit tests SUCCESS。独立 push branch validation `43359725232` SUCCESS；PR 事件里的 Branch validation SKIPPED 单独记录，不计 PASS。
- Review threads 无未解决项；PR 已合并。

### 26.2 Master post-merge CI

| Workflow | Run | Head | 当前状态 |
|---|---:|---|---|
| Flutter tests | `43360881240` | `5edba1e` | SUCCESS；包含 Flutter regression、Android arm64 APK/Manifest/Native job |
| Flutter Quality Gate | `43360881283` | `5edba1e` | SUCCESS；静态分析、assistant history resume、全量 Dart tests、Android Native unit tests、Find N2 arm64 Debug APK build 全部 SUCCESS |

Flutter tests 与 Quality Gate 是两条独立 workflow，现均已在同一 master head `5edba1e` 上终态 SUCCESS。

### 26.3 AI 能力交付结论

- **已具备代码/自动化证据：** 本地知识命中进入上下文并要求总结比较；既有 DiagnosticEngine 问诊结果进入历史恢复 transcript；八字详批、大运/流年和紫微十二宫、四化、大限及页面已选流层可回传本地模型上下文。
- **未被本轮 CI 证明：** E4B 在 OPPO Find N2 上是否能稳定生成正确、充分、可追溯的自然语言解释。fake/recording service 测试证明的是上下文交付，不是模型语义质量。
- **真实设备待办：** 使用合成/非敏感数据完成本地知识对照、既有问诊结果追问、八字详批、紫微整体/大限及已选流年/流月/流日解释；记录 App SHA、模型版本、backend、原始输入摘要、真实输出及来源核对。未执行场景保持 UNKNOWN。
- **其他独立外部边界：** A/F 真机多轮和生命周期 TRACE、B 健康风险红旗 detector/审核、E 混合 SQLite 备份决策及清除后强停/重启验证仍保持 PARTIAL/UNKNOWN；不阻断普通学习与术数解释代码链路，也不被本 PR 宣称完成。

---

## 27. 2026-11-13 PR #131：八字对话内 Headless 执行闭环集成

### 27.1 主线集成与 CI 证据

- PR #131「feat(ai): collect Bazi inputs in chat and execute headlessly」已 squash 合并。
- PR head：`a1b3d63713eedcbdbf3195a5c32105a83548fea2`；merge commit / 当前 master 基线：`5f81d48b29cf2680daf6a1ce902b2758db2a771d`。
- PR 修改 9 个文件：Headless Bazi executor、工具参数类型/注册、助手对话参数收集和结果回传，以及对应单元/Widget/路由测试；未修改八字计算规则、问诊辨证规则或知识库。
- PR Flutter workflow run `43397003322`：SUCCESS；全量 Flutter regression `1398 tests passed, 15 skipped`。
- 同一 PR workflow 的 Android arm64 job：SUCCESS；Debug APK 构建、合并 Manifest 校验、ABI/SHA-256 校验、Android Native unit tests 与测试报告/XML 校验均 SUCCESS；Android unit tests `66 tests, 0 failures, 0 errors, 0 skipped`。
- 独立 push branch validation run `43396994807`：SUCCESS（Static analysis + changed tests）。PR 事件里的 branch-validation job 是 SKIPPED，不能把它单独计为 PASS；对应的独立 push validation 才是通过证据。
- PR #131 已关闭且 merged；当前 master 为 merge commit `5f81d48b29cf2680daf6a1ce902b2758db2a771d`。
- 合并后的 master Flutter tests run `43398367412` 和 Flutter Quality Gate run `43398367761` 在本节记录时均为 IN_PROGRESS；终态尚未取得，不得写为 PASS。

### 27.2 本次交付边界

- 新增 `BaziToolExecutor`，复用原有 `computeBaZiPaipan`、`computeBaZiFortune`、结果格式化器和本地城市位置数据。参数校验、地点唯一性校验通过后才执行；不使用示例日期、默认性别或默认经纬度。
- 统一助手对话内收集公历出生日期、出生地当地钟表时间、性别、出生地点；支持分轮补齐、待补参状态恢复、文本取消。成功计算结果、实际参数和来源 ID 被写回会话；仅成功且通过结果契约校验时出现「AI总结解读」入口。
- 结果解释输入来自 App 实际排盘结果；AI 只解释，不重算、不改四柱、不补造字段。当前计算仍沿用原有真太阳时设置及其时间口径声明；不做历史时区/夏令时换算。
- 当前字段提取仍是确定性解析（日期、时间、性别、出生地标签），不是通用 E4B 结构化自然语言理解；不得将本 PR 记为 P4 L1 完成。
- 本 PR 只把用户明确指定的八字用例新增为第三项 Headless 能力；未把其它 Page Tool 批量改成后台执行。

### 27.3 D Headless Capability 状态更新

| 状态 | 能力 | 当前实现 |
|---|---|---|
| Headless / Executed | `yunqi` | 原有确定性执行器 |
| Headless / Executed | `almanac` | 原有确定性执行器 |
| Headless / Executed | `bazi` | 本 PR 新增；真实参数与结果契约校验、来源 ID、对话持久化和解释入口 |

- D 从「2 项 Headless / 2 项 Executed」更新为「3 项 Headless / 3 项 Executed」。这是用户明确要求的八字对话场景，不是增加数量目标。
- 其余工具维持既有 Page Tool/能力路径；只有出现明确用户需求、可复用确定性逻辑和独立验收方案时才开新切片，不做批量 Headless 转换。

### 27.4 AI 能力总状态与后续顺序

1. **P4 结构化意图理解仍待实现：** 当前 L0 主要由确定性关键词/别名路由；Bazi 参数字段抽取也仍是确定性格式解析。下一阶段按审计要求设计有界候选集和参数 schema，由 E4B 只在候选范围内做复杂/歧义意图选择与 slot filling；所有输出经 schema/业务约束校验后才能调用工具。简单请求继续走确定性路径，不允许模型自由指定工具名。
2. **自然语言问诊前置理解仍待实现：** 当前规则问诊仍沿用既有十问/问诊控制器流程。目标是保留用户原始自由文本，由 AI 提取候选症状事实、标记未确认/缺失项，只追问必要字段；用户确认后再调用既有规则问诊和 DiagnosticEngine；结果继续来自 App 已审核知识库/规则，再由 AI 总结解释。不得重建知识库、修改诊断规则或把 AI 推断标为诊断。
3. **健康红旗门禁是问诊自然语言入口前置硬门槛：** 当前原始文本 detector、医学审核记录和 Flutter/Native 全入口强制拦截仍未形成完整证据。取得医学审核的 detector 规则、阈值、例外、处置文案和版本记录之前，不得让症状抽取/普通模型路径绕过门禁，不得自行编造医学词表，也不得默认 CLEAR。此限制只针对健康风险/潜在个体诊疗路径，不应扩展到普通学习或非医疗术数解释。
4. **结果解释的真实设备语义验收仍待完成：** 自动化证明真实 App 结果与来源上下文进入本地模型调用链，不证明 E4B 已在 OPPO Find N2 上稳定正确回答。需用合成/非敏感样例核对本地知识综合、已有问诊结果追问、八字详批、紫微整体/大限及已选流年/流月/流日解释，并记录模型/设备/backend/App SHA/真实输出/来源一致性；未实测场景保持 UNKNOWN。
5. **A/F 与 E 的设备级硬门槛未因本 PR 改变：** Find N2 多轮、媒体、Activity/进程中断恢复和完整 TRACE 采证仍待设备执行；SQLite 混合数据库备份产品决策、清除后的强停/重启不可恢复性仍为 PARTIAL/UNKNOWN。

### 27.5 冻结范围与停止条件

- 不重新建设知识库，不重复医学审核已经完成的知识内容，不改 DiagnosticEngine/辨证/剂量/八字算法。
- 不引入第二套 Orchestrator、Agent/DAG 框架、云模型或向量数据库。
- 不批量 Headless 化所有工具；不以测试数量或工具数量作为目标。
- 后续每个代码切片只围绕上述明确缺口；先检查现有能力和文档，再创建独立分支，修改最少文件，运行 changed tests 与对应 CI，最后核对主线 head。
- 未取得医学审核、Find N2 真机记录或数据清除证据的事项，继续保持 PARTIAL / UNKNOWN；自动化 CI 不能替代外部验收。

---

## 28. 2026-11-13 P4 受限意图选择与八字缺参追问收敛

### 28.1 主线基线与已集成能力

- PR #133「feat(ai): add bounded E4B intent selection for Headless tools」已 squash 合并；merge commit / 当前主线基线：`2418a8c5460f4d619aea71f5aa1037b7c38d3a9d`。
- PR head：`9db9edc231f346a19d93d8b2e759148662ad4ca3`；PR Flutter run `43403342243` SUCCESS；独立 push validation `43403333810` SUCCESS。
- PR 事件中的 Branch validation 为 SKIPPED，不计为 PASS。合并后的 master Flutter tests `43405595087` 与 Quality Gate `43405595090` 在本执行记录开始时尚未取得终态；后续必须以同一 master SHA 的终态记录为准。
- PR #133 之后 master 无其他开放 PR；新的八字缺参追问修正以该 SHA 为独立分支基线。

### 28.2 P4 受限意图选择现状

- L0 仍由 Dart 确定性识别模式、意图与候选集合；只有出现多个明确候选且候选均有 Headless executor 时才调用 E4B。
- E4B 输入仅包括用户原文和 2–6 个已登记候选，输出严格 JSON 的 `select / clarify / none`；Dart 校验 schema、TRACE ID 和候选成员关系。
- 模型不能生成工具名、参数或业务结果；Page Tool 不加入模型候选；模型不可用、输出非法或调用异常时退回确定性澄清。
- 本轮不因普通单意图请求调用模型，不批量把 Page Tool 改成 Headless。此项是 bounded intent selection 的 CODE + TEST 证据，不等于全局自然语言 slot filling，也不等于 Find N2 真实模型语义验收。

### 28.3 八字对话缺参追问修正（PR #134）

- 原有 `BaziToolExecutor` 已复用 App 本地确定性排盘函数，必填字段为公历出生日期、出生地当地钟表时间、性别、出生地点；字段缺失或格式错误时不会调用排盘。
- 本轮只改助手缺参回复：通过已有 `AssistantToolDefinition.parameters` 列出已识别字段、尚缺字段和需要更正字段；不再每轮都要求用户重复提供全部四项。
- 分轮收参、会话状态、取消、Headless 执行、参数校验、结果契约及来源 ID 沿用现有实现；不改排盘算法、时间口径、城市目录或结果格式化。
- PR #134 已 squash 合并：PR head `0b7e31ad62f434326444df5f5ebc8b0babff2e27`，merge/master SHA `34a839ed661740ab7350e61ce8ca90ccc9a3c283`。
- PR head Flutter regression `43407071833` SUCCESS，push validation `43407063342` SUCCESS；master post-merge Flutter tests `43408434463` 与 Flutter Quality Gate `43408434562` 均在 merge SHA `34a839e` 上 SUCCESS。
- 前一轮 run `43406215264` 的测试失败来自断言误写：正确回复显示已识别日期，错误断言要求整条回复不出现日期；已修正为“目前还缺少”列表不含已提供字段。
- PR #134 只完成确定性缺参列表的动态展示；不将其记为通用 E4B slot filling 完成。

### 28.4 当前边界与下一阶段

| 领域 | 当前状态 | 下一步硬条件 |
|---|---|---|
| P4 工具意图 | Headless 候选受限选择已落地（CODE + TEST）；Find N2 真实推理仍 DEVICE UNKNOWN | 保持 2–6 个候选、候选 ID 白名单和 TRACE 契约；不扩为模型自由选工具 |
| P4 参数收集 | 八字具备 L0 确定性解析 + 有界 E4B 自然语言候选抽取（PR #135）；PR #134 已合并 | 槽位结果必须逐字证据、只填当前缺项、Dart 校验后再走 App 参数校验；不推广到症状/诊断参数 |
| 自由文本问诊 | 尚未形成审计要求的“自述理解—必要澄清—用户确认—既有规则执行”闭环 | 先满足独立红旗门禁；不得以普通模型 Prompt 或事后用户确认代替模型调用前的确定性门禁 |
| 问诊规则与知识库 | 既有审核知识库和 DiagnosticEngine 保持原样 | 不重复审核知识库、不重建问诊十问、不修改辨证规则；只改善交互和结果解释链 |
| 真机语义 | DEVICE UNKNOWN | Find N2 实测知识综合、既有问诊结果解释、八字与紫微结果解释；记录 App SHA、模型、backend、TRACE、真实输入输出 |
| A/F/E | 仍 PARTIAL / UNKNOWN | Find N2 多轮/生命周期/TRACE，混合 SQLite 备份决策和清除后重启不可恢复证据 |

### 28.5 执行冻结

- AI 负责理解、澄清与解释；App 确定性代码负责参数校验、知识检索、排盘/问诊/计算和结果校验。
- 未通过结果契约验证的执行结果不得交给 AI 当作事实；AI 不得更改辨证、排盘或剂量规则。
- 不新增 Agent/DAG、第二套 Orchestrator、向量数据库、云 API 或通用工具平台；不为测试数量或 Headless 数量扩展。
- 医学知识内容审核与红旗入口安全门禁不是同一件事：既有知识库内容不重复审核；但缺少完整、经过审核的红旗 detector 规则与 Flutter/Native 全入口拦截证据时，问诊自然语言抽取链仍不得绕过安全门禁。

---

## 29. 2026-11-13 PR #135：八字自然语言槽位抽取（受限 E4B）

### 29.1 主线基线与当前验收

- 基线为 master `34a839ed661740ab7350e61ce8ca90ccc9a3c283`，即 PR #134 合并后的主线。PR #134 的 PR Flutter regression、push changed tests 与 master post-merge Flutter tests / Quality Gate 均已 SUCCESS。
- PR #135：`https://github.com/just2512/nihaixia-app/pull/135`，分支 `work/p4-bazi-evidence-slot-filling-2026-11-13`。代码头 `140232868612d9e581d8d28d87713db052bab780`；push Branch validation run `43412646761` SUCCESS（Static analysis + changed tests）。PR 触发的全量 Flutter regression run `43412653762` 在本记录时仍运行中；以后续 PR 最终 head 的完整 workflow 终态为准。不能用 push changed-tests 代替 Flutter regression / Android CI。
- 早期 CI 暴露的 service 文件编辑破坏已从 master 基线重建；后来修正 fake service 的 override 位置，修复了集成测试未真正调用槽位抽取的问题。当前 Branch validation 对最新 head 已通过。

### 29.2 槽位抽取调用链

1. L0 先用既有 `AssistantConversationOrchestrator.argumentsFor` 提取稳定格式的出生日期、HH:mm 时间和明确性别。
2. 仅当必填参数仍缺失、当前用户消息含有对应自然语言线索、本地模型 ready 且存在 TRACE ID 时才调用 E4B；无出生资料线索的“帮我排八字”不调用模型。检测到症状 cue 的消息不进入该非医疗槽位抽取器。
3. Native `extractBaziSlots` 只接收本轮用户原文、缺失字段集合和 TRACE ID；字段集合由 Native 再次限制为 `birth_date / birth_time / gender / birthplace`。模型只输出固定四字段 JSON，不执行排盘。
4. 每个非空候选必须带原文逐字 `evidence`。Dart 验证 JSON schema、用户原文包含证据、字段属于当前缺项、不得覆盖已解析字段，并校验日期日历有效性、公历口径、中文时间语义、性别和出生地完整名称。
5. 验证失败、无效输出或 Native 错误时丢弃全部模型候选，回到确定性缺参追问；不会用部分/猜测结果执行。通过后仍必须通过 `AssistantToolArguments.validateAgainst`，才允许调用既有 `BaziToolExecutor`。
6. 执行结果仍须通过 `AssistantToolResult.validateFor` 和参数匹配校验，来源 ID 保留；未执行、失败或契约校验失败的结果不得提供给 AI 当作事实。

### 29.3 明确边界

- 没有改变八字排盘算法、真太阳时校正、城市目录或输出格式。
- E4B 不创建工具名、不生成默认出生资料、不换算农历、不推算时区/夏令时/真太阳时，不会覆盖已确定参数。
- 本切片只针对八字非医疗出生资料；不表示问诊自然语言抽取已完成，也不表示通用参数槽位抽取已完成。
- 当前成功排盘后仍由用户点击“AI总结解读”触发模型；“业务结果自动返回后由 AI 主动归纳”的无额外点击体验仍是后续任务，不能写成已闭环。

### 29.4 下一步按依赖顺序收尾

| 事项 | 当前状态 | 下一步范围 |
|---|---|---|
| PR #135 集成 | Branch validation SUCCESS；PR 全量 Flutter/Android 终态待定 | 只在最终 head 全量 CI 终态成功后合并；复核相同 merge SHA 的 master workflow |
| 结果自动解释 | 已有结果解释 helper，但八字结果需要用户再点按钮 | 先从成功且契约校验通过的 Headless 结果做自动解释；模型只接收真实结果与 source IDs，不生成/修正业务结果；允许用户继续追问 |
| Page Tool 对话内执行 | 当前 24 个注册工具中仅 `yunqi / almanac / bazi` 具备 Headless executor | 逐项审计纯业务函数与页面依赖，只挑有真实用户场景且可复用确定性函数的下一项；不批量迁移页面、不以数量为目标 |
| 自然语言问诊 | 仍 PARTIAL / BLOCKED BY RED-FLAG GATE | 不重复审核既有知识库、不改 DiagnosticEngine/十问；先具备医学审核的红旗规则及所有入口模型调用前拦截，再做“症状事实草稿—必要追问—用户确认—既有规则问诊—AI解释” |
| Find N2 真实模型 | DEVICE UNKNOWN | 用合成/非敏感数据核实 slot extraction、排盘结果解释、知识检索和 TRACE；CI 不替代设备验证 |

### 29.5 冻结

- 维持“AI 理解与解释，App 确定性执行与校验”；不新增第二套 Orchestrator、Agent/DAG、向量数据库或云服务。
- 既有医学知识库的内容审核不重复做；医学红旗门禁是独立的调用前安全约束，不因知识库已审核而自动视为完成。
- 只把已校验结构化结果提供给 AI；没有结果、结果状态 UNKNOWN、执行失败或 source ID 缺失时不得生成事实性结果解读。

---

## 30. 2026-11-13 PR #136：通过校验的工具结果在统一对话中自动解释

### 30.1 主线基线与集成终态

- PR #136 基线 master：`84a07efbb7713007e30b7a88bff3b4f786b236c6`；最终 PR head：`9c7af72a550928f2f58d98c522e7dc83d2c82dd6`。
- PR #136 已 squash 合并，merge commit / 当前主线集成点：`9fa7f400170569ba6c6b57728c5d26f486b98885`。
- PR head push Branch validation run `43418427885`：SUCCESS。
- PR 全量 workflow run `43418437453`：SUCCESS；Flutter regression job `131862103871` 与 Android arm64 CI verification job `131864278445` 均 SUCCESS。Android job 完成 CI APK 构建、merged Manifest、ABI/SHA-256、Native unit tests、test XML 验证及报告上传。
- 合并后 master Flutter tests run `43419630906`：SUCCESS；master Flutter Quality Gate run `43419630904`：SUCCESS。两者都对应 merge SHA `9fa7f400170569ba6c6b57728c5d26f486b98885`。Quality Gate 包含完整 Dart tests、Native unit tests 和 Find N2 arm64 debug APK 构建。
- 上述 CI 证明构建、自动化回归和原生测试通过；不代表已在 OPPO Find N2 真机安装模型、完成真实 E4B 推理或验证回答质量。设备级语义验收继续标记 DEVICE UNKNOWN。

### 30.2 Headless 工具结果自动解释

- `_executeHeadlessTool` 先执行原有参数校验、确定性业务函数、结果契约和参数匹配校验；只有状态为 `SUCCEEDED` 且 source IDs 非空时，结果才可进入自动解释。
- 本地模型状态明确 ready 时，助手自动调用现有 `_requestAssistantResultInterpretation`；模型未就绪时保留人工“AI总结解读”入口。
- 自动解释前先将当前对话中已经展示的真实执行结果恢复到本地模型上下文；内部解释提示不插入为用户消息，解释内容作为助手消息单独持久化。原业务结果的工具 ID、实际参数、执行状态和来源标识继续保留；解释轮有独立 TRACE，来源合并原业务来源与本次实际知识检索来源。
- Bazi 与 YunQi Headless 的针对性 widget tests 覆盖“执行结果 + 自动解释”两条消息及独立持久化；不改变排盘或五运六气计算函数。

### 30.3 Page Tool 结果回传与来源边界

- Typed `AssistantToolResult` 保留页面提供的原始 source IDs；成功状态、工具 ID 契约、参数回传匹配均通过后，且来源非空/模型 ready 时自动解释。
- 旧页面回传非空 String 时，统一包装为结果字段，并使用 `local-page-tool:<toolId>` 标记“本 App 注册页面的回传路径”。这是页面来源标识，不冒充 `local-engine`、`local-data` 或知识库条目。紫微旧页面回传测试验证该来源口径。
- 结果带显式请求参数但页面没有回传实际执行参数时，现有 `withArguments` 将状态置为 `UNKNOWN`；UNKNOWN 不进入自动解释。无返回、取消、失败、参数不匹配或 source IDs 缺失也不进入自动解释。
- 这只完成“页面结果返回后在助手对话中自动解释”，不等于 Page Tool 已改成后台 Headless 执行；用户仍需进入页面完成相应操作。

### 30.4 自动化验收与失败修正

- Branch validation `43417906260`（早期代码 head）SUCCESS；最终 PR head 的 `43418427885` SUCCESS。
- 最终 PR run `43418437453`、合并后 master runs `43419630906` 与 `43419630904` 全部 SUCCESS。
- 失败修正记录：
  - Bazi 测试仍断言旧手动按钮/旧 prompt；改为断言内部新 prompt 触发且不写成用户发言。
  - Headless 自动解释增加独立 persistence/finalRender TRACE；测试分别核对业务结果与解释消息，不再假定每个阶段只有一个事件。
  - Typed Page Tool mock 自己提供 `local-engine:page-tool-test`；测试保留原始来源，不误判为 legacy String 页面的 `local-page-tool`。
  - 紫微页面旧字符串回传没有底层 engine source ID；代码新增页面路由级 provenance，明确不伪装成 engine 来源。
- PR 最终全量 CI 和合并后 master workflows 均通过；Find N2 真机模型语义不由 CI 代替。

### 30.5 能力状态与冻结

| 领域 | 当前状态 | 仍未完成 |
|---|---|---|
| Headless 结果自动解释 | CODE + TEST + PR CI + master CI PASS | Find N2 实际 E4B 输出语义、速度、来源一致性仍 DEVICE UNKNOWN |
| Page Tool 回传后自动解释 | CODE + TEST + PR CI + master CI PASS | 页面操作仍由用户完成；未批量转换为 Headless |
| 学习助手知识综合 | 继续复用现有本地检索和解释链 | 黄金用例设备级语义验收未完成 |
| 问诊结构化结果解释 | 已有用户主动解释入口；来源标识补齐见第 31 节 | 自由文本问诊自动抽取仍受红旗门禁阻断 |
| 自由文本问诊 | PARTIAL / BLOCKED BY RED-FLAG GATE | 医学审核的红旗 detector、阈值/例外、处置文案及 Flutter/Native 全入口前置拦截证据未齐 |
| 工具覆盖 | 24 项注册工具，3 项 Headless：yunqi/almanac/bazi | 其余工具仅在有纯确定性函数、明确用户场景及独立验收时逐项迁移 |

- 不重复审核已审核知识库，不修改排盘、剂量计算、DiagnosticEngine 或问诊十问。
- 不把 AI 解释写成诊断结论，不让 AI 生成业务事实或修正 App 结果。
- 不新增 Agent/DAG、第二套 Orchestrator、云 API、向量数据库；不批量迁移 Page Tool。

## 31. 2026-11-13 PR #137：结构化问诊结果解释的 DiagnosticEngine 来源追溯

### 31.1 主线基线与集成终态

- 集成前 master 基线：`9fa7f400170569ba6c6b57728c5d26f486b98885`（PR #136 合并后）。
- 独立分支：`work/p4-diagnostic-result-provenance-2026-11-13`；最终 PR head：`2829595ed74d4fe7871831f6938d175b6ffd1ea3`。
- Branch validation run `43421461053`：SUCCESS。
- PR #137 全量 workflow run `43421508491`：SUCCESS；Flutter regression job `131872388262` 和 Android arm64 CI verification job `131874363872` 均 SUCCESS。
- PR #137 已 squash 合并，merge commit / 当前 master：`1bea32a1a81d2a776ddbb6ca7f325b7e6667045d`。
- 合并后 master workflow：Flutter tests run `43427610792` 与 Flutter Quality Gate run `43427610691` 均 SUCCESS，且均对应 merge SHA `1bea32a1a81d2a776ddbb6ca7f325b7e6667045d`；Flutter regression、Android arm64 APK/ABI、Native unit tests 和 Quality Gate 均已完成。此前记录的 IN_PROGRESS 是当时的观察快照，现以 workflow 终态为准。

### 31.2 本次窄范围改动

- 结构化问诊完成并生成非空 `DiagnosisResult` 时，现有结果解释入口将来源标记为 `local-engine:diagnostic-engine`，明确它是 App 确定性规则引擎来源，不冒充知识库条目。
- 用户点击现有“AI解读辨证结果”时，调用既有解释 helper，并把引擎 source ID 传入结果解释 TRACE 和助手消息 metadata；本轮知识检索返回的 `neijing:*` 来源继续与引擎来源合并，不覆盖或丢弃任何一侧。
- 解释提示明确只解释 App 已返回结果，不重新辨证、不补造缺项，不生成个体处方、药物或剂量建议；原结果中的处方字段仅可按原文引用，不得增删改。
- 不改变 `TcmInterviewAdapter`、`DiagnosticEngine`、问诊十问、辨证规则、知识库内容或结果计算；不新增模型调用，也不自动启动问诊解释。

### 31.3 针对性验收和边界

- changed widget test 验证：结果解释消息 metadata 同时保留 `local-engine:diagnostic-engine` 和本轮实际检索到的 `neijing:*` 来源；解释仍处于问诊助手上下文。
- 上一版测试误将来源断言为“只能有一个引擎来源”，但实际知识检索按设计返回了多条 `neijing:*` 引用；已修正为分别断言引擎来源与知识来源均存在。这不是生产代码失败。
- 该改动只是来源追溯，不等于自由文本问诊的理解、澄清或后台规则执行已经完成；也不将现有手动解释按钮改为自动模型调用。
- 自由文本健康叙述仍保持 PARTIAL / BLOCKED BY RED-FLAG GATE；没有经过医学审核的 detector 规则、阈值、例外、处置文案及全入口模型调用前拦截证据，不扩大健康数据进入 E4B 的范围。



### 31.4 主线集成后的验收范围

- PR branch validation、PR 全量 Flutter regression 和 Android arm64/Native CI 均已通过；PR 已合并到 master。
- 合并后 master 的 Flutter tests run `43427610792` 与 Quality Gate run `43427610691` 均已 SUCCESS；后者包含 Android Native unit tests 与 Find N2 arm64 CI APK 构建、ABI 校验。该结果仍只是 CI 构建/自动化证据，不是 OPPO Find N2 真机 E4B 运行证据。
- 本次集成没有在 OPPO Find N2 真机运行 E4B；真机推理质量、GPU/CPU fallback、多媒体多轮和中断恢复 TRACE 仍 DEVICE UNKNOWN。

### 31.5 下一步收尾顺序

1. **B 红旗门禁与自然语言问诊**：唯一允许的下一步是取得医学审核后的 detector 规则、阈值、否定/历史/他人/知识提问处理及处置文案，然后覆盖 Flutter/Native 所有模型入口；完成前不接自由文本症状抽取，不把 REVIEW_REQUIRED 默认放行。
2. **A/F Find N2 真机验收**：用合成/非敏感数据跑 GPU 与 CPU、文本/图片/语音、多轮和 Activity/进程恢复；记录设备、Android、App SHA、模型版本、backend、轮次和 TRACE。CI APK 不替代实机验收。
3. **E 数据清理实机闭环**：复核合并 Manifest 后，在清除全部 AI 数据后重启验证会话、问诊快照、附件原件、缩略图与孤儿文件不可恢复；不把静态测试写成重启验证。
4. **C 来源缺失保持事实状态**：12 条规则 conditionKey 已与 manifest 一一对应；其中 2 条 UNVERIFIED/MISSING 没有可追溯条文或医案来源，继续保留 MISSING，不补造条号、出处或方剂。83 条普通学习讲稿不重复做纸本校勘。

- 冻结：不修改业务辨证/排盘/剂量计算规则，不把 AI 推断作为诊断，不重复审核已有知识库，不批量迁移 Page Tool，不新增 Agent/DAG、云 API 或第二套 Orchestrator。


## 32. 2026-11-13 PR #139：Page Tool 结果持久化失败可见性

### 32.1 基线、变更与集成

- 基线 master：`cb7f2e8fd7fc597f2bafc725e369290ca78bbe34`。
- 独立分支：`work/p4-tool-result-persistence-visible-2026-11-13`；最终 PR head：`19cd6d98bf22c946820f8ee8aabf372682265bca`。
- PR #139 已 squash 合并；merge commit / 当前 master：`04de8e52abdc88d3c6f99d4b0db836721564acf4`。
- 只修改 `lib/screens/local_ai_interview_screen.dart` 和 `test/local_ai_interview_screen_test.dart`；不改工具计算、参数 schema、source IDs、结果契约或模型解释规则。

### 32.2 修复内容

- `LocalAiInterviewScreen._openTool()` 已通过结果/参数契约的 Page Tool 结果，在独立 SQLite 消息保存失败或会话不可用时，原先只有 `debugPrint`，用户看不到历史保存失败。
- 现在当前对话继续显示真实业务结果，同时显示明确的持久化提示：会话不可用时提示未能写入历史；写入异常时提示保存状态 UNKNOWN，并提示离开前先复制结果、核对历史记录。
- 工具执行成功与结果校验成功不被回写成失败；但 SQLite 的 `persistence` / `persistedState` 仍保持原有 `UNKNOWN`。不因写入异常自动重新执行 Page Tool，避免把“执行状态未知/可能已提交”当作安全重试。
- 用户仍可看到本轮真实结果；若保存未确认，不宣称历史已完整持久化。

### 32.3 针对性故障注入与 CI

- 新增单条 `saveAssistantMessage` 故障注入；测试先保存原始请求，再令工具结果消息写入抛错。
- Widget test 验证：工具结果仍在当前对话可见；界面出现“历史保存状态未知”和“不自动重跑”提示；持久化存储中不伪报工具结果已保存；业务结果只返回一次；TRACE 的 `persistence` 与 `persistedState` 均为 `UNKNOWN`。
- Branch validation run `43432527658`：SUCCESS（静态分析 + changed tests）。
- PR #139 full workflow run `43432900614`：SUCCESS；Flutter regression job `131910595578` SUCCESS，Android arm64 CI job `131912798580` SUCCESS。Android job 完成 arm64 Debug APK 构建、merged backup Manifest、ABI/SHA-256、Native unit tests、JUnit XML 校验及报告上传。
- PR #139 已合并；合并后 master runs：Flutter tests `43434084780`、Flutter Quality Gate `43434084865`。本次文档更新时两条仍 IN_PROGRESS；不得用 PR CI 代替 merge SHA 的 post-merge 终态。

### 32.4 D-03 缺口状态更新

- 专项审计第 8.3 节第 7 项“Page Tool 结果写入失败仅 debugPrint、无 UI 可见状态”已由 PR #139 关闭：CODE + 故障注入 TEST + PR Flutter/Android CI PASS。
- 这项修复不是 Headless 迁移，不改变 Page Tool 仍由用户完成页面操作的事实；也不证明 23 个 Page Tool 均已真实执行。
- 当前 24 项注册能力中仍只有 `yunqi / almanac / bazi` 具备 Headless executor；不为数量增加工具适配器。
- 后续只保留有证据的问题：逐项核实工具的实际参数、执行结果来源和取消/失败语义；不得将页面打开或旧式 String 回传一概视为已验证的 Headless Capability。

### 32.5 未完成项与冻结

1. 自由文本问诊：仍 BLOCKED BY RED-FLAG GATE。医学审核后的 detector、阈值/例外/处置文案和 Flutter/Native 全入口前置拦截未齐之前，不启用症状自由文本抽取，不将 REVIEW_REQUIRED 默认放行。
2. Find N2 真机：E4B 真实语义、GPU/CPU 多轮、图片/语音和 Activity/进程恢复 TRACE 仍 DEVICE UNKNOWN；CI APK 不替代真机。
3. 数据清理：清除后完全退出/重启并核对数据库、附件、缩略图和孤儿文件是否不可恢复，仍需真机证据；共享 SQLite 备份边界和外部副本不得写成已清除。
4. 经典来源：两条无可追溯来源的规则继续 MISSING；不补造条号、出处或方剂，普通学习讲稿不重复纸本校勘。

- 冻结：不修改 DiagnosticEngine、问诊十问、排盘/剂量/民俗计算；不新增第二套 Orchestrator、Agent/DAG、云 API 或向量数据库；不批量迁移 Page Tool；不重复审核已经审核的知识库。

## 33. 2026-11-13 PR #141：梅花易数数字起卦对话内 Headless 执行

### 33.1 基线、范围与集成

- 集成前 master：`cdc6d7bb60c7d7b60c4e3cb96f340ae0d019be13`。
- 独立分支：`work/p4-meihua-number-headless-2026-11-13`；最终 PR head：`7173e994958b40a6bffcd3d52f0442a09ffc8e70`。
- PR #141 已 squash 合并；merge commit / 当前 master：`996e019412f1baf8e4896b86cf607a986214525e`。
- 仅涉及 8 个文件：工具注册、对话编排、统一助手入口、新增 `MeihuaToolExecutor`，以及对应 executor/router/orchestrator/widget tests。未改梅花算法实现、卦爻本地数据或起卦规则。
- 本切片只将**数字起卦**从页面操作改为统一助手对话内 Headless 执行；时间起卦与随机起卦继续使用原 Page Tool 页面，不计为 Headless。

### 33.2 交互与确定性执行边界

- 助手只从用户明确提供的数字中提取第一数、第二数；两个数字都是必要参数。缺项时在当前对话追问，可跨轮补齐并从历史恢复未完成参数；不从生日、日期或其他无关文本推断起卦数字。
- 日期是可选上下文。两个数字明确且没有另给日期时，执行器使用设备本地当天日期，并在结构化结果中回显；显式公历/相对日期按确定性解析；不支持的农历日期进入澄清，不暗中猜测或换算。
- `MeihuaToolExecutor` 只做参数边界校验、日期/农历月上下文准备、调用既有 `computeMeihuaByNumber`、结构化结果封装和来源标识。卦象、动爻、互卦及变卦仍由 App 现有确定性函数产生。
- 只有 Headless 执行成功、请求参数匹配、结果契约通过且来源非空，才进入现有解释链。模型未就绪、参数不完整、结果 UNKNOWN/失败或契约失败时，不生成事实性解释。
- 时间/随机方法明确走原页面路由；由页面采集它们自己的输入，不被数字 Headless 的 first/second 必填校验拦截，并以 `PAGE_OWNS_METHOD_INPUT` 记录相应 TRACE 状态。
- 简单数字输入采用确定性槽位解析，不为体现 AI 能力而额外调用 E4B；复杂歧义仍按现有受约束澄清路径处理。

### 33.3 针对性验收与 PR CI

- 最终分支 validation run `43440528168`：SUCCESS；静态分析与 changed tests / test-pairing 检查均通过。
- PR #141 全量 workflow run `43440833538`：SUCCESS；Flutter regression job `131937690657` 与 Android arm64 CI verification job `131940462857` 均 SUCCESS。
- Flutter job 完成全量 Dart/Flutter regression、local AI contract tests、助手历史恢复、问诊快照、工具参数/重试、知识引用、检索 golden snapshot 和 legacy ChatScreen audit。
- Android job 完成 arm64 Debug CI APK 构建、merged backup Manifest 验证、ABI/SHA-256 校验、Native unit tests、JUnit XML 验证及报告上传。
- 可复核的 CI artifacts：`android-arm64-ci-debug-abi-evidence`（artifact `14045987493`）、`android-unit-test-reports`（artifact `14044624749`）。这些是 CI 构建证据，不是 Find N2 真机运行证据。
- PR #141 没有 review thread 或未解决 review comment；最终 head 与合并时 expected head 一致。

### 33.4 集成后主线 CI

- 合并后 master workflow 对应 merge SHA `996e019412f1baf8e4896b86cf607a986214525e`：
  - Flutter tests run `43442279739`；
  - Flutter Quality Gate run `43442277653`。
- 本台账更新时，两条 post-merge workflow 均仍为 `IN_PROGRESS`：Flutter full regression 正在 `Run full regression suite`；Quality Gate 已通过静态分析及 history-resume 专项回归，完整 Dart test suite 仍在运行。**不得把 PR CI 的 SUCCESS 折算成这两条 master workflow 的 PASS。**
- 后续必须继续复核这两个 run 的终态，并只按同一 merge SHA 的实际结果更新主线状态。

### 33.5 Capability 状态与剩余事项

| 项目 | PR #141 集成后状态 | 边界 / 剩余验收 |
|---|---|---|
| 注册工具 | 25 项 | 仅增加本项数字起卦能力，不以覆盖数量为目标 |
| Headless executor | 4 项：`yunqi / almanac / bazi / meihua` | 其他 Page Tool 仍逐项审计，不批量迁移 |
| 梅花数字起卦 | CODE + TEST + targeted validation + PR Flutter/Android CI PASS | Find N2 真实 E4B 语义与运行性能仍 DEVICE UNKNOWN |
| 梅花时间/随机起卦 | 保留 Page Tool | 由原页面采集时间/随机输入，不归类为 Headless |
| 自由文本问诊 | PARTIAL / BLOCKED BY RED-FLAG GATE | 医学审核 detector、阈值/例外/处置文案和 Flutter/Native 全入口前置拦截未齐 |
| Find N2 真机 | DEVICE UNKNOWN | GPU/CPU、多媒体、多轮、Activity/进程恢复与真实 E4B TRACE 仍需设备证据 |
| AI 数据清除 | PARTIAL / DEVICE UNKNOWN | 清除后重启，验证会话、问诊快照、附件、缩略图和孤儿文件不可恢复 |

- 继续遵守：AI 理解/澄清/解释，App 确定性执行；没有校验的结果不得交给 AI 作为事实；AI 解释不得变成新的卦象或业务计算。
- 不修改 DiagnosticEngine、问诊十问、排盘或剂量规则；不重复审核已有医学知识库；不新增第二套 Orchestrator、Agent/DAG、云 API 或向量数据库。
- 两条无可追溯经典来源的规则继续保持 MISSING，不补造条号、出处或方剂；83 条普通学习讲稿不重复做纸本校勘。


---

## 34. 2026-11-14 PR #144/#145/#146 集成及当前执行状态

### 34.1 集成基线和 PR 证据

- 本节基线：`master @ 67bb3597e9abb411627545a8e2a3b25105633c52`。
- PR #144「称骨对话内执行」：最终 head `e0d8eddc9155ffd5dd8c670e3db6eedaba26ffe2`，merge commit `34906712b42c78a4e6ff5e60172ae9517d16d657`；PR workflow `43458542859` 的 Flutter regression 与 Android arm64/Native job 均 SUCCESS。
- PR #145「黄帝四季歌对话内执行」：最终 head `8f9ffb1816f48cfbc0b9234f8248322e93720052`，merge commit `d328afbd6d346ba9cfbf06fe289020fc79e86186`；PR workflow `43543965618` 的 Flutter regression 与 Android arm64/Native job均 SUCCESS。
- PR #146「规则问诊结果自动解释」：最终 head `a42af20a29fe6f5c64bf1cf5afe32b57716bc061b`，merge commit / 当前 master `67bb3597e9abb411627545a8e2a3b25105633c52`；独立 Branch validation `43547647496` SUCCESS；PR workflow `43547653711` 中 Flutter regression job `132302637020`、Android arm64/Native job `132303970143` 均 SUCCESS。PR 内 Branch validation job 为 SKIPPED，独立 push run 才是该项验证证据。
- PR #146 Android CI 已完成 arm64 Debug APK、merged backup Manifest、ABI/SHA-256、Android Native unit tests、JUnit XML 与 evidence artifact 检查。APK 证据不代表 Find N2 真机运行。

### 34.2 PR #146 的行为边界

- 只有现有 `DiagnosticEngine` 产生 typed `DiagnosisResult`，问诊消息和 completed task snapshot 已成功持久化、可见对话上下文已成功恢复、本地模型状态为 ready 且 source ID 可用时，才自动请求 AI 解释。
- 自动解释使用 `local-engine:diagnostic-engine` 标识业务结果来源；prompt 只允许总结/解释现有字段和检索上下文，不重新辨证、不增加规则结论、不补造缺失字段、不生成个体处方/药物/剂量建议。
- 历史结果保留显式手动解释入口；未完成问诊、结果为空、持久化失败、上下文恢复失败或模型未就绪时不触发解释。
- 该改动只修改助手编排与 widget test；未修改 `DiagnosticEngine`、`DiagnosticRules`、剂量/排盘业务计算或既有知识库内容。
- 这不是自由文本问诊的交付：现有十问/规则追问流程仍在。用户提出自然语言症状后由 AI 自动识别缺项、只追问必要信息、后台组合规则问诊的目标仍未完成。

### 34.3 D 工作流当前能力基数

- `AssistantToolRouter` 有 24 个定义：23 个页面工具入口和 1 个 `structured_diagnosis` 特殊内联流程。
- 页面入口中 6 项配置 Headless executor：`yunqi`、`almanac`、`bazi`、`meihua`、`chenggu`、`huangdi_siji`；其余 17 项为 Page-only。
- Page Tool 可以保留页面 builder，同时也具有 Headless executor；数量不能重复累计。只有实际执行且参数、结果契约、来源和消息回传均验证成功，才记为 Executed。
- 下一项候选是紫微斗数 `ziwei`：当前仅有页面入口，既有 `ziwei_engine.dart` 提供确定性排盘函数。实施前需要先对照原页面的时间处理、子时口径、地点经纬度、真太阳时和设置读取建立行为基线；不得复制算法或使用样例默认值。该切片不得与其它分支同时修改统一助手入口文件。

### 34.4 A-G 状态与后续顺序

| 工作流 | 当前状态 | 下一项最小工作 |
|---|---|---|
| A Native 多轮/生命周期 | PARTIAL / DEVICE UNKNOWN | 保持只修复有复现证据的 CI/自动化问题；Find N2 GPU/CPU、多媒体、Activity/进程恢复至少 20 轮记录仍需设备 |
| B 红旗安全 | PARTIAL / RELEASE BLOCKED | 不编造自然语言 detector；等待医学审核版本、阈值/例外/处置文案和产品决策；在此之前不开放症状自由文本抽取或自动模型诊断 |
| C 检索来源 | PARTIAL | 保留既有黄金快照；书目 locator/纸本底本缺失独立列出，不重复审核已审核知识库内容 |
| D 确定性工具 | PARTIAL | 在紫微工具上先做页面行为基线，再抽一个最小 Headless executor；其余 Page-only 不批量迁移 |
| E 数据保护 | PARTIAL / DEVICE UNKNOWN | 合并 Manifest 与 CI 检查已通过；完成清除全部 AI 数据后的强停/重启不可恢复验证及共享 DB/附件边界核验 |
| F TRACE | PARTIAL / DEVICE UNKNOWN | 自动解释沿用既有结果来源 metadata；设备真实 TRACE 与失败轮次/恢复链仍需核验 |
| G 文档治理 | IN_PROGRESS | 当前分支同步 inventory、audit report 与本台账；合并后再记录 master 文档提交及对应 post-merge CI |

### 34.5 当前 master CI

- merge SHA `67bb3597e9abb411627545a8e2a3b25105633c52` 的 Flutter tests run `43548507345` 与 Flutter Quality Gate run `43548507387` 均 SUCCESS，且两条 run 的 head_sha 均匹配该 merge SHA。
- PR #146 的 Flutter regression、Android arm64/Manifest/Native CI 已 SUCCESS；不能替代 merge SHA 的 post-merge 两条工作流。
- 后续在合并文档 PR 前后分别复核以上 run；只有同一 SHA 对应的终态 SUCCESS 才能记为 master CI PASS。

### 34.6 冻结项

- 不改 DiagnosticEngine、DiagnosticRules、问诊十问、排盘算法、剂量换算和民俗计算规则。
- 不重复审核已经完成医学审核的知识库。
- 不在缺少医学审核 detector 时启用自由文本症状抽取；不把 `REVIEW_REQUIRED/UNKNOWN` 视为安全放行。
- 不新增第二套 Orchestrator、Agent/DAG、云 API、向量数据库或批量 Page Tool 迁移。

---

## 35. 2026-11-14 PR #147/#148/#149 集成与当前 master 状态

### 35.1 当前主线基线

- 当前 master：`8e44e0c7f6f58249e2adc55fbec1afb37610954f`。
- PR #147 文档刷新已合并；只更新执行台账、能力盘点和审计报告，规范性约束文件 `docs/ai-capability-audit.md` 未修改。
- PR #148 紫微 Headless 对话执行已合并，merge commit `fd41842e5042a2678dfb68fb40a1d528fb4eee7f`。
- PR #149 节气知识 Headless 对话执行已合并，最终 PR head `26aabe3fc43eb21a943189fea995a82b36465f12`，merge commit / 当前 master `8e44e0c7f6f58249e2adc55fbec1afb37610954f`。

### 35.2 PR #148/#149 交付与边界

- PR #148 复用现有紫微引擎、结果格式化、城市坐标目录和当前设置；要求公历日期、当地钟表时间、性别和唯一出生地；无默认生日/性别/经纬度，农历日期不被误读为公历。只将经过参数/结果/sourceIds 校验的本地计算结果交给 AI 解释，不改 `ziwei_engine.dart`。
- PR #149 复用 `solar_term_service.dart` 与 `solar_term_knowledge.json`；单一明确节气查询走确定性提取，明确请求当前节气则读取 App 当前服务，泛化或多节气歧义先澄清。只将原服务/资产返回的结构化字段和 sourceIds 交给 AI 解释；未增加新天文计算、养生规则、个体诊断或用药内容。
- 两项均保留原页面入口作为兼容路径，但统一助手在明确满足参数时可在当前对话后台执行。打开页面不计为 Headless 执行。
- Headless 共用现有 `_executeHeadlessTool` 结果契约/持久化/自动解释路径；模型只总结已执行的 App 结果，业务计算仍由原代码执行。

### 35.3 CI 与证据

- PR #148 最终 head `42543f914f3f18cd8c8a011846b5f395cc949656`：Flutter full regression run `43551889499` SUCCESS；Android arm64/Manifest/ABI/Native tests 与 evidence artifacts SUCCESS；分支验证 push run `43551885608` SUCCESS。
- PR #149 最终 head `26aabe3fc43eb21a943189fea995a82b36465f12`：Flutter full regression job `132320970943` SUCCESS；Android arm64 job `132322096941` SUCCESS，含 Debug APK、merged backup Manifest、ABI/SHA-256、Native unit tests、JUnit XML、两份 Android artifacts 上传；分支验证 push run `43553278374` SUCCESS。
- PR #149 artifacts：`android-unit-test-reports` id `14097701587`、`android-arm64-ci-debug-abi-evidence` id `14097232618`、`ai-retrieval-golden-snapshot` id `14096004897`。
- merge SHA `8e44e0c7f6f58249e2adc55fbec1afb37610954f` 的 master Flutter tests run `43554222428` 仍 IN_PROGRESS（full regression job `132323303067`）；重复触发的 run `43554273400` 已被并发策略 CANCELLED；Flutter Quality Gate run `43554222553` 仍 IN_PROGRESS。**不能把 PR CI 的 SUCCESS 折算成 master post-merge PASS。**后续按相同 SHA 复核有效 run `43554222428` 与 `43554222553` 终态。

### 35.4 D：当前工具能力分层

- `AssistantToolRouter` 共 24 个定义：23 个常规页面工具入口 + 1 个特殊处理的 `structured_diagnosis` 内联问诊流程。
- 23 个页面工具入口中 8 项 Headless：`yunqi`、`almanac`、`bazi`、`meihua`、`chenggu`、`huangdi_siji`、`ziwei`、`solar_terms`；15 项仍 Page-only。
- `structured_diagnosis` 不计入通用 Headless。Page builder 与 Headless executor 可并存，不能重复计数。
- 余下工具逐项审计后再决定是否适配。优先选择能复用确定性函数、有现成数据/来源、输入槽位和行为边界清晰的低风险候选；不为数量而批量迁移。

### 35.5 A-G 状态与后续顺序

| 工作流 | 当前状态 | 后续最小任务 / 门槛 |
|---|---|---|
| A Native 多轮与生命周期 | PARTIAL / DEVICE UNKNOWN | Find N2 GPU/CPU、多媒体、Activity/进程中断恢复与真实 TRACE；CI APK 不替代真机 |
| B 全模式红旗安全 | PARTIAL / RELEASE BLOCKED | 等待具备医学背景人员审核的自然语言 detector 版本、规则范围、阈值/例外/处置文案；并验证 Flutter/Native 所有模型入口调用前覆盖。未取得审核材料前不开放自由文本症状抽取，不把 REVIEW_REQUIRED/UNKNOWN 当 CLEAR |
| C 知识检索与来源身份 | PARTIAL | 已审核知识库不重复审核；继续补书目 locator、底本版本、卷页/原文身份缺失项 |
| D Headless 能力 | PARTIAL（8 Headless / 15 Page-only） | 逐项建立页面行为基线；下一项只有在能复用原确定性计算、输入边界明确且结果有来源时才实施 |
| E 数据保护 | PARTIAL / DEVICE UNKNOWN | 在 Find N2 清除全部 AI 数据后强停/重启，验证 DB/附件/缩略图/孤儿文件不可恢复；共享备份副本边界需明确 |
| F TRACE | PARTIAL / DEVICE UNKNOWN | 完成 Find N2 端到端真实 TRACE，覆盖输入、执行状态、来源、持久化、模型解释和恢复 |
| G 文档治理 | IN_PROGRESS | 本分支更新 inventory/audit report/ledger；合并后核对文档 PR 和对应 master CI |

### 35.6 冻结项

- 不修改 DiagnosticEngine、DiagnosticRules、问诊十问、八字/紫微/梅花/节气确定性算法和剂量换算规则。
- 不重复审核已经医学审核通过的知识库内容；自然语言红旗 detector 与知识内容审核是不同对象。
- 不在缺少医学审核 detector 时启用自由文本症状问诊，不以模型自我判断代替红旗前置检查。
- 不新增第二套 Orchestrator、Agent/DAG、云 API、向量数据库，不批量迁移 Page Tool。


---

## 36. 2026-11-14 PR #151 小六壬 Headless 集成与当前主线状态

### 36.1 主线与变更

- PR #151 最终 head：`eda34a85d917e58ac2afc8fe255d3f4349a8b4ac`。
- merge commit / 当前 master：`3915a404200ed8721fbc7715261c5b5e7ac592f0`。
- 新增 `XiaoliurenToolExecutor`，复用现有 `LunarDate.fromSolar`、`computeXiaoliuren` 和 `xiaoliurenVerse`；没有修改原页面或小六壬计算规则。
- 小六壬必须明确收集公历日期、一个地支时辰、以及 `common`（通行掌诀）或 `duoneng`（《多能鄙事》卷八）口径。缺参、多日期/时辰、双口径冲突、农历输入和非法值均先澄清或拒绝执行；不默认算法口径。
- 对话状态通过现有 assistant message metadata 持久化并可跨轮/历史恢复；支持明确取消。完整参数通过校验并由 App 纯函数成功执行、结果契约及 sourceIds 校验后，才将真实结果交给 AI 解释。用户不需要跳转小六壬页面。
- 未改问诊引擎、排盘引擎、剂量计算、医学知识库或 RedFlagGate。

### 36.2 自动化验收证据

- 分支验证 push run `43560093070` SUCCESS：静态分析与 changed-tests/test pairing 均通过。
- PR workflow `43560097611` SUCCESS：Flutter full regression job `132341891873` SUCCESS；Android arm64/Native job `132342897892` SUCCESS。
- Android job 已完成 arm64 Debug APK、merged backup Manifest、ABI/SHA-256、Native unit tests、JUnit XML 与 evidence artifacts 上传。
- merge SHA `3915a404200ed8721fbc7715261c5b5e7ac592f0` 的 post-merge Flutter tests run `43560857686` 与 Flutter Quality Gate run `43560857654` 在本节写入时均 IN_PROGRESS。只有 head_sha 匹配且终态 SUCCESS 才能记作 master CI PASS。

### 36.3 D：当前能力分层

- `AssistantToolRouter` 24 项定义中，23 个页面工具入口有 9 项 Headless executor：`yunqi`、`almanac`、`bazi`、`xiaoliuren`、`meihua`、`chenggu`、`huangdi_siji`、`ziwei`、`solar_terms`；14 项仍为 Page-only。
- `structured_diagnosis` 为原有确定性问诊控制器内联流程，不计入通用 Headless。Page builder 可以保留，但页面导航不构成业务执行证据。
- 下一项候选为 `yijing`。既有 `YiJingEngine` 有数字、当前时间、手动选卦、铜钱四种计算方式；实施前需锁定各自参数与回放契约，随机投掷只能由 App 生成并持久化真实六次结果，不能让模型伪造随机值。

### 36.4 A-G 未关闭状态

| 工作流 | 当前状态 | 下一项最小任务 |
|---|---|---|
| A 本地模型多轮/生命周期 | PARTIAL / DEVICE UNKNOWN | Find N2 E4B GPU/CPU、图片/语音、Activity/进程恢复实测及真实 TRACE |
| B 红旗安全 | PARTIAL / RELEASE BLOCKED | 等待医学审核 detector、版本、阈值/例外/处置文案和全生产入口调用前覆盖证据；不重复审核已审核知识库，不自行编造 detector |
| C 知识来源 | PARTIAL | 补书目 locator、底本版本、卷页/原文身份；不重复审核医学内容 |
| D Headless 工具 | PARTIAL（9 Headless / 14 Page-only） | 先对 Yijing 四种起卦模式建立行为基线，再选最小实现；不批量迁移 |
| E 数据保护 | PARTIAL / DEVICE UNKNOWN | Find N2 清除全部 AI 数据后强停/重启，核验 DB/附件/缩略图/孤儿文件不可恢复 |
| F TRACE | PARTIAL / DEVICE UNKNOWN | 真实设备端端到端 trace 覆盖输入、执行状态、sourceIds、持久化、解释与恢复 |
| G 文档治理 | IN_PROGRESS | 本文档 PR 合并后复核三份文档在 master 的最终内容和对应 CI |

### 36.5 冻结项

- 不改 `DiagnosticEngine`、`DiagnosticRules`、问诊十问、排盘/剂量/民俗确定性算法。
- 不重复审核已经完成医学审核的知识库内容。
- 红旗 detector 未经医学审核并覆盖所有生产模型入口前，不启用自由文本症状自动辨证；`REVIEW_REQUIRED/UNKNOWN` 不得当作 CLEAR。
- 不新增第二套 Orchestrator、Agent/DAG、云 API、向量数据库，不批量迁移 Page-only 工具。


---

## 37. 2026-11-14 PR #153：易经四种起卦模式对话内 Headless 集成

### 37.1 基线与合并

- PR #153：https://github.com/just2512/nihaixia-app/pull/153。
- 独立分支：`work/yijing-headless-4-modes-2026-11-14`。
- 最终 PR head：`18e9cd6feb97d65c4c36f18a84a47358b3483c17`。
- squash merge SHA / 当前 master：`59ca2a746d8dc4d29abb06f52697d02ce52a26df`。
- 规范性约束文件 `docs/ai-capability-audit.md` 未修改。

### 37.2 最小代码切片

- 新增 `YiJingToolExecutor`，调用原 `YiJingEngine.castByNumbers`、`castByTime`、`castManual`、`castByCoins`；原引擎与易经页面保持不变。
- 用户在助手对话内明确选择起卦方式；数字和手动模式按缺失槽位追问，可跨轮恢复，不跳转独立工具页面。
- 当前时间由 App 在执行边界读取并保存；铜钱六次投掷由 App 生成，持久化真实六爻值。新请求不接受外部伪造的时间/投掷值覆盖 App 输入；历史回看使用已保存参数，不重新随机。
- 单动爻模式按原引擎 `moving/movingTitle/movingText` 字段解释；铜钱多爻模式按 `movingLines/movingTitles/movingTexts` 读取，避免把单动爻误报为静卦。
- 工具结果携带 `local-engine:yijing`、`local-data:yijing-hexagrams`。缺参、混合方式、未声明字段和非法输入 fail closed；只有原引擎成功、参数与结果契约通过且来源 ID 齐全后，才进入对话解释链。

### 37.3 自动化验收证据

- Branch validation run `43563718624` SUCCESS：静态分析、changed tests 与 test pairing 通过。
- PR workflow `43563859567` SUCCESS：Flutter regression job `132353274615` SUCCESS；Android arm64 verification job `132354564040` SUCCESS。
- Android job 完成 arm64 Debug APK 构建、merged backup Manifest 检查、ABI/SHA-256、Native unit tests、JUnit XML 和 evidence artifacts 上传。
- merge SHA `59ca2a746d8dc4d29abb06f52697d02ce52a26df` 的 post-merge Flutter tests run `43564609205` 与 Flutter Quality Gate run `43564609235` 均已在相同 head_sha 上终态 SUCCESS。Flutter tests job 包含 Flutter regression 与 Android arm64 CI APK/Native tests；Quality Gate job 包含 Dart suite、Android Native unit tests 与 Find N2 arm64 Debug APK。
- CI arm64 APK/native tests 不能替代 OPPO Find N2 真机 E4B、GPU/CPU、多媒体、多轮、Activity/进程恢复和端到端 TRACE。

### 37.4 D 能力数量

- `AssistantToolRouter` 当前 24 个定义：23 个常规页面工具 + 1 个确定性问诊控制器内联的 `structured_diagnosis`。
- 23 个页面工具中 10 项配置 Headless executor：`yunqi / almanac / bazi / xiaoliuren / meihua / chenggu / huangdi_siji / ziwei / solar_terms / yijing`；13 项仍为 Page-only。
- `structured_diagnosis` 继续由原 `TcmInterviewConversationController` / `DiagnosticEngine` 内联执行，不计入通用 Headless 数量。
- “具备 Headless executor”不等于已经在 Find N2 完成真实设备场景验收；每次真实执行仍需保留工具参数、结果状态、sourceIds、TRACE 与持久化证据。

### 37.5 剩余工作与冻结边界

1. B 红旗安全仍 PARTIAL / RELEASE BLOCKED：等待医学审核的自然语言 detector 版本、审核记录、阈值/例外/处置文案，以及 Flutter/Native 所有模型调用入口前的 fail-closed 覆盖证据。不得自行编造 detector 规则；`REVIEW_REQUIRED/UNKNOWN` 不得作为 CLEAR。
2. 用户要求的自由文本问诊闭环仍未完成：自由描述理解、仅追问十问必要缺项、后台调用原确定性规则、解释真实结果。红旗安全门禁未满足前不得启用自动症状辨证。既有已审核知识库内容不重复审核。
3. A/E/F 仍需 OPPO Find N2 真机证据：E4B GPU/CPU、多轮文字/图片/语音、Activity/进程中断恢复、清除全部 AI 数据后强停/重启不可恢复、真实端到端 TRACE。
4. C 只补书目 locator、底本版本、卷页/原文身份缺口；不重做已审核医学知识库内容审核。
5. D 剩余 13 个 Page-only 工具先做确定性函数、输入边界、结果来源和行为基线审计；只对具备完整前置条件的单项能力开独立小分支，不批量迁移。

- 冻结：不修改 `DiagnosticEngine`、`DiagnosticRules`、问诊十问、剂量计算及其他已存在排盘/民俗算法；不伪造业务结果；不新增第二套 Orchestrator、Agent/DAG、云 API、向量数据库。


---

## 38. 2026-11-14 PR #156：子午流注在统一助手对话内 Headless 执行

### 38.1 基线与合并

- PR #156：https://github.com/just2512/nihaixia-app/pull/156。
- 独立分支：`work/ziwuliuzhu-headless-in-chat-2026-11-14`。
- PR 最终 head：`86c7398cb5635c7387182c6582a3bbe638a0c410`。
- squash merge SHA / 当前 master 基线：`aed6c4b0c3b7684a437b61253c16fd495e6ab717`。
- 本次只修改工具路由、对话参数恢复、子午流注共享计算服务/执行器及对应回归测试；规范性约束文件 `docs/ai-capability-audit.md` 未修改。

### 38.2 最小实现

- 新增 `ZiWuLiuZhuCalculationService`，把页面原有纳子、纳甲、五门十变、本穴等结果组合和参考映射收敛为页面与助手共用的确定性服务；页面不再维护另一套表。
- 新增 `ZiWuLiuZhuToolExecutor`，调用共享服务并复用原 `ziwuliuzhu_engine.dart`；未修改干支、纳子、纳甲、开穴、穴位或其他既有算法。
- `ziwu_liuzhu` 增加 Headless executor，同时保留原页面 builder。用户在统一助手对话提出需求，日期和时刻缺失时由当前对话澄清；明确日期但缺时刻不会静默补成当天当前时刻。
- 用户未指定日期/时刻时，沿用原页面的“按设备当前本地时间计算”语义，并在对话回复中明示；该时间由 App 在执行边界读取，不接受模型或外部调用者传入的 `at` 覆盖。明确日期与时刻则组合为本地时间；拒绝时区偏移、无效日期、无效时刻、日期/时刻不匹配及未声明参数。
- 待补参数随现有 assistant message metadata 跨轮保存，可从历史恢复；完成后使用原计算结果，不要求用户跳转时辰开穴页面。
- 成功结果携带 `local-engine:ziwuliuzhu`、`local-data:ziwuliuzhu-reference-tables`；只有执行成功且 toolId、arguments、status、result/sourceIds 契约校验通过后才进入现有 AI 解释链。
- 结果明确说明默认经纬度、子时换日和未启用真太阳时；说明该结果属于传统时辰开穴计算资料，不构成疾病诊断、针刺处方或个体治疗建议。

### 38.3 自动化验收证据

- Branch validation push run `43575671526` SUCCESS，head 为 PR 最终 head `86c7398`。
- PR workflow `43575673793` SUCCESS：Flutter 全量回归 job `132389779409` SUCCESS；Android arm64 verification job `132390872014` SUCCESS。
- Flutter regression 覆盖静态分析、局部契约/路由/恢复/知识检索回归与完整 `flutter test --no-pub`。
- Android job 完成 arm64 Debug APK、merged backup Manifest、ABI/SHA-256、Native unit tests、JUnit XML 和 evidence artifact 上传。
- PR artifacts：`android-arm64-ci-debug-abi-evidence` id `14106526485`；`android-unit-test-reports` id `14106930205`；`ai-retrieval-golden-snapshot` id `14106108282`。
- merge SHA `aed6c4b` 的 post-merge Flutter tests run `43576475144` 与 Flutter Quality Gate run `43576475147` 在本节编写时均为 IN_PROGRESS；只有 head_sha 与 merge SHA 一致且终态 SUCCESS 后才记录 master CI PASS。PR CI SUCCESS 不替代 post-merge master CI。

### 38.4 D：当前 Headless / Page-only 能力分层

- `AssistantToolRouter` 共 24 个定义：23 个常规页面工具入口 + 1 个由确定性问诊控制器内联执行的 `structured_diagnosis`。
- 23 个页面工具入口中 13 项配置 Headless executor：`yunqi`、`almanac`、`bazi`、`xiaoliuren`、`meihua`、`chenggu`、`huangdi_siji`、`ziwei`、`solar_terms`、`yijing`、`dosage`、`ziwu_liuzhu`、`dream`；10 项仍为 Page-only：`guji_library`、`knowledge_hub`、`medical_cases`、`diagnosis_history`、`critical_illness`、`yuxiaji_omen`、`guansha`、`sanshan_lingqian`、`shousheng_debt`、`saved_charts`。
- `structured_diagnosis` 继续由 `TcmInterviewConversationController` / `DiagnosticEngine` 内联执行，不计入通用 Headless 数量。打开页面不计为 Executed；只有真实调用、参数/结果/sourceIds 契约校验和对话回传都有证据才计入。

### 38.5 尚未关闭的用户目标与优先级

1. **B 红旗安全，仍 PARTIAL / RELEASE BLOCKED。** 生产自然语言 detector 尚无可追溯的医学审核版本、审核记录、阈值/例外/处置文案，也没有全部 Flutter/Native 模型调用入口前的 fail-closed 覆盖证据。先完成 B2 注入式门禁接缝和 fake-detector 调用顺序测试；不自行编造红旗词表/阈值/医疗处置文案。已医学审核通过的知识库内容不重复审核。
2. **自由文本问诊闭环仍未完成。** 当前 `TcmInterviewConversationController.start()` 把初始描述保留在 transcript/context，但实际仍从 `temperature`、`tongue_pulse` 再进入问诊十问的既定顺序；没有把用户自由描述结构化映射为已答字段，也没有只对缺失项进行追问。完成 B 门禁前不得开放自由文本自动症状辨证；门禁具备审核依据后，再以受约束结构化输出抽取候选症状、保留原话、标记待确认，经用户确认后才映射到现有规则问诊输入。不得修改 DiagnosticEngine/DiagnosticRules 或问诊十问。
3. **D：`dream` 已完成首个 Page-only → Headless 小批量迁移。** 本地梦境数据有 412 条记录、244 个不同 keyword，其中 78 个 keyword 重复对应多条记录；例如“蛇”对应 4 条。PR #159 已按具体情节匹配/重复候选澄清/无匹配状态接入统一助手对话，未改数据源；结果只作为民俗文化资料解释，不作现实吉凶预测。剩余 10 个 Page-only 工具继续逐项审计确定性输入、输出、来源和取消/恢复语义，只有单项契约明确且有用户场景证据才开独立分支，不批量迁移。
4. **A/E/F 仍需 OPPO Find N2 真机证据。** E4B GPU/CPU、多轮文本/图片/语音、Activity/进程恢复、清除全部 AI 数据后强停/重启不可恢复及端到端 TRACE，CI APK 不可替代真机验收。
5. **C 只补来源定位。** 医案与经典资料仍有书目 locator、底本版本、卷页/原文身份缺口；不重复审核已审核医学知识内容。

### 38.6 不变边界

- AI 负责理解、归纳、调度、缺参追问和解释；排盘、问诊、剂量、子午流注等仍由 App 原有确定性代码执行。
- 只有真实业务执行成功、输入/结果契约通过并带可追溯 sourceIds 的结果才能交给 AI 解释。
- AI 不伪造排盘/开穴/问诊结果，不覆盖辨证规则，不把推断包装成医学诊断。
- 不新增第二套 Orchestrator、Agent/DAG、云 API、向量数据库；不批量迁移 Page-only 工具。


## 38.7 D：PR #159 周公解梦对话内执行（PR 与合并后 CI 验收通过）

- PR：https://github.com/just2512/nihaixia-app/pull/159；独立分支：`work/dream-headless-in-chat-2026-11-14`；PR 最终 head：`f1788b1de3f0aacc4e60aa028d6a8f81c3572831`；squash merge：`56ca614e5bdd5d0970afdc4d2a5e798f2d84d9c0`。
- 将原 Page-only `dream` 接入现有 `AssistantToolRouter` Headless 执行链。缺少梦境情节时在当前对话追问；多义关键词保留数据集原始顺序候选，等待用户补充，不取第一条、不按模型相关度排序；支持待补状态持久化/历史恢复及取消。
- 新执行器只检索现有 `lib/data/dream_data.dart` 的情节和 keyword 字段，不扫描释义全文以制造宽泛命中；单条命中返回词条原始分类、释义、民俗标签、来源字段及 `local-data:dream-dataset-412`；无匹配返回 `NO_RESULT`，多匹配返回 `CANDIDATES_REQUIRE_CLARIFICATION`。未修改或再生成数据集。
- E4B 仅在执行器结果状态为 SUCCEEDED 且携带 sourceId、通过现有结果契约校验后进行语言归纳；提示词禁止补写民俗释义、预测现实吉凶、选择/排序歧义候选。工具执行和匹配均由 App 确定性代码完成。
- 变更限定为工具路由、参数提取、统一助手对话状态、梦境数据执行适配和配套测试；未修改 `DiagnosticEngine`、`DiagnosticRules`、问诊十问、剂量计算、医学知识库或梦境数据源。
- 自动化覆盖：唯一具体情节、重复 keyword“蛇”返回四条候选、无匹配、未声明参数拒绝；路由/编排参数契约；对话内“缺参追问 → 候选澄清 → 用户补充 → 真实数据结果”的端到端流程，并验证未导航到原工具页面。
- **状态：自动化验收通过。** PR run `43582490362` SUCCESS；分支验证 run `43582485878` SUCCESS；PR Flutter 全量回归、Android arm64 Debug APK、Manifest/ABI/SHA-256、Android Native 单测、JUnit XML 与工件上传全部 SUCCESS。合并后 master Flutter tests run `43583154915` SUCCESS（含完整 `flutter test --no-pub`、Android arm64 APK/Manifest/ABI、本地单测、XML 和证据工件上传）；master Flutter Quality Gate run `43583154917` SUCCESS（含 Dart 全量测试、Android Native 单测及 Find N2 arm64 Debug APK 构建）。CI 不替代 Find N2 真机验收。

### 38.8 仍未关闭的边界

- B2 注入式红旗门禁接缝已随 PR #158 合并，但生产自然语言 detector 仍无医学审核版本/审核记录/阈值与例外/处置文案和全部 Flutter/Native 入口 fail-closed 证据；B 继续 PARTIAL / RELEASE BLOCKED。
- 用户要求的自由文本症状描述→结构化理解→仅追问缺项→既有规则问诊→真实结果解释，仍受 B 的生产门禁条件约束，当前没有开放，也没有修改问诊十问或辨证规则。
- A/E/F 继续等待 OPPO Find N2 真机证据；C 继续只补来源定位；其余 10 个 Page-only 工具不批量迁移，逐项做确定性输入/输出/来源审计后再决定。


## 39. 2026-11-14 C：医案库页面来源账本注入路径修复（PR 与合并后 CI 验收通过）

- 基线：`master @ f73d6743794b9e253752a372e3e0f19667e9c34f`；PR #160：`08ce2654e7488c977d3b20c478e6ecf22c4730c7`；squash merge：`f73d6743794b9e253752a372e3e0f19667e9c34f`；独立分支：`work/medical-case-source-ledger-wiring-2026-11-14`。
- 发现的确定性断点：`MedicalCaseLibraryScreen._load()` 直接读取 `cases_table.md` 并调用 `parseMedicalCaseTable(md)`，未传入 `sourceLedgers`；因此页面实际展示的 `MedicalCase.sourceLedger` 全部走默认 `MISSING`。同仓既有 `getAllMedicalCases()` 已读取 `source_ledger.json` 并按内部序号关联，但列表页面没有走该入口。
- 最小修复：抽出 `loadMedicalCasesFromAssets()` 作为列表/缓存共享加载入口；它读取 Markdown 主表和独立来源账本，按内部主键注入账本。账本缺失/解析失败时病例仍可展示，但来源保持 `MISSING`；主表加载失败继续向列表页抛错，保留页面错误态。缓存查询 `getAllMedicalCases()` 复用同一加载函数，避免两个加载实现漂移。
- 数据核对（当前原始 ledger，不修改数据）：1,256 条账本记录；10 条原文/网页来源状态为 `VERIFIED`，1,246 条为 `MISSING`；1,256 条纸本/影印本书目定位状态均为 `MISSING`。因此修复只会恢复已有 10 条网页原文来源信息的正确展示，不会将任何记录升级为纸本核验，也不会补造书名、底本、卷页或原文。
- 自动化新增：通过实际资产加载入口断言 1,256 条记录完整保留；内部序号 2 的原文来源为 `VERIFIED` 但纸本定位仍为 `MISSING`；序号 11 的来源保持 `MISSING`；所有记录的纸本定位均继续为 `MISSING`。
- 变更文件：`lib/data/medical_case_data.dart`、`lib/screens/medical_case_library_screen.dart`、`test/medical_case_source_integrity_test.dart`，以及本台账和 `docs/ai-capability-audit-report.md`。不修改医案正文、来源账本 JSON、医学结论、辨证规则或已审核知识库内容。
- **状态：自动化验收通过。** 分支验证 run `43585569847` SUCCESS；PR CI run `43585625501` SUCCESS（Flutter 全量回归、Android arm64 Debug APK/Manifest/ABI、Native 单测、JUnit XML 与工件上传）；合并后 master Flutter tests run `43586347265` SUCCESS，master Quality Gate run `43586347314` SUCCESS。此修复只恢复已有 10 条网页原文来源的加载/显示，不代表纸本 locator 缺口关闭；1,256 条纸本/影印本卷页定位仍全部为 `MISSING`，C 仍 PARTIAL。

---

## 40. 2026-11-14 PR #161：已验证工具结果的知识检索与省略追问

### 40.1 基线与集成

- 基线：`master @ a9052504e55bae29fccc980f88dab06836b4e9cb`（PR #161 squash merge）。
- PR：https://github.com/just2512/nihaixia-app/pull/161；独立分支：`work/ai-tool-result-knowledge-followup-2026-11-14`。
- PR 最终 head：`b33bff0ba6df94a7ca89e7abd2b1e3f294788e3c`；merge SHA：`a9052504e55bae29fccc980f88dab06836b4e9cb`。
- 变更文件：`lib/screens/local_ai_interview_screen.dart`、`lib/services/assistant_knowledge_context.dart`、`test/assistant_knowledge_context_test.dart`、`test/local_ai_interview_screen_test.dart`。
- 规范性约束 `docs/ai-capability-audit.md` 未修改。本次只增强现有对话检索和解释链，不新增第二套 Orchestrator、Agent/DAG、云 API、向量数据库或新的医学内容。

### 40.2 实现边界

- 已通过 App 结果契约、且带 `local-engine:*` 来源的工具执行结果，可作为知识检索上下文；结构化问诊结果只接受带 `local-engine:diagnostic-engine` 来源的 typed diagnosis result。
- 对“那它的禁忌呢？”等省略实体的知识追问，检索 query 只补充有限的最近用户原话和最近一条有来源的 App 结果。上下文最多取最近 3 条用户消息；结果文本最多 1,600 字符。
- 不使用 AI 自由文本解释作为事实检索锚点；没有可信 App 结果时保留用户当前 query，不从模型输出中反推业务实体。
- 工具结果后的 TCM 知识检索受确定性意图门禁控制，只对本轮确有中医知识解释线索的请求检索；排除无关医案记录，避免将未完成来源定位的案例当作可靠出处。
- 工具助手提示优先使用已有 Headless Capability 在当前会话执行；Page-only 能力只有在确实需要页面交互时才导航。已完成计算后的知识追问复用当前结果，不重复执行原工具。
- 普通寒暄不触发检索；未命中、检索失败、部分命中状态继续显式区分，不把失败伪装为无结果。
- 未修改 `DiagnosticEngine`、`DiagnosticRules`、问诊十问、排盘算法、剂量换算算法、已审核医学知识库内容或其来源账本。

### 40.3 自动化验收

- 分支验证 push run `43595221690`：SUCCESS；head 为 PR 最终 head `b33bff0`。
- PR workflow run `43595241256`：SUCCESS。Flutter 全量 regression、Android arm64 Debug APK、backup Manifest、ABI/SHA-256、Native unit tests、JUnit XML 与 evidence artifacts 上传均通过。
- Android 证据 artifacts：`android-arm64-ci-debug-abi-evidence` id `14114860428`；`android-unit-test-reports` id `14114073681`；检索黄金快照 `ai-retrieval-golden-snapshot` id `14114195696`。
- PR merge SHA 对应的 master Flutter tests run `43595987567` 与 Flutter Quality Gate run `43595987556` 在本记录写入时仍为 IN_PROGRESS；只有两者在同一 merge SHA 上终态 SUCCESS 后才可更新为 PASS。PR CI 不替代 post-merge master CI。

### 40.4 当前能力分层与未关闭事项

- `AssistantToolRouter` 仍为 24 个定义：23 个常规工具入口 + 1 个确定性问诊控制器内联的 `structured_diagnosis`。
- 常规工具中 13 项具备 Headless executor：`yunqi / almanac / bazi / xiaoliuren / meihua / chenggu / huangdi_siji / ziwei / solar_terms / yijing / dosage / ziwu_liuzhu / dream`；10 项仍为 Page-only：`guji_library / knowledge_hub / medical_cases / diagnosis_history / critical_illness / yuxiaji_omen / guansha / sanshan_lingqian / shousheng_debt / saved_charts`。`structured_diagnosis` 由原规则问诊控制器执行，不计入通用 Headless 数量。
- B 红旗安全仍 `PARTIAL / RELEASE BLOCKED`：生产自然语言 detector 的医学审核版本、审核记录、阈值/例外/处置文案及全部 Flutter/Native 模型调用入口前的 fail-closed 证据仍未齐备。不得据此开放自由文本自动症状辨证，也不得自行编造医学规则。
- 自由文本问诊目标仍是：理解用户原话 → 结构化候选并保留原话 → 只追问必要缺项/待确认项 → 用户确认 → 调用现有 `DiagnosticEngine` → 解释真实、有来源的结果。须先解除 B 的生产安全门禁；本 PR 不改变既有问诊十问或规则。
- A/E/F 仍需 OPPO Find N2 真机证据：E4B GPU/CPU、多轮文字/图片/语音、Activity/进程恢复、清除全部 AI 数据后强停/重启不可恢复，以及完整 TRACE。CI APK/native 测试不等于真机通过。
- C 仍只补书目 locator、底本版本、卷页/原文身份缺口；已审核医学知识库内容不重复审核。当前医案账本 1,256 条中 10 条网页/原文来源为 VERIFIED、1,246 条来源为 MISSING，纸本/影印本 locator 1,256 条仍全部 MISSING；不得推测或补造卷页。
- D 剩余 10 个 Page-only 能力逐项审计现有确定性入口、输入/输出、来源、取消/恢复语义。学习助手已可在会话中调用本地知识检索，不能为体现工具数量而重复建设 `knowledge_hub` / `guji_library` 等能力；只有确有独立场景和完整 Headless 契约的单项能力才建立分支。

### 40.5 冻结边界

- AI 负责理解、归纳、缺参追问、调度和解释；所有确定性计算继续由 App 原有代码执行。
- 未经 App 执行、参数/结果契约校验且无可靠 sourceIds 的内容，不作为业务事实交给 AI。
- 不允许 AI 推断覆盖规则，不允许把模型归纳包装成医学诊断。
- 不重复医学审核已审核知识库，不批量迁移 Page-only，不降低安全门禁或测试验收标准。

---

## 41. 2026-11-14 PR #163：小儿关煞助手对话内 Headless 执行

### 41.1 基线与集成

- 基线：master @ 76330d41cd828fe4fbb16af64e9ef415c4bfea21。
- PR：https://github.com/just2512/nihaixia-app/pull/163；独立分支：work/ai-guansha-headless-2026-11-14。
- PR 最终 head：890dd6b120f59c3b4c772b9b748c578cc020157f；squash merge SHA / 当前主线：c2ae6448ce209b7e3ec3d51aa18532663b35467d。
- 变更范围：assistant_tool_router.dart、local_ai_interview_screen.dart、assistant_conversation_orchestrator.dart、bazi_tool_executor.dart、新增 guansha_tool_executor.dart 及三组相关回归测试。规范文件 docs/ai-capability-audit.md 未修改。

### 41.2 实现边界

- 新增 GuanshaToolExecutor，复用 App 既有 computeBaZiPaipan、matchGuansha、真太阳时/早晚子时设置和本地城市目录；只抽出八字工具已有的严格出生地解析器供复用，没有复制或改写八字/关煞规则。
- 必须显式取得公历出生日期、当地钟表时间、性别和出生地点。日期遵循原页面 1920 年至当天范围，时间严格为 24 小时制 HH:mm；地点只有本地城市目录唯一匹配时才执行。缺项逐轮追问；歧义地点继续澄清；不填充页面示例日期、默认时间或默认经纬度。
- 简单、明确的结构化输入先由确定性解析器处理；只有用户原话存在出生信息线索且仍有缺项时，才复用现有 Bazi slot extractor。模型抽取值必须有用户原文逐字证据并通过既有参数 schema 校验，失败就回到确定性追问；不让模型猜测出生资料。
- 当前助手会话内完成参数合并、待执行状态保存/恢复、取消与 Headless 执行。取消时记录 CANCELLED，不调用业务引擎、不调用模型解释。
- 成功结果包含四柱、农历、命中数量、实际命中条目、规则库范围和实际输入；结果附 local-engine:guansha、local-data:guansha、local-data:city-locations 来源。经工具 ID、参数匹配、执行状态、结果结构及来源契约验证后，才交给 AI 归纳解释。
- 关煞解释提示明确限定为传统民俗文化文本，不是科学事实、命运预测或医学诊断；不得把关煞、身体部位或化解文字解释为儿童疾病/健康风险，不给出治疗、用药建议，不鼓励恐吓、惩罚或限制儿童，也不得延误就医。
- 不修改 DiagnosticEngine、DiagnosticRules、问诊十问、剂量计算、八字/关煞计算规则或已审核医学知识库内容；不新增第二套 Orchestrator、Agent/DAG、云 API 或向量数据库。

### 41.3 自动化验收

- 分支验证 push run 43600907066：SUCCESS（最新 head 890dd6b）。
- PR workflow run 43600911523：SUCCESS，head 890dd6b。Flutter regression job 132465252938 SUCCESS；Android arm64 job 132466566609 SUCCESS，包含 Debug APK 构建、合并 Manifest/备份配置、ABI/SHA-256、Android Native 单测、JUnit XML 与工件上传。
- PR artifacts：android-arm64-ci-debug-abi-evidence id 14116890626；android-unit-test-reports id 14117045230；AI retrieval golden snapshot id 14115784702。
- PR 初始测试曾暴露一项旧 Page navigation 断言与新 Headless 行为不一致；已将该断言改为只覆盖仍为 Page-only 的两项工具，并保留其真实结果回传检查。另新增当前对话中的关煞取消持久化回归测试；最终 head 的 Flutter 全量回归和 Android 全量门禁均通过。
- 合并后 master Flutter tests run 43601665980 与 Flutter Quality Gate run 43601665970 均已在 merge SHA c2ae6448ce209b7e3ec3d51aa18532663b35467d 上终态 SUCCESS；post-merge master CI 通过。PR CI 和 master CI 分别核验，均未把 IN_PROGRESS 误记为 PASS。

### 41.4 当前能力分层与未关闭事项

- AssistantToolRouter 仍为 24 个定义：23 个常规工具入口 + 1 个确定性问诊控制器内联的 structured_diagnosis。
- 常规工具中 14 项具备 Headless executor：yunqi / almanac / bazi / xiaoliuren / meihua / chenggu / huangdi_siji / ziwei / solar_terms / yijing / dosage / ziwu_liuzhu / dream / guansha；9 项仍为 Page-only：guji_library / knowledge_hub / medical_cases / diagnosis_history / critical_illness / yuxiaji_omen / sanshan_lingqian / shousheng_debt / saved_charts。structured_diagnosis 仍由原规则问诊控制器执行，不计入通用 Headless 数量。
- B 红旗安全仍 PARTIAL / RELEASE BLOCKED：生产自然语言 detector 的医学审核版本、审核记录、阈值/例外/处置文案和全部 Flutter/Native 模型入口前 fail-closed 证据仍未齐备。不能因此开放自由文本自动症状辨证，也不能自行编造医学规则。
- 用户要求的自由文本问诊闭环仍未交付：AI 理解症状描述、提取候选字段、仅追问必要缺项、用户确认后调用原 DiagnosticEngine、最后解释真实结果。须先满足 B 的生产安全门禁；当前不改十问顺序或辨证规则。已医学审核的知识库不重复审核。
- A/E/F 仍需 OPPO Find N2 真机证据：E4B GPU/CPU、多轮文字/图片/语音、Activity/进程恢复、清除全部 AI 数据后强停/重启不可恢复及端到端 TRACE；CI APK/Native 测试不等于真机验收。
- C 继续只补可追溯的 locator、底本版本、卷页/原文身份缺口；不推测或补造来源，不重复审核已审核医学知识。
- D 下一项已完成独立准备但尚未接入对话的是受生债：分支 work/ai-shousheng-headless-contract-2026-11-14 已有复用原八字与两套本地受生债表的执行器和参数/来源契约测试；push run 43600621825 的静态分析及变更测试 SUCCESS。该分支仍以旧基线为起点、没有路由/会话集成，不能计为 Headless 或 Executed Capability。待本次文档与主线 CI 收敛后，基于新 master 完成路由、缺参追问、跨轮持久化/恢复、取消、真实结果校验和解释测试，再走完整 PR/Android CI。
- 继续逐项审计其余 Page-only 工具的原代码、输入/输出、来源、取消/恢复和隐私边界；不以 Headless 数量增长为目标，不批量迁移知识库页面。

### 41.5 不变边界

- AI 是交互与理解中枢，不是规则和计算引擎；确定性业务继续由 App 原有代码执行。
- 未经真实业务执行、参数/结果校验且没有可靠来源 ID 的内容，不作为业务事实交给 AI。
- AI 的总结/推断不得覆盖业务结果或包装成医学诊断；不重复审核已审核知识库，不降低安全门禁和验收标准。


## 42. 2026-11-14 PR #164/#165/#166 合并收敛

### 42.1 主线与集成记录

- 当前主线：`master @ f05751dfc3c5548769c02ad3eaf066bda720dd9e`。
- PR #164：同步 PR #163 的审计报告、能力清单与执行台账，squash merge `9f549b44b1f71b4b6edef67f4231453e6daa2e91`；仅文档变更。
- PR #165：`feat(ai): run shousheng debt lookup in assistant conversation`，head `504b1f750cb8ea661af23ded54fcc2ca110059b4`，squash merge `d15478a0c716c2ba4ade9becbc84299facd3dee7`。
- PR #166：`feat(ai): run sanshan lingqian draws in assistant chat`，head `2b3ef924a23ae737bbb6438018766cee865085a7`，squash merge `f05751dfc3c5548769c02ad3eaf066bda720dd9e`。
- 规范性文件 `docs/ai-capability-audit.md` 保持不变。

### 42.2 PR #165：受生债对话内执行

- 新增执行器复用 App 既有八字排盘、受生债计算与本地禄库/五斗数据；没有另建排盘或债额计算逻辑。
- 必需参数为公历出生日期、当地钟表时间和明确查询体系 `luku/wudou`。任何缺项或体系未选择时都留在助手对话追问，不使用页面默认体系/日期/时间，不让模型替用户作选择。
- 成功结果保留真实计算字段和本地来源，经过工具 ID、输入参数、执行状态、结果结构及 sourceIds 契约校验后才交给 E4B 解释。执行失败/取消不作为成功结果解释。
- PR 和主线验收：PR run `43603236412` SUCCESS；master Flutter tests `43604662112` 与 Quality Gate `43604662115` 在 merge SHA `d15478a0c716c2ba4ade9becbc84299facd3dee7` 上均 SUCCESS，含 Flutter 全量回归、Android arm64 验证 APK、Manifest/ABI/SHA-256、Native tests、Dart 全量测试及 Find N2 arm64 Debug APK。

### 42.3 PR #166：三山国王灵签对话内执行

- 新增 `SanshanLingqianToolExecutor`，读取既有本地 92 签资料，由 App 选择随机索引并构造结构化结果；原页面与对话使用同一结果映射，不复制签文、不重写资料。
- 只有“抽签/求签/摇签”等明确抽签意图才进入 Headless 执行；“打开/查阅签谱”仍进入原页面，防止把浏览意图误当作一次抽签。
- 执行器拒绝任何模型提供的签号或其他参数。成功结果包括签号、签题、签诗、签级、签谱范围及 `local-data:sanshan-lingqian:<signId>`；E4B 只能解释这条实际结果，不能生成/改写签文或签级。
- 解释提示明确标示民俗文化性质，不是科学预测、事实保证或现实吉凶结论；不补写签谱外断语，不给医疗、法律、投资建议，不鼓励以签文作重大决定。
- 自动化覆盖本地抽签/数据精确映射/来源 ID/拒绝模型指定签号、路由匹配、对话内结果交接及目录浏览继续 Page-only。
- 分支验证 run `43605363179` SUCCESS；PR run `43605365431` SUCCESS，最终 head `2b3ef924a23ae737bbb6438018766cee865085a7`。Flutter 全量 regression、Android arm64 验证 APK、Manifest/ABI/SHA-256、Native tests、JUnit XML 和证据工件上传均成功。
- 合并后主线 Flutter tests run `43606161767` 与 Quality Gate run `43606161792` 均针对 merge SHA `f05751dfc3c5548769c02ad3eaf066bda720dd9e`，终态均 SUCCESS。Flutter tests 的 Flutter regression、Android arm64 verification APK/Manifest/ABI/SHA-256、Native tests 和工件上传全部通过；Quality Gate 的静态分析、Dart 全量测试、Android Native 单测及 Find N2 arm64 Debug APK 构建全部通过。已分别核对两个 run 与 job 的终态，未用 PR CI 替代主线 CI。

### 42.4 能力盘点与下一阶段边界

- 路由定义共 24 项：23 个常规工具 + 1 个结构化问诊内联控制器。通用 Headless 为 16/23；Page-only 为 7/23。名单见 `docs/ai-capability-inventory.md` 的 §2N。
- Page-only 保留不是待补任务清单：知识文档入口复用已有学习助手知识检索与解释；医案、经典页面不复制检索器；个人诊断历史/保存排盘只在用户明确选择且授权后使用；玉匣灵兆为易与症状混淆的民俗文本，缺少安全、明确的对话执行契约。没有真实用户场景和确定性输入/结果/来源契约，不创建适配器。
- 下一阶段优先级不是扩充 Headless 数量，而是完成自由文本问诊生产安全门禁的证据收敛。B 仍 `PARTIAL / RELEASE BLOCKED`：生产 RedFlag detector 医学审核版本/审批记录/阈值例外/处置文案及所有模型入口 fail-closed 证据未齐。不得自行发明规则、不得开放自由文本自动辨证。
- B 门禁解除后，按用户目标实现对话式问诊：保留用户原始描述及证据 → 结构化理解已提供字段 → 只追问缺失/歧义项 → 用户确认 → 原有规则问诊执行 → 业务结果/来源校验 → AI 解释。不要让 E4B 取代十问/DiagnosticEngine；不要重复审核已医学审核的知识库。
- Find N2 E4B GPU/CPU、多轮、多媒体、Activity/进程恢复、清除数据后不可恢复及真实 TRACE 仍需真实设备证据；CI 构建与 Native tests 不等于设备验收。
- C 只补可追溯来源定位，MISSING 保持 MISSING；E 的数据删除/备份行为仍需符合既有清除数据边界。G 维持单一版本来源。
- 不新增第二套 Orchestrator、Agent/DAG、云 API 或向量数据库；不改变排盘、问诊、剂量或现有民俗计算规则；不降低测试门槛。


## 43. 2026-11-15 PR #169/#170/#171/#172 集成收敛

### 43.1 主线基线与 CI

- 当前主线基线：`master @ 1370855b3f6a94f4a9cf0bcb235478f753348443`。
- PR #169 的 squash merge 基线为 `986417b06790ad85c3c9487c9227c034b87cb676`；PR #170 为 `d9170b5f566bba973a11049a4b5f7401881b1b28`；PR #171 为 `e45b28e9e80793da291b4a5a016188e44fb11065`；PR #172 为 `1370855b3f6a94f4a9cf0bcb235478f753348443`。
- PR #170 最终 head `2e597c1817de2001b71c07b3d4d8b28d9d1b36c6`，PR Flutter regression、独立分支验证和 Android arm64 APK/Manifest/ABI/SHA-256/Native tests 均 SUCCESS；PR #168 已由 #170 替代并关闭。
- PR #171 最终 head `c5e0b25d5d1e5283e7f93d4664b0865141b583b9`，分支验证和 PR Flutter regression、Android arm64/Native tests 均 SUCCESS。合并后 master e45 基线的 Flutter tests run `43671088342` 与 Quality Gate run `43671088143` 均 SUCCESS。
- PR #172 最终 head `03159bc645c6e06ef5062ec5438b1417111bb067`，分支验证 run `43671166718` SUCCESS，PR workflow run `43671170314` SUCCESS，含 Flutter regression、Android arm64 APK/Manifest/ABI/SHA-256、Native unit tests、JUnit XML 和证据工件上传。Squash merge 为当前 master `1370855b3f6a94f4a9cf0bcb235478f753348443`；合并后 Flutter tests run `43671870660` 与 Quality Gate run `43671870662` 均终态 SUCCESS。Flutter regression job `132683481307`、Android arm64 APK/Manifest/ABI/SHA-256/Native tests job `132684675722`、Quality Gate job `132683481181` 均 SUCCESS。
- 代码范围以 PR 差异为准；不把 PR/CI 成功描述成 Find N2 实机验收。

### 43.2 B：红旗安全门禁实际状态

- PR #169 将既有 fail-closed `RedFlagGate/RedFlagPreflight` 接入助手 Flutter 临床相关入口及 Android Native 模型调用边界。缺少 detector、assessment UNKNOWN、规则未审核、覆盖不完整、超时或原始图片/音频没有可信提取时，不得按 CLEAR 放行。
- 这是门禁调用接线和阻断契约，不是自然语言、视觉或语音医学红旗 detector。detector 的医学审核版本、责任审批、阈值/例外和处置文案仍 MISSING；B 继续 `PARTIAL / RELEASE BLOCKED`。
- 不修改医学规则、不重审已审核知识库；在合格 detector 与证据完备前，不开放模型抽取自由文本症状并自动执行诊断。

### 43.3 D：工具/玄学能力盘点

- `AssistantToolRouter` 仍为 24 个定义：23 个常规工具 + 1 个 `structured_diagnosis` 内联问诊控制器。常规工具 Headless = 17/23；Page-only = 6/23：`guji_library`、`knowledge_hub`、`medical_cases`、`diagnosis_history`、`critical_illness`、`yuxiaji_omen`。
- #170 让保存命盘可在对话内经用户明确选择后调用既有八字/紫微计算能力；不自动选择单条记录，不在选择前暴露生日、性别和地点，真实结果/source IDs 校验后才交 AI 解释。
- Page-only 不代表都要转成 Headless：知识库、古籍、医案内容问答使用现有检索/引用路径；个人诊断历史需要用户明确选择与授权；重症资料和民俗条目须保留各自边界。没有具体对话场景和确定性输入/结果契约时不批量新增执行器。

### 43.4 C：本地知识库来源闭环

- #171 统一引用尾注：资料类型 + App 内知识库条目定位 + 稳定 sourceId；覆盖讲稿、经典文本、医案及现有结构化知识资产。外部纸本卷页元数据缺失不再被展示为本地知识来源 MISSING。
- #172 让经典命中按 book ID + chapter index 直达具体古籍章节，内经结构化 sourceId 直达目标条目并展开；无效 ID 明确报无法解析，不做模糊猜测。
- 普通学习/知识回答的验收为“答案中的知识内容能回链并打开到 App 内实际条目”。不开展 83 条讲稿逐册逐页考证，不重复医学审核。
- 实际检索未命中、读取/打开失败、sourceId 无法解析或条目字段缺失仍需如实说明；不得用模型预训练记忆补造知识库之外的出处和医学事实。

### 43.5 问诊助手下一阶段

- 当前 `TcmInterviewConversationController.start()` 保留用户自由描述作为上下文，但仍从寒热、舌脉和十问顺序开始；尚未把自由描述映射为待确认的规范十问字段，也未仅追问缺项。
- 目标闭环：用户原话留存 → AI 提取候选字段及原文依据 → 用户确认/修正 → 仅对缺失或歧义字段追问 → 原有 DiagnosticEngine/DiagnosticRules 执行 → 参数、结果和 sourceId 校验 → AI 解释结果并复用本地知识库作进一步解读。
- 不改 DiagnosticEngine、DiagnosticRules、十问内容/答案、剂量及排盘规则。该闭环必须受 B 的生产 fail-closed Gate 约束；没有医学审核 detector 前，不开放模型症状抽取和自动辨证。
- Find N2 GPU/CPU、多轮媒体、Activity/进程恢复、清除数据后不可恢复和端到端 TRACE 不是云端任务，需用户在实体设备上验证并提供设备/版本/模型/backend/日志证据。

### 43.6 不变边界

- AI 只负责理解、归纳、追问、调度和解释；确定性排盘、辨证、剂量与起卦由 App 原有代码执行。
- 只有已执行并完成参数/结果/来源校验的业务结果才能交 AI 解读；模型推断不得包装成诊断结论。
- 不新增第二套 Orchestrator、Agent/DAG、云 API 或向量数据库；不为增加 Headless 数量批量迁移页面工具。

## 44. 2026-11-15 PR #173/#175 合并与问诊/工具边界复核

### 44.1 主线基线与合并证据

- 本节记录 PR #173/#175/#174 集成完成时的阶段性基线：PR #174 squash merge 后为 `master @ d82272bd4fe72d95230a96cc5b8ee27d0efef4c5`；后续 PR #176 已在 §45.2 记录，当前主线已推进至 `a18156d281193004d5acf265874d8d5699dad7f8`。
- PR #173（知识来源定位口径）最终 head `afa227dee9bc35ff7f481d58585624527d50cae0`，PR Flutter CI run `43673375134` SUCCESS；squash merge 为 `c8f5e04a32343a7f4751217593fbeff18a9f279f`。合并后 master Flutter tests run `43677774908` 与 Quality Gate run `43677774909` 均 SUCCESS。
- PR #175（Android Native 助手提示词与 Flutter 角色契约统一）最终 head `1bc8c564f499b67066bd76d2a26d82e745ce4ef5`；PR run `43678009090` 的 Flutter regression 与 Android arm64 CI verification APK/Manifest/ABI/SHA-256/Native unit tests 均 SUCCESS；squash merge 为 `8286138b53a3630e0333b595efe578b77ac04f90`。
- PR #175 合并后 master Flutter tests run `43678586814` 与 Quality Gate run `43678586803` 均已终态 SUCCESS。
- PR #174（Find N2 Debug-only CPU backend override）最终 head `b56789de166ef51886687a55d876ac5fe6e3ebfd`，PR run `43678167064` 终态 SUCCESS：Flutter regression job `132703392304` SUCCESS，Android arm64 verification APK/Manifest/ABI/SHA-256/Native tests job `132704465339` SUCCESS；squash merge 为 `d82272bd4fe72d95230a96cc5b8ee27d0efef4c5`。此前 `BuildConfig` 编译失败已修正，最终实现使用 Android `ApplicationInfo.FLAG_DEBUGGABLE`。
- PR #174 仅增加 Debug 构建显式 CPU 测试入口；Release 忽略 Intent extra，普通 Debug 启动仍 GPU-first，保留已有 GPU 初始化/首轮 OpenCL fallback。它只解决本地 CPU 后端测试可达性，不构成 Find N2 设备验收。

### 44.2 AI 与 App 的责任边界

- PR #175 将 Android Native systemInstruction 与现有 Flutter 角色提示、Headless 执行器和结果解释链对齐：AI 可理解意图、识别缺项、提出追问、调度已有 Headless 能力并解释校验通过的结果；不执行排盘、辨证、剂量换算或其他确定性计算。
- 只有 App 已实际执行且参数、结果和来源通过校验的数据才能作为业务事实交给 AI。失败、未执行、无结果或状态未知不得被模型包装成成功结果。
- 问诊助手可以归纳用户自述并解释现有 `DiagnosticEngine` 已产生的结果；不得自行产生或修改六经辨证、覆盖 `DiagnosticRules` 或给出个体处方/剂量。
- 工具助手在当前对话中调用已有 Headless 执行器；存在 Headless 能力时不得无故将用户引导到独立工具页面。玄学工具的计算仍由 App 执行，AI 只解释真实返回字段。
- 学习助手及结果解释只引用本轮实际检索到的 App 本地知识条目，附稳定 `sourceId` 和可打开定位。知识库已有并可定位时，不要求普通知识回答补纸本底本版本、卷页或原始影像坐标；不重复审核已审核知识库。仅本地条目实际缺失、检索未命中/失败、无法解析/打开或必需字段为空时才说明 MISSING。

### 44.3 工具能力盘点，不以数量扩张为目标

- `AssistantToolRouter` 当前 24 个定义：23 项常规工具 + 1 项结构化问诊内联控制器；17/23 常规工具已有 Headless executor。
- 六项 Page-only（`guji_library`、`knowledge_hub`、`medical_cases`、`diagnosis_history`、`critical_illness`、`yuxiaji_omen`）按现有数据隐私、知识检索或民俗语义边界保留。知识/医案内容问答复用已有本地知识检索；个人历史必须由用户明确选择与授权；不为扩大 Headless 数字批量迁移页面。
- 现有 Headless 成功结果均带 App 引擎/本地资料来源标识；当前执行链先校验参数、真实执行、校验结果契约，再允许成功且有来源的结果进入 AI 解释。未知/失败结果不会进入自动解释。

### 44.4 自然语言问诊的准确缺口及门禁

- `TcmInterviewConversationController.start()` 仍保留用户自述作为上下文，然后依次进入寒热、舌脉和现有十问；当前没有将自由文本候选答案映射为规范问题 ID/选项并经用户确认后写入既有引擎状态的闭环。
- 不把用户自述直接转换成规则答案，不调用模型跳过现有引擎顺序，不修改十问、`DiagnosticEngine` 或 `DiagnosticRules`。未来对话闭环应为：保留用户原话及证据 → AI 提取有限候选字段 → 用原始文本证据验证并展示用户确认/修正 → 仅追问缺项/歧义 → 顺序调用现有规则问诊 → 校验真实结果和来源 → AI 解释并回链本地知识条目。
- B 的 fail-closed Gate 已接入临床相关入口，但生产自然语言/视觉/语音 RedFlag detector、审核版本、责任审批、阈值/例外及处置文案证据仍不齐；B 继续 `PARTIAL / RELEASE BLOCKED`。这是输入安全检测边界，不是要求重复审核知识库。不得绕过 Gate，也不得自行发明医学词表/阈值后开放自由文本自动辨证。

### 44.5 Find N2 与本地验收边界

- 云端可完成源码审计、Dart/Kotlin 自动化、Android arm64 APK 构建、Manifest/ABI/SHA-256 检查、Native unit tests、文档和 PR 集成；这些只能证明代码和构建链路。
- 以下必须在 OPPO Find N2 实体设备执行：GPU 默认后端连续至少 20 轮；Debug Intent 显式 CPU 后端连续至少 20 轮；同组场景覆盖文字、图片和语音；Activity/进程强停重启及会话恢复；应用内清除全部 AI 数据后强停/重启复核；启用 Debug TRACE 并检查各轮跨层关联。
- 每次后端均记录 Native 实际返回的 backend，不得把“请求 GPU/CPU”当作实际 backend。核对 SQLite transcript、Flutter UI、Native successful-turn history 与 task snapshot；未知请求不得自动重放。
- TRACE 使用独立 `trace_id`，核对输入、路由、检索、模型、参数校验、工具执行、结果校验、持久化和最终展示阶段；不记录用户正文、prompt/response、症状、附件路径或媒体内容。生产 `PREFLIGHT/RED_FLAG` 阶段尚缺完整生产调用证据，设备记录必须标 MISSING/UNKNOWN，不得伪造 NOT_APPLICABLE。
- AI 数据清除的数据库事务、AI 专属附件目录、Native runtime/cache、内存会话、TRACE 文件及 UI 分项反馈已有代码与自动化证据；真机清除后重启不可恢复仍 UNKNOWN。混合 SQLite 中的 AI 对话行仍可能处于系统备份/设备迁移副本，旧共享图片所有权 UNKNOWN；不得删除整个数据库、整个共享临时目录或全局禁用备份来冒充完成。模型文件及非 AI 数据按既有清除契约保留。
- A/E/F 继续为 `PARTIAL / DEVICE UNKNOWN`，未取得 Find N2 证据前不得写 PASS。详见 `docs/local-ai-multiturn-audit.md`、`docs/ai-data-clear-scope-audit.md`、`docs/find-n2-ai-trace-acceptance-plan.md`。

### 44.6 收尾原则

- C 的知识库引用定位口径已由 PR #173 落地；不再开展逐册逐页考据或重复医学审核。
- D 的现有 Headless 能力和 in-chat 结果解释以现有执行契约为准；只修具体可复现缺陷，不追求工具数量。
- G 不增加第二套 Orchestrator、Agent/DAG、云 API 或向量数据库。
- 剩余云端任务只包括已记录的真实代码缺口和当前 PR/CI 收尾；Find N2 真实设备场景统一移交本地执行，不再列为云端待办。


## 45. 2026-11-15 PR #174 集成与对话内工具调用缺口收敛

### 45.1 最新主线与 CI

- 最新主线基线：`master @ a18156d281193004d5acf265874d8d5699dad7f8`。
- PR #174 最终 head `b56789de166ef51886687a55d876ac5fe6e3ebfd`，PR run `43678167064` 终态 SUCCESS；Flutter regression job `132703392304` 与 Android arm64 验证 APK/Manifest/ABI/SHA-256/Native tests job `132704465339` 均 SUCCESS。Squash merge 为 `d82272bd4fe72d95230a96cc5b8ee27d0efef4c5`。
- PR #174 post-merge master Flutter Tests run `43679658857` 与 Quality Gate run `43679658856` 均已针对精确 merge SHA `d82272bd4fe72d95230a96cc5b8ee27d0efef4c5` 终态 SUCCESS；Flutter regression、Android arm64 CI verification APK/Manifest/ABI/SHA-256/Native tests、Static analysis、Dart 全量测试及 Find N2 arm64 Debug APK 均通过。
- PR #173 的知识来源定位口径合并为 `c8f5e04a32343a7f4751217593fbeff18a9f279f`；该基线 post-merge Flutter Tests `43677774908` 与 Quality Gate `43677774909` 均 SUCCESS。
- PR #175 的 Native/Flutter system prompt 边界统一合并为 `8286138b53a3630e0333b595efe578b77ac04f90`；PR run `43678009090` 与 post-merge master Flutter Tests `43678586814`、Quality Gate `43678586803` 均 SUCCESS。

### 45.2 一个已定位并正在修复的对话内执行缺口

- 工具注册定义 `AssistantToolRouter.yunqi` 明确把 `date` 声明为可选参数，description 写明未提供时使用当前日期；`YunQiToolExecutor.execute()` 也在 date 缺失时用 App 本地日期执行既有 `YunQiEngine`。
- 旧助手入口 `LocalAiInterviewScreen._requestTool()` 的通用 Headless 自动执行条件却要求调用参数中必须显式包含 `date`。因此用户说“帮我推算五运六气”时，即使业务契约允许 App 默认当前日期，也会被送去页面流程，与对话内完成任务的目标不一致。
- PR #176 `fix(ai): run default-date yunqi requests in chat` 最终 head `2124500812caf3c9e23664ce14eda0d56c03c509`，PR workflow run `43680440826` 终态 SUCCESS：Flutter regression job `132709994066` 与 Android arm64 verification APK/Manifest/ABI/SHA-256/Native tests job `132710901375` 均 SUCCESS；squash merge 为 `a18156d281193004d5acf265874d8d5699dad7f8`。改动限于 `lib/screens/local_ai_interview_screen.dart`、`test/local_ai_interview_screen_test.dart` 和 `test/assistant_tool_result_handoff_test.dart`。
- 修复在执行边界由 App 注入设备本地日期，并将实际日期写入执行参数及结果 metadata；TRACE 仍只记录既有 allowlisted 工具/阶段状态，不写入业务参数正文。明确提供的日期原样保留，由现有校验拒绝非法日期，不能回退到今天。没有新增计算逻辑、模型推断或其他工具默认值。
- 新回归验证未提供日期时实际调用 `YunQiToolExecutor`、返回真实 `local-engine:yunqi` 结果、在助手时间线解释与持久化，并断言没有打开独立页面。明确的“打开/进入五运六气页面”请求仍保留 Page Tool 行为。
- 最初 PR run `43679897169` 的 Flutter 全量回归为 1562 passed / 4 failed / 15 skipped。4 个失败均为既有 Page Tool 回传/取消/持久化测试仍使用“帮我推算五运六气”计算意图，却断言打开页面。未删除测试或降低门槛；已将这些用例改为明确页面导航文案，保留原来的页面返回、CANCELLED 和持久化 UNKNOWN 断言，并在路由处加入显式页面意图区分。
- PR #176 已在 `2124500812caf3c9e23664ce14eda0d56c03c509` 精确 head 上通过完整 Flutter regression 与 Android arm64/Native CI 后合并；合并后 master Flutter Tests run `43681123896` 与 Quality Gate run `43681123898` 均已针对 merge SHA `a18156d281193004d5acf265874d8d5699dad7f8` 终态 SUCCESS。Flutter regression、Android arm64 验证 APK/Manifest/ABI/SHA-256/Native tests、静态分析与 Dart 全量测试均完成；该主线 CI 闭环不替代 Find N2 真机验收。


### 45.3 其余工具与模式的推进准则

- 排盘/起卦/历法/单位换算仍复用各自已有 Headless executor；参数不完整或歧义时，助手保存已确认的槽位并只追问缺项，不能引入模型编造默认参数。
- 有意采用 App 默认值的工具，仅在注册参数契约与既有执行器均明确声明 optional/default 口径时允许；默认值由 App 确定性代码生成并写入实际 result arguments/会话 metadata，模型不得生成默认值。该例外已同步写入 `docs/ai-capability-audit.md` §4.1；必填参数仍必须追问。
- 其他工具只在源码审计能证明存在“注册契约允许但助手入口错误地要求额外参数/跳转页面”的具体断点时逐项修复；不批量迁移 Page-only 工具，不新增 Agent/DAG，也不为扩大 Headless 数量做架构改造。
- 同一轮参数路由复核确认：`solar_terms` 已有无参数读取 App 当前节气的专用 Headless 分支；`ziwu_liuzhu` 已有设备本地时间注入、已确认槽位保留和缺项追问分支；小六壬、易经、梅花、剂量、保存命盘等也各有专用参数/授权处理。它们不是本次新发现的缺口，不重复改造。
- 工具执行的统一硬门槛不变：意图与槽位解析 → 参数校验 → App 原有函数实际执行 → 结果结构/参数/sourceIds 校验 → 将真实结果交给 AI 归纳解释。没有真实成功结果或来源时不得自动解读成事实。

### 45.4 问诊助手与知识来源边界

- 结构化问诊仍由现有 `TcmInterviewConversationController` / `DiagnosticEngine` 执行；AI 可以解释已产生且已校验的辨证结果，但不能代替引擎输出证型或改写 `DiagnosticRules`。
- 当前 free-text 症状到规范十问字段的“候选提取—原文证据—用户确认—仅追问缺项”适配闭环仍未实现。该功能受 B 的生产 RedFlag detector 医学审核和 fail-closed 证据约束；detector 缺失时 Gate 必须保持 REVIEW_REQUIRED/UNKNOWN，不能绕过或自造医学规则。
- 已医学审核的知识库不重复审核。经典、医案、讲稿和其他知识解读只要求 AI 回答挂接稳定 `sourceId`，并可打开 App 内实际资产/章节/医案记录。纸本底本、版本、卷页、影印本坐标不再作为普通知识回答验收门槛。
- 只有实际检索未命中、条目不存在、sourceId 无法解析/打开或必需条目字段确实为空时，才说明对应知识项未找到；不能使用模型记忆补造医学内容/来源，也不能因外部书目字段未校验就声称本地知识库无来源。

### 45.5 云端与本地执行边界

- 云端职责：源码审计、精确范围 Dart/Kotlin 测试、Flutter regression、Android arm64 验证 APK、Manifest/ABI/SHA-256、Native tests、文档、PR 集成和合并后主线 CI。
- Find N2 真实设备场景统一为本地验收，不列为云端待办，也不能用 CI 构建替代：设置页手动选择 GPU/CPU，各至少 20 轮；覆盖文字/图片/语音；Activity recreation、进程 force-stop/restart 和会话恢复；应用内清除 AI 数据后 force-stop/restart（设备重启如执行也记录）；Debug TRACE 核验每轮 backend 与 trace_id 全链。
- 本地证据必须记录设备/Android/App SHA/模型版本或 SHA/Native 实际 backend/轮次/脱敏 trace_id、关键事件和结果。未知项标 UNKNOWN，不伪造 PASS。
- AI 数据清除代码与自动化已有实现；混合 SQLite 的系统备份/设备迁移副本和旧版共享图片归属仍是产品/数据边界风险。不得删除整个共享数据库/临时目录，也不得全局关闭 Android Backup 来伪装清除完成；非 AI 数据与已安装模型按既有契约保留。

### 45.6 收尾边界

- C：来源定位闭环已经完成，不做纸本考据，不重复医学审核。
- D：已有工具能力在当前助手对话内调用；只修具体、可复现的分流或参数契约错误，不扩张架构。
- B：生产自然语言/视觉/语音红旗检测器审核证据缺失前，不开放自然语言自动辨证。
- A/E/F：真实设备验收由本地执行，不占用云端任务列表。


## 46. 2026-11-15 PR #177 合并后的最终云端收口

### 46.1 主线与自动验收

- 本节当前基线：`master @ 5b2c3d8738128a5965e54f807719eb2d6fe16635`。
- PR #177（AI 能力审计与执行台账收口）最终 head：`64c1729b6bcbb3a6879750cf596e758a8138da78`；squash merge：`4e8885f6d87bc55e19820e6d68350d70a52e3b27`。
- PR 精确 head workflow `43682352558` 终态 SUCCESS：Flutter regression job `132715497320` SUCCESS；Android arm64 verification APK/Manifest/ABI/SHA-256/Native tests job `132716569251` SUCCESS。
- 合并后 master Flutter Tests run `43685797528` 与 Flutter Quality Gate run `43685797546` 均以精确 master SHA `5b2c3d8738128a5965e54f807719eb2d6fe16635` 终态 SUCCESS。前者的 Flutter regression job `132725887264` 和 Android arm64 verification APK/Manifest/ABI/SHA-256/Native tests job `132726914027` SUCCESS；后者 Analyze and test job `132725886994` SUCCESS。
- PR #177 仅改 `docs/ai-capability-audit.md` 与本台账，没有修改运行时代码、DiagnosticEngine/DiagnosticRules、剂量/排盘算法或知识库内容。

### 46.2 当前能力收口状态

- AI 与 App 的职责边界、工具执行校验、知识库 sourceId 可打开定位、optional/default 参数规则，已在规范和本台账统一。知识库已有且能打开的内容不标 MISSING；不做纸本底本、版本、卷页考据，不重复审核已审核知识库。
- 常规工具 17/23 已有 Headless executor；其余 6 项 Page-only 保留现有知识检索、个人数据授权或领域隔离边界。不为扩大数字批量迁移。
- 云端代码和 CI 收尾已完成。没有证据支持再改造其他工具路由；不重复执行已通过的泛化测试，不新增 Agent/DAG、第二套 Orchestrator、云端 API、向量数据库或无明确失败证据的架构。
- 自然语言问诊的**候选理解与规则问项映射代码已落地**：master commit `5b2c3d8738128a5965e54f807719eb2d6fe16635`（`feat(ai): map confirmed symptom slots into existing rule interview`）把 App 的十问题目 ID/原选项 schema 传给本地 E4B；E4B 仅能提出既有选项候选，并提供用户原文连续证据。Dart 再校验候选 ID、选项白名单、原文证据与题目唯一性；UI 展示题目/答案/证据，由用户逐项确认；确认答案交给 `TcmInterviewConversationController`，控制器二次校验后按 `DiagnosticEngine` 原题目顺序消费已确认项、跳过这些已回答题目并继续追问未回答项。待确认候选随问诊任务快照保存/恢复。未确认候选不会写入引擎，模型不能输出证型、诊断、方剂或剂量。
- 该 commit 涉及 Native E4B schema 提示、Dart 候选结构/证据验证、用户确认 UI、控制器适配和任务快照 schema v3；针对无效选项、非原文证据、候选 ID/答案、确认/取消、任务保存/恢复已有回归。合并后 master Flutter Tests run `43685797528`（Flutter regression + Android arm64 verification）与 Quality Gate run `43685797546` 均在精确 head `5b2c3d8738128a5965e54f807719eb2d6fe16635` SUCCESS。此为 CODE + TEST + CI 证据，不等于生产临床输入已开放或 E4B 真机语义验收通过。
- 问诊适配代码仍受独立安全门禁约束：`LocalAiInterviewScreen._extractSymptoms()` 在调用 E4B 前要求 RedFlagGate CLEAR；Android `MainActivity` 的 `extractSymptoms` MethodChannel 也要求 NativeRedFlagExecutionBoundary CLEAR。Flutter 页面 Gate 为测试注入 seam，Native detector 当前仍为 host/test injection only、默认 `null`；测试使用的 `testOnlyReviewedNoMatchRedFlagGate` 明确是合成夹具，不是医学 detector，绝不能进入生产。生产自然语言/视觉/语音 RedFlag detector、审核版本、覆盖证明、责任审批和处置文案仍 MISSING，B 继续 `PARTIAL / RELEASE BLOCKED`。
- 因此，当前**候选提取—用户确认—规则问项映射代码已完成，但生产自由文本问诊仍 BLOCKED**。下一步不是重写槽位适配器，也不是复审知识库；仅在外部责任方提供经审核 detector 规则/版本/覆盖和处置文案后，再接入生产 Flutter/Native detector，并针对真实 Gate 行为补齐正负向入口回归。此前绝不把 Gate 的 REVIEW_REQUIRED/UNKNOWN 降级为 CLEAR，也不使用模型 prompt 或自造规则替代医学审核。

### 46.3 本地设备验收交接（非云端待办）

以下项目只在用户本地 OPPO Find N2 执行；云端不得代报 PASS：

1. GPU：在 App「设置 → 本地 AI → E4B 推理后端」选择 GPU，加载模型，核对 Native 实际 backend 为 GPU，连续完成至少 20 轮。
2. CPU：在同一设置入口选择 CPU，核对偏好持久化和 Native 实际 backend 为 CPU，连续完成至少 20 轮；不需要 Debug Intent、ADB 参数或后台改配置。
3. 模型运行中切换 GPU/CPU，确认旧 Engine/Conversation 被安全释放并重建、已完成对话历史恢复、未完成/状态未知请求不自动重放；初始化失败时可选择另一 backend 重试。GPU fallback CPU 时必须分别记录用户选择与 Native 实际 backend。
4. GPU/CPU 两组分别覆盖多轮文字、图片、语音；记录空回复、state:7、fallback 和实际 backend。当前 GPU EngineConfig 的 audioBackend 仍为 CPU，不得把音频路径记作 GPU。
5. Activity recreation、force-stop/restart、原会话恢复；比对 SQLite transcript、Flutter UI、Native successful-turn history 和问诊 task snapshot，未知状态不盲目重放。
6. 用合成数据执行“清除全部 AI 数据”，随后 force-stop/restart 复查 AI 会话、消息、问诊快照、AI 附件、Native runtime cache、TRACE 已清除；同时确认非 AI 数据和已安装模型保留。
7. Debug 开启 TRACE，核对同一轮 trace_id 从输入、路由、检索、模型、参数校验、工具执行、结果校验、持久化到最终展示的实际事件；不得记录正文、prompt/response、症状、附件路径或媒体内容。生产 PREFLIGHT/RED_FLAG 未有 detector 覆盖的节点保持 MISSING/UNKNOWN。
8. 每条记录附设备型号、Android 版本、App commit/version、APK SHA-256、模型版本/SHA-256、Native 实际 backend、轮次、脱敏 trace_id、结果和必要截图。未实际执行的项目记 UNKNOWN。

### 46.4 非代码决策边界

- AI 对话行与非 AI 数据目前共用 `nihaisha.db`；Android backup 规则不能按 SQLite 行选择性排除。当前不得全局关闭备份或排除整个数据库。是否接受混合数据库备份、或批准后续 AI 独立数据库迁移，需要产品侧明确数据保留决策；在决策前保持现有备份行为并披露边界。
- 旧版本共享临时图片所有权仍 UNKNOWN；没有所有权证据不得批量删除共享 temp 文件。
- 除上述本地验收及明确的外部医学审核/数据保留决策外，本轮没有剩余可由云端安全闭环的运行时代码任务。云端后续只处理本地实测或外部审核材料揭示的具体可复现问题。


## 47. 2026-11-15 用户可手动切换 E4B GPU/CPU 与真机验收文件

### 47.1 主线基线与工作分支

- 工作基线：master @ 6e49b7346acccfdea18f400c07ebb3896ceed937（PR #180 合并后）。
- 本项独立分支：feat/find-n2-user-selectable-ai-backend-2026-11-15。
- 本节记录实现范围与验收要求；代码分支 CI 尚未终态前，不标记通过，不将本地设备验收计为云端 PASS。

### 47.2 用户选择和 Native 运行协议

- 设置页新增「本地 AI → E4B 推理后端」，GPU / CPU 两种选择在 Debug 与 Release 均可使用；用户偏好写入 Android App 私有 SharedPreferences，默认 GPU。
- MainActivity 新增 setBackendPreference MethodChannel 操作，并在 getModelStatus 同时返回 preferredBackend 与 backend。前者是用户选择，后者是 Native 实际运行状态。
- 运行中切换通过现有 LocalAiActivityTaskLifecycle 单线程队列串行执行：释放旧 Conversation / Engine，按新偏好重建；只回放 conversationHistoryTurns 中已经成功完成的轮次，不重放当前 in-flight 或 UNKNOWN 请求。
- GPU 模式复用既有 GPU/视觉 GPU、音频 CPU 配置；CPU 模式语言/视觉/音频均使用 CPU。GPU 初始化或后续恢复若实际回退 CPU，状态中必须如实返回 CPU，界面不能把偏好 GPU 伪装成实际 GPU。
- 新后端初始化失败时，已保存用户偏好并保留此前成功轮次；设置页展示错误，用户可选择另一 backend 重试。Native Debug Intent 仅保留为无已保存用户偏好时的兼容验收入口；一旦用户保存选择，用户选择优先。

### 47.3 本批次代码和测试

- Native：MainActivity.kt、LocalAiBackendSelectionPolicy.kt；偏好持久化、运行中重建、实际 backend 与用户偏好分离。
- Flutter：LocalAiService / LocalAiModelStatus、LocalAiBackendSettingsTile、SettingsScreen；设置页可手动切换并显示实际 backend/fallback，失败后可选择另一项或重新尝试所选 backend。
- 自动化：LocalAiBackendSelectionPolicyTest 覆盖 GPU/CPU 白名单、默认 GPU、Release 用户选择、Debug Intent 优先级；local_ai_service_test.dart 覆盖 MethodChannel 参数和旧 status 默认兼容；local_ai_backend_settings_tile_test.dart 覆盖选择、失败切换和 fallback 重试。
- 需要在精确分支 head 上运行 Flutter 全量回归、Android arm64 APK/Manifest/ABI/SHA-256 与 Native tests；只有终态成功后才能更新本节 CI 证据。

### 47.4 Find N2 本地验收执行文件

- 新增 docs/find-n2-local-ai-acceptance-checklist.md。按该文件执行 B-01 用户选择、G-01 GPU 至少 20 轮、C-01 CPU 至少 20 轮、两种 backend 的图片/语音、Activity/进程恢复、AI 数据清除和 TRACE。
- 文件明确区分用户偏好和 Native 实际 backend；明确 GPU 模式音频仍走当前 CPU 音频配置；不再要求用户通过 Debug Intent / ADB 参数切换 CPU。
- 真机记录只保存脱敏摘要与实际状态。未执行项为 UNKNOWN；云端代码测试、APK 构建和模拟环境均不能替代 Find N2 TRACE。

### 47.5 不变边界

- AI 继续只负责理解、参数澄清、调度、总结和解释；确定性排盘、问诊、剂量和其他业务计算仍由 App 执行。
- 只有 App 真实执行、参数和结果通过校验的数据才能交 AI 解读。
- 不改变 DiagnosticEngine / DiagnosticRules / 十问 / 剂量或玄学计算规则；不重审已审核知识库，不做经典医案外部卷页考据。
- 除本后端手动选择与本地验收交接外，不扩张模型管理架构，不增加后台改配置步骤。

## 48. 2026-11-15 知识库引用口径收敛：关闭外部底本/卷页待办

- 本节覆盖旧台账中所有将 bookId/chapterIndex、纸本底本、版本、卷页或影印本坐标标为完成门槛的历史记录。此前记录保留为审计历史，不再作为当前待办或发布阻断。
- 当前唯一要求：AI 对知识库事实的引用必须有稳定 sourceId，且该 ID 能在 App 内打开对应知识条目、章节或医案记录；回答应附可点击链接或能直接定位的备注。
- 不要求为已存在且可打开的知识库内容额外补充外部纸本版本、卷页、底本或影印本坐标；不以外部书目元数据缺失标记知识库内容 MISSING；不重复医学审核已审核知识库。
- 只有本地条目确实不存在、检索未命中/失败、sourceId 解析或打开失败，或回答所需字段在对应条目中确实不存在，才说明具体本地知识缺项。不得以模型训练记忆补齐缺失内容。
- C 工作流保留 PARTIAL 的原因只限于黄金检索集实际揭示的召回覆盖、相关性、排序、上下文和 sourceId 链路问题；不得把历史 bibliographic locator MISSING 计入 C 的剩余工作或发布条件。
- 本项不改既有知识库内容，不改检索 query、召回上限、排序、去重或 FTS5；只统一验收口径和关闭无意义的考古式来源核验待办。

## 49. 2026-11-15 PR #182 合并：对话式问诊缺项追问与远端收尾

### 49.1 基线与集成证据

- 当前 master 基线：`4398bc365c43718b105c06f66ab13b106b21ede2`；PR #182 已 squash merge。
- PR 分支：`feat/ai-natural-language-interview-clarification-2026-11-15`；最终 head：`d87649f36dd7ad574fa6d08f5533bb1feeecd5a0`。
- PR workflow run `43703324830` 终态 SUCCESS：Flutter regression job `132779225485` SUCCESS；Android arm64 CI verification APK / Manifest / ABI / SHA-256 / Native unit tests job `132780243139` SUCCESS。分支验证 job 为条件跳过；Flutter regression 已包含静态分析、AI 合同回归和全量 Dart 回归。
- 合并提交：`4398bc365c43718b105c06f66ab13b106b21ede2`。合并后 master Flutter Tests run `43704033073`：Flutter regression job `132781138541` 已 SUCCESS，Android arm64 APK/Native tests job `132782306566` 在本次台账记录时仍 IN_PROGRESS；Quality Gate run `43704033047`：静态分析和 Dart 全量测试已 SUCCESS，Android Native unit tests 仍 IN_PROGRESS。只有这些主线运行均到终态 SUCCESS，才可将合并后 CI 标为 PASS。
- 本批次只处理助手内自然语言问诊交接、原始自述保存及对应测试；没有修改 `DiagnosticEngine`、`DiagnosticRules`、剂量/排盘/玄学计算规则、知识库正文或 Find N2 硬件配置。

### 49.2 对话问诊交互闭环

- 用户在助手对话中提出“帮我诊断/辨证”请求时，现有 `AssistantConversationOrchestrator` 将其路由到 `structured_diagnosis` 内联能力，不要求先跳转独立问诊页面。
- 首轮由本地 E4B 根据 App 提供的十问题目 ID、题干和合法选项 schema 理解用户自述；候选必须通过题目 ID、既有选项白名单、唯一性及用户原文证据校验。
- `LocalAiSymptomDraft` 保留传给模型并用于证据验证的原始 `sourceText`。用户确认候选后，原始自述与结构化摘要一并写入问诊任务 transcript；按钮文案不得冒充用户输入。该原文丢失问题已由 PR #182 修复，并有 service 与 widget 回归断言。
- 经过用户确认的既有选项才进入 `TcmInterviewConversationController`；控制器继续按原有问诊顺序执行，已确认项跳过，只追问缺项。未确认候选、模型自由文本和模型推断不得直接写入 `DiagnosticEngine`。
- 当前待答单选项可以接受自然语言：Native E4B 只能在该题现有选项中提出候选并给出原文证据；无法唯一映射时提出澄清。最终仍由用户选择 App 原有选项，控制器再写入规则问诊状态。舌脉及多选项继续使用 App 原有结构化控件，不伪称已经支持全部题型的自由文本自动提交。
- 问诊完成后的辨病辨证结果来自 App 既有规则执行，并须关联本地知识库来源；AI 负责解释规则结果与知识依据，继续讲解病机、治法、方剂配伍、针灸及经典/医案关系。AI 不修改规则，也不得把自身推断包装成诊断结论。

### 49.3 统一执行边界确认

- AI 是交互、理解、参数澄清、能力调度和结果解释中枢；App 原有确定性模块负责排盘、规则问诊、剂量和其他实际计算。
- 只有 App 实际执行且结果通过校验后，才将其交给 AI 解读；参数不足时只追问缺项，不得臆造默认值、工具结果或业务字段。
- 工具助手、学习助手和玄学助手继续遵循第 45.3 节的统一顺序：意图/槽位解析 → 参数与权限校验 → App 原能力实际执行 → 结果结构/参数/sourceIds 校验 → AI 归纳解释。当前不批量迁移 6 项 Page-only 能力，不新增 Agent/DAG 或第二套执行器。
- 经典、医案和学习资料只以 App 内稳定 `sourceId` 作为可回查引用；能打开的知识条目不标 MISSING，不补纸本版本/卷页考证，不重复审核已审核知识库。仅实际检索未命中、条目不存在或 sourceId 无法解析/打开时说明本地知识缺项。

### 49.4 云端与本地任务清单

**云端已完成或可继续完成的工作：**

- 自然语言问诊入口、候选抽取、证据校验、用户确认、缺项追问、原文持久化：已合并 PR #182。
- E4B GPU/CPU 用户手动选择、偏好持久化、Native 实际后端反馈、切换失败后选择另一后端重试：已合并，见第 47 节。
- 工具/学习/玄学结果的既有执行后校验与 AI 解释、知识库 sourceId 直达：按第 45.3、46.2 和第 48 节保持，不重复扩张。
- 除本节记录的本地设备验收或本地实测发现的明确可复现软件缺陷外，本轮不保留新的云端运行时代码待办。

**必须在本地 OPPO Find N2 执行的工作：**

- `docs/find-n2-local-ai-acceptance-checklist.md` 是正式执行文件；不是云端待办，也不能由 CI APK 构建替代。
- B-01：设置页手动切换 GPU/CPU，验证用户偏好、Native 实际 backend、重启持久化及失败后切换另一 backend。
- G-01 / C-01：GPU、CPU 分别完成至少 20 轮；核对实际 backend，不能把 GPU fallback CPU 或 GPU 模式下仍走 CPU 的音频算作 GPU 通过。
- ATT-01：GPU/CPU 分别测试图片和语音输入、取消/权限失败、结果持久化。
- REC-01：Activity recreation、force-stop/restart、原会话恢复；比较 SQLite、Flutter transcript、Native completed-turn history 和问诊 task snapshot。
- CLR-01：执行“清除全部 AI 数据”后 force-stop/restart，核对 AI 会话、消息、问诊快照、附件缓存、Native runtime cache、TRACE 的清除，同时确认非 AI 数据与已安装模型按契约保留。
- F-01：Debug TRACE 覆盖输入、路由、检索、Native 模型、参数校验、工具执行、结果校验、持久化和展示；缺少生产 detector 的安全阶段仍记录 UNKNOWN/MISSING。
- 本地记录设备/Android/App commit 与 APK SHA-256/模型版本与 SHA-256/Native 实际 backend/轮次/脱敏 trace_id/结果。没有设备证据一律 UNKNOWN，不提交原始症状、会话、媒体或密钥。

### 49.5 原临床检测器阻断记录（已被第 50 节取代）

- 本节保留此前把问诊模拟按临床分诊系统设计时的阻断记录，仅作为历史决策轨迹。
- 2026-11-15 用户明确最终产品定位后，生产临床 RedFlag detector、医学审核版本、临床覆盖证明和医师签字不再属于本学习软件的功能准入条件；不继续按本节建立或等待这些材料。
- 本节为历史边界记录；当前产品要求以第 50、51 节最新定义为准，不再把问诊限定为仅模拟学习或以固定免责声明限制完整诊疗推理教学。
- 混合 SQLite 数据库备份范围、旧版本共享临时图片所有权仍属于产品数据保留决策；没有决策与所有权证据，不删除整个数据库/临时目录，也不全局关闭 Android Backup。
- 不再把 Find N2 真机项目、纸本底本/版本/卷页考证、重复知识库医学审核、无具体缺陷证据的工具迁移或无意义的泛化测试列为云端下一阶段任务。


## 50. 2026-11-15 产品定位更新：完整诊疗学习与结果解释

本节替代此前将问诊限定为“仅模拟学习”的产品表述；当前职责、验收和数据边界以第 51 节为执行口径。

- 产品教授完整诊疗推理：问诊、辨病、辨证、病机、治法、方剂、针灸、经典依据与医案复盘。
- 问诊助手可以接收用户自身体验、书籍、经典医案或假设病例作为输入；AI 负责理解、追问和解释，App 既有确定性规则负责实际问诊与辨证。
- 系统诊断结论必须来自 App 既有规则执行结果并有本地知识库可追溯依据；AI 不得仅凭自身推断生成诊断。
- 工具助手、学习助手、玄学大师也必须能够分析 App 实际返回的结果并支持进一步追问。
- 简洁急重症求助提醒可保留；不建设复杂临床分诊系统。
- 数据清理沿用当前单库和现有 AI 数据清除机制，不拆库、不新增加密或复杂备份策略。

## 51. 2026-11-15 当前执行准则与收尾顺序

### 51.1 统一产品和技术边界

1. AI 是交互与理解中枢：负责意图识别、参数提取、缺项追问、能力调度、知识检索、结果归纳与解释。
2. App 原有确定性代码负责排盘、规则问诊、剂量计算及所有已登记业务执行；不得由模型代算、伪造或覆盖。
3. 诊断结论必须来自 App 原有规则执行并关联本地知识库可追溯依据；AI 可以解释、比较和串联知识，但不得把自身推断包装成诊断。
4. 用户在助手对话内提出需求，缺参就在当前对话追问；参数齐备后调用 App 已有能力，结果校验通过后直接解释，不要求用户无故跳转独立工具页面。
5. 问诊助手、工具助手、学习助手、玄学大师都必须支持分析真实执行结果和继续追问。输出明确区分 App 结果、知识库来源和 AI 解释。

### 51.2 数据清理收敛

- 只使用当前单一 SQLite 数据库，不建设第二套 AI 数据库，不做数据库迁移。
- 不增加 SQLCipher、复杂密钥管理、加密迁移或新的备份策略；不改变 Android 全局备份行为。
- 沿用现有 AI 数据清理逻辑，清除 AI 会话/消息/问诊任务、AI 附件缓存及 TRACE；必须保留非 AI 业务数据与已安装模型。
- 只有出现可复现的清理遗漏或误删，才增加针对性修复和回归。旧台账中的双库/备份/加密讨论仅保留为历史记录，不再是当前任务或发布门槛。

### 51.3 本阶段云端执行顺序

1. **DONE — 问诊结果解释收敛**：PR #186、#188 已移除残留的“仅模拟学习”限制，问诊助手可处理用户自身体验、经典/医案和假设病例；基于 App 实际规则结果与可追溯知识库来源解释辨病辨证、病机、治法、方剂和针灸，不修改 DiagnosticEngine / DiagnosticRules。
2. **DONE — 四类助手结果闭环复核**：问诊、工具、学习、玄学已复核现有执行路径、参数/结果校验、sourceId、自动解读和续问。既有 Orchestrator、ToolRouter、KnowledgeContextBuilder 已覆盖所需职责，没有重建或批量迁移。
3. **DONE — 定向验收**：已有回归覆盖未成功/校验失败不进入事实性解释、成功结果保留来源、参数缺项追问和知识来源状态；本轮新增结果解释入口的 PREFLIGHT/RED_FLAG NOT_APPLICABLE 事件断言。MISSING/UNKNOWN 保持真实缺失语义，不伪造 PASS。
4. **DONE — CI 与文档收尾**：PR #186/#187/#188 分支验收后小批量合并；最终 master `51276fc` 的 Flutter Tests 与 Flutter Quality Gate 均 SUCCESS。详细证据见第 52 节。文档记录不替代本地设备验收。
5. **LOCAL / UNKNOWN — 本地设备事项**：Find N2 上的 E4B GPU/CPU 多轮、图片/语音和进程恢复只保留为本地验证项；没有设备证据就标 UNKNOWN，不阻断已完成的云端代码收尾。

### 51.4 明确不做

- 不新增 Agent/DAG、第二套 Orchestrator、ToolRouter、知识检索器或数据库。
- 不批量迁移 Page-only 工具，不为了覆盖数量增加功能。
- 不新增双数据库、SQLCipher、复杂备份与密钥恢复体系。
- 不新增与当前具体缺陷无关的泛化测试、医学 detector 或临床分诊体系。
- 不降低现有测试门槛，不删除失败测试，不伪造 CI、设备或知识来源证据。


## 52. 2026-11-15 本轮云端收尾与验收证据

### 52.1 合并记录

| PR | 最终分支 HEAD | 合并提交 | PR 工作流 | 结果 |
|---|---|---|---|---|
| #186 问诊结果解释与知识来源 | `19e017122398ddbf61c135b258719148aa501541` | `320a47e633a5b1b6d41aea5878988b1b5e420e8c` | `43718741337` | SUCCESS |
| #187 项目身份、README、关于页与 Fork 维护策略 | `f246e84b0e3aed2f31b8835076b692b3e573840d` | `d0206f30dceee5200eca47186927e8c68aeda7df` | `43720592165` | SUCCESS |
| #188 问诊定位、Native 提示与 TRACE 合约 | `e7e97c8489e9c46d844cc0d1848d2fe18908cf64` | `51276fc3b4b7148bce725a8e48297dbfc88c3fd5` | `43721472623` | SUCCESS |

- PR #186：Flutter regression job `132826201029` SUCCESS；Android arm64 APK / Manifest / ABI / SHA-256 / Native unit tests job `132827570078` SUCCESS。
- PR #187：Flutter regression job `132831908755` SUCCESS；Android arm64 验证 job `132833298347` SUCCESS。
- PR #188：Flutter regression job `132834879659` SUCCESS；Android arm64 验证 job `132836314305` SUCCESS。
- 上述 PR workflow 中的 Branch validation job 按 workflow 条件 SKIPPED；不将其写成失败，也不替代已实际执行的 Flutter 全量回归和 Android 验收 job。

### 52.2 最终主线 CI

- 最终主线：`master @ 51276fc3b4b7148bce725a8e48297dbfc88c3fd5`（PR #188 合并后）。
- Flutter Tests：run `43722702448` SUCCESS；Flutter regression job `132837912259` SUCCESS；Android arm64 APK / Manifest / ABI / SHA-256 / Native unit tests job `132839385819` SUCCESS。
- Flutter Quality Gate：run `43722702481` SUCCESS；Analyze and test job `132837912358` SUCCESS，包含静态分析、Dart test suite、Android Native unit tests 与 Find N2 arm64 Debug APK 构建。
- PR #187 合并后的中间主线 `d0206f30dceee5200eca47186927e8c68aeda7df` 也已通过 Flutter Tests run `43721511757` 和 Flutter Quality Gate run `43721511820`，两者均 SUCCESS。
- 云端证据只证明提交代码、自动化测试和 APK 构建通过；不代表 OPPO Find N2 真机性能、多模态或进程恢复验收已完成。

### 52.3 四类助手闭环复核结论

- **问诊助手**：可接收用户自身体验、经典/医案和假设病例；AI 理解表达、整理已确认内容并追问缺项。既有 `TcmInterviewConversationController` / `DiagnosticEngine` 执行规则问诊和辨病辨证。结果解释提示要求区分 App 规则结果、知识库原文与 AI 归纳；诊断性解释必须对应本轮 App 结果和可追溯知识库 sourceId，缺少依据时标 MISSING。
- **工具助手**：沿用现有工具定义、参数 schema、headless/page 执行能力和统一结果协议。缺参留在当前助手对话追问；只有工具 SUCCEEDED、参数匹配且结果校验通过、来源标识有效时才进入自动解释。失败、未执行、参数不匹配或结果无有效来源的结果不作为已验证事实交给模型。
- **学习助手**：沿用 `AssistantKnowledgeContextBuilder`，按检索状态提供实际命中的知识条目、sourceId 和可定位引用；未命中、部分命中或失败按真实状态呈现，不用模型记忆补齐知识库缺项。
- **玄学大师**：排盘、历法和相关计算继续由 App 现有确定性工具执行；AI 解释工具真实返回字段和对应来源，可围绕已验证结果继续追问，不重新计算或伪造盘面。
- 复核未发现需要新增第二套 Orchestrator、ToolRouter 或 KnowledgeContextBuilder 的断点；没有批量迁移 Page-only 工具。

### 52.4 Native 提示与 TRACE 口径收敛

- Android Native 全局问诊提示与产品定位统一：允许分析用户自身体验、经典/医案和假设病例；实际辨病辨证仍由 App 原有确定性代码执行。AI 可解释 App 已返回且通过校验的病机、治法、方剂组成/配伍、剂量字段、针灸思路和经典依据；不得自行选方、计算剂量、伪造或覆盖业务结果。
- 清除旧版“仅模拟学习”框架及泛化的个体治疗内容禁令；保留简明急重症求助提醒。不新增临床 detector 或把 detector 作为普通问诊入口的准入门槛。
- 正常 `requireAssessment=false` 问诊发送和结果解释路径将 `PREFLIGHT` / `RED_FLAG` 记录为 `NOT_APPLICABLE`，错误码分别为 `PREFLIGHT_NOT_REQUIRED`、`REDFLAG_ASSESSMENT_NOT_REQUIRED`。这不表示 detector 已评估、风险已清除或安全 PASS；只有明确要求实际评估的路径才使用真实评估结果，应评估但未配置时标 UNKNOWN。
- 结果解释入口已补充对应 TRACE 回归，确保真实事件与合约、Find N2 验收文档一致。

### 52.5 范围与不变项

- 本轮没有修改 `DiagnosticEngine`、`DiagnosticRules`、问诊题目/选项、方剂规则、剂量计算或排盘/历法计算逻辑。
- 沿用单一 SQLite、既有 AI 数据清除逻辑；不拆分数据库，不新增 SQLCipher、复杂密钥管理、复杂备份规则或 Android 全局备份变更。
- 不新增 Agent/DAG、第二套执行器/路由器/知识检索器、临床 detector 或临床分诊系统。
- README 与「关于」页统一使用本仓库产品名称和当前安装包版本信息；保留 GitHub Fork 与上游来源，明确上游变更需人工评估、审查和同步，不使用上游版本号、Release 或 APK。

### 52.6 唯一剩余验收：OPPO Find N2 本地设备

以下内容不能由 GitHub CI 或 arm64 Debug APK 构建替代，实际设备证据补齐前一律 UNKNOWN：

- 按 `docs/find-n2-local-ai-acceptance-checklist.md` 验证 GPU 与 CPU 各至少 20 轮，并记录 Native 实际 backend，不能把 fallback 误记为目标后端通过。
- GPU/CPU 图片与语音输入、权限/取消分支、Activity recreation、force-stop/restart、原会话及问诊 task snapshot 恢复。
- 执行「清除全部 AI 数据」后强停重启，核验 AI 会话、消息、问诊快照、附件缓存、Native runtime cache 与 TRACE 清除，同时确认非 AI 业务数据及已安装模型保留。
- 核验脱敏 TRACE 的输入、路由、检索、Native 模型、参数/结果校验、持久化和最终展示关联；不提交原始症状、prompt、response、媒体、文件路径或密钥。

### 52.7 云端收尾结论

第 51.3 节第 1 至 4 项云端任务在 PR #189 合并时完成收口。随后复核运行时代码时，仍发现问诊助手未接入现有 App 医案检索的具体断点；该断点已由 PR #190 修复并通过分支全量 Flutter 与 Android arm64 CI。后续状态和证据见第 53 节。除 Find N2 本地验收结果揭示的具体、可复现软件缺陷外，不再扩展无关功能、检测器、数据库或泛化测试。


## 53. 2026-11-15 二次复核：问诊医案按需检索

### 53.1 发现与修复

- 二次代码复核发现：问诊助手的知识检索调用显式设置 `includeMedicalCases: false`，导致问诊结果解释虽然要求结合经典/医案，但实际检索上下文不会返回 App 已有医案条目。
- PR #190 将医案检索接回问诊对话，但不在每一轮普通问诊中无条件解析和索引完整医案库。仅当当前检索查询明确包含“医案”“病例”或“案例”时，才启用现有医案检索。
- 用户可以在同一问诊对话中继续提出医案/病例对照请求；AI 仍只负责理解请求和解释检索结果，医案检索由现有 `AssistantKnowledgeContextBuilder` 执行。
- 自动辨病辨证结果解释继续走常规知识检索路径，解释 App 已执行并通过校验的规则结果、病机、治法、方剂、针灸和实际命中的经典依据；不因普通问诊消息加载完整医案索引。

### 53.2 来源与性能边界

- 医案引用使用稳定 `medical_case:<seq>` sourceId 和 `medical_case:internal-seq:<seq>` App 内部条目定位；引用注明为 App 医案库整理条目，不将整理案例冒充已核验的古籍原始出处。
- 现有医案首次载入和索引存在数秒级开销。首次尝试将医案检索无条件加入每轮问诊后，问诊 UI 全量回归出现 9 项失败；核对后将触发条件收敛为用户明确提出医案/病例/案例对照。修订后原有交互回归恢复通过。未删除测试、未降低验收要求，也未修改医案数据或诊断规则。
- 仅修改 `lib/screens/local_ai_interview_screen.dart` 与 `test/assistant_knowledge_context_test.dart`。未修改 `TcmInterviewConversationController`、`DiagnosticEngine`、`DiagnosticRules`、问诊题目、方剂/剂量规则、排盘引擎或医案资产。

### 53.3 合并与自动验收证据

| 项目 | 证据 | 结果 |
|---|---|---|
| PR | [#190](https://github.com/just2512/nihaixia-app/pull/190) | MERGED |
| PR 分支 HEAD | `d17553128bcd20b1f631b60be7eb14d9091c6706` | 已合并 |
| Squash merge | `1c92a06851951cd03648efa7b05489889e90bf8c` | master |
| PR workflow | [run 43725491481](https://github.com/just2512/nihaixia-app/actions/runs/43725491481) | SUCCESS |
| Flutter regression | job `132846424133` | 1,596 passed / 15 skipped / 0 failed |
| Android arm64 验证 | job `132847671063` | SUCCESS：Debug APK、ABI/SHA-256、Native 单元测试及结果 XML 校验 |
| Android APK 证据 | artifact `14166362286` | 已上传 |
| Android 单元测试报告 | artifact `14166204085` | 已上传 |
| 检索黄金快照 | artifact `14165879825` | 已上传 |

- PR workflow 的 Branch validation job 按现有 workflow 条件 SKIPPED；不计为失败，也不代替上表实际运行的 Flutter 全量回归和 Android arm64 验收。
- 以上为分支 CI 证据；合并后的 master Flutter Tests 与 Flutter Quality Gate 应以提交 `1c92a06851951cd03648efa7b05489889e90bf8c` 对应的主线 workflow 最终状态为准。CI 不替代 Find N2 真机验收。

### 53.4 收尾状态

- 问诊助手现有链路：用户在当前对话提出需求 → AI 理解/追问 → App 既有规则问诊执行 → 结果校验 → 结合本轮可追溯知识库条目解释；用户明确要求医案对照时再按需检索医案库。
- 四类助手的 AI/App 分工、工具结果校验、知识来源状态和单一 SQLite 数据清理边界均不变。
- 云端代码任务至此收尾；Find N2 GPU/CPU 多轮、多媒体、进程恢复及清除 AI 数据后的真机验证仍按第 52.6 节保留为 LOCAL / UNKNOWN，不能由 CI 或 Debug APK 构建替代。


## 54. 2026-11-16 助手业务结果门禁收口与玉匣灵兆对话执行

### 54.1 结果真实性门禁已进入 master

PR #196 已合入 master，merge commit：`2ab2d9e68d125feb8b0d0ef1b35aef6cc1e97afe`。
- SUCCEEDED 必须同时具备结构化输出和真实 sourceIds；页面路由标识不能冒充业务引擎/数据来源。
- 旧 Page Tool String 返回仍可在用户时间线查看，但状态为 UNKNOWN，不自动解读、不进入当前或恢复后的模型事实 transcript。
- FAILED、CANCELLED、NO_RESULT、UNKNOWN 不作为业务事实回放；AWAITING_PARAMETERS 澄清状态仍然保留。
- CI：run `43787526563` Flutter regression 与 Android arm64 均 SUCCESS；run `43787521411` 静态分析、changed tests 和 test-pairing SUCCESS。

### 54.2 玉匣灵兆当前时辰查询进入同一对话

本次小切片在 PR [#197](https://github.com/just2512/nihaixia-app/pull/197)：
- 将现有 `shiChenIndexOf / shiChenLabel` 提取为 `lib/services/yuxiaji_omen_time.dart`；原页面与 Headless executor 共用，不复制计算口径。
- `YuxiajiOmenToolExecutor` 读取 App 本机当前时间及 `kYuXiaJiShiChenOmens`，返回实际时间、UTC 偏移、时辰、对应本地条文和 sourceId `local-data:yuxiaji-omen`。
- `LocalAiInterviewScreen._requestTool` 对“查询玉匣灵兆”在当前助手会话直接调用 executor；只有用户明确说“打开/进入玉匣灵兆”才保留原页面导航。
- 方向、形态、灯花等特殊占法需要用户补充实际观察，继续留在原页面，不由模型猜测或生成输入。
- 结果解释提示限定为民俗文本释义，明确不是科学预测或医学诊断；不得把面热、眼跳、耳鸣、心惊、肉颤包装成疾病、病因或健康风险。

### 54.3 本轮 AI / App 边界复核

- AI 仍负责用户意图理解、参数缺项澄清、能力选择、跨轮追问和结果解释；App 既有确定性业务逻辑负责排盘、规则问诊、剂量换算和本地时辰/数据查询。
- 只有 executor 实际返回且通过 `validateFor()` 与 `validateArgumentsMatch()` 的 SUCCEEDED 结果，才进入 AI 解读；模型不能自行生成时辰/排盘/辨证/剂量结果。
- 医学诊断性结论必须来自 App 规则执行和可追溯知识库证据；民俗文本不能作为医学诊断来源。
- 本 PR 不修改 `DiagnosticEngine`、`DiagnosticRules`、`FormulaRules`、问诊题目、排盘/历法/剂量算法、AI Orchestrator、SQLite schema、数据清理边界或手动更新机制；不新增 Agent/DAG 或第二套 ToolRouter。

### 54.4 定向验收与状态

- `test/yuxiaji_omen_tool_executor_test.dart`：时辰边界、原始数据映射、真实来源、未声明参数拒绝。
- `test/assistant_tool_result_handoff_test.dart`：用户在玄学大师对话请求查询时，Headless executor 被调用、页面未打开、结果/sourceId 持久化，解释提示明确排除医学诊断。
- 同一测试文件另覆盖特殊观察占法：请求“鸦鸣鹊噪方向”时不调用当前时辰 executor，先提示打开原页面；只有用户确认页面动作后才进入页面。
- PR #197 head 和验收状态以 GitHub PR 元数据及该 head 对应的 Actions 运行记录为准；代码迭代期间不在本执行台账中固定过期 SHA。
- Actions run：`43789354244` 与 `43789350484` 已创建，核验时仍在队列/执行阶段；此 head 的 Flutter 回归和 Android arm64 结果必须完成后再合并。
- Find N2 真机执行、折叠屏适配、Native E4B 多轮及 TRACE 仍按第 52.6 节标记 LOCAL / UNKNOWN。CI 成功不替代设备证据。


## 55. 2026-11-16 Find N2 工具页面单侧面板复核

### 55.1 紫微盘面与宫位详情
- PR #205 已合并，master commit `5932beb62dd9317db9b2018a6ae8d5169a1956b8`。
- Flutter 全量回归与 Android arm64 Debug APK/ABI、Manifest、Native unit tests 均 SUCCESS（run `43822213560`）。
- 新增“整屏查看命盘”仅调整展示尺寸；排盘引擎、AI 结果返回和来源校验不变。宫位详情弹层改为不透明主题背景并支持换行。
- 真机内外屏及半折叠姿态仍需设备截图确认。

### 55.2 其它工具的布局审计
- 工具注册表中的页面入口均通过 `FoldAwareMaterialPageRoute` 打开；统一路由会根据来源控件锚点使用 `AdaptiveSinglePane`，不重复增加第二套页面容器。
- 仅检查入口路由是否单侧约束不足以证明页面内容没有 RenderFlex overflow。新增逐工具 Widget 验收：覆盖 775×830 dp 完全展开的平折痕整屏，以及 800×1000 dp、竖向 hinge（x=388..412）的半折叠窗口；从右侧物理面板逐个打开 18 项 Headless 工具页面，检查整屏/单侧面板边界和布局异常。梅花页使用空加速度流避免测试环境硬件插件噪声。
- 测试失败时按失败 toolId 定位页面内部的 Row、固定宽度、网格或弹层；只修复确有溢出的页面，不按工具数量做机械重构。
- 第一轮 CI（run `43825637377`）定位到易经手动选卦三个下拉框和剂量换算单位下拉框在约 356dp 单侧内容宽度下分别溢出 7.1dp / 16dp；已按窄屏改为纵向输入布局，没有修改计算算法。
- 同轮测试夹具发现 Navigator 未在两种姿态间返回首页，以及命盘库页的持续加载动画不适合 `pumpAndSettle`；测试已显式返回首页，为命盘库页使用固定帧推进，并通过隔离的 sqflite FFI 数据库初始化，不再把加载动画当作布局故障。
- Flutter 模拟窗口测试不等于 Find N2 真机验收；设备侧仍须记录实际 `sizeDp`、`displayFeatures`、截图和系统版本。

### 55.3 AI / App 边界
- AI 仍只负责理解意图、提取参数、澄清缺项、选择已有能力和解释已校验结果。
- 排盘、问诊辨证、历法和剂量等业务执行仍由 App 确定性代码完成；没有 `SUCCEEDED`、结构化结果、参数匹配和真实 sourceId 的结果不得交给 AI 作为事实。
- 本次工具布局审计不修改业务规则、排盘算法、AI 编排、ToolRouter、知识库、数据库或手动更新机制。


## 56. 2026-11-16 PR #206：Find N2 工具页面单侧面板布局修复与验收

### 56.1 合并信息
- PR [#206](https://github.com/just2512/nihaixia-app/pull/206) 已 squash 合并至 `master`。
- 工作分支：`test/find-n2-tool-pages-single-pane-2026-11-16`。
- PR 最终 head：`0a0c32d7b08fee4e8991e11ccbd271df4b36a0d3`；合并前 base：`5932beb62dd9317db9b2018a6ae8d5169a1956b8`。
- 最终 merge commit / 本轮代码核验基线：`09293c55b7c3069e3118291e871ef96d087b5a17`（2026-11-16 08:33 UTC）。
- 本切片只处理工具页面单侧面板约束、窄屏控件布局及相应 Widget 测试；未修改排盘/问诊/剂量业务规则、AI 编排、ToolRouter、知识库、数据库或手动更新机制。

### 56.2 布局测试与实际修复
- `test/tool_foldable_layout_test.dart` 对 18 项 Headless 工具页面逐项进行 Widget 验收：完全展开窗口 775×830 dp、零宽 fold；半折叠窗口 800×1000 dp、竖向 hinge x=388..412；从右侧物理面板入口打开，并检查页面边界及 `tester.takeException()`。
- 测试首轮 run `43825637377` 发现真实窄屏溢出：易经手动选卦的上卦/下卦/动爻下拉控件横向排列溢出约 7.1 dp；剂量换算单位下拉控件溢出约 16 dp（单侧可用内容宽度约 356 dp）。
- `lib/screens/yijing_screen.dart` 在窄宽度下将三个选择控件改为纵向排列并展开下拉内容；宽屏保留原有横向布局。
- `lib/screens/dosage_converter_screen.dart` 在窄宽度下将数值与单位控件改为纵向排列并展开下拉内容；宽屏保留原有横向布局。两处仅调整布局，不改变计算逻辑。
- 测试夹具通过显式返回首页、等待工具路由子树挂载、固定帧推进持续加载页面、隔离 sqflite FFI 测试数据库等方式处理 Navigator/动画/数据库生命周期；梅花页注入空加速度流隔离测试环境硬件依赖，不改变生产传感器行为。

### 56.3 PR head 与合并后主线 CI
| 验收范围 | Workflow / Run | Head SHA | 实际执行结果 |
|---|---|---|---|
| PR 最终 head | Flutter tests / `43830447764` | `0a0c32d7b08fee4e8991e11ccbd271df4b36a0d3` | Flutter regression tests：SUCCESS；Android arm64 APK、ABI、Manifest、Native unit tests：SUCCESS |
| 合并后 master | Flutter tests / `43832185814` | `09293c55b7c3069e3118291e871ef96d087b5a17` | Flutter regression tests：SUCCESS；Android arm64 APK、ABI、Manifest、Native unit tests：SUCCESS |
| 合并后 master | Flutter Quality Gate / `43832185754` | `09293c55b7c3069e3118291e871ef96d087b5a17` | Analyze and test：SUCCESS；包括 Dart tests、Android Native unit tests、Find N2 arm64 Debug APK build |

- 上述 PR 与主线 Workflow 中的 Branch validation job 均按 workflow 条件为 SKIPPED；该状态不计为 PASS，也不是失败。所有实际执行的验收 Job 均为 SUCCESS。
- **云端自动化验收：PASS。** PR 最终 head 的 Flutter 回归与 Android arm64 验证通过；合并后的 master 两条 Workflow 也已全部完成，实际执行项全部通过。

### 56.4 真机验收边界
- Find N2 真机验收仍为 `LOCAL / MISSING`，不能由模拟窗口 Widget 测试、CI 或 Debug APK 构建替代。
- 设备侧仍需核对：内屏展开时紫微整屏命盘与宫位详情；半折叠时工具页是否限制在触发侧且避开 hinge；易经手动选卦与剂量换算控件；外屏入口和主要操作。
- 真机记录至少应包含系统版本、App commit SHA、实际 `sizeDp`、`displayFeatures`、页面截图及异常日志。取得这些证据前，不将 Find N2 设备验收标记为 PASS。



---

## 57. 2026-11-16 情境问 AI（Contextual Ask AI）协议固化

> 本节登记功能协议与后续实施任务的边界。协议文件定义稳定的产品/工程接入标准；本台账只跟踪实际实施切片及其证据。文档存在不代表功能已经实现。

### 57.1 规范文件

- 功能协议与接入标准：[`docs/contextual-ask-ai-spec.md`](contextual-ask-ai-spec.md)。
- 工程执行约束：[`docs/ai-capability-audit.md`](ai-capability-audit.md)。
- 分支、文件所有权、小批量集成与 CI：[`docs/ai-parallel-execution-protocol.md`](ai-parallel-execution-protocol.md)。
- 本台账记录各实施切片的状态、分支、提交、测试、CI、设备证据和遗留缺口。

### 57.2 任务登记

| Task ID | 切片 | 状态 | 分支 / 基线 | 完成定义 |
|---|---|---|---|---|
| CAI-DOC-01 | 固化情境问 AI 功能协议，并将本任务登记入台账 | PASS | PR #221；merge `5c50605724e9a27ad03df700f5e4aa5aa0766d92` | `docs/contextual-ask-ai-spec.md` 已进入 master；PR run `43887125112` Flutter regression 与 Android arm64 SUCCESS，Quality Gate run `43887125122` SUCCESS |
| CAI-READ-01 | 《伤寒论》单条文详情页划词问 AI 样板接入 | PARTIAL（云端代码与 CI 已通过；Find N2 真机和 E4B 多轮 TRACE 为 LOCAL ONLY / UNKNOWN） | PR #228；merge `c34986daecdead6d73e017a4aa15c883669306d3`；head `7f1274095415fee2832cc199bb32826fc45b82b7` | PR run `43996471384`、合并后 master run `43998754518`、最终 master run `44000016916` 的 Flutter regression / Android arm64 均 SUCCESS；实机证据仍缺 |
| CAI-RESULT-01 | 一个真实排盘结果页的整体结果问 AI 样板接入 | PARTIAL（PR 已合并；PR 级及合并后 Flutter / Android arm64 CI 已通过；Find N2 / E4B 真机 TRACE UNKNOWN） | PR #237；merge `8b928ffdbd2e9e9b7402c99ee8f3a63e1566059b`；head `0c708919cd2d06dc312846a00dabe609b1fcb4fc`；base `c34986daecdead6d73e017a4aa15c883669306d3` | PR run `43998948700` Flutter regression 与 Android arm64 SUCCESS；最终 master run `44000016916` Flutter regression / Android arm64 SUCCESS；Quality Gate run `44000016895` 已终态 SUCCESS（Analyze and test：静态分析、助手历史恢复、Dart 全量测试、Android Native unit tests、Find N2 arm64 Debug APK 均 SUCCESS）；实机 TRACE 仍为 UNKNOWN / LOCAL ONLY |

### 57.3 实施顺序与边界

1. 先完成 CAI-DOC-01 的文档审查和集成，不把规范提交当作两个样板功能已完成。
2. CAI-READ-01 与 CAI-RESULT-01 是两个独立工作切片；分别从实施时最新 master 派生分支，明确文件所有权和依赖，避免两个分支并行覆盖同一助手核心文件。
3. 先做单条文和单个真实结果页样板，验收其来源、锚点、会话和快照行为；样板通过后再决定扩展页面范围。
4. 不新增第二套聊天 UI、会话表、模型执行链路或结果计算引擎；优先复用现有助手会话、消息持久化、模型路由、安全前置检查和结果解释流程。
5. 每个实施 PR 记录 base/head SHA、改动文件、最小测试、静态分析、CI run、失败日志、风险、回滚方式及未完成项。未执行的 Find N2 实机验收保持 UNKNOWN。
6. 任何无法确认的来源、锚点、结果版本或执行状态必须显式标记 UNKNOWN / MISSING，不允许用模型推断补齐。

### 57.4 初始文档固化记录（历史状态）

- 本节原始记录对应 PR #221 尚未完成实施时的时间点，现已由 PR #221 合并；历史描述不代表当前状态。
- 协议文件已进入 master，合并信息与文档验收见下方 57.21。
- 划词和工具结果样板的后续实施、CI 与设备验收，以本节任务表和 57.21 之后的增量记录为准。


### 57.6 CAI-READ-01 基线刷新、失败证据与修复

- 旧 PR #223（`work/ai-contextual-read-sample`）基于 `5c50605724e9a27ad03df700f5e4aa5aa0766d92`，落后当时最新 master 两个提交；不得直接把旧分支整支并入主线。
- 旧 PR Flutter workflow run `43890014986`：Flutter regression job `133378352310` 失败，实际记录为 1659 passed / 4 failed / 15 skipped；Android arm64 job `133381711763` 成功。4 个失败分为：
  1. 提示词测试把本地来源 ID 错写成 `asset:assets/...`，而当前代码及 ClassicSearchService 的正式 ID 形式为 `shanghan:assets/...`；
  2. 3 个 Markdown widget 测试因测试导入 AppColors 的 URI 与 StateView 导入 URI 不一致，导致 ThemeExtension 实例无法解析。修复测试导入路径，不改变生产主题实现。
- 新分支 `work/ai-contextual-read-sample-v2` 从最新 master `b0bf9815efd7ed8ab8f958a470cb537e1f1c8fd7` 独立创建；仅复制该切片的相关实现文件，并重新处理测试/台账，不复用旧分支过期的台账版本。
- 修复还收紧了首批划词边界：只对唯一 Markdown blockquote 原文块建立 SelectionArea 和“问 AI”菜单；条文标题、讲解/注释等其他内容保留普通文本选择；同页存在多个引用块、来源映射不唯一或原始与渲染块行范围不一致时，关闭情境入口并回退普通 Markdown 选择。上下文只发送该原文块，不把整篇讲义误当作条文。
- 增加情境锚点的严格匹配：复用会话必须对所有持久化 user/assistant 消息验证完整 contextRef；条文版本或工具结果 snapshot 不一致时不复用。命中时沿用现有历史恢复流程和 Native transcript restore；不新增聊天表或会话引擎。
- 当前新分支 head：`822f5555e2d17dc7f0a014f8f4954e8b9f243f98`。本次修改尚未取得新的 CI 运行结果；不能将旧分支 changed-tests PASS 或旧 Android job 迁移为新 head 的验收证据。
- Find N2 真机划词/底部面板、外屏/内屏、键盘与滚动状态测试仍为 UNKNOWN，必须单独取得实际设备 TRACE。



### 57.9 CAI-READ-01 CI 首轮失败与测试 URI 修复

- PR #228 Flutter regression run `43992749992`：静态分析、AI 合同测试、各既有专项回归与检索黄金快照步骤均 SUCCESS；全量回归失败，当前可定位的 5 个失败均发生在 `markdown_doc_contextual_selection_test.dart`，共同栈为 `StateView` → `AppColorsContext.colors` 的 ThemeExtension lookup null。
- 根因是测试通过 `package:nihaisha_app/screens/markdown_doc_screen.dart` 加载页面，而页面以相对 URI 加载 `state_view.dart` / `app_colors.dart`；测试却以另一个 URI 加载 AppColors，导致 Dart 运行时把同一源文件识别成两个 library identity，ThemeData 注册的 AppColors 与 StateView 查找的类型不是同一类型。
- 修复：该 widget test 的 MarkdownDocScreen 和 AppColors 均以 `../lib/...` 相对 URI 导入，确保测试 ThemeExtension 和页面传递依赖使用同一规范化文件 URI；紫微情境入口 widget test 同样改为相对 URI，提前消除相同风险。未修改生产主题系统，也未屏蔽 StateView。
- 本次修复已推送到 CAI-READ-01 分支；新 CI 运行结果尚未取得。之前失败的 run 不继承为 PASS。


### 57.13 情境历史查找失败时的会话隔离

- 对情境历史进行精确匹配时，如果 SQLite 查询/历史解析失败，不得将 `_conversationIdFuture` 置为 null 后仍允许用户发送，造成回复无法持久化。
- 新处理为：记录明确错误提示，不复用任何历史会话，并创建一个绑定当前 contextRef 的全新会话。该回退不会把未知历史误配为当前条文或结果，同时保留消息持久化能力。
- 本修复属于 CAI-READ-01 会话生命周期边界，需随当前 head 的 Flutter 全量回归重新验收；旧 run 不可继承。


### 57.15 CAI-READ-01 第二轮全量回归失败：测试导入 URI 重复

- Flutter regression run `43994486374`：
  - Dart/Flutter 静态分析、AI 合同测试、工具参数/重试、知识引用、检索黄金快照、既有专项回归与 legacy ChatScreen audit 步骤均 SUCCESS。
  - Full regression FAILED。失败集中在 `markdown_doc_contextual_selection_test.dart` 编译阶段，出现 60 条同源类型不兼容：`Herb`、`TwelveStageMode`、`BaZiPaipan`、`AlmanacDay`、`ZiweiChart`、`Hexagram` 分别被 Dart 识别为相同文件的 package URI 与 file URI 两个 library 类型。
- 根因：测试用相对文件 URI 导入 `MarkdownDocScreen`，同时其依赖树和仓库其他测试使用 package URI；同一 Dart 文件被加载为两个 library identity，导致跨模块参数类型不一致。为解决 StateView 的 ThemeExtension lookup，AppColors 测试仍需与 StateView 的相对导入保持相同 file URI，但页面/大型依赖树本身必须统一使用 package URI。
- 修复：`markdown_doc_contextual_selection_test.dart` 改回 package URI 导入 MarkdownDocScreen，保留与 StateView 一致的相对 AppColors URI；`contextual_ai_panel_layout_test.dart` 改用 package URI 导入 contextual sheet，避免把 LocalAiInterviewScreen/AssistantToolRouter 整个依赖树再次复制为 file URI。
- 未修改业务代码、引擎模型、服务和测试断言；没有删除测试或缩小全量测试范围。新提交必须重新运行完整 Flutter 回归及 Android arm64 CI，旧 run 的失败与 Android pending 均不作为新 head 证据。



### 57.17 Find N2 展开内屏的面板断点校正

- 仓库设备适配基准记录 Find N2 外屏约 403 dp、展开内屏约 775 dp；内屏的预估窗口属于 medium（600–839 dp），不能继续用 840 dp 的平板宽屏阈值，否则用户在展开内屏仍只能得到底部弹层。
- 情境助手侧栏最小宽度约束为 340 dp；将侧栏开启阈值调整为 720 dp：外屏（约 403 dp）仍使用底部弹层，展开内屏（约 775 dp）进入侧栏，侧栏和当前页面各保留可用宽度。
- 更新断点单测，明确 719 dp 以下为底部弹层、720 dp 起侧栏；Find N2 真机内外屏实际 dp 与分屏宽度仍以设备 TRACE 为准。


### 57.19 CAI-READ-01 第三轮全量回归失败：两项现存质量门禁

- Flutter regression run `43995743353`：
  1. `test/fold_aware_navigation_contract_test.dart` 检测到 `lib/widgets/contextual_ai_sheet.dart` 使用直接 `showDialog`，违反仓库既有折叠屏路由契约；
  2. `markdown_doc_contextual_selection_test.dart` 的 5 个 widget tests 仍在 `StateView` 中触发 `AppColorsContext.colors` 空值。堆栈定位到 package URI 的 AppColors 类型；测试中的相对 AppColors 导入与 StateView 最终解析的 package library identity 不一致。
- 修复：
  - 宽屏侧栏改用现有 `showFoldAwareDialog`，让调用方锚点、原始 MediaQuery 和 AdaptiveSinglePane 由项目统一封装处理；没有新增私有 showDialog 旁路。
  - widget test 将 AppColors 导入改回 `package:nihaisha_app/theme/app_colors.dart`，与错误堆栈中的正式 package library URI 匹配；MarkdownDocScreen 和 contextual sheet 继续使用 package URI，避免复制大依赖树。
- 新提交仍须重跑完整 Flutter regression、Android arm64；不删测试、不改弱质量门禁。Find N2 真机测试继续为 UNKNOWN。



### 57.7 CAI-RESULT-01 基线与结果快照校验

- 替代工作分支：`work/ai-contextual-ziwei-result-sample-v9`，从 CAI-READ-01 当前工作分支 head `7f1274095415fee2832cc199bb32826fc45b82b7` 派生；本分支不得在 CAI-READ-01 未集成前以 master 为 base 合并。
- 旧 PR #224 继承旧 PR #223 的过期分支关系，不直接集成；新分支只承接紫微结果页面和快照身份切片，待 CAI-READ-01 合并后 retarget 到届时最新 master 并重新运行 CI。
- 代码复核发现原快照只记录地点显示名，没有记录实际传给 `calculateZiweiChart` 的经纬度。所选城市会传入真实经纬度；未选城市时，计算使用手动经度或默认东经 120°、纬度 30°。显示名不能替代这些实际参数，原实现可能把使用不同坐标计算的结果错误判为相同输入。
- 新实现把真实计算经度/纬度在排盘成功时与命盘一起捕获；问 AI 时从这组已执行输入构建快照，不读取用户可能已修改但尚未重新排盘的表单值。输入摘要包含公历时间、性别、地点说明、经纬度、真太阳时和早晚子时口径；内容身份同时纳入规则版本及完整 App formatter 输出（包含当前流年/流月/流日结果）。
- 新增 `AiToolResultSnapshot` 纯函数，对输入键排序后生成 SHA-256；定向测试覆盖键顺序不影响 ID、经纬度变化、规则版本变化、结果内容变化均改变 ID。
- 仍须由 CAI-READ-01 提供并验证 `AiContextRef`、情境面板及 explanation-only 会话能力。AI 不重算；新结果快照不能改写旧会话引用。
- 当前代码 head（快照工具与紫微页面已实现）：`e506aabdf17beb4e5a5d71590ab5b9052d9eb002`。新切片的 branch validation/PR CI 尚未取得结果；Find N2 真机内外屏和真实模型问答仍为 UNKNOWN。



### 57.8 CAI-RESULT-01 页面入口与针对性测试

- 将结果提问入口放在命盘结果摘要下方，显示明确的“问 AI 解读当前排盘”按钮，不仅依赖 AppBar 隐藏的 tooltip。入口只在实际排盘成功、未计算中且无错误时展示。
- 新增 `test/ziwei_contextual_result_entry_test.dart`：覆盖真实成功排盘显示入口、无效经度输入不显示入口，并检查 widget 无异常。
- 新增快照身份测试覆盖：输入 Map 键顺序无关；经度、纬度、规则版本和 formatter 结果变化均改变 snapshotId。
- 当前分支的代码与测试已写入独立堆叠分支；新 PR head 在本次台账提交后更新。分支静态分析和定向测试仍待 GitHub Actions 实际结果，不以文件存在推断 PASS。


### 57.14 CAI-RESULT-01 第三次依赖刷新

- v5 从父分支 head `5caedc20a64f33049581b317f8bba6dd208bbfa9` 创建；CAI-READ-01 后续又补充“历史查询失败时建立新隔离会话”的持久化兜底，v5 不含该修复，因此不直接合并。
- v6 已从当前 CAI-READ-01 head `7f1274095415fee2832cc199bb32826fc45b82b7` 创建；紫微结果实现只修改 Ziwei screen、独立快照身份函数、两组针对性测试和本台账，不覆盖父分支助手/面板实现。
- PR #232 由本分支替代并关闭；本 PR 必须先等待 PR #228 合并，再 retarget master 和重新执行完整 CI。


### 57.18 CAI-RESULT-01 依赖分支第五次刷新

- v7 从父分支 head `566f9632cbe06fae2259ee133a835291cad59bfa` 创建；父分支随后调整情境侧栏断点以覆盖 Find N2 展开内屏（约 775 dp），因此 v7 未包含最新面板决策。
- v8 从当前 CAI-READ-01 head `7f1274095415fee2832cc199bb32826fc45b82b7` 建立，并仅叠加原有紫微结果快照切片；不重新修改父分支助手、面板、测试导入或锚点代码。
- PR #234 由 v8 替代；等待 PR #228 合并后 retarget master，并对最终合并树重新运行 Flutter full regression 和 Android arm64 CI。

### 57.20 CAI-RESULT-01 依赖分支第六次刷新

- v8 从 CAI-READ-01 父分支 `5f7b1c339e899a9b379c19963a7ce54406191cbf` 创建；父分支随后修复 fold-aware dialog 契约和 AppColors ThemeExtension 测试 URI，因此 v8 不含最新父分支修复。
- v9 已从 CAI-READ-01 当前 head `7f1274095415fee2832cc199bb32826fc45b82b7` 创建。只添加紫微结果入口、结果快照身份和对应测试，继承全部父分支 UI、会话、安全及测试修复。
- PR #235 由 v9 替代。待 PR #228 合并后以最新 master 为基线重新运行全量 Flutter / Android arm64 CI。



---

### 57.21 2026-11-17 CAI-DOC-01 与 CAI-READ-01 集成复核

#### CAI-DOC-01：功能协议

- PR [#221](https://github.com/just2512/nihaixia-app/pull/221) 已合并；merge commit：`5c50605724e9a27ad03df700f5e4aa5aa0766d92`。
- 正式协议 `docs/contextual-ask-ai-spec.md` 已在最新 master 读取复核。
- PR workflow run `43887125112`：Flutter regression SUCCESS、Android arm64 CI SUCCESS；Flutter Quality Gate run `43887125122` SUCCESS。文档固化任务 PASS。

#### CAI-READ-01：《伤寒论》单条文划词样板

- PR [#228](https://github.com/just2512/nihaixia-app/pull/228) 已以普通 merge 方式合并，保留原分支 33 个提交的 ancestry；merge commit：`c34986daecdead6d73e017a4aa15c883669306d3`。
- PR 最终 head：`7f1274095415fee2832cc199bb32826fc45b82b7`。
- PR workflow run `43996471384`：Flutter regression tests SUCCESS，Android arm64 CI verification SUCCESS；Branch validation 按 workflow 条件 SKIPPED，不计作 PASS，也不计作失败。
- 代码接入范围：仅《伤寒论》条文 2 的唯一 Markdown 原文 blockquote 开启情境入口；同文件多个 blockquote、注释/讲解块、来源字段不完整或原文/渲染行边界不一致时关闭情境操作。来源使用 `shanghan:assets/shanghan/clause_001.md`，锚点为 `shanghan:clause:002`，版本以原文 SHA-256 标识。
- 复用既有助手会话、消息 metadata、Native transcript 恢复和安全前置流程；锚点/版本必须完全匹配才复用，不匹配或查询失败时创建隔离会话；解释专用上下文不触发工具执行或重算。
- 合并后 master run `43998754518` 的 Flutter regression 与 Android arm64 CI 均已 SUCCESS；随后包含两个样板的最终 master run `44000016916` 的 Flutter regression 与 Android arm64 CI 也均 SUCCESS。更高层级的 Flutter Quality Gate 以最终主线 run `44000016895` 单独记录，不能由 Flutter regression 结果替代。
- Find N2 外屏/内屏、铰链、键盘、滚动状态以及 E4B 真实多轮 TRACE 未执行，保持 UNKNOWN；不得由 CI 替代。

#### CAI-RESULT-01：紫微结果样板进入最终基线

- PR [#237](https://github.com/just2512/nihaixia-app/pull/237) 原先堆叠于 CAI-READ-01 工作分支；父 PR #228 合并后已 retarget 到 master，base SHA：`c34986daecdead6d73e017a4aa15c883669306d3`，保持原父子 ancestry，当前 diff 只含台账与紫微结果相关 4 个实现/测试文件。
- 旧 head `f3e7758ba1a10735c99f420d606ca670c7921868` 的 Branch validation 在 `test/ziwei_contextual_result_entry_test.dart` 触发 Dart package URI / file URI 类型身份冲突；不是生产计算逻辑失败。修复提交 `1731102a895277d58092c4661817a5cb0434727d` 已将该测试的页面与主题导入统一为 package URI。必须以新 head CI 结果判断修复是否通过。
- PR #237 最终 head `0c708919cd2d06dc312846a00dabe609b1fcb4fc` 的 PR run `43998948700` 已完成 Flutter regression 与 Android arm64 CI，均 SUCCESS；此前测试 URI 修复 head `1731102a895277d58092c4661817a5cb0434727d` 的取消运行与旧失败 run 均不继承为 PASS。
- 紫微结果快照将真实计算的公历输入、实际传入引擎的经纬度、性别、真太阳时/早晚子时口径、规则版本和完整 formatter 输出纳入 SHA-256；问 AI 仅使用成功计算时捕获的结果，不读取未重新计算的编辑表单状态。
- 集成结果：PR #237 已合并，merge SHA 为 `8b928ffdbd2e9e9b7402c99ee8f3a63e1566059b`。合并后 master workflow run `44000016916` 的 Flutter regression 和 Android arm64 CI 均 SUCCESS；最终主线 Flutter Quality Gate `44000016895` 另行记录，不能用 PR 结果或 Flutter regression 代替。Find N2 与真实 E4B 多轮仍独立记录 TRACE。



---

### 57.22 2026-11-17 情境问 AI 两个样板合并与云端验收复核

#### 主线基线与集成顺序

- 当前 master 合并基线：`8b928ffdbd2e9e9b7402c99ee8f3a63e1566059b`。
- 顺序：PR #221 协议文档 → PR #228《伤寒论》划词样板 → PR #237 紫微结果快照样板。PR #228 与 #237 均使用普通 merge，保留提交 ancestry；没有 squash，也未把堆叠分支重复整支合并。
- PR #237 先 retarget 到已集成 PR #228 的最新 master，再重跑新 head CI；生产文件差异仅包含紫微结果页、快照 ID 纯函数及对应测试，不重复改写父切片的选择/助手/会话代码。

#### CI 证据

| 范围 | Workflow / Run | SHA | 结论 |
|---|---|---|---|
| 协议文档 PR #221 | Flutter tests `43887125112` | PR #221 head | Flutter regression SUCCESS；Android arm64 SUCCESS |
| 协议文档 PR #221 | Flutter Quality Gate `43887125122` | PR #221 head | Analyze and test SUCCESS |
| 《伤寒论》PR #228 | Flutter tests `43996471384` | `7f1274095415fee2832cc199bb32826fc45b82b7` | Flutter regression SUCCESS；Android arm64 SUCCESS |
| 《伤寒论》合并后 master | Flutter tests `43998754518` | `c34986daecdead6d73e017a4aa15c883669306d3` | Flutter regression SUCCESS；Android arm64 SUCCESS |
| 紫微样板 PR #237 | Flutter tests `43998948700` | `0c708919cd2d06dc312846a00dabe609b1fcb4fc` | Flutter regression SUCCESS；Android arm64 SUCCESS |
| 紫微样板 PR #237 | Push validation `43998940543` | `0c708919cd2d06dc312846a00dabe609b1fcb4fc` | Branch validation SUCCESS；Flutter / Android jobs按 push workflow 条件 SKIPPED |
| 两个样板合并后 master | Flutter tests `44000016916` | `8b928ffdbd2e9e9b7402c99ee8f3a63e1566059b` | Flutter regression SUCCESS；Android arm64 CI SUCCESS |
| 两个样板合并后 master | Flutter Quality Gate `44000016895` | `8b928ffdbd2e9e9b7402c99ee8f3a63e1566059b` | 本条记录更新时仍 IN_PROGRESS；Dart 测试、静态分析、Android Native unit tests 已 SUCCESS，Find N2 arm64 Debug APK 构建仍运行中；终态须单独刷新 |

- PR 事件中 Branch validation 依 workflow 条件 SKIPPED；push validation run `43998940543` 中 Branch validation 实际 SUCCESS。SKIPPED 不计为 PASS，也不是失败。
- Flutter regression 与 Android arm64 CI 已在最终主线 SHA `8b928ff...` 成功；Quality Gate 是独立更高层检查，未完成前不得把整体工程质量门禁标 PASS。

#### 实际功能边界复核

- CAI-READ-01：仅《伤寒论》条文 2 的唯一 Markdown 原文 blockquote 可发起情境提问；原文、讲解块和来源必须唯一匹配，否则关闭情境入口。来源 ID、条文锚点和原文 SHA-256 版本绑定；历史会话按完整 contextRef 精确匹配；解释专用流程不触发工具重算。
- CAI-RESULT-01：紫微排盘成功后才显示入口；快照纳入实际排盘输入（含真实经纬度）、规则版本和完整 formatter 输出；问 AI 使用排盘成功时捕获的数据，不使用未重新计算的表单编辑值。快照变化会形成不同 ID；解释只消费结果，不重新排盘。
- 两个样板复用当前助手面板、会话/消息存储、模式路由和模型调用链路；未新建会话表、第二套聊天系统或重复计算引擎。

#### 未完成的本地设备验收（不得由 CI 代替）

当前执行环境没有 OPPO Find N2 实机及本地 E4B 运行 TRACE；下列保持 `UNKNOWN / LOCAL ONLY`，所以两个样板工作流维持 `PARTIAL`，不得误报整体 PASS：

1. Find N2 外屏约 403dp：检查选择菜单、底部情境面板、键盘弹出、发送/关闭后的页面滚动位置。
2. Find N2 展开内屏约 775dp：检查侧栏布局、主内容可用宽度、铰链/hinge 避让；半折叠和分屏时确认入口不跨物理面板。
3. 《伤寒论》条文 2：真实设备选择原文后问 AI，再进行至少一轮追问；验证 sourceId 回链与同一条文上下文持续绑定。
4. 紫微结果：真实排盘后问 AI，再进行追问；修改输入但不重新排盘时不改变当前快照；重新排盘后旧会话仍引用旧 snapshot，新会话才引用新 snapshot。
5. 本地 E4B：记录设备型号、Android 版本、App SHA、模型版本、backend、轮次及 trace_id；检查多轮回复、空响应、Native 状态和历史恢复。没有真实日志的项保持 UNKNOWN。

后续只执行上述设备验收与任何被实测证据指出的最小修复；在这两个样板的设备验收没有完成前，不扩大至本草、方剂、医案或其他排盘页面。


---

### 57.23 2026-11-17 最终主线 Flutter Quality Gate 终态复核

- 被验收代码主线 SHA：`8b928ffdbd2e9e9b7402c99ee8f3a63e1566059b`；最终 Flutter Quality Gate run `44000016895` 已由 GitHub Actions 回读为 `completed / success`。
- `Analyze and test` job 的静态分析、助手历史恢复回归、Dart 全量测试、Android Native unit tests、Find N2 arm64 Debug APK 构建及收尾步骤全部 `completed / success`。
- 同一主线 SHA 的 Flutter regression 与 Android arm64 CI run `44000016916` 均 `SUCCESS`。其中 Branch validation job 按 workflow 条件为 `SKIPPED`，不计为 PASS，也不视为失败。
- 本次只修正此前“Quality Gate 仍 IN_PROGRESS”的过期台账状态；没有更改功能代码、测试内容或验收门槛。文档记录提交基于当时 master `a405d22fe183ad8c9a59256634c5e9551bb060bc`。
- CI 通过不等于真实设备通过：Find N2 外屏/内屏/半折叠交互和本地 E4B 多轮 TRACE 仍为 `UNKNOWN / LOCAL ONLY`；在这些证据补齐前，CAI-READ-01 与 CAI-RESULT-01 维持 `PARTIAL`，不启动 Phase 3 页面扩展。


### 57.24 2026-11-17 情境面板布局与页面滚动保持增量复核

#### 面板布局自动化

- PR [#251](https://github.com/just2512/nihaixia-app/pull/251) 已普通 merge，merge SHA：`7b65baa8a327b494131e5711f0f345488041e835`；保留两项面板抽象/测试提交历史。
- PR head：`0daf682ebf89449609ab8e6f7f117343eabb9ea3`；Flutter tests run `44024764992`：Flutter regression SUCCESS、Android arm64 CI SUCCESS；Branch validation 按 PR workflow 条件 SKIPPED，不计为 PASS。
- 合并后 master 已推进至 `932f0a7e67492ed8602d7285b3b3939792c95060`；master push workflow runs `44072612789`（Flutter tests）与 `44072612738`（Flutter Quality Gate）均 SUCCESS。
- 自动化覆盖 Find N2 外屏 402dp 底部可拖动面板、展开内屏 775dp 侧栏、两种亮度与 200% 字号。该覆盖不等同于实机铰链/键盘 TRACE。

#### 面板关闭后的页面滚动保持

- PR [#261](https://github.com/just2512/nihaixia-app/pull/261) 首轮全量 Flutter regression run `44073436041`：1711 passed、1 failed、15 skipped；Android arm64 CI SUCCESS。失败定位为 `test/ziwei_contextual_result_entry_test.dart` 的滚动保持断言：打开前 offset 736.0，关闭后 558.0，证明当前实现没有满足协议 §9 / §12.1 的滚动位置保持要求。
- 未降低断言、未删除测试。基于同一 master `932f0a7e67492ed8602d7285b3b3939792c95060`，在 PR #261 分支加入 Ziwei 页面显式 ScrollController；打开情境面板前记录 offset，面板 Future 完成关闭后恢复到当前合法滚动范围；同时释放 controller。改动仅涉及 `lib/screens/ziwei_chart_screen.dart` 与 `test/ziwei_contextual_result_entry_test.dart`。
- 修复 head：`2f263421e8706b7100f316d993501f2912de9cee`。Flutter regression run `44080902253` 已启动；本台账提交时仍 IN_PROGRESS，不能记录 PASS。PR 合并前必须等待完整 regression 终态；合并后再检查 master Flutter Quality Gate 与 Android arm64 CI。

#### 当前阶段边界

- Phase 1/2 云端样板与自动化验收继续按各自证据状态记录；Find N2 实机外屏/内屏/半折叠、键盘和真实 E4B 多轮 TRACE 仍为 `UNKNOWN / LOCAL ONLY`。
- 未取得真实设备证据前，不启动 Phase 3 的本草、方剂、医案及其他排盘页面扩展。下一项动作是关闭 PR #261 的全量回归缺口，并继续保留本地验收阻塞项。


---

### 57.25 2026-11-17 情境面板关闭后的紫微页面滚动恢复（主线重基）

#### 基线与旧分支处置

- 本切片以最新主线 `4136bc616fa382cc7196e277c99f67f7f3e23007` 为唯一基线；独立分支：`fix/ai-contextual-panel-scroll-preservation-mainline-20261117`。
- 旧 PR #261 所在分支基于 `932f0a7e67492ed8602d7285b3b3939792c95060`，相对当前 master 为 diverged（3 commits ahead / 6 commits behind），其 Flutter regression run `44080902253` 终态为 `cancelled`，Android arm64 job 同样为 `cancelled`。旧 head 的检查不继承为 PASS，不在旧分支上继续堆叠提交。
- 旧 PR #261 首轮 run `44073436041` 曾记录 1711 passed / 1 failed / 15 skipped；失败断言实测打开前滚动 offset 736.0、关闭后 558.0。该失败证据保留，不删除测试、不放宽容差来掩盖问题。

#### 当前实施切片

- 基线 SHA：`4136bc616fa382cc7196e277c99f67f7f3e23007`。
- 分支：`fix/ai-contextual-panel-scroll-preservation-mainline-20261117`。
- 生产代码提交：`4a0bcdcde1f70091507ab5b261793e0ce7025f6c`。
- 测试提交：`d7cf6d818658f35930bd79c7db4ceb83307aab1b`。
- 文件所有权：`lib/screens/ziwei_chart_screen.dart`、`test/ziwei_contextual_result_entry_test.dart`；本节仅登记本切片，不改写其他工作流任务的文件所有权。
- 生产改动：紫微页主列表使用显式 `ScrollController`；打开情境面板前记录位置，等待面板关闭且原页面路由/滚动尺寸恢复后，将位置恢复到当前合法滚动范围；页面销毁时释放 controller。排盘输入、排盘引擎、结果快照 ID 和 AI 上下文内容不变。
- 测试改动：在现有快照集成测试的每次打开/关闭中记录并断言同一页面滚动位置，覆盖首次打开、编辑未重算后的再次打开及重新排盘后的第三次打开；保留原有快照稳定性断言。
- 本分支的提交及源码静态拼接检查已完成；本执行环境未运行 Flutter/Dart 工具链，故本地测试结果记为 `UNKNOWN`，不得标记 PASS。

#### CI 与合并门槛

- 新 head 的 PR Flutter regression、Android arm64 CI 及适用的 Quality Gate 必须分别取得终态；`SKIPPED` 不记 PASS，`CANCELLED` 不记 PASS。
- CI 完成前状态为 `IN_PROGRESS`；若失败，读取失败 job/log，按失败断言修复后重跑新 head。
- 合并后必须在合并 SHA 上复核主线 Flutter regression、Android arm64 CI 和 Quality Gate。
- Find N2 外屏/内屏/半折叠、键盘及本地 E4B 真实多轮 TRACE 仍属 `UNKNOWN / LOCAL ONLY`；云端自动化不替代真机证据。未取得设备证据前，不启动 Phase 3 页面扩展。



#### 新 head 首轮 CI 失败与时序修正

- PR #268 初始 head `79992a608b44d4ead65866cf4e612271be8c438f` 的 Flutter workflow run `44095366676`：静态分析及前置专项测试均 SUCCESS；全量 Dart/Flutter regression 为 `1713 passed / 1 failed / 15 skipped`。
- 唯一失败仍为本节滚动保持断言：打开前 `736.0`，关闭后 `558.0`；日志确认原 ScrollController / ScrollPosition 未更换，viewInsets 为 zero。失败说明第一次修复在底层路由刚恢复 current 且 metrics 可用时过早恢复 offset，弹层 reverse transition 后续布局再次覆盖位置。
- 未改测试容差、未删除失败用例。修正为等待源页面路由与滚动尺寸连续稳定 18 帧（总等待最多 60 帧）后再恢复原 offset，给弹层 reverse transition 完成留出稳定窗口。
- 时序修正提交：`07172c2cfd122027256e42108c22ef0271b5f9fb`。新 head 会重新触发完整 workflow；该失败 run 不继承 PASS，新 head 仍须从头验收。
- Android arm64 job 在首轮记录时仍为 IN_PROGRESS；其结果同样不能替代 Flutter regression。


#### 第二轮 CI 的测试流程修正

- 时序修正 head `f44eb47ac2b79f6ea6336ab462934b9e26cd45ca` 的 Flutter regression run `44096698628`：全量结果 `1714 passed / 1 failed / 15 skipped`。
- 原滚动 offset 断言在首次打开和编辑未重算后的第二次打开均已通过；失败发生在随后重新排盘步骤，测试在页面保留于问 AI 按钮附近时，直接查找顶部的懒加载“开始排盘”按钮，导致 `StateError: No element`。这是测试导航未适配正确的滚动保留行为，不是滚动断言失败。
- 已在第三次快照计算前显式将同一页面 ListView 滚回顶部，并断言“开始排盘”按钮重新构建后再点击；原三次打开/关闭 offset 断言均保留。
- 本次测试流程修正提交：`420fd3b7c2b59a248f983b2bf95df5339431ba9b`。新 head 必须重新跑全量 Flutter 与 Android arm64 CI。

---

### 57.26 2026-11-17 情境面板滚动保持修复合并与主线复核（最新基线刷新）

#### PR #268 合并与功能验收

- 情境面板关闭后紫微结果页滚动位置恢复修复已通过 PR [#268](https://github.com/just2512/nihaixia-app/pull/268) 合并；merge commit：`d62053afce9f21dd6fc7c469148ff50c6bc0a160`，最终 PR head：`07135e86a3bf2616f2a23bdef24b80be39964c1c`。
- 最终 PR head Flutter workflow run `44097780731)：Flutter regression tests `SUCCESS`；Android arm64 CI verification APK + unit tests `SUCCESS`；Branch validation 按 PR workflow 条件 `SKIPPED`，不计为 PASS，也不作为失败。
- 三次情境面板打开/关闭的滚动位置断言均保留在既有紫微快照集成测试中，容差仍为 0.5 logical px；第三次重新排盘前显式返回列表顶部，避免懒加载测试定位失效。生产改动未触及排盘输入、计算引擎、结果快照 ID、上下文内容、会话及 AI 路由。
- 旧 PR #261 已关闭，明确由 PR #268 替代；旧分支未删除。旧分支相对最新主线已 diverged，其失败/取消 CI 记录不继承为 PASS，也不覆盖 PR #268 的验收证据。

#### 旧 PR #269 文档切片的基线刷新

- 旧 PR [#269](https://github.com/just2512/nihaixia-app/pull/269) 的单文件台账变更已通过其自身 head `ce2674e1ca4579647f1b914739b36f53f6442286` 的 Flutter regression run `44103431651`（SUCCESS）。
- 随后 master 继续合并 PR #265（merge `6103dfba234f0b4a5477632f2b4c6b400ab829eb`）和 PR #258（merge `36fa1f758c833cde8972791b236f0d7b259b440c`）。旧 PR #269 因此相对最新 master 已落后，不直接合并旧 head；本记录从新的 master 基线重新创建，避免把旧分支的 ancestry 当作最新基线。
- PR #269 保留为历史证据，待本次最新基线文档切片完成集成后关闭；不删除分支或提交历史。

#### 主线 CI 终态与当前最新 SHA

- master `ead5a676aa508d54f5a392f3545625dce76b7622`：Flutter tests run `44103069300` 与 Flutter Quality Gate run `44103069028` 均已终态 SUCCESS。
- master `6103dfba234f0b4a5477632f2b4c6b400ab829eb`：Flutter tests run `44105085769` 与 Flutter Quality Gate run `44105085816` 均已终态 SUCCESS。
- PR #258 合并后当前 master 基线为 `36fa1f758c833cde8972791b236f0d7b259b440c`。该 SHA 的 Flutter tests run `44109707310` 与 Flutter Quality Gate run `44109707100` 在本条记录编写时仍为 `IN_PROGRESS`；必须待两条 run 均为 `completed / success` 后才能标记最新主线 CI PASS。此前 SHA 的通过结果不得替代当前最新 SHA 的验收。

#### 阶段边界与后续动作

- 情境面板滚动保持自动化缺口已修复；CAI-READ-01 与 CAI-RESULT-01 的云端实现和自动化检查有证据支持，但真实设备验收仍未完成，两个任务状态继续为 `PARTIAL`。
- Find N2 外屏、展开内屏、半折叠/分屏、键盘弹出，以及本地 E4B 多轮问答、空响应/Native 状态和历史恢复 TRACE 仍为 `UNKNOWN / LOCAL ONLY`。必须由维护者使用真实设备和本地模型环境完成，并记录设备型号、Android/App/模型版本、backend、轮次及 trace_id。
- 按协议 Phase 3 的明文前置条件，在 Phase 1/2 真机验收证据补齐前，不扩展本草、方剂、医案、其他排盘页或字段级入口；不得以云端 Widget、模拟结果或 CI 替代实机验收。
- 本轮云端继续推进的下一项是：等待当前 master `36fa1f758c833cde8972791b236f0d7b259b440c` 两条质量流水线终态；如主线 SHA 发生变化，刷新基线并对文档切片做小批量同步。除此之外，不制造绕过设备门槛的 Phase 3 工作。

---

### 57.27 2026-11-17 情境上下文来源类型受控枚举修复

#### 协议缺口与实现范围

- 对照 `docs/contextual-ask-ai-spec.md` §3.2：上下文引用的来源类型 `sourceType/kind` 必须是受控枚举。复核原实现 `lib/models/ai_context_ref.dart` 时发现 `kind` 仍为任意 `String`，`normalizeMetadata` 只检查非空，未知类型也可继续进入情境面板和消息 metadata。
- 已核对当前正式构造入口：`lib/screens/markdown_doc_screen.dart` 的经典阅读 `classic`，以及 `lib/screens/ziwei_chart_screen.dart` 的工具结果 `toolResult`。两处以外未发现需要迁移的运行时构造点。
- 本次将 `AiContextRef.kind` 改为 `AiContextKind`，受控 wire values 为 `classic / formula / herb / case / toolResult / field`。为避开 Dart 保留/关键字命名，Dart 枚举成员 `caseRecord` 与 `fieldValue` 分别映射回稳定持久化值 `case` 与 `field`。
- `toMetadata()` 继续写入既有字符串值；`normalizeMetadata()` 只接受枚举登记值，未知 `kind` 返回空引用并 fail closed。已有 `classic`、`toolResult` 等历史 metadata 不改变格式；不改数据库 schema，不需要数据迁移。
- 新增/调整契约测试：全部枚举值可往返映射到既有 metadata wire value；未知类型被拒绝；`caseRecord` 仍保持 `case` wire value；既有选中文字原样保存、同锚点/快照匹配和工具结果上下文测试继续保留。

#### 切片记录

- 基线：当前 master `590e17054faea259bd3c23e360daafd0500d5fed`（PR #271 合并后）。
- 独立分支：`fix/ai-context-kind-enum-mainline-20261117`。
- 本记录生成时工作分支 head：`4bf588918a8adbae6a48d520b7844cffd09af62d`；相对 master：ahead 4 / behind 0。
- 文件所有权（仅本切片）：`lib/models/ai_context_ref.dart`、`lib/screens/markdown_doc_screen.dart`、`lib/screens/ziwei_chart_screen.dart`、`test/ai_context_prompt_builder_test.dart`，以及本台账。
- 本地运行环境没有 Flutter/Dart 工具链；本切片尚未创建 PR，故 format/analyze/targeted test/full regression/Android arm64 的新 head 结果均为 `UNKNOWN / NOT RUN`。不得继承旧分支或其他 SHA 的 CI 结果；必须以本切片最终 PR head 的完整 CI 判定。
- 当前状态：`IN_PROGRESS`。PR 创建后需核对 Flutter regression 与 Android arm64；合并后需在最终 master SHA 复核 Flutter tests、Android arm64 和 Flutter Quality Gate。

#### PR #271 集成、旧 PR 清理与主线 CI 刷新

- PR [#271](https://github.com/just2512/nihaixia-app/pull/271) 已基于 master `36fa1f758c833cde8972791b236f0d7b259b440c` 以普通 merge 方式合并；merge SHA：`590e17054faea259bd3c23e360daafd0500d5fed`。其变更仅为本台账 §57.26，无生产代码、测试或数据变更。
- PR #271 最终 head `35031ba526feac8b49cc00c445d3442f008bc813` 的 run `44109909344`：Flutter regression tests `SUCCESS`，Android arm64 CI verification APK + unit tests `SUCCESS`；Branch validation 按 workflow 条件 `SKIPPED`，不计 PASS，也不作为失败。
- 旧 PR [#269](https://github.com/just2512/nihaixia-app/pull/269) 已关闭（未合并），由 #271 替代；旧分支、提交及其 head run `44103431651`（Flutter regression SUCCESS）保留作历史证据，不删除、不把旧 SHA 的结果迁移为当前主线验收。
- master `36fa1f758c833cde8972791b236f0d7b259b440c` 的 Flutter regression run `44109707310`：Flutter regression 与 Android arm64 CI 均 `SUCCESS`；Branch validation `SKIPPED`。同 SHA Flutter Quality Gate run `44109707100` 在本次台账更新时仍为 `IN_PROGRESS`，不能记录为 PASS。
- 当前最新 master 已推进至 `590e17054faea259bd3c23e360daafd0500d5fed`。合并后 Flutter tests run `44111834811` 与 Flutter Quality Gate run `44111834831` 均已启动、当前仍 `IN_PROGRESS`；必须以这两个 run 的终态更新最新主线状态，不得用前一 SHA 的通过结果替代。
- Phase 1/2 Find N2 实机交互、本地 E4B 多轮问答及历史恢复 TRACE 继续为 `UNKNOWN / LOCAL ONLY`；CAI-READ-01 与 CAI-RESULT-01 保持 `PARTIAL`。在设备验收证据补齐前不启动 Phase 3 页面扩展。

---

### 57.28 2026-11-18 情境问 AI 云端扩展恢复与当前执行基线

#### 最新主线与已集成切片

- 当前 master：`a3212f0ea08daa766384272c89287303d08d34a2`。
- PR [#279](https://github.com/just2512/nihaixia-app/pull/279) 已合并，merge SHA：`9339231426cba38578f656b3453b267abacecaf8`；紫微单宫星曜字段级情境入口绑定稳定 `fieldPath`、不可变 snapshotId/ruleVersion，并以实时引擎字段与结构化快照双重校验。最终 head `5950cd7bf9bebb629263c23b0bd03d9c370004a5` 的 Flutter workflow run `44239998784` 为 SUCCESS；Android arm64 job 需以该 run 的 job 终态记录。
- PR [#285](https://github.com/just2512/nihaixia-app/pull/285) 已合并，merge SHA：`e9658c9f98ee0651c170a784fcaa154bdca4057b`；方剂详情页新增知识条目级情境提问，使用公式数据资产版本、稳定条目锚点、Resolver 精确解析和 explanation-only 学习助手。最终 head `0e8e89f3c0d61fc989391b970bf006836f996ae8` 的 Flutter workflow run `44241463173` 为 SUCCESS；Android arm64 job 需以该 run 的 job 终态记录。
- PR [#280](https://github.com/just2512/nihaixia-app/pull/280) 已合并，merge SHA：`a3212f0ea08daa766384272c89287303d08d34a2`；紫微结果整体问 AI 改为完整结构化快照，覆盖真实输入、实际经纬度、规则版本、完整 App 结果和 source IDs，展示摘要不再作为权威事实。最终 head `7d7723d5e26f0f49574eeee7e423f7990f9fe7fd` 的 Flutter workflow run `44247435585`：Flutter regression SUCCESS、Android arm64 CI SUCCESS；Branch validation 按 PR 条件 SKIPPED，不计 PASS，也不视为失败。
- PR #279/#280/#285 的 Find N2 真机交互与本地 E4B 多轮 TRACE 均未由云端 CI 覆盖；不得把云端 PASS 扩写为端到端 PASS。

#### 当前主线 CI

- master `a3212f0ea08daa766384272c89287303d08d34a2` 的 Flutter tests run `44254692807` 与 Flutter Quality Gate run `44254692897` 当前均为 IN_PROGRESS；此前 master `e9658c9f98ee0651c170a784fcaa154bdca4057b` 的 Flutter tests `44242753430` 与 Quality Gate `44242753459` 均 SUCCESS，但不得替代新 SHA 的终态。

#### Phase 3 云端扩展切片

**CAI-HERB-01：本草详情情境提问**

- 独立分支：`feat/ai-context-herb-detail-entry-20261118`；基线 master：`a3212f0ea08daa766384272c89287303d08d34a2`。
- PR [#288](https://github.com/just2512/nihaixia-app/pull/288) 当前 head：`fa85b231f100061ff538170588ffb5e869a6ca63`；Flutter regression run `44255018162` SUCCESS，Android arm64 CI 仍 IN_PROGRESS。初始 head `53413873000721875a18d6e982638b2eb1f6b024` 的 run `44254984772` 已 CANCELLED，不继承为 PASS。
- 变更范围：本草详情页“问 AI 解读当前本草”入口；以 `herbs.json` blob SHA 固定资料版本；Resolver 只做 `getExactByName` 精确解析，禁止别名/模糊匹配静默切换条目；传递本经原文、性味、主治、注释、剂量、禁忌、临床口述等结构化字段；采用 learning + explanation-only，关闭面板后恢复原滚动位置。
- 新增正/负向 Resolver 测试与入口 widget test。未修改本草资产、剂量、诊断规则或处方行为。必须以当前 head 的 Flutter regression 与 Android arm64 均 SUCCESS 为合并门槛。

**CAI-FOLD-ROUTE-01：折叠屏知识详情路由**

- PR #284 的原分支基于旧 master `9339231426cba38578f656b3453b267abacecaf8`，不直接集成。其最新完整回归 run `44248340713` 为 FAILURE：全量 1732 passed / 4 failed / 15 skipped；Android arm64 SUCCESS。失败证据保留：半折叠方剂详情右边界 445.5649dp，超过 388dp 物理面板；古籍章节目录 3 项测试的来源 textScaler=200%，路由后实际读数为 100%。未放宽断言、未删除测试。
- 已基于最新 master `a3212f0ea08daa766384272c89287303d08d34a2` 建立替代独立分支 `fix/fold-aware-root-route-context-20261118`。
- PR [#286](https://github.com/just2512/nihaixia-app/pull/286) 当前 head：`37f0a792a73de650e325088f415303df2c994cdf`；新 head Flutter regression run `44256063311` IN_PROGRESS。首轮 head `45b9f4c992abc048975e87da3a69c27bc794c6b4` 的 run `44254837472` 静态分析 PASS，但完整回归的半折叠方剂详情几何断言仍为 445.56dp > 388dp；已在当前 head 将八处知识详情路由改为 root Navigator，同时保留完整 MediaQueryData 和 AdaptiveSinglePane 局部坐标几何修复。旧 head 结果不继承为 PASS。PR #289 已关闭为 SUPERSEDED，其 root Navigator 思路已吸收到 #286；只验收 #286 当前 head。不得将旧 PR #284 的 CI 结果迁移给新 head。

#### 设备门禁与执行顺序

- 依 `docs/contextual-ask-ai-spec.md` Phase 3 新版条款，云端工程门禁与最终设备门禁分离。设备验收不阻止继续实施本草、方剂、经典、医案及其他工具上下文切片；每个切片仍需独立分支、稳定来源契约、负向测试、真实调用链自动化和最新 head CI。
- Find N2 外屏/内屏/半折叠/分屏/键盘 TRACE，以及本地 E4B 多轮回复、Native 状态、空响应与历史恢复 TRACE，集中留到所有云端工作完成后的最终本地验收。未取得真实 TRACE 的项目继续标记 `UNKNOWN / LOCAL ONLY`；CAI-READ-01 / CAI-RESULT-01 不得因云端扩展完成而自动改为端到端 PASS。
- 当前下一步：先收敛 #288、#289 最新 head CI；通过后小批量合并并刷新 master CI/Quality Gate，再继续下一类阅读入口。禁止用旧 SHA、SKIPPED 或 CANCELLED 代替 PASS。

**CAI-NEIJING-01：内经十维度条目情境提问**

- 独立分支：`feat/ai-context-neijing-entry-20261118`；基线 master：`a3212f0ea08daa766384272c89287303d08d34a2`。
- PR [#291](https://github.com/just2512/nihaixia-app/pull/291) 当前 head：`e528d7f06ede42651c33162aa34f33f640146f38`；Flutter regression run `44255568657` IN_PROGRESS。
- 以稳定条目 ID `neijing:<id>`、`neijing_entries.dart` blob SHA、source ID 构成上下文身份；Resolver 精确查找 `kNeijingEntries`，校验标题/版本/来源，未知身份 fail closed。
- 结构化传递经典原文、出处、白话译解、倪师解读、维度与标签；Prompt 保留【推断】标记，允许讨论辨证思路与临床判断，但不将单条条目冒充完整诊断证据。
- 新增 Resolver 正/负向测试与展开条目入口 widget test。未修改经典内容或诊断规则。

**执行台账刷新 PR**

- PR [#290](https://github.com/just2512/nihaixia-app/pull/290) 仅更新本台账；head `b1fc23693cfc29833762ff938169eef56b0bcd4c`，Flutter workflow run `44255371474` IN_PROGRESS。文档 PR 未合并前，master 台账仍保持旧版本。

---

### 57.30 2026-11-18 本草合并、内经入口修正与折叠屏修复集成基线

#### 主线更新

- PR [#288](https://github.com/just2512/nihaixia-app/pull/288) 已合并，merge SHA：`d15420883e724258f50509e9d85bd9fc3a51c0a7`。其最终 head `fa85b231f100061ff538170588ffb5e869a6ca63` 的 Flutter regression run `44255018162` SUCCESS、Android arm64 CI SUCCESS。
- 新 master `d15420883e724258f50509e9d85bd9fc3a51c0a7` 的 Flutter tests run `44256197363` 与 Flutter Quality Gate run `44256197344` 当前 IN_PROGRESS；此前 `a3212f0e` 的 Flutter tests SUCCESS，但 Quality Gate 尚未终态。不得以父 SHA 的结果替代新 master 的结果。

#### 内经条目入口：旧 PR 与重建 PR

- 旧 PR #291 分支基于 `a3212f0e`，最终 head `e528d7f06ede42651c33162aa34f33f640146f38` 的 Flutter 全量回归为 **1739 passed / 15 skipped**，新增内经 Resolver 与入口 widget test 均通过；静态分析因 `lib/screens/neijing_entries_screen.dart:16:8` 一条未使用的 `ai_context_ref.dart` import warning 失败。该 warning 已定位，不是测试失败；旧 PR #291 已关闭为 SUPERSEDED。
- 新 PR [#292](https://github.com/just2512/nihaixia-app/pull/292) 基于已包含 PR #288 本草上下文的 master `d15420883e724258f50509e9d85bd9fc3a51c0a7` 重建，分支 `feat/ai-context-neijing-entry-post-herb-20261118`，head `67a3c787d94aee069f9c9e483b633e0582d5bb50`，Flutter regression run `44256501312` IN_PROGRESS。已移除未使用 import，并保留本草 Resolver / Prompt 代码，不覆盖 #288。仅以新 head 的 Flutter regression 与 Android arm64 SUCCESS 为合并条件。

#### 折叠屏知识详情路由

- 旧 PR #284 已关闭为 SUPERSEDED，失败 run `44248340713` 保留为根因证据。
- PR #289 已关闭为 SUPERSEDED；其 root Navigator 方案已吸收到 PR #286。
- PR [#286](https://github.com/just2512/nihaixia-app/pull/286) 当前分支 head `37f0a792a73de650e325088f415303df2c994cdf`，基于旧 master `a3212f0e`；最新 head Flutter regression run `44256063311` IN_PROGRESS。实现同时包含来源完整 MediaQueryData、AdaptiveSinglePane 局部坐标几何修复和 root Navigator，保留 388dp 原始边界断言。
- PR #288 已先合并，因此 #286 需要在其 CI 终态确认后重建到最新 master `d1542088`，不能直接把旧 base 分支视为可合并。重建后的 head 必须重新运行完整 CI。

#### 台账 PR

- 旧 PR #290 的分支基于 `a3212f0e`，其最新 head CI 被后续提交取消；本节及 §57.28–57.29 已复制到以最新 master `d1542088` 为基线的新台账分支 `docs/ai-modernization-ledger-post-herb-20261118`。旧 PR #290 不作为最新主线台账合并入口。
- Find N2 实机和本地 E4B 多轮 TRACE 继续保持 UNKNOWN / LOCAL ONLY，留到云端工作全部收尾后的最终本地验收；云端 Phase 3 不等待设备门禁。

---

### 57.31 2026-11-18 最新 head 重建状态

- PR #286 已关闭为 SUPERSEDED；其最新实现已重建为 PR [#294](https://github.com/just2512/nihaixia-app/pull/294)，基于 master `d15420883e724258f50509e9d85bd9fc3a51c0a7`，head `5b12a3b925804132c3e3b815399c6c3598fcd338`，Flutter regression run `44256707358` IN_PROGRESS，静态分析 SUCCESS；完整回归仍在运行，Android arm64 尚未进入终态。
- PR [#292](https://github.com/just2512/nihaixia-app/pull/292) 当前 head `67a3c787d94aee069f9c9e483b633e0582d5bb50`，Flutter regression run `44256501312` IN_PROGRESS，静态分析 SUCCESS；完整回归仍在运行，Android arm64 尚未进入终态。
- PR #291 旧 head 的唯一 analyzer failure 已定位为未使用 import；其全量回归 1739 passed / 15 skipped。新 PR #292 已在最新 master 重建并移除该 import。
- master `d15420883e724258f50509e9d85bd9fc3a51c0a7` 的 Flutter tests run `44256197363` SUCCESS；Flutter Quality Gate run `44256197344` 仍 IN_PROGRESS（Android native unit tests）。
- PR [#293](https://github.com/just2512/nihaixia-app/pull/293) 的台账内容已更新到本节；最新提交会触发新 head CI，旧 head run 不作为当前 head 验收证据。
- #284/#286/#289/#290/#291 已关闭为 SUPERSEDED；当前有效集成入口为 #292、#294、#293。设备验收仍为最终本地门禁，不阻止继续云端 Phase 3。


---


---

### 57.32 2026-11-19 情境问 AI Phase 3 集成基线（主线复核）

#### 主线与已集成能力

- 本节前置主线基线：`82d38c9d77ccac55555d18a943e204e9a6886531`。随后 PR #336 合入研纪前端设计台账更新，master 为 `ff0e0963029f2434f0134c3fcf3066daadd8cb4a`；PR #334 再按普通 merge 合入小六壬情境结果入口，当前 master 为 `5fbb32bceb5701138b0812eb809338ec8917a0db`。
- PR [#331](https://github.com/just2512/nihaixia-app/pull/331) 梅花字段级入口已普通 merge，merge SHA：`cc1d3c6c7800b9a9cc17603d38768cfdcd2c6ca3`；最终 head `b810d83bff831a9164f7bec7b83c7b1e761417b3`，workflow run `44466925600` SUCCESS。
- PR [#333](https://github.com/just2512/nihaixia-app/pull/333) 易经字段级入口已普通 merge，merge SHA：`82d38c9d77ccac55555d18a943e204e9a6886531`；最终 head `96065c7aa62bdef52e14f4d41090686ff154f6c8`，workflow run `44469526498` SUCCESS。
- master `ff0e0963029f2434f0134c3fcf3066daadd8cb4a` 的 Flutter tests run `44487318453` SUCCESS（Flutter regression、静态分析、AI 契约/检索黄金快照及 Android arm64 CI 均 SUCCESS）；同 SHA Flutter Quality Gate run `44487318513` 在本节更新时仍 IN_PROGRESS，不得计为 PASS。
- PR [#325](https://github.com/just2512/nihaixia-app/pull/325) 已提供梅花易数整体结果情境入口；PR [#321](https://github.com/just2512/nihaixia-app/pull/321) 提供《伤寒论》条文选择至学习助手的真实调用链测试；PR [#324](https://github.com/just2512/nihaixia-app/pull/324) 提供方剂、本草、内经真实入口调用链测试。
- 医案入口使用精确记录 Resolver 与来源账本 Prompt；八字字段入口由 PR #329 合入，梅花/易经字段入口分别由 #331/#333 合入。字段解释均要求先验证所属完整快照，再从白名单字段路径取值；不重新排盘、不修改确定性算法或既有结果。
- 上述情境入口复用现有助手会话、模式路由、来源回链和 explanation-only 面板；没有另建聊天/会话/模型执行体系或数据库 schema。

### 57.33 2026-11-19 小六壬结果情境入口（PR #334，已合入）

#### 切片定义与集成证据

- 独立分支：`feat/ai-context-xiaoliuren-result-20261119`；PR [#334](https://github.com/just2512/nihaixia-app/pull/334)。
- 最终 PR head：`5341c783f6cb07ae24e5199fad9ace0d9a8a7787`；PR head workflow run `44486715901` 的 Flutter regression tests 与 Android arm64 CI verification APK + unit tests 均 SUCCESS。Branch validation 按 workflow 条件 SKIPPED，不计为 PASS；本次合并门槛按情境协议 §11 的 Flutter regression 与 Android arm64 两项核验。
- PR #334 已于 2026-11-19 以普通 merge 合入；merge commit：`5fbb32bceb5701138b0812eb809338ec8917a0db`。不使用 squash，保留该独立工作分支的提交 ancestry。
- 该 PR 初始 head 的 workflow run `44484657588` 曾出现 `1778 passed / 2 failed / 15 skipped`；两项失败均来自新增页面 Widget 测试：窄屏列表入口尚未滚动进入视口，以及测试将实际运行时辰写死。修复后 head `5341c783` 的完整 Flutter regression 与 Android arm64 均 SUCCESS；未删除失败测试、未降低断言标准。
- 文件范围：`lib/services/xiaoliuren_tool_executor.dart`、`lib/services/ai_context_resolver.dart`、`lib/services/ai_context_prompt_builder.dart`、`lib/screens/xiaoliuren_screen.dart`、`test/xiaoliuren_contextual_result_entry_test.dart`。
- 页面通过单次 `executeWithSnapshot` 同时获取显示用 `XiaoliurenChart` 与 AI 上下文快照；只有确定性执行成功且存在完整快照时才启用入口。Resolver 校验真实输入、执行日期、时辰、双口径选择、规则/数据版本、source IDs 和 SHA-256 快照摘要，并重建本地引擎结果；只有 `RESOLVED` 才允许构建 Prompt。
- 快照明确保留“通行掌诀”或“《多能鄙事》”口径；不把任一口径宣称为唯一传统或事实预测。缺参、错源、过期规则、内容篡改、摘要不符或重建不一致均 fail closed，不生成模型上下文。
- 页面入口复用 `showContextualAiSheet`、`AssistantMode.metaphysics` 与 explanation-only；新增真实页面 Widget 测试覆盖 402dp 底部弹层、775dp 侧栏、实际页面时辰上下文和关闭后的滚动位置恢复。未修改小六壬原有纯函数、宫位顺序、歌诀数据或既有口径。
- 回滚只需撤回小六壬页面入口及对应快照/Resolver/Prompt 适配；保留原页面和既有确定性计算。

#### 合并后主线 CI 与云端后续

- master `5fbb32bceb5701138b0812eb809338ec8917a0db` 的 post-merge Flutter tests run `44488879209` 与 Flutter Quality Gate run `44488879213` 均已触发；本节生成时两者均 IN_PROGRESS。不得用父 SHA `ff0e096` 的结果替代合并后主线终态。
- PR #334 的设备外屏/内屏/半折叠/分屏/键盘交互，以及本地 E4B GPU/CPU 多轮、Native 生命周期、进程恢复和完整 TRACE 仍为 `UNKNOWN / LOCAL ONLY`，统一留到所有云端 Phase 3 工作收尾后的最终 Find N2 本地验收。
- 旧分支 `feat/ai-context-almanac-result-20261118`、`feat/ai-context-yunqi-result-20261118` 不直接继承旧 head 的实现或 CI 结论；后续若继续，应先比较当前 master 并从最新 `5fbb32b` 重建独立工作分支，重新核验文件所有权、真实调用链、负向测试、布局测试和最新 head CI。
- 下一步云端工作应继续检查已合入 Phase 3 入口的调用链覆盖与未集成工具/知识入口；没有设备依赖的代码、测试、CI、文档事项继续推进。设备门禁仅作为最终端到端证据，不得写成云端工作的 BLOCKED 原因。


## 2026-11-20：Phase 3 情境问 AI 结果入口连续集成记录

### 小六壬 / 节气 / 轩辕黄帝四季歌

- 当前 master：`2e8cb9d9f1e2b53f257985675901ee2ba755b125`。
- PR #338（小六壬）以普通 merge 合入，merge commit：`da24a340b528dbfdc4b1c7981c705ce3a60b5049`；head：`ac4ef732dc398adf7806ab2d7ba2a7cfe774d229`。
- PR #340（节气）以普通 merge 合入，merge commit：`3533000b517e07ffeda94d24560279cec4ee4f88`；head：`b05ddff2229c619cb5903bd3b26068f23f9ebebd`。
- PR #342（轩辕黄帝四季歌）以普通 merge 合入，merge commit：`2e8cb9d9f1e2b53f257985675901ee2ba755b125`；head：`f7d3a0030e8633eee087858d5f2a1d37a40fd9fd`。
- 三项均按顺序集成，保留独立提交 ancestry；没有 squash。每项最新 head 的 Flutter regression 与 Android arm64 CI verification APK + unit tests 均 SUCCESS。Branch validation 因 workflow 条件 SKIPPED，不计 PASS；合并后 master 的 Flutter tests 与 Flutter Quality Gate 均 SUCCESS（run IDs：`44554126887`、`44554126881`）。
- 小六壬复用确定性引擎，快照保留用户选择的计算口径，校验来源、规则/数据版本、摘要和重建结果；仅 RESOLVED 允许进入 Prompt。
- 节气结果入口绑定本地节气结果，明确节气日期来源缺失时不得自行补造；专项断言修正为与真实 Prompt 用语一致后通过。
- 黄帝四季歌复用现有 Headless 执行器和本地数据；快照保留原始出生输入用于本地重建，Prompt 对精确出生日期/钟点脱敏；页面对照可见结果，来源、规则、摘要或重建不一致均 fail closed。民俗内容标记为文化参考，不作科学预测。
- 本批变更均未改动既有确定性算法、传统资料内容或既有工具入口。设备折叠屏、键盘、分屏和本地 E4B TRACE 仍为 `UNKNOWN / LOCAL ONLY`，不阻止云端 Phase 3 继续推进。

### 下一云端切片：袁天罡称骨结果入口

- 目标页面：`lib/screens/chenggu_bone_screen.dart`；现有 Headless 执行器：`lib/services/chenggu_tool_executor.dart`。
- master 已有 Headless 执行器和基础单测，但页面仍自行计算并返回旧版 `AssistantToolResult`，只带 `local-engine:chenggu`，未携带数据 source ID、规范化 arguments 和可重建快照；尚未接入统一 Resolver/Prompt 的情境问 AI 入口。
- 下一分支从当前 master `2e8cb9d9f1e2b53f257985675901ee2ba755b125` 创建。实施时须让页面展示结果与 AI 上下文来自同一次 Headless 执行；保留原“带回助手”操作；快照校验八字设置（真太阳时、早晚子时）、历法口径、称骨数据来源、规则/数据版本和结果摘要。Prompt 不得发送精确出生日期/钟点；称骨文案作为传统民俗文化参考，不能表述为事实命运判断。
- 自动验收至少覆盖成功/缺参/非法日期时间/多余参数/来源错配/规则过期/结果篡改/摘要不符/重建不一致，以及页面 402dp/775dp、旧入口并存、关闭后滚动恢复和 Prompt 脱敏。Find N2 真机验收留到云端工作全部完成后统一执行。

---

## 59. 2026-11-21 主线增量复核与云端续接（当前基线：`f07ea4530df995d6e21be0556195b816a4761c61`）

> 本节为当前有效状态的增量覆盖记录。此前各节保留历史决策和当时证据；如历史“下一步”与本节冲突，以本节最新主线复核为准。设备 TRACE 仍是最终本地验收项，不构成云端 Phase 3 阻塞。

### 59.1 最新 master 与近期集成

- 当前主线：`master`，HEAD `f07ea4530df995d6e21be0556195b816a4761c61`；Fork 默认分支仍为 `master`，本轮没有从上游同步或改动上游仓库。
- PR #362「三山国王灵签结果情境入口」已于 2026-11-21 合并，merge commit 即当前 HEAD `f07ea4530df995d6e21be0556195b816a4761c61`；最终 head `0a2a04172e9c74977323d812dc2083d50d5fb842` 的 Flutter regression 与 Android arm64 verification 均 SUCCESS（run `44759096411`）。Branch validation 为条件性 SKIPPED，不计 PASS。
- PR #358 玉匣灵兆当前时辰文本入口已合并至父主线 `d397dc568a0981e7f19ff6caa62e7c7ccd7b46f2`；PR #357 称骨派生农历隐私修正亦已合并。称骨、受生债和玉匣灵兆结果上下文继续保留既有来源校验、不可变快照与 Prompt 脱敏规则。
- 当前 master SHA `f07ea4530df995d6e21be0556195b816a4761c61` 的 Flutter tests run `44846954598` 与 Flutter Quality Gate run `44846954627` 已触发；本次记录时两者均为 IN_PROGRESS。不得使用父 SHA `d397dc5` 的成功结果替代当前 HEAD 的 post-merge 验收。

### 59.2 经方度量衡单位换算入口：重建与当前状态

- 旧 PR #363 基于父主线 `d397dc568a0981e7f19ff6caa62e7c7ccd7b46f2`，其 head `e815abf108d748f4901bdb0d8a8f6f2a6ffd90c1` 的 Flutter 全量 regression 与 Android arm64 verification 均 SUCCESS（run `44758876514`）。但该分支相对最新 master 已落后 3 个提交，且 Resolver/Prompt Builder 与 #358/#362 在相同扩展点新增逻辑；旧 PR 已关闭为 SUPERSEDED，旧 SHA 的 CI 不转移给新 head。
- 已从当前 master `f07ea4530df995d6e21be0556195b816a4761c61` 新建独立分支 `feat/ai-context-dosage-conversion-mainline-20261121`，只将单位换算切片三方合并到当前树；未覆盖 Yuxiaji 与 Sanshan 已合并逻辑。提交：`b7e29593f05a704f66282dbe17f15ca5d2574e15`；PR #364 当前 head 即此 SHA。
- 文件范围仅为：
  - `lib/screens/dosage_converter_screen.dart`
  - `lib/services/dosage_result_context_executor.dart`
  - `lib/services/ai_context_resolver.dart`
  - `lib/services/ai_context_prompt_builder.dart`
  - `test/dosage_contextual_result_entry_test.dart`
- 快照只包含本次显式单位换算参数、App 确定性输出、单位、双来源及规则版本；不读取页面特殊药物换算表、剂量参考和体质剂量提示。Resolver 对来源、参数、规则版本、快照摘要和本地重建结果执行 fail-closed 校验。Prompt 仅解释 App 已执行的单位换算，不重新计算、不推导药物剂量、不提供处方或个体用药建议。原“带回助手”入口保留。
- PR #364 以 `f07ea4530df995d6e21be0556195b816a4761c61` 为 base，最终 head `b7e29593f05a704f66282dbe17f15ca5d2574e15`；当前 head workflow run `44847499606` 的 Flutter regression `SUCCESS`（1838 passed / 15 skipped），Android arm64 CI verification APK + unit tests `SUCCESS`，包含 APK 构建、备份 Manifest、ABI/SHA-256、Android 单测、JUnit XML 和工件上传。Branch validation 按 workflow 条件 `SKIPPED`，不计 PASS。PR #364 已于 2026-11-21 以普通 merge 合并，merge commit `aba2493edfc7be429de18fd3313a884bc4d7dc5c`。旧 PR #363 的成功结果不作本 PR 验收。
- PR #364 已满足最新 head 的 Flutter regression 与 Android arm64 门禁并合并；当前 post-merge master 为 `aba2493edfc7be429de18fd3313a884bc4d7dc5c`，Flutter tests run `44848636868` 与 Flutter Quality Gate run `44848636881` 已触发，记录更新时均为 `IN_PROGRESS`，必须等待两者终态 SUCCESS 后才能将 post-merge 主线标记 PASS。

### 59.3 剩余云端 Phase 3 切片与文件所有权

- 本轮重新确认的明确页面缺口以本节 §59.5 的当前主线差异审计为依据：小儿关煞、周公解梦；单位换算由 PR #364 承接，不再重复建立切片。
- 下一优先切片为小儿关煞（Guansha），随后周公解梦（Dream）。两者都必须在当时最新 master 上独立建分支；不得复用已落后且 diverged 的旧 Guansha 分支作为集成基线。
- Guansha 必须复用页面现有 Headless/确定性执行能力，确保页面展示结果与 AI 快照来自同一次执行；稳定绑定城市来源、规则/数据版本、执行结果及摘要。发送给模型的数据只允许解释已核验的四柱/关煞命中，并严格脱敏出生日期、钟点、性别、出生地、坐标及派生农历信息；不得生成儿童健康诊断、风险判断或治疗建议。
- Dream 只对一个已确认的本地词条构建上下文；多候选必须先澄清，不得把自由描述直接交给模型或让模型代替本地数据检索。模型只解释已验证词条，不作现实吉凶、心理或医学诊断。
- `lib/services/ai_context_resolver.dart` 与 `lib/services/ai_context_prompt_builder.dart` 当前有多个 Phase 3 功能共享扩展点。单位换算 PR #364 已合入当前主线；Guansha 可从 `aba2493edfc7be429de18fd3313a884bc4d7dc5c` 及其之后的最新 master 建立独立分支，并拥有这两个共享文件的本切片修改权。Guansha 合并后再创建 Dream 分支，禁止两个切片并行改写共享文件。每个活跃分支仍须明确文件所有权，避免并行覆盖。

### 59.4 云端与最终本地验收边界

- 云端继续完成所有没有设备依赖的 Resolver/Prompt、页面入口、稳定快照、来源回链、隐私负向测试、402dp/775dp 布局自动化、滚动恢复、文档和 CI 工作。
- Find N2 外屏/内屏/半折叠/分屏/键盘交互，以及本地 E4B GPU/CPU 多轮、Native 状态、空响应、历史恢复与完整 TRACE，统一留到所有云端切片完成后的最终本地验收。
- 未取得真实设备证据的项目继续标记 `UNKNOWN / LOCAL ONLY`；云端 CI 或模拟布局不得扩写为设备 PASS，也不得以设备 TRACE 缺失为由停止云端工作。
- 下一项自动执行任务：当前主线 post-merge Flutter tests / Quality Gate 取得终态；随后从最新 master 启动 Guansha 独立实现切片，完成后再启动 Dream。


### 59.5 工具/页面情境入口差异审计（按当前 master 代码复核）

本节恢复此前未进入 master 的旧台账 §58.5 差异清单，并按 `f07ea453` 当前文件树重新核实；不把工具注册、Headless 执行能力或旧页面“带回助手”误判为已具备结构化结果情境入口。

| 模块 / 页面 | 当前代码证据 | 结论 |
|---|---|---|
| 八字、紫微、易经、梅花、小六壬 | 已有整体结果入口；八字/紫微/易经/梅花具备字段级入口 | 已覆盖；后续只处理真实缺陷，不重复造入口 |
| 黄历、五运六气、子午流注、节气、轩辕黄帝四季歌 | 已有整体结果入口及专用 Resolver/Prompt | 已覆盖 |
| 袁天罡称骨、受生债 | 整体结果入口已合并；称骨派生农历字段由 PR #357 合入的 Prompt 脱敏规则处理 | 已覆盖；后续只修真实回归 |
| 三山国王灵签、玉匣灵兆 | 原 PR #354/#358 实现已先后集成；#362 完成三山灵签入口主线合并 | 已覆盖；以当前 master 实际代码为准 |
| 经方度量衡单位换算 | Headless `DosageToolExecutor` 原已存在，旧页面无结果情境入口；PR #363 基线过期，已由最新 master 重建为 PR #364 | 已合并，见 §60.1 |
| 小儿关煞 | 现有 `GuanshaToolExecutor` 是 Headless，但主线页面仍直接调用八字引擎与关煞引擎，尚无不可变快照/Resolver/Prompt 页面入口 | 下一实施切片；旧分支已具备可复用实现参考，但已 diverged（ahead 13 / behind 34），不得直接合并或继承其 CI |
| 周公解梦 | 有 412 条本地词条及 `DreamToolExecutor`；页面当前只在本地搜索、展示卡片，尚无结果情境入口 | 后续实施切片；只对用户明确点击的单条词条建立上下文；候选列表、多匹配或自由文本检索不得自动生成解释 Prompt |
| 我的命盘库 | 只是保存记录列表，打开记录后进入已有八字/紫微结果页 | 不新增列表级重复入口 |
| 问诊历史、危急提示 | 属会话历史与安全流程，并非独立确定性工具结果页 | 不为覆盖数量创建空壳结果入口；若后续需要解释单条历史，先定义精确记录身份、来源和权限 |

#### Guansha 实施约束

- 当前主线已具备确定性 Headless `GuanshaToolExecutor`，其输入为 `birth_date`、`birth_time`、`gender`、`birthplace`，拒绝模糊城市，不回退默认经纬度；来源为 `local-engine:guansha`、`local-data:guansha`、`local-data:city-locations`。
- 新入口必须统一页面展示与 AI 快照的数据路径。用户未选择唯一出生城市时仍允许原页面测算，但必须禁用情境 AI；如页面先后执行两次确定性运算，必须比对所有用户输入、实际经纬度、排盘设置和完整命中结果，任何不一致均 fail closed。优先使页面显示数据与 AI 快照取自同一个 Headless execution object。
- 快照需绑定引擎、规则数据、城市目录、锁定包版本、真太阳时/早晚子时设置和 SHA-256 内容身份；精确儿童公历生日、当地钟点、性别、出生地、经纬度及派生农历不得进入模型 Prompt。四柱/命中结果是否提供给模型，以最小化可识别信息且能解释已确认结果为限；不得把出生资料或关煞文字推断成儿童疾病、发育/伤害风险、治疗或预防建议。
- 入口须明确用户再次确认本次输入、使用 explanation-only；保留原“带回助手”功能。负向测试覆盖错源、缺参、模糊城市、输入改变、设置改变、快照篡改、规则过期与重建不一致；页面覆盖 402dp/775dp、结果更新后入口失效、关闭后滚动恢复。
- Resolver 与 Prompt Builder 由 #364 后续共享扩展点；Guansha 分支只能从 #364 合并后的最新 master 创建，不与 #364 平行编辑相同文件。

#### Dream 实施约束

- 当前 `DreamToolExecutor` 已能检索 412 条本地数据，但自由文本检索可能产生多个候选；其候选列表只是按数据集原始顺序展示，不代表相关度，不得由模型选第一条或合成多条。
- 页面新入口应绑定用户明确选择的 `DreamEntry.id`，由 App 本地数据集精确读取该条目；快照只传入稳定 ID、分类/关键词、条目原文、释义、原始民俗标签、source 字段及数据文件 blob SHA，不传入用户自由描述或不必要的敏感梦境叙述。若选择流程涉及多候选，必须先让用户确认具体条目。
- Prompt 只归纳所选本地文本，明确吉凶标签是数据集民俗原文，不是事实预测；禁止现实事件保证、心理/精神疾病或医学诊断、投资/法律建议。Resolver 校验 ID、数据版本、来源、摘要并从本地数据精确重建。
- 页面测试需覆盖单条选中、多候选拒绝、不存在 ID、词条数据变化/过期、摘要篡改、窄/宽屏、滚动恢复和原搜索/收藏行为不回归。

#### 优先级与状态

- 仅剩的明确页面级结果情境缺口：Guansha、Dream；Dosage 已由 PR #364 接续，不应重复实现。
- 执行顺序：先完成 #364（含最新 head CI 与 master post-merge CI）→ Guansha 独立切片 → Dream 独立切片 → 再做全仓库情境入口目录复核与文档收口。
- 不新增“我的命盘库”或“问诊历史”空壳入口，不改动底层诊断、排盘、关煞、梦境检索和剂量换算的确定性业务规则。


---

## 60. 2026-11-21 经方度量衡情境入口合入与后续云端阶段

### 60.1 PR #364 合并事实与验收

- 合并前主线：`f07ea4530df995d6e21be0556195b816a4761c61`；PR #364 最终 head：`b7e29593f05a704f66282dbe17f15ca5d2574e15`；普通 merge commit：`aba2493edfc7be429de18fd3313a884bc4d7dc5c`。
- PR #364 Workflow run `44847499606`：Flutter regression tests `SUCCESS`，日志末尾为 `1838 tests passed, 15 skipped`；Android arm64 CI verification APK + unit tests `SUCCESS`。Android 步骤中 APK 构建、合并 Manifest 检查、ABI/SHA-256、Android 本地单测、JUnit XML 校验、APK 与测试工件上传均通过。
- Branch validation 按工作流的 `work/**` 条件被 `SKIPPED`，不计为 PASS，也不构成门禁失败；本次 PR 合并门槛的两个必需项 Flutter regression 与 Android arm64 均 SUCCESS。
- PR #364 保留原“带回助手”操作；新情境入口只传入本次显式单位换算参数、App 确定性输出、单位、规则和来源，不读取特殊药物换算表、体质剂量提示或临床剂量参考；模型只解释已经算出的换算，不重新换算、不推导药物剂量、不提供处方或个体用药建议。

### 60.2 合并后主线验收状态

- 当前 master：`aba2493edfc7be429de18fd3313a884bc4d7dc5c`。
- 此 SHA 的 post-merge Flutter tests run `44848636868` 与 Flutter Quality Gate run `44848636881` 均已触发；本节记录时状态为 `IN_PROGRESS`。两者均取得终态 SUCCESS 后，才可记录当前主线回归与质量门禁 PASS。
- 父 SHA `f07ea453` 的 Flutter tests / Quality Gate 均 SUCCESS，但不替代新 merge SHA 的 post-merge 验收。

### 60.3 下一云端切片与文件所有权

- 目前显式页面级结果情境入口只剩 Guansha、Dream；Dosage 已由 #364 合入。优先执行 Guansha，因其涉及儿童生辰、城市坐标、历法设置与传统民俗/健康边界；随后 Dream，因其需要单条本地词条身份与多候选澄清。
- Guansha 分支必须从最新 master 创建。当前已有 Headless `GuanshaToolExecutor`，但页面仍自行计算并回传旧结果。实现需让页面展示结果与 AI 快照共享同一个 Headless execution object；用户没有选择唯一城市时仍保留原测算能力，但不能启用 AI。快照本地保存原始出生资料、实际坐标、设置、规则/数据版本与摘要；Prompt 对精确生日、钟点、性别、地点、坐标和派生农历脱敏；不推断儿童疾病、健康风险、诊断或治疗。保留原“带回助手”入口。
- Dream 必须以用户明确选择的单条 `DreamEntry.id` 建立快照，不得把自由梦境描述发给模型或将检索候选列表自动当作唯一结果；多候选必须先由用户确认一条。Resolver 对 ID、数据源 blob SHA、来源、内容摘要执行精确回链；Prompt 只解释选中的本地民俗条目，不作现实吉凶保证、心理/医学诊断。
- `ai_context_resolver.dart` 与 `ai_context_prompt_builder.dart` 是这两个切片的共享扩展点，必须串行所有权：Guansha 完整集成与合并后，Dream 才能编辑这两个文件。每个切片均须覆盖错源、缺参、快照篡改/过期、重建不一致、Prompt 隐私和 402dp/775dp 页面自动化。
- Find N2 外屏/内屏/半折叠/分屏/键盘，以及本地 E4B 多轮、Native 状态、空响应、历史恢复与完整 TRACE 继续留到云端代码、文档和 CI 全部收尾后的最终本地验收；这些项目保持 `UNKNOWN / LOCAL ONLY`，不作为云端 Phase 3 的阻塞项。


---

## 60. 2026-11-21 PR #332 同步最新主线并重算许可库存

- 按三方关系将最新 `master`（`79e69c73928ae82b3b45913de92746c140962d9f`）合并到 PR #332 原 HEAD（`817d68faa8d6e1dc5db5c34b755344b744dd7dc5`）之上；PR 分支作为第一父提交，最新 master 作为第二父提交，保留两侧提交历史。主线相对共同基点的 13 个文件差异中，台账以“最新主线内容 + 本节许可验收记录”合并，其余 12 个文件确认 PR 分支与共同基线一致后采用主线版本；未覆盖 PR 侧既有代码。
- 共同上游基线仍为 `c0f14e77a7fb721fc332576d21fef5f100392d0b`。重新生成的文件库存：新增/修改 **858** 项（新增 **703**、修改 **155**），删除 **13** 项；分类为 Fork 商业授权候选 **344**、Apache 2.0 + Fork 双层许可 **149**、知识库排除 **364**、第三方排除 **1**。
- 新增 6 项均为主线最新增加的 Fork 自有情境执行器及回归测试：`lib/services/dosage_result_context_executor.dart`、`lib/services/sanshan_lingqian_result_context_executor.dart`、`lib/services/yuxiaji_omen_result_context_executor.dart`、`test/dosage_contextual_result_entry_test.dart`、`test/sanshan_lingqian_contextual_result_entry_test.dart`、`test/yuxiaji_omen_contextual_result_entry_test.dart`。其许可映射为 `LicenseRef-Nihaixia-Fork-Commercial`，权属状态保持 `OWNERSHIP_EVIDENCE_REQUIRED`；没有将知识库或第三方资料纳入商业授权。
- `.reuse/dep5` 已对 858 个路径逐项登记；无宽泛目录通配符；知识库/第三方排除继续使用 `NOASSERTION`。JSON、Markdown 和 DEP5 由同一文件分类数据重建/校对。
- 权属/来源状态：`OWNERSHIP_EVIDENCE_REQUIRED` **493** 项；`SOURCE_LICENSE_REVIEW` **365** 项。仍为待举证/待来源核验状态，自动门禁不构成版权确权。
- 商业授权文本保持版本 1.4：个人非商业使用限个人设备或非商业研究环境；对 Fork 自有修改在 GitHub 服务外公开再分发须事先书面许可，无论是否收费；商业或经营性使用另须书面商业授权。上游原始部分维持 Apache 2.0，知识库和第三方依各自来源许可。
- 本次合并后须以同一最终 PR HEAD 重新通过 Fork license boundary、Flutter 全量 regression、Android arm64 APK ABI verification + unit tests。旧 HEAD CI 成功结果不转移为新 HEAD 验收；Branch validation 的条件性 SKIPPED 不计 PASS。全部检查成功且 GitHub 显示 mergeable 后，方可合并 PR #332。


---

## 61. 2026-11-21 PR #332 Fork 商业授权最终验收与合并关闭

- **状态：已完成并合并。** PR #332：`https://github.com/just2512/nihaixia-app/pull/332`；PR 状态 `closed`、`merged=true`；GitHub merge commit：`9c91d2d84086ab74b25979a424875134405cdde2`。当前 `master` HEAD 与该 merge commit 一致。
- 最新 master `79e69c73928ae82b3b45913de92746c140962d9f` 已同步到 PR 分支；同步提交 `4f637f37e9113784d74f79286330fe5335293a07` 以 PR 原分支为第一父提交、最新 master 为第二父提交，保留双方 ancestry。同步后 GitHub mergeable 检查通过并执行普通 merge。
- 全仓库库存以共同上游基线 `c0f14e77a7fb721fc332576d21fef5f100392d0b` 重新核算：新增/修改 858 项（新增 703、修改 155），删除 13 项；Fork 商业授权候选 344、Apache 2.0 + Fork 双层许可 149、知识库排除 364、第三方排除 1。
- 主线新增六个文件均已写入 JSON、Markdown、DEP5；六个路径在 JSON 中分类为 `FORK_COMMERCIAL`，SPDX 为 `LicenseRef-Nihaixia-Fork-Commercial`，DEP5 逐项映射相同。DEP5 对 858 个路径逐项登记，无宽泛目录通配符；知识库及第三方排除使用 `NOASSERTION`。
- 商业许可版本 1.4：允许个人非商业使用；对 Fork 自有修改在 GitHub 服务外公开再分发，须事先取得书面许可，无论是否收费；商业/经营性使用另须书面商业授权。上游原始部分保留 Apache 2.0；知识库及第三方材料继续遵循各自来源许可。
- 原文核验：`LICENSE-FORK-COMMERCIAL.md` 与 `LICENSES/LicenseRef-Nihaixia-Fork-Commercial.md` 字节一致；`LICENSES/Apache-2.0.txt` 与根目录 `LICENSE` 字节一致。根目录 `LICENSE` 未改写。
- 同一最终 PR HEAD `4f637f37e9113784d74f79286330fe5335293a07` 的三项门禁均已取得终态 SUCCESS：
  - Fork license boundary：run `44858966668`，job `136707668177`，执行完整历史 checkout 后运行 `python tool/check_fork_license_inventory.py`，SUCCESS。
  - Flutter regression：run `44858966793`，job `136707668581`，Dart/Flutter 静态分析及完整回归套件 SUCCESS。
  - Android arm64：同一 Flutter run 的 job `136709446646`，arm64 CI Debug APK 构建、ABI/SHA-256、Manifest、Android unit tests 与 JUnit XML 校验均 SUCCESS。
  - Branch validation job `136707669983` 为条件性 SKIPPED，不计 PASS，也不影响上述三项必需门禁。
- **权属与来源待办仍须如实保留：** `OWNERSHIP_EVIDENCE_REQUIRED` 493 项尚待版权/职务作品/有效再许可权证据；`SOURCE_LICENSE_REVIEW` 365 项尚待来源许可人工复核。CI 通过及文件分类不等于版权确权，不得对外宣称这两项已完成。
- 仓库仍为 Public Fork；GitHub Terms D.5 的平台内 Fork 权利不受自定义 LicenseRef 撤销。本次没有执行永久 Leave network 或可见性变更。
- **关闭结论：** PR #332 的主线同步、清单/DEP5 更新、许可原文核验、自动许可门禁、Flutter 全量回归、Android arm64 ABI 与单测、同一最终 HEAD 的三项 CI 及 GitHub 合并均已完成。后续只跟进权属证据和来源许可人工复核，不回开本 PR 的工程合并任务。


---

## 62. 2026-11-21 Phase 3 云端续接：小儿关煞、周公解梦与五运六气图表字段

### 62.1 主线状态与已完成切片

- 当前 master 基线：`6114ff22babe188b6ef82a1dbf9974d5be44620a`，为 PR #375 合并提交；仓库默认分支仍为 `master`。
- PR [#373](https://github.com/just2512/nihaixia-app/pull/373)「小儿关煞结果情境入口」已合并，merge commit：`05e8f1e40023f589ff72bc1de3165214644b7ebc`；最终 PR head：`7d1ee1ac98ffef228371a01de1d956e4fdc217f6`。该 head 的 Fork license boundary run `44865376628` SUCCESS，Flutter regression run `44865376672` SUCCESS，Android arm64 verification APK + unit tests SUCCESS；条件性 Branch validation SKIPPED，不计 PASS。
- PR [#374](https://github.com/just2512/nihaixia-app/pull/374)「周公解梦单条 DreamEntry 情境解释」已合并，merge commit：`86dbac6c3714f593cffdb31400a25d74e581f8e7`；最终 PR head：`124d6c2a549acc89160fe933fcb39917eeb7d949`。该 head 的 Fork license boundary run `44886677963` SUCCESS，Flutter regression run `44886677964` SUCCESS，Android arm64 verification APK + unit tests SUCCESS；条件性 Branch validation SKIPPED，不计 PASS。
- Guansha 与 Dream 均已从“待实施缺口”转为主线已集成；旧台账 §59.3、§59.5、§60.3 中“下一步先 Guansha、再 Dream”的历史计划不再是当前待办，以本节和后续增量记录为准。
- 本轮没有同步上游仓库，也没有改变 master 的 Fork 边界。

### 62.2 五运六气三图字段级情境入口（PR #375）

- Task ID：`CAI-YUNQI-CHART-FIELD-01`。
- 独立分支：`feat/ai-context-yunqi-chart-field-20261121`；基线 `86dbac6c3714f593cffdb31400a25d74e581f8e7`；最终 PR head：`f01b80181057cf497a0770d315032bc1cb059479`，合并前相对 master ahead 33 / behind 0。
- PR [#375](https://github.com/just2512/nihaixia-app/pull/375) 已于 2026-11-21 以普通 merge 合并，merge commit：`6114ff22babe188b6ef82a1dbf9974d5be44620a`。范围仅限五运六气页面的运气五行图、五运图、六气图三个字段入口；未修改确定性运算引擎、年度数据、图表绘制算法或既有整年结果入口。
- 入口由当前 Tab 映射到固定白名单路径 `chart.wuxing`、`chart.wuyun`、`chart.liuqi`；单次 `YunQiToolExecutor.createStructuredSnapshot(_selectedDate)` 为引用、Resolver 与 Prompt 提供同一 snapshotId、规则版本、选中日期和本地来源。Resolver 校验成功执行状态、快照摘要、锚点、标题、来源、字段白名单，并通过现有年度结果 Resolver 本地重建；仅 RESOLVED 字段可构建 Prompt。
- Prompt 只解释当前选中的图表字段，明确 token 数 UNKNOWN、传统理论文化属性和个体医疗边界；页面保留原整年“问 AI”与“带回助手”入口。关闭情境面板后恢复页面滚动位置。
- 新增 `test/yunqi_contextual_chart_field_entry_test.dart`，覆盖三种字段数据、来源/标题/版本/路径/摘要负向校验、402dp 与 775dp 页面入口及滚动恢复。
- PR 的许可库存同步到共同上游基线 `c0f14e77a7fb721fc332576d21fef5f100392d0b`：新增/修改 863 项（新增 708、修改 155），删除 13 项；Fork 商业授权候选 349、Apache 2.0 + Fork 双层许可 149、知识库排除 364、第三方排除 1。新增测试按 `LicenseRef-Nihaixia-Fork-Commercial` 登记，权属仍为 `OWNERSHIP_EVIDENCE_REQUIRED`；不把知识库或第三方材料纳入 Fork 商业授权。

### 62.3 PR #375 最终 HEAD 自动验收、合并与主线 CI

- 初始 head `6732c78d91785fe7d78b241f819fbe857f9ad752` 的 Fork license boundary SUCCESS、Android arm64 SUCCESS；Flutter 全量回归为 1852 passed / 1 failed / 15 skipped。
- 唯一失败定位为新增 Widget 测试在图表 Tab 尚未进入视口时，对 `find.text(...).first` 做 hit-test，触发 `StateError: Bad state: No element`。该失败来自 Finder 空集合处理，不是产品逻辑；没有删除测试或降低断言。
- 后续按真实 CI 失败逐轮修复：
  - `ef6f83abee99ac665d5620986c8ab54a84c97023`：去掉视口外 Finder 的 `.first` 强制取值。
  - `96c4316d5882b74a8fa95c5767627dd7ac453e6a`：尝试从页面滚动到 TabBar；仍发现 TabBar 内部水平 Scrollable / lazy child 挂载顺序问题。
  - 最终 head `f01b80181057cf497a0770d315032bc1cb059479`：Finder 从带 `yunqi-page-scroll` key 的 ListView 内取页面子 Scrollable，采用 `scrollUntilVisible` 分步滚动，使 TabBar 实际挂载后再定位并点击标签。修复只调整测试定位/滚动，不绕过 UI 入口、数据、字段、滚动恢复或尺寸断言。
- 最终 head `f01b801` 的同 SHA 必需门禁全部终态 SUCCESS：
  - Fork license boundary：run `44903054377`（run #82），SUCCESS。
  - Flutter tests：run `44903054441`（run #4614），Flutter regression job `136842874145` SUCCESS；完整套件日志 `1853 tests passed, 15 skipped`。其中三图专项测试 `three YunQi charts resolve to separate allowlisted values from one annual snapshot`、`YunQi chart resolver rejects unsupported, stale, altered and wrong-source refs`、`each chart tab opens its own contextual field and restores page scroll at 402dp and 775dp` 均 SUCCESS。
  - Android arm64 verification APK + unit tests：同一 workflow run 的 job `136844653497` SUCCESS。APK 文件大小 132,508,021 bytes；APK 仅包含 `arm64-v8a` native ABI，所需 Flutter/JNI 库存在；合并 Manifest 检查 SUCCESS；APK SHA-256：`d85db56f7828029334467f1f9cab8c9241ac97843e37d4c857c5cb232309f452`；`:app:testDebugUnitTest` Gradle 构建 SUCCESS，JUnit XML 校验 SUCCESS。APK/ABI 证据工件 ID `14707007874`，Android unit-test 报告工件 ID `14706634104`。
  - Branch validation 为 workflow 条件性 SKIPPED，不计 PASS；不影响以上三项门禁。
- PR #375 已在 GitHub 显示 mergeable=true 的条件下，以普通 merge 合并；merge commit `6114ff22babe188b6ef82a1dbf9974d5be44620a`，合并时间 2026-11-21 12:27:18Z。
- 合并后 master 的 push workflows 已在 merge SHA `6114ff22babe188b6ef82a1dbf9974d5be44620a` 上全部取得终态 SUCCESS：
  - Fork license boundary：run `44903981710` SUCCESS。
  - Flutter tests：run `44903981702` 的 Flutter regression job `136845563449` SUCCESS，完整回归日志 `1853 tests passed, 15 skipped`；同一 workflow 的 Android arm64 job `136847295993` SUCCESS。APK 只包含 `arm64-v8a`，SHA-256 `2d1ed03d6f6ed50a0a0e660a2e83ddff16a5a3976af40d87273f3e394e5b8473`；`:app:testDebugUnitTest -Ptarget-platform=android-arm64` 与 JUnit XML 校验 SUCCESS。APK/ABI 工件 ID `14707522142`，Android unit-test 报告工件 ID `14707925503`。
  - Flutter Quality Gate：run `44903981699` 的 `Analyze and test` job `136845563472` SUCCESS；Dart/Flutter 静态分析、助手历史恢复测试、完整 Dart 测试套件、Android native unit tests、Find N2 arm64 Debug APK 构建均 SUCCESS。
- 以上为合并后 master 自身的 post-merge 证据；PR head 的成功结果没有替代这些主线检查。Branch validation 是 workflow 条件性 SKIPPED，不计 PASS，也不影响三项必需门禁。
- Find N2 外屏/内屏/半折叠、键盘、分屏，以及本地 E4B 多轮/Native 状态/历史恢复/完整 TRACE 继续标记 `UNKNOWN / LOCAL ONLY`，集中留到云端切片全部收尾后的最终本地验收；不阻止云端工作。

### 62.4 后续执行顺序

1. **已完成：** PR #375 在同一最终 HEAD `f01b801` 上取得 Fork license boundary、Flutter 全量回归和 Android arm64 APK / Manifest / ABI / unit tests 全部 SUCCESS，并已普通 merge 至 master（merge SHA `6114ff22`）。
2. **进行中：** 已触发 merge SHA 的 post-merge Flutter tests（run `44903981702`）与 Flutter Quality Gate（run `44903981699`）；两者在本节记录时尚未取得终态。Fork license boundary post-merge run `44903981710` 已 SUCCESS。必须等两个 post-merge workflows 终态后更新为最终状态。
3. 已完成全仓库情境入口目录静态复核，结果见 §62.5；按当前 master 的实际页面调用链、Resolver / Prompt Builder 与相应测试文件交叉核对，没有发现需新增另一套运行时架构或空壳入口的已证实缺口。
4. 已完成协议 §12 共通场景与 §8 数据生命周期的代码/测试覆盖复核，结果见 §62.6；同锚点会话复用、锚点隔离、消息 metadata、折叠窗口自动化及 AI/非 AI 数据清理均有现有实现与相应测试。真实 CI 终态仍以对应 HEAD 的 workflow 记录为准。
5. 云端代码、自动化、文档和 CI 全部收尾后，按仓库现有本地验收文件执行 Find N2 最终设备验收；这些文件是执行方案而非 PASS 报告：
   - `docs/find-n2-local-ai-acceptance-checklist.md`：GPU / CPU 后端切换、分别至少 20 轮文字推理、多媒体、Activity / force-stop 恢复、AI 数据清除和 TRACE；
   - `docs/find-n2-real-device-acceptance.md`：外屏、展开内屏、半折叠、系统窗口 Insets、键盘、弹窗、系统文件选择器及业务页面矩阵；
   - `docs/find-n2-ai-trace-acceptance-plan.md`：端到端 TRACE 证据要求；
   - `docs/local-ai-e4b.md`：模型导入、校验、运行时配置及已知 Native 行为边界。
   真机与本地 E4B 结果在执行前保持 `UNKNOWN / LOCAL ONLY`，不得预先标记 PASS。


### 62.5 全仓库情境入口目录复核（代码基线 `86dbac6c3714f593cffdb31400a25d74e581f8e7`）

本节以 master Git tree、页面实际调用链、Resolver / Prompt Builder 方法和测试目录交叉核对。仅有工具注册、Headless executor 或普通页面跳转不算已接入；必须能从真实页面结果/知识条目建立稳定引用，经本地解析校验后才允许构建 Prompt。

| 场景组 | 已核验主线入口与调用链 | 对应测试文件 |
|---|---|---|
| 整体工具结果 | 黄历、八字、紫微、易经、梅花、小六壬、五运六气、子午流注、节气、黄帝四季歌、称骨、受生债、玉匣灵兆、三山灵签、经方单位换算、小儿关煞、周公解梦 | `almanac_contextual_result_entry_test.dart`、`bazi_contextual_result_entry_test.dart`、`ziwei_contextual_result_entry_test.dart`、`yijing_contextual_result_entry_test.dart`、`meihua_contextual_result_entry_test.dart`、`xiaoliuren_contextual_result_entry_test.dart`、`yunqi_contextual_result_entry_test.dart`、`ziwuliuzhu_contextual_result_entry_test.dart`、`solar_term_contextual_result_entry_test.dart`、`huangdi_siji_contextual_result_entry_test.dart`、`chenggu_contextual_result_entry_test.dart`、`shousheng_debt_contextual_result_entry_test.dart`、`yuxiaji_omen_contextual_result_entry_test.dart`、`sanshan_lingqian_contextual_result_entry_test.dart`、`dosage_contextual_result_entry_test.dart`、`guansha_contextual_result_entry_test.dart`、`dream_contextual_result_entry_test.dart` |
| 字段 / 局部结果 | 八字字段、紫微本宫星曜、易经字段、梅花字段；五运六气三图字段由 PR #375 承接 | `bazi_contextual_result_entry_test.dart`、`ziwei_contextual_result_entry_test.dart`、`yijing_contextual_result_entry_test.dart`、`meihua_contextual_field_entry_test.dart`、PR #375 的 `yunqi_contextual_chart_field_entry_test.dart` |
| 知识条目 | 方剂、本草、内经条目、单条医案 | `formula_contextual_entry_test.dart`、`herb_contextual_entry_test.dart`、`neijing_contextual_entry_test.dart`、`medical_case_contextual_entry_test.dart` |
| 经典划词 | Markdown 单一引用段；需有明确 moduleId / anchorId / sourceId，且选区绑定当前 passage 文本版本和 selectedText | `markdown_doc_contextual_selection_test.dart` |

- 结果型页面可见入口通过对应的 `AiContextResolver.build*ContextRef` / `resolve*ToolResult`（或字段级 Resolver）及 `AiContextPromptBuilder` 构建上下文；当前 Tab / 宫位 / 字段等 UI 选择映射到受控路径，模型不选择或重算结果。
- 知识入口由本地条目身份建立上下文。解梦入口绑定用户确认的单条 `DreamEntry.id`；小儿关煞入口绑定一次明确的城市/生辰/规则执行，并对 Prompt 中可识别生辰信息脱敏。
- Markdown 划词仅在唯一 passage / 单一引用块范围可确认时启用；多块引用或身份不唯一时拒绝情境提问，不用全篇 `indexOf` 猜测来源。
- 不新增“我的命盘库”列表级重复入口；问诊历史/危急提示也不被包装成缺少独立来源与权限契约的工具结果。旧台账 §59.5 的排除决策继续有效。
- 本节是代码树/调用链/测试目录的静态复核记录，不把测试文件存在本身冒充 CI PASS；CI 终态仍必须按其准确 head SHA 核验。

### 62.6 共通会话、metadata、布局与数据清理审计
- **工具路由非情境页面：** 当前 `AssistantToolRouter` 注册的 `guji_library`、`knowledge_hub`、`medical_cases`、`diagnosis_history`、`critical_illness`、`saved_charts` 等 ID 并非缺少上下文的独立工具结果页：前几项属于知识/医案导航列表，用户进入具体方剂、本草、内经、医案条目后由详情页建立精确上下文；`diagnosis_history` 属于既有问诊历史；`critical_illness` 是安全门禁；`saved_charts` 打开既有八字/紫微结果，不应在列表级复制一份入口。它们不因出现在 router registry 中就新增空壳 ContextRef。
- **跨字段说明：** 既有整体结果入口向 Prompt Builder 提供经过 Resolver 校验的完整结构化结果，用户可在同一锚点会话中追问多个字段之间的关系；字段/图表入口则限定当前显式选中的一个字段路径。当前没有单独的“任意多选字段组”UI 或复合 fieldPath 协议，未为了扩张覆盖数量新建第二套选择/快照模型。

- **同锚点会话复用：** `AiContextRef.matchesSameAnchor` 比较完整规范化 metadata。情境助手初始化时仅在会话 transcript 中每条有效 user/assistant 消息均携带完整且相同的 contextRef 时复用；缺失、不同版本或不同 selectedText 均新建独立会话。
- **锚点隔离自动化：** `test/local_ai_interview_screen_test.dart` 已覆盖同锚点复用并把追问继续绑定原锚点、不同结果 snapshotId 新建会话、不恢复旧快照回答，以及同条经典段落更换 selectedText 后不复用旧选区会话。追问的 user / assistant 两条消息均断言保留原 contextRef。
- **消息 metadata：** `AssistantMessageMetadata` 使用版本化 JSON 保存 contextRef；`test/assistant_message_metadata_test.dart` 覆盖一般 contextRef、fieldPath/snapshotId 往返和旧格式兼容。正常成功对话 turn 将同一 activeContextRef 写入 user 与 assistant metadata；情境助手使用 `contextualExplanationOnly=true`，不会再把锚定内容送入工具意图分发。
- **token 预算：** Prompt Builder 对未接入对应模型 tokenizer 的场景明确标记 `UNKNOWN`，没有用中文字符数冒充 token 数；来源、版本和关键结构化字段随 Prompt 保留。
- **折叠窗口自动化：** `ContextualAiPanel` 以 720dp 为侧栏阈值；窄屏通过 `DraggableScrollableSheet`（initial 0.82、min 0.55、max 0.95），宽屏侧栏宽度限制在 340–520dp。`test/contextual_ai_panel_layout_test.dart` 覆盖 402dp / 775dp、浅深主题及 200% 字号；各页面测试分别覆盖对应入口的窗口场景。该模拟布局不能代替 Find N2 真机 TRACE。
- **AI 数据清理：** `LocalAiDataClearCoordinator` 在停止并 flush TRACE 后调用 Native runtime release；只有确认 runtime released 才清除 AI 附件；清除 TRACE 与数据库后恢复原 TRACE 开关状态。并发清理请求共用同一 in-flight Future，失败域逐项报告，Native 调用异常不谎称已保留模型。
- **数据库边界：** `clearAllAiConversationData` 在同一事务删除 assistant_messages、tcm_interview_tasks、assistant_conversations 与 legacy chat_history。对应 `test/local_ai_data_clear_coordinator_test.dart`、`test/local_ai_data_clear_database_boundary_test.dart` 覆盖执行顺序、Native 未释放不删除附件、失败与并发、事务回滚、数据库重开，以及书签、诊断历史、搜索历史和 user_settings 等非 AI 数据保留。
- **清理限制已向用户披露：** 旧版共享临时目录中不能可靠归属的文件、系统备份副本及外部导出副本不属于当前可证明清理范围；AI 与非 AI 数据共用 SQLite，备份副本可能仍保留。不能把“清理范围内 complete”解释为所有存储介质均不可恢复。
- **历史扫描范围：** 情境初始化最多检查最近 500 条会话。超过范围的旧会话可能不被复用，但系统会创建新会话并保留正确锚点，不会回退为跨快照复用；这是检索范围边界，不是来源隔离缺陷。

**审计结论：** 按当前 master 代码和自动化测试目录，协议 §12.3 的同锚点复用、锚点隔离、metadata 可追溯、token UNKNOWN、折叠窗口自动化，以及 §8 的 AI / 非 AI 数据清理边界均有实现与测试覆盖。本轮没有证据支持新增第二套会话协调器、数据库表或重复页面入口。PR #375 的专项三图 Widget 测试及最终 HEAD CI 仍是当前云端剩余门禁；Find N2 实机折叠/键盘行为与本地 E4B 多轮、Native 状态和 TRACE 保持 `UNKNOWN / LOCAL ONLY`。


---

## 63. 2026-11-22 PR #391 合并验收与经典阅读双向来源审计

### 63.1 PR #391 最终 HEAD 与合并后主线证据

- PR #391「feat(ai): complete contextual reading deep-link parity」已于 2026-11-22 06:10:03Z 普通 merge，最终 PR head b16cb9964b89d68547c026b59a17ee5b5467d516，merge commit / 当前 master 基线 d0363e8881aae2104d46db471a3263180ed75137。未 squash；合并后 master 父提交为原基线 85e7b187686665f0b40317a7c4d56f66043f3296。
- PR 最终 HEAD 同 SHA 必需门禁：
  - Fork license boundary run 44991665039：SUCCESS。
  - Flutter tests run 44991665034：SUCCESS；Flutter regression job 137113872786，完整日志 1879 tests passed, 15 skipped。
  - Android arm64 CI verification APK + unit tests job 137115572101：SUCCESS。APK 构建、合并 Manifest、arm64 ABI 检查、SHA-256、Android Native/Gradle 单测、JUnit XML 校验和工件上传全部 SUCCESS；APK 仅包含 arm64-v8a，大小 132,542,817 bytes。证据工件：APK/ABI 14742022668，Android unit-test reports 14741609171，Flutter diagnostics 14741937645，Android diagnostics 14741962966。
  - Branch validation 因 workflow 条件 SKIPPED，不计 PASS；不影响以上必需门禁。
- 合并后 master 的独立 post-merge workflows 均在 merge SHA d0363e8881aae2104d46db471a3263180ed75137 取得终态 SUCCESS：
  - Flutter tests run 44992510922：SUCCESS，包含 Flutter regression 与 Android arm64 job。
  - Fork license boundary run 44992510868：SUCCESS。
  - Flutter Quality Gate run 44992510891：Analyze and test job SUCCESS。
- PR #391 的核心交付包括经典搜索结果进入内经/伤寒/金匮/针灸/本草讲稿阅读、易经与命卦讲义段落入口、方剂/本草/穴位/医案来源阅读入口、古籍原始 TXT 行号映射、助手来源精确反查，以及对应专项测试。最终 CI 的 1879 passed / 15 skipped 不等于设备验收。

### 63.2 全仓库情境入口与来源锚点复核

本轮以合并后的 master tree d0363e8881aae2104d46db471a3263180ed75137 为基线，交叉核对页面调用、ContextRef 构建、Resolver、Prompt Builder、助手引用点击路由和测试文件；不以 router 注册或测试文件存在单独判定覆盖。

| 入口组 | 核验结果 | 证据 / 边界 |
|---|---|---|
| 确定性工具整体结果 | 已覆盖 | 黄历、八字、紫微、易经、梅花、小六壬、五运六气、子午流注、节气、黄帝四季歌、称骨、受生债、玉匣灵兆、三山灵签、经方单位换算、小儿关煞、周公解梦；对应各自的 Contextual Result Entry 测试 |
| 字段/局部结果 | 已覆盖 | 八字、紫微、易经、梅花、五运六气图表；字段路径由用户当前 UI 选择映射，模型不选择、不重算 |
| 方剂/本草/穴位/医案 | 已覆盖 | 方剂、本草、穴位详情使用稳定条目 ID、数据版本/摘要和精确来源；单条医案按序号回链 |
| 内经/伤寒/金匮/针灸/本草讲稿 | 已覆盖正向段落入口 | 经典索引 source key 映射 reader module ID；canonical anchor 由统一 helper 生成；助手回链按完整 asset 精确反查，不按标题或关键词兜底 |
| 易经/命卦讲义 | 正向入口 PASS；助手引用回链发现缺口，已另开修复 PR | reader module ID 分别为 yijing-reading / minggua-reading，与经典索引 source key 不同；PR #391 已补 canonical asset anchor，但助手导航 chip 的可导航 ID 白名单和反向 manifest resolver 未同步，不能标为完整双向覆盖 |
| 古籍原文 | 已覆盖且独立行映射 | guji 不映射为普通 Markdown 讲稿；必须使用 GujiSourceAnchorResolver 的原始 TXT 行号映射。缺失/无效映射不启用 SelectionArea / 段落问 AI |
| 针灸处方/透穴/耳穴多 Tab | 未启用独立情境入口 | 助手可精确回到针灸来源条目，但该多 Tab 页面混合临床经验记录与标准资料，尚无独立来源等级、适用边界和安全 Prompt 契约；不将普通讲稿入口直接套用到此页 |
| 知识导航列表、问诊历史、危急提示、已保存命盘列表 | 明确不新增重复入口 | 进入具体条目/结果页后使用既有来源；安全门禁和历史流程不是独立知识条目 |

- 经典索引的 source key 与 reader module ID 采用显式映射：neijing → neijing-reading、zhenjiu → zhenjiu-reading、bencao → bencao-reading；伤寒/金匮保持对应 key。易经/命卦讲义来自独立讲义 manifest，不属于压缩古籍检索索引。
- 资产反查 ClassicSearchService.findBySourceId 按稳定 source + 完整 asset key 匹配；未知 ID 返回 null，标题变更不影响 identity。古籍使用 bookId + chapterIndex 与逐行映射，打印版页码仍为 MISSING/PARTIAL，不虚构书目页码。
- 已核验测试目录包括 classic_search_backlink_test.dart、classic_paragraph_contextual_entry_test.dart、guji_contextual_paragraph_entry_test.dart、neijing_entries_screen_test.dart、search_tab_classic_test.dart、minggua_screen_test.dart、yijing_detail_screen_test.dart、acupoint_contextual_entry_test.dart、formula_contextual_entry_test.dart、herb_contextual_entry_test.dart、medical_case_contextual_entry_test.dart 及既有工具/字段专项测试。
- PR #391 合并后又发现易经/命卦 reader module ID 没有进入助手引用 chip 白名单，且没有通过讲义 manifest 做精确反向解析。已从新 master 建立独立修复分支 fix/classic-reader-citation-backlinks-20261122，实现与测试完成后必须重新跑该分支最新 HEAD CI；不得将 PR #391 的成功结果转移给该修复分支。
- 上述缺口已由 PR #393（https://github.com/just2512/nihaixia-app/pull/393）修复：精确匹配 kYiJingLectures / kMingGuaEntries manifest asset；未知路径、标题冒充、段落尾缀均拒绝。最终候选 HEAD d2eb870bc5fa29227fb3a9e0b8e2ece7a8b54383 的 Flutter regression 1880 passed / 15 skipped，Fork license boundary SUCCESS，Android arm64 APK / Manifest / ABI / Native unit tests / JUnit XML SUCCESS（Flutter workflow run 45004729631，Android job 137155273102；APK 132,543,921 bytes，arm64-v8a only）。Branch validation 条件性 SKIPPED，不计 PASS。
- 当前没有证据支持增加第二套会话协调器、数据库或搜索架构。已覆盖入口继续复用 MarkdownDocScreen → AiContextRef → PromptBuilder → ContextualAiSheet。

### 63.3 云端收尾状态与 Find N2 最终本地验收（由 §65 更新）

- PR #391 与后续来源回链修复 PR #393 均已合并；PR #391 验收及其合并后主线证据见 §63.1，PR #393 与最新 master 复核见 §64。
- 易经/命卦助手引用回链缺口已由 PR #393 修复并在最新 master 复核。当前唯一明确未启用的入口边界是针灸多 Tab：缺少专用来源等级、适用范围和安全 Prompt 契约。此项是有意不启用，不是已接入缺陷。
- Find N2 外屏/内屏/半折叠、分屏、键盘 Insets、系统文件选择器、弹窗滚动恢复，以及本地 E4B GPU/CPU 多轮、Native 生命周期、第二轮/第三轮响应、Activity/force-stop 恢复、AI 数据清理与完整 TRACE：UNKNOWN / LOCAL ONLY。这些项目不是云端 CI 的 BLOCKED 条件。
- 设备验收必须使用最终安装包 SHA 和模型版本记录；不得把 CI arm64 Debug APK 当作用户签名发布包，也不得把模拟器布局通过写成 Find N2 真机 PASS。
- 云端代码、自动化、规范和 CI 的本轮收尾证据见 §64。后续只保留 Find N2 与 E4B 本地验收及明确未启用的针灸多 Tab 专项契约，不将设备验收作为云端合并阻塞。

---

## 64. 2026-11-22 PR #393 合并后全仓库复核与云端收尾基线（历史快照；由 §65 更新）

> 状态说明：本节记录 PR #393 合并后、PR #392 合并前的历史主线。PR #392 已启用针灸页面首个「穴位处方」Tab 的单条处方情境入口；本节中针灸处方多 Tab 整体 `NOT_ENABLED` 的表述仅作为当时状态保留，不再代表首个 Tab 的当前状态。最新入口矩阵与 CI 以 §65 为准。

### 64.1 最新主线与独立 CI 证据

- 最新复核基线：b966f0538483aecce28fb5a71ea2bdcfc2991dee。该提交是 PR #393 merge commit；PR #393 head ec07ec6792fc8563a020397d871cb198682073a8，于 2026-11-22 09:13:51Z 合并；PR #391 merge commit d0363e8881aae2104d46db471a3263180ed75137 是其第一父提交。
- PR #393 只修改执行台账、情境问 AI 规范、助手来源 chip 路由、ClassicSearchService 和 classic_search_backlink_test.dart。修复易经/命卦 reader module ID 的助手引用白名单，并通过讲义 manifest 做精确反向解析。
- 最新 master 的必需检查均绑定 SHA b966f0538483aecce28fb5a71ea2bdcfc2991dee：
  - Flutter regression run 45006517920，job 137159223500：SUCCESS；完整回归 1880 tests passed, 15 skipped。
  - Fork license inventory/boundary run 45006517922，job 137159223439：SUCCESS。
  - Android arm64 CI verification APK + unit tests：run 45006517920，job 137161156731：SUCCESS；APK ABI、合并 Manifest、Native/Gradle 单测及 JUnit XML 校验通过。
  - Flutter Quality Gate run 45006517960，Analyze and test job 137159223586：SUCCESS。
  - Branch validation job 137159224663 为条件性 SKIPPED，不计 PASS；不影响上述必需门禁。
- PR #391 和 PR #393 的 PR-head 结果不替代当前 master 检查；本节结果是最新 master SHA 自身的独立证据。

### 64.2 全仓库情境入口覆盖复核

复核范围为最新 master Git tree、页面实际入口、ContextRef 构建、Resolver、Prompt Builder、助手引用点击路由及对应测试。结果如下：

| 入口类别 | 当前结论 | 约束与证据 |
|---|---|---|
| 确定性工具整体结果 | PASS（云端代码/自动化） | 黄历、八字、紫微、易经、梅花、小六壬、五运六气、子午流注、节气、黄帝四季歌、称骨、受生债、玉匣灵兆、三山灵签、经方度量衡、小儿关煞、周公解梦使用各自稳定快照与 Resolver |
| 字段/局部结果 | PASS（云端代码/自动化） | 八字、紫微、易经、梅花、五运六气图表按当前 UI 固定字段路径建立引用；模型不选择字段、不重算结果 |
| 方剂/本草/穴位/医案知识条目 | PASS（云端代码/自动化） | 稳定条目 ID、来源/版本/摘要和本地 Resolver 回链；单条医案按记录身份解析 |
| 内经/伤寒/金匮/针灸/本草讲稿 | PASS（双向映射） | source key 与 reader module ID 显式映射；canonical anchor 由共享 helper 生成；助手来源按完整 asset 精确反查 |
| 易经/命卦讲义 | PASS（双向映射） | PR #393 将 yijing-reading、minggua-reading 纳入助手来源导航，并只按 kYiJingLectures / kMingGuaEntries manifest 的完整 asset 精确反查；不按标题、关键词、文件名片段兜底 |
| 古籍原文 | PASS（独立行映射） | bookId + chapterIndex 与独立原始 TXT 行号映射；不把古籍误当普通 Markdown asset；无映射时不开放段落入口 |
| 针灸处方/透穴/耳穴多 Tab | NOT_ENABLED（有意保留） | 可导航到针灸来源条目，但该多 Tab 页面没有独立来源等级、适用边界及安全 Prompt 契约；不将普通讲稿 Prompt 套用于临床经验/标准资料混合内容 |
| 导航列表、问诊历史、危急提示、已保存命盘列表 | NO_DUPLICATE_ENTRY | 这些是导航/状态/安全流程，不是新的独立知识来源；进入具体条目或结果后使用既有入口 |

- PR #393 的专项测试 test/classic_search_backlink_test.dart 覆盖易经/命卦 manifest 精确反查、未知 asset、标题冒充、段落尾缀拒绝，以及 reader module 与 source key 不同的契约；助手来源 chip 路由与 Resolver 共用受控 ID 白名单。
- 经典阅读正向入口、助手回链、古籍独立行映射和负向来源拒绝共同满足规范 §12.4。未知、歧义、来源缺失或 asset 不在 manifest 中，均不得跳转。
- 没有证据支持再建第二套会话协调器、搜索引擎、消息表或模型调用链。继续复用 MarkdownDocScreen → AiContextRef → PromptBuilder → ContextualAiSheet。

### 64.3 剩余云端边界与本地交付

- 云端代码、规范、来源回链自动化、Flutter 全量回归、Android arm64/Native 单测、Fork 许可门禁和合并后 master CI：PASS（以本节 SHA 与 run 记录为准）。
- 针灸多 Tab 的独立情境入口保持 NOT_ENABLED；如后续立项，必须先定义来源等级、资料类型、适用边界、Prompt 隔离和负向测试，不属于本轮云端收尾缺陷。
- Find N2 真机与 E4B 本地验收仍为 UNKNOWN / LOCAL ONLY：外屏/内屏/半折叠、分屏、键盘 Insets、系统文件选择器、弹窗滚动恢复；GPU/CPU 后端、多轮至少 20 轮、第二/第三轮响应、Native 状态、Activity/force-stop 恢复、AI 数据清除和端到端 TRACE。不得用云端模拟布局或 CI Debug APK 替代真机证据。
- 本地验收清单：docs/find-n2-real-device-acceptance.md、docs/find-n2-local-ai-acceptance-checklist.md、docs/find-n2-ai-trace-acceptance-plan.md、docs/local-ai-e4b.md。设备验收安排在云端收尾之后，不阻止其他云端工作。
- docs/find-n2-ai-trace-acceptance-plan.md 的代码复核基线已同步为本节最新 master SHA；TRACE 事件契约与本地步骤保留，明确当前 CI 不代表 Find N2 端到端 TRACE 已完成。

### 64.4 最终状态

- PR #391：MERGED。
- PR #393：MERGED。
- 最新 master b966f0538483aecce28fb5a71ea2bdcfc2991dee：Flutter / Android arm64 + Native unit tests / Fork license boundary / Flutter Quality Gate 均 SUCCESS；条件性 Branch validation SKIPPED。
- 全仓库情境入口审计：除明确 NOT_ENABLED 的针灸多 Tab 外，已接入入口与双向来源回链均有代码/测试覆盖；未发现需继续实施的云端情境入口缺口。
- 本轮云端交付收尾：PASS。最终设备与本地模型验收：UNKNOWN / LOCAL ONLY。


## 65. 2026-11-22 PR #392 针灸处方入口合并后全仓库复核与云端收尾

### 65.1 最新应用代码、PR 合并与自动验收

- 本轮最新应用代码基线：`39da7c0522a47cd227a617167badcf116d0152b3`。PR #392 从 master 基线 `e355745515decbe6a8538aa34160990533d4ac9c` 重建为单提交分支，最终 PR head 为 `6f5ef1a3de68696627db52ad342b6628d169c332`，于 2026-11-22 10:42Z 以 Squash merge 合并；merge commit 即当前应用代码基线 `39da7c0522a47cd227a617167badcf116d0152b3`。应用版本未变，仍为 `1.11.30+8039`。
- 本次功能切片只修改五个文件：本规范、针灸处方页面、情境 Prompt Builder、Context Resolver 和 `test/assistant_acupuncture_source_navigation_test.dart`。旧功能分支曾落后于主线；合并前已用 master 当前基线重新构建，仅保留这五个文件的真实功能差异，没有把旧分支的过期提交带入主线。
- PR 最终 HEAD 的独立门禁：
  - Flutter regression：run `45012815405` / job `137178645314`：SUCCESS；全量 Flutter 回归完成。
  - Fork license boundary：run `45012815382`：SUCCESS。
  - Android arm64 CI verification：run `45012815405` / job `137180530187`：SUCCESS；Debug APK 构建、合并 Manifest 校验、APK ABI 与 SHA-256 校验、Native/Gradle unit tests、JUnit XML 校验及证据工件上传均成功；APK 仅包含 `arm64-v8a`。
  - 条件性 Branch validation：SKIPPED（该 Job 只在符合条件的 `work/**` push 触发）；不计 PASS，也不是本 PR 的必需门禁。
- 合并后 master 独立 CI（全部绑定 master SHA `39da7c0522a47cd227a617167badcf116d0152b3`）最终结果：
  - Flutter tests run `45013726358`：SUCCESS；Flutter regression job `137181432283` SUCCESS。
  - Android arm64 CI verification APK + unit tests：同一 run 的 job `137182973973`：SUCCESS（20/20 steps）；APK 构建、Manifest、ABI / SHA-256、Native/Gradle unit tests 和 JUnit XML 均通过。
  - Flutter Quality Gate run `45013726391` / job `137181432309`：SUCCESS（19/19 steps；Dart test、Native unit tests 与 arm64 Debug APK 构建均通过）。
  - Fork license boundary run `45013726437` / job `137181432506`：SUCCESS（7/7 steps）。
  - 条件性 Branch validation：SKIPPED，不计 PASS；不影响以上必需门禁。
- 合并后 master 的 Branch validation 为条件性 SKIPPED，不计为通过项。CI arm64 Debug APK 是 ABI / 构建验证工件，绝不是 Find N2 保留数据升级用 Release APK。

### 65.2 全仓库情境入口覆盖与重复入口审计

按当前 master Git tree、页面真实调用点、ContextRef 构建、Resolver、Prompt Builder、助手引用回链及测试交叉复核：

| 入口类别 | 当前结论 | 复核边界 |
|---|---|---|
| 确定性工具整体结果 | PASS（云端代码/自动化） | 黄历、八字、紫微、易经、梅花、小六壬、五运六气、子午流注、节气、黄帝四季歌、称骨、受生债、玉匣灵兆、三山灵签、经方度量衡、小儿关煞、周公解梦，均使用各自真实结果快照和 Resolver |
| 字段/局部结果 | PASS（云端代码/自动化） | 八字、紫微、易经、梅花、五运六气图表按 UI 显式选中的固定字段路径建引用；模型不选择字段、不重新计算结果 |
| 方剂/本草/医案/内经知识条目 | PASS（云端代码/自动化） | 通过稳定条目身份、来源/版本/快照与本地 Resolver 回链；单条医案使用记录身份，不按标题猜测 |
| 经典阅读及助手来源双向回链 | PASS（云端代码/自动化） | source key 与 reader module ID 走显式白名单映射；asset-backed 阅读按完整 manifest asset 反查，古籍按独立行映射；未知、歧义和伪造 asset 拒绝跳转 |
| 针灸「穴位处方」Tab 单条记录 | PASS（云端代码/自动化） | PR #392 新增唯一条目 CTA、category/entry 复合锚点、结构化快照校验、学习模式解释 Prompt 和来源/安全负向约束 |
| 针灸「透针透穴」「穴位讲解」「耳穴」Tab | NOT_ENABLED（本切片范围外） | 没有复用处方 Resolver 或套用本条目的 Prompt；如需启用，必须先分别定义数据来源合同和安全边界 |
| 导航列表、问诊历史、危急提示、已保存命盘列表 | NO_DUPLICATE_ENTRY | 属于导航/历史/安全流程，不是需要重复建立来源锚点的独立结果；进入具体条目/结果后使用既有入口 |

- 本地针灸数据共有多个分类，数字 `entryId` 可跨分类重复；本轮复核以 `(categoryId, entryId)` 作为唯一身份。页面先按完整条目签名反查分类：只有能唯一确定分类的卡片显示 CTA；重复或歧义记录不显示入口，不按症状名、穴位名或列表序号回退猜测。
- 当前 CTA 位于 `AcupunctureScreen._buildEntryCard`，即首个「穴位处方」Tab。其它 Tab 使用独立 builder，不出现该 CTA。此为页面真实调用路径复核；测试覆盖正向入口与 402dp / 775dp 两种窗口尺寸，未把其它 Tab 的缺席伪称为专项负向 Widget 测试。
- 无证据支持新增第二套情境会话协调器、消息表、搜索引擎或模型调用链；继续使用既有 `AiContextRef → Resolver → PromptBuilder → ContextualAiSheet`。

### 65.3 针灸单条入口的来源锚点、快照和安全边界

- 入口只在「针灸 → 穴位处方」Tab 的单条 `AcupointEntry` 展开卡片出现，用户显式点击「问 AI 解读当前处方条目」后进入现有学习助手；不在目录列表、透针/耳穴 Tab 或未选中条目上生成入口。
- 规范身份为 `kind=knowledgeEntry`、`moduleId=acupuncture-prescriptions`、`anchorId=acupuncture-prescriptions:{categoryId}:{entryId}`、`sourceId=acupuncture:{categoryId}:{entryId}`。Resolver 核验分类唯一性、分类内条目唯一性、canonical anchor、sourceId、标题、资料版本和完整结构化快照摘要；不一致返回 MISSING / UNKNOWN / STALE 并停止发送。
- `snapshotId` 由完整条目快照计算，快照包括分类 ID/名称、条目 ID、原始字段及原始 `source` 标记。当前资料规则版本绑定 `assets/data/acupuncture.json@ccf4419e37e2f67af58d71a86592b295bd88d5b`；资料变更时旧快照不可被静默替换。
- Prompt 只包含当前一条记录，并将原始来源值原样保留。比如 `nihaisha+bbxx` 代表 App 数据中的混合来源标签，不是独立文献考证、纸本页码或临床证据认证；无实际字段支持时标记 UNKNOWN / MISSING，不补造出处。
- Assistant mode 为 learning，且 `contextualExplanationOnly=true`；不产生第二套路由，不触发工具执行或重新计算。AI 只解释当前条目已有字段，不可推断用户个人诊断、病因、体质、风险或预后，也不可给出个人治疗、配穴、针刺深度/角度/方向/手法/频次或自行施治步骤。
- 自动化：`test/assistant_acupuncture_source_navigation_test.dart` 覆盖精确条目解析、来源和 Prompt 契约、跨分类相同数字 ID 的不同锚点/摘要、跨分类快照拒绝、非 canonical 前导零锚点拒绝、缺失条目/分类负向路径，以及 402dp / 775dp 页面入口打开学习助手的 Widget 路径。

### 65.4 Find N2 / E4B 最终本地交接

以下文件已按本轮应用代码基线补入 AI-CTX-ACU-01 设备步骤；它们是执行方案，不是测试报告：

- `docs/find-n2-real-device-acceptance.md`：外屏、内屏 flat、半折叠、键盘/Insets、来源面板、针灸处方单条入口和原位覆盖升级矩阵。升级仍要求本地原签名 keystore、Release APK、applicationId/versionCode/证书核对；禁止卸载旧版、清除数据或使用 Debug APK 覆盖旧版。
- `docs/find-n2-local-ai-acceptance-checklist.md`：保留 GPU / CPU 各至少 20 轮、多媒体、Activity/进程恢复、AI 数据清除和 TRACE；新增针灸条目来源锚点、会话隔离、实际 backend 和安全边界验收。
- `docs/find-n2-ai-trace-acceptance-plan.md`：基线更新至本轮代码 SHA，新增针灸 ContextRef 与跨轮 TRACE 关联核验。
- `docs/local-ai-e4b.md`：继续作为 E4B 模型导入、运行时配置及已知 Native 行为的补充说明。

Find N2 实机与 E4B 本地状态仍为 `MISSING / UNKNOWN / LOCAL ONLY`：外屏/内屏/半折叠、分屏、键盘 Insets、原位覆盖升级、GPU/CPU 后端实际切换、多轮推理、多媒体、第二/第三轮响应、Native 生命周期、Activity/force-stop 恢复、AI 数据清理及端到端 TRACE 均须按本地清单实测。云端 CI、模拟器或静态代码不得替代设备结果；这些设备项不阻塞本轮云端工作收尾。

### 65.5 当前阶段结论与后续门槛

- PR #392：MERGED；应用代码合并 SHA `39da7c0522a47cd227a617167badcf116d0152b3`。
- PR-head 的 Flutter regression、Fork license boundary、Android arm64 APK / Manifest / ABI / Native unit tests / JUnit XML：全部 SUCCESS。
- 合并后 master 的 Flutter tests、Android arm64 / Native / JUnit、Flutter Quality Gate 与 Fork license boundary 均 SUCCESS，且全部绑定应用代码 SHA `39da7c0522a47cd227a617167badcf116d0152b3`；条件性 Branch validation SKIPPED，不计 PASS。
- 全仓库已接入情境入口未发现新的云端缺口；针灸入口当前只覆盖「穴位处方」单条记录。其它针灸 Tab 按规范保持 NOT_ENABLED，而非扩大为临床混合来源 Prompt。
- 本轮云端代码、PR-head 自动验收和合并后 master 独立 CI 均 PASS；Find N2 / E4B 本地验收继续 UNKNOWN / LOCAL ONLY。

---

## 66. 2026-11-22 最终全仓库复核、规范索引同步与云端关闭

### 66.1 当前主线与文档基线

- 当前应用代码基线仍为 `39da7c0522a47cd227a617167badcf116d0152b3`，即 PR #392 的 squash merge SHA；应用版本仍为 `1.11.30+8039`。
- PR #395 已合并至 master，merge SHA `b0743662f13d7156a146501a357530e976547e6c`。对 `39da7c0...b074366` 的比较为 ahead 1 / behind 0，仅变更四份文档：本台账、Find N2 真机清单、Find N2 本地 AI 清单、E4B TRACE 计划；没有改变应用源码、测试或应用版本。
- PR #395 之后重新检查规范文件，确认 `docs/contextual-ask-ai-spec.md §12.4.1` 当前已指向 §65；本轮将索引升级为指向本节 §66，§65 保留 PR #392 针灸处方入口的详细合并和自动验收记录。该调整只更新证据导航，不改变 §12.4 的强制来源映射要求。
- PR #395 已更新的四份文件继续作为最终本地交接依据；清单存在不等于设备已通过。

### 66.2 全仓库情境入口覆盖复核

复核基线为应用代码 SHA `39da7c0522a47cd227a617167badcf116d0152b3`。PR #395 之后没有应用代码变化；本次按已合入 PR 的实际文件范围、页面调用入口、Resolver / Prompt Builder 和相应回归测试重新核对 §65 矩阵，结论如下：

| 覆盖类别 | 当前结论 | 复核要点 |
|---|---|---|
| 确定性工具整体结果 | PASS（云端代码/自动化） | 已接入结果按 App 实际成功执行生成不可变快照；Resolver 校验输入、结果、规则版本、source ID 与摘要；AI 只解释，不重算或覆盖结果 |
| 字段 / 图表局部结果 | PASS（云端代码/自动化） | 八字、紫微、易经、梅花及五运六气图表使用用户当前显式选择映射到白名单 fieldPath；模型不能自行选字段 |
| 方剂 / 本草 / 医案 / 内经知识条目 | PASS（云端代码/自动化） | 使用稳定本地条目身份、来源/版本和 Resolver；医案内部 seq 不冒充原始病例编号或页码 |
| 经典讲稿与古籍段落 | PASS（云端代码/自动化） | 内经、本草、伤寒、金匮、针灸、易经/命卦讲义按显式 module/source 映射和完整 asset manifest 回链；古籍使用独立 book/chapter/原始行映射 |
| 针灸「穴位处方」单条记录 | PASS（云端代码/自动化） | 仅首个处方 Tab 的单条记录入口；`(categoryId, entryId)` 复合身份、结构化快照摘要、资产版本和原始 source 字段均由 Resolver 校验 |
| 针灸「透针透穴」「穴位讲解」「耳穴」 | NOT_ENABLED（有意保留） | 数据结构/来源口径不同；没有独立来源合同与安全 Prompt 前不开放，不视为遗漏或已通过 |
| 导航列表、问诊历史、危急提示、已保存命盘列表 | NO_DUPLICATE_ENTRY | 这些是导航、历史或安全流程；进入具体知识条目/成功结果后使用唯一既有入口，不新增列表级重复入口 |

- **入口去重：** 所有已接入情境入口复用 `AiContextRef → AiContextResolver → AiContextPromptBuilder → ContextualAiSheet` 和既有会话持久化；没有第二套聊天页面、会话表、模型执行链或工具路由。列表页与历史/安全流程不重复建立内容锚点。
- **来源锚点：** 工具结果锚定成功执行快照及 `snapshotId / ruleVersion / sourceId`；知识条目锚定本地稳定 ID 和数据版本；经典阅读正向入口与助手回链共用显式白名单；asset-backed reader 只接受 manifest 完整路径；古籍只接受独立原始行映射；穴位处方使用分类与条目联合身份。来源缺失、歧义、过期、篡改或不匹配时保持 `MISSING / UNKNOWN / STALE` 并停止构建 Prompt / 跳转。
- **PR 集成核对：** 情境阅读及来源回链相关 PR #383、#384、#385、#386、#388、#389、#390、#391、#392、#393 均为已合并；PR #387 为被后续独立修复 PR #388 取代的关闭分支，不作为单独合入功能或 CI 证据。PR #394、#395 为文档收尾，不改变应用代码。
- 本轮没有发现一个已定义且应启用、却遗漏于当前主线的情境入口；未发现需要再添加同一来源的列表级重复入口；未发现来源锚点需要标题/关键词模糊兜底的情形。三个未启用针灸 Tab 是明确范围边界，不得为了覆盖数量而复制处方 Resolver。

### 66.3 主线 CI 证据与状态清理

所有应用 CI 证据绑定应用代码 SHA `39da7c0522a47cd227a617167badcf116d0152b3`，不把 docs-only SHA 冒充为重新运行过的应用代码：

- Flutter regression：run `45013726358`，job `137181432283`，SUCCESS。
- Android arm64 CI verification APK + unit tests：run `45013726358`，job `137182973973`，SUCCESS；包含 arm64 构建、合并 Manifest、ABI / SHA-256、Android Native / Gradle 单测及 JUnit XML 校验。
- Flutter Quality Gate：run `45013726391`，job `137181432309`，SUCCESS。
- Fork license inventory / boundary：run `45013726437`，job `137181432506`，SUCCESS。
- Branch validation：job `137181433666` 为 workflow 条件性 SKIPPED，不计 PASS，也不影响以上必需门禁。
- PR #392 最终 head 的独立验收见 §65.1；PR-head PASS 不替代以上 master post-merge 证据。§65 所列主线结果已通过本轮 GitHub job 详情再次确认。
- 顶层工作流 A 的状态已由 `IN_PROGRESS` 校准为 `PARTIAL`：云端代码、自动化和 CI 已关闭，剩余只有本地 GPU/CPU 多轮、Native 生命周期、进程恢复和完整 TRACE。B/C/D/E/F/G 保持各自全局 AI 改造范围的原状态；不为关闭情境 AI 云端工作而误报为 PASS。

### 66.4 Find N2 与 E4B 最终本地交接

云端情境 AI 范围当前没有待做的代码/测试/文档/CI 切片。以下现场项目统一保留 `UNKNOWN / LOCAL ONLY`，由本地设备实测，不阻塞云端关闭：

- `docs/find-n2-real-device-acceptance.md`：Find N2 外屏、内屏、半折叠、键盘/Insets、弹层滚动恢复、来源回链、针灸处方单条入口，以及沿用原签名证书的保留数据覆盖升级。
- `docs/find-n2-local-ai-acceptance-checklist.md`：E4B GPU / CPU 实际 backend 分别至少 20 轮、多媒体、第二/第三轮响应、Activity/force-stop 恢复、Native 状态、AI 数据清理。
- `docs/find-n2-ai-trace-acceptance-plan.md`：端到端 trace_id 贯穿安全、路由、上下文、模型、Native backend、结果、持久化和清理的证据。
- `docs/local-ai-e4b.md`：模型导入、运行时配置及已知 Native 行为边界。

真机/本地安装必须使用原签名 keystore 构建的 Release APK，并核对 applicationId、versionCode、签名证书和 APK SHA-256；不得使用 CI Debug APK 覆盖旧版，不得卸载旧版或清除数据来绕过签名/升级问题。设备执行前的所有结果维持 `MISSING / UNKNOWN`，不得记录为 PASS。

### 66.5 最终关闭判断

- 情境问 AI：当前已定义且应启用的云端入口、来源双向映射、自动化、文档索引和主线 CI：PASS。
- Find N2 / E4B 真机与本地验收：UNKNOWN / LOCAL ONLY；这是明确后置交付，不是云端阻塞。
- 全局 AI 改造台账 B/C/D/E/F/G 的剩余项按 §3 原范围继续独立管理；本节只关闭情境问 AI 这一交付范围，不把其他工作流状态混并或虚报完成。



---

## 67. 2026-11-22 最新主线复核：来源回链严格匹配、台账状态清理与云端收尾续接

### 67.1 基线与证据边界

- 本节复核时 master HEAD：`d61ada63ea46a0c5d7d33dc732531041dbdc3dcc`（2026-11-22 13:35:23Z）。该提交只涉及 Android 本地 TRACE Debug 签名构建，不改变情境入口、ContextRef、Resolver、Prompt Builder 或经典来源回链。
- 本轮情境来源回链最新应用代码变更：`26d924b894b3301a8f46b2db120407cc344e41af`，父提交 `f21ae5efbb54c4aee5fc9a9c3d9746f4e3e76b79`。只修改 `lib/services/classic_search_service.dart` 与 `test/classic_search_backlink_test.dart`。
- 该来源回链提交对应 CI：
  - Flutter regression run `45024833552`：SUCCESS；job `137215478267`。
  - Android arm64 CI verification APK + unit tests：同一 run，job `137217373016`：SUCCESS。
  - Flutter Quality Gate run `45024833501`：SUCCESS；job `137215478301`。
  - Fork license boundary run `45024833507`：SUCCESS。
  - 条件性 Branch validation job `137215479426`：SKIPPED，不计 PASS。
- 当前 master 最新提交的 CI 仍在执行：Flutter regression run `45028286401`、Flutter Quality Gate run `45028286420` 为 IN_PROGRESS；Fork license boundary run `45028286456` 为 SUCCESS。以上运行均绑定 master SHA `d61ada63ea46a0c5d7d33dc732531041dbdc3dcc`。因此本节不提前宣称最新 master 全部 CI 已 PASS；待其终态后补记。
- 当前没有未合并的情境问 AI 专项 PR。PR #398 是独立版本线工作，不属于本轮情境 AI 集成范围，不将其状态混入本节。

### 67.2 全仓库情境入口覆盖复核

以当前 master Git tree、既有 §65/§66 的页面入口矩阵和 Resolver/Prompt Builder 证据为基础，重新核对当前树中的情境入口及专项测试。当前仓库可识别的专项测试覆盖包括：

- 经典阅读与来源回链：`classic_paragraph_contextual_entry_test.dart`、`guji_contextual_paragraph_entry_test.dart`、`shanghan_jingui_paragraph_context_test.dart`、`zhenjiu_lecture_paragraph_context_test.dart`、`neijing_contextual_entry_test.dart`、`yijing_contextual_result_entry_test.dart`、`classic_search_backlink_test.dart`。
- 知识条目：方剂、本草、医案、针灸处方分别有独立入口/来源测试；针灸仅「穴位处方」单条记录已启用，透针透穴、穴位讲解、耳穴仍按既定来源与安全边界保持 NOT_ENABLED。
- 确定性工具整体结果及字段：黄历、八字、紫微、易经、梅花、小六壬、五运六气、子午流注、节气、黄帝四季歌、称骨、受生债、玉匣灵兆、三山灵签、经方度量衡、小儿关煞、周公解梦等入口继续由各自结果快照/Resolver 承载；图表/局部字段由页面显式 fieldPath 白名单承载。
- 去重：导航列表、历史列表、危急提示和已保存命盘列表仍属于导航/状态/安全流程，不增加第二个同源入口；所有已启用入口继续复用 `AiContextRef → AiContextResolver → AiContextPromptBuilder → ContextualAiSheet` 和现有会话链路。
- 来源锚点：经典讲稿采用显式 source/module 映射和完整 asset manifest；易经/命卦讲义按完整 manifest asset 精确反查；古籍原文按独立 book/chapter/原始 TXT 行映射；知识条目与工具结果采用稳定 ID、版本和不可变快照。没有新增标题、关键词、相似度或文件名片段兜底。
- 审计结论：当前已定义且应启用的入口未发现新增遗漏；未发现需要再建的同源重复入口；已启用入口的来源身份仍可回到本地条目/资产/结果。三个未启用针灸 Tab 是明确范围边界，不计为遗漏，也不伪称已通过。

### 67.3 本轮修复：经典来源 ID 不再接受任意前缀/尾缀

`26d924b894b3301a8f46b2db120407cc344e41af` 修复了经典来源反向解析的前缀接受缺口：

- canonical `sourceId` 仍只允许精确相等。
- 当前 reader-module alias 只允许 `<moduleId>:<完整asset路径>` 两段形式，并通过显式 module/source allowlist 归一化。
- 兼容历史 title-bearing ID，但字段数量和位置固定为四段：`source:asset-or-bookId:chapterIndex-or-MISSING:title`；标题仅兼容旧格式，不作为身份依据。
- 对任意额外段、伪造 paragraph/asset 后缀、缺失标题段、错误模块 alias 均拒绝解析；不按标题或模糊检索回退。
- 新增回归覆盖：canonical/legacy 精确回查、任意尾缀拒绝、reader-module alias 精确资产解析及其伪造尾缀拒绝。
- 风险控制：保留唯一已知历史四段格式；不迁移会话、不改 sourceId canonical 生成、不改变检索排序和模型上下文。若发现其他真实持久化旧格式，先取得样本再显式加入兼容合同，不放宽为任意前缀匹配。

### 67.4 A-G 阶段状态清理（仅情境问 AI 交付范围）

| 工作项 | 当前状态 | 本节结论 |
|---|---|---|
| 情境入口覆盖/去重 | PASS（云端代码与自动化） | §66 矩阵在当前树复核；本轮无新增入口遗漏或同源重复 |
| 经典来源正反向锚点 | PASS（云端代码与自动化） | 新严格匹配修复已合入 master，专项 Flutter/Android/许可 CI 在 `26d924b` 通过 |
| ContextRef / Resolver / Prompt Builder / 会话复用 | PASS（情境入口范围） | 继续使用既有链路；无第二套会话、模型执行或工具路由 |
| 规范索引与执行台账 | IN_PROGRESS | 本节更新执行台账，规范 §12.4.1 索引同步指向 §67；文档 PR 的 CI/合并后 master CI 待验收 |
| Find N2 / E4B 本地验收 | UNKNOWN / LOCAL ONLY | 仍由用户本地按交接清单实测，不阻塞云端代码和文档工作 |
| 全局 AI 改造 A-G | 维持各自原状态 | 本节不把全局多轮、医学审核、检索黄金集、Headless、数据清理或 TRACE 的 PARTIAL/UNKNOWN 错写成 PASS |

### 67.5 Find N2 / E4B 最终交接

本地交接文件仍为以下四份，不用云端模拟器或 CI Debug APK 代替设备结果：

1. `docs/find-n2-real-device-acceptance.md`：外屏、内屏、半折叠、窗口/键盘 Insets、情境面板滚动恢复、来源回链、针灸处方单条入口，以及原签名 Release APK 保留数据覆盖升级。
2. `docs/find-n2-local-ai-acceptance-checklist.md`：E4B GPU/CPU 实际 backend、多轮至少 20 轮、多媒体、第二/第三轮响应、Activity/force-stop 恢复、Native 状态与 AI 数据清理。
3. `docs/find-n2-ai-trace-acceptance-plan.md`：trace_id 从输入、安全、路由、上下文、模型、Native backend 到结果展示、持久化和清理的端到端证据。
4. `docs/local-ai-e4b.md`：模型导入、运行时配置及已知 Native 行为边界。

安装升级必须使用本地原签名 keystore 构建的 Release APK，核对 applicationId、versionCode、签名证书和 APK SHA-256；禁止卸载旧版、清除数据或使用 CI Debug APK 覆盖旧版。上述设备项统一保持 UNKNOWN / LOCAL ONLY，待本地实测后逐项填写证据。

- 最新 master 还提供本地专用 Release 签名 Debug TRACE 构建：`flutter build apk --debug --target-platform android-arm64 -PlocalDebugUsesReleaseSigning=true`。它要求本机原 `android/key.properties`/Release keystore，CI 明确拒绝该属性；仅用于采集 Debug TRACE，不代替正式 Release APK 交付。默认 Debug/Release 行为不变。


### 67.6 云端关闭门槛与下一步

- 情境入口代码及专项自动化：PASS（以 `26d924b894b3301a8f46b2db120407cc344e41af` 的实际 CI 为证）。
- 最新 master `d61ada63ea46a0c5d7d33dc732531041dbdc3dcc`：Fork license boundary 已 PASS；Flutter regression 与 Flutter Quality Gate 尚 IN_PROGRESS，不能提前标记主线全绿。
- 文档收尾 PR 合并前，必须通过对应分支 CI；合并后重新读取 master SHA，并确认文档索引和台账未被后续提交覆盖。
- 最新 master 必需 CI 全部终态后，将本节 67.1 的 IN_PROGRESS 更新为真实终态；若有失败，先读取 job 日志并修复，不删除测试、不降门槛。
- 完成以上云端门禁后，情境问 AI 云端交付关闭；Find N2 / E4B 本地验收保持后置，不阻塞云端收尾。全局 AI 改造台账中与本范围无关的 A-G 工作继续按原门槛独立管理。


---

## 68. 2026-11-22 PR #401 合并后云端验收与分支清点收尾判定

### 68.1 最终 master 与合并后 CI

- 最终云端收尾主线：`master @ 4c57420a2d1f9f83dd6468394fa6e7ae2ed546ba`，由 PR #401 squash merge 产生，父提交为 `d61ada63ea46a0c5d7d33dc732531041dbdc3dcc`。PR #401 只修改六份规范/验收交接文档，不改变应用源码。
- PR #401：MERGED，head `702466dcdb35f3a6625b89ba524186c16ce521a9`，merge commit `4c57420a2d1f9f83dd6468394fa6e7ae2ed546ba`。
- PR-head 验收：
  - Flutter regression run `45029037432`：SUCCESS；Flutter regression job `137228325494` SUCCESS，Android arm64 CI verification job `137229808685` SUCCESS。
  - Fork license boundary run `45029037431`：SUCCESS。
  - 条件性 Branch validation：SKIPPED，不计 PASS。
- 合并后 master 独立验收，全部绑定 SHA `4c57420a2d1f9f83dd6468394fa6e7ae2ed546ba`：
  - Flutter regression run `45030077830`：SUCCESS；job `137231514575` SUCCESS。
  - Android arm64 CI verification APK + Native/Gradle unit tests：同一 run 的 job `137233262052` SUCCESS。
  - Flutter Quality Gate run `45030077775`：SUCCESS；job `137231514633` SUCCESS。
  - Fork license inventory/boundary run `45030077743`：SUCCESS；job `137231514351` SUCCESS。
  - 条件性 Branch validation job `137231515724`：SKIPPED，不计 PASS，也不是以上必需门禁。
- 前一应用基线 `d61ada63ea46a0c5d7d33dc732531041dbdc3dcc` 的 Flutter regression、Android arm64 与 Flutter Quality Gate / Fork license boundary 亦均 SUCCESS（runs `45028286401`、`45028286420`、`45028286456`）。最新 master 没有待完成的云端必需 CI。

### 68.2 情境 AI 收尾范围内的 PR / 分支状态

- PR #401 收尾时的分支快照没有 OPEN 情境 Ask AI PR；2026-11-22 全仓历史分支复核随后重新发现两条当时未进入最终主线的独立功能分支，已分别建立 PR #403、#404。两者与 master 存在历史分叉，当前不得计为已合并。
- 已合入的近期关键分支：
  - PR #392：针灸穴位处方单条情境入口，MERGED。
  - PR #393：易经/命卦来源回链修复，MERGED。
  - PR #394/#395/#396：情境 AI 审计、Find N2 交接与文档索引收尾，MERGED。
  - PR #397/#400：本地 Release 签名、Release 交付保护及 TRACE Debug 构建支持，MERGED。
  - PR #399：经典来源 ID 精确匹配与伪造尾缀拒绝，MERGED。
  - PR #401：最终台账、规范索引和四份设备/E4B 交接文档更新，MERGED。
  - PR #383/#384/#385/#386/#388/#389/#390/#391：六经/经典阅读/医案/针灸知识来源及深链切片，均 MERGED。
- 历史迭代 PR #380/#381/#382/#387 已 CLOSED、未合并；其中 #387 明确由后续 PR #388 的当前主线重建版本取代。它们不是待审查的 OPEN PR，也不应把旧分支整支合并回主线；当前应交付的对应功能已通过后续 PR 集成。
- 修正后的结论：PR #401 关闭的是当时已识别的情境 AI 范围；全仓历史复核发现 #403（跨模块经典/讲稿段落入口）和 #404（子午流注四种方法字段级入口）两项需要单独完成当前主线重整与验收的功能。它们尚未集成，不能把所有历史情境 AI 分支都视为已关闭。

### 68.3 “所有分支是否合并”的准确结论

**不是所有 Git 分支都已合并或删除。** 需要区分代码集成状态和远端分支引用：

- 仓库设置 `delete_branch_on_merge=false`，所以 PR 合并后 GitHub 默认保留 head branch；分支仍出现在列表中不代表代码没有合入。
- PR #406 创建及历史分支状态更新后的最新分页核对：远端共 462 个 branch refs（含 master），其中 461 个非 master。按分支名映射 PR head 后：277 个分支引用关联已合并 PR，122 个关联 CLOSED/未合并 PR，4 个关联 OPEN PR，58 个没有精确同名 PR 关联。PR 记录本身为 278 MERGED、124 CLOSED/未合并、4 OPEN。分支引用与 PR 不严格一一对应，不能混用两组计数。它们包含历史试验、过期重建、已合并 PR head、其他产品/版本/设计工作分支，不能等同于 461 个待合并任务。
- 当前 OPEN PR 共 4 个（2026-11-22 创建 PR #407 时的历史快照，非本次修订时的实时数量）：
  - #406：当时主线之上的研纪 Launcher 图标与 Find N2 真机验收交接，PR HEAD `439677ff25ead8beea8d3251437f20a1cd995226`；创建 PR #407 时 Flutter regression 仍 IN_PROGRESS。其后该 HEAD 的 Flutter、Android arm64 与 Fork license 门禁均 SUCCESS，并已合并，详见 §69.5。
  - #403：跨针灸/本草/方剂经典/命卦/内经/易经/统一搜索的段落级情境 Ask AI 深链入口；与当前 master 冲突（dirty），需选择性移植并重跑当前许可/回归门禁。
  - #404：子午流注纳子、纳甲、灵龟八法、飞腾八法的方法字段级情境解释；DRAFT，旧分支落后 master 178 个提交且存在冲突，需当前主线重整后审查。
  - #328：AI 商业许可边界政策/协议草案，DRAFT。需完成权属清单、贡献者再许可证据、法律文本和商业发布条件审查，不能因为可合并就直接启用收费条款。
- 已明确标记为 SUPERSEDED 并 CLOSED（分支引用保留）：#405（旧图标分支由 #406 选择性移植替代）、#213（旧 1.11.30 Release 方案由本地原签名 Release 规范替代）、#218（旧 2.0.0+8047 被当前 2.0.0+8048 取代）、#207（旧品牌草案被当前 `docs/brand-identity.md` 与 #366 品牌元数据记录取代）。
- 不因本轮情境 AI 关闭而自动合并上述 PR，也不批量删除历史分支。分支删除属于远端引用清理，应先逐条确认是否有未提交差异、是否被其他 PR/工作流引用，再单独执行。

### 68.4 Find N2 / E4B 本地验收交接是否完成

以下四份文件均已进入 master，并明确设备/模型验证不得由 CI 或模拟器替代：

1. `docs/find-n2-real-device-acceptance.md`：Find N2 外屏、内屏、半折叠、窗口/键盘 Insets、面板滚动恢复、来源回链、针灸处方入口，以及使用原签名 Release APK 原位覆盖升级并保留既有数据的检查步骤。
2. `docs/find-n2-local-ai-acceptance-checklist.md`：E4B GPU/CPU 实际 backend 各至少 20 轮、多媒体、第二/第三轮响应、Activity/force-stop 恢复、Native 状态和 AI 数据清理。
3. `docs/find-n2-ai-trace-acceptance-plan.md`：端到端 trace_id 传播、事件关联、敏感信息约束、GPU/CPU 与跨层 TRACE 采集。
4. `docs/local-ai-e4b.md`：模型导入、SHA-256 校验、运行时配置、GPU/CPU fallback 与已知 Native 行为。

本地构建说明已补充：可使用 `flutter build apk --debug --target-platform android-arm64 -PlocalDebugUsesReleaseSigning=true` 生成使用本机原 Release keystore 的 Debug TRACE 包；仅本地允许，CI fail closed。它只用于采集 Debug TRACE，不替代正式 Release APK；本地安装前仍须核对包名、版本、签名证书与 SHA-256，不得卸载旧版或清除数据。

**交接文档：PASS；设备验收执行：UNKNOWN / LOCAL ONLY。** 目前没有 Find N2 实测 TRACE 或 E4B 本地 GPU/CPU 多轮结果证据，故不得宣称设备验收已完成；这不阻止云端收尾。

### 68.5 最终收尾判定

- 情境 Ask AI 云端代码、专项回归、来源回链、入口覆盖审计、规范索引、执行台账、Find N2/E4B 本地交接文档：PASS。
- PR #401 与本轮情境 AI 有效代码/文档 PR：均已合并；历史 superseded PR 已关闭，不再进入集成队列。
- PR #401 合并后的 master 必需 CI：全部 SUCCESS；PR #398 后当前 master `f89b0a4b5f91dfdb879a6678b459566a5efb9b29` 的 Flutter regression、Analyze and test、Fork license inventory/boundary、Android arm64 verification 亦全部 SUCCESS；条件性 Branch validation SKIPPED 不计 PASS。
- 情境 Ask AI 云端工作：**CLOSED / PASS**。
- Find N2 / E4B：**LOCAL ONLY / UNKNOWN**，后续按本节 68.4 四份清单执行；不阻塞云端关闭。
- PR #403/#404 为历史复核发现的额外情境入口差异，必须以当前 master 为基线单独审查；PR #328 商业许可草案及 Find N2 真机/E4B 本地验收继续按各自门槛管理。


---

## 69. 2026-11-22 全仓历史分支复核与集成处置

### 69.1 当前分支与 PR 统计

统计基线：`master @ f89b0a4b5f91dfdb879a6678b459566a5efb9b29`；统计在创建当前图标集成 PR #406 及关闭过期 PR #405/#213/#218/#207 后执行。以下计数是创建 PR #407 时的历史快照；#406 后续合并后，OPEN PR 数量已变化，当前处置见 §69.3 与 §69.5。

| 项目 | 数量 | 解释 |
|---|---:|---|
| 远端 branch refs（含 master） | 462 | GitHub 分支引用总数 |
| 非 master 分支引用 | 461 | 不是 461 个待合并功能 |
| 对应 MERGED PR 的分支引用 | 277 | 内容已通过 PR 集成；默认保留 branch ref |
| 对应 CLOSED / 未合并 PR 的分支引用 | 122 | 可能是替代实现、旧试验或未纳入当前产品的工作 |
| 对应 OPEN PR 的分支引用 | 4 | 当前审查/阻塞队列 |
| 无精确同名 PR head 的分支引用 | 58 | 需要看提交差异与文件内容，不能仅凭分支名判定是否应合并 |
| PR 记录总量 | 406 | 与 branch ref 不是一一对应 |
| PR 状态 | 278 MERGED / 124 CLOSED 未合并 / 4 OPEN | GitHub PR 状态统计 |

仓库设置 `delete_branch_on_merge=false`。因此 PR 合并后保留 head branch 是仓库当前配置的正常行为，不代表变更仍未集成。本轮没有批量删除远端分支，避免删除仍被工作流、PR、审计或用户本地工作依赖的引用。

### 69.2 已执行的历史分支处置

本次新增并实际合并：
- PR #402：PR #401 合并后 master CI 终态、历史分支清点与交接状态记录。
- PR #366：GitHub About 元数据及品牌身份自动化记录。
- PR #398：独立产品版本治理，当前版本推进到 `2.0.0+8048`。

本次选择性重建而非整支合并：
- 历史图标分支 `feat/yanji-findn2-icon-acceptance-20261121` 落后旧主线 267 个提交，原 Fork license job 因缺少当前许可证检查脚本而失败，且文档仍写旧版本 `1.11.30+8039`、设备型号错误。其有效图标资源与真机交接内容已移植至当前 master 基线的 PR #406；原 PR #405 已 CLOSED / SUPERSEDED，不合并旧分支。
- PR #406 更新 Android foreground、API 24–25 vector fallback、SVG、Find N2 品牌验收、自动化资源测试和 883 项当前差异许可证清单。当前 HEAD `439677ff25ead8beea8d3251437f20a1cd995226` 的 Flutter 静态分析与全量回归、Android arm64 CI verification APK / unit tests、Fork license inventory 均为 `SUCCESS`；Branch validation 条件性 `SKIPPED`，未计为 `PASS`。随后 PR #406 以 squash 方式合并到 master，merge commit `dbcbec6a07a98c129e1a1b64212feab01a0c0c15`。Find N2 真机 Launcher 显示、覆盖安装与数据保留仍为 `LOCAL ONLY`，没有用云端 CI 代替设备验收。
- 历史分支 `sync/upstream-bencao-20261116` 的 336 个 `assets/bencao_lecture` 文件与当前 master 的文件名及 Git blob SHA 全部一致，重复合并无内容收益。
- 部分八字、关煞、小六壬、易经结果入口的旧分支对应能力已在当前 master 实现；不得仅凭 branch ref 存在而重复合并。
- 旧问诊“仅模拟学习”边界与当前 `docs/ai-capability-audit.md` 的有效规范冲突，不能回灌已废止限制。
- PR #207/#213/#218/#405 已关闭并标记为 SUPERSEDED；原始 branch refs 保留。

### 69.3 当前 OPEN PR 与集成阻塞（2026-11-22 复核）

- #408：本台账与本次历史分支处置文档的当前主线版本；由 #407 的两份文档选择性重建，基于 master `dbcbec6a07a98c129e1a1b64212feab01a0c0c15`。Fork license 与 Flutter 全量回归已通过；Android arm64 CI verification job仍在执行。由于本节更新会生成新的 PR head，必须以更新后 head 的新 CI 结果为最终门禁。
- #409：从 #404 选择性移植的子午流注四种方法字段级情境解释。只移植当前主线缺失的功能代码、专属测试及当前基线下的许可证映射，不带入旧分支 179 个落后提交。初始 CI 中 Fork license boundary 已 `SUCCESS`，Flutter 全量 regression 仍在执行；Android arm64 job需确认是否触发及最终状态。不得在所有必需门禁完成前合并。
- #404：旧字段级功能候选，保持 `DRAFT`，作为 #409 的历史来源；不再作为独立集成目标。待 #409 完成验收并合并后，将 #404 标记为 `SUPERSEDED`，保留原分支。
- #328：AI 商业许可草案仍为 `DRAFT`；权属证据、贡献者再许可、协议主体及销售/消费者条款未完成，不能按普通功能 PR 直接视作可发布许可，不合并。

#403 已于 2026-11-22 关闭并标记为 `SUPERSEDED`：对应 18 个文件的段落级 Ask AI 入口与回归测试已逐项在当前 master 找到；当前主线使用规范锚点构造，不回灌旧分支已过时的字面锚点实现。

以上 PR 不可通过降低 CI 门槛、跳过许可证检查或整支 merge 解决。

### 69.4 全仓分支处置结论

**全仓历史分支未全部合并，也没有全部删除。** 已经进入主线的分支无需重复 merge；已被替代的分支保持 CLOSED/SUPERSEDED；存在新代码的历史分支必须当前 master 重整、通过许可检查和全量回归后才可合并。58 条无精确 PR 关联的 refs 与 122 条 CLOSED/未合并 PR 相关 refs 不应被自动视为“可直接合并”。

后续动作必须遵循：逐支 compare 当前 master、辨别唯一提交与文件级内容、确认是否被后续实现覆盖、重整冲突、更新许可证映射、通过当前主线所有必需 CI，再合并。未完成这些门槛的分支保留为 OPEN/DRAFT、CLOSED/SUPERSEDED 或待人工确认，不伪报为 MERGED。

本轮不执行批量删除分支。删除远端 refs 应作为独立清理任务，在逐条确认无 PR/工作流/用户工作依赖后再执行。

### 69.5 PR #406 合并验收记录

- PR：[#406](https://github.com/just2512/nihaixia-app/pull/406)，当前 HEAD：`439677ff25ead8beea8d3251437f20a1cd995226`。
- 合并方式：squash；master merge commit：`dbcbec6a07a98c129e1a1b64212feab01a0c0c15`。
- Flutter 回归工作流：`SUCCESS`，包含 Dart / Flutter 静态分析、全量 regression suite。
- Android arm64 CI：`SUCCESS`，包含 ABI verification Debug APK 构建、Manifest/ABI 检查及 Android unit tests。
- Fork license inventory / boundary：`SUCCESS`，883 项差异清单门禁通过。
- Branch validation：`SKIPPED`，不计为 PASS；其必需覆盖由上述 Flutter 静态分析、全量回归与 Android arm64 任务分别提供，不将跳过状态冒充通过。
- Review threads：复核时无未解决 inline review thread。
- Find N2 真机 Launcher 显示、原签名覆盖安装和数据保留：`LOCAL ONLY / UNKNOWN`，由本地设备验收清单继续执行；本次合并不声称设备验收已完成。


### 69.6 2026-11-22 情境 Ask AI 历史分支复核补充

- #403：已关闭为 `SUPERSEDED`。当前 master 的针灸穴位、本草、方剂、命卦、内经、易经与统一搜索入口均已包含段落级情境入口和对应测试；旧分支部分固定拼接 anchor 不如主线的 `ClassicSearchService.contextualAnchorIdForReaderAsset` 规范，不能重复合并。
- #404：保留的唯一新功能是子午流注四种方法（纳子、纳甲、灵龟八法、飞腾八法）的字段级解释入口。其旧 head 相对当前 master 落后约 179 个提交，已改为 #409 当前基线选择性移植。#409 以同一设备本地成功快照绑定单一方法字段，Resolver 校验来源、规则版本、snapshot ID、时间和字段白名单；Prompt 不混入其他方法字段，明确保留 `NOT_APPLICABLE`，禁止模型补造穴位或临床建议。
- 已抽查的经脉详情、针灸处方及经典讲稿段落入口历史分支：当前 master 对应页面、Resolver/Prompt 与专属测试已存在；经典阅读旧分支缺少当前主线的 paragraph 模式/规范 anchor 处理。它们是已吸收或被更新实现替代的历史 refs，不再重复合并。
- 对未逐支完成代码差异审查的远端 refs，仍标记为 `NOT_REVIEWED`；本节的抽查结论不能外推为全仓所有非默认分支均已逐文件审计。分支 refs 暂不批量删除。
- #406 的 Find N2 真机 Launcher 显示、原签名覆盖安装与数据保留仍为 `LOCAL ONLY / UNKNOWN`；云端合并不代替 OPPO Find N2 实机验收。

---

## 70. 2026-11-22 PR #408 / #409 集成收尾与遗留状态复核

### 70.1 当前主线基线

- PR #408 已 squash 合并，master commit：`162439e1912a2819d3392ffbf1294dd8edf6b749`。该 PR 合入历史分支处置台账、情境 Ask AI 规范索引和半折叠导航回归测试修复。
- PR #409 以原主线 `dbcbec6a07a98c129e1a1b64212feab01a0c0c15` 为基线选择性移植子午流注字段级入口，最终 head：`83dbb71670d364d1f9741a9866c9a8b4fbfe3124`，于 2026-11-22 squash 合并，master commit：`98f52bbdd647d9ac9dde3fec967ddd14a57af98c`。
- 当前 master：`98f52bbdd647d9ac9dde3fec967ddd14a57af98c`。

### 70.2 PR #409 实际交付

- 纳子、纳甲、灵龟八法、飞腾八法四个 Tab 分别提供单方法字段级情境 AI 入口。
- 上下文只绑定同一次设备本地确定性计算的成功快照；Resolver 复核来源、规则版本、snapshot ID、时间和字段白名单；Prompt 只包含所选方法字段。
- 保留 `NOT_APPLICABLE` 原始状态，不补造穴位、经络或临床建议；AI 仅解释已核验的 App 结果，不参与时辰开穴计算。
- 修复 Flutter 3.47 PageStorage 类型冲突：纳子法 ListView 的滚动偏移仍由原列表 PageStorageKey 保存；三个 ExpansionTile 的展开状态使用独立 PageStorageBucket，避免将 `double` 滚动偏移当作 `bool` 展开状态读取。
- 方法入口测试精确定位各方法的 ListView 并滚动到入口；半折叠导航测试在 tap 前等待 settle 并断言目标完整进入视口。未删除失败测试、未降低断言。

### 70.3 PR #409 强制门禁证据

| 门禁 | Workflow / Job | 结果 |
|---|---|---|
| Fork license inventory / boundary | run `45040511543` | SUCCESS |
| Dart / Flutter static analysis + full regression | run `45040511545`；job `137263715319` | SUCCESS |
| Flutter 全量回归 | 同上 | `1,898 passed, 15 skipped, 0 failed` |
| Android arm64 Debug APK / ABI / SHA-256 / Manifest | run `45040511545`；job `137265523202` | SUCCESS |
| Android local unit tests / XML report / Release signing guards | 同上 | SUCCESS |
| Conditional Branch validation | job `137263716334` | SKIPPED，不计 PASS |

- PR #409 merge：`98f52bbdd647d9ac9dde3fec967ddd14a57af98c`。
- 评审线程：合并前未发现 open review threads。
- 合并后本轮没有取得独立的 master push workflow run 证据；PR head 的强制门禁已全部通过，合并后 master 专属 CI 仍记为 `UNKNOWN / NOT_RETURNED`，不可将 PR head CI 重述为 post-merge CI。

### 70.4 已关闭的替代实现与未完成许可草案

- PR #404：旧字段级实现分支相对当前主线约落后 179 个提交。唯一尚未集成的功能已由 #409 选择性重建并合入；#404 已关闭并标记 `SUPERSEDED`。保留原始分支引用，不整支合并，不删除分支。
- PR #328：AI 商业许可草案继续保持 OPEN / DRAFT，不属于本轮功能集成。商业代码权属、贡献者再许可、协议主体及最终用户/商业条款尚需完成证据和法律审查；不修改根目录 Apache 2.0 LICENSE，不将知识资产和确定性业务逻辑纳入商业授权。本轮不合并 #328。
- PR #403：已按前述记录关闭为 `SUPERSEDED`，当前主线已有对应段落级入口实现，不重复移植。

### 70.5 历史分支引用处置边界

- 本轮分页核对远端共有 465 个 branch refs（含 master）。该数字是引用数量，不是待合并任务数量。
- 已核实图标分支 `feat/yanji-launcher-icon-current-master-20261122` 的 head `439677ff25ead8beea8d3251437f20a1cd995226` 与已合并 PR #406 的原始 head 完全相同；GitHub squash merge 不保留该 head 的祖先关系，所以 compare 显示 ahead/behind 并不代表图标内容未集成。不得重复合并。
- 历史计数 §69.1 的 462 refs 是 PR #407 创建时的历史快照；本节 465 refs 是本轮最新分页快照，两个统计时点不同，不覆盖旧快照。
- 本轮没有逐一审核 465 个 refs 的所有内容；未逐支完成 diff / provenance 审查者仍为 `NOT_REVIEWED`。不能以抽查结论声称全仓每条历史分支均已审计，也不能把 closed PR refs 或无 PR refs 自动合并。
- 本轮没有批量删除分支。对已合并、替代或历史试验分支，只有在确认无 PR、工作流和用户工作依赖后，才可作为单独的 refs 清理任务处理。

### 70.6 设备验收与剩余工作

- Find N2 Launcher 显示、原签名 APK 原位覆盖升级、数据库/用户数据保留，以及 E4B GPU/CPU 多轮、第二/第三轮响应和 Activity 恢复仍是 `LOCAL ONLY / UNKNOWN`；CI 和模拟器不能替代设备验收。
- 当前唯一仍 OPEN 的 PR 是 #328 商业许可草案（DRAFT）；其合并条件未满足，维持冻结，不计为可合并功能。
- 云端功能集成：PR #408、#409 均 MERGED；PR #404 CLOSED / SUPERSEDED。当前未审计的历史 refs 与设备本地验收继续按各自状态管理，不宣称整个仓库 465 个分支均已合并或删除。


---

## 71. 2026-11-23 PR #411 合并后遗留项复核与历史引用处置

### 71.1 当前核验基线与证据边界

- 本节代码核验基线：PR #411 合并后的 `master @ 30bcb854ba3f559d0c56329537f68089dd225ab8`。
- PR #411：`test(ai): cover production Shanghan contextual Ask AI entry`，已于 2026-11-23 squash merge；合并提交即上述 master SHA。
- 本节区分 PR HEAD CI 与合并后 master CI。PR HEAD 的门禁成功不自动证明合并后的 master push workflow 成功。
- 本轮 GitHub 查询未返回该 merge commit 的独立 master push workflow 记录，合并后主线 CI 状态记为 `UNKNOWN / NOT_RETURNED`；不得将 PR HEAD 的 CI 结果复制为 post-merge 结果。
- Find N2 / E4B 真机运行、多轮、媒体输入、Activity/进程恢复及原签名覆盖安装仍按既有交接文件记录为 `LOCAL ONLY / UNKNOWN`，本轮没有新增设备 TRACE。

### 71.2 PR #411 逐项审计与合并证据

PR #411 以当时 master `a5abfbeaae66eb13164343678091b1972e2ed94a` 为基线，PR head 为 `f0f9e3e284a56f9dd58193ea439b518585244b88`；compare 结果为 ahead 11 / behind 0。实际修改四个文件：

| 文件 | 变更 | 审计结论 |
|---|---|---|
| `.reuse/dep5` | 新增测试文件的 Fork Commercial 映射 | 与新增测试路径精确对应 |
| `docs/fork-license-file-inventory.json` | 新增路径记录并重算清单计数 | 新测试列入 FORK_COMMERCIAL / OWNERSHIP_EVIDENCE_REQUIRED |
| `docs/fork-license-file-inventory.md` | 同步新增路径和计数 | 与 JSON 清单一致 |
| `test/classic_library_contextual_ask_entry_test.dart` | 新增 134 行生产 Widget 回归测试 | 覆盖真实伤寒阅读入口、正文选择菜单、学习助手上下文及返回阅读页 |

测试通过真实生产路由 `ShangHanJinguiScreen → ClassicLibraryScreen → MarkdownDocScreen → LocalAiInterviewScreen`，从真实资产选择可进行段落级操作的解释正文，断言学习模式、classic 类型、moduleId、稳定 anchor、sourceId、选中文字、Prompt 和返回状态；另验证相邻篇目不会继承错误锚点。该 PR 没有修改运行时代码、模型调用、来源解析器或知识正文。

PR HEAD 门禁证据：

| 门禁 | Run / Job | 结果 |
|---|---|---|
| Fork license inventory / boundary | run `45094151796`；job `137430101034` | SUCCESS |
| Dart / Flutter 静态分析及全量回归 | run `45094151801`；job `137430183549` | SUCCESS |
| Android arm64 CI、Manifest、ABI、单元测试 | run `45094151801`；job `137432362320` | SUCCESS |
| Conditional Branch validation | job `137430184750` | SKIPPED，不计 PASS |
| 未解决 inline review threads | PR #411 | 0 |

实际 Flutter regression job 已独立执行 Dart/Flutter static analysis 和 full regression suite；条件性 Branch validation 的 SKIPPED 不作为通过证据。PR #411 最终以 squash merge 合入，merge commit：`30bcb854ba3f559d0c56329537f68089dd225ab8`。

### 71.3 原始历史分支的选择性处置

历史来源分支 `work/ai-context-classic-entry-integration-20261118` 相对当前 master 已分叉，比较结果为 2 commits ahead / 542 commits behind；唯一文件差异为同路径旧版测试 `test/classic_library_contextual_ask_entry_test.dart`（86 行），没有发现其他独有文件变更。

已读取旧测试源码，其第二项断言要求相邻 `clause_002.md` 不存在 `SelectionArea`，并在整篇文本中按“太阳病”直接长按；这些假设与当前主线允许相邻资产拥有独立规范锚点、paragraph mode 只对安全解释段落提供选择操作的行为不符。新 PR #411 没有整支合并该旧分支，而是从当前 master 重建更完整测试：选择可交互的真实解释段落，验证精确来源与段落 anchor、版本摘要、Prompt，并验证相邻篇目的规范锚点独立。

**处置：旧分支功能差异已由 PR #411 的当前主线实现选择性替代；不整支合并，不删除历史 branch ref。** 该判断仅覆盖这条具体来源分支，不外推为其他历史分支已完成审计。

### 71.4 商业许可草案 PR #328 状态纠偏

- PR #328 当前为 `CLOSED / SUPERSEDED`，`merged=false`，不是待合并 PR；PR 正文明确写明原草案的许可假设、授权范围和费用条款已不符合当前主线许可体系。
- 当前主线已有根目录 Apache-2.0、`LICENSES/LicenseRef-Nihaixia-Fork-Commercial.md`、`.reuse/dep5`、`docs/fork-license-boundary.md` 与 `docs/ai-commercial-license.md` 等许可边界文件。
- PR #328 原四份草案不回灌、不整支合并；其关闭不等于商业授权已经完成，也不证明全部文件权属、贡献者再许可和对外合同已获法律确认。
- 商业发布前仍须完成具体发行版本的文件权属证据、混合文件来源切分、发行 manifest 与法律专业审阅；不得修改根目录 Apache-2.0 LICENSE，也不得把无权再许可的上游、第三方或知识库内容纳入 Fork 商业授权。

### 71.5 全仓 PR 与 branch refs 当前快照

- 首次 OPEN PR 快照发生在 PR #411 合并后、创建跟进 PR #412/#413/#414 之前；当时搜索结果为空，PR #411 已 MERGED、PR #328 已 CLOSED / SUPERSEDED。此句是历史时点记录，不代表后续跟进 PR 创建后的当前状态。
- 远端 branch refs 通过分页查询得到 468 个（包含 master 和本节审计分支；前四页各 100 个，最后一页 68 个，后续 cursor 为空）。这是 branch ref 数量，不是待合并任务数量。
- 本轮分支引用审计中，409 个 refs 可与 PR head 精确匹配，另有 59 个未匹配 refs（包含 master，即 58 个非 master refs）；所有非 master 未匹配 refs 均已执行当前 master compare。仅对下文已说明的具体分支完成内容等价核验；其他未逐项读取完整文件或测试证据的 refs 仍为 `NOT_REVIEWED`。不能把已合并 PR 保留的 head refs、CLOSED PR refs 或无 PR 关联 refs 自动判作待合并功能。
- 本轮不批量删除 branch refs。对已吸收、已替代和实验分支的删除，必须另行核验 PR、工作流及用户工作依赖后处理。
- 因此该历史快照时点的准确结论是：**云端待合并 OPEN PR 已清空；全仓 468 个 branch refs 并未逐条审计、合并或删除。** 不将“没有 OPEN PR”表述为“所有历史分支均已合并”。

### 71.6 下一步

1. 取得 `30bcb854ba3f559d0c56329537f68089dd225ab8` 对应的 master push CI 终态证据；未返回前保持 `UNKNOWN / NOT_RETURNED`。
2. Find N2 / E4B 按 §68.4 及本地清单完成实际设备验收，缺少 TRACE 的场景继续保持 `UNKNOWN / LOCAL ONLY`。
3. 后续如需处理历史 refs，先按名称/PR 关联和 compare 结果分组，再对有独有文件差异的候选逐支审计；不采用全量 merge 或全量删除。

---

## 72. 2026-11-23 第二轮历史分支差异审计

本节只记录已执行当前 master compare，并进一步读取相关源码、测试或文档的候选。分支 ahead/behind 是提交图关系，不代表可直接合入的功能量；没有列出的 refs 继续标为 NOT_REVIEWED。

| 历史分支 | 已核实差异 | 处置 |
|---|---|---|
| feat/ai-consultation-intake-from-chat-2026-11-15 | 旧实现按模型文本自动整理结构化症状候选；当前 master 已改为明确问诊请求触发、候选先展示、用户逐项确认后进入原规则问诊，并保留失败回退与来源/TRACE 约束。 | 不合并旧自动映射流程；当前人工确认边界更严格。 |
| work/ai-data-clear-audit | 旧 Kotlin 清理器与递归附件处理已由 LocalAiRuntimeCacheClearPolicy、LocalAiAttachmentStore、LocalAiDataClearCoordinator 和设置页入口替代；主线测试覆盖 Native 释放顺序、模型保留、附件归属、SQLite 事务/回滚及失败域报告。 | 不回灌旧清理器。 |
| work/ai-p0-transcript-rehydration-v2 | 旧 LocalAiConversationHistoryPolicy.kt 和测试与 master 同一 blob；主线另有 LocalAiTranscriptRestorePolicy，覆盖截断、代理字符边界、最近消息和省略标记。 | 已吸收并继续演进，不合并。 |
| work/ai-managed-attachments-2026-11-11 | 主线 LocalAiAttachmentStore 与测试已覆盖唯一文件名、路径校验、仅删除受控目录和 allowlisted 旧录音、保留共享临时文件及源文件；旧分支测试更早。 | 不回灌旧附件存储版本。 |
| work/ai-redflag-policy、work/ai-redflag-gate | 旧审计报告以 11 月中旬代码为基线，仍声称门禁/TRACE 缺失。当前有效规范已更新产品边界；未经医学审核的临床分诊 detector 不属于当前准入条件。 | 不将旧 MISSING / RELEASE BLOCKED 报告作为当前规范。 |
| fix/tcm-learning-simulation-boundary-2026-11-15 | 旧分支把问诊固定限定为模拟学习；当前 docs/ai-capability-audit.md §16/§18 已明确问诊输入可来自本人体验、书籍、经典医案或假设病例，由 App 原有确定性规则执行，AI 解释经校验结果。 | 不合并，与当前用户确认的产品边界冲突。 |
| work/assistant-result-action-regressions、codex/assistant-diagnosis-actions | 旧分支只扩展助手历史恢复测试；当前 master 同名测试已覆盖恢复完成态结构化辨证记录及收藏、分享、复制处方操作，测试范围更完整。 | 不重复合并旧测试。 |
| work/ai-retrieval-golden、work/ai-retrieval-golden-snapshot | 旧基线文档仍称实测快照未知；当前 master 已有固定 JSON metadata fixture、重复运行一致性、query provenance、source manifest、回链状态及上下文测试，Flutter workflow 已包含快照步骤。 | 不合并过时文档、测试和旧 workflow。 |
| work/ai-trace-audit、work/ai-p0-multiturn | 旧文档基于旧 master，报告 TRACE 或多轮缺失；当前主线已有默认关闭的 TRACE 生产实现。GPU/CPU、state:7 根因及 Find N2 多轮/进程恢复仍需真机证据。 | 旧报告只保留为历史审计；设备项继续 UNKNOWN / LOCAL ONLY。 |
| work/ai-version-doc-consistency | 旧分支增加 README/pubspec 一致性测试；主线 tool/check_version_source.sh 同时校验 pubspec、README 两处版本、version policy 和共享 applicationId 历史 versionCode。 | 主线脚本更强，不合并重复测试。 |
| fix/ai-context-kind-enum-20261117 | 主线 AiContextKind 已包含 knowledgeEntry，并对 snapshotId、ruleVersion、anchorVersion 和字段路径做更严格 fail-closed 校验；主线 Prompt Builder 测试更完整。 | 不合并旧枚举实现。 |
| work/*-headless 历史分支（SavedChart、ShoushengDebt、YiJing、Bazi、Dosage、Guansha、HuangdiSiji） | 当前 master 已存在对应 Headless executor 与专属测试；本轮逐项核对的执行器/测试文件均已由主线版本承接并继续演进。 | 不整支合并旧 Headless 分支；新缺口另按单切片处理。 |
| work/yanji-phase2-remaining-half-fold-routes-*、work/ziwei-live-posture-transition、test/yanji-yunqi-chart-text-scale-* | 主线已有更新后的折叠路由、紫微姿态和 200% 字号测试；旧测试较短或使用旧断言。 | 不重复合并旧测试。 |
| work/yanji-editorial-phase3-tools | 旧重症清单分支使用高阴影 Card，和当前 master 已采用的轻量列表展示冲突。 | 不合并旧 Card 设计。 |
| work/yanji-guansha-wiki-editorial-20261117 | 旧分支唯一值得保留的视觉差异是关煞百科由厚重 Card 改为轻量列表；其余页面/上下文代码已过时。 | 仅选择性移植到 PR #414；不合并旧分支本身。 |
| work/ai-guansha-targeted-validation-20261121 | 旧测试直接点击真太阳时设置开关；当前 master 已改为 tester.runAsync 包裹并等待 SettingsRepository 写入完成，避免 SQLite FFI 异步事务遗留在 FakeAsync teardown。 | 当前主线已包含更稳健的测试实现，不 cherry-pick 旧分支。 |
| work/ai-contextual-ziwei-result-sample、feat/ai-context-bazi-chart-result-*、feat/ai-context-guansha-result-*、feat/ai-context-xiaoliuren-result-*、feat/ai-context-ziwuliuzhu-method-fields-* | 当前 master 已有对应 ContextRef、snapshot/resolver、真实页面入口及负向回归，校验来源、规则/数据版本、锚点稳定性和失效引用。 | 不回灌旧页面或 Resolver。 |
| integration | 相对当前 master 高度分叉且落后超过千个提交，包含多个历史数据模型、UI、工作流和文档快照；主线已有后续实现。 | 不整支合并；仅对可证明未替代的具体文件另开 PR。 |
| sync/upstream-acupoint-20261116、sync/upstream-bencao-20261116 | 前者仅旧同步台账；后者抽查的本草资产与 master blob 相同。 | 不合并旧同步快照；继续手动逐项同步。 |
| feat/lixiangji-rebrand | 旧分支仍使用理想集命名，与当前已确认对外名称研纪冲突。 | 不合并，避免品牌回退。 |

### 72.1 跟进 PR 创建时的分支引用快照

- 本快照采集于 PR #412/#413/#414 创建后、合并前：远端 branch refs 为 470 个，PR 记录 414 条，OPEN PR 为 #412、#413、#414 三项。branch refs 数量不是待合并任务数量；这不是本节之后的实时 OPEN PR 状态。
- #412 仅更新本执行台账；#413 仅统一 Find N2 验收文档版本基线和 Release 签名描述；#414 仅选择性移植关煞百科轻列表、对应 Widget 测试及三份许可清单。
- 上述比较与文件核验只覆盖表中列出的分支；其余未匹配 PR head 的历史 refs 仍为 NOT_REVIEWED，不批量合并或删除。
- Find N2 / E4B 真机多轮、媒体输入、Activity/进程恢复、原签名覆盖安装及数据保留仍为 UNKNOWN / LOCAL ONLY，云端 CI 不替代设备证据。
### 72.2 #413/#414 合并后的后续状态

- PR #413 已于 2026-11-23 MERGED：`91105e6acb4432d8ffeac12c52c3019ffbf46a44`。
- PR #414 已于 2026-11-23 MERGED：`3dd1889ace0d58a6f2332067111d8c000e29be31`。
- 原 PR #412 分支因主线合并 PR #413/#414 后出现三份 Find N2 文档文件级冲突；全部有效变更迁移至新 PR #415，原 PR #412 已 CLOSED / SUPERSEDED；新 PR #415 已于 2026-11-23 合并，merge SHA `4e9c8b66ce30d5e7c295ccb1672f817204c53cff`。
 
---

## 73. 2026-11-23 Find N2 / E4B 总交接文档重建

- 历史分支 `docs/contextual-ai-closeout-20261122-final` 新增 `docs/find-n2-e4b-local-handover.md`，将 Find N2 真机、原签名覆盖安装、E4B 文件、GPU/CPU、多媒体、恢复、AI 数据清除及 TRACE 串成一份本地执行入口。
- 原稿仍使用应用版本 `1.11.30+8039`，并将 TRACE 本地签名 Debug 构建指向旧的 `local-android-release-checklist.md §6`；当前该文件 §6 已是 Find N2 真机验收章节，引用失配。
- 同分支 `docs/local-ai-e4b.md` 已改为设置页 GPU/CPU 手动选择，明确旧版 `DEBUG_FORCE_CPU_BACKEND` Intent 不再作为验收路径，并补充本地原签名 Debug TRACE 流程；当前 master 对应 E4B 指南仍保留旧 Intent 验收段和 CI Debug APK 安装操作。
- 本次仅选择性重建总交接清单与 E4B 指南：版本统一为 `2.0.0+8048`，记录仓库文档基线及最近应用代码提交，修正 TRACE 文档交叉引用；不改模型文件、业务逻辑、签名材料或商业授权。
- Find N2 设备端 GPU/CPU 多轮、多媒体、Activity/进程恢复、AI 数据清理、原签名无损升级及 TRACE 状态继续保持 `MISSING / UNKNOWN / LOCAL ONLY`；不以云端 CI 或 Widget 测试替代实机证据。

**专业版授权冻结项：** PR #416（`[Batch 1] 研纪专业版永久授权协议与离线签发`，分支 `feature/pro-license-batch-1`）当前为 OPEN / DRAFT，仍在修改。按用户明确要求，本轮只保留其独立工作状态，不合并、不关闭、不修改授权协议、签发器或相关权属清单；不得将其视为本轮其他遗留项的合并前置条件。


---

## 74. 2026-11-23 第三轮历史分支逐文件核验

| 历史分支 | 本轮逐文件核验 | 处置 |
|---|---|---|
| `work/yanji-editorial-phase3-aux` | `lib/screens/diagnosis_history_screen.dart` 与 `lib/screens/saved_charts_screen.dart` 的 blob SHA 均与当前 master 完全一致；旧分支两个布局测试只覆盖浅色主题，master 版本分别扩展为 105 行和 171 行，覆盖浅/深主题及 402/775dp、200% 字号。 | 页面代码已是主线相同实现，测试由主线更完整覆盖，不移植旧测试。 |
| `feat/ai-context-yijing-result-20261118` | compare 当前 master 为 0 commits ahead / 472 behind，文件差异为空。 | 已被主线吸收，不合并、不回退。 |
| `feat/ai-context-bazi-result-20261118` | compare 当前 master 为 0 commits ahead / 461 behind，文件差异为空。 | 已被主线吸收，不合并、不回退。 |
| `feat/ai-context-bazi-chart-result-post-almanac-20261118` | 旧分支的 `test/bazi_context_snapshot_test.dart` 为 180 行；当前 master 的 `test/bazi_contextual_result_entry_test.dart` 为 471 行，验证真实输入/排盘层/来源、快照摘要与重建、默认地点明确标记、错源/过期/篡改拒绝，并增加字段级 strengthScore 情境入口与 Widget 回归。旧分支页面文件 958 行，当前主线 1035 行。 | 旧快照/页面实现不回灌；以当前整合后的 Snapshot / Resolver / field-level Ask AI 为准。 |
| `feat/ai-context-bazi-result-post-yijing-20261118` | 旧版 `test/bazi_contextual_result_entry_test.dart` 为 289 行；当前 master 同路径 471 行，新增字段级结果绑定、字段 Prompt 与 field-bound contextual assistant Widget 回归。 | 不合并旧结果入口测试或页面实现。 |
| `feat/ai-context-ziwuliuzhu-method-fields-post-yunqi-20261121` | 旧页面/测试分别为 906/297 行，当前 master 为 924/318 行；主线测试采用每个方法 Tab 独立 `PageStorageKey` 与当前列表 `Scrollable` 定位，再滚动到真实字段入口，避免旧分支使用跨 Tab 的首个 `ListView` finder。主线保留四种方法、`NOT_APPLICABLE`、错源/过期/篡改/未知路径 fail-closed 和返回滚动位置断言。 | 旧分支核心功能已由主线更严格实现覆盖；不 cherry-pick 旧页面或测试。 |
| `work/ai-contextual-ziwei-result-sample` | `assistant_message_metadata.dart` 与主线 blob 相同；主线 `ai_context_ref.dart`、Ziwei 页面、Prompt Builder 及相关测试分别扩展至 124、2308、1693、791 行，旧分支同文件更短；旧 Markdown 选择测试 52 行，主线同路径 350 行。 | 不整支合并旧 ContextRef / Prompt / Widget 代码，保留主线当前版本。 |
| `work/ai-capability-inventory` | 旧分支的 `docs/ai-capability-inventory.md` 与当前 master blob 完全一致；分支额外审计报告以 2026-11-15 旧基线为前提，不能作为当前运行时代码和 CI 的验收报告。 | 已吸收的盘点文档不重复合并；旧审计文件保留历史参考，不回灌旧基线结论。 |

### 74.1 本轮状态约束

- 本轮历史分支 compare / 逐文件审计仍不等于 58 个未匹配 refs 全部完成审计；未在 §71–74 中具体列明源码/测试核验的 refs 继续为 `NOT_REVIEWED`。
- 不批量删除历史 branch refs；不将旧分支 ahead commit 数量直接当作功能缺口。
- PR #416 专业版永久授权仍为 OPEN / DRAFT，当前处于独立开发批次；按用户要求不合并、不关闭、不修改，不计入本轮其他遗留项的关闭条件。


---

## 75. 2026-11-23 云气图 200% 字号绘制结果回归补强

- 历史分支 `test/yanji-yunqi-chart-text-scale-20261117` 的旧测试捕获五行图、五运图、六气图的 `RepaintBoundary` RGBA 像素，并断言 100% 与 200% TextScaler 的最终输出不同。
- 当前 master 同路径测试原先只断言对应 Painter 的 `shouldRepaint(normal)` 为 true；这能证明缩放状态变化会请求重绘，但不能单独证明最终像素已按字号变化。
- 当前生产 `lib/screens/yunqi_charts.dart` 已将 `MediaQuery.textScalerOf(context)` 传入三类 Painter / TextPainter，并在 `shouldRepaint` 比较 TextScaler；本次不修改生产 Painter 或计算数据。
- 本次只增强 Widget 回归：保留 `shouldRepaint` 断言，并增加实际 RepaintBoundary RGBA 像素差异断言，覆盖五行图、五运图、六气图。
- 该测试只能证明 Flutter 渲染输出随 TextScaler 改变；Find N2 真实屏幕阅读、200% 字号无裁切/无重叠仍为 `MISSING / LOCAL ONLY`。

---

## 76. 2026-11-23 Find N2 情境结果与字段快照真机矩阵补齐

- 第三轮清理旧 E4B 本地 AI 验收清单时，发现旧稿 §10.4–§10.7 曾定义 Dream 单条词条、Guansha 单次结果隐私、其他确定性工具结果/字段快照及跨上下文多轮 TRACE；当前主线的通用 GPU/CPU、多媒体、恢复、清除和 TRACE 步骤已保留，但这些情境结果类别此前没有在 Find N2 真机矩阵中各自建立独立场景 ID。
- 已逐项核对当前 master 生产入口与自动化测试：`dream_screen.dart` + `dream_contextual_result_entry_test.dart`（多候选只解释所选 DreamEntry、来源/快照与滚动恢复）；`guansha_screen.dart` + `guansha_contextual_result_entry_test.dart`（唯一城市、同一 Headless 执行对象、输入/设置变更后入口失效、儿童资料脱敏）；Bazi / Ziwei 结果与字段快照测试；YiJing / Meihua 结果快照与字段路径测试；Dosage 换算结果、ZiWuLiuZhu 四方法字段测试。
- 在 `docs/find-n2-real-device-acceptance.md` 新增 §N：Dream、Guansha、Bazi/Ziwei、YiJing/Meihua、Dosage/ZiWuLiuZhu 及跨结果多轮 TRACE 的独立设备场景；结果模板增加 N1–N6。只增加验收要求，不修改应用代码或测试门槛。
- 同步 `docs/find-n2-e4b-local-handover.md`，把 §N 加入真机交接执行顺序；期间 PR #424 已合并出生日期/时刻歧义拒绝保护，当前应用代码基线更新为 `8f5091c08f10743e7ef3322c86f50fc2e296fd78`。
- 本次文档是设备执行规范，不是设备结果。Dream/Guansha/结果字段、GPU/CPU 多轮和跨会话 TRACE 均保持 `MISSING / UNKNOWN / LOCAL ONLY`，不得将 Widget/Resolver 自动化测试替代实体 OPPO Find N2 证据。
- PR #424 已合并（merge SHA `8f5091c08f10743e7ef3322c86f50fc2e296fd78`）：Bazi、Guansha、Ziwei 自然语言入口现在收集并规范化全部出生日期/时刻候选；不同候选产生歧义标记，统一参数校验在 Headless 确定性引擎执行前拒绝；相同值不同格式去重。#422 因旧分支重复声明和 CI 失败关闭为 SUPERSEDED。PR #424 的 Fork license、Dart/Flutter 静态分析、全量 Flutter 回归、Android arm64 与 Native 单测均成功；条件性 Branch validation 为 SKIPPED，不计 PASS。
- 专业版授权 PR #416 继续保持 OPEN / DRAFT，仍在修改中；本轮不修改、不合并、不关闭授权协议、离线签发器、相关权属清单或任何 #416 文件。

---

## 77. 2026-11-23 第三轮无 PR 关联历史分支复核

- 本轮远端分支引用 480 个、PR 记录 424 条；按 branch head 对应关系统计，有 58 个非 master refs 没有 PR head 关联。未逐项读取完整文件/测试证据的 refs 仍为 `NOT_REVIEWED`；不批量合并或删除。
- `work/ai-capability-inventory`：该分支审计基线停留在 2026-11-10，仍记 24 个路由定义、0 个 Headless、端到端 TRACE MISSING；其 `docs/ai-capability-inventory-audit.md` 和 `docs/ai-trace-privacy-audit.md` 不存在于当前 master。当前 master 的 `docs/ai-capability-audit-report.md` 已演进到 2026-11-15 之后并记录 17 个 Headless、6 个 Page-only、结构化问诊内联、typed result/TRACE 进展。旧目录报告与现状相冲突，不回灌；保留旧分支为历史审计证据。
- `work/ai-contextual-ziwei-result-sample`：旧 `AiContextRef` 只有基础元数据模型，旧 `ContextualAiSheet` 只有简单弹层，旧 Ziwei 页面只覆盖整体结果。当前 master 已扩展为封闭 `AiContextKind`、metadata fail-closed 正规化、结果/字段快照、来源/规则版本/锚点校验、宽屏侧面板和会话存储作用域；Ziwei 已有整体结果及字段级入口。主线 `ai_context_prompt_builder_test.dart` 791 行，旧分支仅 103 行；不合并旧实现。
- `docs/ai-contextual-acceptance-ledger-20261117` 与 `docs/contextual-ask-ai-closeout-20261122` 相对当前 master 均没有文件差异（仅落后）；不产生新合并。
- `docs/ai-contextual-closeout-2026-11-22`、`docs/ai-contextual-final-device-handoff-20261121`：保留的 Find N2/E4B 场景已选择性整合到 #417 总交接清单、#413/#415/#423 的版本和设备矩阵文档；旧稿仍含 `1.11.30+8039` 等过期基线，不直接回灌。
- `docs/ai-interview-slot-bridge-closeout-2026-11-15`、`docs/ai-modernization-cloud-acceptance-closeout-2026-11-21`、`docs/ai-modernization-ledger-2026-11-15`：均为旧基线台账/产品边界增量，没有当前主线缺失的运行时代码；有效约束已在当前能力规范与后续执行台账中重写，不合并旧快照。
- `docs/yanji-editorial-phase-status-20261117`、`docs/yanji-editorial-plan-phase2-closeout-20261119`：当前主线 `docs/yanji-editorial-frontend-design-plan.md` 已增加 Phase 1–4 自动化完成状态、PR #337 等后续批次与真机 MISSING 边界；旧稿落后且只含较早阶段记录，不覆盖当前主线。
- `work/ai-trace-dispatch-headless-2026-11-12`：早期本地助手页面/测试改动已被当前 10,000+ 行生产助手页面、6,800+ 行页面回归及统一 TRACE/Headless 结果链路替代；不整支回灌。
- `work/ai-guansha-targeted-validation-20261121`：旧测试直接点击 SQLite FFI 偏好开关；当前主线已用 `tester.runAsync` 并等待 `SettingsRepository` 写入完成，稳定性实现更完整，不 cherry-pick。
- `work/yanji-editorial-phase3-aux`：比较 `lib/screens/diagnosis_history_screen.dart` 与 `lib/screens/saved_charts_screen.dart` 后，两个生产文件 blob 均与当前 master 完全一致；旧分支仅在两份 Widget 测试上有差异。主线 `diagnosis_history_editorial_layout_test.dart` 已覆盖浅/深主题，`saved_charts_editorial_layout_test.dart` 还增加深色主题、更完整的排盘入口及左滑删除验证，覆盖强于旧分支（旧测试分别 101/143 行，主线 105/171 行）。不 cherry-pick 旧测试，不改生产页面。
- 已核实的其余历史引用继续按 §72 的逐项处置；本节没有把仅执行 `master compare` 的 refs 自动提升为内容审计 PASS。

### 77.1 当前 PR 收尾边界

- PR #424 已合并，提交 `8f5091c08f10743e7ef3322c86f50fc2e296fd78`；PR #422 已关闭并标记 `SUPERSEDED`。
- PR #423 为 Find N2 情境结果/字段快照真机矩阵补充；仅修改验收文档，实机状态仍为 `MISSING / UNKNOWN / LOCAL ONLY`。
- PR #416 专业版授权保持 `OPEN / DRAFT` 且未修改；它仍在用户修改中，不纳入任何本轮合并批次。
---

## 78. 2026-11-23 无 PR 关联历史分支逐项审计与合并收尾

- 审计基线：`master` @ `63af6e20238767f0704bddea1f7867dcfb9bd40b`（PR #423 合并后）。
- 统计口径：远端 481 个 branch refs、425 条 PR 记录；按 `branch.name` 是否曾作为 `pull.head.ref` 统计，58 个 branch refs 没有 PR head 关联。按 HEAD SHA 匹配会把 PR 合并后继续前进的分支误计为未关联，因此不采用 SHA 口径。
- 审计方式：对 58 个 refs 分别执行 `master...branch` compare，逐项核对 ahead/behind、changed files 和候选代码/测试；对可能存在独立覆盖的 Native transcript、RedFlag、AI 数据清除、附件所有权、古籍入口、小六壬、历史恢复、折叠屏测试进一步读取主线和分支文件。没有把 ahead commit 数直接当成功能缺口。
- 处置结果：58 个历史 refs 均已形成明确处置；没有发现可整支合并的未吸收实现。本节不删除历史 refs、不改写历史分支，也不将旧分支覆盖主线。

| 历史分支 | 审计结论 / 处置 |
|---|---|
| `codex/assistant-diagnosis-actions` | 测试已被主线更完整的 assistant_history_resume_test 覆盖；旧测试对失败结果 transcript 的断言与主线脱敏约束冲突。 |
| `docs/ai-contextual-acceptance-ledger-20261117` | 仅落后于主线，无文件差异。 |
| `docs/ai-contextual-closeout-2026-11-22` | 历史关闭报告；有效 Find N2 内容已选择性进入当前交接文档及本轮 #423，不回灌旧基线。 |
| `docs/ai-contextual-final-device-handoff-20261121` | 旧版设备清单已由当前 E4B/Find N2 handover 取代；保留历史参考。 |
| `docs/ai-interview-slot-bridge-closeout-2026-11-15` | 旧能力审计与执行台账快照，不覆盖当前能力边界。 |
| `docs/ai-modernization-cloud-acceptance-closeout-2026-11-21` | 仅旧执行台账增量；当前台账已有后续批次和验收边界。 |
| `docs/ai-modernization-ledger-2026-11-15` | 旧执行台账快照，不回写旧状态。 |
| `docs/contextual-ai-closeout-20261122-final` | 24 个旧文档提交与当前主线分叉；仅选择性吸收仍有效的交接内容，不整支覆盖当前版本。 |
| `docs/contextual-ask-ai-closeout-20261122` | 仅落后于主线，无文件差异。 |
| `docs/yanji-editorial-phase-status-20261117` | 状态已整合进当前 yanji-editorial-frontend-design-plan，不回滚旧阶段状态。 |
| `docs/yanji-editorial-plan-phase2-closeout-20261119` | 当前设计计划包含后续 Phase 状态，旧稿无新增运行时缺口。 |
| `feat/ai-consultation-intake-from-chat-2026-11-15` | 旧版助手页面/Orchestrator/Native 调用链，主线后续实现已演进；不回灌旧调用逻辑。 |
| `feat/ai-context-bazi-chart-result-post-almanac-20261118` | 主线 Bazi Snapshot/Resolver/字段级入口和测试已扩展，旧版不回灌。 |
| `feat/ai-context-bazi-result-20261118` | 仅落后于主线，无文件差异。 |
| `feat/ai-context-bazi-result-post-yijing-20261118` | 旧 Bazi 页面、Resolver 与测试被主线更完整的字段快照/来源校验覆盖。 |
| `feat/ai-context-guansha-result-after-shousheng-20261120` | 关煞页面和结果快照链已在主线演进；旧分支不覆盖当前单次计算、城市及隐私约束。 |
| `feat/ai-context-xiaoliuren-result-20261118` | 主线已有 431 行页面、4610 行 Resolver 及 250 行情境结果回归；旧版不回灌。 |
| `feat/ai-context-yijing-result-20261118` | 仅落后于主线，无文件差异。 |
| `feat/ai-context-ziwuliuzhu-method-fields-post-yunqi-20261121` | 主线方法字段和测试更完整，含独立 Tab 滚动及 fail-closed 检查；不 cherry-pick。 |
| `feat/ai-context-ziwuliuzhu-method-fields-rebased-20261121` | 同一功能旧版重放，且带旧许可清单快照；不回灌。 |
| `feat/lixiangji-rebrand` | 旧品牌/产品身份变更与当前研纪身份不一致，不合并。 |
| `fix/ai-context-kind-enum-20261117` | 主线已采用封闭 AiContextKind 和更完整的 metadata fail-closed 校验。 |
| `fix/tcm-learning-simulation-boundary-2026-11-15` | 旧学习/模拟边界实现已被当前规则和安全文档演进取代；不能据此宣称红旗生产门禁完成。 |
| `integration` | 49 个旧集成提交、广泛代码和 Workflow 差异，远落后当前主线；禁止整支合并。 |
| `sync/upstream-acupoint-20261116` | 只有旧 upstream 同步台账；按手动上游同步政策处理，不自动合并。 |
| `sync/upstream-bencao-20261116` | 涉及大量本草讲稿资产；缺少逐篇来源、许可、重复和排除范围复核，不批量导入。 |
| `test/yanji-guansha-wiki-editorial-layout-20261117` | 仅落后于主线，无文件差异。 |
| `test/yanji-yunqi-chart-text-scale-20261117` | 主线已加入实际 RepaintBoundary 像素差异断言，旧测试不替换现有覆盖。 |
| `work/ai-capability-inventory` | 审计基线过时；当前 capability audit 和 execution ledger 已吸收后续架构及 Headless 进展。 |
| `work/ai-context-classic-entry-integration-20261118` | 旧 87 行测试被主线 135 行生产路由测试覆盖，主线验证实际问 AI、字段锚点、所选文本及返回路径。 |
| `work/ai-contextual-ziwei-result-sample` | 旧 AiContextRef/弹层/紫微整体结果实现已被主线字段级快照、来源校验及宽屏面板取代。 |
| `work/ai-data-clear-audit` | 清除代码、附件所有权和 Native cache/TRACE 协调已在主线实现；剩余混合 SQLite 备份与 Find N2 强停重启证据，不回灌旧实现。 |
| `work/ai-guansha-targeted-validation-20261121` | 主线测试已改为 runAsync 并等待 SQLite 偏好写入完成，旧测试可能留下异步事务超时。 |
| `work/ai-managed-attachments-2026-11-11` | 主线 LocalAiAttachmentStore 测试更完整，明确保留非 AI 临时文件、嵌套旧录音及原始来源文件。 |
| `work/ai-p0-multiturn` | 旧多轮静态审计快照已被主线 docs/local-ai-multiturn-audit 更新；设备 GPU/CPU 和生命周期仍为 UNKNOWN。 |
| `work/ai-p0-transcript-rehydration-v2` | Native completed-turn transcript replay、LocalAiConversationHistoryPolicy 和 Kotlin 回归已存在于主线；失败中的请求仍不自动重放。 |
| `work/ai-redflag-gate` | 2026-11-10 旧 TRACE/红旗审计快照已过时；当前 red-flag entrypoint audit 仍明确标记生产 detector/全入口拦截 MISSING。 |
| `work/ai-redflag-policy` | 历史临床红旗策略分支；2026-11-15 产品范围已排除临床 detector、医学审核和全入口拦截，状态 SUPERSEDED / NOT IN SCOPE。 |
| `work/ai-retrieval-golden` | 黄金检索实测数据仍 UNKNOWN；旧规范不含已锁定的真实命中快照，不回灌旧基线。 |
| `work/ai-retrieval-golden-snapshot` | 测试只比较同一运行内两次结果并输出临时 CI artifact，没有跨提交固定 golden fixture，不能作为回归基线。 |
| `work/ai-saved-charts-headless-2026-11-14` | 旧 AssistantToolRouter 和助手页面实现已被主线结果快照与统一执行链取代。 |
| `work/ai-shousheng-headless-contract-2026-11-14` | 受生债执行器/结果来源约束已在主线继续演进，不回灌旧实现。 |
| `work/ai-trace-audit` | TRACE 隐私审计基于 2026-11-10，结论“无端到端 TRACE”已过时；当前 TRACE 已覆盖多个阶段，但设备全链路仍 MISSING。 |
| `work/ai-trace-dispatch-headless-2026-11-12` | 旧助手页面/测试已被当前大版本生产调用链及 TRACE 阶段实现取代。 |
| `work/ai-version-doc-consistency` | 旧 README/版本一致性增量基于旧基线；不覆盖当前应用版本与主线文件。 |
| `work/ai-yijing-headless-2026-11-14` | 旧易经 Headless 执行器与回传链被当前方法级快照、字段解释和多方法回归取代。 |
| `work/assistant-result-action-regressions` | 旧历史恢复测试少于主线；其把 FAILED 工具状态/参数放入 Native transcript 的断言与当前脱敏边界冲突。 |
| `work/bazi-headless-dialog-2026-11-13` | 旧 Bazi Router/Executor 与 Widget 测试已由主线参数校验、实际结果快照和情境入口覆盖。 |
| `work/dosage-units-headless-2026-11-14` | 旧剂量换算 Headless 链被主线确定性转换及结果来源/快照链取代。 |
| `work/guansha-headless-in-chat-2026-11-14` | 旧关煞工具与助手路由实现已由主线唯一城市、单次计算和儿童资料脱敏实现取代。 |
| `work/medical-cases-headless-in-chat-2026-11-14` | 仅落后于主线，无文件差异。 |
| `work/p4-huangdi-siji-headless-2026-11-13` | huangdi_siji_tool_executor_test.dart 与主线 blob SHA 完全一致，测试已吸收。 |
| `work/yanji-editorial-phase3-aux` | 旧页面布局/测试已在 §74/§77 核验；主线覆盖浅深主题、不同宽度和更完整交互，不移植旧测试。 |
| `work/yanji-editorial-phase3-tools` | 新增测试断言旧版 Card 结构；当前生产页已改为 Material + InkWell，不存在相同 Card 树，直接 cherry-pick 会产生过时断言。 |
| `work/yanji-guansha-wiki-editorial-20261117` | 旧关煞百科页面和版式测试已被主线后续编辑型布局及现有 UI 约束取代。 |
| `work/yanji-phase2-remaining-half-fold-routes-20261119` | 当前同路径折叠屏测试比该分支更完整；不回灌旧测试。 |
| `work/yanji-phase2-remaining-half-fold-routes-post-doc-20261119` | 当前同路径测试覆盖更完整；该分支不构成未合并功能。 |
| `work/ziwei-live-posture-transition` | 当前紫微布局测试比该分支多覆盖屏区锚定、状态恢复及 200% 字号等场景；不回灌旧测试。 |

### 78.1 本轮合并与冻结边界

- PR #423 已于 2026-11-23 合并，方式为 squash，merge commit：`63af6e20238767f0704bddea1f7867dcfb9bd40b`。只增加 Find N2 情境结果/字段快照真机验收矩阵和交接文档，不修改业务代码；真机 N1–N6 仍为 `MISSING / UNKNOWN / LOCAL ONLY`。
- PR #416（`feature/pro-license-batch-1`）保持 OPEN / DRAFT，head `fa211477171485b4204a3a49dbde775ed3f1daa6`；本轮完全未修改、不合并、不关闭，不把它纳入其他遗留工作的关闭条件。
- #423 head 对应的 Fork license boundary、Flutter regression、Android arm64 CI 均成功；Branch validation 为 `SKIPPED`，不计 PASS。合并后 master push 的 `Flutter Quality Gate` 与 `Flutter tests` 已触发，结果须以对应 master SHA 的 workflow 完成为准。

### 78.2 仍未关闭的真实验收门槛

- **A Native 多轮：`PARTIAL / DEVICE UNKNOWN`。** 主线已有 completed-turn transcript replay、成功轮次策略及自动化测试；Find N2 GPU/CPU 至少 20 轮、图片/语音、Activity recreation、进程重启、`state:7` 根因仍需设备证据。
- **B 临床红旗 detector：`SUPERSEDED / NOT IN SCOPE`。** 研纪是中医学习辅助工具，不建设临床分诊 detector、医学审核门禁或 Flutter/Native 全入口拦截；不再将这些材料列为发布阻塞。一般性急重症求助提示保留，通用输入/参数校验仍须执行。
- **E AI 数据清除：`PARTIAL / DEVICE UNKNOWN`。** 主线已有 SQLite AI 表事务、AI 专属附件目录、Native runtime cache/TRACE coordinator 和 UI；混合 SQLite 备份边界、旧共享图片归属、Find N2 强停/重启后不可恢复仍未证明。
- **F TRACE：`PARTIAL / DEVICE UNKNOWN`。** 主线已有多阶段 TRACE 和脱敏/默认关闭约束；失败/恢复/持久化完整关联及 Find N2 全场景真实 TRACE 仍需验收。
- **Find N2 设备验收：`MISSING`。** #423 只补齐场景，不把 CI/Widget 测试升级为真机 PASS。

- 本轮没有为了增加合并数量而 cherry-pick 旧测试、旧业务实现或旧上游知识资产。未完成的设备验收与数据保护事项按实际证据记录为 `LOCAL ONLY / MISSING / UNKNOWN`；临床 detector、医学审核和临床红旗门禁已退出项目范围，不得列为 MISSING、RELEASE BLOCKED 或发布条件。


---

## 79. 研纪专业版授权架构约束登记（2026-11-23）

- 权威设计依据：[研纪专业版架构约束（v1.2）](pro-edition-architecture-constraints.md)。所有后续专业版授权设计、协议修订、实现、测试、PR 评审和发布验收，必须先读取本文并引用对应章节。
- v1.2 冻结的核心边界包括：跨不同 capability 的 AI 自动编排才受 `ai_advanced` 门禁；单一能力自动调用、重复步骤、`structured_diagnosis` 单独执行及手动工具操作保持免费；F0 行为不变重构与 F1 授权接入分离；唯一 `HeadlessToolDispatcher`；显式 `InvocationOrigin`；完整计划在业务副作用前授权；`ContextResolutionGateway` 统一保护情境上下文新建和后续轮次；异步 `FeatureAuthorizer`；Android Keystore get-only/create 分离；`noBackupFilesDir` 单 Token 原子存储；主数据库保持 v7；Feature 交集授权；显式 `protocolRevision`；Key Ring 注入、轮换及 Release fail-closed。
- PR #425 是该架构文件和许可清单登记的文档交付 PR。合并前，后续实现只可将其作为待合并规范分支引用；不得把文档存在描述为授权功能已落地。
- PR #416 的 v1.1 授权协议评审稿与 v1.2 发生冲突时，必须先统一协议文本和测试向量；不能让两套互相矛盾的存储、request nonce、签名输入或修订号规则并存。PR #416 当前 OPEN / DRAFT 状态独立保留；本登记不代表修改、批准或合并该 PR。
- 本节只建立强制规范入口。授权模块、Android Keystore、Feature 门禁、Find N2 真机运行和 Release 发行信任锚是否完成，分别以实际源码、自动化、CI 和设备/发行证据判断；无证据项继续保持 `MISSING / UNKNOWN`。


---

## 80. F0：Headless 执行与结果/导航边界（2026-11-23）

- 本批从真实 Headless 调用链抽取无 UI 依赖的 `HeadlessToolDispatcher`。Screen 保留确定性参数收集/校验、TRACE、消息/数据库持久化、解释和 UI 状态；Dispatcher 只负责调用注册的确定性 Executor，不持有 BuildContext、导航或持久化职责。
- **F0-1 PASS / PR #427 已合并**（merge SHA `a8ba02ab4dfc1cf9070043e60dc704b7eb704929`）：Headless 执行调用集中；Exactly-once、参数透传、sync/async、Page-only 拒绝和异常透传测试已加入。
- **F0-2a PASS / PR #442 已合并**（merge SHA `396a9cc314994a7da813265706d0fb5441b3fd54`）：Router 元数据与执行注册分离；18 个 tool-id → Executor 注册集中到 Dispatcher；Screen/Orchestrator 通过 `hasExecutor(tool.id)` 查询能力。PR #442 最终 HEAD `eaa80ca93cec18ae47d59536464abba004e38dd8` 的 Fork license boundary、Flutter 全量回归、Android arm64 CI APK 与 Native JVM 单测 PASS；Branch validation 为 SKIPPED，不计 PASS。PR #440 已由 #442 替代关闭。
- **F0-2b PASS / PR #444 已合并**（PR merge SHA `049d5c27f75a9a66c4039a04f97775e659720aa2`；最终 PR HEAD `1b711e33da956303396b98bfff90667612e95869`）：16 个 Executor 实现抽取至对应 `*_tool_service.dart`；兼容 Executor 库保留；Screen、Orchestrator、Resolver、PromptBuilder 和结果上下文构建迁移到 Service 或 Dispatcher；Dispatcher 是唯一生产 Executor 库导入边界；两个同步适配器使用 fail-closed sync dispatch，保留玉匣记设备本机时钟输入。Analyzer AST 在整个 `lib/` 上检查相对/包导入、导出、别名和条件 URI，并检查 Dispatcher 不导入 Flutter、不引用 UI 符号。Fork license boundary、Flutter 全量回归、Android arm64 CI APK/Native JVM 均 PASS；Branch validation 为 SKIPPED，不计 PASS。16 个 Service 文件及工具审计配置已登记 DEP5 和 Fork 双份清单，权利证据仍为 `OWNERSHIP_EVIDENCE_REQUIRED`。
- **F0-3 PASS / PR #446 已合并**（merge SHA `f33731c0c715eaf08a3a7054e15ac58c10925316`；最终 PR HEAD `4b471bc9e33ffe5e084b805a2bbd46ed88d1943b`）：Headless 结果校验、参数匹配、追问意图、结果展示文本和解释提示抽离至无 UI 依赖的 `HeadlessToolResultHandler`；页面结果统一规范化；导航由防御性复制/不可变的 `AssistantToolNavigationIntent` 承载；Screen 继续拥有 Navigator、会话状态、TRACE 和持久化。修复真实换行输出并增加换行与构造器防御性不可变测试。该精确 HEAD 的 Fork license boundary、Flutter 全量回归、Android arm64 CI APK/Native JVM 均 PASS；Branch validation 为 SKIPPED，不计 PASS。
- **F0 总体：PASS / 云端代码切片全部合并。** PR #444/#446 的完整自动验收证据按各自精确 HEAD 记录；不得把 Branch validation 的 SKIPPED 写成 PASS。合并提交 `f33731c0c715eaf08a3a7054e15ac58c10925316` 是当前 F0-3 集成基线。
- Find N2 / E4B 真实设备验收仍为 **LOCAL ONLY / MISSING**，按 §86 统一留到最终本地交接；CI APK、JVM 单测、Flutter Mock Channel 不能代替设备证据。
- F0 不包含 `FeatureAuthorizer`、`InvocationOrigin` 生产接线、完整执行计划副作用前预授权或 `ContextResolutionGateway`；这些属于 F1/G 的独立批次。F0 完成不代表专业版收费/激活功能已投入生产。

## 81. F1 前置契约：执行计划与业务能力标识（2026-11-23）

- 新增不可变 `ToolExecutionPlan` / `ToolExecutionStep` 模型，明确 `planId`、必填 `InvocationOrigin`、工具 ID、业务能力 `capabilityId` 和参数快照；构造时复制并封闭参数与步骤集合。
- `requiresAdvancedAi` 仅在 `origin == aiDispatch` 且计划包含至少两个不同 `capabilityId` 时成立；同一能力重复调用不计为跨工具计划；用户手动执行多能力计划不触发 `ai_advanced`；`structured_diagnosis` 单独执行保持免费。
- `AssistantToolDefinition` 已为当前注册工具明确声明稳定的 `capabilityId`，当前初始映射按工具 ID 一对一建立；将来若多个工具属于同一业务能力，应显式共享同一 capability ID，而不是按工具调用数计费。
- 本批只建立执行计划和注册元数据契约，**尚未**将所有实际 Headless 调度路径改造成先形成完整计划、再在第一个业务副作用前统一授权。生产计划聚合、调度器接线、授权前无副作用回归仍是 F1 后续必做项。
- 自动化覆盖计划来源、不同/相同能力计数、手动多能力免费、问诊单能力免费和不可变参数快照；PR #428 已合并至 master（`93940d485ab3e2e6bf81a11fd2a4ff2d05858980`）。该 PR 的条件性 Branch validation 为 SKIPPED，不计 PASS。


---

## 82. FeatureAuthorizer 异步查询契约（2026-11-23）

- 新增注入式 `FeatureAuthorizer.authorize(featureId)` 异步接口；决策明确区分 `allowed`、`denied`、`temporarilyUnavailable`，避免将初始化超时/存储暂不可用误判为永久未授权。
- 稳定错误原因覆盖初始化超时、存储损坏/不可用、未知发行者、签名无效、修订不支持、设备不匹配、密钥缺失/失效、Keystore 暂不可用和 Provider 错误；`unsupportedFeatureClaim` 只作为诊断项，不因此拒绝整份合法 Token。
- 当前切片只有接口/数据契约和 Fake 注入测试；尚无 EntitlementService、共享初始化 Future、2 秒有界等待、TokenStore、Android KeyStore Bridge、内存快照或 UI 状态发布。
- PR #429 已于 2026-11-23 合并至 master（`065189dd135ec1142d10bad1347a1c9ff6a2dd6f`）；当前仍只有异步接口/数据契约，生产 EntitlementService 和门禁接线尚未完成。
- 生产授权接入仍必须遵守 v1.2 §7：超时返回暂时不可用、不持久化临时拒绝，基础免费功能继续可用；不得用全局静态门禁替代依赖注入。


### 78.3 本轮专业版授权与情境网关工程状态（2026-11-24 已合并）

- **F1 Headless 整计划预授权契约：PASS / PR #448 已合并。** Merge SHA：`5313a0b2e7813760845d85cdd8f3b36b1a2b808e`。计划级授权在第一个 Executor 副作用之前完成；跨 capability 的 AI 计划拒绝或授权暂不可用时保持零副作用。相同 capability 多步骤和手动多能力操作按 v1.2 规则免费。
- **F1 生产多工具计划聚合与结果持久化：PASS / PR #454 已合并。** 精确 HEAD：`73ec01cf539b6472c8cbc9b03375b8a0f101ed65`；Merge SHA：`6cdd78a3d6bf0a2f39d8fa5feb1e9b8b6c42ef9a`。模型只提供 2–3 个有界、互不重复的 tool ID；参数由 App 根据原始用户文本确定性提取并逐步预检；计划统一授权后执行，逐步结果、来源、TRACE 和持久化均保留。跨工具依赖、动态变量绑定和超过 3 步的工作流不在当前能力范围内，必须澄清。
- **G1 ContextResolutionGateway 契约及生产入口：PASS / PR #449、#450、#456 已合并。** #449 merge SHA：`1de63c1eed515a484e0f1321ecd3ddeb0eaa178a`；#450 merge SHA：`e072f7bcb8918eb6f38437f39808a5a0ce1245d2`；#456 精确 HEAD：`7fdfb062d56a619d37cc39d41c48dc7e7dbf22f1`，merge SHA：`3db234669c47ae36487a5c1099edd42af6767b6b`。新会话、历史恢复、连续轮次发送前重新解析/授权，以及 17 个工具结果/字段页面和 7 个知识入口均走统一 Gateway；没有把直接 resolver 调用作为生产旁路。
- **G2 Production Release Key Ring 与主应用注入：软件实现 PASS / 正式发行 BLOCKED。** PR #453 精确 HEAD：`305731c539886f7306d567340f0ca1fcc493a53e`；merge SHA：`304fd10c03a5fa6c9eabac88d282fa7de3ed76d4`。唯一配置名为 `YANJI_LICENSE_KEY_RING`，Key Ring 只含公开 Ed25519 issuer key；无效/缺失配置 fail-closed，不阻断免费启动。正式发行者公钥仍未获核验，故不能完成真实客户 Token 验签或正式 Release 发布；禁止用测试发行者、公钥或私钥替代。
- **G3 激活、Token 替换与授权状态 UI：PASS / PR #455 已合并。** 精确 HEAD：`c17b8bdbad104d3514f164496030e053fce91cf6`；merge SHA：`1717b36ba0c2359a1526e22d23f75befacd80628`。设置页提供授权状态、显式生成 YANJIR1 设备申请、粘贴并验证 YANJI1 Token；设备密钥仅在显式激活动作时创建，既有密钥不自动替换；Token 权益减少须二次确认，验证/存储失败不主动删除旧 Token。
- **Android AtomicFile 崩溃恢复：PASS / PR #458 已合并。** PR #458 精确 HEAD：`caf45ed1a7a7781e93849c6df4c1694dc3daf042`；merge SHA：`041a98e11b56510e9b9286defc54ba6a8ddbb6bd`。修复先由 AtomicFile 恢复备份、再判定主文件缺失的顺序，避免在可恢复备份存在时误报 key/token storage missing。
- **城市选择器 Widget 测试隔离：PASS / PR #459 已合并。** PR #459 精确 HEAD：`e4778f0551b01df3f77cc9b935054b8e324757ec`；merge SHA：`5e7083ba18952d86d0a573009e8cca25ab2bdcb2`。测试使用独立临时数据库并清理资源；许可清单和 `.reuse/dep5` 同步更新。
- 上述 #453、#456、#455、#458、#459 的对应精确 HEAD Fork license boundary、Flutter regression、Android arm64/JVM 验收均有 SUCCESS 记录；#455 的 Flutter run 为 `45341358916`、Fork license run 为 `45341358814`。条件性 Branch validation job 为 SKIPPED，不计为 PASS。每一项仍以对应 HEAD 的实际 workflow/job 结果为准。
- **PR #416：OPEN / DRAFT / UNTOUCHED。** 当前 head `fa211477171485b4204a3a49dbde775ed3f1daa6`；本轮未修改、未重基线、未合并或关闭。
- **Find N2 设备验收：LOCAL ONLY / MISSING / UNKNOWN。** 真实 Android Keystore/StrongBox、AtomicFile 运行时故障恢复、原签名 APK 原位升级、E4B GPU/CPU 多轮、Activity/进程恢复仍由本地实机完成。JVM、Flutter Mock Channel 和 CI Debug APK 不等于实机 PASS。

---

### 78.4 G2：Release Key Ring 配置门禁与主应用授权注入（2026-11-24 已合并）

- PR #453 已合并，精确 HEAD `305731c539886f7306d567340f0ca1fcc493a53e`，merge SHA `304fd10c03a5fa6c9eabac88d282fa7de3ed76d4`。该 HEAD 的 Fork license boundary run `45306182606` 和 Flutter tests run `45306182662` 均 SUCCESS；其中 Flutter workflow 的 Android arm64 CI APK 和 Native JVM job `138153697854` 亦 SUCCESS；Branch validation 为 SKIPPED，不计 PASS。
- `LicenseKeyRingFactory` 从唯一 Dart define `YANJI_LICENSE_KEY_RING` 严格解析仅含公开 Ed25519 issuer key 的 JSON；校验根对象、字段、issuer ID、状态、规范 Base64URL、32 字节长度及重复 ID。配置缺失/无效时使用空 Key Ring，授权 fail-closed，但免费应用仍可启动。
- 主应用注入 `EntitlementService` / `LicenseVerifier`，在 `runApp()` 前启动有界异步初始化，不阻塞免费 UI；启动、无 Token、后台授权检查不会自动创建设备密钥。
- Android Release Gradle 门禁解析实际 Flutter `dart-defines`，要求非空且至少有 active/standby 生产信任锚，并拒绝已知测试 issuer ID/测试向量公钥；正式 Android signing identity 校验独立保留。Release trust workflow 使用 `YANJI_LICENSE_KEY_RING` Secret，构建仅用于扫描的 CI 产物并扫描源码/最终 APK，不把临时 CI 签名 APK 作为产品发布包。
- **正式发行信任锚：MISSING / RELEASE BLOCKED。** 当前仓库没有可核验的正式发行方公钥来源及交付凭证；本轮工具权限也不能读取 GitHub Actions Secret 的实际值。因此不能断言仓库 Secret 已正确配置，也不能执行真实客户 Token 验签或正式 Release 发布。取得发行方公钥后，须核对其来源、key ID、状态、离线私钥保管/恢复方案，再配置 GitHub Secret 与本地 Release define。禁止生成假生产密钥、禁止使用测试向量替代、禁止把发行私钥打入 App/Release。
- 激活 UI 已由 PR #455 单独并入；客户端只负责生成设备签名申请和验证/安装发行方返回的完整 Token，不包含发行私钥，也不提供发行服务器或自动签发服务。离线发行仍按 v1.2 协议及发行端流程执行。
- Find N2 Keystore/StrongBox、AtomicFile 实际故障恢复、原签名 APK 原位升级和设备级授权刷新仍为 LOCAL ONLY / UNKNOWN；Android CI 和 JVM 测试不能替代真机证据。


## 83. 专业版离线授权协议 v1.2 云端实现（2026-11-23）

- 协议 v1.2 已由 PR #433 合并至 master，merge SHA `604ac9258f479514bb0b9ea1d5cdde18215b103e`；Dart Payload/Verifier、Python Issuer 和跨语言测试向量以架构约束 v1.2 为唯一实现，不修改 PR #416 的 Draft 分支。
- Token 使用 `protocol_revision`、`device_public_key_sha256`、`request_id` 和 Ed25519 JCS 域签名；客户端不保存 pending request，不匹配 request nonce/hash；Nonce/hash 只用于发行端数据库唯一约束、幂等和审计。
- 客户端区分 known / protocol-allowed / enforced Feature；发行端按 revision 限定 issuable Feature。首期只有 `ai_advanced` 和 `contextual_assistant` 可签发，不能通过调用参数或 CLI 扩大签发范围。
- Python Issuer 校验 YANJIR1 的 P-256 ECDSA 设备申请、SPKI 曲线/规范编码和指纹；SQLite 事务记录订单、多次签发、request 唯一约束、reissue 关系和审计事件。私钥加密保存于仓库外，测试向量私钥不进入 Release Key Ring。
- Issuer 本地 Key Ring 支持 `active`、`standby`、`retired`、`revoked`、`compromised` 五种状态；只有 `active` 可用于新签发，其他状态保留轮换/历史/吊销含义。
- PR #433 合并前的最终 HEAD `14c2cf226c9591729a568393262e368100939d67` 已通过 Fork license、Flutter 全量回归、Python Issuer 单测和 Android arm64 APK/Native 单测；当前唯一协议实现是 master 上的合并提交 `604ac9258f479514bb0b9ea1d5cdde18215b103e`。
- 本切片**不代表** Android Keystore Plugin、Dart Platform Bridge、TokenStore、EntitlementService、生产 Key Ring、FeatureAuthorizer 生产接线、Dispatcher 副作用前授权、ContextResolutionGateway、激活 UI 或 Find N2 设备验收已完成。
- PR #432 已按本节标记 SUPERSEDED 并关闭；PR #416 继续保持 OPEN / DRAFT，未修改、未关闭、未合并。

## 84. 专业版 Android Keystore Plugin v1.2 云端实现（2026-11-23）

- Android 原生批次最初从 master `065189dd135ec1142d10bad1347a1c9ff6a2dd6f` 独立开发；协议 PR #433 合并后重基线为 `604ac9258f479514bb0b9ea1d5cdde18215b103e`，最终由 PR #437 合并（merge SHA `a44ca2d7db064ce52d218429e6e59770e9dd6f79`）。不修改 PR #416。
- 新增独立 `LicensePlugin` / `LicenseKeystore` / `LicenseKeystorePolicy`；MainActivity 只负责注册插件，不承载授权业务逻辑。插件通过独立 MethodChannel 暴露 get-only 读取、用户主动创建、申请签名和本地私钥可用性检查。
- 设备密钥为 Android Keystore P-256 / secp256r1，ECDSA SHA-256，SPKI DER 输出和 SHA-256 Base64URL 指纹；读取、签名和挑战检查均不自动创建密钥。已存在 alias 时显式拒绝重建，不覆盖现有私钥。
- API 28+ 优先尝试 StrongBox；仅捕获 `StrongBoxUnavailableException` 时清理本次创建产生的部分 alias 并回退 TEE，不把一般 Provider/Keystore 错误误判为 StrongBox 不可用。API 31+ 按 KeyInfo 安全级别映射；API 24–30 无法区分 TEE/StrongBox 时硬件密钥报告 UNKNOWN。
- 已新增纯策略单元测试，覆盖 StrongBox API 门槛、安全级别映射、申请 Payload 段格式和 Token 外层格式/大小限制。Android Keystore Provider 的真实设备行为、StrongBox 是否可用、密钥升级/恢复/失效行为仍是 LOCAL ONLY / MISSING，不能由 JVM/CI 单测宣称通过。
- 新增 `LicenseTokenStore`，路径固定为 `context.noBackupFilesDir/yanji_license/active_license.token`，使用 Android `AtomicFile`；只保存单份完整 Token，不触碰主数据库 v7，也不保存 is_pro/Feature 快照。MethodChannel 通过 `readLicenseToken` 与 `writeLicenseTokenAfterVerification` 暴露原语；调用者必须先完成签名、协议、Feature 和设备指纹验证。实际原子失败保留旧文件的 Android 运行时行为仍待设备/平台测试。
- PR #437 最终 HEAD 的 Fork license boundary、Flutter 全量回归、Android arm64 CI APK 和 Native JVM 单测均 PASS；Branch validation 为 SKIPPED，不计 PASS。Find N2 KeyStore/StrongBox/AtomicFile 真机行为仍 LOCAL ONLY / MISSING。D 的 Dart Platform Bridge/EntitlementService 已形成 PR #438，当前 CI 仍在全量回归；FeatureGate、激活 UI、生产发行者 Key Ring、后台 FlutterEngine 注册证明仍未完成。

## 85. D：TokenStore 平台桥接与异步 EntitlementService（2026-11-23）

- 当前集成基线为 master @ `396a9cc314994a7da813265706d0fb5441b3fd54`，已包含协议 PR #433、Android Keystore/AtomicFile PR #437、Dart Bridge/EntitlementService PR #438 与 F0-2a PR #442；复用 §82 的 `FeatureAuthorizer`，新增 Dart `LicensePlatform` MethodChannel adapter 和可注入 `EntitlementService`，不依赖 UI 或全局静态门禁。
- Bridge 使用与 C 批次 PR #437 一致的 Channel `com.nihaisha.nihaisha_app/licensing` 和方法：`readLicenseToken`、`writeLicenseTokenAfterVerification`、`deleteLicenseToken`、`getDeviceKey`、`createDeviceKeyForActivation`、`signActivationRequest`、`checkPrivateKeyUsability`；设备密钥响应字段使用 `publicKeySpkiBase64Url`、`publicKeySha256`、`securityLevel`、`strongBoxFallback`。
- `EntitlementService` 采用共享初始化 Future、2 秒有界等待和不可变快照；超时为 `temporarilyUnavailable/initializationTimeout`，不将其持久化为永久拒绝；一次初始化完成后使用当前进程快照，显式 `refresh` 才重新读取并验签。
- 没有 Token 时报告 `unlicensed`，不访问、不创建设备密钥；有 Token 时仅 get-only 读取密钥，并核验本地挑战返回的公钥指纹与读取结果一致，再由注入的 `LicenseVerifier` 验签。密钥缺失/失效不会自动重建。
- Token 替换在写入前完成验签、设备绑定与权益差异比较；降低 Feature 必须显式传入确认标记，返回即将失去的 Feature 集合；写入后从平台重新读取并验签，失败时恢复原 Token 或删除本次新写入文件。
- 测试包括真实 v1.2 测试向量、无 Token/缺密钥/未知发行者、存储损坏与暂时不可用、并发初始化、2 秒超时、完成后初始化缓存、挑战指纹不一致、无效 Token 不覆盖、原子替换重读、降低权益二次确认，以及 MethodChannel 字段/方法/错误映射。
- D 批次已由 PR #438 合并至 master（merge SHA `8c645a29511a10da319aeb6aad6418371f04a018`）。PR #438 最终 HEAD `4ac79770ab40c7e0f9a064f0565d3c5e06ee77ce` 的 Fork license boundary、Flutter 全量回归和 Android arm64 CI APK/Native JVM 单测均 PASS；Branch validation 为 SKIPPED，不计 PASS。Mock Channel/CI 仍不证明 Find N2 的 KeyStore、StrongBox 或 AtomicFile 真机行为。不得把 Mock Channel、JVM、CI 结果表述为 Find N2 KeyStore / AtomicFile / StrongBox 已验证。激活 UI、生产 Key Ring Release 装配、F1/G 门禁和后台 FlutterEngine 仍是独立批次。显式 refresh 在初始化 Future 未完成时会 supersede 旧请求；新增回归覆盖该竞态。

## 86. 2026-11-23 产品范围纠偏与 Find N2 最终本地交接

- 当前产品定位以 `docs/product-positioning-and-boundaries.md` 为准：研纪是中医学习辅助工具，不是临床诊断、分诊或医疗决策系统。
- §78.2 中临床 RedFlag detector、医学审核、全入口拦截的旧阻塞项已标记 `SUPERSEDED / NOT IN SCOPE`。旧历史审计数据保留为历史记录，不再转成当前待办。
- 按产品定位 §4.3，可保留固定、简明的急重症求助提示；它只是一般求助提醒，不是临床 detector、风险分级或阻断条件。现有免责声明、输入类型检查、参数校验和确定性业务执行校验不得与临床 detector 混称。
- **历史口径，已被后续实现取代：** 当时曾记录 `RedFlagGate` / `RedFlagPreflight` 未启用骨架及 `requiresMedicalSafetyPreflight()` 固定返回 false。PR #576 已从 Flutter 与 Android 生产调用链删除相关 Gate/Preflight、Native boundary 和专用测试夹具；当前主线不保留该临床门禁骨架，也不规划未来启用或医学审核。以本台账 §120 和 `docs/product-positioning-and-boundaries.md` 为当前口径。
- Find N2 / E4B 真机验收统一后置到云端代码、文档、许可和 CI 收尾之后。设备未执行项保持 `LOCAL ONLY / MISSING`，不阻塞无关云端 PR。
- 本地授权验收至少覆盖：无 Token 启动不创建设备密钥；显式激活才创建 P-256 Key；普通读取为 get-only；StrongBox 不可用时记录 TEE fallback；本地挑战签名与公钥指纹一致；AtomicFile Token 写入后重读验签；损坏/失效 Token 不授予权益；同签名原位升级保留数据库与用户数据。
- 禁止将 JVM 单测、Flutter Mock Channel、Android arm64 CI APK 描述为 Find N2 真机 KeyStore / StrongBox / AtomicFile 已通过。设备证据由本地执行者最后补齐。


## 87. F1 生产多工具计划聚合与结果持久化（2026-11-24 已合并）

- **最终状态：PASS / PR #454 已合并。** 实现从独立分支 `feature/f1-multi-tool-plan-intent-20261123` 完成开发，经 PR #454 集成；精确 HEAD `73ec01cf539b6472c8cbc9b03375b8a0f101ed65`，merge SHA `6cdd78a3d6bf0a2f39d8fa5feb1e9b8b6c42ef9a`。旧分支不再是未合并交付项。
- **有界意图协议：** `LocalAiIntentResolution` 只接受 2–3 个不重复工具 ID；模型不得提交参数、能力 ID 或额外字段，所有工具 ID 必须来自本轮 Orchestrator 的候选集合。
- **确定性预检：** `AssistantToolExecutionPlanBuilder` 将工具 ID 映射到 App 注册表；能力 ID 来自注册表；参数由 `AssistantConversationOrchestrator.argumentsFor(tool, 原始用户文本)` 确定性提取。全部步骤需完成注册、来源、参数与 `validateAgainst` 校验后才生成计划。
- **统一授权和执行：** 完整的 `ToolExecutionPlan(origin: aiDispatch, planId: traceId)` 一次性交给 `HeadlessToolDispatcher.executePlan`；跨至少两个不同 capability 的 AI 计划在任何 Executor 副作用前统一申请 `ai_advanced` 授权。拒绝/暂时不可用/任一步骤预检失败均不得产生业务副作用。相同 capability 多步骤、手动多能力调用保持免费；Page-only 或无 Executor 工具在执行前拒绝。
- **结果、TRACE 与持久化：** `HeadlessToolPlanResultHandler` 逐步校验结果身份、实际参数、状态和来源；完整成功、部分失败、未执行步骤和结果契约失败分别呈现。部分或无效结果不自动汇总。每步元数据保留 toolId、capabilityId、标题、状态、参数快照和来源 ID；TRACE 记录预检、执行、结果校验和计划耗时。
- **自动验收：** PR #454 精确 HEAD 的 Flutter 全量回归、Dart/Flutter 静态分析、Android arm64 APK/Native JVM 和 Fork license boundary 均 SUCCESS；Branch validation 独立 job 为 SKIPPED，不单独计 PASS。
- **能力边界：** 当前仅支持从同一原始用户文本独立确定参数的工具步骤；不支持前一步结果注入下一步、跨工具数据依赖、动态变量绑定或超过 3 步的工作流。遇到依赖或歧义必须澄清，不得自动执行。
- Find N2 真机模型的多轮行为与真实 TRACE 仍为 LOCAL ONLY / UNKNOWN；云端实现 PASS 不等于设备运行 PASS。

---

## 88. 2026-11-24 云端收尾总账与剩余硬门槛

- **当前集成主线：** PR #462 已合并，当前 master merge commit 为 `b884b0bfc5b4fe94e50fbf1bd1bdc54771b48c1b`；PR #462 文档精确 HEAD `97fcf8a133a968b71b3652a0b376065e72dc596f` 的 Fork license boundary run `45349124409`、Flutter tests run `45349124349` 均 SUCCESS，其中 Flutter 全量回归 job `138290860837` 和 Android arm64/JVM job `138294326945` 均 SUCCESS；Branch validation job `138290862642` 为 SKIPPED，不计 PASS。
- **云端业务/授权工程：** F0 Headless 拆分、F1 完整计划聚合及副作用前授权、G1 情境授权网关、G2 Key Ring/Release fail-closed 代码、G3 激活/Token 导入 UI 均已进入 master。PR #458 的 AtomicFile 备份恢复修复、PR #459 的临时数据库测试隔离也已合并。
- **PR #462 合并后的 master Push CI：** commit `b884b0bfc5b4fe94e50fbf1bd1bdc54771b48c1b` 对应 Flutter Quality Gate run `45351039842`、Flutter tests run `45351039926`、Fork license boundary run `45351039841` 均 SUCCESS；Flutter tests 中完整回归 job `138297255914`、Android arm64 APK/Native JVM job `138300772054` 均 SUCCESS。Branch validation job `138297257868` 为 SKIPPED，不计 PASS。
- **PR #461 的合并后 master Push CI：** merge commit `e4f690fe8c7d2d97201544fc613b737a8c5557dc` 对应 Flutter Quality Gate run `45348976111`、Flutter tests run `45348976126`、Fork license boundary run `45348975979` 均 SUCCESS；这与 PR #461 HEAD CI 分开记录。
- **主线 #459 后的基线验收：** master `5e7083ba18952d86d0a573009e8cca25ab2bdcb2` 的 Flutter Quality Gate run `45341112787`、Flutter tests run `45341112826` 和 Fork license boundary run `45341112843` 均 SUCCESS；Flutter workflow 中的 Android arm64/JVM job `138268033239` SUCCESS。Branch validation 为 SKIPPED。
- **G3 精确 HEAD 验收：** PR #455 head `c17b8bdbad104d3514f164496030e053fce91cf6` 的 Fork license run `45341358814` SUCCESS；Flutter tests run `45341358916` SUCCESS，包含 Flutter 全量回归 job `138265524800` 和 Android arm64/JVM job `138268369369`，两者均 SUCCESS；“无本地签名材料时 Release 构建必须失败”步骤 SUCCESS。Branch validation 为 SKIPPED。
- **PR #416：** 保持 OPEN / DRAFT / UNTOUCHED；协议与发行端相关工作不作为本轮其他 PR 的合并条件。
- **正式发布阻断：** 真实生产发行者公钥及来源核验、GitHub Actions Secret 实际值确认、正式发行私钥离线备份/恢复演练、原正式 Android 签名身份与正式 Release 产物尚未形成可核验交付证据。无正式信任锚不得签发或接受真实客户 Token，不得发布带测试信任锚的产品 Release。
- **许可边界阻断：** 自动 Fork 许可边界和 REUSE 清单检查通过，仅证明文件分类/声明结构符合自动规则；新 Fork 文件的 `OWNERSHIP_EVIDENCE_REQUIRED` 权利证据仍需权属或充分再许可材料，不能将自动许可检查 PASS 等同于法律权属证明。
- **设备验收后置：** Find N2 Android Keystore/StrongBox、AtomicFile 实机故障恢复、真实签名 APK 原位覆盖升级和用户数据保留、GPU/CPU 各 20 轮及多媒体/Activity/进程恢复、完整 TRACE 与 AI 数据清除均保持 LOCAL ONLY / MISSING / UNKNOWN；详见本地验收交接，不阻塞其他云端工作。
- **CI 口径：** Fork license boundary、Flutter Quality Gate、Flutter regression、Android arm64/JVM 分别记录；任何 Branch validation 的 SKIPPED 都不是 PASS。任何未运行的设备场景继续标记 MISSING，不得用 CI、Widget 或 JVM 证据替代。


---

## 89. 2026-11-24 §78 后续孤立分支复核与设备交接基线刷新

### 89.1 核验基线与统计口径

- 本轮历史分支比较基线为 `master @ b884b0bfc5b4fe94e50fbf1bd1bdc54771b48c1b`。与最近一次运行时代码合并 PR #455 的 `1717b36ba0c2359a1526e22d23f75befacd80628` 比较，后续仅有台账、验收文档和许可清单变更；`pubspec.yaml` 仍为 `2.0.0+8048`，包名仍为 `com.nihaisha.nihaisha_app`。
- 本轮重新枚举远程 refs 和 PR heads 时，原 §78 已登记的 58 个历史分支仍存在；另识别出 9 个此前未登记的历史分支（列表见下表）。另有本轮设备交接文档工作分支，不计入历史待审分支。
- 分支比较中的 ahead/behind 仅说明提交图关系，不等于应当合并。所有旧分支均保留，不执行批量删除；只有仍有价值且通过当前 master 重新审计的最小代码切片才进入 PR。

### 89.2 新识别历史分支逐项结论

| 分支 | 相对当前 master | 核验结果与处置 |
|---|---:|---|
| `docs/product-scope-local-handover-2026-11-23` | ahead 10 / behind 20 | `EntitlementService`、`LicensePlatform`、授权服务测试及 AI capability audit 与 master 对应文件完全一致；其 `FeatureAuthorizer` 旧版本缺少当前 deny-by-default fallback。已由后续协议/服务集成覆盖，不合并。 |
| `work/f0-2b-complete-import-export-audit-20261123` | ahead 0 / behind 15 | 完全落后当前 master，compare 无文件差异、无独有提交，不合并。 |
| `work/f0-executor-boundary-20261123` | ahead 4 / behind 21 | Keystore 与 Plugin 文件已与 master 一致；分支中的旧 TokenStore 早于 AtomicFile backup recovery 修复，不能覆盖 master 当前实现，不合并。 |
| `work/f0-executor-import-graph-20261123-v3` | ahead 6 / behind 20 | 旧 Dispatcher、AST audit 和 workflow 均落后；master 已包含 F0/F1 执行边界及 Gateway AST 约束，旧审计器覆盖面不足，不合并。 |
| `work/f0-executor-import-graph-20261123` | ahead 4 / behind 20 | 旧 Dispatcher/Router 与测试属于 #442/#444 之前实现，已被合并后的执行注册边界和 Service 抽取覆盖，不合并。 |
| `work/f0-ui-result-handler-20261123` | ahead 106 / behind 17 | 大量历史 Service 抽取内容已进入 #444/#446；其 Dispatcher 早于 F1 授权计划，且结果文本仍含字面量 `\\n`，master 当前 handler 已修正换行。整支合并会回退授权和结果处理，不合并。 |
| `pro/entitlement-service-v12` | ahead 13 / behind 25 | 含早期协议/发行端与旧 EntitlementService 版本；当前 v1.2 Verifier、Issuer、Android Bridge、EntitlementService 已由 #433/#437/#438 等进入 master，不合并。 |
| `work/pro-entitlement-service-validation` | ahead 18 / behind 22 | `LicensePlatform` 与 Issuer 已和 master 一致；分支 EntitlementService/测试早于当前服务实现，缺少后续 refresh 并发竞态回归，不合并。 |
| `fix/baseline-png-and-literal-newlines` | ahead 1 / behind 23 | `local_ai_interview_screen.dart` 和启动图资源属于旧基线，未验证的 PNG 不整体导入；仅从其 `app_dialogs.dart` 中选择性提取关于页 5 处换行修正，另加既有品牌测试断言，独立提交为 PR #463。禁止合并该旧分支本身。 |

- 上表分支均不删除、不重置、不整体合并。尤其 `pro/entitlement-service-v12` 与 `work/pro-entitlement-service-validation` 不能绕过 v1.2 冻结规范重新引入旧协议实现。

### 89.3 Find N2 / E4B 交接文件基线刷新

- 已同步更新 `docs/find-n2-real-device-acceptance.md`、`docs/find-n2-e4b-local-handover.md`、`docs/find-n2-local-ai-acceptance-checklist.md`、`docs/find-n2-ai-trace-acceptance-plan.md` 和 `docs/local-android-release-checklist.md`，区分运行时代码基线与当前 master 文档基线，避免设备执行者按旧 SHA 构建。
- 当前交接文档版本信息仍以 `pubspec.yaml` 为准；本轮未改 App version、applicationId、签名配置或模型版本。
- PR #462 合并后的 master commit `b884b0b...` 三条 Push workflow 均 SUCCESS；设备交接文件仍声明 CI Debug APK 不可作为原签名 Release 升级包。
- 真机 Keystore/StrongBox、AtomicFile 恢复、原签名覆盖升级和用户数据保留、GPU/CPU 多轮、多媒体、Activity/进程恢复、TRACE 与 AI 数据清除继续为 `LOCAL ONLY / MISSING / UNKNOWN`。本轮无设备 TRACE，未将任何设备项改为 PASS。

---

## 90. 2026-11-24 PR #463/#464 集成收尾与架构 §15 源码复核

### 90.1 当前主线与小批量集成结果

- **当前主线基线：** `master @ af6354dae502fbdc7f0e9016b9acbbd153f921a5`。本节以该 SHA 为复核基线；不把更早的 #462 文档基线误作当前主线。
- **PR #463 已合并：** `fix(ui): render About feature list with line breaks`，独立提取自历史分支 `fix/baseline-png-and-literal-newlines` 的最小修复，仅修改 `lib/screens/app_dialogs.dart` 和 `test/app_brand_identity_test.dart`，没有整体合并旧分支，也没有带入其旧启动图或旧运行时代码。PR head `473710ab5fe46c9210fc39b1500f6b95e3d42368`，squash merge `5c5790581a4acd29ba011b8bd57da03a2842df84`。
- **PR #464 已合并：** 仅更新执行台账、Find N2/E4B 交接、AI TRACE 验收和 Android 本地 Release 清单共 6 个文档；没有改动运行时代码、协议字段、收费边界、版本号、包名、签名配置或设备验收结论。PR head `b486a8fd4d0b848f5233979139c7e87b79f42050`，squash merge `af6354dae502fbdc7f0e9016b9acbbd153f921a5`。
- **未合并授权批次：** PR #416 继续保持 `OPEN / DRAFT / UNTOUCHED`。本轮未改写、未重定向、未关闭或合并，不用它阻塞其他云端收尾。

### 90.2 两个 PR 精确 HEAD 的 CI 证据

| PR / 精确 HEAD | Fork license boundary | Flutter tests | Android arm64 / JVM | Branch validation |
|---|---|---|---|---|
| #463 `473710ab5fe46c9210fc39b1500f6b95e3d42368` | run `45352361999` SUCCESS | run `45352361962` SUCCESS；全量 Flutter regression job `138301708619` SUCCESS | job `138305063529` SUCCESS；含 arm64 CI Debug APK、Android Native JVM 单测及无本地签名材料时 Release 阻断检查 | job `138301710813` SKIPPED，不计 PASS |
| #464 `b486a8fd4d0b848f5233979139c7e87b79f42050` | run `45352973305` SUCCESS | run `45352973179` SUCCESS；全量 Flutter regression job `138303737119` SUCCESS | job `138307468692` SUCCESS；含 arm64 CI Debug APK、Android Native JVM 单测及无本地签名材料时 Release 阻断检查 | job `138303739344` SKIPPED，不计 PASS |

- 两个 PR 的 Flutter tests 均运行 Dart/Flutter 静态分析、离线 Issuer 测试、AI 合同测试、Headless/Resolver Analyzer AST 导入边界审计和完整 Flutter regression；各自精确 HEAD 的上述 job 均成功。
- CI Debug APK 只证明 arm64 构建/ABI 与 Manifest 检查，不是本地正式签名 Release APK，也不代表 Find N2 真机安装或升级通过。

### 90.3 远程历史分支与 PR 引用复核

- 对 GitHub REST 分页完整枚举：当前远程分支 529 个、PR 记录 464 条；其中 462 个 PR head 使用本仓库分支。68 个没有本仓库 PR head 关联的分支包含 `master` 基线及 67 个历史/工作分支。
- 67 个历史/工作分支与本台账 §78 的 58 条和 §89 的 9 条处置记录逐项匹配；未发现未登记的孤立分支，也未发现已登记但远程不存在的分支。
- 历史分支继续保留，不批量删除、不强推、不整体合并。已被 master 后续实现取代、基于旧接口或会回退当前行为的分支，按原台账结论保持 `SUPERSEDED / DO NOT MERGE`；只有已审计的最小切片才独立进入 PR #463。

### 90.4 架构约束 §15：后台 FlutterEngine 与插件注册源码核验

- Android 主 Manifest 仅声明 `.MainActivity` 作为应用 Activity；对 `android/app/src/main` 的 Kotlin 源文件清单核验，唯一引用 Flutter `FlutterEngine` 的应用源文件为 `MainActivity.kt`，未发现应用自行创建的第二个 `FlutterEngine`、`FlutterEngineGroup` 或后台 Service。
- `MainActivity.configureFlutterEngine(flutterEngine)` 先调用 `super.configureFlutterEngine`，再通过 `flutterEngine.plugins.has(LicensePlugin::class.java)` 防止重复注册，并将 `LicensePlugin` 添加到该 Activity 所持有的 FlutterEngine。
- 本地 E4B 推理所称的 Native `Engine` 是 LiteRT-LM 推理引擎，不是 Flutter `FlutterEngine`。Activity 退出/重建时，`LocalAiActivityTaskLifecycle` 将模型资源释放排入进程级单线程 `LocalAiProcessExecutor`，新 Activity 的加载排在释放之后；释放失败会将当前进程标记为不可用，阻止新一轮模型操作。Android JVM 测试覆盖释放顺序、释放失败隔离、销毁后拒绝任务和只释放一次。
- **结论：** “是否存在未注册 LicensePlugin 的第二个应用自建 FlutterEngine”在当前 Android 源码/Manifest 范围内为 `SOURCE AUDIT PASS / NONE FOUND`；无需为不存在的第二个 Engine 另造注册代码。该结论不是设备运行证明，未来如新增 FlutterEngine、EngineGroup、后台 Flutter Service 或独立 Dart runtime，必须同步补齐插件注册和单独验收。

### 90.5 Headless 与情境解析调用边界复核

- 当前 `ToolExecutionPlan` 强制携带不可变步骤与 `InvocationOrigin`；`ai_advanced` 只在 `origin == aiDispatch` 且计划包含至少两个不同 capability 时要求授权。Dispatcher 在任何 Executor 副作用前验证完整计划和工具/能力映射，再执行一次计划级授权；授权拒绝、暂时不可用、异常或 Feature ID 不匹配均不执行步骤。
- `ContextResolutionGateway` 先验证来源锚点，再调用 `contextual_assistant` 授权，授权通过后才调用 Resolver；返回值必须与本次请求锚点一致。历史恢复与每个后续轮次重新授权，异常、缺失、陈旧、来源拒绝与授权失败保持独立状态。
- `tool/import_graph_audit/bin/audit.dart` 由 Analyzer AST 遍历整个 `lib/`，检查所有 `*_tool_executor.dart` import/export 只能归属 Headless Dispatcher、Dispatcher 不得引用 Flutter UI 类型，并检查绕过 Gateway 的直接 `AiContextResolver.resolve*` 调用；PR #463/#464 精确 HEAD 的 CI 步骤均 SUCCESS。
- 本段是当前主线源码和自动审计结果，不代表真实客户授权、Find N2 Keystore Provider 或模型设备行为通过。

### 90.6 仍不得云端伪造的硬门槛

- **正式发行信任锚：** 仓库文档仍明确没有经过来源核验的正式发行者公钥。GitHub Actions Secret 的实际值、私钥离线备份/恢复演练及正式签发流程，无法由仓库源码或本轮可用的 GitHub 只读接口证明；不得生成临时公钥冒充正式信任锚，不得把测试发行者写入 Release。正式产品 Release 继续 `BLOCKED`。
- **代码权属证据：** 自动 Fork license boundary / REUSE 检查只验证文件清单、SPDX/DEP5 结构和分类，不证明作者或贡献者拥有版权/再许可权。inventory 中的 `OWNERSHIP_EVIDENCE_REQUIRED` 必须由真实作者/权利人材料补证，不得用 Git 作者字段、仓库权限或自动检查结果代替。
- **真机验收：** OPPO Find N2 的 Keystore/StrongBox/TEE、AtomicFile 实际故障恢复、原签名 Release `adb install -r` 覆盖升级和用户数据保留、GPU/CPU 各 20 轮、多媒体、Activity/进程恢复、端到端 TRACE 与 AI 数据清除，均维持 `LOCAL ONLY / MISSING / UNKNOWN`。CI、JVM、Widget、Mock Channel 不能替代。
- **CI 口径：** 只记录精确 SHA 对应的真实 run/job 结论。任何 `SKIPPED` 不计 PASS；尚未结束的 master Push workflow 不写成 PASS，结束后再按其最终状态补记。


---

## 92. 2026-11-24 专业版架构 v1.3 变更冻结与商业许可边界对齐

### 92.1 冻结决策

- v1.3 将 App 运行时 AI 付费权益统一为单一 `ai_access`，唯一权威门禁位于 Android Native LiteRT 模型加载/推理边界。
- 普通 AI 对话、问诊、学习、情境提问、工具意图/参数理解、结果解释、文本/图片/语音及未来模型模态全部使用同一权益；不再按业务入口、模式、工具数量、调用来源或页面拆分收费。
- `ai_advanced`、`contextual_assistant` 不再是独立运行时权限。协议修订 1 的历史 Token 若含任一旧 AI Feature，则兼容映射为 `ai_access`；修订 2 新 Token 只签发 `ai_access`。
- 不调用模型的确定性业务执行继续免费，包括规则问诊/辨证、排盘、历法、剂量换算、纯本地检索和手动确定性工具操作。
- `HeadlessToolDispatcher` 与 `ContextResolutionGateway` 保留，但分别只负责执行计划安全/结果校验和上下文来源/锚点完整性；移除其 Feature 收费判断。
- `EntitlementService` 保留签名 Token、Key Ring、设备绑定、协议修订、状态和错误原因验证；运行时快照收敛为一个 `aiAccess` 决策，不再提供多业务 Feature 收费门禁。

### 92.2 Native 统一门禁范围

- 当前 Android 主 AI 通道为 `com.nihaisha.app/local_ai`。模型加载 `loadModel` 和所有推理方法（文本、图片、语音、意图识别、槽位/问诊理解、历史恢复中的推理）必须由同一个 Native Gate 检查。
- `getModelStatus`、`importModel`、backend 偏好设置、模型释放和 runtime cache 清理等非推理维护操作保留，不应因无 AI 权益而阻止安全释放和诊断；这些操作不得绕过 Gate 加载或执行模型。
- Gate 默认关闭；完成授权验证后才可开放。授权失效时拒绝新推理并安全释放已加载模型。Dart UI 状态不构成 Native 安全门禁。
- 所有新 Native LiteRT 推理入口默认受 Gate 约束；通过 AST/源码审计与 Native 回归防止新增旁路。

### 92.3 商业许可范围同步结论

- `LICENSE-FORK-COMMERCIAL.md` 是 Fork 自有修改代码的源代码许可，不是 App 内 AI 功能开关。其现有适用范围不缩小，不改其授予条款。
- `docs/ai-commercial-license.md` 与 `docs/fork-license-boundary.md` 明确区分运行时 `ai_access` 与源代码商业许可：Fork 原创的 AI 会话、上下文、Prompt、工具适配、页面 AI 接入、测试和 Native 桥接仍在各自权属/混合文件规则范围内。
- 根目录 Apache LICENSE、第三方/模型权重许可证、知识库排除、`.reuse/dep5` 和 Fork 文件清单不因运行时收费门禁调整而自动改变。
- App 的永久 `ai_access` Token 不授予 OEM、白标、商业源代码集成或对外再分发权；这些仍依独立书面商业许可。

### 92.4 实施状态与验收

- 本节冻结设计，不代表代码已切换。当前 Dispatcher 的 `ai_advanced` 判断、Gateway 的 `contextual_assistant` 判断和 Native 模型通道 Gate 改造在代码 PR 完成前保持 `MISSING / IN_PROGRESS`。
- 下一批独立代码工作：协议修订 2/Issuer/Verifier 兼容；EntitlementService 单一 `aiAccess` 状态；Dart→Native 内部授权状态同步；Native `loadModel` 与全部推理方法统一 Gate；删除业务层重复收费判断；补齐 AST 旁路审计与测试。
- 不删除 F0/F1/G1 已完成的执行安全、来源校验、结果校验、TRACE 和历史数据功能。
- Find N2 Keystore/StrongBox、AtomicFile、模型真实推理和升级验收仍放在云端代码/CI 收尾之后本地执行。


---

## 93. 2026-11-24 v1.3 单一 ai_access 云端实现收尾

### 93.1 主线基线与集成提交

- **本节基线：** `master @ 57f62083590c5619f84da98ff7c5b5f430efeba8`。这是 PR #482 合并后的主线；所有当前代码结论均以该 SHA 为准。
- **冻结规范 PR #472：** 已合并。v1.3 是后续实现唯一依据，不再按 AI 业务场景拆分收费。
- **Native Gate PR #478：** 已合并，merge SHA `fc951d7a46b9b94a30db961ac7d231aa11d5822d`，head `ac5c659c65f7f2e4d46037bca0f27550bd8704bf`。Native 进程级 Gate 默认关闭，统一约束 LiteRT 模型加载和推理；该提交的 Flutter/Android arm64 CI 记录见 run `45418020379`、`45418387592`，均为 SUCCESS（只把实际成功 job 计为通过）。
- **业务门禁移除 PR #482：** 已 squash 合并，merge SHA `57f62083590c5619f84da98ff7c5b5f430efeba8`；验收使用精确 head `6619205d07a39d619d7c640da0c8e44c07867a17`。本批完成 Dispatcher/Gateway 业务收费门禁清除、21 个生产来源调用点迁移、旧授权测试 Fixture 清理、Token 单权益状态与协议兼容测试、许可清单描述同步及调用链回归。
- 历史 §92.4 的 `MISSING / IN_PROGRESS` 是当时冻结设计的时间点记录；其实现状态现由本节和已合并 PR 更新，不应再作为当前主线状态引用。

### 93.2 v1.3 代码落地结论

- **运行时收费权益唯一：** `ai_access`。协议修订 2 新 Token 仅签发该权益；协议修订 1 的 `ai_advanced` 或 `contextual_assistant` 历史签名声明兼容映射到同一个有效 `aiAccess`，不保留独立收费语义。
- **Native 是模型访问的权威门禁：** Native LiteRT 模型加载和所有推理入口由同一个进程级 Gate 控制；Gate 默认关闭，只有 EntitlementService 完成设备绑定 Token 验证后才同步开放。Dart UI 状态不是安全边界。
- **Dispatcher 只负责执行安全：** 保留调用来源、计划结构、工具/能力映射、整计划预检、执行顺序与结果校验；移除 `ai_advanced` 等收费判断。
- **ContextResolutionGateway 只负责来源完整性：** 保留上下文引用、来源锚点、版本及 Resolver 回链校验；移除 `contextual_assistant` 收费判断。21 个生产调用点已不再注入旧授权器。
- **EntitlementService 单一权益：** 快照以 `aiAccess` 为唯一运行时权限，保留协议验证、设备绑定、状态/错误原因、超时和 Native Gate fail-closed 同步；不因问诊、学习、情境或工具调用生成第二套业务授权。
- **安全与功能没有被收费清理顺带删除：** Dispatcher 的确定性执行前校验、Gateway 来源/锚点校验、结果完整性、历史恢复、TRACE 和免费确定性业务仍保留。
- 代码检索复核：当前 master 不再包含 `FeatureAuthorizer`、`FeatureAuthorizationDecision`、`contextual_assistant` 或 `ai_advanced` 运行时收费实现；旧协议 ID 仅作为 `license_model.dart` 中的历史兼容字段存在。

### 93.3 精确 HEAD 的自动验收证据

以下均针对 PR #482 被合并前的精确测试 HEAD `6619205d07a39d619d7c640da0c8e44c07867a17`，合并后 master 只增加 squash 提交元数据，未更改该提交树：

| 验收范围 | GitHub Actions run / job | 结果 | 口径 |
|---|---|---|---|
| Push Branch validation（静态分析、Headless AST、变更测试配对） | run `45430348669` / job `138573590528` | **SUCCESS** | 有实际执行 |
| PR 全量 Flutter 回归（含本地 AI 合同、历史恢复、Dispatcher、SQLite、工具、知识引用、检索黄金快照及全量 Dart suite） | run `45430364276` / job `138575412535` | **SUCCESS** | 完整回归通过 |
| Android arm64 CI Debug APK、ABI/Manifest、Native JVM 单测、Release 签名缺失 fail-closed 检查 | run `45430364276` / job `138580731592` | **SUCCESS** | ABI/构建验证，不是正式 Release |
| Push Fork license boundary | run `45430349239` / job `138573592578` | **SUCCESS** | 文件清单/REUSE 自动检查 |
| PR Fork license boundary | run `45430363688` / job `138573642617` | **SUCCESS** | 文件清单/REUSE 自动检查 |

- 同一 SHA 的部分事件矩阵中，另一些 Branch validation、Flutter 或 Android job 显示 `SKIPPED`；**SKIPPED 不计 PASS**。本表只列出有实际成功执行的 job。
- 全量 Flutter job 内 34 个步骤均完成且无失败；Android job 22 步骤完成且无失败。相关诊断、检索黄金快照、Android arm64 ABI 证据和 JVM 报告均已生成 workflow artifacts。
- CI Debug APK 只证明 CI 环境的 arm64 构建/ABI/Manifest 和相关单测，不含用户本机 Release 签名证明，不用于原签名覆盖升级，也不代表 Find N2 实机安装成功。

### 93.4 源码商业许可边界没有随运行时权益缩小

- `LICENSE-FORK-COMMERCIAL.md` 未在 PR #482 修改；其既有适用范围和授予条款没有因 `ai_access` 单一运行时权益而缩小。
- App 永久 `ai_access` Token 只授予 App 中受 Native Gate 管理的模型访问，不授予 Fork 源代码商业集成、OEM、白标、对外再分发或其他商业使用权；后者仍取决于独立书面源码许可。
- PR #482 对 `.reuse/dep5` 与 `docs/fork-license-file-inventory.json` 的调整仅更新已删除文件和 Gateway 职责描述，没有把自动扫描结果冒充作者/权利人证明。
- **源码权属仍需独立证据：** REUSE / Fork license boundary 的 SUCCESS 只证明清单、SPDX/DEP5 结构和分类检查通过，不证明每个作者拥有版权或足够再许可权。清单中标记为 `OWNERSHIP_EVIDENCE_REQUIRED` 的条目仍须由真实权利人材料补证；不得用 Git 作者字段、仓库写权限或 Token 代替。

### 93.5 远程重复 PR 的处置原则

- PR #480 是包含 #478 Native Gate 与 #482 业务门禁移除的旧堆叠实现；其变化已分别由 #478、#482 合并实现取代，不再作为集成入口。
- PR #483 的 Dispatcher 两个文件和 PR #484 的 Gateway 两个文件均已包含在 #482 的最终集成，不应再次合并。
- PR #479 的 Native Gate 已由 #478 合并；其旧 `entitlement_failure_reason.dart` / `entitlement_service_scope.dart` 路径未进入当前 master，相关职责由当前 `LicenseFailureReason` 与单一 EntitlementService 集成承接。
- PR #481 的旧设备交接文件基于合并前 master，需要由当前主线基线刷新后再作为本地执行入口；关闭/替代旧 PR 不删除其远程分支，便于审计追溯。
- 历史分支保留，不批量删除、不强推、不整体合并。

### 93.6 云端完成范围与本地设备硬门槛

- **云端已完成：** v1.3 单一运行时权益、Native Gate、Dispatcher/Gateway 职责分离、Token 版本兼容、云端自动验收、Fork license 清单一致性复核。
- **本轮没有连接或操作 OPPO Find N2。** Keystore / StrongBox / TEE 实际安全级别、设备绑定 Token 正向激活、AtomicFile 故障恢复、原签名 `adb install -r` 覆盖升级及数据保留、GPU/CPU 多轮真实推理、图片/语音、Activity/进程恢复、端到端 TRACE 与 AI 数据清除，继续保持 `LOCAL ONLY / MISSING / UNKNOWN`。
- 正式 Release 构建仍需要用户本机原签名材料；CI 已验证缺少本地签名材料时 Release 构建被阻断。不得用 Debug artifact 代替 Release 包。
- **整体验收状态：** `CLOUD IMPLEMENTATION = PASS`；`FIND N2 REAL-DEVICE ACCEPTANCE = MISSING / LOCAL ONLY`。两者必须分开记录，不得用 CI 结果替代设备证据。


---

## 94. 2026-11-25 v1.3 后续 PR 收尾、主线回归与最新设备交接基线

### 94.1 最新主线与版本

- **当前核验基线：** `master @ bb301852e664328ccdd0900be1383fa76dec8fdb`。该 SHA 包含 PR #485、#486、#489 的合并结果；本节不把此前 #482 合并 SHA `57f62083590c5619f84da98ff7c5b5f430efeba8` 或 PR #485 合并 SHA `f022852678e2f12a334b83e28e2c4d8c8e3a3e99` 误作最新主线。
- `pubspec.yaml` 当前版本仍为 `2.0.0+8048`；包名仍为 `com.nihaisha.nihaisha_app`。本轮未变更版本号、applicationId、签名配置或模型文件。

### 94.2 PR #485 / #486 / #489 集成结果

| PR | 合并提交 | 变更范围 | 精确 HEAD / CI 证据 | 结论 |
|---|---|---|---|---|
| #485 | `f022852678e2f12a334b83e28e2c4d8c8e3a3e99` | v1.3 云端收尾台账与 Find N2 交接文档刷新 | master Push run `45517116757`：Flutter regression job `138879302515` SUCCESS、Android arm64/JVM job `138882598119` SUCCESS；Fork license run `45517116752` job `138879302308` SUCCESS；Analyze job `138879302365` SUCCESS | 已合并，云端回归通过 |
| #486 | `fa1ddc3e4deb4e4e4dcd338e3f4457358c78c6b6` | Release Key Ring 指南从 v1.2 旧引用对齐 v1.3，并刷新台账/设备交接章节引用；不改运行时代码或密钥 | PR run `45517279660` Flutter regression SUCCESS、Android arm64/JVM SUCCESS；run `45517279581` Fork license SUCCESS。master Push run `45519577445` Flutter regression SUCCESS、Android arm64/JVM SUCCESS；Analyze run `45519577452` SUCCESS；Fork license run `45519577456` SUCCESS | 已合并，引用已对齐 |
| #489 | `bb301852e664328ccdd0900be1383fa76dec8fdb` | 仅统一设置页对协议修订 1 历史 AI Feature 的显示名称；`ai_advanced` 与 `contextual_assistant` 仅作为兼容别名显示为单一 `ai_access`，不修改 Token 解析、OR 兼容映射、授权状态、Native Gate 或业务行为 | PR run `45521573859` Flutter regression SUCCESS、Android arm64/JVM SUCCESS；run `45521573835` Fork license SUCCESS。master Push run `45522935965` Flutter regression SUCCESS、Android arm64/JVM SUCCESS；Analyze run `45522936035` SUCCESS；Fork license run `45522936830` SUCCESS | 已合并，单一权益 UI 语义一致 |

- 上表对应 workflow 中的 Branch validation job 均为 `SKIPPED`，不计 PASS；只记录实际执行并成功的 job。
- #485、#486、#489 的变更均未缩小 `LICENSE-FORK-COMMERCIAL.md` 的适用范围，也未把 App 永久 `ai_access` Token 等同于源代码商业许可。

### 94.3 v1.3 运行时与协议复核

- 单一运行时权益仍为 `ai_access`；协议修订 2 使用该唯一 Feature ID。协议修订 1 的 `ai_advanced` 或 `contextual_assistant` 仅按既有兼容规则映射到同一个 `aiAccess`，不形成独立收费权益。
- Native `AiModelAccessGate` 仍是 LiteRT 模型加载和推理的权威门禁；默认关闭。Dart UI 标签和状态展示不构成安全边界。
- `HeadlessToolDispatcher` 继续负责执行计划/能力映射/执行前校验和结果完整性；`ContextResolutionGateway` 继续负责上下文来源、锚点与 Resolver 回链校验。两者不承担独立收费判断。
- PR #489 只调整历史 Feature ID 的 UI 标签，未更改协议兼容语义；不得因界面统一而删除修订 1 解析兼容。
- 当前架构测试 `test/native_ai_access_gate_architecture_test.dart` 以源码结构断言检查 MethodChannel handler 和内部模型路径；它是源码审计测试，不是完整 Kotlin AST 解析器，也不替代 Find N2 运行时验证。

### 94.4 Release fail-closed 与 Fork 许可清单复核

- `LicenseKeyRingFactory` 对缺失/格式错误的 Dart define 返回空 Key Ring，无法验证任何发行者；免费功能可继续启动。Android Release Gradle 门禁要求恰好一个 `YANJI_LICENSE_KEY_RING` define、非空 keys、合法唯一 key_id、32-byte Ed25519 公钥、已知状态及至少一个 active/standby issuer，并拒绝测试 issuer ID/公钥。
- Release 构建另行要求本地原签名 `android/key.properties` 与 keystore；CI-only 临时签名仅用于扫描构建产物，不是产品 Release 签名身份。
- `.github/workflows/release-trust-anchor.yml` 从 GitHub Secret `YANJI_LICENSE_KEY_RING` 读取公钥环并执行发行者/产物扫描。当前可见仓库源码和 CI 证据不能读取或证明 Secret 的实际值、正式公钥来源或生产私钥离线托管状态；因此**正式发行信任锚仍 BLOCKED**，不能以 workflow 文件存在或普通 CI 成功推断 Secret 已配置。
- 当前 Fork inventory 记录 changed 977、added 813、modified 164、deleted 15；分类为 FORK_COMMERCIAL 454、APACHE_2_0_AND_FORK_COMMERCIAL 158、KNOWLEDGE_BASE_EXCLUDED 364、THIRD_PARTY_EXCLUDED 1。JSON 与 Markdown 均逐路径核对 977 条唯一记录，无缺项、重复或额外项；Fork/混合许可路径仍标记 OWNERSHIP_EVIDENCE_REQUIRED。自动检查只证明 inventory/DEP5/SPDX 路径与分类结构一致；Fork-owned 与 mixed 条目仍标记 `OWNERSHIP_EVIDENCE_REQUIRED`，不能由 CI 或 Git 作者字段证明权属。
- `LICENSE-FORK-COMMERCIAL.md` 当前为版本 1.4；本轮未修改其授予条款。运行时 Token 与源代码许可保持分离。

### 94.5 云端完成与外部阻断清单

| 项目 | 当前状态 | 证据/解除条件 |
|---|---|---|
| v1.3 单一 `ai_access` 运行时门禁与旧协议兼容 | CLOUD IMPLEMENTATION PASS | #478/#482 已合并；#485/#486/#489 及精确 CI 证据见 §93、§94.2 |
| Release Key Ring 配置/Gradle fail-closed 规则 | SOURCE/CI CONTRACT PASS | 工厂、Gradle、Release trust-anchor workflow 和测试已存在；不代表生产 Secret 已配置 |
| 正式发行者公钥及来源核验 | BLOCKED / MISSING | 需要发行方交付的正式公钥及可核验来源；不得生成临时生产信任锚 |
| GitHub Secret `YANJI_LICENSE_KEY_RING` 实际值 | UNKNOWN / EXTERNAL | 需要仓库维护者在 Secret 管理界面核验；只读仓库接口无法读取 Secret 值 |
| 生产发行私钥离线保管、备份/恢复演练 | BLOCKED / MISSING | 需要真实离线发行端、保管责任人和恢复演练记录；私钥不得进入仓库/CI |
| 真实客户签发与密钥轮换 | NOT RUN / MISSING | 依赖正式发行公钥、离线私钥和实际签发操作 |
| Fork 自有代码权属/再许可证明 | BLOCKED / MISSING | 需要真实作者/权利人合同、转让或充分再许可材料；自动 inventory 不构成权属证明 |
| Find N2 Keystore/StrongBox/TEE、AtomicFile 故障恢复 | LOCAL ONLY / MISSING | 由本地设备证据解除 |
| 原签名 APK 覆盖升级与用户数据保留 | LOCAL ONLY / MISSING | 需要旧包证书/版本元数据、原签名 Release APK 和 `adb install -r` 结果 |
| GPU/CPU 各 20 轮、多媒体、Activity/进程恢复、TRACE、AI 数据清除 | LOCAL ONLY / MISSING / UNKNOWN | 按 `docs/local-real-device-acceptance-handoff.md` 逐项记录真实设备结果 |

- **本轮设备验收未执行。** 云端源码/CI 完成不改变设备状态；不以设备未测阻塞云端收尾，也不将其改为 PASS。
- **本轮云端结论：** v1.3 运行时实现与协议兼容、授权 UI 单一权益语义、Release fail-closed 规则和 Fork 清单自动边界均已完成源码/CI 复核；正式发行材料、法律权属材料和 Find N2 设备证据仍是外部/本地硬门槛。

---


---

## 95. 2026-11-25 用户 Markdown 书架本地知识库架构冻结

- **约束文档：** docs/user-bookshelf-local-knowledge-architecture.md。
- **设计状态：** DESIGN_FROZEN / NOT_IMPLEMENTED。本轮只冻结未来架构和执行边界，没有实现书架运行时代码、数据库 schema、模型依赖、Embedding 索引或 UI。
- **当前 master 基线：** 本次书架/核心架构文档批次从 master `de488a52285db513c4ceb7c77d89c154ac5c1fa4`（PR #490 合并提交）派生；后续每个实现切片仍须重新核验当时 master。
- **核心决策：** system_knowledge.db 与 user_bookshelf.db 物理隔离；用户多本书共用 user_bookshelf.db 内的统一书籍/片段/向量表；统一 Dart 检索契约，但保留 origin/materialKind/verificationStatus；用户来源默认未核验。
- **v1.3 授权与存储边界：** 未来任何 Native LiteRT/LiteRT-LM Embedding 模型加载或推理均复用唯一 `ai_access` 与同一个 Native `AiModelAccessGate`，不新增书架/Embedding 独立收费权益；`user_bookshelf.db` 只存用户语料及索引，不迁移会话、消息、问诊任务、Native transcript 或 TRACE。App 永久授权 Token 的 `ai_access` 不等于源代码商业许可。
- **索引策略：** 关键词先可用；EmbeddingGemma 2 text/code 270M 仅为未来 C 阶段 PoC 候选，不在当前阶段添加模型权重或运行时依赖；不预先决定最终向量维度、FTS5、ANN、批次大小或 Reranker。书架当前为 DEFERRED / NOT_AUTHORIZED，须待核心五层 Core-0～Core-2 和多轮/证据边界稳定、用户明确恢复后再启动。
- **安全与历史：** USER 内容是不可信资料，不得触发工具；引用卡片由本地数据回填；RAG 正文不得进入 Native 持久化历史；删除/修改后历史引用标为 SOURCE_DELETED / SOURCE_CHANGED。
- **优先级修订：** 本节原登记的书架阶段顺序已由 §96 修订。当前先完成 AI 五层核心职责解耦及多轮/证据边界；书架降为 DEFERRED / NOT_AUTHORIZED 的未来可选知识源扩展，不再与多轮治理并行，也不占用当前实现资源。
- **当前不做：** 不新增书架页面、SQLite schema、FTS5、Embedding/向量依赖、后台常驻服务；不改当前经典检索排序或黄金快照；不改变 AI 业务权限和许可门禁。
- **验收约束：** 专项 BS-01～BS-25 按阶段执行；CI 只证明自动化行为，Find N2 设备能力必须保留真实 TRACE，未测保持 UNKNOWN / LOCAL ONLY。

本节原将书架登记为工作流 H；根据 §96 核心优先级修订，现调整为未来可选工作流 I（DEFERRED / NOT_AUTHORIZED）。本节设计仍作为后续约束保留，但不构成当前优先工作。


---

## 96. 2026-11-25 AI 核心五层职责架构优先级修订

- **核心约束文档：** docs/ai-layered-runtime-architecture.md。
- **规范状态：** CORE_ARCHITECTURE_FROZEN；五层运行时职责、契约边界、数据所有权、失败语义、统一数据流及 CORE-01～CORE-15 验收场景已形成文档约束。当前代码是否满足各层职责仍须逐层审计，不能因规范完成而标 IMPLEMENTED。
- **本次优先级纠正：** 核心升级是知识召回、证据排序、会话记忆、语言推理、业务执行各自独立协作；不是先做一个用户书架，也不是建设五个自治 Agent。
- **五层定义：** 召回只产候选；排序只选择和排序证据，不决定真实性；记忆保存有界且会话隔离的用户/任务状态；Gemma 4 E4B 承担语言理解与解释；App 既有确定性代码执行工具和规则。
- **关键限制：** 五层是逻辑职责边界，不要求五个模型、五套数据库或五个独立服务；优先复用现有 Repository、Builder、Dispatcher、Gateway、SQLite 与 Native 串行队列，按证据拆分接口。
- **当前已确认断点：** AssistantKnowledgeContextBuilder 仍将召回与证据选择/上下文组装耦合；MainActivity 的 conversationHistoryTurns 是 Activity/进程内存列表，sendLocalMessage 将本轮 RAG context 拼入 modelInput 后写入该 completed-turn transcript，并在 Native Conversation 重建时回放。已证明的是当前进程内恢复 transcript 污染；跨进程持久化未由此调用链证实，保持 UNKNOWN。该断点已在核心架构文档 §5.1 定位，属于 Core-1 会话记忆隔离的优先修复项。
- **当前主线：** 继续推进工作流 A 多轮稳定性（属于会话记忆层）；并行完成 Core-0 五层源码映射和数据契约；随后按 Core-1 Memory、Core-2 Recall/Ranking、Core-3 Reasoning、Core-4 Execution、Core-5 E2E 的依赖小批量推进。具体实施范围以核心架构文档 §6 为准。
- **书架状态：** 工作流 I，DEFERRED / NOT_AUTHORIZED。Markdown 书籍、Embedding 和书架数据库只是未来知识源扩展，不是当前核心架构交付，也不能反向驱动核心层重构。
- **证据纪律：** 保留现有黄金检索行为；每层用独立契约测试和跨层测试验收；CI 对精确 PR HEAD；Find N2 设备证据独立记录；SKIPPED、UNKNOWN 和设计文件均不计 PASS。

本节优先级修订覆盖此前 §95 将书架与多轮治理并行推进的安排；§95 的详细书架设计约束继续有效，但其执行时间后移。


---

## 97. 2026-11-25 Core-0 契约字段与五层源码映射启动

- **当前 master 基线：** `fd2c0da989a9d748088b9ef0bbad3f697c6d327d`（PR #493 合并提交；已从新主线复核 Native 会话记忆源码）。
- **Core-0 文档分支：** `docs/core0-contract-source-map-20261125`。本节用于记录 DTO 合同和源码映射；Core-0 在精确 HEAD 文档 CI 通过、与新 master 完成基线复核前保持 `IN_PROGRESS`。
- **规范推进：** `docs/ai-layered-runtime-architecture.md` 新增核心 DTO 契约 v1，覆盖 CandidateEvidence/CandidateEvidenceBatch、EvidenceRankingDecision/RankedEvidenceSet、SessionStateSnapshot/SessionStateFact、ReasoningRequest/ReasoningResponse、BusinessActionProposal/ExecutionResult 的字段、来源语义、失败状态、预算单位和兼容边界。
- **源码映射：** 五层生产路径、现有测试、隐式耦合点及文件所有权已写入 §5.2。当前检索顺序继续由黄金快照保护；本批未改运行时检索、业务执行、数据库、模型输入或授权门禁。
- **Core-0 状态：** `IN_PROGRESS`。字段级契约和源码/测试映射已建立；当前是文档合同，不代表 DTO 已接入运行时。仍需本 PR 精确 HEAD 的 Flutter/Fork license CI 通过，并确认无遗漏的现有模型冲突。
- **Core-1 第一窄切片 PR #493：** `MERGED`，merge commit `fd2c0da989a9d748088b9ef0bbad3f697c6d327d`。Fork license run `45535035216` SUCCESS；Flutter regression run `45535035231` SUCCESS；Android arm64 APK/ABI、merged manifest 与 JVM 单测 job `138942270425` SUCCESS。Branch validation `138939443409` 为 `SKIPPED`，明确不计 PASS。仅修复文本消息的 Native 恢复 transcript 污染：E4B 仍收到原 modelInput，成功轮次只保存用户原话；不代表历史预算、session 硬隔离或结构化状态已完成。
- **PR #494：** `CLOSED / NOT MERGED`，head `2637ad8354b8beeb585df8dab286604a077e50ea`。其 Flutter Quality Gate PR trigger 未进入 master；不得把该 CI 触发器变更记为已落地。#493 的 Android arm64/JVM 证据来自实际运行的 Android CI job。
- **当前确认缺口（在 PR #496 集成前）：** master 的 Native transcript 已不再将文本轮次的 RAG 正文写入历史，但恢复历史仍无轮数/字符预算；当前活动 LiteRT-LM Conversation 的 KV Cache 也没有 App 级 token 上限或自动回收策略，`getTokenCount()` 尚未接入治理；sessionId 隔离、结构化 SessionStateSnapshot 和 evidence references 独立提交尚未接通；跨进程持久化行为仍 UNKNOWN。KnowledgeContextBuilder 仍合并召回、选择与上下文装配；Native 主对话仍无统一 ReasoningRequest/Response schema；业务执行只在已登记 Headless 范围形成确定性闭环。
- **Core-1 第二窄切片 PR #496：** `OPEN`，base `fd2c0da989a9d748088b9ef0bbad3f697c6d327d`，head `a403a71a4fcddb65d3929f306b4c2c927b9cabed`。目标是 Native 恢复历史上限：最多 12 个完整成功轮次，且 user/model 文本合计不超过 10,000 个 UTF-16 code units；只淘汰最旧完整轮次，不截断消息；保留省略数量元数据并通过 systemInstruction 告知模型历史省略；保留 total successful turn count，避免淘汰后错误触发 first-turn GPU fallback。新增 7 项定向 JVM 断言，覆盖 turn/character cap、超长最新轮、restore、clear 与 fallback 状态。PR 精确 HEAD 的 Fork license 已 SUCCESS；Flutter 全量回归正在执行，push 触发的 Branch validation 正在执行 Kotlin changed tests，Android arm64 APK/JVM job 等待 Flutter 回归完成后触发。以上均未完成前不计运行时 PASS。该切片只限制恢复 transcript/replay buffer，不改变当前活动 Conversation KV Cache；字符上限明确不是 token 预算。
- **下一项自动执行：** PR #495 Core-0 文档精确 HEAD Flutter/Fork license CI 通过后，按新 master 校准并集成；PR #496 必须在精确 HEAD Android arm64/JVM、Flutter 与 Fork license 均 PASS 后单独集成。Core-1 有界历史通过后，Core-2 先冻结候选召回快照，再以独立排序策略保持旧黄金输出，不改变检索算法。
- **设备安排：** Find N2 多轮、GPU/CPU、多媒体与进程恢复仍为 `LOCAL ONLY / UNKNOWN`；云端源码和 CI 不以设备验收为前置条件。最终由本地按交接清单完成，不把 CI 伪装成设备 TRACE PASS。



---

## 98. 2026-11-25 Core-1 / Core-2 当前主线落地核验与结构化记忆适配器

- **主线基线：** `cae7e12dc34e82853e6df815a90e6b4d8a497ef6`。本节按该 master 源码和已合并 PR 核验；此前 §96/§97 中“尚未实现”的记录是当时快照，若与本节冲突，以本节作为当前状态，历史不删除。
- **Core-0：PARTIAL。** 五层 DTO 字段合同及源码映射已冻结；CandidateEvidence、EvidenceRankingDecision/RankedEvidenceSet 已有运行时切片；本次结构化 SessionStateSnapshot 只读适配器作为 Core-1 实现切片纳入主线；ReasoningRequest/Response、BusinessActionProposal/ExecutionResult 仍未完整接入生产调用。
- **Core-1 Native history：** #493 MERGED（RAG 正文不进入 Native completed-turn recovery history）；#496 MERGED（最多 12 个完整成功轮次、最多 10,000 UTF-16 code units，整轮淘汰）；#499 MERGED（Native Conversation 按 SQLite conversation ID 隔离）；#506 MERGED（通过 `Conversation.getTokenCount()` 暴露当前 KV Cache token 只读实测值）。#506 不设置 token budget，也不自动压缩或重置；这些提交不证明跨进程/设备恢复。
- **Core-1 结构化记忆适配器：** 本次 Core-1 切片新增只读 `SessionStateSnapshot` / `SessionStateSnapshotBuilder`，从现有 session-keyed 消息和 TCM interview task state 提取 USER_ORIGINAL、USER_CONFIRMED、APP_RESULT 与 source/evidence/chunk IDs；逐条校验 message owner；助手自由文本不提升为事实；sourceVersion 缺失保持 UNKNOWN；用户原话最多 8 条、每条 1,200 字符，结构事实最多 64 条、证据引用最多 64 条。构建器按消息 ID 升序归一输入后再选择最新有界记录。无 SQLite schema 变更、无持久化写路径、无 Native prompt 接线。最终验收只认本次修订后精确 HEAD 的 Flutter、Android arm64/JVM 与 Fork license 结果；旧 HEAD 的 CI 不替代新 HEAD。
- **Core-2 召回：** #498 MERGED，经典索引有 CandidateEvidenceBatch / ClassicEvidencePipeline；PR #507 候选将医案库适配为 CandidateEvidence，仍未进入本节基线；其当前精确 HEAD 的 Flutter、Android arm64/JVM 与 Fork license 检查已 SUCCESS。古籍章节 CandidateEvidence 仍未统一进入主线。所有 pending PR 均不能当作 master 已完成。
- **Core-2 排序：** #501 MERGED，LegacyOrderEvidenceRanker 显式输出 KEEP/DROP 和原因，严格复刻 LEGACY_QUERY_ORDER 与旧四条上限，不引入相关性分数；#504 MERGED，将经典内置资料 origin 修正为 APP_DATA。医案/古籍候选的来源专属上限仍通过 LegacyOrderEvidenceRanker 的参数复用旧行为。预算仍 UNKNOWN / NOT_APPLIED，排序不是语义排序。
- **Core-3/4/5：** ReasoningRequest/Response 生产接线、统一 ACTION_PROPOSAL 解析、逐能力确定性执行审计和跨层 E2E 仍待按 Core-1/Core-2 依赖推进。
- **工作流 I：** 用户 Markdown 书架保持 DEFERRED / NOT_AUTHORIZED；本轮不添加书架页面、数据库、Embedding、FTS5、ANN 或后台任务。
- **门禁：** 以本 PR 精确 HEAD 的 Flutter 全量回归/静态分析、Android arm64 APK+JVM 和 Fork license 检查为准；Branch validation 若 SKIPPED 不计 PASS。Find N2 安装升级、GPU/CPU 多轮、Activity/进程恢复和 TRACE 保持 LOCAL ONLY / UNKNOWN，最后由本地完成。
 
---
 
## 99. 2026-11-25 Core-1 / Core-2 / Core-4 并行切片状态（主线基线 2f8a33e）
 
- **主线基线：** `2f8a33eade2abc3b00b867345d1645f6cb5c89c2`；PR #505（只读 SessionStateSnapshot）和 PR #509（模型声明最大上下文元数据）已合并。Snapshot 未增加 SQLite schema/持久化写路径，也尚未接入 Native prompt。
- **Core-1 / PR #509：** MERGED，`ModelInfo.maxContextTokens()` 已在 LiteRT-LM v0.18.0 Native 串行加载任务中读取，并通过 MethodChannel / `LocalAiModelStatus` 暴露 OBSERVED/UNKNOWN；释放和完整性失败路径清空观测，读取失败不影响模型主加载。该值只代表模型文件声明的最大上下文长度，不是 App 输入预算，不推导百分比，不触发压缩/重置。合并前精确 HEAD `b8718d3f70abb04a9171fe0e2409f08f18c78989` 的 Flutter、Android arm64/JVM、Fork license 均 SUCCESS；Branch validation SKIPPED。
- **Core-2 / PR #507：** `work/core2-medical-case-candidates-20261125`，同步主线后 HEAD `0447651f1e89898538ee82e7c4fd6798cc3007c8`。将医案列表匹配投影为 CandidateEvidence，保留医案源序和首次命中 queryId；来源核验与内部序号定位状态独立；LegacyOrderEvidenceRanker 复刻旧两条上限，不打分。新 HEAD Fork license SUCCESS；Flutter全量回归 IN_PROGRESS；Android arm64/JVM 待新 HEAD Flutter 门禁后确认；Branch validation SKIPPED。
- **Core-2 / PR #511：** `work/core2-guji-candidates-20261125`，当前 HEAD `152abdbac5fc5d7ba21192fe5896b04396a44bde`。显式指定《灵枢》《针灸大成》的章节扫描适配为 CandidateEvidence，保留书目/章节顺序和每本书两条上限；`guji:<bookId>:<chapterIndex>` 精确回查章节。内部定位 PARTIAL，来源版本/纸本页码 UNKNOWN，摘录上限 1,400 字符并标记 TRUNCATED。该 PR 含 #507 医案依赖切片；#507 合并后复核 diff 必须收敛为古籍专属增量。上一个同步 HEAD 的 Flutter 被新 push 取消；当前 HEAD 的 Flutter/Fork license 需重新验收，Android arm64/JVM 待确认。
- **Core-4 / PR #510：** `fix/core4-headless-unknown-execution-20261125`，同步主线后 HEAD `fde64268a4def5dd87644b9ea9d12d4b8ef7fe4a`。执行器调用后抛异常时保留前序成功结果，将当前步骤记录 UNKNOWN 并停止后续步骤；UI 不触发模型解释，Trace 标记 BUSINESS_EXECUTION_UNKNOWN / PLAN_UNKNOWN。先前 HEAD 有一条新增测试错误期待工具显示名，已修正；最新同步 HEAD Fork license SUCCESS，Flutter/Android 仍须对精确新 HEAD 验收；Branch validation SKIPPED。
- **Core-3：** Native E4B 主对话缺统一 ReasoningRequest/ReasoningResponse 生产协议和 evidence ID 确定性回验。现有 LocalAiIntentResolution 是受限工具候选判别，不等同通用推理协议。下一切片先固定 responseKind、status、segments、evidence IDs、unknowns/conflicts 和 action proposal 的严格校验，再选择一个可回归知识问答路径接入；不先改全局 system prompt。
- **Core-2 剩余：** 经典索引、医案、古籍已有分源 CandidateEvidence 适配，但尚未统一成一个多源 CandidateEvidenceBatch；AssistantKnowledgeContextBuilder 仍负责请求编排与上下文装配。#507/#511 合并后再抽取轻量聚合接口，不改变 query 派生和 golden order。
- **工作流 I：** Markdown 书架持续 DEFERRED / NOT_AUTHORIZED，不启动。
- **门禁纪律：** 只认各 PR 精确 HEAD 的适用 CI；SKIPPED 不计 PASS；Find N2 实机证据保持 LOCAL ONLY / UNKNOWN。设备安装升级、Native 长会话 GPU/CPU、Activity/进程恢复和引用点击最后由本地验收。

---

## 100. 2026-11-25 Core-2 / Core-4 基于新主线的状态校准

- **当前 master 基线：** `7751015246aea012e42070562c0cf58e94f023a2`。本节以该提交为最新快照，覆盖历史 §99 的待合并状态描述；§97～§99 保留当时记录，不回写历史。
- **Core-2 医案候选 / PR #507：** 已合并，merge commit `7751015246aea012e42070562c0cf58e94f023a2`。`MedicalCaseEvidencePipeline` 将既有医案命中投影为 CandidateEvidence，保留医案源序与首次命中 queryId，明确区分来源核验状态和 App 内部序号定位；`LegacyOrderEvidenceRanker` 记录 KEEP/DROP 与旧两条上限，不引入相关性分数。合并前精确 HEAD `0447651f1e89898538ee82e7c4fd6798cc3007c8`：Flutter regression SUCCESS（run `45552591982`），Android arm64/JVM SUCCESS（job `139000178708`），Fork license SUCCESS（run `45552592656`）；Branch validation SKIPPED，不计 PASS。
- **Core-2 古籍章节 / 旧 PR #511：** 已关闭且未合并。旧分支同时携带 #507 医案实现，#507 squash 合并后出现重叠修改，故没有强行覆盖 master。
- **Core-2 古籍章节 / 新 PR #512：** 从当前 master `7751015246aea012e42070562c0cf58e94f023a2` 重建，分支 `work/core2-guji-candidates-master-7751015-20261125`，提交 `6d77872c23d484360d7e1a92b1e8b39695ba9e26`。差异收敛为 9 个文件，仅含古籍候选适配、上下文反查集成测试及对应架构/台账/许可证元数据；没有重新提交医案 pipeline、医案测试或排序器。其古籍内部章节定位为 PARTIAL，书目版本/纸本页码保持 UNKNOWN；1,400 字符截断显式标记 TRUNCATED。PR 地址：`https://github.com/just2512/nihaixia-app/pull/512`。
- **Core-4 旧 PR #510：** 已关闭且未合并。其旧 HEAD 落后新主线；没有直接合并旧分支。
- **Core-4 新 PR #513：** 从同一 master `7751015246aea012e42070562c0cf58e94f023a2` 重建，分支 `work/core4-unknown-outcomes-master-7751015-20261125`，提交 `0263db7d597afb776dcb6e97944cefccb270f06f`。仅修改 Headless dispatcher、结果处理、问诊页展示及三组定向测试：保留执行器抛异常前已完成步骤，将当前调用结果标为 UNKNOWN 并停止后续步骤；不重试、不重放、不补偿，不把 UNKNOWN 交给模型解释。PR 地址：`https://github.com/just2512/nihaixia-app/pull/513`。
- **本节记录时的 CI 快照：** #512 精确 HEAD `6d77872c23d484360d7e1a92b1e8b39695ba9e26` 的 Fork license run `45555110815` SUCCESS，Flutter run `45555110900` IN_PROGRESS，Branch validation SKIPPED，Android arm64/JVM 尚未出现；#513 精确 HEAD `0263db7d597afb776dcb6e97944cefccb270f06f` 的 Fork license run `45555188872` SUCCESS，Flutter run `45555188746` IN_PROGRESS，Branch validation SKIPPED，Android arm64/JVM 尚未出现。由于本次文档校准会产生新 HEAD，以上 Flutter 状态仅是旧 HEAD 快照；新 HEAD 必须重新触发并重新验收，不能继承。
- **文档校准后的精确 CI 状态：** #512 在补入 §100 和修正架构当前状态后，当前 HEAD 为 `ca965339b749ed8f64d2c3228370f36193a17640`（同一 PR 分支的文档校准提交）。PR Flutter run `45555574331`：Dart/Flutter 静态分析正在执行；Branch validation `139006791629` 为 SKIPPED。PR Fork license run `45555574383` SUCCESS。Android arm64/JVM 尚未由此 HEAD 触发。#513 当前 HEAD 仍为 `0263db7d597afb776dcb6e97944cefccb270f06f`：Flutter run `45555188746` 已完成静态分析及所有定向回归（含 Native/SQLite/检索黄金快照），正在执行全量回归；Fork license run `45555188872` SUCCESS，Branch validation SKIPPED，Android arm64/JVM 尚未触发。以上是本次记录时点，不得替代最终精确 HEAD 验收。
- **Core-1 Native 会话记忆：** 已合并项包括 RAG 不进入 Native recovery transcript（#493）、完整成功轮次/字符上限与整轮淘汰（#496）、按 SQLite conversation ID 隔离（#499）、Native KV Cache 当前 token 观测（#506）、模型文件声明 maxContextTokens 观测（#509）和只读结构化 SessionStateSnapshot builder（#505）。JVM 测试明确验证当前模型输入保留本轮 RAG，而 Native 恢复 transcript 只保留用户原话。Snapshot builder 已有单测和会话归属 fail-closed 检查，但尚未接入生产 Native ReasoningRequest/prompt；KV token 数及模型声明最大上下文长度都不是 App 输入预算。跨进程恢复仍 UNKNOWN。
- **Core-0/Core-2 剩余：** 五层 DTO 字段合同已冻结，但 ReasoningRequest/Response、BusinessActionProposal/ExecutionResult 尚未构成生产端到端协议；经典索引、医案、古籍已分别有 CandidateEvidence 来源适配（古籍待 #512 验收），但仍未统一成一个多源 CandidateEvidenceBatch。继续保留 retrieval golden order，不引入无证据的语义分数或字符/token 预算。
- **Core-3/4/5：** Core-3 仍需固定并验证模型响应协议与证据 ID；Core-4 的 UNKNOWN 保留切片待 #513 精确 HEAD CI；Core-5 跨层 E2E 尚未闭环。
- **工作流 I：** 用户 Markdown 书架仍为 DEFERRED / NOT_AUTHORIZED，不启动。
- **设备策略：** Find N2 安装升级、GPU/CPU 长轮次、Activity/进程恢复、上下文稳定性及 TRACE 真实证据全部留到最后由本地验收；云端 CI 通过不等于设备 PASS，不以设备验收阻塞云端实现。

---

## 101. 2026-11-25 Core-2 古籍候选合并与多源聚合、Core-4 新基线重建

- **当前 master 基线：** `cf08e7f65aba4a4196c222475b6b9176a54f620e`。PR #512 已在该提交合并；本节替代 §100 中 #512/#513/#514 仍待合并的旧状态快照，历史章节保留不回写。
- **Core-2 医案候选 / PR #507：** 已合并于前一基线，当前主线仍保留其候选来源序、首次 queryId 与旧两条上限行为。
- **Core-2 古籍候选 / PR #512：** 已合并，merge commit `cf08e7f65aba4a4196c222475b6b9176a54f620e`。`GujiEvidencePipeline` 为显式指定书目章节产出稳定 sourceId、query provenance 与 TRUNCATED 标记；每本书两条旧上限不变。书目版本/纸本页码继续 UNKNOWN，App 内部章节回链不等同于文献核验。
- **Core-2 多源聚合 / 旧 PR #514：** 原始分支基于 #512 合并前的 master，已重建并关闭旧 PR，未把旧许可证清单覆盖回主线。新 PR #516 从当前 master 独立重建：新增 `MultiSourceEvidencePipeline.combine` 和 `SourceAwareLegacyEvidenceRanker.rank`，查询 ID/证据 ID 按来源批次命名空间隔离，保留 sourceId 和调用方候选顺序；混合可用/失败来源为 PARTIAL，全失败为 FAILED，正常无命中为 MISSING；经典索引 4 条、医案 2 条、每本古籍 2 条旧限额仍明确，无分数、无 token/字符预算。当前仅新增可测试的聚合/排序组件，**尚未接入 AssistantKnowledgeContextBuilder 生产路径**，不能标记 Core-2 完成。
- **Core-4 / 旧 PR #513：** 因 #512 合并导致基线过期已关闭，未合并。新 PR #515 从当前 master `cf08e7f65aba4a4196c222475b6b9176a54f620e` 重建；保留执行器异常前已完成步骤，将当前步骤标 UNKNOWN 并停止，不重试、不重放、不补偿、不把 UNKNOWN 交给模型解释。新 HEAD CI 待验收。
- **Core-1 Native 会话记忆：** RAG 不写入 Native recovery transcript（#493）、有界完整轮次和淘汰（#496）、按 SQLite conversation ID 隔离（#499）、结构化只读 SessionStateSnapshot Builder（#505）、当前 KV Cache token 观测（#506）、模型声明 maxContextTokens 观测（#509）均已在主线。Snapshot Builder 尚未接入生产 Native ReasoningRequest/prompt；来源引用回查、更新/删除状态与真正的输入预算尚未闭环。模型 KV token 和模型声明 maxContextTokens 不是 App 的输入预算。
- **Core-0/3/5：** 五层 DTO 与源码映射已冻结；ReasoningRequest/Response、证据 ID 回验、BusinessActionProposal/ExecutionResult 的跨层生产协议和 E2E 仍待实现。不得先把未核验快照内容直接拼入模型上下文。
- **工作流 I：** 用户 Markdown 书架保持 DEFERRED / NOT_AUTHORIZED，不启动。
- **CI 与设备：** #516、#515 均须对各自精确新 HEAD 完成 Fork License、Flutter 全量回归、work 分支校验、Android arm64 APK/ABI 与 JVM 单测。旧 HEAD 的 CI 不继承。Find N2 安装升级、GPU/CPU 多轮、Activity/进程恢复与 TRACE 仍为最后本地验收项，云端 CI 不代替设备 PASS。

---

## 102. 2026-11-25 Core-4 UNKNOWN 合并与 Core-2 聚合分支重新基线

- **当前 master 基线：** `ff2de215c0ad3841e607ddf9da24ed60b0c5a9d0`。本节承接 §101 的历史快照；不回写 §101 当时正确的待合并状态。
- **Core-4 / PR #515：** 已于当前 master 合并，squash commit `ff2de215c0ad3841e607ddf9da24ed60b0c5a9d0`；PR 精确 HEAD `eb4fa82549470212e70c7e223795f47ee26a218a`。执行器抛异常时保留此前成功步骤，当前步骤标 UNKNOWN 并停止后续执行；不自动重试/重放，不将未知执行状态交给模型解释。PR Flutter 全量回归 `45557323007` SUCCESS，Android arm64 APK/ABI 与 JVM 单测 job `139015536986` SUCCESS，Fork License `45557322923` SUCCESS；同一精确 HEAD 的 work 分支 Branch validation push job `139012433697` SUCCESS。PR 事件中的 Branch validation 为 SKIPPED，不计作通过；通过依据是对应分支 push job。
- **Core-4 主线后验证：** squash merge 后 master HEAD 为 `ff2de215c0ad3841e607ddf9da24ed60b0c5a9d0`；该提交触发的 Flutter Quality Gate、Fork License boundary 和 Flutter tests 均已启动，记录时状态以 GitHub Actions 实际结果为准，不继承 PR HEAD 结果。
- **Core-2 / PR #516：** 原 HEAD `71784d43bffe0002cf6638563bbd67ef09100efe` 的 Flutter 全量回归、Android arm64/JVM、Fork License 及 work 分支 Branch validation 均已 SUCCESS；因 #515 先合入，#516 与 master 形成一前一后分叉，GitHub 将其标记为不可直接合并。当前分支按最新 master `ff2de215c0ad3841e607ddf9da24ed60b0c5a9d0` 重新构建单提交树，避免把旧 master 状态或旧文档台账覆盖回主线。重新基线后的 HEAD 必须重新跑全部适用 CI；此前旧 HEAD 结果不继承。
- **Core-2 当前未完成点：** #516 只提供统一多源 CandidateEvidenceBatch 和来源感知 KEEP/DROP 旧序策略，尚未接入 `AssistantKnowledgeContextBuilder` 生产路径。接线前需固定当前经典索引 → 显式指定古籍 → 医案的旧呈现顺序，保留每来源旧限额与 retrieval golden snapshot；不引入分数、向量检索或 token/字符预算。
- **Core-1：** SessionStateSnapshot 已有只读 builder、session ownership 校验与有限来源 ID，但尚未接入 Native ReasoningRequest/prompt；KV Cache token 与模型声明 maxContextTokens 不是 App 输入预算。继续保持 PARTIAL。
- **Core-3/5：** ReasoningRequest/Response 严格解析、引用 ID 回验、ACTION_PROPOSAL 与跨层 E2E 仍未形成生产闭环。可先做独立协议/负向验证，不接管 Native 调用链、不越过 Gate。
- **工作流 I：** 用户 Markdown 书架继续 DEFERRED / NOT_AUTHORIZED，不启动。
- **设备策略：** Find N2 安装升级、GPU/CPU 多轮、Activity/进程恢复与真实 TRACE 统一留到最后本地验收；云端实现和 CI 继续推进，不以设备验收阻塞。


---

## 103. 2026-11-25 Core-1 快照接入、Core-2 生产召回接线与当前 CI 门禁

- **当前 master 基线：** `e960363b7e32da540ecfe9a52da1204c3013c9d6`。本节承接 §102；不回写 §101/§102 当时正确的历史待合并状态。
- **Core-4 / PR #515：** 已合并于 `ff2de215c0ad3841e607ddf9da24ed60b0c5a9d0`。执行器异常时保留此前完成步骤，当前步骤 UNKNOWN 并停止后续步骤；不自动重试/重放。历史精确 HEAD 的 Flutter、Android arm64/JVM、Fork License 和 work 分支定向校验均通过。
- **Core-2 聚合/排序 / PR #516：** 已合并于当前基线 `e960363b7e32da540ecfe9a52da1204c3013c9d6`。多源 CandidateEvidenceBatch 命名空间隔离、来源状态聚合、SourceAwareLegacyEvidenceRanker KEEP/DROP 与旧数量上限已进入 master。
- **Core-2 生产接线 / PR #518：** 分支 `work/core2-production-context-wiring-master-e960363-20261125`，精确 HEAD `e1dfa77a6543a0f92b942d85fe8e2cf55b942a0a`。将经典索引 → 显式指定古籍 → 医案统一送入 MultiSourceEvidencePipeline，再统一 KEEP/DROP；保留既有渲染块、sourceId/backlink、classic 4 条、每本 Guji 2 条、medical 2 条与 6,500 字符呈现上限；单来源读取失败表示为 FAILED batch，不以无命中冒充成功。该精确 HEAD 的 PR Flutter 全量 `45565695850` 已 SUCCESS，Fork License PR `45565695728` 和 push `45565687936` SUCCESS，work 分支定向校验 `139039776393` SUCCESS；Android arm64 APK/ABI/JVM job `139042569180` 在本节记录时仍 IN_PROGRESS，故尚未合并。旧 HEAD 结果不外推至后续修改。
- **Core-1 会话记忆输入 / PR #519：** 分支 `work/core1-session-snapshot-native-input-master-ff2de-20261125`，本轮文档校准前代码 HEAD `d2b4f78da1a34d7fdde1e32e3a73bb0b576c4928`。将持久化当前 conversation transcript 与该会话 TCM task state 投影为只读 SessionStateSnapshot；以 16,000 UTF-16 code units 上限格式化 USER_ORIGINAL、USER_CONFIRMED、MODEL_INFERRED、APP_RESULT、SOURCE_REFERENCE；snapshot 通过独立 MethodChannel 字段与 RAG 分离传入 Native；Native 校验 active SQLite conversation ID、header 与大小。快照不进入 Native recovery transcript，恢复仍只保留原始 user text 与成功 assistant reply。读失败显式 UNKNOWN，task state 读取不完整为 PARTIAL；无数据库 schema 改动、无自动压缩、无 token budget 推断、无跨进程 Native Conversation 恢复承诺。
- **Core-1 精确 HEAD CI：** 当前 #519 的 Fork License PR `45566346420` 与 push `45566211108` SUCCESS；Flutter PR 全量 `45566346338` 和 push `45566211119` 在生成该台账快照时仍 IN_PROGRESS；push 分支校验 job `139041525125` 的 Static analysis 已 SUCCESS，changed tests 正在执行，PR 事件 branch-validation 的 SKIPPED 不计作通过；Android arm64/JVM 尚未因完整门禁放行而开始。后续代码/文档提交会改变 HEAD，必须重新核验最终 HEAD 的全套适用 CI。
- **Core-3 协议 / PR #517：** 已有独立 ReasoningResponse v1 DTO、fail-closed decoder 与请求级 requestId/evidence ID/registered capability 校验测试；不执行 ACTION_PROPOSAL，也未接入 Native 生产发送链。当前分支仍基于旧 `ff2de215...`，与 master `e960363...` 不同，尚待按最新 master 重新基线并重跑 CI；不得标记 Core-3 完成。
- **Core-0 与 Core-5：** Core-0 的源码映射和五层输出责任继续以本架构文档为准；Core-5 的跨层 E2E、真实引用回填、模型提案→权限验证→确定性执行→结果解释闭环仍未形成，状态 PARTIAL/MISSING 按具体证据填写。
- **工作流 I：** 用户 Markdown 书架继续 DEFERRED / NOT_AUTHORIZED，不启动。
- **设备策略：** OPPO Find N2 安装升级、真实 E4B 多轮、GPU/CPU 切换、Activity/进程恢复、会话隔离和 TRACE 真机证据统一留到云端可实现工作全部完成后本地验收；云端 CI 不代替设备 PASS，也不以设备验收阻塞 Core-0～Core-5 云端工程工作。


---

## 104. 2026-11-25 Core-1 合并收口、Core-2 生产接线确认与 Core-3 契约切片重建

- **主线基线：** `61e63c7309787acf0867d9503532b405f5a0e5e9`（PR #519 合并提交）。本节只记录该 SHA 及后续 Core-3 独立分支的证据；不回写 §101～§103 的历史状态。
- **Core-2 生产召回/排序接线 / PR #518：MERGED。** merge commit `dd2d410a3c8b42ae53f3ca8189d54427ba7869da`。`AssistantKnowledgeContextBuilder.buildAsync` 已将 classic → 显式指定 Guji → medical 三类候选统一接入 `MultiSourceEvidencePipeline` 与 `SourceAwareLegacyEvidenceRanker`；保留 classic 4、每本 Guji 2、medical 2 旧上限、既有 sourceId/backlink 和 6,500 字符呈现上限。精确 HEAD `e1dfa77a6543a0f92b942d85fe8e2cf55b942a0a`：Flutter regression SUCCESS（run `45565695850`）、Android arm64/JVM SUCCESS（job `139042569180`）、Fork License SUCCESS（run `45565695728`）；push Branch validation SUCCESS（job `139039776393`）；PR 事件 Branch validation SKIPPED 不计 PASS。
- **Core-1 Native 结构化记忆输入 / PR #519：MERGED。** merge commit `61e63c7309787acf0867d9503532b405f5a0e5e9`，精确 HEAD `b7f0a2c8e26a9e26ecd32cc0b28e50f7b417c248`。当前会话的结构化 SessionStateSnapshot 已通过独立 MethodChannel 字段接入普通文本 Native 输入，保留 provenance 与来源 ID；16,000 UTF-16 code units 上限；Native 校验当前 SQLite conversation ID、header 与大小；快照与 RAG 分离且不进入恢复 transcript。Flutter regression SUCCESS（run `45567153037`）、Android arm64/JVM SUCCESS（job `139047455663`）、Fork License SUCCESS（run `45567152870`）；push Branch validation SUCCESS（job `139044620328`）；PR 事件 Branch validation SKIPPED 不计 PASS。该切片不声称跨进程恢复、自动压缩或模型 token budget 已完成。
- **Core-3 / 新 PR #520：** 从上述当前 master 创建独立分支 `work/core3-reasoning-contract-master-61e63c7-20261125`。只新增不可变 `ReasoningResponse` / `BusinessActionProposal` DTO、严格版本化 `ReasoningResponseCodec.decode` 与负向测试；校验 requestId、schemaVersion、字段白名单、responseKind/status 一致性、当前 ranked evidence IDs、known candidate IDs 和调用方传入的 capability allowlist。ACTION_PROPOSAL 仍只是未可信提案，不执行、不授权、不重放；不接入 Native 主发送链，不改变 prompt、数据库或授权 Gate。Fork License/REUSE 清单已同步，权属状态仍为 OWNERSHIP_EVIDENCE_REQUIRED。
- **Core-3 状态：PARTIAL / CONTRACT-ONLY。** 该协议切片不能标记 Core-3 生产完成。下一步先让精确 HEAD Flutter 静态分析/全量回归、Fork License、work 分支定向验证及 Android arm64/JVM 适用门禁通过；合并后再单独规划 Native 响应封装与一条知识问答路径接线。真实证据解析、来源回填、生产 capability registry 与动作执行仍须由代码侧实现。
- **Core-0/Core-1/Core-2：** Core-0 五层契约已冻结；Core-1 本轮 prompt 输入边界已合并，但跨进程恢复与真实模型 token/input budget 仍 UNKNOWN；Core-2 生产上下文接线已合并，黄金查询输出仍需持续作为回归门槛。
- **Core-4：** PR #515 已合并，执行器异常导致的副作用状态未知时保留 UNKNOWN 并停止后续步骤，不自动重试/重放；不得把 UNKNOWN 交给模型解释。
- **Core-5：** 仍未完成五层跨层 E2E；需覆盖模型输出引用 ID → App 回验 → UI 本地来源回填，以及 ACTION_PROPOSAL → registry/权限/typed args → 确定性 executor → ExecutionResult 回流。不得将单元测试或契约 DTO 存在等同端到端完成。
- **工作流 I：** 用户 Markdown 书架保持 DEFERRED / NOT_AUTHORIZED，不启动。
- **设备策略：** Find N2 安装升级、E4B GPU/CPU 多轮、多媒体、Activity/进程恢复、会话隔离及端到端 TRACE 仍统一留到云端工作全部完成后本地验收；不作为云端 Core-3～Core-5 开发阻塞。



---

## 105. 2026-11-25 Core-3 响应契约合并与 Core-2 证据交接重新基线

- **当前集成基线：** `cb05913cdc3cf6423f67e25ef4328313c83d2024`。PR #520 已合并；本节不回写 §103/§104 的历史快照。
- **Core-3 / PR #520：MERGED。** 合并提交 `cb05913cdc3cf6423f67e25ef4328313c83d2024`，精确 HEAD `b2707a11b2d58be6393eefb9732c2495c3f9f309`。新增不可变 `ReasoningResponse` / `BusinessActionProposal` DTO、严格版本化 `ReasoningResponseCodec.decode` 与负向测试；校验 schemaVersion、requestId、字段白名单、responseKind/status、一轮请求内的 ranked/known evidence IDs，以及调用方传入的 capability allowlist。ACTION_PROPOSAL 只是未可信数据，不执行、不授权、不重放。Flutter tests run `45582855425` SUCCESS（Flutter regression 与 Android arm64 APK/JVM job 均 SUCCESS）；Fork License run `45582855461` SUCCESS；PR 事件 Branch validation SKIPPED 不计 PASS。该切片仍为 CONTRACT-ONLY，不代表 Native 生产接线。
- **旧 Core-2 / PR #521：CLOSED / SUPERSEDED，未合并。** #520 合并后，#521 仍基于旧 master `61e63c7309787acf0867d9503532b405f5a0e5e9`，GitHub 判定文档冲突；旧 HEAD CI 不继承。原代码和不可变返回边界修复已移植到新分支，不强行合并旧文档树。
- **Core-2 → Core-3 证据交接 / PR #522：OPEN / DRAFT。** 从最新 master `cb05913cdc3cf6423f67e25ef4328313c83d2024` 派生 `work/core2-evidence-handoff-master-cb05913-20261125`。新增 `AssistantKnowledgeContextBuildResult` / `AssistantKnowledgeEvidenceReference` 与 `buildWithEvidenceAsync`，保留旧 `buildAsync` String API；`knownEvidenceIds` 包含本轮全部召回候选（KEEP/DROP），`rankedEvidence` 只包含完整落入既有 6,500 字符上下文的 KEEP 块，并提供 evidenceId → sourceId 映射和独立 `evidenceIndexContext`。返回的证据列表采用不可变包装并有测试；没有变更 query/order/source caps/golden behavior，不接入 Native prompt，不执行工具，不把结构化 formula/herb/acupuncture 等冒充 CandidateEvidence。
- **PR #522 验收状态：IN_PROGRESS。** 代码与测试已移植并同步本架构源码映射；初始代码 HEAD `ce2b7a2706c7c654b6ceb2b952e0a51f41b380b6` 的 Flutter run `45585881911` 在文档更新前仍 IN_PROGRESS，Fork License run `45585881381` SUCCESS；由于本轮随后更新了架构和台账，以上结果不作为最终 HEAD 验收。最终 HEAD 必须重新完成 Flutter regression/static analysis、Android arm64/JVM 与 Fork License；Branch validation SKIPPED 不计 PASS。
- **Core-0：** 五层 DTO、责任边界、真实调用入口和失败语义均已有架构映射；本次修正 #518/#519 已合并、#520 已合并及 #522 待合并状态。仍需在后续 Native Request/Response 接线后复核行号与调用链，不能以文档映射代替运行时代码。
- **Core-1：** #519 云端输入接线已合并；KV Cache token、模型声明 maxContextTokens 和 formatter 字符上限均不是 App 可用 token/input budget；跨进程 Native Conversation 恢复与自动压缩仍 UNKNOWN / NOT IMPLEMENTED。
- **Core-2：** #518 多源生产召回/排序已合并；#522 只补齐 request-local evidence identity handoff。未完成前，模型不得引用未显式提供的 evidence ID；未接入 Native 推理。
- **Core-3：** #520 响应 DTO/decoder 已合并；下一切片先实现不可变 ReasoningRequest 与确定性 prompt formatter，再以单条本地知识问答路径接入 Native；空回复、解析失败、错 requestId、未知引用必须 fail-closed。禁止一次性替换全局 prompt。
- **Core-4：** #515 UNKNOWN 执行状态保留和停止后续步骤已合并；仍需审计能力级参数 schema、权限与用户确认、模型提案到既有 ToolExecutionPlan/Headless executor 的显式适配和结果回流。不改变唯一 ai_access / Native AiModelAccessGate。
- **Core-5：** 尚无覆盖「请求装配→模型响应解码→证据 ID 回验→本地来源回填」及「动作提案→能力门禁→确定性执行→ExecutionResult→解释」的跨层 E2E。单元/契约测试不计作 E2E 完成。
- **工作流 I：** 用户 Markdown 书架继续 DEFERRED / NOT_AUTHORIZED，不启动。
- **设备策略：** Find N2 安装升级、E4B GPU/CPU 多轮、多媒体、Activity/进程恢复、会话隔离和端到端 TRACE 仍统一放在云端工作全部完成后本地验收；设备验收不阻塞云端 Core-0～Core-5 继续实现。


---

## 106. 2026-11-25 Core-3 ReasoningRequest 请求契约与有界格式化

- **主线基线：** `a43989636101d267cd2ab96fe6a4eee1a89ba522`（已包含 PR #522 Core-2 evidence handoff）。旧 PR #523 的分支从 `cb05913...` 派生；其 Flutter 回归被 changed-only color audit 的 `git diff FETCH_HEAD...HEAD` 无 merge-base 错误提前终止，Dart analyze/tests 全部 SKIPPED，不是代码断言失败，也不能记 PASS。该旧分支需要重建，不能强行合并旧文档树。
- **新切片 / 预期 PR #524：** 从当前 master `a43989636101d267cd2ab96fe6a4eee1a89ba522` 创建独立分支 `work/core3-reasoning-request-master-a439896-20261125`，移植请求 DTO 与定向测试并增加完整元数据字符边界。
- **新增契约：** `ReasoningRequest` 固定 requestId、sessionId、原始 userText、mode、responseSchemaVersion、可选 SessionStateSnapshot、ranked evidence references、known candidate IDs 和确定性 execution results。构造时 fail-closed 校验请求标识/会话归属/schema v1、ranked IDs 唯一且属于 known IDs、known IDs 无重复、execution invocation ID 无重复。
- **执行结果边界：** `ReasoningExecutionResult` 仅接受 App 投影值；SUCCEEDED 必须同时具有 resultValues、sourceIds 且不得带 failureCode；NOT_STARTED 不得携带执行参数或结果；FAILED/UNKNOWN 必须有稳定 failureCode 且不得携带 resultValues/sourceIds，UNKNOWN 保留原状态，不允许模型将其升级为成功。该 DTO 尚无生产 adapter 从全部 `AssistantToolResult` 自动构造，不宣称 Core-4 完成。
- **Prompt formatter：** `ReasoningRequestPromptFormatter` 只输出补充元数据；原始用户文本继续通过现有 Native text 参数单独传递，证据正文仍来自既有知识上下文。完整 SessionStateSnapshot 只经现有 Native `session_state_context` 专用字段传递，supplement 只携带 sessionId/revision/status 和 contentTransport 标识，避免同一轮重复注入记忆正文；UNKNOWN/SESSION_MISMATCH snapshot 不暴露 facts/evidenceReferences/activeTaskId。补充 response schema required fields/kinds/model statuses 与动作权限边界说明。
- **有界条件：** 补充元数据上限为 24,000 UTF-16 code units；超限抛出明确错误并阻止请求，不静默截断证据 ID 或执行结果。该值仅是补充元数据字符上限，不是 Native 总输入预算、模型 token 预算或自动压缩机制。
- **当前边界：** 不修改 MainActivity、LocalAiService 或统一对话发送链；不向 Native 注入新 prompt，不改变 GPU/CPU fallback、Native queue、唯一 ai_access Gate 或工具执行；该 PR 仅完成 Core-3 request contract asset。
- **验收：** 新分支代码/测试、许可证和架构台账已经按 a439896 基线组成单次集成提交；新 HEAD 的 Flutter static analysis/regression、Fork License、work branch validation、Android arm64/JVM 尚待 GitHub Actions 精确 HEAD 结果。SKIPPED 不计 PASS；任何代码/文档后续提交均需重跑。
- **Core-3 后续：** 先将 #522 evidence ID/sourceId handoff 和本 DTO 组装到一个独立 learning knowledge path，再把 Native response 交给 #520 decoder；requestId、rankedEvidence、knownEvidenceIds 与当前请求绑定。验证通过后才逐步适配其他模式。
- **Core-5：** 仍未完成；必须验证模型 JSON 行为、引用回填、空/坏响应 fail-closed、来源点击回查，以及 ACTION_PROPOSAL 到现有 capability/auth/user-confirmation/typed args/executor/ExecutionResult 闭环。设备 TRACE 留到云端完成后本地执行。
- **工作流 I：** Markdown 书架仍 DEFERRED / NOT_AUTHORIZED，不启动。

---

## 109. 2026-11-26 P0 AI 知识解读语义重构与当前条目自动上下文传递

- **最新主线基线：** `20ef6ae27cad6732f1cf9d16d8e52f97f0f682d0`，包含并行 Core-4 执行结果适配器及对应架构/清单变更。为避免覆盖主线并行提交，P0 已在独立分支 `work/ai-knowledge-interpretation-current-master-20261126` 上重建。当前交付 PR #548，HEAD `2bbc2214d9b162e1fa70968d35844d708788c089`。
- **根因：** 旧详情页通过 `initialPrompt` 把完整自然语言包装、JSON、版本/来源内部标识填入 composer；页面点击只是预填，未直接执行“解读”。
- **解读策略：** `AiContextPromptBuilder.buildKnowledgeEntryInterpretationIntent()` 生成短用户意图；`buildKnowledgeEntryModelContext()` 生成独立模型上下文。输出聚焦知识关系、整体结构、配伍逻辑和条目中特殊说明，不逐字段复述；明确区分条目记载、基于条目的归纳和 MISSING/UNKNOWN。证据不足时直说，不凑篇幅。
- **知识上下文：** 点击后等待模型就绪及情境会话初始化，再自动提交一次短意图；不把 JSON/版本/sourceId/backlink 放入输入框，也不自动弹出键盘。每次 learning turn（含后续追问）都按 typed `contextRef` 重新解析当前 App 条目并校验锚点/版本；失效时 fail-closed。完整 `module/title/content` 经 `ReasoningKnowledgeAnswerAdapter.createContextualEntryContext()` 以独立 model-only knowledge context/request-local evidence 进入 Core-3；App sourceId/backlink 只用于本地来源映射和引用回填，不进入用户消息或模型自然语言正文。
- **医学事实边界：** 不新增药物、剂量、主治、禁忌、来源、临床证据或未提供规则；不把条目中的经验性记载扩张成已验证疗效或患者用药建议。
- **回滚边界：** P0 只修改知识解读语义、条目自动上下文传递和详情入口；Android IME/键盘避让由独立 P1 PR #550 处理。

---

## 110. 2026-11-26 P0 证据映射与测试夹具修正

- **Evidence 映射：** 当前解析条目绑定一个 request-local evidenceId；App sourceId/backlink 保存在 `AssistantKnowledgeSourceReference` 内部用于 UI 引用回填。Formula backlink 使用真实 `assets/data/formulas.json#id=...` 定位，不将 anchorId 伪装成文件路径。
- **严格响应验证：** 单条目成功引用测试的 knownEvidenceIds 仅包含本轮 evidence；响应 omittedEvidenceIds 必须属于本轮已知集合。未知 ID 仍由 decoder fail-closed 拒绝，未修改生产校验规则。
- **测试初始化：** 资产读取测试先调用 `TestWidgetsFlutterBinding.ensureInitialized()`；针灸入口 widget test 使用隔离 SQLite FFI 数据库。
- **静态分析修正：** 处理 const 构造断言不允许运行时 trim、移除重复 medical-cases switch case；修正新测试中未正确插值的 databaseSequence，避免 unused-variable warning。失败测试保留并逐项修复，不关闭门禁、不降低断言。
- **当前 HEAD：** `2bbc2214d9b162e1fa70968d35844d708788c089`。旧基线的 PASS/FAIL 不继承。最新 HEAD 当前 License SUCCESS；Flutter 分支验证因并发工作流取消了一次，PR 回归运行仍在执行，取消状态不计 PASS。

---

## 111. 2026-11-26 七类知识详情页统一接入 AI 解读

- **迁移范围：** 现有明确提供“问 AI 解读当前条目”的七类详情入口已统一迁移：方剂 `formula`、本草 `herb`、穴位 `acupoint`、针灸处方 `acupuncture-prescriptions`、医案 `medical-cases`、六经 `meridian`、内经条文 `neijing-entries`。
- **统一调用行为：** 七类详情页都不再把 `build*KnowledgeEntry()` 生成的长文本填入 `initialPrompt`；改为短意图、`autoSendInitialMessage=true`、`resolveContextualKnowledgeEntry=true`。完整条目每轮后台重新解析。旧 `initialPrompt` API 仍保留给其他兼容/自由输入场景。
- **模块分析重点：** formula=整体组方和药物角色关系；herb=条目特性/功用之间联系；acupoint=经络归属/定位/操作关系；acupuncture-prescriptions=穴位安排和条目说明结构；medical-cases=症状/诊断/病机/治法/方药之间的病例证据链，不泛化单一医案；meridian=六经病机线索和概念关系；neijing-entries=经典关键词义、句间关系、上下文和理论逻辑。
- **测试：** 七类入口各有 contextual-entry Widget 测试，断言 `initialPrompt == null`、短用户意图、自动提交和精确条目解析；新增 `test/acupuncture_contextual_entry_test.dart` 覆盖针灸处方实际入口。Prompt builder 与 Reasoning adapter 测试覆盖内部上下文、request-local evidence/citation 和禁止复述规则。
- **范围排除：** 经典/古籍选中段落后针对所选文本的自由提问，不是“解读当前详情条目”入口；保留原有自由提问行为，不强行套用当前条目 resolver。
- **License 清单：** 新测试已加入 `docs/fork-license-file-inventory.json` 和 `.reuse/dep5`；当前清单 1006 changed / 842 added / 164 modified / 15 deleted，新增测试分类 FORK_COMMERCIAL，rights status 为 OWNERSHIP_EVIDENCE_REQUIRED。
- **验收状态：IN_PROGRESS。** PR #548 最新 HEAD 的 License job SUCCESS；Branch validation/Flutter regression 仍需以当前 HEAD 的最终 Actions 结论为准。Find N2 实机 E4B 解读质量、多轮追问、完整 request TRACE 未验证，均为 UNKNOWN。不得将 Widget/CI 测试冒充实机 PASS。
- **回滚：** 七类入口与 P0 adapter/prompt 属同一个 PR #548；P1 键盘布局仍单独 PR #550。
---

## 112. 2026-11-26 P1 情境 AI 输入框 Android IME 避让

- **依赖状态：** P0 知识条目解读 PR #548 已合并，merge commit `35e0cd8d65bb9f1c8d13a3f9489c7c1ffa74b088`。P1 PR #551 已从依赖分支重定向至 `master`；当前 master 基线为上述 merge commit。
- **分支/HEAD：** `work/ai-contextual-keyboard-current-master-v3-20261126`，当前代码 HEAD `a326cc01df124b29c098116f8451474039a229ad`。该分支最初以 P0 分支为父级；P0 已通过 merge commit 集成，P1 仍独立提交与独立 PR。
- **布局根因：** 情境助手窄屏走 `showModalBottomSheet + DraggableScrollableSheet`，Find N2 内屏走 `showFoldAwareDialog + Dialog`；内部助手 Scaffold 显式 `resizeToAvoidBottomInset=false`，避免 ColorOS 双重扣减。窄屏 sheet 未消费实时 `viewInsets`；fold-aware route 原先冻结 route-open 时的 MediaQuery 快照，导致弹窗打开后系统键盘变化无法传入。
- **窄屏修复：** `ContextualAiPanel` 的 bottom-sheet 外层读取实时 `MediaQuery.viewInsets.bottom`，通过 180ms `AnimatedPadding` 抬升/缩短整个 sheet；键盘可见时 DraggableScrollableSheet 初始扩展到允许上限。内部 Scaffold 不额外 resize。
- **宽屏修复：** Dialog 使用自身 IME inset padding，只执行一次避让；对助手子树回填外层实时 viewInsets，保留助手隐藏非必要头部内容的能力，不再叠加第二层 AnimatedPadding。
- **折叠路由修复：** `showFoldAwareDialog` 保留打开弹窗时的 displayFeatures/窗口几何作为铰链定位依据，只从当前 route MediaQuery 动态更新 `viewInsets`。
- **自动化测试：** `test/contextual_ai_panel_layout_test.dart` 覆盖 402dp outer bottom-sheet、775dp inner side-panel；断言键盘出现时 composer/send 均在 IME 上方，输入内容保留，收起后恢复。 `test/fold_aware_routes_test.dart` 验证 fold-aware dialog 从 0 实时更新到 280dp viewInsets。
- **CI 状态：** 基于旧 base 的历史运行不能继承；PR #551 重定向至新 master 后，必须对最终 HEAD 重新完成 Branch validation、全量 Flutter regression、Android arm64/JVM 与 Fork license。SKIPPED 不计 PASS。当前等待新 base 对应的精确 HEAD CI。
- **设备验收：** Find N2 外屏 bottom-sheet、内屏 side-panel、ColorOS 输入法出现/收起、发送后键盘状态、折叠/展开切换尚未执行，均为 UNKNOWN；留到全部云端工作完成后本地验收。
- **风险与回滚：** Dialog 自带 inset 与子树回填需避免重复 resize；P1 可独立 revert，不改变全局键盘策略或 AI 请求协议。

## 107. 2026-11-25 Core-2 合并事实与 Core-4 执行底座复核补充

- **Core-2 基线修正：** PR #522 已合并，commit `a43989636101d267cd2ab96fe6a4eee1a89ba522`；精确 HEAD `4967767d2e4673fabe48f9e5b6c00e87922c06d5` 的 Flutter regression、Android arm64/JVM、Fork License 均 SUCCESS。§105 的 #522 OPEN/IN_PROGRESS 是合并前历史快照，由本节更正，不回写历史。
- **旧 PR #523 处置：** 旧分支基于 #520 合并前 `cb05913...`，在 #522 合并后与 master 落后一个提交，GitHub compare 显示 diverged，`mergeable=false`；不强行合并。旧 HEAD 在 `7cd1f38...` 上静态分析曾暴露一项可空字段访问错误，已修为 `sessionState!.sessionId`；在之后的 `84cb57e...` push Branch validation 中 Static analysis 为 SUCCESS，但 PR 事件的 Flutter regression 与 Android arm64/JVM jobs 为 SKIPPED。分支后来因 stale merge-base / changed-only diff 无法形成可用的完整回归证据而关闭；任何 SKIPPED 均不计 PASS。新分支以 `a439896...` 为父提交，不继承旧 CI。
- **Core-3 / PR #524：** `ReasoningRequest`、`ReasoningExecutionResult`、`ReasoningEvidenceReference`、`ReasoningRequestPromptFormatter` 已移植到以当前 master 为基线的独立分支。formatter 明确给模型 response schema、required fields、response kinds/status、requestId 和证据/动作边界指令；补充元数据硬上限为 24,000 UTF-16 code units，超限抛错阻断请求；它不是 Native 总输入预算/token预算。原始用户文本与 evidence bodies 沿用现有 Native text / bounded knowledge context 字段。
- **Core-4 执行路径：** 18 个 Headless executor 与 4 个多步骤 plan-eligible 工具是两个不同集合。当前 E4B 意图分类是受约束 select/plan/clarify/none 分类器，不是 Core-3 ReasoningResponse；模型不产参数，App 从原始文本提取参数并对整计划预检。Dispatcher 按顺序执行、遇非 SUCCEEDED 停止、异常变 UNKNOWN 且不重试；结果 handler 只在全步骤成功、参数/来源有效时允许 AI 汇总。当前执行底座已有，但 BusinessActionProposal→权限确认→typed args→既有 executor→真实 ExecutionResult 回流仍 MISSING。
- **Core-4 授权风险：** 当前 multi-step flow 依赖用户明确请求、严格候选白名单和全计划参数校验；静态代码未显示模型 plan 解析后的第二次确认 UI。不能因此宣称 ACTION_PROPOSAL 已有单独用户确认。未来 ReasoningResponse proposal 必须新增 App-owned consent/policy gate，不能只因 capability registered 即允许执行。能力参数目前为 text/date/time/integer/choice，缺统一版本化 schema、单位/数值上下限、对象数组、跨字段约束、敏感度/副作用/幂等/取消策略。
- **测试范围：** 已有 dispatcher、plan builder、result handler 的定向测试覆盖候选外 ID、Page-only、能力 ID 不匹配、计划长度、参数预检、执行失败停止、异常转 UNKNOWN、结果来源校验；本轮静态审计不是对所有既有测试重新执行。PR #524 的新增 request DTO/formatter 测试需以最终 HEAD 全量 CI 证明。
- **下一切片：** PR #524 只做 Request/formatter contract；其后 Core-3 Adapter 必须先在空 capability allowlist 下完成单一 learning knowledge path 的 Request→Native raw text→Response decoder→evidence ID→sourceId mapping→UI 回填。之后才做 Core-4 proposal gate/typed args，不把 action proposal 提前接入 Dispatcher。
- **Core-5：** 仍无五层端到端闭环；覆盖模型响应、来源点击、动作授权、真实确定性结果和失败/UNKNOWN 的 E2E 尚未完成。设备实测在云端工作完成后由本地最后执行。
- **工作流 I：** 用户 Markdown 书架保持 DEFERRED / NOT_AUTHORIZED。


---

## 108. 2026-11-26 Core-3 learning-only 生产接线合并与 Core-4 执行结果投影启动

- 当前 master 基线：e2cdc1c1541eea369a5135d91c1bf9eb0891669a。本节以该 SHA 为准；不把过期 Core-3 分支或旧 SHA 的 CI 当作当前主线证据。
- Core-3 / PR #540：MERGED。merge commit 与当前 master 均为 e2cdc1c1541eea369a5135d91c1bf9eb0891669a，PR head 为 a91a1f1c7086276edd67eb786b58ead8ed8e2563。仅把显式 learning 与 automatic entity-hit learning 接入 Core-3 结构化路径；普通问答、问诊、工具及术数其他模式继续走既有路径。
- PR #540 精确 HEAD 验收：push Branch validation run 45640475753 的 Static analysis、changed Dart/Kotlin tests 和 Android arm64 Debug APK 均 SUCCESS；push Fork License run 45640475501 SUCCESS。PR run 45640489331 全量 Flutter regression SUCCESS，Android arm64/JVM verification job SUCCESS；PR Fork License run 45640489382 SUCCESS。PR 事件的 Branch validation 为 SKIPPED，不计 PASS。合并后 master HEAD e2cdc1c 的 Flutter Quality Gate run 45645208230、全量 Flutter regression/Android arm64 run 45645208383、Fork License run 45645208246 均 SUCCESS。
- Native 两阶段历史边界：Native 生成结构化原文后不直接提交成功 transcript；在把 raw JSON 返回 Dart 前，先由此前已完成 transcript 重建 live Conversation，避免 raw JSON 留在后续 KV 上下文。Dart 校验 schemaVersion、requestId、ranked evidence IDs 与 source 映射；通过后才 finalize 规范化自然语言答案；失败走 reject。finalize/reject acknowledgement 丢失时状态保持 UNKNOWN，不自动重放模型推理。
- 证据与记忆隔离：原始 userText、SessionStateSnapshot、RAG evidence body 和 Request supplement 分开传输；supplement 上限为 24,000 UTF-16 code units，仅为字符边界，不是模型 token budget。普通答案不暴露 sourceId/evidenceId/本地路径；来源导航保留在 App 内部折叠入口。学习路径 capability allowlist 为空，ACTION_PROPOSAL 被拒绝。
- Core-3 状态：PARTIAL。learning-only 生产路径已接线；其他模式的统一 Request/Response 接入、ACTION_PROPOSAL 与 Core-4 之间的受控交接，以及 Core-5 跨层 E2E 尚未完成。Find N2 实机 TRACE 仍留到云端工作全部完成后本地验收。
- Core-4 新切片：从当前 master 派生 work/core4-execution-result-projection-master-e2cdc1-20261126，提交 d725e963dfff706d2b84565704b7fd7e49e95083。新增 ReasoningExecutionResultAdapter.fromAssistantToolResult：只接受已登记 Headless executor 的 AssistantToolResult；SUCCEEDED 必须经过结果/来源/实际参数验证；FAILED 不带结果值/来源；UNKNOWN 原样保留；NO_RESULT 与 CANCELLED 以两个稳定 failureCode 显式表达，适配 v1 冻结状态集合。新增正负向测试，并同步 Fork License inventory / REUSE DEP5。当前尚未将该 adapter 接入 Native tool-explanation 请求，不能声称 Core-4 生产回流已完成。
- Core-4 后续硬门槛：ACTION_PROPOSAL 必须绑定当前 requestId 和本轮 App-owned capability allowlist；能力参数采用严格 schema，拒绝额外字段、缺参猜值和单位不明；用户必须通过 App 独立确认；确认后才允许转换为现有 ToolExecutionPlan 并由 HeadlessToolDispatcher 执行。执行状态 UNKNOWN 不重放、不由模型提升为成功；Page-only 或未登记能力不允许调用。
- Core-5：仍缺少从结构化推理输入、实际工具执行、真实 ExecutionResult 回流、来源核验到最终展示/持久化的完整 E2E。合同单测/投影适配器不等同端到端完成。
- 工作流 I：用户 Markdown 书架继续 DEFERRED / NOT AUTHORIZED，不启动。
- 设备策略：Find N2 安装升级、GPU/CPU 多轮、多媒体、Activity/进程恢复、会话隔离和 TRACE 仍统一留到云端工作结束后本地验收，不阻塞 Core-4 云端实施。


---

## 113. 2026-11-26 Core-4 ACTION_PROPOSAL App-owned Gate 契约切片（重基线）

- **基线与分支：** 从当前 master `2c5b29b55a6034dd8fd2b03db14f42d4684103fa` 派生/重基线 `work/core4-action-proposal-gate-contract-20261126`；原切片基于旧 master `20ef6ae27cad6732f1cf9d16d8e52f97f0f682d0`。当前提交只保留 Gate 源码/测试，并将 architecture、执行台账、REUSE 与 license inventory 重新叠加到 P0/P1 已合并的主线内容上。
- **新增实现：** `ReasoningActionProposalGate` 只处理 Core-3 输出的未可信 `ACTION_PROPOSAL`，不执行工具。准备阶段校验 responseKind/status、32 位十六进制 requestId 与当前请求绑定、App 本轮 capability allowlist、四个既有 plan-eligible Headless capability、Router/Dispatcher capability 对应关系和具体参数约束；成功只返回不可变确认预览，不返回 ToolExecutionPlan。
- **参数边界：** dosage 复用 `DosageToolService.validateArguments`；solar_terms 只接受 App 节气白名单字段和值；yuxiaji_omen、sanshan_lingqian 不允许模型提供本地时间/抽签序号等 App 自主生成参数。Page-only、未登记能力、额外参数、缺参/非法值均 fail-closed。
- **确认边界：** 用户确认后再次校验 requestId 与完整 capability allowlist 未变化；只有显式 `confirmedByUser == true` 才构造单步 `ToolExecutionPlan`。拒绝、请求变化或参数不合规则不产生可执行计划。Gate 不调用 `HeadlessToolDispatcher`，不改变唯一 `ai_access` / `AiModelAccessGate`。
- **测试：** `test/reasoning_action_proposal_gate_test.dart` 覆盖四能力登记、确认前无执行计划、用户拒绝、requestId 绑定、非法 proposalId、响应类型/状态、请求 allowlist、Page-only 能力、dosage 参数、solar term 值、App 自主生成参数及确认期间 allowlist 变化。
- **旧 HEAD 历史验收：** 原代码 HEAD `48cc44d0bd0710363334b64a4a01e91e7ce80c8e` 的 Branch validation 与 Fork license SUCCESS；后续文档 HEAD `b4113c9f00acb5b1aee8691f83aa7f435c64d97c` 的 PR Flutter regression、Android arm64/JVM 和 Fork license 均 SUCCESS。上述是旧基线历史证据，重基线 HEAD 必须重新通过所有适用 CI。
- **当前状态：PARTIAL / CONTRACT TESTED。** 本切片只覆盖 App-owned proposal policy 和用户确认前置条件；尚未接入生产 ReasoningResponse 调用方、确认 UI、一次性 invocation 消费及 Dispatcher 执行后的真实 ExecutionResult 回流。
- **下一切片：** 在当前 requestId/capability 作用域下接入 App 确认 UI 与持久化 one-shot invocation ledger，再调用既有 Dispatcher；实际 AssistantToolResult 经 ReasoningExecutionResultAdapter 回流到下一轮 ReasoningRequest。UNKNOWN 不重放；learning-only 空 allowlist 继续禁止动作。Core-5 仍需完整 E2E。
- **设备策略：** Find N2 的 E4B 真机运行、进程恢复、GPU/CPU 与多轮 TRACE 留到云端工作结束后本地验收，不阻塞本切片。

---

## 114. 2026-11-26 P0 知识条目解读与 P1 情境输入框 IME 修复收尾

> 本节基于当前 master `bcb506a1f11d04cb1c3fbfed5695162894fca3dd`。P0 知识条目解读/自动上下文与 P1 键盘布局分开实现、分开合并、分开验收；本节不覆盖 §109–§113 历史记录。

### 114.1 集成状态

- **P0 / PR #548：MERGED。** 合并提交 `35e0cd8d65bb9f1c8d13a3f9489c7c1ffa74b088`；PR HEAD `b9cd5691b7b7e2fbf0143aa1400dcbb6b6cbc6c3`。实现知识详情解读语义重构与当前条目后台上下文传递。
- **P1 / PR #551：MERGED。** 合并提交 `2c5b29b55a6034dd8fd2b03db14f42d4684103fa`；PR HEAD `0082e3d38a7dc9e81eeb52e0a0e18d01f6ca86d3`。只修改情境弹层、折叠路由 IME 布局及相关测试，不改 AI 推理或 Native 会话协议。
- 当前 master 已继续前进至 `bcb506a1f11d04cb1c3fbfed5695162894fca3dd`，包含后续 Core-4 Gate 合并；本节只作追加记录，不覆盖后续能力工作。

### 114.2 P0-A：知识解读能力重构

- `AiContextPromptBuilder.buildKnowledgeEntryInterpretationIntent()` 生成短的模块感知用户意图；`buildKnowledgeEntryModelContext()` 单独生成模型上下文。
- 解读从字段复述转为关系、结构和逻辑分析。方剂重点分析整体组方结构、药物角色关系与条目所载配伍逻辑；本草、穴位、针灸处方、医案、六经、内经条文分别使用对应的分析重点。
- 模型回答约束明确区分“条目明确记载”“基于条目内容的归纳”“当前资料无法确认”；归纳需说明依据，资料不足标记 MISSING/UNKNOWN，不为凑篇幅重复页面资料或补造事实。
- 医学事实边界保持不变：不得新增条目未提供的药物、剂量、主治、禁忌、出处、临床证据或规则；不得把经验性记录扩展为已验证疗效或个人用药建议。

### 114.3 P0-B：知识上下文自动传递

- 七类知识详情入口均已迁移：`formula`、`herb`、`acupoint`、`acupuncture-prescriptions`、`medical-cases`、`meridian`、`neijing-entries`。
- 点击解读后等待模型就绪及情境会话初始化，再自动提交短意图；不把完整 JSON、sourceId、版本、backlink 或内部约束写入 composer，不要求用户编辑提示词，也不自动弹出键盘。
- 每轮 contextual learning（含同一情境会话中的追问）按 typed `contextRef` 重新解析当前 App 条目并检查锚点/版本；失效时 fail-closed，不以旧缓存继续回答。
- 完整 `module/title/content` 经 `ReasoningKnowledgeAnswerAdapter.createContextualEntryContext()` 作为独立 model-only context/request-local evidence 进入 Core-3。App sourceId/backlink 留在 App 侧 source map，用于引用回填；不进入用户消息或模型自然语言正文。

### 114.4 P1：Android 情境输入框键盘避让

- 窄屏 bottom-sheet 在 presentation 外层读取实时 `MediaQuery.viewInsets.bottom`，由单层 180ms `AnimatedPadding` 抬升/缩小；内层助手 Scaffold 保持 `resizeToAvoidBottomInset=false`，避免重复扣减。
- Find N2 内屏 side-panel 使用 Dialog 自己的 IME inset，并把实时 viewInsets 传回助手子树；fold-aware route 保留窗口几何/displayFeatures，同时动态同步当前 route 的 viewInsets。
- Widget 测试覆盖 402dp 外屏 bottom-sheet、775dp 内屏 side-panel：模拟 300dp IME，检查 composer/send 位于键盘上方、输入内容保留、键盘收起后恢复；折叠路由测试检查 viewInsets 从 0 更新至 280dp。

### 114.5 精确 CI 证据

- **P0 PR HEAD：** Flutter regression run `45763028535` SUCCESS；Fork license run `45763028590` SUCCESS。PR 的 Branch validation 为 SKIPPED，不计 PASS。
- **P0 merge commit：** Flutter Quality Gate `45764251373` SUCCESS；Flutter tests/full regression 与 Android arm64/JVM verification `45764251453` SUCCESS；Fork license `45764251374` SUCCESS。
- **P1 PR HEAD：** Flutter regression/Android arm64/JVM verification run `45764342296` SUCCESS；Fork license `45764342328` SUCCESS。PR 的 Branch validation 为 SKIPPED，不计 PASS。
- **P1 merge commit：** Flutter Quality Gate（静态分析、Dart 测试、Native 单测和 Find N2 arm64 Debug APK）`45765542034` SUCCESS；Flutter full regression/Android arm64 verification `45765542092` SUCCESS；Fork license `45765542027` SUCCESS。
- 上述成功项是云端源码、测试、Native 单测和 CI APK/ABI 证据；不是 Find N2 实际安装运行证据。另一次重复触发的 P1 Flutter workflow `45766664754` 为 CANCELLED，不计 PASS；前述独立成功 run 保留为有效证据。

### 114.6 未完成验收与范围边界

- **Find N2 实机键盘：UNKNOWN / LOCAL ONLY。** 外屏 ColorOS 输入法、内屏侧栏、折叠/展开/旋转、输入/发送、键盘收起恢复尚未在真实设备执行。
- **Find N2 E4B 解读质量与连续追问：UNKNOWN / LOCAL ONLY。** 尚未在设备上确认实际 GPU/CPU 推理不复述详情、能提供受资料支持的关系分析、自动发送仅发生一次、追问继续绑定同一条目及失效时 fail-closed。
- 本节所称“七类入口”是当前项目中明确的知识详情条目解读入口。易经、八字、紫微、子午流注、节气、运气、剂量换算等“问 AI 解读计算结果/字段”属于 `toolResult/fieldValue` 确定性业务结果解释，不是知识条目入口；当前仍有部分走旧 `initialPrompt` 预填路径。它们不得被错误接入知识条目 adapter，也不得由模型重新计算。若要将同一交互原则扩展到这些业务结果解释入口，应另立结果上下文任务，继续使用各自 typed snapshot/resolver 与执行结果边界。
- **最终状态：** P0 两项知识条目修复和 P1 键盘布局代码已合并；云端自动化验收对应项 SUCCESS，Branch validation SKIPPED；Android 实机和 E4B 质量验收仍 UNKNOWN。不得将本任务整体标记为实机 PASS。

## 115. 2026-11-26 Core-4 Request-scoped capability 与 ACTION_PROPOSAL Adapter（重基线）

- **基线：** 从 P0/P1 已收尾的当前主线 `f813851b1f9c16f280f1dbd32a60502b8bf9ea2a` 独立派生 `work/core4-tool-proposal-runtime-contract-master-f813851-20261126`；不携带旧 adapter 分支历史。原代码切片基于过期 Gate 分支；本次只移植 Request/Adapter 源码、聚焦测试与文档，不改变已合并 Gate。
- **Request 契约：** `ReasoningRequest.allowedCapabilityIds` 是不可变列表，重复 ID、空白 ID 拒绝；仅 `mode == tools` 可以非空。learning、consultation、automatic 等其他模式携带非空 allowlist 在构造时 fail-closed。该集合由 App 请求构造，不由模型文本推断。
- **模型输入：** `ReasoningRequestPromptFormatter` 输出 `actionCapabilityAllowlist`；空集合时明确禁止 ACTION_PROPOSAL，非空集合只代表当前请求可提出的能力范围，不代表用户授权、付款/权限授予或执行结果。执行结果进入 prompt 时采用显式字段白名单，只传 capability/status/actualArguments/resultValues/必要 safetyMessage；`invocationId`、`sourceIds` 和 `failureCode` 保留在 App 侧，不进入模型上下文。原始用户文本和来源正文传输边界不变。
- **Adapter：** `ReasoningActionProposalAdapter.createRequest` 只接受 Gate 已登记的四个 plan-eligible capability；Response codec 使用同一请求 allowlist。ACTION_PROPOSAL 经 Gate 检查 requestId、能力和 typed arguments；不允许携带被丢弃的 evidence 引用，不向确认 UI 暴露模型生成的 action narrative，只提供 App-owned immutable preview。显式确认后再次校验当前 requestId/allowlist。
- **执行边界：** 本分支仍是 Request/Adapter contract，不包含 Native 工具模式生产调用、确认 UI、持久化 one-shot invocation ledger、Dispatcher 调用或真实 ExecutionResult round-trip；不更改唯一 Native `ai_access` / `AiModelAccessGate`。Core-4 仍为 PARTIAL。
- **测试：** `test/reasoning_action_proposal_adapter_test.dart` 覆盖 capability 集合不可变、空/不支持能力拒绝、非 tools 模式阻断、proposal 预览无执行计划、显式用户确认、requestId/allowlist 重验、proposal evidence 引用隔离及 narrative 不暴露；更新 `reasoning_request_prompt_formatter_test.dart` 覆盖 allowlist 序列化与模式限制。
- **CI：** 原代码 HEAD `0d353506baf6132e7dfb53c29fa6f68409ebc72f` 的 push 定向测试、静态分析和许可证历史结果不继承到新 HEAD；重基线后必须等待本分支精确 HEAD 的 Branch validation、PR 全量 Flutter regression、Android arm64/JVM 和 Fork license。SKIPPED 不计 PASS。
- **下一切片：** 持久化 one-shot invocation 状态必须在任何 Dispatcher 调用前 claim；用户确认后仅一次调用；实际 `AssistantToolResult` 加入下一轮 `ReasoningRequest.executionResults` 供语言模型解释。终态 UNKNOWN 不重放；学习模式空 allowlist 继续禁止动作。
- **设备策略：** E4B 真机 Native 往返、GPU/CPU、进程恢复、多轮 TRACE 仍放到所有云端工作完成后本地验收。

## 116. 2026-11-26 Core-4 One-shot Invocation Ledger 与会话记忆隔离（当前契约基线）

- **基线：** 从 Core-4 Request/Adapter 最新内容基线 `23e54986a7aa91d3021e19ed343ed48e196b7dc8` 建立独立分支 `work/core4-one-shot-ledger-current-contract-23e5498-20261126`；不继承旧 One-shot 分支的历史提交。
- **持久化：** 复用现有 `assistant_messages`，SQLite schema v7 → v8 增加 nullable `invocation_key`；建立 `(conversation_id, invocation_key)` 部分唯一索引。升级使用 `ALTER TABLE`，保留既有会话/消息；同一会话内同一 claim/terminal key 只能写入一次。
- **claim 顺序：** 用户显式确认后才可申请 claim；业务 Dispatcher 必须在 claim 已持久化且状态为 `claimed` 后才可调用。重复 claim、身份重绑定、重复终态和冲突终态分别返回明确状态；不得通过重试绕过唯一约束。
- **终态与安全读回：** `recordResult` 持久化真实 `AssistantToolResult`；对 toolId、实际参数、结果结构和来源进行复核。新增 `loadTerminalResult` 从隐藏 Ledger 事件读回，并再次验证成功记录；仅完整有效的 `SUCCEEDED` 可返回 values/sourceIds。状态不是 SUCCEEDED、记录损坏、参数不匹配或来源不完整时，读回一律清空 values/sourceIds 并按 FAILED/UNKNOWN 保留原终态；禁止将原始 Dispatcher 返回对象绕过 Ledger 直接交给模型。
- **进程恢复：** 对已 claim 但无终态的记录写入 `UNKNOWN / interrupted=true`；只标记状态，不重新执行业务动作。恢复并发冲突需要重新读终态确认；无法确认时保持失败关闭。
- **记忆隔离修复：** `SessionStateSnapshotBuilder` 之前会从所有角色消息的 metadata 提取 sourceIds；隐藏 `role=tool` Ledger 终态由此可能进入下一轮 SessionStateSnapshot prompt。当前切片将 evidence-reference 提取严格限制为 `user/assistant` 角色，并新增回归，验证 tool ledger sourceId 不会进入会话记忆；普通 UI/history transcript 原已只恢复 user/assistant。
- **测试：** `assistant_tool_invocation_ledger_test.dart` 覆盖 claim 唯一、request/tool/capability/arguments 绑定、成功读回、非法成功降级 UNKNOWN 后空结果、终态幂等、失败状态区分、进程恢复 UNKNOWN 与禁止重放；SQLite 测试覆盖 v7→v8 迁移、旧消息保留、唯一索引和重开读取；`session_state_snapshot_builder_test.dart` 覆盖 tool-role 来源隔离。
- **范围边界：** 本切片是持久化及安全读回底座，不宣称 Native tools mode 已接入，不宣称 App 确认 UI、真实 Dispatcher 调用或下一轮 ExecutionResult 回流已完成。Core-4 仍为 PARTIAL；下一片把 #552 Gate、#558 Adapter、Ledger 和现有 HeadlessToolDispatcher 接到同一请求生命周期。
- **License：** 新增 Ledger service 与两项测试已登记到 `.reuse/dep5` 与 Fork inventory；新增文件均按现有 fork ownership 证据要求登记，不改变第三方文件许可归属。
- **CI：** 本分支当前精确 HEAD 的 Flutter regression、静态分析/changed-test pairing、Android arm64/JVM 与 Fork License 均须重新运行；旧 One-shot HEAD 的通过结果不继承。任何 SKIPPED 不计 PASS。
- **设备策略：** Find N2 实机、E4B 多轮、GPU/CPU、Activity/进程恢复及真实模型 TRACE 在所有云端工作结束后再统一本地验收。



## 117. 2026-11-26 Core-4 Request/Adapter 集成到 master 与 One-shot 云端验收状态

- **主线集成：** Core-4 Request-scoped capability / ACTION_PROPOSAL Adapter 已通过精确 HEAD 验收并合并：PR #558，HEAD `23e54986a7aa91d3021e19ed343ed48e196b7dc8`，merge commit `16320493dd3a5b45cd8e500a2e4287eb88fd3e1e`。该提交是后续 Core-4 开发基线；不得再以旧 Adapter 分支作为独立主线。
- **One-shot 分支集成：** PR #559 已从依赖 #558 的堆叠 PR 重定向到 master。其原始功能 HEAD `3a09172245e37ab0cec3e153763248451115606c` 仍需以新 PR HEAD 重跑验收；原分支的 Branch validation / Fork License 成功记录不代表当前重定向 PR 已完成 Flutter 全量回归和 Android arm64/JVM 验收。
- **下一生产接线切片：** 将 tools-mode 的结构化 Request/Response、Gate 预览/用户确认、One-shot Ledger claim、现有 HeadlessToolDispatcher、Ledger 安全终态读回及下一轮 ReasoningRequest.executionResults 连成单一请求生命周期。Dispatcher 之前必须持久化 claim；只有 Gate 授权且用户明确确认后才可 claim/执行；仅 Ledger 重新校验的 SUCCEEDED 结果可以向模型暴露 values/sourceIds；UNKNOWN 必须保持 UNKNOWN 且不自动重放。
- **边界：** 不改唯一 Native ai_access / AiModelAccessGate，不把模型参数直接作为执行参数，不改变现有确定性工具的旧入口或排序/检索行为；新通路先限定 Gate 已登记的四个 capability。动作提案不能当作自然语言答案写入 Native 成功历史。
- **Core-4 状态：** 仍为 PARTIAL。#558 只完成 Request/Adapter 合同，#559 只完成持久化 Ledger 与记忆隔离底座；均不代表 tools mode Native 生产发送、App 确认 UI、Dispatcher 实际调用及 ExecutionResult 往返已经闭环。
- **Core-5 / 设备：** 云端先完成跨层测试与精确 HEAD CI；Find N2 GPU/CPU、多轮、进程恢复和真实 Native TRACE 留到全部云端工作结束后由本地执行。设备验收不阻塞云端代码实现。
- **工作流 I：** Markdown 书架继续 DEFERRED / NOT_AUTHORIZED。


## 118. 2026-11-26 Core-0 五层契约与源码映射冻结

- **基线：** `master@5889383b13742ea68ca4156fce5f7e657b3dde62`，包含 PR #558 Request/Adapter 和 PR #559 One-shot Ledger。以当前 master 真实源码映射为准；开放 PR 的代码不计作已合并生产能力。
- **Core-0 输出：** 在 `docs/ai-layered-runtime-architecture.md` 增补五层实际入口、DTO 输出、失败状态、数据所有权、Native 字段传输、测试锚点和未闭合项。未新增服务、数据库、Native 通道或生产调用顺序。
- **Memory：** `SessionStateSnapshotBuilder` 从当前会话 transcript 与结构化 TCM task state 投影有界事实/来源指针；Native `LocalAiSessionStateInputPolicy.validate` 校验 conversation owner。隐藏 `role=tool` Ledger 事件不进入记忆；PARTIAL/UNKNOWN/session mismatch 不得伪装为 RESTORED。
- **Retrieval/Ranking：** `AssistantKnowledgeContextBuilder` 汇总 Classic/MedicalCase/Guji pipelines；`MultiSourceEvidencePipeline` 和 `SourceAwareLegacyEvidenceRanker` 形成候选及 KEEP/DROP 决策；模型可引用的 rankedEvidence 仅是实际包含在本轮上下文中的集合，knownEvidenceIds 不能扩大引用许可。来源真实性与检索排序分离。
- **Reasoning：** `ReasoningRequest`、`ReasoningRequestPromptFormatter`、Native `sendLocalReasoningMessage`、`ReasoningResponseCodec` 和 `ReasoningKnowledgeAnswerAdapter` 定义输入/输出与来源映射；LocalAiService send/finalize/reject 双阶段提交，模型原始 JSON 不是成功 transcript。当前 master 只有 learning 生产路径完成严格接线，工具模式待后续 PR。
- **Execution：** #558 Gate/Request/Adapter 契约与 #559 SQLite v8 one-shot Ledger 已合并；Ledger claim/terminal 复用 assistant_messages 和部分唯一 invocation_key，成功结果必须安全读回。Coordinator 与 Tools mode Native 生产接线仍以 PR #561/#562 当前 HEAD 和 CI 为准，未验收前不得写为 master 已完成。
- **字段所有权：** `text`=原始用户输入；`context`=Core-2 实际检索正文；`reasoning_context`=Request 元数据；`session_state_context`=Core-1 快照；`session_state_conversation_id`=会话 owner；`trace_id`=诊断关联。禁止把 evidence 正文写入长期记忆或把 allowlist 当作用户授权。
- **缺口：** 24,000 UTF-16 字符补充上下文上限不是 token budget；自动压缩和全部跨进程恢复仍未闭合；Core-2 排序策略仍需稳定的候选快照对照；Core-3 其他模式未全部迁移；Core-4 tools-mode 生产生命周期需以精确 HEAD 合并验收；Core-5 跨层 E2E/Find N2 TRACE 未完成。
- **状态：** Core-0 文档契约/源码映射完成本轮冻结；Core-1/2/3/4/5 仍按各自实际代码及验收证据保持 PARTIAL/UNKNOWN。工作流 I（Markdown 书架）继续 DEFERRED / NOT_AUTHORIZED；Find N2 设备验收留到云端任务收尾后本地执行。
- **变更范围：** 仅更新本架构文档和执行台账；不改变生产代码、SQLite schema、Native ai_access/AiModelAccessGate、检索排序行为或既有 E4B GPU/CPU fallback。


## 119. 2026-11-26 Core-1 Native 推理请求持久化与跨进程 transcript 恢复（PR #575）

- **依赖基线：** PR #573 feat(ai): route plain-text modes through structured reasoning，HEAD 1802c8cedac70ff784beeb6a10d84e30a7c0e785，base d7fe128537cbdea2707538e7b31dd910b3d3610a。该 PR 将普通文本模式迁移到结构化 ReasoningRequest/Response 路径；Fork License run 45826959106 SUCCESS；Flutter run 45826958929 截至本节记录仍 IN_PROGRESS，Flutter regression job 139933472835 IN_PROGRESS，PR 事件 Branch validation job 139933475936 SKIPPED（不计 PASS）。未合并、未计入 master。
- **Core-1 实现：** PR #575，分支 work/core1-persisted-reasoning-turn-ledger-core3-20261126，HEAD 33372ced20d0a97b02e216a3a903c549177565cb，暂以 #573 分支为 base（#573 合并后再重定向 master）。新增 AssistantReasoningTurnLedger，复用现有 assistant_messages.invocation_key 与隐藏 role=tool 事件，不新增表/迁移。
- **请求生命周期：** 每次结构化 Native 推理调用前持久化 PENDING；Native finalize 后保存 FINALIZED + 已校验答案/sourceIds；Native reject 后保存 REJECTED；Native 完成确认不明或进程中断时保存/恢复 UNKNOWN；工具动作提案在 App 执行后被主动丢弃的第一轮标记 SUPERSEDED，避免误报为成功/失败或重复显示。
- **恢复一致性：** 历史会话打开时 recoverAndReconcile 将未决 PENDING 转为 UNKNOWN；FINALIZED 但缺少 transcript pair 时按 Ledger 中已校验答案重建原子 user/assistant 对；UNKNOWN/REJECTED 生成可见但 non-replayable 的状态消息；SUPERSEDED 不额外生成对话。transcript 元数据持久化 reasoningRequestId，用于恢复去重。
- **Memory 隔离：** replayable=false 的中断请求不会进入 Native transcript replay，也不会被 SessionStateSnapshotBuilder 提升为 USER_ORIGINAL 记忆事实；隐藏 role=tool 请求/终态不进入会话记忆或 RAG。既有完整成功轮次上限、SessionState provenance 和 conversation owner 校验保持不变。
- **工具模式覆盖：** tools mode 的动作提案请求、确认后结果解释请求均各自绑定独立 requestId；正常丢弃的提案 turn 标记 SUPERSEDED，后续解释 turn 单独 FINALIZED；真实业务执行仍由既有 AssistantToolInvocationLedger/Dispatcher 负责，ReasoningTurnLedger 不替代执行 ledger。
- **云端未闭合项：** PR #575 尚无 master-base 精确 HEAD CI（当前 stacked base 不触发默认 PR 门禁）；待 #573 合并后将 PR #575 base 调整到 master 并运行完整 Flutter regression/analyze、Android arm64/JVM、Fork License。当前实现只恢复 SQLite transcript 与请求终态，不持久化 LiteRT KV Cache；E4B token/input budget、自动压缩仍 UNKNOWN/NOT IMPLEMENTED。
- **设备策略：** Find N2 的 GPU/CPU、多轮、Activity/进程恢复、Token 实测和真实 TRACE 仍留在全部云端工作完成后本地验收；设备不阻塞 Core-1/2/3/4/5 云端代码推进。
- **工作流 I：** Markdown 书架保持 DEFERRED / NOT AUTHORIZED，不进入本轮改造。


## 120. 2026-11-26 产品定位纠偏：撤销全模式临床红旗门禁与医学签审要求

- **产品定位：** 研纪是中医学习辅助工具，不是医疗诊断软件、临床分诊系统或医疗决策系统。以 `docs/product-positioning-and-boundaries.md`、`docs/ai-redflag-entrypoint-audit.md` 和 `docs/ai-redflag-preflight-policy.md` 的当前正文为准。
- **要求撤销：** 不建设临床红旗 detector、医学风险分级、临床阈值、医学词表规则集、临床处置文案审核和医生签字流程；不要求医学背景人员审核并留存版本/日期/审批记录；不建立本人/他人/知识/假设/引用/既往史/否定/时间维度的临床门禁矩阵；不以 detector 缺失、审核缺失或覆盖率不足阻断任一模式的模型调用、普通业务路由或发布。
- **代码调整：** Flutter 助手页删除 RedFlagGate/RedFlagPreflight 注入与调用，移除临床安全预检参数；LocalAiService 不再向 Native 发送 `require_red_flag`、`red_flag_context`；Android MainActivity 的模型调用恢复为统一 AI access gate，不再套临床 detector；删除未启用的 Dart gate、Native boundary 与医学签审专用测试夹具。
- **产品提醒：** 固定、简明的一般性急重症求助提醒保留，只提示及时寻求现实世界帮助；不判断风险等级、不提供急救操作或个体化医疗处置，不阻断正常学习功能。
- **继续保留：** 输入/附件结构校验、模式与工具职责、参数/权限校验、App 确定性规则执行、结果/来源/协议校验、历史会话归属和恢复状态、用户原始表达保真、未知状态不伪装成功。这些是通用工程正确性，不属于临床门禁。
- **TRACE 兼容：** 如旧数据结构仍出现 `redFlag` / `preflight`，只允许历史兼容并标记 `NOT_APPLICABLE`；不再要求 detector 证据，不将其作为模型 gate 或 RELEASE BLOCKED 条件。
- **历史记录口径：** 第 120 节是当前有效范围。较早章节中有关临床红旗、医学签审、医生审批和 REVIEW_REQUIRED 的内容只保留为历史决策轨迹；部分旧行仍保留当时原文，不代表这些事项仍有缺口或待办。不得将旧 `PARTIAL / RELEASE BLOCKED` 状态复活为现行验收要求。
- **验收状态：** 本节记录产品范围和代码变更边界，不预先宣称 CI 或测试 PASS。Flutter regression、静态分析、Android arm64/JVM 和许可证检查必须以 PR #576 最新整合 HEAD 的工作流终态为准；设备验证按唯一的本地实机交接文件执行。


## 121. 2026-11-27 最新主线整合与合并前状态

- **当前 master：** `5dcf91f350996f6f8a9bd215cae482ff8b5dc46a`，为 PR #576 的 merge commit。PR #576 最终 PR HEAD 的 Flutter regression、Android arm64/JVM 与 Fork license boundary 检查均 SUCCESS；这些结果只证明该 PR HEAD，不替代本轮最终 HEAD 的 CI。
- **产品范围：** 研纪是中医学习辅助工具，不是医疗诊断、临床分诊或医疗决策软件。PR #576 已删除生产 Flutter/Android 临床 RedFlag Gate/Preflight、Native boundary 和医学审核专用测试夹具。不安排医学背景人员审核，不建设临床 detector，不恢复原 B 项，不建立临床语义测试矩阵。
- **PR #580：** 旧基线分支（HEAD `429631cfb3057088d2d3430b123c9d5e43e98ab3`）相对当前 master 5 ahead / 77 behind。其删除的 `requireMedicalSafety: true` 已在 PR #576 从当前主线移除；新增测试仍要求 `requiresMedicalSafetyPreflight` 与 `runAiTaskAfterNativeRedFlag` 存在，和当前已删除实现冲突。该 PR 已被 #576 取代，不重基线、不合并。
- **PR #579：** 独立 Core-5 测试切片，仍基于旧 master，5 ahead / 77 behind。精确 HEAD `88ff50fdc2bdbe7b1c77baac20ea0253b02a7ff3` 的 Flutter run `45849146141` 与 Fork license run `45849146352` SUCCESS；该 HEAD 没有 Android arm64/JVM CI 记录，旧 SHA 的 Android 结果不能沿用。此 PR 不属于本次产品范围纠偏的必要依赖；如继续交付，须单独重基线并对最终 HEAD 运行 Flutter 与 Android CI。
- **本轮文档交付 / PR #582：** 基于最新 master，仅更新分层运行架构、执行台账和唯一设备验收交接文档，不改变运行时代码。PR #503 的有效云端 CI/基线信息已并入交接文档 §6.5；PR #560 的 P0 知识解读与 P1 键盘避让场景已并入 §15；原 PR #503、#560、#581 均已关闭，避免重复/过期交接入口。PR #582 分支直接从当前 master `5dcf91f...` 创建，未落后当前基线；合并前再次核对 base/head SHA 与文件差异，并以最终 HEAD 的 Flutter 和 Android CI 终态作为合并依据。
- **设备交接：** 唯一入口为 `docs/local-real-device-acceptance-handoff.md`。该文件统一汇总远端已提交的 Find N2/E4B 设备验收内容；不新增多个交接文档，不把交接文档拆成修复任务。设备实测由本地执行者完成，不由 CI 代报，也不阻塞云端文档 PR。
- **通用工程边界继续有效：** 输入/附件结构校验、AI access 权限、工具参数与用户确认、确定性业务结果、来源/协议校验、历史会话归属与恢复状态、未知状态不伪装成功。这些不属于临床红旗门禁。


## 122. 2026-11-27 Core-3 媒体协议与 Core-5 跨层 E2E 合入后的当前状态

- **当前仓库主线 HEAD：** `master@d024d2e277e80bb960b8986dc01d860eb7f7670f`（文档对齐提交）；**最近有完整 CI 终态的父基线：** `922285573e263ecd08a1eed535d4adec771a5979`；**AI 五层运行时代码集成点：** `45144f6c3d140d259ac51f8cfbb886c19c10e0a3`（PR #583/#585，PR #586 未改 AI 运行时）。PR #583 合并提交 `38d0490a7f11596962825a22161dbc7add0006da`；PR #585 合并提交 `45144f6c3d140d259ac51f8cfbb886c19c10e0a3`。第 1–121 节保留为历史记录；状态冲突时以本节和当前源码为准。
- **Core-0：** 本轮同步刷新架构文档当前源码映射、Native 入口清单、测试锚点与剩余断点；Native 多轮专项审计第 10 节同步到 #117/#119/#120/#565/#575/#585 的当前代码状态。仅代表契约/源码映射与审计记录更新，不等于设备 TRACE 已 PASS。
- **Core-1：** PR #117/#119 完成 SQLite 成功轮次原子持久化与 task/transcript TRACE 分类；PR #565 跟踪 RAG、SessionState、reasoning metadata 和媒体输入对 Live LiteRT KV cache 的污染，并在下一请求前仅对 dirty cache 从有界成功 transcript 重建 Conversation；PR #575 持久化推理 PENDING/FINALIZED/REJECTED/UNKNOWN/SUPERSEDED 生命周期，打开历史会话时无终态请求降为 UNKNOWN 且禁止自动重放。SessionStateSnapshot 按 conversation owner 隔离，隐藏 role=tool 推理/业务 Ledger 事件不进入用户记忆。Native `LocalAiConversationHistory` 保留最多 12 个完整成功轮次和 10,000 UTF-16 code units；#120 由进程级串行 executor 协调 Activity teardown/reload，释放失败 fail-closed。Native Conversation 从 SQLite transcript 重建，但 LiteRT KV Cache 不持久化；字符上限不是 Token/input budget，自动压缩、真实 GPU/CPU、多媒体和 Activity/process restart TRACE 仍为 DEVICE UNKNOWN。
- **Core-2：当前既定范围已完成。** PR #527 已提供不可变 RankedEvidenceSet（requestId、strategyId/version、逐候选 KEEP/DROP reasonCode/reason、稳定顺序、status/diagnostics）及 6,500 UTF-16 字符预算核算（omitted/truncated IDs）；PR #568 将 Formula、Herb、Acupuncture formula、Acupoint、Neijing 五类本地记录纳入 CandidateEvidence，并进入同一 MultiSourceEvidencePipeline/SourceAwareLegacyEvidenceRanker。当前 AssistantKnowledgeContextResult 同时返回排序前的 metadata-only candidateSnapshot、排序决策和仅包含完整呈现且来源可解析的 rankedEvidence。检索查询生成与内容物化仍由 AssistantKnowledgeContextBuilder 编排；ranker 本身独立消费候选。排序策略刻意保留 legacy 顺序和来源限额，不是语义相关性评分；字符预算不是 Token/input budget。KEEP/DROP 不表示来源真实性或内容正确性。
- **Core-3：** PR #573 将 automatic、consultation、learning、tools、metaphysics 五种主文本模式接入 ReasoningRequest/Response v1。PR #583 将 image/audio 附件接入同一结构化协议，通过 `sendReasoningAttachmentMessage` 和 Native 串行队列/唯一 ai_access Gate；错误/错配附件响应被拒绝，旧 `sendImage` / `sendAudio` Native 入口 fail-closed。音频 transcriptDraft 是待用户确认草稿，不作为已确认用户记忆。intent、Bazi slot、symptom、单题问项继续按独立窄任务 DTO 管理。
- **Core-4：** PR #561/#566 已形成工具模式生产闭环：Gate/Adapter 校验 requestId、能力 allowlist 和参数；用户显式确认后持久化 one-shot claim，再调用既有 HeadlessToolDispatcher；终态经 AssistantToolInvocationLedger 安全读回，只有已验证 SUCCEEDED 结果进入下一轮只读解释请求，新 requestId 且 allowlist 为空。当前只开放四个既有 plan-eligible capability；不是 Router 全部能力开放。UNKNOWN 不自动重放。
- **Core-5：** PR #585 已合并。Widget 测试覆盖同一会话连续 20 轮知识追问、唯一 requestId、conversation owner、排除隐藏 Native/工具 Ledger、一次 ACTION_PROPOSAL、明确确认、一次 fake executor 调用、持久化 claim/terminal、验证结果只读解释和 source UI。测试使用内存 store/Native service 替身与测试执行器；只证明 Flutter/应用层合同，不声称真实 E4B Native 推理、GPU/CPU 性能、Activity/process restart 或 Find N2 TRACE 通过。
- **PR #583 精确 HEAD 验收：** `dbd3778c1431ddad5d4eb3a57948c2667bb87957`；Flutter regression + Dart static analysis run `45910733517` SUCCESS；Android arm64/JVM job `140221144009` SUCCESS；Fork license run `45910733489` SUCCESS；push Branch validation job `140218249448` SUCCESS。仅对应 #583 精确 HEAD。
- **PR #585 精确 HEAD 验收：** `6d9bb0549bed768d66cb2fe6b6fcdeecb6ef369d`；Flutter regression run `45943407178` SUCCESS，Android arm64/JVM job `140324524005` SUCCESS；Fork license run `45943407188` SUCCESS；同一精确 HEAD 的 push Branch validation job `140322618176` SUCCESS。PR event 的 push-only Branch validation 为 SKIPPED；同 SHA push run 已覆盖。
- **合并后 master CI（#585 merge SHA）：** `master@45144f6c3d140d259ac51f8cfbb886c19c10e0a3` 的 Fork License run `45945725725` SUCCESS；Flutter Quality Gate run `45945725714` SUCCESS；Flutter tests run `45945725710` SUCCESS，其中 Android arm64 APK + JVM job `140332002888` SUCCESS。Branch validation job `140329842706` 为 SKIPPED，不计 PASS，也不影响上述已完成检查。
- **后续 master CI（#586 后 HEAD）：** `master@922285573e263ecd08a1eed535d4adec771a5979` 的 Flutter tests run `45946971805` SUCCESS，其中 Android arm64 APK + unit tests job `140333786893` SUCCESS；Flutter Quality Gate run `45946971864` SUCCESS；Fork License run `45946971771` SUCCESS。该结果证明 #586 后的仓库主线已通过云端工作流，不替代当前文档 PR 精确 HEAD 的验收。
- **工作流 H：** 当前核心主线按 Core-0→Core-5 推进；Native 多轮属于 Core-1，持续保留 request ledger、session owner、隐藏事件隔离和 UNKNOWN 不重放。后续只在已证实缺口上拆独立工作流，继续采用主线基线、独立分支、小批量 PR、精确 HEAD 自动验收。
- **工作流 I：** 用户 Markdown 书架保持 DEFERRED / NOT AUTHORIZED。不新增知识源、Embedding、向量数据库、Reranker、第二套会话数据库或第二套 AI access Gate。
- **设备验收顺序：** Find N2 真实 E4B/GPU/CPU、连续 20 轮与工具结果解释、多媒体附件、会话切换、Activity recreation / force-stop 恢复、AI 数据清理、签名覆盖升级、Native Gate 和脱敏 TRACE 留到所有云端改造/CI/文档收尾后，由本地按照唯一 `docs/local-real-device-acceptance-handoff.md` 执行。设备缺少、未连接或未执行不阻塞云端工作，也不能将 MISSING/UNKNOWN 写成 PASS。

---

## 123. 2026-11-27 当前主线复核与 Core-3 兼容入口审计续项

### 123.1 当前基线与证据边界

- **当前 master HEAD：** `d024d2e277e80bb960b8986dc01d860eb7f7670f`。该提交是五层架构、执行台账、Native 多轮审计和统一设备交接文档的同步提交，不改变 AI 运行时代码。
- **AI 五层运行时代码集成点：** `45144f6c3d140d259ac51f8cfbb886c19c10e0a3`；最近有明确完整主线 CI 终态的仓库基线为 `922285573e263ecd08a1eed535d4adec771a5979`。
- **已核验父基线 CI：** Flutter tests run `45946971805` SUCCESS（Android arm64 APK + unit tests job `140333786893` SUCCESS）；Flutter Quality Gate run `45946971864` SUCCESS；Fork License run `45946971771` SUCCESS。
- **当前提交 CI：** 本轮没有取得 `d024d2e277e80bb960b8986dc01d860eb7f7670f` 对应的独立 post-merge workflow 终态。不得将父 SHA 的成功结果继承给 d024d2e；当前提交 CI 状态记为 `UNKNOWN`，后续补查。
- **分支与集成：** 本轮文档审计分支从 d024d2e 独立创建；本节只记录审计事实和下一切片，不把未完成的全仓调用者盘点写成已完成，也不修改运行时兼容入口。

### 123.2 Core-0 至 Core-5 当前状态

| Core | 当前结论 | 仍需处理的边界 |
|---|---|---|
| Core-0 契约与源码映射 | DOC/CODE MAP 已完成 | 随真实主线变化维护，不重复建设现有 DTO/Adapter |
| Core-1 会话记忆与 Native 多轮 | 云端代码/测试已落地；设备 UNKNOWN | Find N2 GPU/CPU、state:7、媒体、Activity/process restart、三方 transcript 对照及真实 Token/input budget 仍需设备证据；字符上限不等于 Token 预算 |
| Core-2 知识召回与证据排序 | 当前约定范围已完成 | 保留 legacy 查询/匹配/顺序与黄金行为；不重复实现候选快照、排序决策或字符预算 |
| Core-3 语言推理 | 五种主文本模式及图片/音频结构化协议已接线 | 继续完成旧 `sendMessage` 兼容入口和辅助窄任务的全仓调用者盘点；未证明无调用前不得删除兼容入口 |
| Core-4 业务执行 | 四项既有 plan-eligible capability 的受限生产闭环已接通 | 不扩大 allowlist；能力级 schema、副作用、幂等、取消/超时语义按既有审计逐项补齐 |
| Core-5 端到端验收 | 云端 20 轮 + 单次工具闭环测试已通过 | fake executor / widget 测试不替代真实 E4B、GPU/CPU、媒体与进程恢复设备 TRACE |

### 123.3 Core-3 旧兼容入口静态复核

本轮检查当前 master 的以下源码：

- `lib/screens/local_ai_interview_screen.dart`：五种主文本模式与图片/音频附件主路径调用 `sendReasoningMessage` / `sendReasoningAttachmentMessage`；当前文件未发现调用 `_service.sendMessage`、`_service.sendImage` 或 `_service.sendAudio`。
- `lib/services/local_ai_service.dart`：仍公开保留 `sendMessage`、`sendMessageWithTrace`、`sendMessageWithContext`、`sendMessageWithContextAndTrace`，以及旧 `sendImage` / `sendAudio` 包装方法。
- `android/app/src/main/kotlin/com/nihaisha/nihaisha_app/MainActivity.kt`：仍保留 Native `sendMessage` MethodChannel handler；Native `sendImage` / `sendAudio` 已 fail-closed，返回 `STRUCTURED_ATTACHMENT_PROTOCOL_REQUIRED`。
- 辅助任务 `resolveAssistantIntent`、`extractBaziSlots`、`extractSymptoms`、`understandTcmInterviewAnswer` 继续保持各自窄 DTO / 参数约束，不并入主聊天协议。
- `test/local_ai_service_test.dart` 仍有旧 `sendMessage`、`sendImage`、`sendAudio` 包装方法的 MethodChannel 契约测试（包括错误回复与 trace echo）；这些是 Service API 合同测试，不证明生产页面仍调用旧入口，但删除包装方法前必须同步调整/移除相应测试并证明全仓没有其他调用者。
- **审计结论：PARTIAL。** 已确认当前助手主屏不再走旧文本/媒体包装入口，但尚未形成全仓所有 Dart/Kotlin 调用者的完整清单；不能据单个页面未命中就删除公开 Service 方法或 Native `sendMessage` handler。旧媒体 Native handler 已关闭，后续只在确认没有兼容依赖后清理 Dart 包装层。

### 123.4 下一云端切片与验收顺序

1. 对 `LocalAiService.sendMessage*`、`sendImage*`、`sendAudio*`、Native `sendMessage` 的全仓调用者做完整静态盘点，逐个记录调用文件、调用目的、是否生产可达、是否测试专用、是否仍需兼容。
2. 对每个已证明无调用的入口，先单独移除 Dart wrapper 或 Native handler 的最小切片；保留调用者不明、外部/测试兼容尚未确认的接口。不得一次性删除整组 API。
3. 对辅助窄任务逐项核对输入 schema、原文 evidence、用户确认和状态持久化；只有发现可复现契约缺口才改代码。
4. 每个代码切片从当时最新 master 创建独立分支，执行 changed tests、Flutter regression/analyze、Android arm64/JVM、Fork License；合并后重新核对 master CI。
5. Find N2 真实模型、GPU/CPU、媒体、多轮与进程恢复继续集中留到全部云端工作完成后执行；设备 UNKNOWN 不阻塞以上云端审计。

### 123.5 本轮冻结边界

- 工作流 H 继续按 Core-0→Core-5 推进；Native 多轮属于 Core-1，不另建重复会话记忆系统。
- 工作流 I 用户 Markdown 书架保持 `DEFERRED / NOT_AUTHORIZED`。
- 不新增 Agent/DAG、第二套会话数据库、第二套 AI access Gate、Embedding、向量数据库或 Reranker。
- 不改变产品定位：研纪是学习辅助工具，不是医疗诊断软件。
- 不把设备未执行、CI 未查到或全仓调用者未盘清的项目标为 PASS。

## 124. 2026-11-27 Core-3 旧 LocalAiService 调用点扫描门禁

- **基线：** 从合并后的 master `62f18244220c073bcd5f7bf802ca48d7714f7aeb` 建立独立分支 `core3-legacy-callsite-audit-20261127`。
- **已核对：** `LocalAiInterviewScreen` 的生产发送路径仅调用结构化主文本/附件入口；`LocalAiService` 仍保留旧 `sendMessage*` 文本包装方法及 `sendImage*` / `sendAudio*` 兼容包装；Native `sendMessage` handler 仍活动，媒体 handler fail-closed。
- **代码切片：** 新增 `test/local_ai_service_legacy_entrypoint_audit_test.dart`，递归扫描 `lib/**/*.dart` 中显式引用 LocalAiService 的文件，检查旧方法调用；同时检查是否有其他生产文件直接创建原始 local AI MethodChannel。
- **验收边界：** 测试结果待本分支精确 HEAD CI。测试通过后，才把 Dart 生产调用点审计记为 PASS；它不自动证明外部反射/动态调用不存在，也不代表可直接删除兼容方法。旧 service 合同测试仍单独存在，Native handler 尚未删除。
- **后续最小切片：** 若扫描与 CI 均通过，再按实际测试合同逐项评估退役活动的旧 `sendMessage` 路径；fail-closed 的旧媒体入口是否继续保留作为兼容拒绝边界，单独决定。不得把几个 API 混成一次批量删除。
- **Core-1：** transcript/reasoning request 状态在云端已有 policy 与单元测试；12 轮、10,000 UTF-16 是字符边界，不代表 token budget。Native KV Cache 持久化、模型实际 token/input budget、GPU/CPU 与进程恢复继续保持 UNKNOWN/NOT IMPLEMENTED 或 DEVICE ONLY，不伪报完成。
- **Core-4：** 保持四项 plan-eligible capability 白名单不变；逐项复核 schema、副作用、幂等、取消/超时与 UNKNOWN，不扩权。
- **Core-5：** 现有 20 轮 + 一次工具执行 fake-executor/widget 回归继续作为云端应用层证据，不等价于真实 E4B Native / Find N2。
- **范围冻结：** 工作流 I Markdown 书架继续 DEFERRED；不增加 Agent/DAG、第二套会话数据库、第二套 AI access Gate、Embedding、向量数据库或 Reranker；产品定位继续是学习辅助工具。


## 125. 2026-11-27 Core-3 旧非结构化接口退役与 CI 收口（PR #594）

- **主线基线：** PR #591 合并后的 `master@1646762e0a3355219a23c023988c01ceed5dc8ad`。PR #594 以独立工作分支实施，最终 HEAD `85e77de947d144fd52902690094ba84de4d248c8`，合并提交 `11ac0c5918e5c25754b44e71f0ba48c82bea6669`。
- **前置调用点证据：** PR #591 的全仓静态审计扫描 `lib/` 与 `test/` Dart 文件；生产代码没有旧 `LocalAiService.sendMessage* / sendImage* / sendAudio*` 调用，测试中的旧引用属于待退役 API 的合同测试或负向架构断言。代码搜索索引不可用时，不以搜索空结果作为证据。
- **退役内容：** 删除 `LocalAiService` 旧文本/媒体包装 API 和仅供这些 API 使用的转发实现；删除只验证旧包装行为的 MethodChannel 合同测试，但保留 `importModel` 合同测试。同步移除 widget fake 上已失效的旧方法 override，避免接口退役后留下无意义的测试替身。
- **Native 边界：** `MainActivity` 旧 `sendMessage` MethodChannel 名称保留为 fail-closed 兼容入口，返回 `STRUCTURED_REASONING_PROTOCOL_REQUIRED`，不调用模型；旧媒体 `sendImage` / `sendAudio` 仍 fail-closed。新的结构化主文本与媒体入口未改动。
- **静态防回归：** `test/local_ai_service_legacy_entrypoint_audit_test.dart` 扫描 `lib/` 与 `test/`；`test/native_ai_access_gate_architecture_test.dart` 明确区分“旧入口立即拒绝、不执行模型”与“可执行模型推理的 handler 必须通过唯一 ai_access Gate”；`test/reasoning_attachment_architecture_test.dart` 保留媒体旧调用负向断言，并避免源码扫描误判。
- **精确 HEAD 自动验收：** Flutter tests run `45968674159` SUCCESS；Android arm64 APK/JVM job `140406700872` SUCCESS（22/22 steps，包括 Release-signing guard、ABI、Manifest、Android unit tests 与 XML 报告）；Fork License run `45968674271` SUCCESS。PR Branch validation 为 SKIPPED，不计 PASS。此前第一次全量回归暴露的 2 个架构测试失败已逐项修正；最终 HEAD 全量回归通过。
- **合并后主线检查：** master merge SHA `11ac0c5918e5c25754b44e71f0ba48c82bea6669` 的 Fork License run `45970274615` SUCCESS。Flutter tests run `45970274621` 与 Flutter Quality Gate run `45970274579` 在本节记录时仍为 IN_PROGRESS；状态更新必须以这两个 run 的终态为准，不把 PR 的 PASS 复制为 master 的 PASS。
- **保持不变：** ReasoningRequest/Response v1、Native 串行队列、唯一 ai_access Gate、两阶段 finalize/reject、Native transcript 恢复、持久化推理 turn ledger、UNKNOWN/non-replayable 语义及四项现有 ACTION_PROPOSAL capability allowlist。辅助窄任务 DTO 继续独立。
- **结论：** Core-3 旧未结构化包装接口退役已合并；Native 旧文本端点已从可执行推理变为拒绝兼容路由。未改变 AI 产品行为或业务规则。Find N2 实机验收仍为 LOCAL ONLY / NOT RUN。

## 126. 2026-11-27 Core-4 四项 plan-eligible capability 能力级约束复核

- **审计边界：** 只复核 `ReasoningActionProposalGate` 当前允许的四项能力：`dosage`、`solar_terms`、`yuxiaji_omen`、`sanshan_lingqian`。Headless Dispatcher 注册的其余本地工具不因此进入模型可提案白名单；不扩大 allowlist、不改业务算法。
- **逐项能力约束：**

| capability | 输入合同 | 执行与数据来源 | 副作用 / 幂等性 | 取消、超时与补偿 |
|---|---|---|---|---|
| `dosage` | 仅接受现有 `value`、`unit` 与允许的可选 `standard`；由 `ToolArgumentSupport.validateDosageArguments` 做专项校验 | 复用本地 `DosageConversionService.convert` 与既有转换因子 | 确定性纯换算；不写业务数据库/文件、不访问网络；同一规范化参数重复计算结果相同 | 同步计算，无执行中协作取消或单独 deadline；无持久副作用，补偿不适用 |
| `solar_terms` | 仅允许 `term`；显式值须命中 24 节气名称；缺省时读取当前节气 | 复用本地节气服务与知识资产 | 只读；显式 term 查询稳定；缺省查询依赖本地当前时间，跨节气边界重复请求可得到不同结果 | 本地知识读取没有独立协作取消/超时合同；无业务写入，补偿不适用 |
| `yuxiaji_omen` | 参数必须为空；模型不得指定时辰、签次或其他输入 | App 读取本地当前时间，映射时辰后读取本地 `kYuXiaJiShiChenOmens` | 只读；结果受本地时间/时辰边界影响；同一 invocation 不重放，但新的用户确认请求可按新时刻得出新结果 | 当前没有执行中取消令牌或专用 timeout；无业务写入，补偿不适用 |
| `sanshan_lingqian` | 参数必须为空；模型不得指定签号、序号或随机种子 | App 在本地 92 签目录中随机抽取 | 不写业务数据；单次调用结果随机；Ledger one-shot claim 防止同一 invocation 因重试重复抽签；新的用户确认 invocation 是新抽签 | 当前没有执行中取消令牌或专用 timeout；没有持久业务副作用，补偿不适用 |

- **统一执行约束：** 用户明确确认后，Coordinator 先持久化 invocation claim，再分派现有 executor；只有 Ledger 终态安全读回且 toolId、实际参数、来源校验通过的 SUCCEEDED 结果，才能进入后续只读解释。重复 claim、异常、进程中断、结果读回不确定均保持 UNKNOWN，不自动重放。Invocation Ledger 是执行审计状态，不是四项工具的业务副作用。
- **取消/超时事实：** 用户确认前取消不会 dispatch；dispatch 开始后，现有接口没有通用协作取消令牌，也没有统一执行 deadline。不能把 `Future.timeout` 当作真正取消：它只停止等待，底层 Future 仍可能继续执行。当前四项能力均无外部业务写入，因此不需要补偿；未来任何具有外部副作用的能力，在进入 allowlist 前必须逐项明确幂等键、真实取消/超时语义、UNKNOWN 处理及补偿策略。
- **测试锚点：** `test/reasoning_action_proposal_gate_test.dart`、`test/assistant_tool_execution_coordinator_test.dart`、`test/assistant_tool_invocation_ledger_test.dart`、四项 executor 对应测试。现有测试覆盖能力 allowlist、参数边界、显式确认、claim-before-dispatch、重复/UNKNOWN 不重放与来源验证；本节不将这些应用层测试描述为实机或外部副作用验收。
- **结论：** 当前四项能力属于受限、确定性/本地只读工具；副作用与补偿对这四项当前不适用，随机或时间依赖行为需以单次 invocation 防重放处理。通用取消和 deadline 尚未实现，不为没有外部副作用的现有能力引入虚假通用框架；后续扩展能力前再按实际副作用定义合同。

## 127. 2026-11-27 本地设备交接文档单一入口复核

- 当前唯一设备执行与进度回报入口是 `docs/local-real-device-acceptance-handoff.md`。
- 对 docs 下名称包含 handoff / handover / acceptance 的文件做逐项分类后，历史审计、历史验收结果和专项操作规范均保留原位，不作为第二份活动交接单；不存在的旧路径维持 404，不重新创建。
- 本地所有场景执行状态、证据目录、缺口与下一步统一追加到交接文档 §7.1；不按 PR、GPU/CPU、媒体、知识解读或授权任务拆分新文档。
- Find N2 的 GPU/CPU、媒体、进程恢复、AI 数据清理、签名覆盖升级与 TRACE 仍为 LOCAL ONLY / NOT RUN，必须由本地执行者实测后回填，禁止将云端 CI 或 Widget 测试代写成实机 PASS。


 
## 128. 2026-11-27 当前主线五层云端收尾复核（master `b978bc95475dcbc58f00be77c5479b26f91e7351`）

- **当前主线与 CI：** master HEAD 为 `b978bc95475dcbc58f00be77c5479b26f91e7351`。同一 SHA 的 Flutter tests run `45971505009`、Flutter Quality Gate run `45971505000`、Fork License run `45971505047` 均为 SUCCESS。PR #590 已合并（merge `62f18244220c073bcd5f7bf802ca48d7714f7aeb`）；PR #594 已合并（merge `11ac0c5918e5c25754b44e71f0ba48c82bea6669`）。
- **Core-0 契约与源码映射：** 五层 DTO、跨层数据流、状态所有权、失败状态和源码/测试锚点已在架构规范中冻结。本轮不新增服务、Agent、数据库或权限门禁。
- **Core-1 会话记忆 / Native 多轮：** 有界成功 transcript、临时 RAG/SessionState/reasoning/media 上下文 dirty-KV 隔离、SessionState 会话归属与 provenance、推理请求 PENDING/FINALIZED/REJECTED/UNKNOWN/SUPERSEDED 持久化及 UNKNOWN 不重放均有主线代码与自动化测试。Native KV Cache 不持久化；字符/轮数限制不等于 Token 预算，实际 Token 上下文、GPU/CPU 连续推理、媒体、Activity/process restart 和 state:7 根因需 Find N2 TRACE。
- **Core-2 知识召回与证据排序：** 现有 CandidateEvidence、多源聚合、SourceAwareLegacyEvidenceRanker 和 AI retrieval golden snapshot 维持既有实现。保留 legacy query/matching 行为；不重复建设候选/排序对象，不把 KEEP/DROP 或相关性信号解释为来源真实性、经典权威性或知识结论。
- **Core-3 语言推理：** 五种主文本模式和图片/音频附件已使用 ReasoningRequest/Response v1 与 Native 双阶段提交。PR #594 移除 LocalAiService 旧 sendMessage*/sendImage*/sendAudio* 包装及私有转发；Native 旧 sendMessage 路由 fail-closed。全仓静态架构测试覆盖 `lib/`、`test/`，辅助 intent、八字槽位、症状整理、单题问项等窄任务保持独立。
- **Core-4 业务执行：** 生产 ACTION_PROPOSAL 仅开放 `dosage`、`solar_terms`、`yuxiaji_omen`、`sanshan_lingqian` 四项。能力级参数、来源、副作用、幂等/时间依赖及补偿适用性已复核；显式确认、claim-before-dispatch、终态安全读回、实际参数/来源校验和 UNKNOWN 不重放有针对性测试。四项均无外部业务写入；执行中通用协作取消和 deadline 未实现，不以 Future.timeout 冒充取消，不为当前无副作用能力引入虚假通用框架。
- **Core-5 端到端：** `test/local_ai_interview_screen_test.dart` 已有 20 轮知识追问及一次工具提案确认/执行/结果解释云端回归；测试采用 fake Native service / executor。主线 Flutter tests、Quality Gate、Fork License 均通过，但不能据此声称真实 E4B 或 Find N2 已验收。
- **本地唯一交接入口：** `docs/local-real-device-acceptance-handoff.md`。仓库中只有这一份活动设备交接文档；本地执行者必须在 §7.1 追加日期、构建 SHA/APK 版本、场景 ID、PASS/FAIL/BLOCKED/MISSING、证据目录、缺口和下一步。未实测继续 MISSING / UNKNOWN。
- **范围冻结：** 工作流 I 用户 Markdown 书架继续 `DEFERRED / NOT_AUTHORIZED`；不新增 Agent/DAG、第二套会话数据库、第二套 AI access Gate、Embedding、向量数据库或 Reranker；不扩展四项 capability allowlist，不改业务算法和问诊规则。研纪定位为学习辅助工具，不是中医诊疗软件。



## 129. 2026-11-27 当前 master、五层云端收尾与 Core-1 Token 观测边界复核

- **当前主线基线：** `master@1d79bc2f628fde789c5b5602cee889f844972c23`。该提交仅同步分层架构、执行台账、Native 多轮审计与唯一 Find N2 交接文档，不修改 AI 运行时代码、业务规则、模型行为或权限边界。
- **精确 SHA CI：** Flutter tests run `45976217087`、Flutter Quality Gate run `45976217173`、Fork License run `45976217114` 均为 SUCCESS，三项均对应 `1d79bc2f628fde789c5b5602cee889f844972c23`。不得用其他 SHA 的结果替代当前 SHA。
- **Core-0：** 五层 DTO、跨层数据流、状态所有权、失败语义和当前源码/测试映射已冻结；不为形式上的五层拆分新增服务、Agent、数据库或权限门禁。
- **Core-1：** Native 成功 transcript、SessionState owner/provenance、dirty-KV 隔离、reasoning turn 生命周期和 UNKNOWN 不重放已有云端代码与自动化覆盖。当前主线还提供两项只读观测：活动 Native Conversation 的 `Conversation.getTokenCount()`（当前 KV Cache token 数），以及模型文件 `ModelInfo.maxContextTokens()`（模型声明最大上下文长度）；对应状态和值通过 `LocalAiModelStatus` 暴露。当前 `conversationKvCacheBudgetStatus` 明确为 `NOT_CONFIGURED_DEVICE_CALIBRATION_REQUIRED`，因此不能把两项观测解释为 App 可用输入预算、剩余预算、输出预留、动态阈值、安全裁剪或自动压缩。Native KV Cache 不持久化；12 轮/10,000 UTF-16 transcript 与 16,000/24,000 UTF-16 字符上限仍不等于 Token 预算。Find N2 实际数值、GPU/CPU 长会话、媒体和 Activity/process restart 仍需设备 TRACE。
- **Core-2：** 当前约定 CandidateEvidence、多源聚合、独立 RankedEvidenceSet/排序决策与黄金回归已落地；维持 legacy query/matching/order，不为追求分层重复建设或引入无证据评分、Embedding、Reranker。
- **Core-3：** 五种主文本模式与图片/音频附件使用 ReasoningRequest/Response v1 和 Native 双阶段提交；PR #594 已移除 LocalAiService 旧包装方法，Native 旧 `sendMessage` fail-closed；辅助 intent、八字槽位、症状草稿和单题理解继续保持窄任务 DTO。
- **Core-4：** ACTION_PROPOSAL 白名单仅为 `dosage`、`solar_terms`、`yuxiaji_omen`、`sanshan_lingqian` 四项；显式用户确认、持久 one-shot claim、执行结果安全读回及 UNKNOWN 不重放已有针对性测试，不扩权。
- **Core-5：** 同会话 20 轮知识追问与一次工具确认/执行/结果只读解释已有 Flutter 应用层 E2E；fake Native/fake executor 只证明应用层合同，不代表真实 E4B 质量、GPU/CPU 性能、多媒体或进程恢复。
- **工作流 H：** 云端约定范围代码/自动化/文档/CI 已完成当前批次收口；总状态保持 `PARTIAL`，原因是 Find N2 设备证据尚未执行，而不是设备阻塞云端。
- **工作流 I：** 用户 Markdown 书架继续 `DEFERRED / NOT AUTHORIZED`，不作为当前五层收尾阻塞项。
- **统一本地交接：** 唯一入口为 `docs/local-real-device-acceptance-handoff.md`。本地执行者在该文件 §7.1 追加每次进度，并更新对应场景状态；旧验收清单作为操作规范保留，不另建平行进度表。所有未执行场景保持 `MISSING / UNKNOWN / LOCAL ONLY`。


## 130. 2026-11-27 Core-3 Native 旧媒体推理遗留实现清理

- **基线：** 从合并后的 `master@74e873fdce46a3c02bce15763d9a09de0ac743cb` 派生独立分支 `core3-remove-dead-native-media-helpers-20261127`；仅修改 Native 入口实现、既有静态防回归测试和本架构矩阵。
- **源码审计：** 当前 MainActivity 的 `sendImage` / `sendAudio` MethodChannel 分支只返回 `STRUCTURED_ATTACHMENT_PROTOCOL_REQUIRED`，不进入 `runAiTask`；`sendLocalImage()` 与 `sendLocalAudio()` 为私有方法且仓库内无任何调用点，是旧自由文本媒体推理路径的不可达遗留实现。
- **本批修复：** 删除上述两个无调用点的私有 helper；不改结构化 `sendReasoningAttachmentMessage` 图片/音频主路径，不改 Native Gate、模型配置、会话状态或附件校验规则。旧 MethodChannel 名称继续 fail-closed，不恢复兼容推理。
- **回归强化：** 扩展 `test/local_ai_service_legacy_entrypoint_audit_test.dart`：除旧 Dart 包装 API/Native sendMessage 检查外，还断言 sendImage/audio handler 不调用模型、两个私有 helper 不存在，并逐项检查 8 个真实模型调用 MethodChannel 入口均设置 `requiresAiAccess=true`，且 `runAiTask` 实际调用唯一 `AiModelAccessGate`。测试通过前不得将本批次标为已验收。
- **架构映射：** 更新 `docs/ai-layered-runtime-architecture.md` §5.5 与 §6：Core-3 旧拒绝路由不再描述为可用兼容推理入口；Core-1 token 只读观测与未配置 App 输入预算明确分开；Core-4 四项 capability 既有能力审计完成，通用执行中取消/deadline 仍未实现，但不虚构为本轮阻塞。
- **边界：** 本批不涉及 Find N2 实测；GPU/CPU、E4B、多媒体真实推理和进程恢复仍为 `LOCAL ONLY / UNKNOWN`。不改变工作流 I 的延期状态。
- **CI 放行：** 本节创建时 PR 精确 HEAD 的 Flutter、Android arm64/JVM 和 Fork License 自动验收尚待执行；只有各适用检查在最终 HEAD 上 SUCCESS 才能合并。SKIPPED 不计 PASS。

## 131. 2026-11-27 PR #598 合并后五层运行时与 Native 记忆层云端收尾复核

- **运行时代码基线：** `master@04eb5bec9321b3d00eb85fdea7c0bd31b6fdc40f`（PR #598 merge commit）。本轮仅删除 MainActivity 中已无调用点的 `sendLocalImage()` / `sendLocalAudio()` 旧自由文本媒体推理 helper；旧 sendImage / sendAudio MethodChannel 保持 fail-closed，结构化附件推理路径、Native 队列、模型配置、会话状态和授权 Gate 均未改变。
- **精确 SHA CI：** Flutter tests run `45993861676` SUCCESS；Flutter Quality Gate run `45993861611` SUCCESS；Fork License run `45993861643` SUCCESS。Android arm64/JVM job `140491798547` 与 Quality Gate 中的 Android native/JVM/arm64 debug build job `140488210528` 均 SUCCESS。Branch validation job `140488213234` 为 SKIPPED，不计 PASS；不得把 SKIPPED 改写为通过。
- **Native 唯一模型访问门禁：** `test/local_ai_service_legacy_entrypoint_audit_test.dart` 现在逐项检查 8 个真实模型调用入口均设置 `requiresAiAccess=true`，并确认共享 `runAiTask` 调用唯一 `AiModelAccessGate`。旧 sendMessage / sendImage / sendAudio 拒绝路由不触发模型推理。
- **Core-0：** 五层 DTO、责任边界、数据所有权、失败状态、当前源码/测试映射已冻结；不因形式上的五层拆分新增服务、Agent、数据库或第二套授权门禁。
- **Core-1 / Native 会话记忆：** 云端确定性范围已覆盖有界成功 transcript、临时 RAG/SessionState/reasoning/media 上下文 dirty-KV 隔离、SessionState conversation owner/provenance、推理请求 PENDING/FINALIZED/REJECTED/UNKNOWN/SUPERSEDED 持久化 Ledger、UNKNOWN/non-replayable 恢复及相关 Native/Flutter 回归。`Conversation.getTokenCount()` 与 `ModelInfo.maxContextTokens()` 是只读观测；`conversationKvCacheBudgetStatus=NOT_CONFIGURED_DEVICE_CALIBRATION_REQUIRED`，App 可用 Token/input budget、输出预留、自动预算裁剪/压缩未配置，不得在设备校准前猜值。GPU/CPU 连续推理、state:7、真实 token/context 行为、Activity/process restart 与 SQLite/UI/Native 三方一致性继续为 DEVICE UNKNOWN / LOCAL ONLY。
- **Core-2：** 当前约定范围的 CandidateEvidence、多源召回、独立 RankedEvidenceSet/KEEP-DROP 决策、策略版本、预算诊断和黄金检索回归已落地；保留既有 query/matching/order/per-source caps，不以评分或排序信号代替内容结论，不引入无证据 Embedding/Reranker。
- **Core-3：** 五种主文本模式及图片/音频附件已使用 ReasoningRequest/Response v1 和 Native 双阶段提交；旧 Dart 自由文本包装 API 与 Native 不可达媒体 helper 已退役，旧 MethodChannel 仅 fail-closed。辅助 intent、八字槽位、症状整理和单题问项继续是独立窄任务 DTO。
- **Core-4：** ACTION_PROPOSAL 生产白名单仍仅为 `dosage`、`solar_terms`、`yuxiaji_omen`、`sanshan_lingqian` 四项；显式确认、持久 one-shot claim、终态安全读回、实际参数/来源校验和 UNKNOWN 不重放已有自动化覆盖，不扩展其他 Headless 工具权限。
- **Core-5：** 20 轮知识追问与一次工具提案/确认/执行/结果解释的 Flutter 应用层 E2E 已合入；该测试使用 fake Native service/executor，不能证明真实 Gemma 4 E4B 输出、GPU/CPU、多媒体或 Find N2 进程恢复。
- **工作流 H：** 当前约定范围内的云端代码、自动化、架构映射、执行台账和 CI 收尾已完成；总状态仍为 PARTIAL，仅因 Find N2 实机证据尚未执行，不是设备阻塞云端。所有本地场景必须保留 MISSING / UNKNOWN / BLOCKED 直至有真实证据。
- **工作流 I：** 用户 Markdown 书架继续 `DEFERRED / NOT AUTHORIZED`，不属于当前五层核心收尾阻塞项。
- **本地交接：** 仅保留 `docs/local-real-device-acceptance-handoff.md` 一份活动设备交接入口。折叠屏、品牌、AI TRACE、GPU/CPU 文件作为专项操作规范，不得单独维护交接状态或新增 PR 专属交接文档；所有本地进度只更新唯一交接单 §7.1。
- **记忆层后续边界：** 在获得真实 Find N2 token/context/长会话测量前，不增加臆测的 App 输入 Token 限值、动态压缩、自动摘要或 KV Cache 持久化逻辑。缺少设备数据属于 UNKNOWN / DEVICE ONLY，不允许为追求全部 PASS 而降低验收门槛。


## 132. 2026-11-27 PR #599 合并后最新主线、五层云端状态与统一设备交接复核

- **最新 master 文档基线：** `f34b12573e16a790032a1450afb245d67891d680`。PR #599 只修改 7 份文档，未修改 Dart、Kotlin、Native 运行时代码、业务规则、模型行为、数据库或权限边界。
- **运行时代码基线：** 仍为 PR #598 merge `04eb5bec9321b3d00eb85fdea7c0bd31b6fdc40f`；AI 五层运行时集成锚点仍为 `45144f6c3d140d259ac51f8cfbb886c19c10e0a3`。当前 App 版本仍为 `2.0.0+8048`。
- **最新 master 精确 SHA CI：** Flutter tests run `46003046571` SUCCESS；Flutter Quality Gate run `46003046432` SUCCESS；Fork License run `46003046794` SUCCESS；Android arm64/JVM job `140522734914` SUCCESS。Branch validation job `140519281368` 为 SKIPPED，不计作 PASS。
- **Core-0～Core-5 云端状态：** Core-0 契约/源码映射冻结；Core-1 transcript、SessionState owner/provenance、临时 RAG/多模态/推理上下文隔离、请求终态 Ledger 与 UNKNOWN 不重放已具备云端代码和自动化证据；Core-2 当前约定的 CandidateEvidence、多源聚合、独立 RankedEvidenceSet/KEEP-DROP 与黄金行为回归已完成；Core-3 主文本/媒体结构化协议已接线，旧自由文本包装 API 和 Native 不可达媒体 helper 已退役，8 个真实 Native 模型入口均要求唯一 Native Gate；Core-4 仅开放四项已审计 capability；Core-5 已有 20 轮知识追问及单次工具闭环的 Flutter 应用层 E2E。Core-5 fake Native/executor 不证明真实 E4B 输出质量或设备行为。
- **Core-1 Token 边界：** `Conversation.getTokenCount()` 与 `ModelInfo.maxContextTokens()` 仅是只读观测；`conversationKvCacheBudgetStatus=NOT_CONFIGURED_DEVICE_CALIBRATION_REQUIRED`。不臆测 App 可用输入预算、输出预留、动态阈值、自动压缩或 KV Cache 持久化。
- **唯一设备交接入口：** `docs/local-real-device-acceptance-handoff.md`。§7.1 当前仍是“待本地首次执行填写”，本轮未取得 Find N2 实测记录；GPU/CPU 多轮、真实 E4B/媒体输出、Activity/process restart、覆盖升级、数据清理、Keystore/授权及完整 TRACE 均继续 MISSING / UNKNOWN / LOCAL ONLY。必须由本地执行者按设备实况在 §7.1 追加日期、设备/系统、实际构建 SHA/APK 版本、场景状态、证据目录、缺口和下一步。
- **文档数量与归并口径：** 当前 docs 下只有 `docs/local-real-device-acceptance-handoff.md` 一份活动 handoff/handover 文件。另有 6 份名称包含 acceptance 的历史审计/历史结果或专项操作规范，保留其操作步骤，不作为独立进度入口；所有本地进度仍只回填上述唯一交接单 §7.1。
- **工作流 H：** 本轮约定的 Core-0～Core-5 云端代码、自动化、文档与 CI 范围已完成当前批次收口；总体状态保持 PARTIAL，剩余为只能由 Find N2 产生的设备证据，不构成云端阻塞。
- **工作流 I：** 用户 Markdown 书架继续 `DEFERRED / NOT AUTHORIZED`，不启动，不作为本轮收尾条件。
- **下一步：** 云端不再为了形式拆层新增服务、Agent、数据库、第二套授权 Gate、Embedding、向量数据库或 Reranker；不扩展四项 ACTION_PROPOSAL 白名单。设备验收统一留到最后，本地执行前刷新最新 master 并按唯一交接单运行；任何未实际执行项继续 MISSING / UNKNOWN。


## 133. 2026-11-27 Core-1 Native 历史恢复确定性重建修复

- **问题定位：** 旧 `restoreLocalConversation` 把角色化历史包成一条 user prompt，再调用模型生成“上下文已载入”确认。它额外消耗一次推理，并把历史压成一个合成 Native 成功轮次，绕过 Native 12 个完整轮次的实际结构边界。
- **代码修复：** 跨进程恢复改为 typed completed turns。Flutter 按最近 12 轮和 10,000 UTF-16 code units 裁剪，每轮 `user_text` / `assistant_text` 结构化传入；Native 校验字段、代理字符、轮次数与字符数，恢复 `LocalAiConversationHistorySnapshot` 后直接由 `ConversationConfig.initialMessages` 重建 USER/MODEL 角色序列。恢复不调用模型，不产生合成 assistant 回复。
- **记忆完整性：** 只有完整 user/assistant 轮次进入 Native transcript。未完成 user-only 输入不回放或提升为成功轮次；它仍保存在独立 `userMessages` 投影中用于症状整理。被预算裁剪的成功轮次数和 UTF-16 字符数单独记录，不把未完成输入计为已省略的成功轮次。
- **测试：** 增加 Dart typed-turn/12 轮裁剪/未完成输入测试；增加 Kotlin structured snapshot/角色重建/非法字段/surrogate/Native 预算测试；增加架构回归断言，确保 restore 不触发模型生成或 GPU/CPU 首轮 fallback。
- **PR #602 精确 HEAD：** `05faa890fcc52039021a1ce9f4678fc90c2b88e1`；Flutter tests run `46015588167` SUCCESS；Android arm64/JVM job `140566822909` SUCCESS；Fork License run `46015588157` SUCCESS。Branch validation 为 SKIPPED，不计 PASS。
- **合并后 master：** `22102bf47cd6ad3055cacd8a9dbb99cf6ce9ba29`；Flutter tests run `46018068204`、Flutter Quality Gate run `46018068199`、Fork License run `46018068459` 均 SUCCESS；Android arm64/JVM job `140574271250` SUCCESS。Branch validation 为 SKIPPED，不计 PASS。
- **未被本次证明：** Find N2 真机 E4B 推理、GPU/CPU 稳定性、state:7、Activity/process restart、SQLite/UI/Native 历史一致性仍为 DEVICE UNKNOWN / LOCAL ONLY，统一在唯一交接文档执行。
- **范围边界：** 不持久化 LiteRT KV Cache；不推测 App Token/input budget；不引入自动压缩、Agent、第二套会话存储、第二套 Gate 或工作流 I。用户 Markdown 书架继续 DEFERRED / NOT AUTHORIZED。



## 134. 2026-11-27 Core-1 Native 历史恢复避免空 Conversation 中间态

- **基线：** 从 `master@22102bf47cd6ad3055cacd8a9dbb99cf6ce9ba29` 派生独立分支 `fix/native-restore-single-conversation-create-20261127`；只处理 Native 历史恢复中的会话创建次数，不改变已合并的 typed transcript 协议。
- **问题：** PR #602 合并后的恢复流程先调用普通 reset 创建空 Conversation，再装入已校验历史并关闭空会话、第二次创建带历史 Conversation。该路径不触发模型推理，但每次恢复多一次 Native Conversation 创建/释放及一个额外失败点。
- **修复：** `resetLocalConversation` 接受可选、已校验的 `LocalAiConversationHistorySnapshot`。恢复路径在旧 Conversation 安全关闭后装入快照，通过 `createConversationWithHistory` 一次性创建目标对象；普通 reset 仍创建空会话。若恢复创建失败，释放 Engine 并保留已校验快照，供后续模型重载恢复。
- **回归：** 扩展 `test/local_ai_transcript_restore_architecture_test.dart`，断言结构化载荷先校验、恢复调用带快照、恢复路径不再二次调用 recreate，并验证快照装入发生在唯一一次 `createConversationWithHistory` 之前。
- **边界：** 不增加模型调用、KV Cache 持久化、Token 预算、自动压缩、数据库、Gate、Agent 或工具能力；未改变普通 reset、请求 Ledger 和 UNKNOWN/non-replayable 语义。Find N2 真机 E4B/GPU/CPU、进程恢复和三方 transcript 一致性继续 LOCAL ONLY / UNKNOWN。
- **CI：** 以本分支最终 HEAD 的 Flutter regression/analyze、Android arm64/JVM 与 Fork License 结果为准；SKIPPED 不计 PASS。

## 135. 2026-11-27 Core-1 Native reset Engine 释放失败进程级 fail-closed

- **基线：** 从合并后的 `master@7d35ab2d76b8441d497484a57091f482671236e2` 派生独立分支 `fix/native-reset-release-failure-process-health-20261127`；本批只修复 Native 会话 reset/恢复失败时 Engine 释放不确定的进程级隔离边界。
- **缺陷：** `ConversationResetPolicy` 在关闭旧 Conversation 或创建替代 Conversation 失败后会尝试关闭 Engine；若 `Engine.close()` 再次失败，旧实现仅将释放异常挂到 suppressed。MainActivity 虽清空 Engine/Conversation 引用，但没有标记 `LocalAiProcessExecutor.health`。`loadLocalModel` 本身不检查该健康状态，后续任务仍可能经 executor 初始化另一个 Engine，无法保证上一个 Native Engine 已释放。
- **修复：** reset policy 要求调用方提供 Engine 释放失败回调；关闭 Conversation、创建替代会话和关闭 Engine 的异常边界统一覆盖 `Throwable`。只有 `Engine.close()` 失败时才调用回调，由 MainActivity 将同一异常写入进程级 `LocalAiProcessExecutor.health`；既有 `LocalAiActivityTaskLifecycle` 在入队前及出队执行前拒绝后续任务，直到进程重启。Engine 释放成功时不污染进程健康状态，既有 fail-closed 处理保持不变。
- **回归：** 扩展 `ConversationResetPolicyTest`，检查 Engine 释放失败回调、异常 suppressed 关系，并用 `UnsatisfiedLinkError` 验证 Native `Error` 会使 process health 变为 unavailable。正常 reset 及成功释放路径断言不触发回调。
- **边界：** 不新增存储、数据库、Gate、Agent 或状态服务；复用现有进程健康状态和串行 executor，不改变普通 reset、typed transcript、已验证快照保留、推理 Ledger 或 UNKNOWN/non-replayable 语义。Find N2 真机释放行为和 TRACE 仍属 LOCAL ONLY / UNKNOWN。
- **CI：** 本节创建时该独立分支自动验收待运行；Flutter regression/analyze、Android arm64/JVM 和 Fork License 必须在最终 PR HEAD 上成功。SKIPPED 不计 PASS。

## 136. 2026-11-27 Core-1 SessionState 未知 metadata schema 记忆准入 fail-closed

- **基线：** 从合并后的 `master@97335ed55ce76172fadd854dad406e25d6961e9f` 派生独立分支 `fix/session-memory-unknown-metadata-fail-closed-20261127`；只处理持久化消息 metadata 的 SessionState 记忆准入，不改变通用历史/UI decoder。
- **缺陷：** `AssistantMessageMetadata.decode` 为兼容历史展示，在未知 `schemaVersion` 时回退默认 `replayable=true`。`SessionStateSnapshotBuilder` 直接消费该默认值，导致携带 `schemaVersion=2` 且 `replayable=false` 的消息无法解码时仍可能被提升为 `USER_ORIGINAL` 事实；损坏的 JSON 也存在相同 fail-open 风险。
- **修复：** 新增独立 `isReplayableForSessionMemory` 准入函数：无 metadata 的历史行继续兼容；schema v1 按严格布尔值判断（字段缺失保持旧版 schema v1 兼容）；已识别的历史分号格式继续读取；未知 JSON schema、无效布尔值、损坏或无法识别的格式一律拒绝进入 SessionState。通用 `decode` 的 UI/history fallback 不变。
- **回归：** metadata 单测覆盖缺失值、schema v1 true/false、字段缺失的旧 schema v1、无效布尔值、未知 schema、旧分号格式、损坏 JSON 和未知格式；SnapshotBuilder 测试确认未知版本与损坏 metadata 的原始用户消息只计入省略数，快照为 PARTIAL，facts 为空。
- **边界：** 不改 SQLite schema、Reasoning Ledger、已持久化原始 transcript、UI 历史呈现、Native prompt 协议或自动重放规则；只阻止不可信/不兼容 metadata 被提升为结构化记忆事实。不新增数据库、Gate、Agent、Embedding、压缩或第二套记忆存储。工作流 I 继续 DEFERRED / NOT AUTHORIZED。
- **CI：** 本节创建时该分支自动验收待运行；Flutter regression/analyze、Android arm64/JVM 与 Fork License 必须在 PR 最终 HEAD 上成功。SKIPPED 不计 PASS。


## 137. 2026-11-28 Core-1 Native 历史恢复 MethodChannel 必需载荷校验（基于最新 master）

- **基线：** 从 `master@07ef58c407063baead785d612aa3e5b985fa622e`（PR #607 合并后）建立独立分支 `fix/native-restore-required-payload-master-20261128`；只移植 Native 历史恢复 envelope 校验，不覆盖当前主线的 Engine 释放失败进程级隔离和 SessionState metadata 准入修复。
- **问题：** Native `restoreConversation` handler 把缺失的 `completed_turns`、省略轮次数/字符数和 `userMessages` 静默默认成空列表或 0。若 MethodChannel 合同错配或字段丢失，畸形载荷会被当成有效空历史并进入 reset 路径，可能破坏当前 Native 会话。
- **修复：** 增加纯 Kotlin `parsePayload`，要求四个字段实际存在且类型符合 StandardMessageCodec：turns/userMessages 为 List，计数只接受 Int/Long 非负整数，轮次数须在 Int 范围内，userMessages 每项必须为 String。拒绝在 MethodChannel 入口返回 `INVALID_RESTORE_PAYLOAD`，不进入 `runAiTask` 或 Native 会话重置。
- **合法空历史边界：** 允许显式 `completed_turns=[]` 与显式空 `userMessages=[]`，因为历史可能只有未完成 user-only 输入；但缺失字段不能用默认值伪造。
- **回归：** Kotlin policy tests 覆盖缺失字段、错误数值类型、负数、越界、用户输入元素类型、有效 Int/Long 与显式空 envelope；Flutter architecture test 断言 envelope 校验严格早于 Native 任务入队且没有静默默认值。
- **范围：** 不改变 12 轮/10,000 UTF-16 transcript 上限、Native KV Cache、Token/input budget、业务逻辑、ai_access/AiModelAccessGate 或工作流 I；Find N2 实机验证继续 MISSING / UNKNOWN。
- **验收：** 仅按本分支最终 HEAD 的 Flutter regression/analyze、Android arm64/JVM 与 Fork License 结果记录状态；Branch validation 若为 SKIPPED 不计 PASS。


## 138. 2026-11-28 Core-1 SessionState 拒绝非整数 metadata schemaVersion

- **基线：** 从 PR #608 合并后的 `master@fad8b82ed25cabb23558377f2b5d7089f5f4cb14` 建立独立分支 `fix/session-memory-reject-noninteger-schema-version-20261128`；只收紧 SessionState memory admission 的 JSON schemaVersion 类型判断。
- **缺陷：** `isReplayableForSessionMemory` 原先以 `decoded['schemaVersion'] != 1` 判断版本。Dart 数值比较中 JSON 浮点数 `1.0` 与整数 `1` 数值相等，因此类型错误的 schemaVersion 仍可通过 v1 准入；对 fail-closed 记忆边界而言，版本字段应按冻结的整数合同校验。
- **修复：** 先要求 `schemaVersion is int`，再要求值严格为 `1`。未更改通用 metadata decoder，也未改变缺 metadata、有效 schema v1 或已识别 legacy 分号格式的兼容行为。
- **回归：** metadata 单测明确拒绝 `{"schemaVersion":1.0,"replayable":true}`；Builder 回归确认该消息不会生成 USER_ORIGINAL fact，只增加 omitted 计数并把快照标记为 PARTIAL。
- **范围：** 不改 SQLite schema、transcript 展示、Native prompt 协议、SessionState owner、Reasoning Ledger、Core-2 证据排序或 Core-3/4 执行路径；Find N2 设备项仍按 MISSING / UNKNOWN 记录。
- **验收：** 以本分支最终 HEAD 的 Flutter regression/analyze、Android arm64/JVM 和 Fork License 为准；Branch validation 若为 SKIPPED 不计 PASS。


## 139. 2026-11-28 Core-1 Native 历史恢复用户输入投影在跨进程前限界

- **基线：** 从 PR #609 合并后的 `master@85f9a23acb07341af3fbfdd38275831f2a2f4c48` 建立独立分支 `fix/native-bounded-user-message-restore-20261128`；本批只修复 Native 历史恢复时用户自述投影的跨进程载荷边界。
- **问题：** Flutter 原先把整个历史中的所有 user 消息累积为 `userMessages` 后直接发送给 Native；Native 到达后才保留最近 60 条，并由 `UserReportedInputPolicy` 再裁剪单条/总字符。旧实现属于接收后限界，MethodChannel 载荷本身没有先受界。
- **修复：** 新增 Dart 增量投影器，在遍历历史时只保留最近 60 条非空自述；按 Native 最终记录格式计算 UTF-16 边界（每条加 `用户文字自述：` 后不超过 2,000，全部加标签后不超过 16,000），超长单条按完整代理对边界裁剪；投影器内部缓存有界。
- **显式截断：** MethodChannel 新增必需 Boolean `user_messages_truncated`。数量、单条或总量发生裁剪时置 true；即使列表为空也必须显式传入 false/true。Native 在 reset 前拒绝缺失/非布尔/超界 envelope，并从显式 Boolean 恢复 `userReportedInputsTruncated`，继续沿用既有症状整理完整性提示。
- **回归：** Dart 覆盖最近 60 条、每条 2,000（包含来源标签）UTF-16、总计 16,000（包含标签）、emoji surrogate 边界及空/短列表；Kotlin 覆盖截断 Boolean 缺失/类型错误、数量、单条、聚合上限；Service wire contract 与 Screen/Native architecture tests 覆盖两条恢复路径。
- **范围：** 不改变成功 transcript 12 个完整轮次/10,000 UTF-16、SessionState 准入、RAG/媒体/推理上下文隔离、Reasoning Ledger、Native Gate、Core-2 排序、Core-3 Response 协议或 Core-4 四项 capability allowlist。Find N2 实际 E4B/GPU/CPU、Activity/process restart 仍为 MISSING / UNKNOWN。
- **最终验收（PR #610）：** 精确 HEAD `39e841917139bb2b9036d615cb7bacb30031b75f` 的 Flutter tests run `46088245587` / regression job `140802809044` SUCCESS；Android arm64/JVM job `140805368611` SUCCESS；Fork License run `46088245573` SUCCESS。Branch validation job `140802810165` 为 SKIPPED，不计 PASS。PR squash merge commit 为 `bcfa2e36440689d7d5cd12abfd80cf191c6d66dc`。


## 140. 2026-11-28 Core-3 ReasoningResponse v1 schemaVersion 严格整数校验

- **主线基线：** PR #610 合并后的 `master@bcfa2e36440689d7d5cd12abfd80cf191c6d66dc`。工作分支 `fix/core3-reasoning-response-integer-schema-version-20261128` 已从旧基线 `85f9a23acb07341af3fbfdd38275831f2a2f4c48` 重基；本切片原提交 `dfb0d7aae3555f8ba47bbfa09118e16b13e29b82` 只包含 decoder 与负向测试两处修改。
- **缺陷：** `ReasoningResponseCodec` 原先只用 `payload['schemaVersion'] != 1` 判断版本。JSON `1.0` 解码为浮点数，数值比较不能作为严格 schema 类型校验，可能让违反 v1 字段类型合同的载荷通过。
- **修复：** decoder 必须先检查 `schemaVersion is int`，再检查值严格为 `1`。不接受 `1.0`、字符串、缺失值或其他版本；统一以 `REASONING_RESPONSE_SCHEMA_VERSION_UNSUPPORTED` 返回 `PARSE_FAILED`。不放宽字段白名单、requestId、evidence ID 或 response kind/status 校验。
- **回归：** 增加 `schemaVersion=1.0` 的显式负向用例，并保留缺失字段、未知字段、`schemaVersion=2` 等现有测试；合法整数 v1 仍通过。
- **范围：** 不修改 Native 主发送链、ReasoningRequest、ACTION_PROPOSAL 用户确认、Core-4 capability 白名单、Core-1 记忆与 Request Ledger、Core-2 排序及设备流程；不新增服务/Agent/数据库/授权 Gate。Find N2 真机 E4B 行为继续 MISSING / UNKNOWN。
- **最终验收（PR #611）：** 精确 HEAD `46ceb7490f0afb43c357dc59d0a15939a2f33803` 的 Flutter tests run `46090067403` / regression job `140808668327` SUCCESS；Android arm64/JVM job `140810602905` SUCCESS；Fork License run `46090067384` SUCCESS。Branch validation job `140808669770` 为 SKIPPED，不计 PASS。PR squash merge commit 为 `178bf925a667e93a26539d2967a34519fc4ca5ff`。

## 141. 2026-11-28 本地—远程并行治理与 PR 必备门禁（PR #612）

- **基线与集成：** PR 从 `master@bcfa2e36440689d7d5cd12abfd80cf191c6d66dc` 建立，因 PR #611 先合入而同步到 `master@178bf925a667e93a26539d2967a34519fc4ca5ff`。最终 PR HEAD 为 `0a98a8a374ee5bb037a25a468c550d60296af5db`，squash merge commit 为 `8c444c66d368ce27f0a3d839edbd2edd0c040c66`。
- **规范落地：** 新增 `docs/parallel-execution-and-integration-spec.md`、`.github/ISSUE_TEMPLATE/task.md` 与 `.github/pull_request_template.md`；明确 master 完整 SHA 基线、Local/Remote/Integration/Architecture 角色、独立 Worktree、唯一任务 Owner、文件范围、共享架构/台账/设备交接文档 single-writer，以及普通代码 PR 与共享台账分离。仓库 Issues 当前关闭，过渡阶段使用 Task ID + Draft PR 登记，不声称已创建 Issue。
- **自动门禁：** `.github/workflows/flutter-tests.yml` 的 Branch validation 在 PR 上实际执行；新增 `PR required gate`，仅当 Branch validation、完整 Flutter regression、Android arm64/JVM 三个 prerequisite 结果都严格为 `success` 才通过。Fork License 仍是独立 workflow / 独立检查，不伪称被同一汇总 job 覆盖。
- **许可证清单：** 三份新增治理文件均登记在 `docs/fork-license-file-inventory.json` 与 `.reuse/dep5`；任务模板包含 GitHub Markdown Issue Template YAML front matter。
- **精确 HEAD 验收：** Flutter tests run `46091782330`：Branch validation job `140814127086` SUCCESS、Flutter regression job `140814126742` SUCCESS、Android arm64/JVM job `140816393356` SUCCESS、PR required gate job `140817457849` SUCCESS；Fork License run `46091782310` SUCCESS。上述结果全部对应最终 HEAD `0a98a8a374ee5bb037a25a468c550d60296af5db`。
- **合并后主线：** `master@178bf925` 的 Flutter Quality Gate `46091250326`、Flutter tests `46091250462`（包含 Android arm64/JVM job `140814377587`）与 Fork License `46091250412` 均 SUCCESS。
- **尚未完成的仓库级设置：** 当前核对 `master.protected=false` 且 Rulesets 为空。PR workflow 的自动门禁已验证，但仓库管理员尚未将 `PR required gate` 和 `Fork license inventory and boundary` 配置为 master required checks；不得将其标记为已启用。执行命令和核对要求见 `docs/parallel-execution-and-integration-spec.md` §6.2。
- **范围边界：** 仅为协作与集成治理，不改 AI 运行时代码、五层职责、Native 行为、四项 capability allowlist、工作流 I 或设备验收状态。Find N2 未测事项继续 MISSING / UNKNOWN / LOCAL ONLY。

## 142. 2026-11-28 master Flutter Quality Gate 自动触发去重（PR #619）

- **基线与合并：** 以 `master@5665b093f40f67909c9c7a08329ceab6b3519f40` 为起点；PR 最终 HEAD `33163d91f736959454d386c657340f920a98ec5f`，squash merge commit `6ec027592dd6915aafd0353818214ed87675a86e`。
- **问题：** master Push 同时触发 `Flutter tests` 与 `Flutter Quality Gate`，两者重复执行完整 Flutter/Dart、Android Native/JVM 与 arm64 构建。保留双自动触发没有增加与主门禁相独立的覆盖，只延长主线 CI 并发和等待时间。
- **修复：** `.github/workflows/flutter-quality.yml` 移除 `push: branches: [master]`，保留 `workflow_dispatch`；文件内 Flutter analyze、assistant history resume、完整 Dart 测试、Android Native/JVM 单测及 Find N2 arm64 Debug 诊断步骤全部保留，未删除或缩减测试。
- **精确 HEAD CI：** Branch validation job `140838053127` SUCCESS；Flutter regression job `140838053340` SUCCESS；Android arm64/JVM job `140839506843` SUCCESS；PR required gate job `140840474683` SUCCESS；Fork License run `46099363860` SUCCESS。
- **边界：** 只改变 master 的自动触发频率；手动 Quality Gate 仍可运行。PR 的阻断门禁、Fork License 独立检查与 master Flutter tests 不变。

## 143. 2026-11-28 Native GPU→CPU fallback 原因状态可观测（PR #618）

- **基线与树完整性：** 初始功能分支后续一次同步错误地将 Git tree 覆盖为仅含 `MainActivity.kt` 的不完整 tree；合并前从最新完整 master tree 恢复，排除全仓无关删除。最终 PR changed files 严格为 5 个：Native `MainActivity.kt`、`LocalAiModelStatus` 服务模型、backend settings tile、两份聚焦 Dart 测试；完整 tree 2,628 entries / 2,538 files。
- **合并：** 最终 HEAD `0b2aff6963e6fe79dabe788b05a529a273840567`，squash merge commit `73a79b9ac36879b22db60c8be9c1cd25ef31037a`。
- **行为：** GPU 初始化失败且 CPU fallback 成功时保存当前 Native runtime 的 `backendFallbackReason`，在 `LocalAiModelStatus` 中返回并由设置 tile 显示；GPU 成功、显式选择 CPU、runtime/model release 时清空。没有改变 fallback 策略、模型调用入口、业务权限或四项 capability allowlist。
- **回归：** `test/local_ai_service_test.dart` 的“Native GPU fallback reason is preserved in model status”；`test/local_ai_backend_settings_tile_test.dart` 的“shows the Native GPU-to-CPU fallback reason”；Android arm64/JVM job 覆盖 Native 单元测试。
- **精确 HEAD CI：** Branch validation job `140844538153` SUCCESS；Flutter regression job `140844538488` SUCCESS；Android arm64/JVM job `140846198464` SUCCESS（22/22）；PR required gate job `140847230585` SUCCESS；Fork License run `46101434294` SUCCESS。
- **合并后主线：** `master@73a79b9a` Push run `46102435178` 的 Flutter regression job `140847654952`、Android arm64/JVM job `140849750121` 与 Fork License run `46102435181` 均 SUCCESS；Push 上的 Branch validation / PR required gate SKIPPED，不计 PASS。
- **边界：** CI 仅证明结构化状态、Dart/UI 回归和 JVM/Native 单测；Find N2 GPU 初始化失败、真实 CPU fallback、切换和长时稳定性必须由实机 TRACE 验证，继续 MISSING / UNKNOWN。

## 144. 2026-11-28 五运六气与小六壬宫名模式路由优先级（PR #615）

- **基线与合并：** 从 `master@6ec027592dd6915aafd0353818214ed87675a86e` 建立独立路由任务，后同步到 PR #618 合并后的最新 master。最终 PR HEAD `4a916dd8847404406364a59a43865b21149a8310`，squash merge commit `f4b2aaab42e498bdca48ed55f45d39b8f18319cd`；PR 变更严格为 `lib/services/assistant_conversation_orchestrator.dart` 与对应测试文件两项。
- **路由修正：** `AssistantConversationOrchestrator.resolve` 为确定性入口模式路由。小六壬宫名短路限定于非 Yunqi-only domain；“五运六气空亡”不会因单独出现“空亡”被误判为 metaphysics；“五运六气空亡的含义是什么”进入 learning；独立“空亡”进入 metaphysics。
- **工具边界：** 显式术数动作词、已匹配工具动作、知识解释 cue、pending tool selection 继续受既有优先级保护；路由只决定模式/澄清，不执行工具、不创建授权，不扩大 Core-4 四项 capability allowlist。
- **回归：** 新增“**五运六气领域优先于同句的小六壬宫名，独立宫名仍进入玄学**”；保留原有 78 个以上路由/工具动作相关用例，没有删除测试或降低断言。
- **精确 HEAD CI：** Branch validation job `140847951174` SUCCESS（16/16）；Flutter regression job `140847950958` SUCCESS；Android arm64/JVM job `140849888468` SUCCESS（22/22）；PR required gate job `140850831785` SUCCESS；Fork License run `46102527332` SUCCESS。
- **合并后主线：** 当前 `master@f4b2aaab42e498bdca48ed55f45d39b8f18319cd` Push run `46103578217` 的 Flutter regression job `140851236286` 与 Android arm64/JVM job `140852758501` 均 SUCCESS；Fork License run `46103578205` SUCCESS。Push 的 Branch validation job `140851237663` 与 PR required gate job `140853757013` 为 SKIPPED，不计 PASS。
- **边界：** 不改五层 AI 合同、Reasoning DTO、知识召回/排序、SessionState、业务执行或 UI 产品定位；这是一项确定性模式路由优先级修复，不是新增 Agent 或工具执行权限。


## 145. 2026-11-28 PR #617 合并后 AI 云端收尾、master 保护与主线同步

- **当前仓库基线：** PR #617 已合并，当前仓库 `master@b188aadbe10b91a2dd639e2c51e901039801e447`。PR #617 最终 HEAD `9f87ad7d8f339988700161c74ca6b0f24394d033`，merge commit 为上述 master SHA；该 PR 仅更新架构文档与本执行台账，没有运行时代码、Workflow、许可证清单或设备交接文件变更。
- **运行时代码基线：** 当前 AI 五层运行时代码的最新变化仍落在 `master@f4b2aaab42e498bdca48ed55f45d39b8f18319cd`；PR #617 是其后的文档专用提交。因此不能把文档提交误称为新的运行时代码批次。
- **PR #617 精确 HEAD 自动验收：** Branch validation job `140854181797`、Flutter regression job `140854181627`、Android arm64/JVM job `140855769369`、PR required gate job `140856635902`、Fork License run `46104525606` 均 SUCCESS，全部对应 PR 最终 HEAD `9f87ad7d8f339988700161c74ca6b0f24394d033`。
- **PR #617 合并后主线 CI：** Flutter tests Push run `46105373769` 已完成；Flutter regression job `140856830001` SUCCESS，Android arm64/JVM job `140858889845` SUCCESS；独立 Fork License run `46105373752` SUCCESS。Push 事件的 Branch validation job `140856831095` 与 PR required gate job `140859960445` 为 SKIPPED，不计 PASS；PR required gate 应在后续 PR 事件中验收。
- **master 分支保护状态：** 仓库管理员已确认按本规范 §6.2 的网页方法完成 classic branch protection。公开 `branches/master` 响应独立确认 `protected=true`、`protection.enabled=true`、required-check enforcement 为 `everyone`，且必需检查精确为 `PR required gate` 与 `Fork license inventory and boundary`（GitHub Actions App）。当前 GitHub 集成连接无法读取完整 `/branches/master/protection` 详情；`strict`、PR review 对象、`enforce_admins`、force-push/deletion 等字段未能通过该 API 独立复核。用户报告已按方法一完成全部网页配置；本台账不把不可读取字段表述为 API 独立验证通过。
- **Native 多轮 / Core-1：** PR #610 的跨 MethodChannel 用户自述投影上限、显式截断 Boolean 和 Native reset 前二次校验已进入主线。当前云端确定性记忆隔离范围已有 transcript、SessionState、dirty-KV、Reasoning Ledger、UNKNOWN 不重放及相应 Flutter/Kotlin 自动化证据；本轮源码复核未发现新的、可由云端确定性复现的缺陷，因此不新开运行时代码分支。KV Cache token 只读观测不等于 App 可用输入 Token 预算；`conversationKvCacheBudgetStatus=NOT_CONFIGURED_DEVICE_CALIBRATION_REQUIRED` 维持原状，不猜阈值、不新增自动摘要/压缩。
- **Core-0 至 Core-5：** 云端约定范围完成；Core-2 不重复建设召回/排序，不引入无证据 Embedding/Reranker；Core-3 保留辅助窄 DTO，拒绝旧自由文本入口；Core-4 白名单仍只有 `dosage`、`solar_terms`、`yuxiaji_omen`、`sanshan_lingqian`，显式确认及 UNKNOWN 不重放边界不变；Core-5 20 轮知识问答和单次工具执行 E2E 是 fake Native/executor 的应用层验证，不替代真实模型/设备证明。
- **工作流 H：** 云端代码、自动化测试、架构映射、执行台账和 CI 已达到当前约定范围；整体仍为 `PARTIAL`，唯一剩余收尾是 Find N2 本地真实证据，不反向阻塞云端。
- **工作流 I：** 用户 Markdown 书架继续 `DEFERRED / NOT AUTHORIZED`，不启动，不纳入本轮验收范围。
- **设备边界：** Find N2 GPU/CPU 各至少 20 轮、Gemma 4 E4B 实际推理、`state:7`、媒体、Activity/process restart、SQLite/Flutter/Native transcript 对照、真实 KV Cache/context 数值、覆盖升级和授权/Keystore 等场景仍按唯一 `docs/local-real-device-acceptance-handoff.md` 记录为 MISSING / UNKNOWN / LOCAL ONLY。不得修改该文件制造“设备收尾”状态。
- **下一步放行：** 先完成本次文档同步 PR 的最终 HEAD Branch validation、Flutter regression、Android arm64/JVM、PR required gate 和 Fork License 验收。除此以外，在取得设备校准/TRACE 前不增加 Core-1 Token 预算实现或其他推测性 Native 运行时改造；全部云端门禁完成后，统一转入唯一 Find N2 本地验收交接。



## 146. 2026-11-28 PR #620 后主线基线、五层收尾与开放 PR 复核（Task ID: DOC-AI-POST620-MASTER-SYNC-20261128）

- **任务登记与分工：** 从完整基线 `master@9a929398e8b15fef57d8a3f749d68cbc4a5113e4` 建立独立分支 `docs/ai-post620-master-sync-20261128`，并先通过 Draft PR #621 登记任务，再实施文档同步。唯一 Owner 为 just2512（Integration + Architecture）。允许路径严格为 `docs/ai-layered-runtime-architecture.md` 与本执行台账；没有改动运行时代码、Workflow、授权实现或设备交接文件。
- **当前仓库与代码基线：** 当前仓库文档 master 为 `9a929398e8b15fef57d8a3f749d68cbc4a5113e4`（PR #620 合并提交）。当前 AI 五层运行时代码基线仍为 `f4b2aaab42e498bdca48ed55f45d39b8f18319cd`；PR #617（`b188aadbe10b91a2dd639e2c51e901039801e447`）和 PR #620 均为文档专用提交，不应把文档 HEAD 误记为新运行时代码。
- **PR #620 精确 HEAD 自动验收：** PR 最终 HEAD 为 `331763a5544f5ac4bf499fdd2d549a8dfee8ede8`；Branch validation job `140862104727`、Flutter regression job `140862104447`、Android arm64/JVM job `140864111270`、PR required gate job `140865099452`、Fork License run `46107061082` 均 SUCCESS。五项结果均绑定上述同一 PR HEAD。
- **PR #620 合并后主线 CI：** merge commit / master HEAD 为 `9a929398e8b15fef57d8a3f749d68cbc4a5113e4`。Flutter regression job `140869245983`、Android arm64/JVM job `140871145617`、Fork License run `46109373085` 均 SUCCESS。Push 事件的 Branch validation job `140869247091` 与 PR required gate job `140872191422` 为 SKIPPED；它们是 PR 事件门禁，不计 PASS，也不构成失败。
- **master 保护状态：** PR #620 合并后公开 branch 响应仍返回 `protected=true`、`protection.enabled=true`、enforcement `everyone`，必需检查准确为 `PR required gate` 与 `Fork license inventory and boundary`。仓库管理员报告 required approvals 已设为 0；PR #620 无 review 记录且正常通过受保护合并操作，操作结果确认之前的审批阻塞已解除。当前 GitHub 集成仍不能读取完整 `/branches/master/protection`，因此审批数、strict、enforce_admins、强推/删除开关等未被 API 逐项独立读取；不得扩张成未经核验的 PASS。
- **Core-0 到 Core-5 当前判定：** Core-0 契约与源码映射已完成；Core-1 云端 transcript/SessionState/dirty-KV/Reasoning Ledger/UNKNOWN 不重放和 Native restore envelope 边界已有代码与自动化证据；Core-2 当前约定范围的 CandidateEvidence、多源聚合、独立 RankedEvidenceSet/KEEP-DROP 和 golden regression 已完成；Core-3 五种主文本模式与图片/音频结构化 ReasoningRequest/Response 已接线，旧自由文本入口 fail-closed；Core-4 ACTION_PROPOSAL 仅允许 `dosage`、`solar_terms`、`yuxiaji_omen`、`sanshan_lingqian` 四项，需 App 显式确认，UNKNOWN 不重放；Core-5 20 轮知识问答与一次工具执行 E2E 仍是 fake Native/executor 的应用层测试，不代表真实 E4B。
- **Native 多轮 / Core-1 未闭合边界：** 成功 transcript、Native context、SessionState、临时 RAG 与请求 Ledger 继续分离；历史恢复用户输入跨 MethodChannel 前已限定最近 60 条非空输入，单条格式化不超过 2,000 UTF-16、总量不超过 16,000 UTF-16，并携带显式截断 Boolean，Native 在 reset 前二次校验。KV Cache token 数与模型声明 maxContextTokens 只是只读观察，`conversationKvCacheBudgetStatus=NOT_CONFIGURED_DEVICE_CALIBRATION_REQUIRED`；没有 Find N2 测量前不猜 App 可用输入 Token budget、输出预留、动态阈值或自动压缩。本轮云端复核未发现可确定复现的新 Native 运行时缺陷，因此不新开代码 PR。
- **开放 PR 复核（以当前 master 与 compare API 为准）：**
  - **PR #539 — BLOCKED：** `chore/remove-source-archaeology-residue-20261125` 相对当前 master ahead 4 / behind 209，34 个变更文件。除修改两份共享架构/台账外，还删除多份 AI 能力/来源审计、经典检索 golden review、经典来源 manifest 及其测试等文件。合并前必须逐项证明每份被删资料/测试已被替代且没有来源证据损失；当前不合并、不关闭，也不得覆盖本次文档同步。
  - **PR #564 — NEEDS_REBASE：** `fix/android-launcher-icon-safe-scale-20261126` ahead 3 / behind 154，11 个变更文件，集中于 Launcher 图标资源、图标资源回归与品牌实机验收步骤。当前 PR API 曾返回 mergeable=true，但其 base 明显落后；需从最新 master 重审最终资源差异并重新运行适用 CI，静态安全区测试不替代 Find N2 遮罩截图。
  - **PR #589 — NEEDS_REBASE：** `docs/about-origin-goals-audience-2026-11-27` ahead 12 / behind 29，5 个变更文件。已审读 About 页面增量：名称由来对应《天纪》《人纪》《地纪》，项目表述为离线优先学习工具，并排除“中医诊疗软件”等定位；内容与当前已确认产品边界一致。仍须基于最新 master 重审 `app_dialogs.dart`、测试和许可证清单差异后再验收，不从旧 HEAD 继承 CI。
  - **PR #416 — BLOCKED / 保持 Draft：** `feature/pro-license-batch-1` ahead 36 / behind 446，22 个变更文件，覆盖授权协议/验签/离线签发、测试、Workflow、共享台账，并修改已退役的旧设备交接路径 `docs/find-n2-e4b-local-handover.md`。需基于最新主线重新审核授权范围、生产 Trust Anchor、Workflow 门禁和唯一设备交接归属；在此之前保持 Draft，不合并。
  - 上述四个 PR 当前均没有未解决 review thread；PR #539/#416 含共享台账/架构路径，故在本次 #621 文档 single-writer 批次完成前不允许并发写入这两份共享文件。没有批量关闭或自动合并任何旧 PR。
- **工作流 H：** 五层核心职责解耦的云端代码、自动化测试、架构映射、执行台账和主线 CI 已达到当前约定范围；整体仍为 `PARTIAL`，剩余为 Find N2 本地真实证据，不反向阻塞已完成的云端切片。
- **工作流 I：** 用户 Markdown 书架继续 `DEFERRED / NOT AUTHORIZED`；本轮没有建分支、实现或改变其状态。
- **设备状态：** Find N2 GPU/CPU 各至少 20 轮、Gemma 4 E4B 实际推理、`state:7`、媒体、Activity/process restart、SQLite/Flutter/Native transcript 对照、真实 KV Cache/context 数值、覆盖升级和授权/Keystore 等仍为 MISSING / UNKNOWN / LOCAL ONLY。唯一设备交接文件 `docs/local-real-device-acceptance-handoff.md` 未修改；执行前必须重新 fetch 最新 master 并记录实际构建 SHA。
- **下一步放行：** 先验收并合并 PR #621 的文档同步（所有五项 PR 门禁必须对其最终 HEAD 为 SUCCESS）。随后逐个决定旧 PR 是否重基/拆分/保留，不将它们合并为 AI 五层收尾的隐含依赖。除非后续审计找到可复现的云端 Native 缺陷，否则不新增 Core-1 运行时代码；完成云端收尾后统一交付 Find N2 本地验收。 


## 147. 2026-11-28 PR #622 合并后 Core-1 SessionState 收尾与当前主线同步（Task ID: DOC-AI-POST622-CLOSEOUT-20261128）

- **文档任务登记与基线：** 从完整基线 `master@805f006ed502c5cbf10dba4ad30428ee9761eb42` 建立独立分支 `docs/ai-post622-closeout-20261128`，先以仅含本登记段的提交 `0902f1463bfa48a2abf9a03bbdaac15becb98eeb` 创建 Draft PR #623。唯一 Owner 为 just2512（Integration + Architecture）。允许路径严格为本文件、`docs/ai-layered-runtime-architecture.md` 与唯一活动设备交接单 `docs/local-real-device-acceptance-handoff.md`；没有修改应用代码、测试、Workflow、license inventory 或授权实现。
- **PR #622 基线与合并：** 原提交 `192c21465585a2a6284d41ee3f742dea507f6e7d` 基于旧 master `faf243c3779b79da9129e7a3a06a5e94790bc14d`。重新对齐最新主线 `747b5193844b1e276af50bfaac1366c534f9e371` 后，最终 PR HEAD 为 `1bd334ba64d46488a7008a49647bf83860f652cb`，compare 为 ahead 1 / behind 0、仅 12 个原允许文件；PR #622 已以 squash merge 合入，merge commit / 当前代码 master 为 `805f006ed502c5cbf10dba4ad30428ee9761eb42`。
- **PR #622 精确 HEAD 自动验收：** Branch validation job `140903069854` SUCCESS；Flutter regression job `140903070020` SUCCESS；Android arm64/JVM job `140905099227` SUCCESS；PR required gate job `140905913256` SUCCESS；Fork License run `46120281090` / job `140903069713` SUCCESS。五项结果全部绑定最终 HEAD `1bd334ba64d46488a7008a49647bf83860f652cb`；旧 HEAD 检查未继承。
- **Core-1 本批变更：** 新增 `AssistantConversationStore.getAssistantMessagesForSessionState`，由 SQLite 只读取当前 conversation 最近最多 129 条 user/assistant 行，排除 hidden tool/system 行、按 ID 顺序返回，assistant 正文不投影。SnapshotBuilder 最多处理最近 128 条；检测到更早历史后标记 PARTIAL。SQL 层限制用户正文与 metadata 投影；Builder 在 replayability JSON 解码前拒绝超限 metadata；evidence 引用最多 64 条并显式报告截断。原 `getAssistantMessages` 完整历史合同保持不变，继续服务 UI 与 Reasoning Ledger。
- **Core-1 未闭合边界：** 本批只解决 Dart/SQLite SessionState 投影读取与暂存数据结构边界，不改变 Native KV Cache 生命周期，不配置 App 可用 Token/input budget，不增加自动摘要/压缩。Native `Conversation.getTokenCount()` / `ModelInfo.maxContextTokens()` 仍只是只读观测，`conversationKvCacheBudgetStatus=NOT_CONFIGURED_DEVICE_CALIBRATION_REQUIRED`；Find N2 GPU/CPU 多轮、state:7、媒体、Activity/process restart、真实 token/context 数值与 transcript 三方一致性继续 MISSING / UNKNOWN / LOCAL ONLY。
- **PR #622 合并后 master Push CI（run 创建于 2026-11-28 07:29 UTC）：** Fork License run `46121415846` / job `140906580920` SUCCESS；Flutter tests run `46121415768` / job `140906580424` 在本段记录生成时仍 IN_PROGRESS，最终结果以该 run 更新为准。Push 事件的 Branch validation job `140906581519` 为 SKIPPED，不计 PASS；PR required gate 是 PR 事件门禁，不能用 Push 事件 SKIPPED 冒充通过。PR #622 自身五项 PR 门禁已经全部 SUCCESS。
- **当前开放 PR 复核（compare 基线为 `805f006ed502c5cbf10dba4ad30428ee9761eb42`）：**
  - **PR #539 — BLOCKED / Draft：** ahead 4 / behind 213，34 个文件。仍删除来源审计、classic manifest、golden review 与测试等资产，没有逐项替代映射和等价来源/回归证明；不合并、不关闭。与本轮 Core-1 PR 曾共享 `lib/screens/local_ai_interview_screen.dart`；#622 已合入，文件修改所有权窗口结束，但 #539 的删除资产阻塞不因此解除。#539 被告知在本 PR #623 文档 single-writer 窗口内不修改架构/台账/唯一设备交接文档。
  - **PR #564 — 已合并：** merge commit `747b5193844b1e276af50bfaac1366c534f9e371`。Launcher 自适应图标资源与自动化检查已在主线；Find N2 ColorOS 遮罩截图仍 MISSING / LOCAL ONLY。
  - **PR #589 — 已合并：** merge commit `faf243c3779b79da9129e7a3a06a5e94790bc14d`。About 页面保留《天纪》《人纪》《地纪》来源与离线优先学习工具定位，不改变产品边界。
  - **PR #416 — BLOCKED / Draft：** ahead 36 / behind 450，22 个变更文件。仍是旧 v1.1 授权方案，与主线 v1.3 的 `protocol_revision`、Key Ring、Keystore、TokenStore 和唯一设备交接边界冲突；不机械 rebase。生产 Trust Anchor、公钥来源、离线私钥备份/恢复演练、正式签发及 Find N2 Keystore 生命周期仍 UNKNOWN / MISSING。
- **工作流 H：** Core-0 契约/源码映射已完成；Core-1 云端 transcript、SessionState owner/provenance、dirty-KV、Request Ledger、UNKNOWN 不重放及本次 SQL 有界读取已有代码和自动化证据；Core-2 当前约定范围完成；Core-3 结构化文本/媒体协议与旧自由文本入口 fail-closed 已完成；Core-4 仍仅四项显式确认能力；Core-5 20 轮问答和单次工具闭环仍是 fake Native/executor 的应用层 E2E。工作流 H 整体继续 PARTIAL，剩余为 Find N2 实机证据，不反向阻塞云端。
- **工作流 I：** 用户 Markdown 书架继续 `DEFERRED / NOT AUTHORIZED`，本轮未启动、未建分支、未实现。
- **设备交接：** 唯一活动文件 `docs/local-real-device-acceptance-handoff.md` 已同步 #564 合并状态、#622 代码/CI 证据和运行时代码基线；所有真机项目保持 MISSING / UNKNOWN / LOCAL ONLY。执行前须再次 fetch 最新 master、确认 CI 终态、记录实际构建 SHA、APK/签名元数据。
- **下一步放行：** 先完成 PR #623 的文档/设备交接同步并对其最终 HEAD 验收五项门禁；之后若无新的可复现云端缺陷，不再新增猜测性 Core-1 运行时代码或 Token budget 实现，统一交付 Find N2 本地验收。


## 148. 2026-11-28 Native 多轮审计补齐 #610/#618/#622（Task ID: DOC-NATIVE-MULTITURN-AUDIT-POST610-622-20261128）

- **基线：** 从 `master@57f6fbef193d28fc6c3493c8740d672038fdd52c` 创建独立文档分支 `docs/native-multiturn-audit-post610-622-20261128`；该基线已包含 PR #623 文档收尾及 PR #622 Core-1 合并代码。
- **目标：** 仅补齐 `docs/local-ai-multiturn-audit.md` 对 #610 用户自述跨 MethodChannel 限界、#618 GPU→CPU fallback 原因观测、#622 SessionState SQLite 有界读取的交叉证据；明确哪些是 Native 运行时、哪些是 Dart/SQLite 会话记忆边界，避免将不同层的状态混记。
- **允许路径：** `docs/local-ai-multiturn-audit.md`、本执行台账。不得修改架构规范、产品定位、应用代码、测试、Workflow、license inventory 或唯一设备交接单。
- **文件所有权：** 本任务单一 Owner；PR #539 在本任务合入前不得覆盖执行台账。其余打开 PR 不得修改本任务允许路径。
- **验收：** 每项结论绑定实际 PR merge/head SHA、源码/测试定位和对应精确 CI；SKIPPED 不计 PASS；区分 PR-head 检查与 master Push 检查；设备场景保持 MISSING / UNKNOWN / LOCAL ONLY；不得推导 Token 预算，不引入自动摘要/压缩。
- **不做事项：** 本任务不是 Native 运行时代码改造，不重做五层职责，不扩展 Core-4 白名单，不启动工作流 I；若源码审计没有可云端复现的缺陷，不新建运行时代码 PR。
- **回滚：** 只回滚本 PR 的两份文档提交；不改历史合并代码与设备结果。


## 149. 2026-11-28 Native 多轮专项审计与 Core-1 交叉证据同步（Task ID: DOC-NATIVE-MULTITURN-AUDIT-POST610-622-20261128）

- **基线/分支：** `master@57f6fbef193d28fc6c3493c8740d672038fdd52c`；独立分支 `docs/native-multiturn-audit-post610-622-20261128`；PR #624。登记提交 `5f970e7c19627196dacfc6a39663ba7a945571ab`，审计更新提交 `8d5a61091b62b7cc7fefbae4dcba79d2947003f5`。本任务只改 Native 多轮专项审计与执行台账，不改架构规范、运行时代码、测试、Workflow、license inventory 或唯一设备交接单。
- **审计增量：** `docs/local-ai-multiturn-audit.md` 新增 §13，明确区分 Native 成功 transcript、跨 MethodChannel 症状整理 user projection、Dart/SQLite SessionState 三个独立边界；分别同步 PR #610（merge `bcfa2e36440689d7d5cd12abfd80cf191c6d66dc`）、#618（merge `73a79b9ac36879b22db60c8be9c1cd25ef31037a`）、#622（merge `805f006ed502c5cbf10dba4ad30428ee9761eb42`）的源码定位、测试锚点和精确 HEAD CI。历史 §10–§12 不回写。
- **Native 多轮结论：** 最近 12 个完整成功轮次/10,000 UTF-16 transcript、用户自述最近 60 项/单条 2,000/合计 16,000 UTF-16、SessionState 最近 128 行与 64 evidence 引用是不同的数据投影，不是模型 Token 预算。KV Cache token 与模型声明 maxContextTokens 只读观测；`conversationKvCacheBudgetStatus=NOT_CONFIGURED_DEVICE_CALIBRATION_REQUIRED` 保持不变。
- **当前主线 CI：** master `57f6fbef193d28fc6c3493c8740d672038fdd52c` 的 Flutter regression job `140910480679`、Android arm64/JVM job `140912271947`、Fork License job `140910480437` 均 SUCCESS；Push 事件 Branch validation `140910481473`、PR required gate `140913307538` 为 SKIPPED，不计 PASS。PR #623 精确 HEAD `aa5d33362cd2fc3eba9fde9ea2e2add627429b87` 的五项 PR 门禁均 SUCCESS。
- **本轮源码复核：** 检查了 Native transcript restore envelope、60/2,000/16,000 UTF-16 projection、SessionState SQLite 有界查询、128/129 行边界、64 evidence 引用、fallback reason 生命周期及对应回归锚点；没有发现新的、可仅凭仓库源码/自动化稳定复现的 Native 多轮缺陷。本任务不新建运行时代码分支，不推测 Token budget，不引入自动摘要/压缩。
- **开放 PR 状态：** #539 继续 BLOCKED / Draft，8 项来源审计/manifest/golden review/测试删除仍缺逐项替代位置和等价证据；#416 继续 BLOCKED / Draft，旧 v1.1 授权方案不能机械并入 v1.3。两者不与本任务争抢代码文件；#539 不得覆盖本任务执行台账。当前 compare 以 master `57f6fbef` 重新核对，数值见 PR 评论/最新 compare。
- **设备/工作流：** Find N2 GPU/CPU 各 20 轮、state:7、媒体、Activity/process restart、三方 transcript 一致性、真实 Token/context 观测和 AI 数据清理实测仍为 MISSING / UNKNOWN / LOCAL ONLY；只能回填唯一 `docs/local-real-device-acceptance-handoff.md` §7.1。工作流 H 云端代码、测试、架构映射、审计文档与主线 CI 达到当前约定范围，整体仍 PARTIAL；工作流 I 继续 DEFERRED / NOT AUTHORIZED。
- **PR #624 自身验收：** 最终 HEAD 的 Branch validation、Flutter regression、Android arm64/JVM、PR required gate 与 Fork License 全部以 GitHub 精确 HEAD checks 核验；SKIPPED 不计 PASS。Find N2 设备证据不由 CI 替代。


## 150. 2026-11-28 PR #539/#416 共享文件冲突解除与 v1.4 本地/云端架构正式同步（Task ID: DOC-AI-MODEL-SYNC-20261128）

- **Integration 基线：** PR #625 已合并；本同步任务从 `master@c0dbf72cebc8345fc58163b9fe4cf30ee353820d` 建立独立分支 `docs/integrate-ai-local-cloud-runtime-docs-20261128`，登记 PR #627。唯一 Owner 为 Integration；Architecture 审核五层/授权一致性。允许路径仅 `docs/ai-layered-runtime-architecture.md`、`docs/ai-capability-audit.md`、`docs/pro-edition-license-protocol.md` 与本执行台账；不改运行时代码、测试、Workflow、license inventory 或唯一设备交接单。
- **共享文件冲突处置 — PR #416：** 已于 2026-11-28 关闭，状态 `CLOSED / SUPERSEDED BY MASTER`，没有合并、没有删除分支。旧 v1.1 授权方案不 rebase、不恢复：当前 master 已包含 v1.3 protocol revision 2、单一 `ai_access`、修订 1 兼容映射、LicenseKeyRingFactory、LicensePlatform、LicenseVerifier、EntitlementService、Android Keystore/TokenStore/Native Gate，以及更新后的离线 Issuer 和跨语言测试。旧协议把 request_nonce/request_sha256 回显进 Token、独立 SQLite 授权库及多 Feature 收费边界均被当前主线设计取代。旧设备交接路径 docs/find-n2-e4b-local-handover.md 不恢复；唯一设备事实源仍是 docs/local-real-device-acceptance-handoff.md。生产 Trust Anchor 来源、私钥备份/恢复演练、运营签发和 Find N2 Keystore 真实行为继续 UNKNOWN / MISSING / LOCAL ONLY。
- **共享文件冲突处置 — PR #539：** 已于 2026-11-28 关闭，状态 `CLOSED WITHOUT MERGE / SHARED FILE OWNERSHIP RELEASED`，不删除旧分支与 commits。该 PR 的八项删除全部判定 `RETAIN PENDING REVIEW`，当前没有删除：docs/ai-capability-audit-report.md、docs/classic-rule-source-manifest.json、docs/classic-retrieval-golden-review.md、docs/tcm-diagnosis-zangfu-source-audit.md、docs/app_capability_ai_integration_audit.md、docs/2026-11-04-unified-assistant-acceptance-audit.md、docs/2026-11-06-execution-audit.md、test/classic_rule_source_manifest_test.dart。原因是没有逐项替代位置、证据退役说明和等价测试覆盖。PR 运行时代码改动会移除 CombinedPattern.source、原始条文标记/来源提示或 MISSING / UNKNOWN 说明，未证明不会丢失学习来源和不确定性语义，因此不采纳；仅保留旧 condition key 改名提议在旧分支，未 cherry-pick。关闭后释放 ai-capability-audit.md、ai-layered-runtime-architecture.md 与本执行台账的单写者占用。
- **架构约束正式落地：** PR #625 将 docs/pro-edition-architecture-constraints.md v1.4 §18 合入 master，merge commit `c0dbf72cebc8345fc58163b9fe4cf30ee353820d`；PR 最终 HEAD `05e2bc86d6fc42a4820e30cbd15681d9a2112c02` 的 Branch validation job `140943426056`、Flutter regression job `140943426228`、Android arm64/JVM（同一 workflow run 的 build-apk job，结果见 run `46133420640`）、PR required gate 与 Fork License run `46133420631` 均 SUCCESS，五项检查均绑定该最终 HEAD。
- **v1.4 当前架构决策：** 本地与云端是同级正式模型运行时；默认推理、图片理解、音频理解、Embedding、Reranker 五项任务均可按用户配置选择本地或云端模型。图片/音频未单独配置时跟随默认推理模型；Embedding/Reranker 未配置时保留现有确定性召回/排序。模型能力不探测、不按名称推断、不自动切换、不展示每轮路由原因。单一签名 `ai_access` + 用户 AI 总开关共同决定调用资格，不新增 cloud_ai_access 或按任务 Feature；Token wire format 不变。每个生成模型配置 contextWindowTokens/maxOutputTokens，支持预设与自定义到 1M，但不得越过实际 Tokenizer/运行时/Find N2 本地可用边界。
- **五层/审计/授权同步：** PR #627 将上述决策同步至 ai-layered-runtime-architecture.md §10、ai-capability-audit.md §18、pro-edition-license-protocol.md §9 与本台账。本地/云端 Embedding 的向量空间/索引 generation 与来源回链、Reranker 仅重排输入候选 ID、统一 AI 门禁、请求 UNKNOWN 不重放、模型上下文与历史记忆分离均为后续实现约束，不是当前完成声明。
- **当前运行时代码状态：** 当前已确认本地生成模型为 Gemma 4 E4B + LiteRT-LM；现有 LocalAiService / Native Engine 只证明 E4B 当前聊天/多模态路径。独立本地 Embedding/Reranker runtime、Tokenizer、模型格式、索引构建/查询、Find N2 真实耗时/内存/稳定性均为 `MISSING / NEEDS LOCAL AUDIT`。云端 Provider 管理、Credential Vault、Model Gateway、云端 LLM/图片/音频、云端 Embedding/Reranker、用户 AI 总开关、TaskModelSelection、生成模型上下文 Token budget 端到端接线均为 `NOT_STARTED / MISSING`。不将文档合并、UI 配置或 Mock 测试记为 PASS。
- **本地并行任务：** PR #626（Task ID `LOCAL-MODEL-EMBED-RERANK-AUDIT-20261128`）是 Local 只读审计任务卡。PR #625 合并后，任务卡登记分支已从旧基线重锚定到 `master@c0dbf72cebc8345fc58163b9fe4cf30ee353820d`；当前登记 HEAD `a887b3474dedf5c464bd6c2d4e437030f8a97617` 相对 master ahead 1 / behind 0、无文件 diff。该登记分支不承担代码实施；Local 实际审计必须重新从最新 `origin/master` 建立独立 worktree/代码分支，核查 Gradle/Native 依赖、模型格式/Tokenizer、内存/耗时/Find N2 设备能力，不修改共享规范。旧任务卡 HEAD 的 Branch validation、Flutter regression、Android arm64/JVM、Fork License 结果不继承至新的登记 HEAD，也不证明本地 Embedding/Reranker 已实现或设备 PASS。审计结果须回写 PR #626，并在需要设备证据时按唯一交接文件记录。
- **远端后续任务：** 在五层架构 §10、AI 审计 §18 和专业版架构 v1.4 §18 合同合入后，Remote 可另立独立 Task ID/PR，按小批量实现 ProviderConfig/ModelConfig、ProviderCredentialVault、统一 AI Gateway 与总开关、云端各任务 Adapter、配置持久化及索引 generation；不得与 Local 同时修改同一模型加载器/索引 Schema 文件。共享架构规范由 Architecture 单写，执行台账由 Integration 单写，设备交接由 Local 单写。
- **优势/风险与回滚：** 统一 ai_access 避免重复权益，本地/云端由用户按任务选择可保持行为明确；代价是要建设两个独立运行时和 Token 预算。向量模型切换必须隔离索引 generation；本地模型必须由 Find N2 测量证明。回滚只针对每个模型 Adapter/配置切片，Embedding 失败保留旧索引；关闭 AI 不删除用户数据。
- **未闭合项与下一步：** PR #627 最终 HEAD 的 Branch validation、Flutter regression、Android arm64/JVM、PR required gate、Fork License 以精确 SHA 取得终态前保持 IN_PROGRESS；合并后从最新 master 再次检查 PR #626 与本地工作区结果。不要把本节中计划的远端实现写成已开工；无依赖的 Local 审计与后续 Remote 任务分别登记、各自执行。

## 151. 本地与云端 AI 模型完整开发方案正式纳入执行基线（Task ID: DOC-AI-LOCAL-CLOUD-DEV-PLAN-20261128）

- **方案文件：** docs/ai-local-cloud-model-development-plan.md，版本 1.0；本节与该文件共同构成后续模型改造的强制约束。
- **本节目的：** v1.4 架构约束只回答允许的能力和边界；本方案补齐 ProviderConfig、ModelConfig、TaskModelSelection、Credential Vault、统一 Model Gateway、本地模型清单/导入、Cloud Provider Adapter、五类任务请求链路、Embedding 向量索引 generation、Reranker 候选 ID 合同、Token 预算、设置 UI、DB migration、错误语义、回滚和分阶段任务。不得再把“架构原则已写明”当成“开发方案已完整”。
- **方案任务基线：** 当前文档 Integration 分支从 master@c0dbf72cebc8345fc58163b9fe4cf30ee353820d 延续；AI 运行时代码锚点仍为 PR #622 merge 805f006ed502c5cbf10dba4ad30428ee9761eb42。当前 master DB schema 在该基线源码中为 version 8；实际 migration 开始前必须重读最新 master。
- **当前真实代码复用点：** LocalAiService/Android MainActivity 仅证明 E4B 生成式与媒体路径；SettingsRepository/user_settings 只适合简单偏好，SettingsScreen 现有 LocalAiBackendSettingsTile 只管理 E4B 后端；EntitlementService/AiModelAccessPlatform/AiModelAccessGate 是唯一授权现有基础；CandidateEvidence/MultiSourceEvidencePipeline/SourceAwareLegacyEvidenceRanker 是确定性知识召回与排序基础，不是向量索引或模型 Reranker。
- **Local 并行入口：** PR #626 继续作为本地 Embedding/Reranker 只读审计任务登记卡。必须先确认 runtime、model format、Tokenizer、manifest、设备内存/耗时与释放路径；若当前 Find N2 缺乏可验证 runtime，状态保持 MISSING/LOCAL ONLY，不得提前接入未经验证的依赖或模型文件。
- **Remote 后续顺序：** Provider/Model/Selection 与安全凭证存储 → 统一授权 Gateway/HTTP transport → 云端文本推理 → 云端图片/音频 → 云端 Embedding/Reranker Adapter → 向量索引 generation/Core-2 接线 → 设置 UI 与全链路验收。Local E/R runtime 可在公共接口冻结后与云端 Adapter 并行，但不得重叠写同一 Native loader、DB migration、VectorIndexStore 或 AssistantKnowledgeContext 文件。
- **单写者与执行治理：** Architecture 单一写入五层架构规范；Integration 单一写入本执行台账；Local 单一写入设备交接文件；各代码任务按 Task ID、最新 master SHA、独立分支、明确路径和 Owner 登记。DB 配置 migration 与索引 migration 顺序提交，不允许两个分支同时改 DatabaseHelper schema version。
- **能力状态（Stage 1 实施与云端验收，2026-11-28）：** ProviderConfig/ModelConfig/TaskModelSelection 配置合同、SQLite schema v9 与 Credential Vault = MERGED INTO MASTER `0fd7c29e0cc7b2347414483e6b17b5e4199e0e77` via PR #629；PR 最终 HEAD `ba8807993e869c17c00ed687b9fc5d870624b43a` 的五项门禁全部 SUCCESS；master Push Flutter/Android/Fork License 均 SUCCESS。AI 总开关与 Runtime Access Coordinator、Model Gateway、Provider HTTP/SSE、云端生成/多模态/Embedding/Reranker = NOT_STARTED / MISSING；本地 Embedding/Reranker runtime = MISSING / NEEDS LOCAL AUDIT；Embedding index generation = NOT_STARTED / MISSING；上下文 Token 预算端到端 = NOT_STARTED / MISSING；Find N2 KeyStore/备份/恢复及 App 升级实测 = LOCAL ONLY / UNKNOWN。代码合并与云端 CI 通过不代表 Provider 已可调用或设备已验收。
- **门禁：** 每个代码 PR 最终 HEAD 必须满足 Branch validation、Flutter regression、Android arm64/JVM、PR required gate、Fork License 五项 SUCCESS；SKIPPED 不算 PASS。合并后重新核对 master 和 Push CI。Local 模型还必须有 Find N2 实测及 TRACE。
- **纠偏：** 先前 PR #627 只同步了四份共享规范和 v1.4 约束，没有完整开发分解；本次将完整方案独立成文，并通过本执行台账和架构/审计规范建立强制链接。任何 Local/Remote 后续任务若没有引用该方案中的具体阶段、接口、文件 Owner 和验收条目，不得视为已正式登记。
### 151.1 Stage 1 配置与凭证安全实现进展（2026-11-28）

- **唯一公共配置 PR：** [#629](https://github.com/just2512/nihaixia-app/pull/629)，目标 `master`；R1A 与独立实现后集成的 R1B 共用该 PR。未另开 Credential Vault 面向 master 的第二个配置 PR。
- **代码基线：** PR 基于 `master@79324c44d638826d6e97cfb0951fc0cef35ec0f9`；集成分支为 `remote/ai-model-config-schema-20261128`。本台账提交时的精确 PR HEAD 由 GitHub PR 实时状态核验；任何后续提交都会使此前 CI 证据失效，必须重新执行五项门禁。
- **R1A 配置与迁移：** 已实现 ProviderConfig、ModelConfig、AiLocalModelAsset、TaskModelSelection、校验与事务 Repository；SQLite schema v9 在现有 `nihaisha.db` 中新增四张 AI 配置表，只保存不透明 `credentialRef`，不保存 API secret。v8→v9 迁移保持原有表；新增表/索引采用 `IF NOT EXISTS`，避免旧版 v8 打开后保留 v9 表、再次升级时重复建表。
- **迁移回滚自动化：** Repository 测试覆盖 v8→v9、旧版 v8 打开同一数据库、再升级 v9；验证 user_settings、bookmarks、assistant_messages 与新 Provider 行持续存在。此为 SQLite FFI 自动化证据，不替代 Find N2 设备升级/签名/真实数据库 TRACE。
- **R1B Credential Vault：** 已实现 create/read/exists/delete/显式 replace；引用为 `aicred:v1:` + `Random.secure()` 生成的 256-bit 不透明值。生产后端仅支持 Android 与 Windows，其他平台 fail-closed；秘密不写入 SQLite、日志或异常消息。Android 使用独立 secure-storage namespace 且 `resetOnError: false`，相应 data/config/wrapped-key preference 文件从云备份和设备迁移中排除。
- **R1B 自动化边界：** 已覆盖新增、读取、存在性、删除、未知/畸形引用、空值、读写删异常、碰撞、显式覆盖、同 Dart isolate 跨实例串行以及 Android 备份规则。Android Keystore 丢失/恢复行为仍须 Find N2 实机验证。
- **明确未进入阶段 2：** 当前 PR 不实现 RuntimeAccessCoordinator、AI 总开关接线、Model Gateway、HTTP/SSE Provider Adapter、真实云端调用、设置 UI、Embedding/Reranker runtime 或索引 generation；Provider/Model 协议适配器兼容性留待 Stage 2 Registry 定义。不得从配置表存在推断 Provider 已可调用。
- **合并状态：** PR #629 已于 2026-11-28 Squash Merge；最终 PR HEAD 为 `ba8807993e869c17c00ed687b9fc5d870624b43a`，合并提交即当前 master `0fd7c29e0cc7b2347414483e6b17b5e4199e0e77`。该精确 PR HEAD 的 Branch validation、Flutter regression、Android arm64/JVM、PR required gate、Fork License 五项均 SUCCESS。
- **设备与后续阶段：** Find N2 Keystore 丢失/恢复、备份/迁移、旧 APK 覆盖升级仍为 LOCAL ONLY / UNKNOWN，必须统一交付用户实机验收；不得用 CI 替代。Stage 1 PR 五项门禁与合并后 master Push CI 已完成，云端阶段记录同步合入后方可启动 Stage 2。
### 151.2 Stage 1 合并与 master Push 验收（2026-11-28）

- **唯一公共配置 PR：** [#629](https://github.com/just2512/nihaixia-app/pull/629) 已合并；Squash commit / master SHA：`0fd7c29e0cc7b2347414483e6b17b5e4199e0e77`。R1A 与 R1B 始终通过同一公共配置 PR 集成，没有第二个配置 PR。
- **PR 最终 HEAD 五项门禁：** `ba8807993e869c17c00ed687b9fc5d870624b43a` 上 Branch validation、Flutter regression、Android arm64/JVM、PR required gate、Fork License 全部 SUCCESS。变更文件专项测试为 37 tests passed。
- **PR Flutter 全量回归：** 2,280 passed / 15 skipped。15 项是 `yunqi_engine_test.dart` 需要外部 `D:\tools\yunqi_ref.json` 的 oracle 对拍；CI 明确报告 `MISSING oracle fixture`，保持 SKIPPED/MISSING，不计为 PASS，也未删除测试或降低门槛。
- **PR Android arm64/JVM：** APK 仅含 `arm64-v8a`，大小 134,608,769 bytes；131 JVM tests，0 failures / 0 errors / 0 skipped；备份 manifest、签名隔离与结果 XML 检查通过。
- **合并后 master Push：** `master@0fd7c29e0cc7b2347414483e6b17b5e4199e0e77` 的 Push run `46159016032` completed / SUCCESS。Flutter job `141021920486` SUCCESS，2,280 passed / 15 skipped（相同外部 oracle 夹具缺失）；Android job `141024034283` SUCCESS，arm64-only APK、131 JVM tests（0 failures/errors/skips）、manifest 与签名隔离检查通过。Fork License Push run `46159016036` / job `141021920468` SUCCESS。
- **Push 工作流条件说明：** master Push 中 Branch validation 与 PR required gate 按 workflow 条件标记 SKIPPED；它们不是该 Push 事件的失败项，也不冒充 PASS。PR 上的五项门禁已经在合并前对最终 HEAD 全部 SUCCESS。
- **当前阶段边界：** Stage 1 云端配置/Vault 的实现、PR 验收、合并、master Push CI 已闭环；Stage 2 尚未启动。Provider HTTP/SSE、Model Gateway、AI 总开关、Runtime Coordinator、真实云端请求与向量索引均仍 NOT_STARTED。Find N2 设备验证仍 LOCAL ONLY / UNKNOWN。


## 152. Stage 2 统一门禁与 Model Gateway 任务登记（Task ID: AI-MODEL-GATEWAY-20261128）

- **最新登记基线：** master@56baacebd08e8e90e818471ba558ceff209b9ca7。任务卡：docs/tasks/AI-MODEL-GATEWAY-STAGE2-20261128.md。Owner：Remote；Integration 单写执行台账与 Fork License inventory；Architecture 单写五层规范；Audit 单写能力审计规范。
- **Stage 1 依赖：** #629 R1A/R1B 已合并；Provider/Model/TaskSelection、schema v9、Credential Vault 已在 master。配置存在不等于真实 Provider 可调用。
- **Native Gate 前置：** 原 PR #631 基于旧 master，已由 #633 的最新基线替代。#633 只修改 MainActivity 的 enable 同步确认与对应架构测试，保留同步 revoke 和 epoch 防陈旧开闸。Stage 2 不拥有 MainActivity/AiModelAccessGate/AiModelAccessPlatform 通道文件；必须在 #633 合并后从最新 master 建立实现分支。
- **Stage 2 范围：** 单一 AI 总开关（user_settings.ai_enabled，缺失时默认 true 以保持已授权旧用户行为）、唯一 Runtime Access Coordinator、五个 taskKey 解析、Gateway 调用前门禁、通用安全 HTTP transport 基础。不得加入 Provider 专属 Adapter/SSE/真实网络请求；真实文本 Adapter 属于 Stage 3。
- **授权合同：** verified ai_access AND entitlement active AND user ai_enabled。EntitlementService 提供验证事实；Coordinator 是唯一同步既有 Native Gate 的 Dart 写入者。checking/invalid/temporarilyUnavailable/unknown 一律 fail-closed；关闭 AI 不删除 License Token、凭证、配置、模型、索引或历史。
- **未完成项：** 本节只是正式登记，不代表 Stage 2 运行时代码已开始或完成；五类 taskKey 的 Resolver、Gateway、HTTP transport 与全链路测试仍 NOT_STARTED。Local Embedding/Reranker 继续由 #626 独立只读审计。


### 152.1 Stage 2 收尾、审计文档与 Stage 8 UI 并行进展（2026-11-29）

- **基线：** 本节以 master `c272a074ec6da49f4c382437527978a55fd8e6ee` 为准。PR #642 已合并；本台账由 Integration 单写并重基到该 master。旧提交 `34bd91e0...` 的 CI 结果不适用于新 HEAD。
- **Stage 2 Batch 1：** PR [#641](https://github.com/just2512/nihaixia-app/pull/641) 已 squash merge。最终 PR HEAD `7cccfae497dfd6d1ac27e4e07af7644d2b10f591`，merge commit `979b928c4c1abf2b36d3d044aabc22e50d9d9926`。实现 `user_settings.ai_enabled`（缺失默认 true）和唯一 `AiRuntimeAccessCoordinator`；EntitlementService 提供授权事实，Coordinator 单一负责同步 Native Gate。无 schema migration、MainActivity、AiModelAccessGate 或 MethodChannel 合同改动。最终 PR 五项门禁 SUCCESS，合并后 Flutter、Android arm64/JVM、Fork License Push SUCCESS。
- **Stage 2 Batch 2：** PR [#643](https://github.com/just2512/nihaixia-app/pull/643) 已 squash merge。最终 PR HEAD `4d580e43a8cc146b93f026c10b687950f180447f`，merge commit `cf3308f86e8b4d560efd0697c6f6a06e77297871`。本批 10 个文件：`AiTaskModelResolver`、统一 `AiModelGateway`、受限 `AiHttpTransport`、29 个 changed tests、Stage2 task card 及 Fork License inventory 同步。无新增依赖、schema migration 或 Native Gate 合同变化。
- **Batch 2 精确 HEAD 五项门禁：** Branch validation `141291526453` SUCCESS（29 changed tests passed）；Flutter regression `141291526802` SUCCESS；Android arm64/JVM `141293646734` SUCCESS；PR required gate `141294588266` SUCCESS；Fork License run `46245445473` / job `141291432907` SUCCESS。五项均绑定最终 PR HEAD `4d580e43...`。
- **Batch 2 能力边界：** 五类 task selection 每次请求重解析；图片/音频继承时重读当前 text_reasoning 选择；Embedding/Reranking 未配置继续 deterministic，不继承聊天模型。Gateway 在解析、Vault 读取前后检查 AI 总开关、verified `ai_access`、entitlement 与 Native Gate。Transport 仅 HTTPS，拒绝 URL user-info/fragment、redirect、自动重试，有总超时和请求/响应字节上限。**未注册 Provider Adapter、未实现 SSE、未发起真实供应商请求**；不得宣称云端模型已端到端连通。
- **Remote Gateway 审计文档：** PR [#642](https://github.com/just2512/nihaixia-app/pull/642) 已 squash merge。最终 PR HEAD `6f14dfa1674278528b7ae9511df42fc0ba59150a`；merge commit `c272a074ec6da49f4c382437527978a55fd8e6ee`。五项精确 HEAD 门禁：Branch validation、Flutter regression、Android arm64/JVM、PR required gate、Fork License 全 SUCCESS。审计新增 §7.5 记录 Batch2 实现/门禁及 master Push 证据，明确 CALL-SITE UNVERIFIED、`ContextResolutionGateway` != Model Gateway、Stage3 Provider/SSE 未实现、Find N2 UNKNOWN。
- **master Push（Batch 2 merge commit `cf3308f8`）：** Flutter regression job `141300449285` SUCCESS；Android arm64/JVM job `141302503947` SUCCESS；Fork License run `46248317073` SUCCESS。Branch validation job `141300450778` 和 PR required gate job `141303639646` 在 Push event 中 SKIPPED，不计 PASS。
- **master Push（审计文档 merge commit `c272a074`）：** Fork License run `46250819228` SUCCESS；Flutter run `46250819254` 当前 `in_progress`，job `141308418104`；该 run 的 Branch validation job `141308419220` SKIPPED。此 SHA 尚未观察到 Android arm64/JVM Push job，记 `NOT OBSERVED`，不推断通过。Push CI 后续终态需单独复核。
- **Core-3 附件/答案保护：** PR [#637](https://github.com/just2512/nihaixia-app/pull/637) 当前 HEAD `591705a520b1d484c8dd57441ab1e2f9191232d9`，相对 master `cf3308f8` ahead 1。精确 HEAD 五项 CI 均 SUCCESS：Branch validation `141303909744`、Flutter regression `141303909953`、Android arm64/JVM `141306008022`、PR required gate `141307337335`、Fork License run `46249366941`。**但新增的两个测试通过读取源码断言字符串/顺序，属于 source-contract regression，不是服务或 Widget 行为测试。** 已在 PR 留言（comment `7254157886`）要求补充 Native finalize + SQLite retry 返回答案、以及协议拒绝后照片/录音仍可在下一次发送使用的有界行为测试。该覆盖缺口关闭前，PR 保持 open，不标记代码验收完成，也不合并。
- **Stage 8 模型设置 UI Batch 1：** PR [#645](https://github.com/just2512/nihaixia-app/pull/645) Draft；当前 HEAD `ff109eedf49219debb452cd992ffd2dd98e0414f`，基线 master `cf3308f86e8b4d560efd0697c6f6a06e77297871`，相对该基线独立提交。8 个文件（3 新增、5 修改）：新增模型设置 Screen、测试、task card；更新 Settings 入口、现有 Repository 的安全 `clearTaskSelection`、DEP5/License inventory。复用现有 DTO、SQLite Repository 和 Credential Vault；无 schema migration、新依赖、探测请求、自动路由或 SSE。Provider API Key 只进 Vault；Model 参数手工配置；图片/音频可继承文本；Embedding/Reranking 不继承并保留 deterministic；本地资产只读，导入 UI 等待 Stage5 evidence。
- **Stage 8 当前验证：** HEAD `ff109eed...` 的 Fork License Push run `46250041474` SUCCESS；Branch validation job `141305994725` 的 Static analysis SUCCESS，`Run changed tests and enforce test pairing` 仍 `in_progress`。PR 仍 Draft，所以 Flutter regression、Android arm64/JVM、PR required gate 尚未启动/通过；旧 HEAD `9cf89711...` 的 PR CI 失败由 DEP5 段落解析和错误 DropdownButtonFormField 测试访问导致，已修正并由新 HEAD 重跑。不得使用旧 HEAD 结果。
- **Local Embedding/Reranker：** PR [#626](https://github.com/just2512/nihaixia-app/pull/626) 为只读审计任务登记与报告：当前项目未接入 EmbeddingEngine、缺少 Embedding 模型文件/项目调用代码/向量索引 Adapter；依赖 AAR 中存在 Embedding API 不等于项目已可用。Reranker API/运行库仍 MISSING。Tokenizer、模型文件与设备性能测量未完成；Find N2 真实运行参数与峰值资源继续 UNKNOWN / LOCAL ONLY。E4B 不能充当 Embedding/Reranker。
- **Integration 单写责任：** 本节由 Integration 单写。Runtime 源码与测试由对应 Workstream 维护；架构规范由 Architecture 单写；AI 能力审计规范由 Audit 单写；Find N2 设备交接文档由 Local 单写。
- **Stage 3 放行条件：** 按完整模型开发方案 §14，Stage 3 Text Provider Adapter/SSE/ReasoningRequest-Response 必须绑定一个明确的真实供应商与协议合同，并包含实际供应商端到端调用和错误合同测试。目前没有用户或仓库证据指定具体 Provider/协议，不臆造 endpoint/vendor，不提前编码 Adapter，不自动切换。
- **设备边界：** 云端 CI、Mock 和配置 UI 不能代替 Find N2 真机验收。Keystore/备份恢复、E4B 完整运行、Embedding/Reranker、相机/录音、折叠屏、Activity/process restart 与旧 APK 覆盖升级状态仍按各自证据标记 MISSING / UNKNOWN / LOCAL ONLY；云端代码、自动化、文档与 CI 收尾后统一交付设备验收。
## 153. Yunqi oracle 外部对拍夹具接收任务登记（Task ID: YUNQI-ORACLE-FIXTURE-20261128）

- **现状：** master Push 56baace 的 Flutter full regression 尚在执行；此前 exact master Push 0fd7c29 的记录为 2,280 passed / 15 skipped。15 项依赖外部 D:\tools\yunqi_ref.json，明确 MISSING/SKIPPED，不计 PASS。
- **任务卡：** docs/tasks/YUNQI-ORACLE-FIXTURE-INTAKE-20261128.md。目标接收路径 test/fixtures/yunqi_ref.json；测试现有 YUNQI_REF_PATH 环境变量已支持替代历史本机路径。
- **公开限制：** 仓库为公开仓库。Local 必须提供原始文件、来源/版本、schema、SHA-256 和可公开再分发权确认。未获得原文件与确认前不上传、不合成、不推测，不改变 15 项 skip 行为。
- **CI 接入：** 收到并通过 provenance/schema 检查后，Integration 才在 Flutter workflow 设置 YUNQI_REF_PATH 指向 test/fixtures/yunqi_ref.json，并在 Local/CI 上让原有对拍断言真实执行。若对拍失败，保留失败并追查真实算法/数据差异，不删测试、不降低门槛。
- **当前状态：** fixture bytes = MISSING；公开再分发权 = AWAITING OWNER CONFIRMATION；15 项 oracle 对拍不变更为 PASS。

## 154. 2026-11-29 模型改造与 Native 并行 PR 复核（基线 master@08141fd）

> 本节由 Integration 单写。只记录远端可复核状态；PR 评论是协调记录，不代表代码已修复。当前没有代码 PR 在本轮被合并。

### 154.1 当前主线基线与 Push CI

- **master HEAD：** `08141fd9882a7047e42a96e442646f99f095330e`（2026-11-29）。
- **master Push：** Flutter regression run `46252006895` / job `141312112133` SUCCESS；Android arm64/JVM job `141314019495` SUCCESS；Fork License run `46252006896` SUCCESS。
- **Push 条件跳过：** Branch validation job `141312113475` 与 PR required gate job `141315262194` 为 SKIPPED，均不计 PASS。此 SHA 的主线 Flutter、Android、Fork License 三项有证据；Push 事件不要求把 PR-only gate 冒充为已运行。
- **方案依据：** 后续工作继续按 `docs/ai-local-cloud-model-development-plan.md` §14/§15、`docs/ai-parallel-execution-protocol.md` 和本台账单写/文件所有权执行。不得从旧 base 分支整支合并到 master。

### 154.2 Stage 3 与 Stage 8 状态

- **Stage 0 Remote audit：已完成文档审计。** PR #628 的 Provider/Gateway 审计报告及其更新 PR #642 已合入；当前审计明确尚无 Provider Adapter/SSE/真实供应商调用。已有 `http`、Credential Vault、Stage 2 Gateway/Transport 不代表存在可调用云端模型。
- **Stage 1 配置与 Vault：已合入。** Provider/Model/TaskSelection、schema v9、Credential Vault 已在 master。
- **Stage 2 Coordinator/Gateway：已合入。** `user_settings.ai_enabled`、唯一 `AiRuntimeAccessCoordinator`、`AiTaskModelResolver`、`AiModelGateway`、受限 HTTPS transport 已合入；未实现 Provider Adapter、SSE 或真实供应商请求。
- **Stage 3 Cloud Text：PRODUCT INPUT RESOLVED / Batch 1 IN PROGRESS。** 2026-11-29 用户明确选择 TokenRouter、OpenAI Chat Completions、模型 deepseek/deepseek-v4.1-flash-1017-free；独立任务卡 docs/tasks/AI-CLOUD-TEXT-REASONING-TOKENROUTER-20261129.md 与 Remote 分支 work/ai-cloud-tokenrouter-chat-20261129 已建立，PR #648 开发中。Base URL 固定为 https://api.tokenrouter.com/v1，路由为 POST /chat/completions。不再等待供应商决策，但真实账户可用性、计费/限额、context window、tokenizer 与 SSE 端到端兼容性仍 UNKNOWN。
- **Stage 8 UI Batch 1：PR #645，IN_PROGRESS / Draft。** 基线 master `08141fd`；当前 HEAD `8419f9047df90a1103fa64f6760c0f8c8d1eee5e`；8 个文件，复用现有 DTO/Repository/Vault，没有新增依赖、schema migration、探测请求或网络调用。Provider API Key 保存在 Vault；模型 ID/协议由用户手工填写；本地资产只读；五类 TaskSelection 保留 Embedding/Reranker 独立选择及 deterministic 模式。
- **#645 已修复项：** 编辑已绑定停用 Provider 的 Model 时保留当前 Provider 的禁用选项并要求改绑；Widget 回归覆盖停用 Provider 后编辑并重新绑定。
- **#645 当前阻塞：** TaskSelection dropdown 仍把停用 Model 或 Provider 已停用的 Model 作为可选项，Repository/Resolver 会 fail-closed 拒绝。已在 PR 留言 `7255026337` 要求禁用无效候选、保留当前失效值供用户修复，并覆盖停用模型/停用 Provider/改选或清除的 Widget 行为。不得放宽 Repository 或 Resolver。
- **#645 当前精确 HEAD CI：** Fork License run `46255240468` SUCCESS；Flutter run `46255240412` 中 Branch validation job `141322287181` 与 Flutter regression job `141322286951` 当时均 IN_PROGRESS。PR 保持 Draft，因此 Android arm64/JVM 与 PR required gate 尚未取得新 HEAD 结果；不得合并。

### 154.3 Core-3 / Native 历史 PR 协调

- **PR #637（Core-3 附件与已确认答案保护）：** 当前 HEAD `e825a0b9bff13be89c78a3e76030b43f1be1a13d`，base 仍为 `cf3308f`，相对当前 master 落后。增加了两项实际 Widget 行为测试：Native finalize 后 SQLite terminal write 重试成功仍返回原答案且不重放 inference；协议 requestId 不匹配时保留照片、用户文字和同一附件路径供下次发送。精确 HEAD Fork License run `46255653616` SUCCESS；Flutter run `46255653740` 的 Branch validation job `141323546317` 与 Flutter regression job `141323546150` 当时均 IN_PROGRESS。Owner 已说明待行为测试通过后重基到 `08141fd` 并重跑完整五项门禁。旧 base/旧 SHA 结果不可继承。
- **PR #630（FIX-B5 oversized history）：** 当前 HEAD `6db87f3da4d83bef656b249593f296e7f7740e56`，base `79324c44`，相对 master 落后 9 commits；已有 CI 只绑定旧 HEAD，不授权合并。其修改与 #640 重叠的 `LocalAiConversationHistoryPolicy.kt` 和对应 Kotlin 测试，安排为共享文件组的第一批。已评论 `7255016949` 要求从最新 master 重建并重新取得五项门禁。
- **#630 新发现的行为风险：** master 允许 `maxValidatedAnswerCharacters=12_000`，而 Native transcript 总预算 `maxRetainedCharacters=10_000`，且按 userText + modelText 计算。#630 当前补丁在 append 前抛错；`finalizeReasoningTurn` 的 append 位于 recreate try/catch 之外，普通生成路径 append 抛错则会恢复旧历史并报告“本轮未保存”。这会将原本允许的有效长答案变成请求失败。已在评论 `7255050181` 要求真实调用路径测试，并明确兼容策略：协调单轮可接受预算，或保留成功/省略元数据、旧历史不变且仍交付有效答案。仅测试抛异常不能验收。
- **PR #640（FIX-NATIVE-5-6 pending terminal ledger）：** 当前 HEAD `a718df7184184421e4d6de97189a6870371f68cf`，base `00f37ed1`，相对 master 落后 4 commits；与 #630 共享上述两个 Native 文件。#640 当前测试仍含旧版“超预算最新轮次被省略”的断言。已评论 `7255017380` 要求先集成 #630，再从新 master 重放 #640，保留 fail-closed/正确省略语义及 Native pending terminal 修复。现有 #640 CI 只代表旧 HEAD，重基后五项必须重跑。
- **集成顺序：** #637 使用独立 Flutter 文件，可在行为测试成功后独立重基、验收；#630 先处理预算语义及重基；#640 消费 #630 集成结果后再重基。任何 PR 在最终 HEAD 五项门禁未全部 SUCCESS 前不合并。

### 154.4 Local 与设备边界

- **PR #626 Local Embedding/Reranker：** 仍是只读审计/任务登记。当前项目无 Embedding 调用代码、模型文件和 Vector Index Adapter；依赖包内 API 不等于项目集成；Reranker runtime/API 缺失。Tokenizer、模型格式与真实设备资源/时延仍未证明。
- **Find N2：** Local Embedding、Local Reranker、E4B 全量行为、折叠屏、Activity/process restart、相机/录音、Keystore/备份恢复和 APK 覆盖升级等继续按各自证据保持 MISSING / UNKNOWN / LOCAL ONLY。CI、模拟器、桌面或云端 Mock 均不得替代真机 TRACE。
- **统一交付策略：** 先完成云端代码、自动化测试、文档与适用 CI；设备项不阻断云端收尾，但在实际设备 TRACE 到达前不能标 PASS。所有设备验收最终由 Local 通过唯一 handoff 文档统一接收。

### 154.5 历史执行顺序（状态已由 §155–§158 更新）

- 本节保留 2026-11-29 较早时点的执行记录。原先针对 #645/#648 的 Draft、CI 运行中和旧 master 基线状态已过期。
- 当前权威状态以本台账 §155（Stage 3）、§156（Stage 2 Cloud/Native Gate correction）、§157（Stage 8 UI）及 §158（并行 Native/Local PR）为准。
- 后续任务必须先读取最新 `master` SHA、PR HEAD 和 Actions 精确终态；不从旧基线直接合并，不继承旧 HEAD CI，不将 SKIPPED / UNKNOWN 记为 PASS。
- 所有设备验收继续由 Local 在唯一 Find N2 handoff 中提交真实 TRACE；云端完成不自动改变设备状态。

## 155. 2026-11-29 Stage 3 产品输入确认与 TokenRouter Batch 1 进度

### 155.1 已确认产品输入

- 供应商：TokenRouter（固定域名 api.tokenrouter.com）。
- 协议：OpenAI-compatible Chat Completions（不混用 Responses API）。
- Base URL：https://api.tokenrouter.com/v1。
- Route：POST /chat/completions。
- Model ID：deepseek/deepseek-v4.1-flash-1017-fr## 155. 2026-11-29 Stage 3 Cloud Text / OpenAI Chat Completions SSE

### 155.1 用户供应商选择原则（产品级）

- TokenRouter 是用户提供的**测试供应商样例**，仅用于验证 OpenAI-compatible Chat Completions + SSE 路径；它不是产品默认、首选、绑定或未来必须使用的供应商。
- 产品供应商和模型由用户决定：用户可配置多条 Provider 连接、各自 Base URL、协议适配器标识、Vault credentialRef 和模型 ID，并按 taskKind 选择 ModelConfig。新建模型必须显式选择 Provider，不得自动取第一条启用项。
- `providerId` 仅标识用户保存的连接；`protocolAdapterId` / `apiProtocolId` 标识协议实现及版本，不能混为一谈。
- 多个 Provider 符合同一受支持协议时可共用协议级 Adapter，由 Adapter 使用该用户 ProviderConfig 的 Base URL 和 ModelConfig 的 modelIdentifier。不同协议必须有匹配 Adapter；一个 OpenAI-compatible Adapter 不等于任何厂商 API 通用。
- 禁止默认供应商、隐藏推荐、自动模型发现/能力探针、自动选择、自动切换、自动重试和本地/云端 fallback。用户显式选择失败时返回该配置对应的错误或 UNKNOWN。

### 155.2 Batch 1 已合并：TokenRouter fixture adapter / SSE contract

- PR [#648](https://github.com/just2512/nihaixia-app/pull/648) 已 squash merge。分支 `work/ai-cloud-tokenrouter-chat-20261129`，最终 PR HEAD `4b1ed8f521c7a9ad3aa0412a8f653caf6afee6d3`，基线 `master@08141fd9882a7047e42a96e442646f99f095330e`，合并提交 `6b48ec73ca9310c500cc497dcc8d8616fb26f348`。
- 实现范围：有界 streaming POST、SSE framing/parser、typed Cloud text message 和 TokenRouter fixture 专用 adapter；覆盖 chunk/UTF-8 分裂、CR/LF/CRLF、response cap、deadline/cancel、完整/截断/空/中断流、HTTP errors、无重试与凭证脱敏。
- 当前 `AiTokenRouterChatAdapter` 仍硬编码 fixture host/model，仅可用于本轮兼容性验证；不得注册成唯一/默认产品 Provider，也不能据此宣称多供应商调用链已接通。
- 最终 PR HEAD 五项门禁全部 SUCCESS：Branch validation job `141338015106`、Flutter regression job `141338015373`、Android arm64/JVM job `141339992325`、PR required gate job `141341221089`、Fork License run `46260166867`。
- 合并后 master Push 已复核成功：Flutter regression run `46262348484` / job `141344647542` SUCCESS；Android arm64/JVM job `141346782288` SUCCESS；Fork License run `46262348500` / job `141344647565` SUCCESS。Push 事件中的 PR-only Branch validation / required gate 若 SKIPPED，不计为成功门禁，也不影响上述已成功的 Push 项。
- 本批没有装配 App 的 Gateway、没有把 Cloud text 请求接入助手 UI、没有真实账户请求。API Key 未由用户录入 App Credential Vault；账户权限、账单/额度、准确 context window/tokenizer 与 TokenRouter 真实 SSE 兼容性仍 UNKNOWN。

### 155.3 Batch 2 准入与验收范围

- Batch 2B（App Gateway / Assistant 请求链装配）必须等 PR #650 的 Stage 2 Cloud/Native Gate 修正与 PR #651 的 provider-neutral Chat Completions Adapter 均通过最终 HEAD 五项门禁并合并、各自合并后 master Push CI 复核完成后，才从当时最新 master 新建独立分支；不能只等 #650。
- Batch 2 必须装配且只装配一套现有 Repository、Credential Vault、Task Resolver、Adapter Registry、AiModelGateway 与 scoped runtime access；不得另建第二 Coordinator / Repository / Vault / Gateway / turn ledger。
- 接入协议级 `openai-chat-completions-v1` Adapter：Adapter ID 按协议实现定义，不以 TokenRouter/providerId 固定；Endpoint 来自所选 ProviderConfig HTTPS Base URL，model 来自所选 ModelConfig modelIdentifier。最少两个不同 providerId、host/Base URL、model ID 的 fixture 使用同一 Chat Completions Adapter 成功与失败测试。
- 实际 Cloud request 必须从用户已保存的 text_reasoning TaskSelection 每次解析；携带原始用户文本、当前 mode、经验证的 SessionState snapshot、有界 App knowledge/evidence 和现有结构化 response schema。Cloud 必须使用 Cloud-specific prompt assembly，不能伪称拥有 Native-only `session_state_context` channel。
- 返回值必须经过现有 ReasoningResponseCodec / evidence-source validator；模型生成 source IDs 不可信。Cloud 不能调用 Native `finalizeReasoningTurn` / `rejectReasoningTurn`。复用现有 pending/terminal/idempotent 与 UNKNOWN/no replay 持久化语义。
- 测试必须覆盖用户显式 Provider/Model 切换、未注册协议 fail-closed、凭证缺失/Vault failure、开关/entitlement 撤销竞态、structured output reject、stream timeout/interruption UNKNOWN、重复点击不重放、persistence failure 和 no fallback。不能以 Mock 通过替代真实账户 API E2E。

### 155.4 当前状态

- Stage 3 Batch 1：MERGED / PR five gates PASS / merge Push Flutter + Android + Fork License PASS。
- Stage 3 Batch 2B：BLOCKED；必须同时等待 PR #650 Cloud/Native Gate 修正和 PR #651 provider-neutral Adapter 合并，并复核各自 post-merge master Push CI；当前未开始 App Gateway assembly / user-selected Cloud request path。
- Real provider E2E：UNKNOWN / BLOCKED；用户须自行在 App Credential Vault 内录入某一真实测试 Provider 的 API Key；不要要求 API Key 进入聊天、源码、PR 或 TRACE。
- Token budget：准确 tokenizer/context window 未获得可追溯值前保持 UNKNOWN；不能按字符数冒充 token。

## 156. 2026-11-29 Cloud 授权与 Native Gate 解耦修正（Stage 2 correction）

- 问题基线：master `6b48ec73ca9310c500cc497dcc8d8616fb26f348` 的 `AiRuntimeAccessSnapshot.canUseAi` / Gateway 仍把 `nativeEnabled == true` 作为所有模型请求的前置条件。这会因 Native LiteRT Gate ack failure/UNKNOWN 错误拦截已获得共同 AI entitlement 的 Cloud HTTP 请求。
- 依据：模型方案 §6、§14、§15；五层架构 §10.2；AI 能力审计 §18.2。共同授权是 AI 总开关 enabled + entitlement active + signed `ai_access=true` 且本轮 entitlement refresh 未失败。Native Gate 仅是 Local/Native runtime 的额外条件。
- 当前任务卡：`docs/tasks/AI-CLOUD-GATE-NATIVE-INDEPENDENCE-20261129.md`。
- 旧分支 `fix/ai-cloud-gate-native-independence-20261129` 基于 `08141fd` 已废弃，不直接提 PR。已从 Stage 3 合并后的最新 master 重建独立分支：`fix/ai-cloud-gate-native-independence-master-6b48-20261129`，基线 `6b48ec73ca9310c500cc497dcc8d8616fb26f348`，当前 HEAD `3fa86a08aa8b995d241d211dbdc04ab41e17ab9a`，相对该基线 ahead 19 / behind 0。
- 改动严格限于 Coordinator、Gateway、对应两个测试文件和任务卡（5 paths）：新增 `canUseCloudAi`；Gateway 每次先检查共同授权，再解析当前用户模型配置；Cloud 不依赖 Native ack；Local 仍要求 `nativeEnabled == true`；Vault 读取前后按实际选中 runtime 复核。未改 Token、DB schema、Credential Vault、Native bridge、Settings UI。
- 错误优先级：entitlement refresh failure 与 Native Gate close ack failure 同时发生时，`ENTITLEMENT_REFRESH_FAILED` 必须保留并拒绝 Cloud，不能让 `NATIVE_GATE_SYNC_FAILED` 覆盖后错误放行。
- 新增请求级回归：暂不可用 entitlement、active entitlement 但 `ai_access=false` 均拒绝 Cloud；refresh failure + Native release ack failure 时 Gateway 返回 `AI_ENTITLEMENT_UNKNOWN`、adapter calls = 0、Vault secret read = 0；另保留 Native Gate 失败时 Cloud 允许 dispatch、Local fail-closed，以及 Vault 等待期间权限被撤销不得 dispatch。
- **刷新竞态修复（当前 HEAD 已包含）：** 显式 `retrySynchronization()` 开始时同步发布 `ENTITLEMENT_REFRESH_IN_PROGRESS`，立即撤销 Cloud 可用快照；Gateway 不依赖 `synchronize()` 等待 App-resume lifecycle Future。App resume 与手动 retry 重叠时共享同一个 in-flight Future；Future 在发布 snapshot 前登记，避免同步监听器重入启动第二次刷新。Coordinator 与 Gateway 测试覆盖重复触发/同步重入、刷新期间 `AI_ENTITLEMENT_UNKNOWN`、adapter calls = 0、Vault reads = 0，以及核验成功后恢复 dispatch。
- 当前状态：PR #650 OPEN / DRAFT，HEAD `3fa86a08aa8b995d241d211dbdc04ab41e17ab9a`，base `master@6b48ec73ca9310c500cc497dcc8d8616fb26f348`。精确 HEAD 的 Branch validation job `141360789101`、Flutter regression job `141360789332`、Android arm64/JVM job `141362589667`、PR required gate job `141363663607` 均 SUCCESS；Fork License run `46267526779` / job `141360758082` FAIL，唯一缺失路径为 `docs/tasks/AI-CLOUD-GATE-NATIVE-INDEPENDENCE-20261129.md`。这是 Integration-owned inventory/DEP5 尚未登记，不是代码门禁失败；待 #649 的共享 metadata 合入后，从最新 master 重建/重放并登记路径，再对新 HEAD 重跑五项门禁。当前不得 Ready / merge。
- Stage 3 Batch 2 不得在本修正合并前开始 Gateway/main.dart 接线，也不得另外改 Coordinator/Gateway 门禁语义。

## 157. 2026-11-29 Stage 8 用户自选 Provider / Model 设置 UI（Batch 1）

- 旧 PR [#645](https://github.com/just2512/nihaixia-app/pull/645) 基于旧 master `08141fd`，未合并，已关闭；其源码与测试由新分支保留，不继承旧基线 CI。
- 新 Draft PR [#649](https://github.com/just2512/nihaixia-app/pull/649)，分支 `work/stage8-ai-model-settings-ui-master-6b48-20261129`，基线 `master@6b48ec73ca9310c500cc497dcc8d8616fb26f348`，当前 HEAD `7126f134888ac03bd67851ba010bd04967ce72b3`，12 commits / 8 changed paths。
- 本批消费现有 DTO、Repository、Vault 和 TaskSelection；Settings 只有一个 AI 模型与供应商入口；Provider/Model 由用户手工配置和选择。新模型必须显式选择 Provider，缺失 Provider/disabled Model/disabled Provider/invalid Local Asset 不可作为新候选；已有失效 TaskSelection 保留为禁用项，供用户改选或清除；图片/音频仅在文本 Model/Provider 有效时提供新继承。Repository/Resolver fail-closed 不放松。
- 不发网络请求、不拉模型列表、不做 Provider probe、不自动推荐/默认 Provider、不按连接顺序隐式选择、不自动 fallback。未注册协议 Adapter 不能显示为在线或可调用；实际调用由 Gateway fail-closed。
- 新模型的上下文/输入/输出 Token 限制、Embedding 维度与批量、Reranker 候选与 token 限制不得预填猜测值；现在新建表单留空、必须按该 Model 官方规格或可追溯资料显式输入；Embedding normalization 也要求显式选择。已保存 Model 编辑时原值保留，unknown tokenizer/revision 继续 null/UNKNOWN。Widget regression 覆盖 generation/embedding/reranker 的无默认值、空值拒绝保存及明确规格值持久化。
- 精确 HEAD 许可证登记含三份 Integration-owned metadata 文件与三个新路径：`docs/tasks/AI-MODEL-SETTINGS-UI-20261129.md`、`lib/screens/ai_model_settings_screen.dart`、`test/ai_model_settings_screen_test.dart`。当前 counts：1055 changed（890 added / 165 modified / 15 deleted），FORK_COMMERCIAL 532、APACHE_2_0_AND_FORK_COMMERCIAL 159、KNOWLEDGE_BASE_EXCLUDED 363、THIRD_PARTY_EXCLUDED 1。三条新路径均为 `OWNERSHIP_EVIDENCE_REQUIRED`；CI分类通过不代表权属证据已完成。
- 精确 HEAD `7126f134888ac03bd67851ba010bd04967ce72b3` 的 Fork License run `46268136531` / job `141362663528` SUCCESS；Branch validation job `141362761146` CANCELLED，日志显示两个 changed Widget tests 各触发 10 分钟 TimeoutException；Flutter regression run `46268136607` / job `141362760926` 最终 CANCELLED；PR required gate job `141372549844` FAILURE（前置验证未全部成功），Android arm64/JVM job `141372551733` SKIPPED。#649 仍 Draft，当前 HEAD 不满足五项门禁。已在 PR 评论 `7257062591` 要求定位底层等待/数据库操作并保留测试，不提高超时、不删测试。
- 在 PR #649 最终 HEAD 五项门禁全部 SUCCESS、合并并复核合并后 Push CI 前，不得标记 Stage 8 完成。

## 158. 2026-11-29 并行 Native / Local 队列与设备边界

### 158.1 Core-3 PR #637 — replacement branch is awaiting license integration

- 原 PR [#637](https://github.com/just2512/nihaixia-app/pull/637) 已关闭（未合并）。其旧 HEAD `784f83b3bdb2776ab414109ff819efc0dd32d1f1` 的五门禁曾全部 SUCCESS，但附件重发测试只是生产源码字符串扫描，且 PR base `cf3308f86e8b4d560efd0697c6f6a06e77297871` 落后主线；旧 CI 不适用于后续任何新 HEAD。
- 已从 Stage 3 合并后的 master `6b48ec73ca9310c500cc497dcc8d8616fb26f348` 重建替代分支 `fix/CORE3-2-3-attachment-behavior-master-6b48-20261129`，当前 HEAD `327f1cc2d31fcff37ba98cc68c30fd5d96615fff`，比较为 ahead 6 / behind 0，仅 3 paths：`lib/screens/local_ai_interview_screen.dart`、`test/local_ai_interview_screen_test.dart`、`docs/tasks/CORE3-2-3-ATTACHMENT-BEHAVIOR-20261129.md`。
- 生产修复保持窄范围：Native finalize 已确认后若首次 SQLite FINALIZED terminal write 失败，只重试 idempotent terminal persistence；重试 recorded/alreadyRecorded 时返回原 validated answer，不重放 inference/Native finalize。附件清理及 composer chip 清空只在 `protocolValidated == true` 时发生；协议拒绝、error/UNKNOWN 不消费附件。
- 已移植两条真实 Widget 行为回归：①首次 FINALIZED SQLite write 注入失败后重试成功，断言写入尝试数=2、Native inference/finalize各一次、原答案展示且 terminal row与assistant row持久化；②真实 temp directory/recording file + recorder/file inspector + 生产 composer/send flow，首轮返回 requestId mismatch，断言输入文字、附件 chip、磁盘文件保留；第二次用户发送捕获相同真实附件路径再次进入 service，合法响应成功后才清理 chip/file。原有两条 source-string scan 未移植。
- 当前状态：源码/测试已更新，但未登记 Fork License inventory/DEP5，未开 PR、无CI证据。按 Integration 单写者顺序，等 #649 元数据与代码合并后从最新 master 重建/重放，登记 task card + 两个源码/测试路径，再创建 Draft PR并对精确HEAD跑五门禁。不得把替代分支标成PASS。

### 158.2 Native history PR #630 / #640

- 旧 PR #630（head `6db87f3da4d83bef656b249593f296e7f7740e56`、base `79324c44d638826d6e97cfb0951fc0cef35ec0f9`）已关闭（comment `7256337016`）。审查确认：Native Response contract 允许最大 12,000 字符，Native recovery transcript 独立预算 10,000 UTF-16 code units；主线 append 策略对单轮超预算执行 whole-turn eviction、保留 omitted metadata 与 successfulTurnCount，故不会把已验证有效答复变成 finalize error。旧 PR 在 append 前新增 require，会反而将有效答案转为 finalize failure，不能合入。
- 新替代分支 `fix/B5-native-history-omission-semantics-master-6b48-20261129`，基线 `master@6b48ec73ca9310c500cc497dcc8d8616fb26f348`，当前 HEAD `a3c3eae64e2954737d4e10d1b2cbce0116654892`，ahead 3 / behind 0，3 paths：仅更正 Native omission system instruction、增加一条 10k/12k 边界 JVM test、增加 task card。保持 whole-turn eviction 和 successfulTurnCount，不修改 MainActivity/MethodChannel/DB/LiteRT。测试验证有效但超预算的最新轮次整轮省略、计数仍成功、提示明确可能包括最新刚完成轮次，避免误称只省略“较早轮次”。该分支尚未登记 Fork License inventory/DEP5、尚无 PR/CI；待 #649 共享许可证清单进入主线后由 Integration 为 task card + 两个代码路径登记，再开 Draft PR 对精确 HEAD 跑五门禁。
- PR #640 当前 HEAD `a718df7184184421e4d6de97189a6870371f68cf`，base `00f37ed146c9e744ad315b4a965685aab2163a8e`，现已转 Draft（未关闭、未合并）以冻结旧基线合并入口；与 Native history policy/test 重叠，其旧 CI 仅代表旧 HEAD。须等上述新历史语义替代 PR 合并后，从最新主线重放并消费 omission wording/行为测试，不可恢复 #630 的 fail-closed 断言。
- 集成顺序：新 B5 omission-semantics PR 先跑五门禁、合并及 master Push CI；随后 #640 从集成后的新 master 重放，独立跑五门禁。

### 158.3 Local Embedding/Reranker 与 Find N2

- PR [#626](https://github.com/just2512/nihaixia-app/pull/626) 仍为只读审计/登记任务。项目中 Embedding 调用、模型文件、向量索引 adapter 仍缺失；依赖 AAR 内 API 不证明应用已经集成。Reranker runtime/API、真实 Tokenizer/model file、向量参数与 Find N2 的内存/时延仍 MISSING / UNKNOWN。
- Find N2 E4B、Local Embedding、Local Reranker、折叠屏、Activity/process restart、相机/录音、Keystore/备份恢复和旧 APK 覆盖升级均须按唯一 Local handoff 提交真实 TRACE。云端代码/CI/Mock/桌面编译不替代设备 PASS。
- 收尾原则：先完成云端代码、自动化测试、文档和适用 CI；设备不阻断云端，但未执行的设备项继续 UNKNOWN / LOCAL ONLY，不得提升为 PASS。

## 159. 2026-11-29 当前远端复核快照（master@6b48ec7）

- **主线基线：** 当前 `master` = `6b48ec73ca9310c500cc497dcc8d8616fb26f348`。Stage 3 Batch 1 PR #648 已合并；master Push 的 Flutter regression、Android arm64/JVM、Fork License 三项按 §155.2 的精确 run/job 证据 SUCCESS。Push 事件中的 PR-only 检查若 SKIPPED，不计 PASS，也不作为失败。
- **PR #650 — Stage 2 Cloud/Native Gate 修正：** OPEN / DRAFT，HEAD `3fa86a08aa8b995d241d211dbdc04ab41e17ab9a`。Branch validation、Flutter regression、Android arm64/JVM、PR required gate 四项 SUCCESS；Fork License FAIL，日志仅缺 `docs/tasks/AI-CLOUD-GATE-NATIVE-INDEPENDENCE-20261129.md`。该路径由 Integration 单写 inventory/DEP5；因 #649 正持有共享 metadata 写入权，暂缓更改。四项代码门禁成功不等于五项门禁通过。
- **PR #651 — Stage 3 Batch 2A provider-neutral Chat Completions Adapter：** OPEN / DRAFT，HEAD `22510b0fdd27dadd3b97ab41e7f4ea015dd32c3d`。Branch validation job `141367342849`、Flutter regression job `141367343113`、Android arm64/JVM job `141369297094`、PR required gate job `141370618853` 均 SUCCESS；Fork License run `46269601661` / job `141367295195` FAIL，日志仅缺两个新路径：`lib/services/ai_openai_chat_completions_adapter.dart`、`test/ai_openai_chat_completions_adapter_test.dart`。TokenRouter 只是协议测试夹具；Adapter 尚未注册 Gateway，没有真实账户 E2E。
- **PR #649 — Stage 8 模型设置 UI Batch 1：** OPEN / DRAFT，HEAD `7126f134888ac03bd67851ba010bd04967ce72b3`。Fork License run `46268136531` SUCCESS；Branch validation job `141362761146` CANCELLED（两条 changed Widget tests 分别 10 分钟 TimeoutException）；Flutter regression run `46268136607` / job `141362760926` CANCELLED；PR required gate job `141372549844` FAILURE；Android arm64/JVM job `141372551733` SKIPPED。#649 当前不满足五项门禁，已发评论 `7257062591` 要求定位 hang，不允许跳过测试/提高超时；新 HEAD 修复前不得合并。
- **Integration 单写顺序：** #649 正持有 `docs/fork-license-file-inventory.json`、`docs/fork-license-file-inventory.md`、`.reuse/dep5` 的写入权。待 #649 先完成超时修复、五项门禁通过并合入后，Integration 才在最新 master 上登记 #650 的一个任务卡路径和 #651 的两个新代码/测试路径；禁止多个 PR 并发改写共享许可证清单。
- **下一阶段准入：** Stage 3 Batch 2B 必须同时消费合入的 #650 Cloud-only access gate 与 #651 provider-neutral Adapter，并复核两者 post-merge master Push CI 后，从最新 master 建立新分支。Stage 6 Cloud Embedding/Reranker 也受 Stage 2 修正约束，不绕过统一 Gateway/Coordinator。Local Stage 5 继续按 #626 审计的模型文件、Tokenizer、runtime 与 Find N2 实测缺口推进；没有设备 TRACE 前保持 MISSING / UNKNOWN / LOCAL ONLY。
- **外部调用与设备边界：** 真实供应商 E2E 尚未执行；API Key 只能由用户在 App Credential Vault 中录入，不进入聊天、源码、PR 或 TRACE。Find N2 的 E4B、Embedding/Reranker、折叠屏、进程重启、Keystore/备份恢复、相机/录音与旧 APK 覆盖升级继续以唯一 Local handoff 的真实证据为准；云端代码/CI/Mock 不替代设备 PASS。

## 160. 2026-11-29 Stage 8 诊断、Stage 3/2 集成门禁与 Stage 6 Cloud Embedding 登记（master@b89448d）

### 160.1 当前主线与 #652 合并后 Push CI

- **当前主线：** `master@b89448d8b1c2d0425e262a11ab7100db6b145eea`。该提交为 Integration 台账 PR #652 的 squash merge。
- **PR #652：** 单文件变更 `docs/ai-modernization-execution-ledger.md`，最终 HEAD `de3efe0f208dd2c7acebde1d57d6804771f650b0`，相对当时 master ahead 1 / behind 0；五项 PR 门禁全部 SUCCESS 后 squash merge，merge commit 即当前 master。
- **合并后 master Push：** Flutter regression run `46272575494` / job `141376544639` SUCCESS；Android arm64/JVM job `141378844962` SUCCESS；Fork License run `46272575476` SUCCESS。Push 事件中的 Branch validation 与 PR required gate 为条件 SKIPPED，不记作 PASS，也不影响上述 Push 验收项。
- **本节状态仅以当前 master SHA 和以下 PR 精确 HEAD 绑定；任何后续 HEAD 变化都必须重新读取 Actions 证据。**

### 160.2 PR #649 — Stage 8 UI / 两条 Widget 超时诊断

- **当前 PR：** OPEN / DRAFT，分支 `work/stage8-ai-model-settings-ui-master-6b48-20261129`，当前 HEAD `c5a50480a36d11d128d0daf0334257cb2614e837`，原基线 `master@6b48ec73ca9310c500cc497dcc8d8616fb26f348`；当前分支尚未重放到最新 master。
- **本次只修改测试文件：** `test/ai_model_settings_screen_test.dart`，提交 `c5a5048` 在两条超时用例与公共等待助手中增加临时 `AI_SETTINGS_DIAG` 阶段日志；未改生产代码、断言、测试 timeout 或移除任何测试。
- **精确 HEAD Fork License：** PR run `46273663359` SUCCESS；Push run `46273657337` SUCCESS。
- **旧诊断 HEAD `c5a50480a36d11d128d0daf0334257cb2614e837` 的终态：** PR run `46273663128` 的 Branch validation job `141379942152` 与 Flutter regression job `141379942029` 均最终 CANCELLED；PR required gate job `141390127602` FAILURE；Android arm64/JVM job `141390129284` SKIPPED；Fork License run `46273663359` SUCCESS。该 HEAD 不满足五项门禁。
- **诊断日志定位（仅定位等待点，不宣称生产根因）：** T1 已完成页面初始加载、Provider 保存/重载和 `repository.listProviders()`，最后停在显式 `vault.readCredential()`，10 分钟后超时；T2 的 Provider seed 已完成，停在 `repository.saveModelConfig()`，同样 10 分钟超时。此前 `DatabaseHelper.database` 并发首次 open 只是待证假设，不能把两个测试未经证明归为同一根因。
- **当前精确 HEAD：** `6849cdda2caf997df883c54c356a99e3621103d0`，仅修改 `test/ai_model_settings_screen_test.dart`，把上述两个显式外部 I/O await 移入 `tester.runAsync`；断言、10 分钟 timeout、生产源码和 license metadata 均未改变。PR Flutter workflow run `46326588432` 的 Branch validation job `141546687619` 与 Flutter regression job `141546687919` 正在运行；Fork License run `46326588495` / job `141546687727` SUCCESS。当前 Android 和 PR required gate 尚无 PASS，不得合并。
- **诊断清理：** `AI_SETTINGS_DIAG` 标记仍为临时取证代码；定位与修复完成后必须删除，再在清洁最终 HEAD 上重跑五项门禁。
- **诊断清理：** 阶段标记是临时取证代码；定位并修复后必须移除日志标记，再以清洁最终 HEAD 重跑全部五项门禁。当前 PR 保持 Draft，不合并。

### 160.3 PR #650 — Cloud/Native Gate correction

- **当前 PR：** OPEN / DRAFT，HEAD `3fa86a08aa8b995d241d211dbdc04ab41e17ab9a`，原基线为 `master@6b48ec7`，相对当前 master 需重放。
- **代码门禁：** Branch validation job `141360789101`、Flutter regression job `141360789332`、Android arm64/JVM job `141362589667`、PR required gate job `141363663607` 均 SUCCESS。
- **Fork License：** run `46267526779` / job `141360758082` FAIL，唯一缺失路径为 `docs/tasks/AI-CLOUD-GATE-NATIVE-INDEPENDENCE-20261129.md`；日志无 stale/status-changed/deleted 差异。这是 Integration-owned inventory/DEP5 尚未登记，并非代码门禁失败。
- **集成准入：** #649 完成并释放共享 license inventory/DEP5 写入权后，Integration 从届时最新 master 重建/重放 #650，登记任务卡路径，最终 HEAD 五项门禁全部成功且 master Push CI 复核后才可合并。

### 160.4 PR #651 — provider-neutral Chat Completions adapter / Batch 2B 准入

- **当前 PR：** OPEN / DRAFT，HEAD `bf1276e08c4b365061e1e1ea5ea3b3a838592012`，原基线为 `master@6b48ec7`，相对当前 master 需重放。
- **本批最新任务卡文字已修正：** Batch 2B 只能在 PR #650 Cloud/Native Gate correction 和 PR #651 provider-neutral Adapter 均合并、各自 post-merge master Push CI 复核后，从最新 master 建立新分支；不能只等待 #650。
- **代码门禁：** Branch validation job `141377366688`、Flutter regression job `141377366914`、Android arm64/JVM job `141379219177`、PR required gate job `141380256275` 均 SUCCESS。
- **Fork License：** run `46272834892` / job `141377366612` FAIL，唯一缺少两个新增路径：`lib/services/ai_openai_chat_completions_adapter.dart`、`test/ai_openai_chat_completions_adapter_test.dart`；无 stale/status-changed/deleted 差异。代码四项门禁成功不等于可合并。
- **实现边界：** Adapter 尚未由 `main.dart` 注册到 Gateway；无真实账户请求、无 App assistant request path。不得提前开始 Batch 2B。
- **供应商版本漂移：** Batch 1 历史 fixture 文档记录 `api.tokenrouter.com` 与旧版材料；TokenRouter 当前官方文档描述新网关 Base URL `https://api.tokenrouter.io/v1` 与 `tr_` API key，并声明旧 v1 key 不能用于当前网关。该差异已在 PR 评论 `7257458368` 记录。协议 Adapter 必须继续 provider-neutral，不自动更改用户保存的 Base URL 或凭证；任何真实 E2E 前必须由用户确认其账号/key 所属网关代际。参见 https://www.tokenrouter.io/docs/from-tokenrouter-v1、https://www.tokenrouter.io/docs/from-openai、https://www.tokenrouter.io/docs/authentication。

### 160.5 Stage 6 Cloud Embedding — 独立任务登记，不含运行时代码

- **任务登记分支：** `work/ai-cloud-embedding-protocol-adapter-master-b894-20261129`，基线为当前 `master@b89448d8b1c2d0425e262a11ab7100db6b145eea`，任务卡提交 `946e71654c0946071533320147f0f21367784596`。
- **唯一新增路径：** `docs/tasks/AI-CLOUD-EMBEDDING-20261128.md`。仅任务登记，无 Adapter 实现、无 VectorIndexStore/schema/AssistantKnowledgeContext/Native 文件修改，尚未开 PR。
- **Fork License：** Push run `46273098334` / job `141378215730` FAIL，唯一缺失路径就是上述任务卡；Push Flutter regression run `46273099530` SUCCESS。共享 inventory/DEP5 仍由 #649 持有，Integration 不并发修改。
- **协议候选：** OpenAI-compatible Embeddings，用户选择的 HTTPS Base URL + 模型 ID，输入按 index 对齐，返回数量、顺序、维度、有限数值和显式 normalization 全部校验。TokenRouter 只作为可选协议 fixture，不是产品默认；不硬编码 Provider 或 model。
- **阶段门禁：** #650 Stage 2 Cloud/Native Gate correction 合并并复核 post-merge master Push CI 前，不创建 Adapter 实现分支、不接 Gateway。Stage 6 不拥有索引层；不得改 VectorIndexStore/schema、chunking 或 AssistantKnowledgeContext。
- **Cloud Reranker：** 与 Embedding 是独立 taskKey/Adapter；当前没有选定可核验的用户 Provider/协议合同，不根据 Embeddings endpoint 推断 `/rerank`。保持 NOT_STARTED / UNKNOWN，不写虚构 endpoint。

### 160.6 Local / Find N2 状态保持

- **PR #626 Local audit：** 仍为只读审计/任务登记；依赖 AAR 内 Embedding API READY 不等于项目已接入。项目 Embedding 调用、独立模型文件、向量索引 Adapter 均 MISSING；本地 Reranker runtime/API MISSING。
- **Find N2 实测：** EmbeddingEngine 冷启动、单次/批量 embedding、峰值内存、CPU/温升、索引扫描和重建均未提供真实设备 TRACE，全部继续 MISSING / UNKNOWN / LOCAL ONLY。E4B 不作为 Embedding/Reranker 替代品。
- **交付原则：** 先完成云端代码、自动化测试、文档和 CI，再统一交付 Find N2。任何 CI、模拟器、Mock 或代码审计都不能将设备项提升为 PASS。

## 161. 2026-12-02 双执行主体纠偏与开放 PR 许可证阻塞清理

- **基线：** 本次实时核对 `master@8dcd6bbe9417ecd670e65f00891dd5b9357bb4ea`。该 SHA 是本次读取到的最新主线提交。
- **纠偏结论：** 仓库实际协作只有 Remote 与 Local。此前计划、任务卡和 PR 正文中将 Integration / Architecture 写成独立负责人，或要求等待其单写窗口，属于 Remote 将自身职责错误外包给不存在的第三方。自本节起统一按双执行主体执行：Remote 负责仓库代码、Gradle/构建、测试/CI、架构/计划/台账、Fork License inventory/DEP5、PR 与合并；Local 负责 Find N2 设备操作、设备 TRACE 和唯一设备交接记录。Architecture 设计与 Integration 集成是 Remote 的工作活动，不构成第三角色。
- **开放 PR 盘点：** 当前列出的 13 个开放 PR 为 #666、#665、#664、#663、#662、#661、#659、#658、#657、#651、#650、#640、#626。其中 12 个 PR 的正文、任务卡或相关历史评论含有 Integration/Architecture 作为独立执行角色或许可证清单写入者的假设；#640 未发现该类文字。涉及最直接许可证登记/等待的 PR 包括 #666、#665、#664、#663、#662、#661、#659、#658、#657、#651、#650。
- **重复路径：** #650 与 #658 当前变更路径相同（Cloud/Native Gate 任务卡、Coordinator、Gateway 及两项测试）；#651 与 #659 当前变更路径相同（Chat Adapter 任务卡、Adapter 与测试）。这些旧/新 PR 不能重复合并，也不能因两个 PR 同时存在而把同一路径重复登记。Remote 应保留与最新基线和当前阶段一致的候选 PR，核对独有提交与 CI 后再将旧副本标记 SUPERSEDED；不得自动关闭。
- **Fork License 精确性：** 当前 master inventory 为 1056 条，DEP5 对当前 master 有对应映射。按 13 个开放 PR 实际变更路径与 master 清单比较，发现 19 条路径尚未进入 master inventory / DEP5。它们分别随 PR 所有的源码/测试/任务卡尚未合并，因此不得提前批量登记到 master；校验器会将不在当前 PR diff 的预登记路径判为 stale。正确做法是在每个含有相应文件的 PR 分支中，由 Remote 将该 PR 当前实际新增/修改路径同步写入 DEP5 与 inventory，再对该分支精确 HEAD 运行五项门禁。
- **本次直接落地批次：** 建立替代分支 `fix/local-embed-instrumentation-and-ownership-20261202`，基于 #661 原始 HEAD `8a20fa5eb6032046d784ec0c839a6ddf47f3e44e`。Remote 在该分支负责 AndroidJUnitRunner 与 AndroidX test runner/JUnit 依赖接线，并将 #661 三条实际新增路径登记为 Fork Commercial 候选（`OWNERSHIP_EVIDENCE_REQUIRED`，不构成权属法律结论）。Local 仍负责 Find N2 真机 TRACE；模型文件已由 Local 独立核验 SHA-256 `2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb`、大小 `164626432`，但六项 instrumentation 设备实测仍未执行，维持 MISSING / UNKNOWN。
- **此前错误等待的撤销：** #661 不再等待 Integration 指派 Gradle 单写者；Gradle runner/dependencies 归 Remote。本次分支完成后由 Remote 创建/更新 PR、监控精确 HEAD CI，并在通过后核对主线 Push CI。任何旧评论中“等 Integration/第三方登记”或“等待 Integration Gradle owner”的指令，均由本节及本次 PR 纠偏评论覆盖。
- **下一批：** Remote 继续按 PR 实际 diff 批量修复 #657、#658/#659、#662/#663、#664/#665、#666 的许可证登记与旧 PR 描述；设备端证据由 Local 按单一交接文件提供。所有 CI 状态仍绑定各自最新 PR HEAD，历史 PASS 不自动继承。

### 161.1 本轮纠偏后的 PR 状态

- **当前开放数量：** 11 个：#667、#666、#665、#664、#663、#662、#661、#659、#658、#657、#640。此前盘点的 #650、#651 已分别确认由 #658、#659 替代并关闭；#626 是零文件变更的历史审计登记，正文与评论证据保留后关闭。
- **责任修正：** #657、#658、#659、#662、#663、#664、#665、#666 的任务卡已修正为 Remote 负责共享清单/台账；这些 PR 的对应 Fork License 缺项已在各自实际分支登记。相关 PR Conversation 均追加双执行主体纠偏评论。#661 原分支保留到替代 PR #667 完成后再关闭；#667 已接入 Gradle runner/dependencies 和清单，Local 的设备 TRACE 仍需独立执行。
- **重复 PR 去重证据：** #650/#658 的 Gateway、Coordinator 和两项测试文件在两个分支的 blob SHA 完全相同；#651/#659 的新分支保留旧 Adapter 行为，并增加 Usage tuple 原子一致性检查与对应回归测试。关闭的是旧 PR，不删除旧分支、提交或审计历史。
- **不再允许的阻塞状态：** 不得把 Fork License、DEP5、共享架构/计划/台账、Gradle 接线或 PR 合并写成等待 Integration/Architecture/第三方。它们由 Remote 实际执行；Local 的唯一待办是设备执行与真实 TRACE。当前各开放 PR 仍需按各自最终 SHA 完成原有五项门禁，门禁未完成不是第三方依赖。
- **门禁快照：** #667 在上一 SHA `2261778529510b027d5113c22a6a5f1429795512` 的五项门禁曾全部 SUCCESS；随后为消除计划文档残留的 Architecture 角色并明确 instrumentation runner 用途又追加了文档/Gradle 注释提交，故该旧 SHA 的 PASS 不继承到最新 HEAD。最新 HEAD 必须重新完成五项验收后才可转 Ready/合并。


## 162. 2026-12-03 Stage 3 Cloud privacy and execution closeout — final correction

### 162.1 Current master and merged work

- **Current master baseline:** `e4120b38850eae03c0db3ed97a1957cc161049c5`, the squash merge of PR #683. This section supersedes earlier §162 draft snapshots written before the #683 merge.
- **PR #682:** Provider-bound Cloud data-scope consent UI merged at `3a8aa7a5681c23b9a18c0ec68f6fe593896e4973`. Exact PR HEAD `00210538ba4bdfa924041aa195463e48461dde21` passed Branch validation `144280103121`, Flutter regression `144280102685`, Android arm64/JVM `144284105051`, PR required gate `144286541588`, Fork License run `47114040851`. Post-merge Push Flutter `144293425243`, Android arm64/JVM `144299187525`, and Fork License run `47117803677` all SUCCESS.
- **PR #673:** Gateway token-budget enforcement merged at `5523d9ae93888f368c6bd17b4a8a20c53cbbde57`, final PR HEAD `75273aac1b2ebe1ce248d07a9ebe783f8816797c`. Its Branch validation `143981636269`, Flutter regression `143981635928`, Android arm64/JVM `143985320692`, PR required gate `143987347721`, Fork License run `47026809476` all SUCCESS. The merged behavior refuses generative dispatch as `TOKEN_BUDGET_UNKNOWN` before Vault/Adapter when no exact evidence provider is installed.
- **PR #683:** Provider Knowledge-scope role-context bypass fix merged at `e4120b38850eae03c0db3ed97a1957cc161049c5`; exact PR HEAD `0ac0cadc43c4141175b4e2626809b5ca9d104202`, based on `3a8aa7a5681c23b9a18c0ec68f6fe593896e4973`. All five gates SUCCESS on that final HEAD: Branch validation `144298090162`; Flutter full regression `144298089347`; Android arm64/JVM `144302365479`; PR required gate `144305608117`; Fork License job `144298087826` in run `47119125746`.
- **#683 merged behavior:** `AiCloudReasoningRequestBuilder` treats `roleContext` as role instructions only and fails closed with `AI_CLOUD_KNOWLEDGE_SCOPE_NOT_AUTHORIZED` if the full retrieved `knowledge.modelContextText` is duplicated there while Provider Knowledge consent is disabled. Regression covers unranked retrieved knowledge and passed as part of the focused request-builder suite (10/10). It does not silently strip content, change Provider, or fall back to Local.

### 162.2 Post-#683 Push CI — exact merge SHA

- Push Fork License run `47121468623`: SUCCESS.
- Push Flutter workflow run `47121468772`: at the time of this update it remains IN_PROGRESS. The earlier PR five-gate PASS is not a substitute for this post-merge Push result. Record the terminal result only after checking this exact merge SHA.
- No local Flutter/Android command was run in this session. No Find N2 device or workstation was online; all device runtime, GPU/CPU, process restart, folding display and TRACE results remain LOCAL ONLY / MISSING / UNKNOWN.

### 162.3 Stage 3 current gaps — no fake token counting or fake E2E

- **Actual app screen wiring:** `LocalAiInterviewScreen` continues to dispatch through the existing Native `LocalAiService` path. It does not call `AiCloudReasoningInvocationService`, `AiCloudReasoningDispatcher` or `AiModelGateway`; having those service classes and their mock tests does not mean App Cloud chat is wired.
- **Gateway enforcement is complete; concrete counting is not:** the merged #673 Gateway requires an injected `AiTokenBudgetEvidenceProvider` for generative dispatch. No production provider implementation, pinned tokenizer runtime/asset, or provider-specific preflight adapter is registered in the repository. Existing tests inject a fake evidence provider only.
- **Model settings fields do not prove execution:** `AiModelConfig` stores optional `tokenizerId` and `tokenizerRevision`, and the model Settings form allows users to enter these strings. There is no production tokenizer implementation that consumes these identifiers. A non-empty ID/revision is metadata, not token-count evidence.
- **Post-hoc usage is not preflight:** Chat Completions `usage.prompt_tokens` is parsed only after the stream response. It cannot authorize the request that has already been sent. The Gateway must continue to return `TOKEN_BUDGET_UNKNOWN` until a verified pre-dispatch source exists.
- **Next Remote code task:** implement one real token-count source for an explicitly supported model/protocol only after verifying the tokenizer artifact, exact tokenizer ID/revision, prompt serialization/chat framing and explicit protocol-overhead contract. If the provider supports a formal preflight endpoint, bind it to the exact endpoint/model/request and ensure no prompt/API key retention. Keep unsupported arbitrary models fail-closed; do not infer support from OpenAI-compatible protocol alone.
- **Following task:** after exact preflight evidence exists, wire `LocalAiInterviewScreen` to the explicit user-selected Cloud text model. Pass role instructions, user text, session state and knowledge through their separate consent scopes. Keep tools, images/audio attachments, Provider fallback and Local fallback outside this text-only route until their own stages.

### 162.4 Two execution actors and final device acceptance boundary

- **Remote** is responsible for all repository work: production code, tests, build configuration, architecture/plan/ledger/task cards, DEP5 and Fork License inventory, PR, CI and merges. **Local** is responsible for Find N2 device operations, real device TRACE and the single device handoff record. Architecture and integration are Remote work activities, not extra actors.
- Device validation has not been performed in this session. APK compilation, CI tests, mocks, source audit and Desktop CI do not prove Find N2 behavior. Keep E4B, Local Embedding/Reranker, process restart, folding layout and device-specific behavior as MISSING / UNKNOWN / LOCAL ONLY until Local supplies actual TRACE.
- Final delivery order remains: finish cloud code, automated tests, docs and CI first; then perform one consolidated Find N2 device acceptance pass. Device work does not block independent cloud work, but UNKNOWN never becomes PASS.

### 162.5 Superseded ledger PRs

- PR #684 (`docs/ai-stage3-live-closeout-master-3a8aa7a-20261203`, HEAD `a8dcf77243d49b69dd3ea9b73d6011fb8b2b0a41`) was based on pre-#683 master `3a8aa7a5681c23b9a18c0ec68f6fe593896e4973`; after #683 merge its base is one commit behind the new master. GitHub currently reports the PR as mergeable, but its content/CI snapshot predates #683's merge and is stale; it must not be merged as the current closeout record. Its CI and ledger snapshot must not be carried forward. The present PR is rebuilt on `master@e4120b38850eae03c0db3ed97a1957cc161049c5` and supersedes #684.
- PR #668 (`docs/remote-two-actor-closeout-20261202`, HEAD `316db568ad52a3c1f7480b06bf5f1ec133cad46f`) was based on old master `9cc193775685a73ef20f8d8e90738bc585628a38`; it is 22 commits behind the prior master snapshot and is superseded by this current-basis ledger refresh. The earlier correction comment remains part of its audit history.


## 163. 2026-12-03 Stage 7 Batch 1 — immutable IndexGeneration contract

- **基线：** `master@a0d8a475d14ee6a14d4ebddfb5e617c28e24bf18`。本批次在已合并的 ChunkIdentity（PR #675）及 Cloud Embedding protocol adapter（PR #662）之上继续，不重复移植旧分支。
- **PR：** #undefined — [Stage 7 immutable IndexGeneration model](https://github.com/just2512/nihaixia-app/pull/undefined)；分支 `feat/ai-embedding-index-generation-model-20261203`。最终 HEAD 及门禁结果以该 PR 当前 head SHA 为准；每次文件更新都会使前一 SHA 的 CI 证据失效。
- **生产代码：** `lib/models/ai_embedding_index_generation.dart` 新增不可变 generation identity：generation/model IDs、model fingerprint、dimension/normalization、成对 tokenizer ID/revision、chunkingVersion、canonical lowercase SHA-256 sourceSnapshotHash、indexSchemaVersion、status、UTC createdAt。
- **状态机：** `BUILDING -> VALIDATING -> ACTIVE`；`BUILDING/VALIDATING -> FAILED`；`ACTIVE -> RETIRED`。EMPTY 是无 generation row，不是可存储 status。ACTIVE/RETIRED 记录必须含非 UNKNOWN model fingerprint 与 pinned tokenizer identity。
- **测试：** `test/ai_embedding_index_generation_test.dart` 当前包含 16 项纯模型单测，覆盖身份保留、JSON round-trip、UTC、元数据、hash/维度验证、Token identity、合法/非法 lifecycle、ACTIVE/RETIRED 前置条件。
- **许可证：** 新 model/test 已写入 `.reuse/dep5`、`docs/fork-license-file-inventory.json`、`docs/fork-license-file-inventory.md`；原任务卡保持登记。
- **本批次验收边界：** 尚未提交 SQLite schema migration、VectorIndexStore、atomic active pointer、rollback、crash recovery 或 AssistantKnowledgeContext 集成。没有声称数据库可持久化或真实索引切换已完成。
- **下一批：** 在本模型通过当前 SHA 五项门禁并合并后，再单独实施 IndexGeneration schema migration 与 staged write/atomic active promotion；在新 generation BUILDING/VALIDATING 期间旧 ACTIVE 必须继续可查询。必须覆盖 source/model change、crash、disk full、partial write、rollback，再单独接入 retrieval。
- **设备边界：** Find N2 尚未执行这批或其他 Stage 7 设备 TRACE，保持 LOCAL ONLY / UNKNOWN；不得用 Flutter/Android CI 代替真机验收。

## 163. 2026-12-04 Stage 7 IndexGeneration persistence — two-actor execution and exact-HEAD corrections

### 163.1 Current master and post-merge baseline evidence

- **Current master baseline:** `a0d8a475d14ee6a14d4ebddfb5e617c28e24bf18`. The repository default branch is `master`; do not query or base work on a nonexistent `main` branch.
- **Master Push CI for this exact SHA:** Flutter workflow run `47136211912` SUCCESS; Fork License workflow run `47136211784` SUCCESS. These are the two Push workflows returned for this SHA. They are not substitutes for the five PR gates on later heads.
- **Current database baseline:** `DatabaseHelper` schema version 9. The Cloud Embedding Adapter `AiOpenAiEmbeddingAdapter` already exists on master, so Stage 7's requirement for at least one Stage 5/6 Adapter is met. No currently open PR at the time of this branch creation owns `lib/data/database_helper.dart`.

### 163.2 PR #689 — exact Responses token-preflight compile correction

- Initial failure on HEAD `0924d26e74320f7754efc3830ca51385297f590f`: Branch validation and Flutter regression failed because `test/ai_openai_responses_adapter_test.dart` referenced `AiTokenCountSource` without importing its declaring `ai_token_budget_policy.dart` library. Android arm64/JVM and Fork License succeeded on that earlier head.
- Remote added the direct import in commit `665b93b2097deac2c5bbf6e4c48e70187a38ff5f`. The subsequent Branch validation then exposed an unused `ai_model_gateway.dart` import warning in that test; Remote removed that unused import in commit `ae832bf82318dbb74e1c46478cf7a4003906ff73`.
- **Current exact HEAD:** `ae832bf82318dbb74e1c46478cf7a4003906ff73`. Fork License run `47222940974` SUCCESS. Flutter workflow run `47222941145` was IN_PROGRESS at this ledger update; Branch validation and Flutter regression jobs were both IN_PROGRESS. Android arm64/JVM and PR required gate have not yet been recorded as SUCCESS on this HEAD. Do not merge until all five gates on this exact HEAD are SUCCESS.

### 163.3 PR #690 — IndexGeneration domain contract and license inventory repair

- **Current exact HEAD:** `187a059399b9b87dafe28e9e773cd8e459449f4f`, based directly on master SHA `a0d8a475d14ee6a14d4ebddfb5e617c28e24bf18`.
- Initial Fork License failure was a real metadata defect: the JSON counter recorded 1,105 changed paths while the actual branch diff contained 1,107. The `.reuse/dep5` tail also had duplicate/wrong chunk-model and test path mappings.
- Remote recomputed the inventory from its actual entries: 1,107 changed (942 added, 165 modified, 15 deleted); classifications are Fork Commercial 584, Apache+Fork 159, knowledge-base excluded 363 and third-party excluded 1. The two IndexGeneration paths are in the Markdown main table, JSON inventory and a single exact DEP5 paragraph. DEP5 was programmatically checked for 1,107 unique mappings and zero duplicates.
- Fork License run `47222111773` SUCCESS; Branch validation job `144666778660` SUCCESS. Flutter regression job `144666779139` was IN_PROGRESS at this ledger update. Android arm64/JVM and PR required gate must still be checked on the final HEAD before merge.
- This PR contributes the immutable generation domain model and lifecycle contract only. It does not add database persistence, VectorIndexStore, active pointer, transactions, rollback or Core-2 retrieval wiring.

### 163.4 PR #691 — Stage 7 Batch 2 persistence implementation

- **Branch:** `feat/ai-embedding-vector-index-store-v1-20261204`, stacked on PR #690's exact head `187a059399b9b87dafe28e9e773cd8e459449f4f`. PR #691 is Draft and must not merge before its parent #690.
- **Current branch HEAD at registration:** `d8e8e2f118ec36bdd666cacb746c2f7f27a57693`. PR: https://github.com/just2512/nihaixia-app/pull/691.
- **Production code:** schema v9 -> v10; additive `ai_embedding_index_generations` and `ai_embedding_vectors` tables; `AiVectorIndexStore` staged writes and validation; atomic old-ACTIVE -> RETIRED / new-VALIDATING -> ACTIVE switch; Float32 little-endian vector persistence; dimension, finite-value and L2 checks; one-transaction active snapshot reads; terminal-generation cleanup.
- **Tests:** 11 FFI-backed tests cover fresh schema, v9 migration with sentinel data preservation, Float32 storage, empty validation, transactional batch rollback, invalid numeric/normalization values, write-state boundary, atomic active switch, preservation of old active generation after failed build, UNKNOWN activation refusal and terminal cleanup.
- **License coverage:** only the three new task-card/service/test paths were added to the 1,107-path parent inventory. Updated counts are 1,110 changed (945 added, 165 modified, 15 deleted); Fork Commercial 587, Apache+Fork 159, knowledge-base excluded 363, third-party excluded 1. DEP5 has 1,110 unique paths and zero duplicate mappings.
- **Validation:** no local Flutter/Android command was run. PR #691 was just opened as Draft and had no associated workflow runs returned at the last check; exact-HEAD CI must be checked after workflow creation. The PR does not change AssistantKnowledgeContext, chunking, ranking or the default retrieval path.
- **Device boundary:** Find N2 runtime and TRACE were not executed. E4B, Local Embedding/Reranker runtime and folding/thermal/resource behavior remain LOCAL ONLY / MISSING / UNKNOWN. CI does not upgrade them to PASS.

### 163.5 Ownership and next execution

- Repository responsibilities remain exactly two actors: **Remote** owns repository code, tests, migrations, Gradle/build, architecture/plan/ledger/task cards, DEP5/inventory, PR, CI and merge; **Local** owns Find N2 device execution, real TRACE and the device handoff record. Architecture and integration are Remote activities, not extra roles.
- Do not merge #689, #690 or #691 from partial gates. #691 is stacked on #690; after #690 merges and its master Push CI is verified, rebase/retarget #691 onto that then-current master, refresh the inventory against the shared upstream baseline, and rerun all five gates on its new exact HEAD.
- After #691 is accepted, the next Stage 7 code boundary is the separate Core-2 integration: consume the active generation without mixing generations, preserve sourceId/locator/verification status and prove golden retrieval parity. That follow-up owns AssistantKnowledgeContext and retrieval files; it must not run concurrently with another change to those shared paths. Until those proofs pass, the new index remains unconnected to the default retrieval path.
## 164. 2026-12-04 PR #690 merge and Stage 7 persistence rebase

- PR #690 exact final HEAD `187a059399b9b87dafe28e9e773cd8e459449f4f` passed all five required gates: Branch validation `144666778660` SUCCESS; Flutter regression `144666779139` SUCCESS; Android arm64/JVM `144670501014` SUCCESS; PR required gate `144672764989` SUCCESS; Fork License run `47222111773` SUCCESS.
- PR #690 was squash-merged into `master` as `9019d4398c663d864de4b37744c59712765241f3`. The resulting master Push runs are Flutter `47223945272` and Fork License `47223945262`; both were IN_PROGRESS when this entry was written. They must complete SUCCESS on the merge SHA before the next dependent PR is treated as mergeable.
- PR #691's first persistence implementation was extended to retain the §7.2 source projection fields alongside vectors: `materialKind`, `title`, `sourceKey`, `sourceLabel`, optional `assetId`/`chapterPath`, `localBacklink`, `hasLocalBacklink`, and `contentCompleteness`, in addition to sourceId/sourceVersion/chunkId/contentHash. The original source text remains in the existing source store; the vector table is not a second content database. No verification status is invented; a future integration must resolve it from the source record.
- The schema v10 vector table, store DTO, write mapping, read snapshot and 11 FFI regressions were updated consistently. Metadata round-trip assertions were added to the active snapshot test. These changes are repository code and test changes but have not yet been executed locally or by CI on the new parent-mainline head.
- PR #691 original feature HEAD before rebase: `fe4acc0e9cc6938d4dbff5fc5179fe0704327cd1`. Compare against PR #690 base `187a059399b9b87dafe28e9e773cd8e459449f4f` confirmed exactly eight child-owned paths: `.reuse/dep5`, execution ledger, JSON/Markdown inventories, the new Stage 7 persistence task card, `lib/data/database_helper.dart`, `lib/services/ai_vector_index_store.dart`, and `test/ai_vector_index_store_test.dart`. The parent model and its tests are not in the child-only diff.
- The child branch is being rebuilt from the post-squash master SHA `9019d4398c663d864de4b37744c59712765241f3` by transplanting only those eight child-owned path contents, then moving the PR head with an expected-SHA lease and retargeting the PR to `master`. This avoids carrying the 16 parent PR commits as duplicate child history. The new PR HEAD must receive fresh five-gate CI; no pre-rebase evidence carries over.
- Local/Remote ownership remains two actors only. Remote performs repository rebase/transplant, docs, inventory, PR and CI. Local is reserved for Find N2 execution and real device TRACE after cloud completion. No device result is inferred.
## 165. PR #691 post-squash rebase completed

- PR #691 child branch was rebuilt from the post-#690 master SHA `9019d4398c663d864de4b37744c59712765241f3`, then PR base retargeted to `master`.
- Rebased child HEAD before this ledger closeout commit: `9e673d639d07e422b4a29d3749ae786ab37c03cd`; it is a single commit whose parent is exactly the post-#690 master SHA. `compare_commits(master...head)` reported ahead 1 / behind 0 and exactly the eight intended child-owned paths. The PR has `mergeable=true`.
- The GitHub Actions workflow definitions show that PR checks target base `master`; the previous stacked base branch was not an eligible PR target. The branch was pushed before the PR base edit event, which did not create a PR workflow run. This ledger update creates a new synchronize event on the already-retargeted PR so the new exact HEAD receives fresh gates.
- PR #691 remains open and unmerged pending all five exact-HEAD gates. Do not infer that the absence of a workflow run is success.
- Master post-#690 Fork License Push run `47223945262` SUCCESS. Master Flutter Push run `47223945272` was IN_PROGRESS at the last observation. The Branch validation job is SKIPPED on this master Push workflow by its explicit `if` condition; it is not counted as PASS or used as a substitute for PR Branch validation.
## 166. PR #691 manifest-sealed activation and source metadata round-trip

- After rebasing onto master, the initial CI invocation used PR head `f9de2accf0bd0b986ffeeac0c8d125b0aa61b7f5`. The current PR head will be the later commit produced by this section; all earlier workflow evidence is stale for the new SHA.
- Schema v10 now persists `expected_vector_count` and `expected_manifest_checksum` as an all-or-none pair on the generation row. Both are null while BUILDING and are written atomically with the transition to VALIDATING.
- `AiVectorIndexStore.computeManifestChecksum` builds a canonical, chunk-ID-sorted SHA-256 manifest over generation/model/tokenizer/chunking/source-snapshot identity, sourceId/sourceVersion, material kind/title/source key/label, asset/chapter locator, local backlink and availability, completeness, chunkId/contentHash, dimension and exact Float32 little-endian vector bytes. Duplicate chunk IDs are rejected by the manifest builder and the SQL primary key.
- `markValidating` now requires the caller's expected vector count and manifest checksum; it checks exact count and recomputes the stored rows' checksum before persisting the seal. Activation recomputes both again before any ACTIVE/RETIRED transition. A missing, unexpected, rebound or modified row cannot activate. The expected source manifest must be derived by the caller from the complete authorized local-source snapshot; source records themselves remain the source of truth.
- Test count increased from 11 to 12 FFI-backed tests. The additions verify persisted manifest columns and reject same-count but rebound chunk/source rows while leaving the generation BUILDING. Metadata round-trip tests check source/backlink fields. No local Flutter execution is claimed.
- No new repository path was added; the existing 1,110-path inventory and 1,110 unique DEP5 mappings remain the required exact path set. Recheck after the latest head and CI rather than inferring license success from the previous head.
## 167. PR #691 SQLite seal enforcement and expanded FFI coverage

- Following §166, the generation table gained an explicit SQLite CHECK requiring a non-null `expected_vector_count` and `expected_manifest_checksum` for VALIDATING, ACTIVE and RETIRED states. The count/checksum must be null together or present together. A direct SQL attempt to set VALIDATING without a seal is covered by a DatabaseException regression.
- `markValidating` persists the exact expected count/checksum in the same transaction as the lifecycle transition; `activateGeneration` reads and verifies the persisted seal again before retiring the old generation or promoting the candidate. The checksum envelope also binds generationId, modelConfigId, modelFingerprint, dimension, normalization, tokenizer identity, chunkingVersion, sourceSnapshotHash and indexSchemaVersion, as well as every sorted source/chunk metadata row and exact Float32 vector bytes.
- FFI regression count is now 13. The new direct SQLite state-constraint case complements the earlier same-count chunk/source-rebinding test. All changes are on the same PR #691 child-only path set; no new files were added and inventory remains 1,110 paths with 1,110 unique DEP5 mappings.
- **New code HEAD:** the commit after the ledger update and PR metadata refresh is the exact head obtained from `get_pr_info` below; previous #691 CI results are stale and must not be carried forward. No local Dart/Flutter command has been executed.


## 168. 2026-12-04 PR #691 exact-HEAD source parse failure and repair

- PR #691 HEAD `c1bddf9b73076454156bf96d7ccd1d54f98f3bf9` Fork License run `47225394065` SUCCESS; Flutter run `47225394308` failed in Branch validation's isolated import-graph Dart parse audit. The log at job `144678449794` reported unterminated SHA-256 `RegExp` declarations around service lines 65 and 477, followed by cascading parse diagnostics and stray trailing fragments; no FFI behavior test result was produced on that failed attempt.
- Root cause was the malformed/truncated service source file, not a failing SQL assertion. The file contained duplicate record/store/snapshot source fragments after line 598. Remote reconstructed a single complete implementation, restored both regex declarations to `RegExp(r'^[0-9a-f]{64}$')`, and replaced the branch file blob in commit `adaf99acabb56f7652e7950448f392c94cf6801a`. A subsequent exact-file fetch confirmed 599 lines including the terminal newline, one record DTO, one snapshot DTO, one store class, and one declaration each for `markValidating` and `activateGeneration`.
- Task card was corrected to state the actual post-#690 baseline (`master@9019d4398c663d864de4b37744c59712765241f3`) rather than describing #691 as still stacked on the old feature branch. It records the failed run and source repair. No local Dart/Flutter command was run.
- The latest PR HEAD after the task-card commit is `b5ff400e41fbaa7ecc2967f8f6636aa54536e63f`. All prior #691 checks are stale for this SHA. Fresh five-gate validation is required; the previous Flutter failure remains recorded as FAIL for its own SHA, not rewritten as PASS.


## 169. PR #691 second exact-HEAD analyzer correction

- After the malformed service fragment was removed, Branch validation on HEAD `d7fd4d31c7242f0b1ddecd26b716fb2b9e09d1a9` reported missing declarations for all 14 `AiEmbeddingVectorRecord` fields. The constructor used initializing formals (`required this.sourceId`, etc.) but the reconstructed class ended without the backing `final` fields; this was a real compile error, not a test environment issue.
- Remote added explicit declarations for sourceId, sourceVersion, materialKind, title, sourceKey, sourceLabel, assetId, chapterPath, localBacklink, hasLocalBacklink, contentCompleteness, chunkId, contentHash and values in commit `84bec75ed9483caee12c076a9f0ac00b5401c222`.
- The task card then recorded both parser and DTO-field failures, corrected its parent/base references to the post-#690 merge SHA `9019d4398c663d864de4b37744c59712765241f3`, and documented this second fix. Task-card commit: `2a686483ccc8d2d3a81fc52b01490f5aa44f9a1f`.
- The new PR HEAD after this ledger write must be read back from GitHub and is the only SHA eligible for future PASS claims. Previous Branch validation on `d7fd4d31...` remains FAIL; no local Dart/Flutter command has been executed.


## 170. 2026-12-04 current remote execution correction — PR #692 merge, #691 supersession, #693 replacement and #694 parallel Stage 6 work

### 170.1 Current master and completed integration

- Current \`master\` is \`70a28d7f4b686ecd9b8949b621ba0f86f608c44e\`, the squash merge of PR #692.
- PR #692 Cloud Embedding invocation composition was merged only after all five gates passed on exact HEAD \`3e27aadd9383bea51b6bbaa3cf54c99363eb5a9d\`: Branch validation \`144683254225\` SUCCESS; Flutter regression \`144683254866\` SUCCESS; Android arm64/JVM \`144687628302\` SUCCESS; PR required gate \`144689930123\` SUCCESS; Fork License \`144683254044\` SUCCESS.
- Post-merge master Push on \`70a28d7f4b686ecd9b8949b621ba0f86f608c44e\`: Fork License run \`47290532969\` SUCCESS. Flutter Push run \`47290532977\` was IN_PROGRESS at the observation point; its terminal result must be read from this exact run. A master Push Branch validation SKIPPED by workflow condition is not counted as PASS.

### 170.2 PR #691 failure classification and closure

- The original Stage 7 persistence PR #691, HEAD \`cdf1a816b4bb99d72eb78a8cd648f3294ff7e468\`, failed Branch validation and Flutter preflight in the Headless executor import-graph AST parser. Android arm64/JVM and Fork License were SUCCESS on that SHA; PR required gate was FAILURE.
- Exact log evidence from job \`144684313850\` and Flutter job \`144684314327\` showed an unterminated SHA-256 RegExp around service line 80, cascading parser diagnostics, plus a stray \`);\` around line 612. The source also contained a duplicated second copy of the store/snapshot declarations. This was a source-structure defect, not a third-party or device blocker.
- PR #691 was explicitly commented as superseded and closed. Its failed SHA and CI remain FAIL in history and are not rewritten as PASS.

### 170.3 Replacement PR #693 — Stage 7 persistence

- Branch: \`fix/ai-vector-index-store-ast-20261204\`. Base: exact post-#692 master \`70a28d7f4b686ecd9b8949b621ba0f86f608c44e\`. PR: [#693](https://github.com/just2512/nihaixia-app/pull/693).
- Exact changed paths: \`.reuse/dep5\`, execution ledger, Fork License JSON/Markdown inventory, Stage 7 task card, \`lib/data/database_helper.dart\`, \`lib/services/ai_vector_index_store.dart\`, and \`test/ai_vector_index_store_test.dart\`. No Core-2/AssistantKnowledgeContext or Native files are part of this PR.
- Corrected store source contains one declaration each of \`AiEmbeddingVectorRecord\`, \`AiActiveEmbeddingIndexSnapshot\` and \`AiVectorIndexStore\`; SHA-256 validation and the canonical-text helper are restored inside the record class. Schema v10, staged vector persistence and atomic generation activation remain bounded to the persistence layer. The focused FFI suite contains 13 regressions.
- Replacement code commit \`b3f54ae8315d58f68bee465145d6f79feade4af7\`; test-file commit \`051e976a11e32fab769de33f349a96e3101d5a0b\`. The task-card and ledger closeout commits subsequently move the PR HEAD; always obtain its live final SHA before using check evidence.
- On the pre-closeout code HEAD \`051e976a11e32fab769de33f349a96e3101d5a0b\`, Branch validation was SUCCESS and Fork License was SUCCESS; Flutter full regression was IN_PROGRESS. The documentation closeout updates change the commit SHA, therefore all five gates must run again on the final PR HEAD. Merge only when Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License all report SUCCESS for that exact SHA.

### 170.4 Independent Stage 6 Cloud Reranker invocation — PR #694

- Branch: \`feat/ai-cloud-reranker-gateway-invocation-20261204\`; baseline \`master@70a28d7f4b686ecd9b8949b621ba0f86f608c44e\`; PR [#694](https://github.com/just2512/nihaixia-app/pull/694), Draft.
- Exact changed paths are limited to the already-registered Reranker task card, \`lib/services/ai_cloud_reranker_adapter.dart\` and \`test/ai_cloud_reranker_adapter_test.dart\`. The existing DEP5 and Fork License inventory already register all three paths; this work does not modify shared inventories or the ledger concurrently with PR #693.
- Adds \`AiCloudRerankerInvocationService\`: exact selected reranking task/model/provider/protocol validation; persisted consent bound to the same Provider; requires both user-text and knowledge scopes because the request includes the query and candidate excerpts; dispatches only through \`AiModelGateway\` with expected Provider and ModelConfig IDs; validates the Gateway returns the Reranker DTO.
- Seven added invocation tests cover exact selection pinning, both consent scopes, absent/mismatched consent, unsupported protocol before dispatch, stable resolver errors and invalid Gateway response type. Existing adapter protocol tests remain.
- Explicitly not completed by #694: production Gateway adapter registration, App call-site/UI, live account E2E, retrieval/Core-2 wiring or ranking benefit. Those are separate tasks and must not be inferred from this composition service.
- Exact PR HEAD at registration: \`41d4dc29a16a415d81184ac3b7dcb167283eba63\`; later task-card/code commits supersede that SHA. Its Flutter and Fork License workflows started; final gate results must be read from the live final HEAD. Keep Draft and do not merge until all five exact-HEAD gates are SUCCESS and remaining production wiring scope is separately scheduled.

### 170.5 Ownership and device acceptance

- There remain exactly two execution actors: **Remote** owns every repository modification, tests, schema/build work, task cards, shared execution ledger, DEP5/inventory, PR, CI and merge; **Local** owns Find N2 device execution, real TRACE and the single device handoff record. No Integration, Architecture or other third role is created.
- PR #693 owns the current ledger, schema and shared license inventory paths; PR #694 deliberately avoids those files. One active modifier per file is preserved.
- No Find N2 device TRACE was produced in this session. Local E/R runtime, E4B and device behavior stay LOCAL ONLY / MISSING / UNKNOWN. CI and desktop status are not device evidence.
- Finish cloud source, automated tests, documentation and CI first. Then perform the consolidated Find N2 acceptance. UNKNOWN must not be relabeled PASS.


## 171. 2026-12-04 PR #693 schema v10 dependent-regression correction

- **Failing exact HEAD:** `f41679b53b84a17681fa8b9ed52e0427864f8986` on branch `fix/ai-vector-index-store-ast-20261204`. Branch validation job `144901765444` SUCCESS; Flutter run `47291801143` / job `144901765833` FAILURE; Android arm64/JVM job `144905477739` SUCCESS; PR required gate job `144907236079` FAILURE; Fork License run `47291800958` / job `144901722852` SUCCESS.
- **Failure classification:** the Flutter full suite reported four stale schema-version assertions: two in `ai_model_config_repository_test.dart` (fresh schema and v8 upgrade), one in `ai_runtime_access_coordinator_architecture_test.dart`, and one in `assistant_tool_invocation_ledger_storage_test.dart`. Each compared expected 9 with actual 10. The new schema v10 migration itself did not fail.
- **Correction:** Remote updates those three existing test files to expect schema v10. The v8-to-v10 migration regression now also asserts creation of `ai_embedding_index_generations` and `ai_embedding_vectors`. Production schema/migration code is not modified by this correction; no test is deleted or weakened.
- **Task ownership:** these three regression files are added to PR #693's owned path list because they assert the database version advanced by the same Stage 7 migration. The shared Core-2 retrieval surface remains untouched and locked until the persistence PR closes.
- **Correction commit:** `5200c7d0ca5676932e550f7d39df02781efbba2a` (test and task-card update, parent `f41679b53b84a17681fa8b9ed52e0427864f8986`). The following ledger-bearing commit is its direct child; the branch is moved once after both commits are created so only the final combined tree triggers new CI.
- The old SHA's FAIL/SUCCESS results remain attached only to `f41679b53b84a17681fa8b9ed52e0427864f8986`. All five gates must report SUCCESS on the final updated PR HEAD before merge. Find N2 device evidence remains LOCAL ONLY / MISSING / UNKNOWN.


## 172. 2026-12-04 PR #693 Float32 persistence representability correction

- **Prior HEAD superseded:** `0a23dfa7d7a9888da918c25030baf17a0d2770d6`. At the correction point, Branch validation, full Flutter regression and Fork License had passed; Android arm64/JVM was still running. Those results remain attached to that SHA and are not inherited by the new HEAD.
- **Finding:** `normalization=none` previously checked source Dart doubles for finiteness, then wrote Float32 BLOBs without validating the rounded Float32 values. A finite double outside the Float32 finite range could therefore be stored as infinity in a BUILDING generation and fail only later during seal validation.
- **Correction:** `AiVectorIndexStore._encodeVector` reads back each encoded Float32 element and rejects non-finite persisted values with `AI_EMBEDDING_VECTOR_FLOAT32_NON_FINITE`. The failure occurs inside the existing batch transaction, so no partial rows are committed.
- **Regression:** a new FFI test uses a `normalization=none` generation and `double.maxFinite`; it asserts the stable error, zero stored vectors and unchanged BUILDING state. No migration, active generation or Core-2 path changed.
- **Files:** `lib/services/ai_vector_index_store.dart`, `test/ai_vector_index_store_test.dart`, and the Stage 7 task card only. This remains within PR #693's existing ownership.
- **Prior SHA `0a23dfa7...` must not be marked merge-ready. Re-run all five required gates on the newly pushed final HEAD.


## 173. 2026-12-04 Find N2 sqlite3 native asset download diagnosis and cache repair

### 173.1 Local failure and root-cause boundary

- Local reported HttpException: Connection closed while receiving data from the sqlite3 3.5.2 native-assets hook while fetching libsqlite3.arm.android.so. This is a build-time asset download failure; it does not implicate EmbeddingDeviceTraceTest, AndroidJUnitRunner, AndroidX test dependencies, the Find N2 device or the embedding model.
- The requested libsqlite3.arm.android.so is the 32-bit ARM asset, not the Find N2 arm64-v8a asset. Official immutable GitHub release metadata for sqlite3-3.5.2 identifies:
  - ARM32 asset ID 521380060, size 1,872,620 bytes, SHA-256 a42fa9d0f5c006d30b000d4904bc497705191c5d7330b178618546004295bb49.
  - ARM64 asset ID 521380065, size 1,831,784 bytes, SHA-256 0c2d3bfc8c87abceb21ed72a4bb49964121c5fe1a8ef3848d83ba907d01b6161.
- The existing CI workflow already has a verified SQLite asset prewarm with retry and alternate download endpoints. Its Android APK build explicitly uses --target-platform android-arm64; its instrumentation compile uses -Ptarget-platform=android-arm64. The Local task-card invocation previously omitted that target-platform property, causing the local Gradle task to request additional ABIs including libsqlite3.arm.android.so.
- For Find N2 acceptance, use the same arm64 target as CI. This is not skipping the SQLite hook: it requests and validates the native asset for the actual device ABI. Do not change pubspec.lock, the sqlite3 package version, dependency source, asset digest, or hook validation.

### 173.2 Remote cache repair evidence

- The connected Windows workspace initially contained a partial .dart_tool/hooks_runner/shared/sqlite3/build/download-a42fa9d0/libsqlite3.so.tmp of 401,984 bytes, consistent with an interrupted transfer.
- Remote downloaded the official ARM32 release asset through the reachable ghfast.top mirror, then verified the complete file against the immutable release size and SHA-256 above before moving it atomically into .dart_tool/hooks_runner/shared/sqlite3/build/download-a42fa9d0/libsqlite3.so. The partial .tmp was removed.
- Both cached assets were then independently re-hashed:
  - download-a42fa9d0/libsqlite3.so: 1,872,620 bytes, SHA-256 matches ARM32 release digest — PASS.
  - download-0c2d3bfc/libsqlite3.so: 1,831,784 bytes, SHA-256 matches ARM64 release digest — PASS.
  - No .tmp files remain in the SQLite build cache.
- This proves the ARM32 artifact is reachable from the connected Windows environment via the verified mirror and the local cache now contains complete, digest-verified ARM32 and ARM64 assets. It does not prove that the Flutter/Gradle instrumentation build has completed.

### 173.3 Local continuation and ownership

Run from the repository's android directory, retaining the existing modelPath argument and adding the target ABI:

    .\gradlew.bat :app:connectedDebugAndroidTest -Ptarget-platform=android-arm64 -Pandroid.testInstrumentationRunnerArguments.modelPath=/sdcard/Android/data/com.nihaisha.nihaisha_app/files/embeddinggemma-2-text-270m.litertlm

If the APK and test APK are built separately, the main APK must likewise be built with flutter build apk --debug --target-platform android-arm64, and the instrumentation APK with :app:assembleDebugAndroidTest -Ptarget-platform=android-arm64.

- The connected Remote Windows environment has no Flutter/Dart CLI, so Remote did not claim a Gradle build or instrumentation PASS. Local remains the sole owner of Find N2 execution, six raw TRACE records and docs/local-real-device-acceptance-handoff.md.
- The Local-owned task card docs/tasks/LOCAL-EMBED-RUNTIME-POC-20261130.md was not edited by Remote. Local should carry the arm64 target property into its next invocation; Remote owns CI/build workflow and shared execution-ledger updates.
- Until Local executes the instrumentation test and supplies raw device TRACE, Find N2 runtime status remains LOCAL ONLY / MISSING / UNKNOWN.


## 174. 2026-12-04 PR #700 Stage 7 Batch 5 CI correction

- **Task / Owner:** `AI-EMBEDDING-INDEX-BUILD-20261204`, Stage 7 Batch 5. Remote owns production code, automated tests, task card, shared ledger, PR and CI. Local owns Find N2 device execution and raw TRACE only. No third execution role is introduced.
- **Current base:** `master@132eacbe03465263d170d3a120edbcee4e8f212d`. PR #700's original head `222e724af83c435475b4a78bb788d57e03a00745` was one commit behind the current base; the branch incorporated current master with merge commit `31154227a9aa165d6647553481765c3234c6277a` before correction.
- **Original exact-HEAD CI:** run `47335095880` ? Branch validation FAILED (static analysis), Flutter regression FAILED (the new Cloud Embedding selection-drift matcher), Android arm64 CI verification SUCCESS, PR required gate FAILED, and Fork License run `47335096036` SUCCESS. These outcomes belong only to the original SHA and are not inherited by later commits.
- **Correction commit:** `7f312f712e3b848e95d8c6fea5be726e2b60ca3d`, pushed fast-forward to the existing `feat/ai-embedding-index-build-20261204` branch. It removes the redundant `providerBaseUrl!`, corrects the async exception matcher to `throwsA(...)`, adds tokenizer-revision mismatch coverage (so the fixture parameter is exercised), and updates the task card to the current base and failure evidence.
- **Scope / safety:** no test was deleted, skipped, or weakened; no analyzer threshold, CI gate, source provenance, CandidateEvidence, DB migration, VectorIndexStore, retrieval default, UI or Local device file was changed. Existing uncommitted `.github/PULL_REQUEST_TEMPLATE.md` content in a separate local worktree was not staged.
- **Local verification boundary:** `git diff --check` passed before the code commit. The connected Windows environment has no Flutter/Dart CLI, so no local Flutter test/analyzer result is claimed. The correction commit requires a fresh exact-HEAD run of all five PR gates; the PR's latest HEAD and CI are authoritative.
- **Next Stage 7 batch:** source catalog / source-text hydration / Core-2 retrieval integration remains separate from this caller-supplied-snapshot builder. It must first inventory existing source readers and preserve the existing default keyword/entity/structured retrieval behavior. Find N2 Local Embedding and Reranker remain `LOCAL ONLY / MISSING / UNKNOWN` pending actual device TRACE.


## 175. 2026-12-04 Stage 7 Batch 6 classic source catalog

- **Task / Owner:** `AI-EMBEDDING-CLASSIC-SOURCE-CATALOG-20261204`. Remote owns catalog API, projection service, tests, task card, shared ledger, DEP5/Fork inventory, PR and CI. Local owns Find N2 device TRACE only. This is stacked on PR #700 because it reuses the already-defined `AiEmbeddingSourceDocument` contract; no third role is introduced.
- **Base:** PR #700 branch `feat/ai-embedding-index-build-20261204@b75366bb378e01961791e4261335b4c26a05b235`. The dependency is explicit; this batch does not claim to be independently mergeable before #700.
- **Existing source evidence:** `tool/build_classic_search_index.py` creates the generated full-text corpus from five lecture families and two Guji books. The current main index contains 1,399 entries; the supplemental index adds the approved missing assets including 335 Bencao lecture entries. The runtime `ClassicSearchService._load()` already merges these indexes and removes duplicate source/asset keys.
- **Implementation:** `ClassicSearchService.loadSourceCatalog()` enumerates every loaded index entry without query filtering or the 40-hit display cap, rejects missing/duplicate identities and unsupported locator shapes, preserves canonical source IDs and existing local backlinks, and returns immutable source metadata plus full normalized indexed body text. `AiEmbeddingClassicSourceCatalog` converts it into the existing source snapshot DTO with title-prefixed content and a SHA-256 sourceVersion.
- **Scope boundary:** five lecture collections (`shanghan`, `jingui`, `neijing`, `zhenjiu`, `bencao`) and Guji chapters only. Structured Formula/Herb/Acupuncture/MedicalCase repositories, Yi Jing/Minggua and user Markdown books remain out of scope. `contentCompleteness=complete` means complete normalized content according to the generated classic index, not bibliographic/edition verification or byte-for-byte original-file parity.
- **Retrieval safety:** no `AssistantKnowledgeContext`, `CandidateEvidence`, default retrieval fusion/ranking, VectorIndexStore write, query embedding, UI, schema, Provider request or model selection is changed. Existing classic search result filtering/order remains untouched.
- **Acceptance:** tests must run on the exact final stacked PR HEAD after Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License. Because it is stacked on #700, after #700 merges, retarget/rebase this PR onto latest master and rerun all five gates. Find N2 remains LOCAL ONLY / MISSING / UNKNOWN until device TRACE.


## 176. 2026-12-04 Stage 7 Batch 6 clean restack after #700

- **Parent integration:** PR #700 Stage 7 Batch 5 passed Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License on exact HEAD `b75366bb378e01961791e4261335b4c26a05b235`; it was squash-merged as `a68d7b72fde2be8d1e49d737c858cc74690a9dcc`. `master` now points to that exact merge commit.
- **Why restack:** Batch 6 was initially opened as a dependent PR against the Batch 5 branch. Because the parent was squash-merged, retargeting the stacked branch directly to master would reintroduce the parent diff. That branch is retained as history; no force push or branch rewrite was performed.
- **Clean replacement branch:** `feat/ai-embedding-classic-source-catalog-master-20261204` was created from `origin/master@a68d7b72fde2be8d1e49d737c858cc74690a9dcc`. Only the Batch 6 source catalog commit `dbc15cb8c382be16728acbe639efcb047d9fe624` was cherry-picked, producing `ea8f63fae1a88cf347c577af0fd065dce4d55a3d`. The exact diff against master remains eight files, 469 additions and four deletions; no Batch 5 files are duplicated.
- **Current owner and scope:** Remote retains all code/test/task card/license metadata/ledger/PR/CI work; Local retains Find N2 device TRACE only. No Integration or Architecture actor is involved. Existing classic retrieval behavior and default knowledge path remain unchanged.
- **Acceptance:** Re-run Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License against the clean branch final HEAD. After merge, verify master Push CI. Device Embedding/Reranker remain LOCAL ONLY / MISSING / UNKNOWN pending actual Find N2 TRACE.
- **PR tracking:** temporary stacked PR #701 was closed unmerged as superseded; clean master-based PR #702 now tracks branch `feat/ai-embedding-classic-source-catalog-master-20261204` and exact candidate HEAD `6804addc967b91f4833bcbc779236e8409a52bac`. No force push or parent-diff duplication was used.


## 177. 2026-12-04 SQLite ARM native-asset prewarm on post-#702 master

- **Task / Owner:** `LOCAL-SQLITE-NATIVE-ASSET-PREWARM-20261204`. Remote owns the Python helper, CI workflow, tests, task card, DEP5/Fork inventory, ledger, PR and cloud CI. Local owns Find N2 instrumented execution and the six raw TRACE values. No third execution role is introduced.
- **Current base:** `master@8f4aef954159f1fc2b1f8adc200a159bee08ce8c`, after Stage 7 Batch 5 PR #700 and Batch 6 PR #702 merged. The previous SQLite work branch was based on `a68d7b72`; its isolated code commit was cherry-picked onto this current master, without moving or force-updating the old local branch.
- **Code scope:** `.github/workflows/flutter-tests.yml` uses one verified prewarm helper before Flutter/Android build work. `tool/prewarm_sqlite_android_assets.py` reads the locked `sqlite3` version, supports ARM and ARM64 separately, validates exact byte length and SHA-256, and atomically writes only to the hook's expected shared cache path. `tool/test_prewarmsqlite_android_assets.py` contains the network-free regression suite.
- **Local validation:** Python unit tests 13/13 PASS; Python `py_compile` PASS; ARM + ARM64 dry-run PASS; ARM64-only Find N2 dry-run PASS; `git diff --check` PASS. Actual network download is not claimed locally; exact size/SHA checks on live download remain an exact-HEAD cloud CI requirement. No Flutter/Dart CLI is installed in the connected Windows environment, so no local Flutter result is claimed.
- **License boundary:** the task card and the two tool paths are registered as `FORK_COMMERCIAL / LicenseRef-Nihaixia-Fork-Commercial / OWNERSHIP_EVIDENCE_REQUIRED` in JSON inventory and exact DEP5. The human-readable inventory summary was corrected to agree with the machine counts.
- **Acceptance:** all five PR gates must be SUCCESS on the final PR HEAD; after merge, verify master Push CI. A successful prewarm is build reliability evidence only, not Find N2 test evidence. Find N2 remains LOCAL ONLY / MISSING / UNKNOWN until the real instrumentation run emits six raw TRACE records.


## 178. 2026-12-04 Find N2 Stage 5 Embedding TRACE 6/6

- **Status:** Stage 5 Local Embedding device acceptance `OBSERVED / PASS (6/6)`. This upgrades only the six measured Embedding runtime checks; it does not change E4B, Reranker, production retrieval wiring, Release trust-anchor or package-restoration states.
- **Raw report:** `docs/evidence/find-n2-embedding-trace-20261204.md`, copied exactly from Local `output/find-n2/20261204-embedtrace/test-results.md`. Instrumentation returned `OK (6 tests)` in 23.372 s.
- **Binding:** tested source `master@70a28d7f4b686ecd9b8949b621ba0f86f608c44e`, an ancestor of current master `a5e5107c03f3d18dd03bf58a9f16927286e3ea7b`; app-debug SHA-256 `3f023a96ee81d2c89c641d3a794e312454b2d88ce5c3124987d3e409d1c09ef2`; androidTest SHA-256 `8c1f74ff3d98f8a3eb8d89701fac0466b0050a2431aeb28c24ed75f4cb2bbc0b`; device `b2b45b8f` / OPPO PGU110 / Android 16 SDK 36; model SHA-256 `2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb`, 164,626,432 bytes.
- **Measurements:** single vector dimension 768, L2 norm 0.99999985; Batch3 count 3 and dimension 768; explicit normalize dimension 768 and L2 norm 0.99999965; Batch20 native PSS 447,688 / 488,280 / 485,348 kB before/peak/after; observed thermal-zone maximum 49.7?C; before-init/double-init/after-close failures and re-init recovery all matched the tested contract; all finite-value assertions passed.
- **Limitations:** this is device observation of the Local Embedding engine only. It does not validate production invocation/scheduling, retrieval fusion, source provenance mapping, Cloud providers, Local Reranker, or E4B. Do not extrapolate the tested PSS/temperature sample into a full-session resource budget.
- **Release restoration decision:** leave the current Debug package installed until an authentic current `2.0.0 / 8048` Release artifact is built with verified production `YANJI_LICENSE_KEY_RING` and the install/data-preservation path is established. The old local release APK inspected is `1.11.29 / 8038`, so it is not a valid restore candidate. Its signer also differs from the installed Debug signer. The production release trust-anchor remains BLOCKED in the repository's prior audit; no test key, placeholder key or old release artifact may be used. No uninstall was performed.


## 179. 2026-12-04 Stage 7 CandidateEvidence provenance preservation

- **Task / Owner:** `AI-CANDIDATE-EVIDENCE-PROVENANCE-20261204`. Remote owns the CandidateEvidence model fields, focused tests, task card, DEP5/Fork inventory, ledger, PR and cloud CI. Local owns Find N2 device TRACE only. No Integration/Architecture role is introduced.
- **Baseline:** clean branch `feat/ai-evidence-provenance-master-20261204` based on `master@b6f05c71147bc5eef86540ad7f11709478b6f5e9`, after PR #704 was merged. The code commit is `289ce870226385d9379e52b4e78b9b13fe27cbe8`, cherry-picked from the earlier `a5e5107` worktree without bringing any parent diff.
- **Implementation:** add nullable `CandidateEvidence.sourceVersion` and `CandidateEvidence.verificationStatus` (legacy default `UNKNOWN`). `copyWith()` preserves these provenance fields exactly and only rewrites request-local evidence/query IDs; it does not expose arbitrary provenance overrides. A later source mapper must set provenance only from an actual local source record.
- **Safety boundary:** no vector query/recall callsite, mapper, CandidateEvidence factory for vector hits, source verification upgrade, AssistantKnowledgeContext, default ranking, source caps, UI, DB schema or runtime behavior is changed in this batch. The future vector mapper remains a separate bounded task validating active generation, sourceVersion, chunk identity/contentHash and local backlinks before evidence construction.
- **Local verification on the clean master-based worktree:** `flutter pub get --enforce-lockfile` PASS; verified Linux x64 sqlite3 3.5.2 hook asset cache PASS (1,801,592 bytes; SHA-256 `b17729184e5a2818055ecbddd5ed6642521bfe6e56aafa472330e483c0e2e0d2`; normal hook output status `success`); `dart format --output=none --set-exit-if-changed` PASS; targeted `flutter analyze lib/models/ai_evidence.dart test/ai_evidence_provenance_test.dart` PASS with no issues; `ai_evidence_provenance_test.dart` PASS 3/3; `multi_source_evidence_pipeline_test.dart` PASS 7/7; `assistant_provenance_integration_test.dart` PASS 1/1; `git diff --check` PASS.
- **Device boundary:** PR #704 now records Find N2 Stage 5 Local Embedding OBSERVED/PASS 6/6. This DTO contract does not claim a new device run and does not validate the future vector-to-evidence mapper, Local Reranker, E4B or Cloud paths.
- **Acceptance:** exact final PR HEAD must pass Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License. After merge, verify master Push CI. UNKNOWN remains UNKNOWN for every source whose real verification state is not provided.


## 180. 2026-12-04 Stage 7 Batch 7 CandidateEvidence provenance mapper

- **Task / Owner:** `AI-EMBEDDING-CANDIDATE-EVIDENCE-MAPPER-20261204`. Remote owns the mapper, shared source-snapshot hash contract, automated tests, task cards, shared ledger, DEP5/Fork inventory, PR and CI. Local owns device execution only. No third role is introduced.
- **Base:** `master@7586851012142863ed4399fc67929b7be6a9b384`, which already includes PR #704's Stage 5 device evidence and PR #705's CandidateEvidence `sourceVersion` / `verificationStatus` fields. The earlier local provenance-only branch is superseded by merged #705 and will not be submitted again.
- **Implementation:** `AiEmbeddingCandidateEvidenceMapper` projects only ranked hits from one exact ACTIVE snapshot. It validates the current full source-inventory hash, sourceVersion, chunkingVersion, chunk identity, exact source substring, contentHash, record metadata/vector shape, rank score, and local asset/Guji backlink. Any mismatch rejects the whole mapping; no hit is silently dropped or assigned fabricated provenance.
- **DTO semantics:** mapped candidates use `retrievalMethod=AI_EMBEDDING_VECTOR` and `matchBasis=EMBEDDING_SIMILARITY`, preserve the cosine result order, carry the exact sourceVersion and locator, and leave `verificationStatus=UNKNOWN` because the current ClassicSourceCatalog has no explicit verification field. Cosine similarity is not exposed as confidence.
- **Shared hash contract:** `computeAiEmbeddingSourceSnapshotHash()` in the existing source/chunker module is the single deterministic source-inventory hash implementation used by both generation build and current-source mapping. Source enumeration order is canonicalized and duplicate source IDs fail closed; Mapper depends on the source contract, not on Builder orchestration.
- **Safety boundary:** no App query call site, query Embedding invocation, AssistantKnowledgeContext/default retrieval wiring, `SourceAwareLegacyEvidenceRanker` policy, schema/migration, UI, Provider, Reranker or score threshold is changed. `AI_EMBEDDING_VECTOR` remains unsupported by the legacy ranker until a separate policy/integration task; this mapper must not yet be fed into that pipeline.
- **Device evidence:** Stage 5 Local Embedding engine is OBSERVED / PASS 6/6 on test source `70a28d7f...`, documented in `docs/evidence/find-n2-embedding-trace-20261204.md` and merged by #704. That trace does not exercise this mapper, the production query path, an index generation, E4B or Local Reranker. Local Reranker remains LOCAL ONLY / MISSING / UNKNOWN.
- **Release boundary:** no uninstall/install or package replacement is attempted. The connected Windows session confirms `D:\release-key.jks` and `android/key.properties` exist, but `YANJI_LICENSE_KEY_RING` is not present in the session environment; file presence alone does not attest the production trust anchor, signing identity or a current matching Release artifact. Keep Debug installed until the required production inputs and data-preservation path are verified.
- **Acceptance:** exact final PR HEAD must pass Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License. After merge, verify master Push CI. The mapper code itself has no new Find N2 runtime claim.


## 181. 2026-12-04 Stage 7 Batch 8 Cloud Embedding vector query orchestration

- **Task / Owner:** `AI-CLOUD-EMBEDDING-VECTOR-RETRIEVAL-20261204`. Remote owns the Cloud query service, focused tests, task card, ledger, DEP5/Fork inventory, PR and CI. Local owns Find N2 device execution only. No third role is introduced.
- **Base:** `master@b2ac7710bcdd4e1c4bd0f74da22c948aab53a77e`, after Stage 7 Batch 7 mapper PR #707 merged. The code commit `e51e022051abe59f1cb878120079be885125a125` was cherry-picked alone onto the new master-based branch, producing `c4f480d608065dc4ea6369285e2dc923d71672d6`. The clean diff is three files, 802 additions, with no Batch 7 parent diff duplicated.
- **Implementation:** `AiCloudEmbeddingVectorRetrievalService` composes explicit `taskKey=embedding` selection, the current ACTIVE generation, complete local source catalog, canonical source snapshot hash, deterministic chunking, injected exact TokenCounter, existing Cloud consent/Gateway invocation, exact response model-space validation, cosine ranking and Batch 7 CandidateEvidence mapping.
- **Privacy and failure semantics:** only the query text is sent under `AiCloudEmbeddingDataScope.userText`; source/chunk text remains local. Missing active generation returns MISSING without a dispatch. Stale source inventory, model/tokenizer/chunking mismatch, query token overflow, missing provider model identity, response shape/dimension/normalization mismatch, non-finite output, or consent/Gateway failure refuses the query. No Local/Cloud/provider automatic fallback, silent retry or default retrieval route is introduced.
- **Test coverage:** targeted tests cover query-only dispatch and model pinning, no active generation, model-space mismatch, stale source inventory, tokenizer mismatch and input overflow, explicit Local selection rejection, provider model identity, response count/dimension/normalization/non-finite vector and consent/Gateway failure propagation. `git diff --check` passed before commit; the connected Windows environment has no Flutter/Dart CLI, so no local Dart test/analyzer result is claimed.
- **Explicit exclusion:** no production App call site or `AssistantKnowledgeContext`/Core-2 wiring, no UI/schema/ranker/fusion threshold, and no Reranker invocation. Stage 5 Local Embedding is OBSERVED/PASS 6/6 on its bound engine trace; this Cloud query orchestration has no Find N2 query-path result. Local Reranker remains MISSING/UNKNOWN.
- **Acceptance:** all five required gates must report SUCCESS on the exact final PR HEAD. After merge, verify master Push CI. Query-path device validation remains separate and must not be inferred from the Stage 5 Local Embedding TRACE.


## 183. 2026-12-05 Stage 7 Batch 9 hybrid evidence ranking policy

- **Task / Owner:** `AI-HYBRID-EVIDENCE-RANKING-POLICY-20261204`. Remote owns policy, tests, task card, DEP5/Fork inventory, ledger, PR and CI. Local owns Find N2 device TRACE only. No third role.
- **Baseline:** clean `master@9cd33b8b525d13ebef044d9e96cab54772c63445` after PR #708. The original policy commit was cherry-picked alone onto the new branch; no stale mapper/Cloud query parent tree is included.
- **Implementation:** no-vector requests return the exact existing `SourceAwareLegacyEvidenceRanker` result. Mixed requests carry legacy KEEP/DROP reasons forward and preserve the original combined order plus already-ranked vector order. Vector candidates require exact `AI_EMBEDDING_VECTOR`/`EMBEDDING_SIMILARITY`, App-data identity, sourceVersion, chunkId, backlink and verification state. Exact duplicate `(sourceId, sourceVersion, chunkId)` records drop once; conflicting provenance fails closed. No score fusion, threshold, confidence inference or verification promotion.
- **Tests:** 331 lines of focused tests cover legacy-only equivalence, mixed ordering, vector order, duplicate/conflicting chunk identity, metadata validation, unknown methods and duplicate evidence IDs. Exact final HEAD requires all five CI gates. No local Flutter/Dart CLI is available in the connected Windows session, so no local Dart test/analyzer result is claimed.
- **Boundary:** policy remains unregistered in `AssistantKnowledgeContextBuilder`; production App callsite integration is a separate batch. Stage 5 Local Embedding is OBSERVED / PASS 6/6 on its separately bound device evidence; this policy has no device PASS.


## 184. 2026-12-05 Stage 7 Batch 10 Cloud Embedding App/Core-2 retrieval wiring

- **Task / Owner:** `AI-CLOUD-EMBEDDING-APP-RETRIEVAL-20261205`. Remote owns App/Core-2 production callsite, service composition, automated tests, task card, shared ledger, DEP5/Fork inventory, PR and cloud CI. Local owns Find N2 device execution and raw TRACE only. No Integration or Architecture actor is introduced.
- **Base:** `master@2c100f1244a04ddc817d9888758ea88c1eae5997`. Dedicated branch: `feat/ai-stage7-cloud-embedding-context-20261205`.
- **Code commits:** `8cde8019cf2dc64e9be6b0e92b2106658e027830` — `feat(ai): wire explicit cloud embedding into app retrieval`; remote correction `86bc6f82f688127005c8a8d0a0d36624db3852b9` — `fix(ai): correct cloud embedding retrieval analysis errors`.
- **Implementation:** adds `AiCloudEmbeddingAppRetrieval` to compose the existing persisted Embedding TaskSelection, exact cl100k counter, current `AiRuntimeAccessCoordinator`, Credential Vault, Gateway, OpenAI-compatible Embedding adapter, existing userText consent and ACTIVE-generation vector query. `local_ai_interview_screen.dart` connects the service only for TCM retrieval turns; `assistant_knowledge_context.dart` combines returned CandidateEvidence using the existing Stage 7 hybrid ranking policy.
- **Routing and privacy:** no Embedding TaskSelection or explicit `deterministic_unconfigured` keeps existing deterministic retrieval. Explicit Local selection is rejected and never sent to Cloud. Configured Cloud calls are rechecked by the existing coordinator/Gateway; this task creates no parallel authorization system. Only current user-authored turn text is the Cloud Embedding query; earlier conversation context stays App-local and attachments/tool output/source excerpts/local paths/conversation IDs are not included in this payload.
- **Failure semantics:** a valid ACTIVE index with zero vector matches is a normal empty result and preserves the legacy context. An explicitly configured but unavailable index, incomplete/unknown batch, stale model/tokenizer binding, Gateway/credential/consent failure or response identity mismatch remains an explicit retrieval failure; it is not reported as a successful deterministic fallback. Candidate sourceVersion, local backlink and verification status are preserved; cosine similarity does not promote `UNKNOWN`.
- **Files:** new `lib/services/ai_cloud_embedding_app_retrieval.dart`, `lib/services/ai_cl100k_embedding_token_counter.dart`, their focused tests and `docs/tasks/AI-CLOUD-EMBEDDING-APP-RETRIEVAL-20261205.md`; updates to `local_ai_interview_screen.dart`, `assistant_knowledge_context.dart`, knowledge-context and interview widget tests, plus Fork inventory/DEP5.
- **Local checks:** `git show --check HEAD` PASS. `python tool/check_fork_license_inventory.py` PASS after setting `PYTHONUTF8=1`: 1,150 changed paths, 985 added, 165 modified, 15 deleted; 626 Fork-commercial candidates, exact DEP5 path/expression coverage. The connected Windows session has no Flutter/Dart CLI in PATH or the checked SDK locations; no local Dart format/analyze/widget/unit test result is claimed.
- **Cloud acceptance:** PR [#715](https://github.com/just2512/nihaixia-app/pull/715) is open on `feat/ai-stage7-cloud-embedding-context-20261205`, base `master@2c100f1244a04ddc817d9888758ea88c1eae5997`. Initial HEAD `cf1a9f99710ea76a0cabb8118e5f76c46f6f50c0` failed static analysis due three compile defects; remote commit `86bc6f82...` fixes those errors and Branch validation reports `No issues found!`, but its changed-test job found two widget regressions: the first query lacked a registered TCM cue in that test fixture; the second used a literal `??` Tooltip and placeholder query strings. Fork License is SUCCESS; Flutter regression remains IN_PROGRESS at the last poll. Those results apply only to `86bc6f...`. The current restack worktree is based on that exact remote HEAD and corrects both Widget tests while adding the Cloud-only fail-closed behavior; all five gates must rerun on the subsequent exact PR HEAD. After merge, verify master Push CI on the actual merge SHA.
- **Device boundary:** no new Find N2 call or TRACE is claimed. Cloud retrieval/App wiring is not Local Embedding runtime/device evidence; Local Embedding/Reranker and E4B states remain independently bound to their existing evidence and any unmeasured result remains LOCAL ONLY / MISSING / UNKNOWN.
- **Settings boundary:** the requested AI entry interaction is already present on this base: no valid `ai_access` prevents enabling; an authorized enable is immediate; both Local/Cloud configuration panels are hidden while AI is off; closing AI keeps Provider/Model/Local asset records. Existing `settings_screen_editorial_test.dart` covers these persistence and visibility behaviors. This Stage 7 batch does not create a second settings authorization path or alter the UI.
- **Current restack correction:** retains the remote exception-code/type fixes and metadata-only snapshot contract; corrects the TCM cue and follow-up query fixture and the send-button Tooltip; tags configured Cloud Embedding transport and mixed-context failures, stops the current answer with a visible failure response in automatic/learning/consultation/tools modes, and does not invoke the generation model or switch to deterministic retrieval. Unconfigured Cloud retains the existing deterministic path. No tests were deleted, skipped or loosened.


## 185. 2026-12-05 Stage 3 Cloud Text App runtime composition and Local no-fallback regression

- **Task / Owner:** `AI-CLOUD-TEXT-APP-RUNTIME-COMPOSITION-20261205`. Remote owns composition, focused tests, task card, DEP5/Fork inventory, ledger, PR and CI. Local owns Find N2 device execution only. No third role.
- **Base:** `master@fa05811a7e8b01839b526b212fe48d82e60f8e75`. Dedicated branch: `test/ai-cloud-text-explicit-local-no-fallback-20261205`.
- **Code:** adds `AiCloudReasoningAppRuntime` composition using the existing `AiRuntimeAccessCoordinator`, task resolver, credential vault, Provider-bound consent, Gateway, text Dispatcher and Invocation service. No parallel authorization, consent, credential or routing system is introduced.
- **Regression:** adds an explicit Local text-selection test asserting no Cloud runtime is created, no credential is read and no HTTP dispatch occurs. The first exact-HEAD CI run exposed a missing positive context-window value in this test fixture (`AI_MODEL_CONTEXT_WINDOW_INVALID`); the fixture now supplies the required context window and output-token limits, and all gates are rerun on the new SHA. The next run then showed the fixture also needed a registered `legacy_native` asset and matching fingerprint; the test now seeds that exact metadata before saving the Local config. Existing tests cover Responses exact input-token preflight, Chat Completions `TOKEN_BUDGET_UNKNOWN` before network, AI-switch denial before vault reads, and absent selection.
- **Boundary:** explicit Cloud remains Provider/Model pinned; attachments and tool/action proposals remain rejected; no Local fallback, alternate Provider, retry or replay. Production `LocalAiInterviewScreen` callsite remains a separate Stage 3 follow-up and is not claimed complete here.
- **Execution:** no local Flutter/Dart result is claimed. The focused suite and all five required CI gates must pass on the exact final PR HEAD. After merge, verify Flutter and Fork License Push CI on the actual merge SHA. Find N2 acceptance remains separate.

## 186. 2026-12-05 Stage 3 Cloud Text production Assistant callsite

- Task: `AI-CLOUD-TEXT-ASSISTANT-CALLSITE-20261205`; owner Remote for code/CI, Local for later Find N2 device TRACE.
- Base synchronized to `master@f18cfa0653a0aa9497b16c1e83a50145a633be95` after Cloud Audio WAV runtime merge #778.
- Production: persisted explicit `textReasoning` selection routes to existing Cloud reasoning runtime/Gateway; Local or no Cloud selection retains the Local path. Uses the existing `AiRuntimeAccessCoordinator`, `ai_access`, Provider-bound consent, Credential Vault, token preflight and strict response decoder.
- Boundary: Cloud text does not depend on Native E4B status, does not send image/audio attachments, does not execute tool/action proposals, and has no automatic Local fallback, alternate Provider, retry or replay. Ambiguous outcomes remain UNKNOWN. Existing Assistant reasoning-turn ledger stores terminal state.
- Tests: existing Local Assistant, history, tool handoff and contextual-entry regressions pin Local explicitly; one focused Widget test verifies Cloud callsite with zero Native status/inference calls.
- Previous exact HEAD `3de89c9a182b3e553ab74414131fdfa16ce29f72` passed all five §15 gates. Those results are historical and do not transfer after synchronization; all five gates must rerun on the new exact HEAD.
- Live Provider E2E: manual-only Text workflow exists; no live request has been executed in this session. Status remains MISSING until the exact new target SHA completes real preflight + generation. No context-window Secret is required.
- Find N2 device acceptance remains LOCAL/MISSING and does not block Cloud CI.


## 187. 2026-12-07 Stage 4 Cloud Image live Provider E2E

- **Task / Owner:** `AI-CLOUD-IMAGE-LIVE-PROVIDER-E2E-20261207`. Remote owns harness, workflow, tests, license records, PR and CI. Local owns Find N2 device execution/TRACE only.
- **Base:** `master@a4702a256b2d3677521bf40da350f82c2d5cdd66`; independent branch `test/cloud-image-live-provider-e2e-20261207`.
- **Defect:** the existing manual `task=image` job invoked `test/ai_openai_responses_image_adapter_test.dart`, a mocked adapter unit suite, rather than a real Provider call. A green run therefore could not establish live image Provider compatibility.
- **Code:** adds `tool/provider_e2e/cloud_image_provider_live_e2e_test.dart` and `tool/run_cloud_image_provider_live_e2e.ps1`; updates the manual workflow to execute that harness. It composes the existing `AiCloudImageAppRuntime`, existing access coordinator, Provider consent, Credential Vault and Gateway. It sends a synthetic 1x1 PNG, performs exactly one `/responses/input_tokens` preflight and one `/responses` generation, and records only endpoint/method metadata.
- **Context window:** model config uses `contextWindowTokens: null`; only HTTPS Base URL, API Key and Model ID are required. No context-window Secret or max-output Secret is read.
- **Tests / CI:** no local test is claimed. Exact-HEAD five-gate CI is pending. Live Provider execution remains MISSING until explicit workflow dispatch with `task=image`, confirmation `yes`, and exact target SHA.
- **Boundary:** no new Provider, Gateway, Vault, consent, authorization or fallback system; no user image; no default regression network request. Find N2 remains separate Local acceptance.

## 188. 2026-12-07 Stage 5 Local Embedding branch synchronization

- PR #722 restacks its Local Native importer/runtime, resource lifecycle, exact SentencePiece tokenizer and Gateway adapter onto current `master@21cd5753ba55c099ef8e592d1d84cebbeab12deb` after PR #782 merged.
- The 26-path Stage 5 diff is preserved. Four shared metadata files are merged with the concurrent Stage 3/4 records; no production Dart/Native implementation path was overwritten.
- Historical predecessor SHA CI PASS is not inherited. All five §15 gates rerun on the synchronized HEAD.
- Find N2 final App-path TRACE, default retrieval/index activation and Local Reranker remain MISSING/UNKNOWN.

### Stage 5 implementation and tokenizer evidence

- Original implementation baseline: master@22068975d3ca6302a2096644d670229d0e794108; original implementation evidence is retained below, and the code is replayed onto the current master baseline above.
- PR: #722, branch feat/ai-stage5-local-embedding-production-20261205; previous PR HEAD fd6428d065158bf49ce81228284a789c0d9f8548 had all four code CI jobs and Fork License gate SUCCESS. Those results do not transfer to the new commit.
- Local implementation commit: e818fa2e589331175730e25e3f3c7f3196f07264. It pins the embedded tokenizer offset/length/SHA, adds the Native authorized tokenizer-byte read, integrates the exact SentencePiece counter into the default Local Embedding Gateway adapter, and adds reference ID/count, Unicode, special-token, mismatch and actual Gateway-call tests.
- Model/tokenizer identity: model SHA-256 2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb; tokenizer SHA-256 e594c8a90eb08d8bda498ff4747977dc827ae0c3c56b5c0d41a605a22d02ef03, offset 32768, length 4689013. The test fixture is third-party excluded material and is not classified as Fork-owned code.
- License inventory reconciliation after master synchronization passed locally: 1177 changed paths, 15 deletions, exact DEP5 path/SPDX coverage. This does not substitute for the required cloud Fork License CI job.
- Local Windows environment lacks Flutter, Dart, JDK and Gradle commands. No local Flutter/JVM tests are recorded as PASS. Exact final PR HEAD code jobs and PR required gate are pending. Keep TOKEN_BUDGET_UNKNOWN fail-closed for missing/corrupt bytes and version mismatch until exact-HEAD tests are green.
- Find N2 TRACE, vector-quality A/B, retrieval activation and Local Reranker remain MISSING/UNKNOWN; emulator/desktop/CI cannot upgrade device status.
- Remote Stage 3: #720 remains Draft. The latest observed code CI jobs are SUCCESS, but the live Provider E2E has not run because the connected machine has none of the four required YANJI_CLOUD_TEXT_E2E_* variables. Do not mark E2E PASS or merge #720 without a real compatible Provider call.
- Remote Stage 4: #723 remains Draft. Its latest observed four code CI jobs are SUCCESS, but Assistant image callsite work remains behind the shared Assistant Screen owner boundary until #720 is integrated. No image Provider E2E or Find N2 claim is implied.
- Next: finish exact-current-HEAD CI after the latest synchronization; fix only evidence-backed failures. In parallel, preserve #720 live E2E as MISSING and keep #723 isolated until the Assistant Screen is released.


## 189. 2026-12-07 Stage 3 Cloud Text live Provider workflow repair

- **Task:** `AI-CLOUD-TEXT-PROVIDER-LIVE-E2E-WORKFLOW-20261206`; Remote owns the manual workflow, harness, task card, Fork License inventory, PR and CI. Local owns later Find N2 device TRACE only.
- **Base:** `master@2fa1625158f332171d613fcd561d2ed16d8c7e9b`; branch `fix/cloud-text-provider-live-e2e-harness-20261207`.
- **Defect:** the existing Text job referenced a missing PowerShell runner and missing Dart harness, and omitted the required `YANJI_CLOUD_TEXT_E2E_CONTEXT_WINDOW_TOKENS` Secret. It therefore could not create a valid Text ModelConfig or execute the documented preflight/generation contract.
- **Correction:** add a manual-only synthetic text harness that composes the existing `AiCloudReasoningAppRuntime`, existing Coordinator/Gateway/Vault/Provider consent and strict Response v1 decoder. It sends one synthetic request, expects exactly one `/responses/input_tokens` and one `/responses` POST, and retains endpoint/method metadata only. The workflow passes the exact context-window Secret.
- **Secret boundary:** the live task jobs run only when manually dispatched from `master` by the repository owner; the exact target SHA must be an existing commit already merged to master before checkout. PR regression never receives Provider Secrets. No real Provider E2E result is implied by this code PR.
- **Scope boundary:** no Provider/Gateway/Vault/consent architecture is duplicated; no UI, Image or Audio functionality is added. Cloud Text live E2E remains MISSING until the explicit manual run is successful.
- **Acceptance:** exact final HEAD five §15 gates must pass; merge then verify Push CI. Record the manual run URL and exact tested SHA separately; absent/failed manual execution remains MISSING/UNKNOWN.

## 190. 2026-12-07 Stage 5 Local Embedding → Stage 7 App retrieval integration

- **Task / Owner:** `AI-LOCAL-EMBEDDING-ASSISTANT-RETRIEVAL-20261207`; Remote owns the existing Builder/Vector/App integration, focused tests, existing Stage 7 task-card extension, PR and CI. Local owns Find N2 device execution and raw TRACE only.
- **Base:** `master@37623442a93d4f9ad1b4305580a946f78441ccc3`, after PR #787 merged. PR #788 is restacked as one independent commit on the latest master; it does not carry prior PR #787/shared-file history.
- **Production path:** explicit persisted Local Embedding selection uses the existing `AiLocalEmbeddingGatewayAdapter`, exact `AiLocalEmbeddingGemmaSentencePieceTokenCounter`, current `AiTaskModelResolver` and the single `AiModelGateway`. It does not create a second Gateway, Native queue, entitlement system, Provider, credential or vector store.
- **Index generation:** the existing `AiEmbeddingIndexBuildService` supports the explicit Local adapter alongside the existing Cloud path. Local model config, installed asset ID/SHA, revision, tokenizer ID/revision, dimension, normalization, input limit and batch limit are pinned and revalidated before create/seal/activate. The exact SentencePiece counter counts the final document input prefix; Local response identity, vector count/dimension, finiteness and L2 normalization are validated. The same `AiVectorIndexStore` generation lifecycle is used; failed/stale builds do not replace the previous ACTIVE generation.
- **Assistant query:** the existing `AiCloudEmbeddingVectorRetrievalService` and `AiCloudEmbeddingAppRetrieval` are extended for Local rather than duplicated. The exact query prefix is SentencePiece-counted; the ACTIVE generation must match Local model space and current source snapshot. A missing/stale generation is built from the existing classic source catalog, then the Local query vector passes the same cosine search and CandidateEvidence mapper. Original source identity/backlink and verification status are retained; vector similarity never promotes `UNKNOWN`.
- **Routing/failure:** no task selection or explicit `deterministic_unconfigured` leaves the exact legacy deterministic retrieval route unchanged. An explicit Local selection checks the existing Native `canUseAi` gate and never falls back to Cloud. Local selection, model/asset/tokenizer, index or inference failure stops the current answer with a runtime-neutral Embedding retrieval failure. No Cloud credential, HTTP request or Provider consent is used by the Local branch.
- **Code/test scope:** modifies the existing Stage 7 Builder, vector retrieval, App retrieval and Assistant Screen; tests cover Local generation activation, exact query-purpose input, Cloud-not-called behavior, source provenance/UNKNOWN preservation, App index ensure and failure-stop semantics. The existing task card `docs/tasks/AI-EMBEDDING-INDEX-BUILD-20261204.md` records this Stage 5→7 integration contract. No DB migration, settings UI, Provider/Vault/Gateway duplication, image/audio entry or new user-facing feature is introduced.
- **CI:** all five §15 gates must report SUCCESS on this restacked exact HEAD. No predecessor SHA result transfers. After merge, verify Push CI against the actual merge SHA.
- **Device boundary:** Find N2 final App-path Local Embedding TRACE, model/asset hash, repeated-call resource behavior, first-use index-build latency and query latency remain LOCAL ONLY / MISSING / UNKNOWN. The existing adapter releases the Native Embedding runtime lease after each Gateway invocation; the index builder batches according to the selected model's configured limit. No Find N2 performance or usability claim is made from CI.
- **Non-goal:** Local Reranker remains MISSING / UNKNOWN. No image/audio implementation, UI, automatic Cloud fallback, or alternative ranking path is added.

## 191. 2026-12-08 Stage 8 Local Embedding import UI

- **Task / Owner:** AI-MODEL-SETTINGS-UI-20261129 的 Local Embedding 导入入口 slice；Remote owns existing Settings UI, one focused Widget regression, task-card/ledger updates, PR and CI. Local owns Find N2 file-picker/import and final App-path TRACE only.
- **Base:** master@148f626b96bc4b89a52e820335a35341d4e40b50 (post-#788 merge); branch feat/settings-local-embedding-import-ui-20261208.
- **Production code:** Settings reuses the existing LocalAiEmbeddingAssetImportService, LocalAiService.importEmbeddingModel, Native ai_access gate, and AiModelConfigRepository.saveLocalAsset. Android UI opens the existing system document picker for the one pinned EmbeddingGemma 2 Text 270M asset. No new Provider, Gateway, runtime, database, model discovery, or storage path.
- **Input contract:** the user must explicitly enter maxInputTokens. UI does not use a test fixture as a hidden default or estimate tokens from characters. The existing Native importer inspects LiteRT-LM metadata and rejects any length outside the selected model's compiled input signatures before committing the verified file.
- **Result semantics:** a returned/registered asset proves only importer metadata and hash checks completed. The UI does not show the model as runtime-ready; actual inference, integrated Assistant workflow, and Find N2 app-path evidence remain separate.
- **Scope boundary:** Local Reranker import remains MISSING; no new image/audio task, cloud fallback, model discovery, or settings architecture is introduced. Existing E4B controls remain unchanged.
- **Focused regression:** the existing Settings Widget test verifies blank input is rejected before Native invocation, the explicit input limit is passed to the existing channel, and the returned asset is saved through the existing repository. No new DB migration or production file path is introduced.
- **Acceptance:** exact PR HEAD §15 code gates and Fork License must report SUCCESS. Post-merge Push CI must be polled against the merge SHA. Find N2 file-picker/import and final Local Embedding App-path TRACE remain LOCAL ONLY / MISSING until Local captures device output.

## 192. 2026-12-08 Local Embedding import-to-ModelConfig correction

- The first #789 HEAD exposed the file import and persisted `AiLocalModelAsset`, but audit against `AiTaskModelResolver` showed the user-facing TaskSelection consumes `AiModelConfig`; asset-only persistence was not a selectable model closure.
- The import success path now creates a Local Embedding `AiModelConfig` from that exact verified asset through the existing repository. Fingerprint, revision, tokenizer identity, max input, dimension, normalization and batch bound are copied from the persisted asset, then repository validation checks the relationship.
- No automatic Embedding TaskSelection is written. The user must explicitly choose the new Local model in the Embedding task slot; deterministic-unconfigured state is preserved otherwise.
- The exact-head Widget regression now verifies asset + ModelConfig persistence and verifies the task-selection row remains absent. This is a focused extension of the existing import flow, not a new model registry or UI.
- PR #789 first exact HEAD Branch validation failed only on missing Flutter foundation imports for `defaultTargetPlatform` and `debugDefaultTargetPlatformOverride`; both imports are corrected in the next exact HEAD. Re-run all required gates on the new SHA; no prior result transfers.


## 193. 2026-12-08 Stage 4 Cloud Image/Audio Assistant attachment dispatch

- **Task / Owner:** complete the existing Stage 4 Image/Audio Assistant attachment callsite; Remote owns the existing Assistant screen integration, focused Widget regressions, task-card/ledger records, PR and CI. Local owns Find N2 device execution and raw TRACE only.
- **Base:** synchronized with the latest master after PR #789 at `master@75cc57c68c5b7466b3f1cc412b4ab352fa2e0927`; branch `feat/assistant-cloud-media-attachments-20261208`.
- **Production path:** ordinary Assistant attachments resolve Image and Audio task selections independently and dispatch only an explicitly selected Cloud task through the existing `AiCloudImageAppRuntime` / `AiCloudAudioAppRuntime`. Matching Cloud media routes do not depend on Local E4B readiness; ordinary text retains its own readiness rules. Camera/image and recorder actions remain task-specific.
- **Readiness isolation:** Image/Audio TaskSelection reads run as independent parallel refresh work; they do not delay the existing Text selection or Local `getStatus()` path. A media-configuration read failure cannot disable ordinary Text/Local readiness; the send path re-reads the selected media task and fails closed before dispatch.
- **Test-only database isolation:** `test/flutter_test_config.dart` defaults persisted Cloud Media and Embedding selections to unconfigured for unrelated Widget suites, avoiding background SQLite reads in fake-async tests. The two media route tests use per-widget selection resolvers, and Embedding-specific tests inject `testCloudEmbeddingRetrieval`; explicit injections take precedence. This only controls Widget test setup and does not change production selection behavior.
- **Cloud Audio composer:** a selected, ready Cloud Audio attachment keeps the composer editable when Local Text is unavailable, allowing the user to clear incompatible typed text before sending the WAV-only request. Image and Audio readiness use their respective dispatcher test seams rather than treating the other task's injected dispatcher as authorization.
- **Media send gate:** the shared send path permits a selected, ready Cloud Image/Audio attachment even when Local Text is not ready; ordinary text still requires its own Text/Local readiness. The Image Widget fixture meets the production minimum 480 px short-edge validation rather than weakening that validation.
- **Test isolation:** the Assistant Widget suite's default Local-path fixture explicitly resolves Cloud Media and Embedding as unconfigured, matching its existing Cloud Text fixture; the Cloud media tests inject the media-selection resolver and Embedding integration tests inject the retrieval service. These test-only defaults do not change production selection behavior.
- **Payload boundary:** Image sends only current-turn prompt, selected image bytes and detected JPEG/PNG/WebP MIME. Audio sends only the completed WAV bytes; a non-empty typed prompt is rejected because the existing Audio request DTO has no prompt field. Structured TCM attachment restrictions remain unchanged.
- **Reuse / failure:** shared `ai_access`, AI preference, Credential Vault, Provider/model resolution, consent, Gateway, transport and token-budget enforcement remain the only execution path. No new Provider, Runtime, consent store, schema, fallback, retry or replay is added.
- **Focused regressions:** Assistant Widget coverage checks Cloud Image byte/prompt dispatch while Local E4B is not ready, and Cloud Audio prompt rejection followed by WAV-only dispatch. The Audio Widget test uses the existing `tester.runAsync` pattern for temporary-file I/O to avoid blocking Flutter's fake-async test zone.
- **Acceptance:** previous PR #790 HEAD failed Branch Validation and Flutter regression; those results are historical. All five §15 gates must report SUCCESS on the synchronized exact HEAD before merge. Live Image/Audio Provider E2E remains MISSING until the manual workflow succeeds on the exact merged target SHA. Find N2 device TRACE remains LOCAL ONLY / MISSING / UNKNOWN and is not inferred from cloud CI.

## 194. 2026-12-08 Stage 7 Embedding missing-coordinator fail-closed correction (restacked)

- **Task / Owner:** `AI-EMBEDDING-ACCESS-COORDINATOR-FAIL-CLOSED-20261208`; Remote owns the existing App retrieval service correction, focused regression, task card, license inventory, ledger, PR and CI. Local owns Find N2 device evidence only; this task does not add or change Native runtime behavior.
- **Base:** `master@927671982ccd438337e79ab335d9b7af2d1a734c` (post-#790). Restacked branch: `fix/cloud-embedding-missing-access-coordinator-restack-20261208`.
- **Production correction:** the existing App retrieval service reads the non-secret persisted Embedding TaskSelection before checking for the shared Access Coordinator. Missing selection or explicit deterministic-unconfigured continues the exact legacy path; an explicit Local/Cloud selection with a missing coordinator returns `AI_RUNTIME_ACCESS_COORDINATOR_UNAVAILABLE` before ModelConfig, Vault, tokenizer, transport or Provider access.
- **Reuse:** no new authorization, Provider, Gateway, Vault, Runtime, database schema, Settings UI or fallback is introduced. Existing `AiRuntimeAccessCoordinator` and `AiModelGateway` remain the only authorization/call path.
- **Regression:** focused service tests cover absent/deterministic selection and explicit Local/Cloud selection with a missing coordinator; the fake repository verifies ModelConfig is not read on the fail-closed path. #790's merged Widget test default keeps unrelated Assistant fake-async suites off the persisted Embedding lookup unless they explicitly inject the retrieval path.
- **Acceptance:** exact restacked HEAD must pass all five §15 gates. Previous #791 HEAD results do not transfer. After merge, verify master Push CI at the actual merge SHA. Find N2 behavior remains separately bound and is not changed by this Cloud/App correction.


## 195. 2026-12-08 Stage 9 Cloud Reranker App-path live Provider E2E (clean restack)

- **Task / Owner:** `AI-CLOUD-RERANKER-APP-LIVE-PROVIDER-E2E-20261208`; Remote owns the existing App integration seams, focused test, manual Provider harness/runner, task card, license records, ledger, PR and cloud CI. Local owns Find N2 device TRACE only.
- **Base:** clean branch `test/cloud-reranker-app-live-provider-e2e-restack-20261208` created from `master@a3587cb3b0fb37eb01d2731aacc34139e6b8b3f6`, after PR #792 merged as `a3587cb3b0fb37eb01d2731aacc34139e6b8b3f6`. Original PR #793 head `9bdc9464769f0105f2ce813ecdc5028e42c65ff1` had four code gates SUCCESS; Fork License failed because four new paths were missing from DEP5/inventory. Those results are historical and do not transfer to this restacked HEAD.
- **Scope:** retain the existing Cloud Reranker App runtime and add only injectable Vault/HTTP seams, one no-network App integration regression, the manual-only real Provider harness and its runner. Four Fork-authored paths are registered in DEP5 and both inventories. No new Provider, Gateway, authorization, consent store, credential store, schema, fallback, retry or replay is added.
- **Live boundary:** the harness sends exactly one HTTPS `POST /rerank` using two synthetic CandidateEvidence inputs and records endpoint/method metadata only. Real Provider status remains MISSING until explicit manual dispatch from master succeeds on the exact already-merged target SHA.
- **Acceptance:** all five §15 gates must be SUCCESS on the new exact PR HEAD. After merge, verify Push CI on the actual merge SHA. Find N2 device acceptance remains separate and is not implied by this cloud harness.


## 196. 2026-12-08 Stage 6 Cloud Reranker missing-coordinator fail-closed correction (clean restack)

# AI-CLOUD-RERANKER-ACCESS-COORDINATOR-FAIL-CLOSED-20261208

> Status: production correction and focused regression committed; exact-head CI pending.
> Base: `master@a3587cb3b0fb37eb01d2731aacc34139e6b8b3f6`.
> Owner: Remote owns the Assistant callsite correction, focused Widget regression, task card, license/ledger records, PR and CI. Local owns Find N2 device evidence only.
> Plan: `docs/ai-local-cloud-model-development-plan.md` §8, §10, §14 Stage 6/9 and §15.

## Defect

`LocalAiInterviewScreen._cloudRerankerForTurn()` returned `null` immediately when `AiRuntimeAccessCoordinatorScope` was absent. That made an explicitly persisted Cloud Reranker selection indistinguishable from an absent or `deterministic_unconfigured` selection. The Knowledge Context Builder then retained deterministic order instead of failing the selected Cloud task closed.

## Correction

- Always call the existing `AiCloudRerankerAppIntegration.createIfConfigured()`, passing the nullable shared coordinator through.
- The existing factory reads the persisted task selection first; no selection or explicit deterministic mode remains unchanged.
- An explicit Cloud selection with no coordinator returns the existing `AI_RUNTIME_ACCESS_COORDINATOR_UNAVAILABLE` failure before opening Credential Vault, tokenizer, transport or Provider.
- No new authorization, Gateway, Provider, settings, database schema, fallback, retry or replay.

## Regression

One focused Assistant Widget test opts into persisted Reranker selection, writes a valid explicit Cloud selection, mounts the screen without an Access Coordinator scope, and asserts no answer generation occurs and the existing Reranker failure surface is shown. The fixture is removed in `finally`; no persistent user data or schema changes. Ordinary Assistant Widget suites use the existing global test setup to mark absent Reranker selection unconfigured and avoid new SQLite reads in fake-async tests.

## Acceptance

All five §15 gates must be SUCCESS on the exact final PR HEAD. After merge, verify Push CI on the actual merge SHA. Live Provider E2E and Find N2 device evidence remain separate statuses and are not implied by this correction.

- **Task / Owner:** `AI-CLOUD-RERANKER-ACCESS-COORDINATOR-FAIL-CLOSED-20261208`; Remote owns the existing Assistant callsite, focused Widget regression, task card, license records, ledger, PR and cloud CI. Local owns Find N2 device evidence only.
- **Base / PR:** `master@31d98fcc8942cb3d990527d274053f272f63b323`; PR [#795](https://github.com/just2512/nihaixia-app/pull/795), branch `fix/cloud-reranker-missing-access-coordinator-restack-20261208`.
- **Production correction:** an explicitly selected Cloud Reranker no longer disappears when the shared Access Coordinator scope is absent. The existing `AiCloudRerankerAppIntegration.createIfConfigured()` resolves the persisted selection and returns the existing fail-closed error before credential, tokenizer, transport or Provider access. No new Provider, Gateway, authorization, Runtime, schema, Settings UI, fallback or retry.
- **CI diagnosis / test correction:** exact HEAD `0ad1af95d52fddc785d03ebd9fbc40a7f0cce746` failed because the new Widget regression timed out after ten minutes. The test created and deleted its SQLite fixture directly inside Flutter fake-async; those fixture operations now run with `tester.runAsync`. This changes test scheduling only, not the production call path or assertion.
- **Exact-head CI diagnosis:** `b049159e78fb7fed1b1bf6dcb8ea086d208fb1c8` completed with Fork License and Android arm64/JVM SUCCESS; Flutter regression, Branch validation and PR required gate FAILED. The Widget regression first checked the failure UI before the SQLite-backed selection read completed; after adding the existing real-I/O polling helper, CI exposed the test fixture's default `record.AudioRecorder` construction (`MissingPluginException` on `com.llfbandit.record/messages`). The test now injects the existing `_NoopLocalAiAudioRecorder`; production code and assertions are unchanged.
- **Latest code HEAD:** the fake-recorder test-fixture correction is committed after `90c341c3efc52529511f27021c81c6c85f2505c1`; all five §15 gates must be evaluated on the exact final branch HEAD. No earlier SHA result transfers. Do not merge until all five are SUCCESS.
- **Parallel boundary:** Stage 8 model settings and Local Embedding import UI are already present on master; Stage 6 Cloud Embedding access correction is merged in #792; Stage 9 Cloud Reranker live-provider harness is merged in #794. Stage 4 Image/Audio live Provider jobs and runners are already present in the existing master workflow. Local Reranker runtime remains Local-owned; §14 does not authorize Remote to implement its Native runtime. No second Remote code branch was opened because no other independent, unblocked Remote production-code task is currently outstanding; a duplicate workflow or unrelated branch would expand scope.
- **Device / live-provider status:** Find N2 Local Reranker remains LOCAL ONLY / MISSING / UNKNOWN. Cloud Reranker real Provider execution remains MISSING until the explicit manual harness dispatch succeeds on the merged target SHA; CI and mock tests do not upgrade it.


## 197. 2026-12-08 Cloud Reranker App cancellation integration after latest master

- **Master baseline:** `master@e120f546a1362858846fd50c2580142a6853b163`, created by squash-merging PR #795.
- **PR #795:** merged as `e120f546a1362858846fd50c2580142a6853b163`. The explicit Cloud Reranker selection with missing Access Coordinator now reaches the existing integration factory and fails closed before credential, tokenizer, transport or Provider access. Its exact PR HEAD passed all five §15 gates.
- **PR #796:** its original four-commit branch was based on the pre-#795 master. Its five checks passed on that old HEAD, but GitHub rejected the merge after master advanced because required checks were expected on the updated merge base. It was closed as superseded; no code was merged from that stale branch.
- **PR #797:** clean restack on the new master; branch `fix/cloud-reranker-selection-cancel-restack-20261208`; current implementation changes only the existing Cloud Reranker App integration, its focused test and this task/ledger record. Explicit user cancellation returns to the existing deterministic ranking path; explicit Local selection, access/consent/configuration failures and Provider failures remain fail-closed.
- **Exact HEAD:** `fa210594ee3366b5ed930b3609e394c61d6954fa` before this ledger synchronization; the ledger synchronization creates a new HEAD and invalidates prior exact-HEAD CI evidence. Re-run all five §15 gates on the final PR #797 HEAD. No predecessor SHA result transfers.
- **CI snapshot before ledger synchronization:** Fork License boundary SUCCESS; Branch validation and Flutter regression IN_PROGRESS. Merge only after Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License are all SUCCESS on the same final HEAD.
- **Cloud live-provider boundary:** PR #794 has merged the manual App-path Cloud Reranker harness and workflow. Real Provider E2E remains MISSING until the repository owner explicitly dispatches the manual workflow from master against an already-merged exact SHA and the single synthetic `POST /rerank` succeeds. Find N2 Local Reranker remains LOCAL ONLY / MISSING / UNKNOWN.


## 198. 2026-12-08 Cloud Text live Provider harness WidgetsBinding initialization

- **Task / Owner:** `AI-CLOUD-TEXT-LIVE-E2E-WIDGETS-BINDING-20261208`; Remote owns the existing live harness correction, focused CI, ledger and PR. No production runtime or device behavior is changed.
- **Base:** `master@8f0767f7943d6ad9960bd961b2f4c12a0b9563cd`; branch `fix/cloud-text-live-e2e-widgets-binding-20261208`.
- **Defect:** PR #798 correctly removed `TestWidgetsFlutterBinding` to avoid its test-only `HttpClient` override, but the live test constructs the existing `AiRuntimeAccessCoordinator`, whose constructor registers a `WidgetsBindingObserver`. With no binding initialized, the harness failed before any Provider HTTP request.
- **Correction:** initialize the normal `WidgetsFlutterBinding` in the plain async test's `main()`. This supplies the binding observer lifecycle without installing the `TestWidgetsFlutterBinding` fake-HTTP override. The existing real `http.Client`, HTTPS endpoints, token preflight, structured response assertions and exactly-two-request contract remain unchanged.
- **Non-goals:** no production Gateway/Coordinator/Provider behavior, Token Budget fail-closed policy, secret handling, retry/fallback/replay, or test acceptance criteria are changed.
- **Acceptance:** all five §15 PR gates must be SUCCESS on the exact final PR HEAD. The real Text Provider E2E remains MISSING until the manual workflow succeeds against the merged target SHA. Find N2 device acceptance remains separately BLOCKED by the Release signing/trust-chain prerequisites; this task does not touch the device.


## 199. 2026-12-08 Cloud live Provider harness HTTP binding correction

- **Task / Owner:** `AI-CLOUD-LIVE-PROVIDER-HARNESS-BINDING-FIX-20261208`; Remote owns the Reranker/Image/Audio test harness corrections, task card, license records, ledger, PR and CI. Local device acceptance is untouched.
- **Base:** `master@7a7b3241fce8a3f0ca60bf0e23c7861785a53390`; branch `fix/live-provider-harness-bindings-20261208`.
- **Evidence:** Cloud Text live workflow run `48030780348` failed before a Provider request because `TestWidgetsFlutterBinding` installed a test HTTP override. PR #799 corrected that harness using normal `WidgetsFlutterBinding` while retaining the production `AiRuntimeAccessCoordinator` observer lifecycle.
- **Related defect:** the current Reranker, Image and Audio live Provider harnesses still initialized `TestWidgetsFlutterBinding` and sent requests through real `http.Client` instances. They therefore retained the same confirmed harness-level HTTP interception hazard.
- **Correction:** the three harnesses now import `package:flutter/widgets.dart` and initialize `WidgetsFlutterBinding` instead. Request payloads, routes, counts, App runtimes, Access Coordinator, consent, Vault, token policy, strict response checks and synthetic fixtures are unchanged.
- **Scope:** no production source, Provider workflow, credential, authorization, database schema, retry/fallback/replay, model setting or user behavior changed. Existing DEP5/license inventories are updated only for this task card.
- **Acceptance:** the exact PR HEAD must pass all five §15 gates; after merge, master Push CI must be checked at the real merge SHA. Reranker/Image/Audio live Provider states remain MISSING until their separate manual owner dispatches succeed. Find N2 remains separately BLOCKED / MISSING by Release signer and issuer trust-chain prerequisites.


## 200. 2026-12-08 Cloud Embedding App-path live Provider E2E

- **Task / Owner:** `AI-CLOUD-EMBEDDING-APP-LIVE-PROVIDER-E2E-20261208`; Remote owns the narrow App dependency seams, live harness, workflow replacement, focused regression, task/ledger/license records, PR and CI. Local Find N2 device acceptance is unchanged.
- **Base:** `master@d4bb36cc3392560d416c34a63844e3c330ef701d`; branch `feat/cloud-embedding-app-live-e2e-20261208`.
- **Gap:** the existing manual Embedding Provider E2E exercised the Adapter directly. That did not prove the active Vector Index generation and App query/retrieval/mapper path against the real Provider.
- **Implementation:** `AiCloudEmbeddingAppRetrieval.createIfConfigured` accepts optional explicit test seams for Credential Vault, bounded HTTP transport and source catalog. Defaults remain the production Vault, transport and bundled catalog. The App continues to own/dispose its transport. A focused regression verifies injected Vault resolution and transport disposal.
- **Live harness:** creates a temporary isolated SQLite database, configures the existing Provider/Model/TaskSelection, Vault, Coordinator and both consent scopes, and uses two synthetic source documents only. The existing Cloud index builder sends one batch under `knowledge` consent; the actual App retrieval then sends one user query under `userText` consent. The test expects an ACTIVE generation, two provenance-preserving CandidateEvidence results, `UNKNOWN` verification, and exactly two real HTTPS `POST /embeddings` calls. No bundled/user knowledge data or conversation history is loaded or uploaded.
- **Workflow:** the owner-only manual Embedding job uses the existing eight `YANJI_CLOUD_EMBEDDING_E2E_*` Secrets and now runs the App-level harness instead of the Adapter-only live test. Adapter unit/security coverage continues in normal CI. No secret value or new permission is required.
- **Scope:** no new Gateway, Provider/Model/Task policy, consent type, DB schema, source catalog, ranking policy, fallback/retry/replay or user-facing feature. The Local runtime, Find N2 and Local Reranker remain outside this Cloud test.
- **Acceptance:** exact PR HEAD must pass all five §15 gates. After merge, verify Push CI on the actual merge SHA. The live Provider result remains MISSING until owner dispatch on the exact merged SHA succeeds. Find N2 remains separately BLOCKED / MISSING by its Release signer and issuer trust-chain prerequisites.


## 201. 2026-12-08 Stage 7 Cloud Embedding App index auto-build

- **Task / Owner:** `AI-CLOUD-EMBEDDING-APP-INDEX-AUTOBUILD-20261208`; Remote owns the existing Cloud App factory, focused FFI regression, owner-dispatched live harness, task card, DEP5/inventory, ledger, PR #802 and CI. Local owns Find N2 device TRACE only.
- **Base / branch:** `master@253582ccdb6a4a6828eb49966c50ee2ba7943820`; `feat/cloud-embedding-app-index-build-20261208`.
- **Defect:** `AiCloudEmbeddingAppRetrieval.retrieveIfConfigured()` already invokes its optional `_ensureIndex`, and the Local factory supplied it. The Cloud factory did not. An explicit Cloud Embedding selection therefore failed when no matching ACTIVE generation existed, or when the source snapshot had changed, although the Cloud Index Builder and source catalog were already implemented.
- **Production correction:** share one existing Cloud `AiModelGateway` and `AiCloudEmbeddingInvocationService` between index build and query retrieval. Before each Cloud query, compare the active generation's model config/fingerprint, dimension, normalization, tokenizer, chunking version and source snapshot hash. Build only when missing/stale, through the existing `AiEmbeddingIndexBuildService.fromCloudInvocation`; let the existing staging/validation/atomic activation retain the previous ACTIVE generation on failure.
- **Security/privacy:** index batches require the existing Provider `knowledge` consent and Gateway checks; query embedding separately requires `userText` consent. No request is dispatched without current Cloud access and explicit Cloud task selection. No auto fallback/retry/replay or new consent system.
- **Regression:** FFI-backed test verifies initial build (one two-document batch + one query), unchanged-snapshot reuse (query only), and source-version refresh (one rebuild batch + one query). Manual live Provider harness is changed to call the real App factory and `retrieveIfConfigured()`, not a test-only manual Builder/Gateway composition. Only synthetic fixtures are transmitted.
- **Acceptance:** exact PR #802 HEAD must pass all five §15 gates. After merge, verify Push CI on the real merge SHA. Real Cloud Embedding Provider success remains MISSING until explicit owner dispatch against that SHA. Find N2 remains separate and blocked by the existing Release signer/issuer trust-chain prerequisites.


## 201. 2026-12-08 Cloud Text token-preflight error classification

- **Task / Owner:** `AI-CLOUD-TEXT-TOKEN-PREFLIGHT-ERROR-CLASSIFICATION-20261208`; Remote owns the Gateway contract correction, Responses adapter exception mapping, focused regression, task/ledger/license records, PR and CI.
- **Base:** `master@c090152db90aadabc20bb6e8011f8b8edb5dbf61` (restacked after master advanced from the first attempt).
- **Evidence:** owner-triggered live Text E2E failed before structured generation with `AiCloudReasoningDispatchException(TOKEN_BUDGET_UNKNOWN)`. This stack is the Gateway's sanitized boundary and does not identify the underlying Provider error.
- **Root cause:** Gateway preserved typed Gateway errors but converted the Responses adapter's typed sanitized exception to generic UNKNOWN.
- **Correction:** preserve only a typed stable error code through `AiTokenBudgetPreflightFailure`; untyped failures remain UNKNOWN and fail closed.
- **No relaxation:** no retry, fallback, estimate, budget override, secret/body logging, or dispatch if preflight fails.
- **Acceptance:** all five §15 gates on the exact PR HEAD; after merge rerun owner-only Text live E2E against the actual merge SHA. The failed run remains FAILED.


## 202. 2026-12-08 Narrow Cloud Text preflight error boundary

- **CI evidence:** full Flutter regression on PR #805 failed the existing Chat Completions no-matching-preflight test. Actual error was `AI_OPENAI_RESPONSES_MODEL_CONTRACT_MISMATCH`, expected `TOKEN_BUDGET_UNKNOWN`; network call count remained zero.
- **Root cause:** the first correction typed every `AiOpenAiResponsesException`, including local adapter contract/configuration failures, as a remote Provider preflight failure.
- **Correction:** only exceptions arising inside the Responses remote token-count exchange are wrapped as `AiOpenAiResponsesPreflightException`. Model contract, request shape, consent and credential failures remain untyped and Gateway-normalized to UNKNOWN.
- **Preserved behavior:** Chat Completions without a matching exact preflight remains fail-closed and emits no HTTP request.
- **Acceptance:** rerun all §15 gates on the updated PR HEAD; require the existing full regression test and Gateway typed-error test to pass.


## 203. 2026-12-08 Cloud Text live HTTP rejection diagnosis

- **Evidence:** owner-dispatched live Provider run `48074058731` executed against `master@0e100348a3851f80c195fc053592e87f2b47847a`. The Text harness reached the Responses Adapter's non-2xx HTTP rejection path and returned `AI_OPENAI_RESPONSES_HTTP_REJECTED`; the run log did not expose the response status or distinguish token-count preflight from generation.
- **Remote correction:** branch `fix/cloud-text-http-reject-phase-status-20261208` adds only operation phase and numeric HTTP status to the generic non-2xx rejection code. Existing specialized 401/403/429/5xx classifications remain unchanged; no response body/header/prompt/credential is exposed.
- **CODE / TEST:** `lib/services/ai_openai_responses_adapter.dart` adds phase-aware status classification; `test/ai_openai_responses_adapter_test.dart` adds preflight and generation rejection tests plus response-body non-disclosure assertions. Existing Provider, Gateway, Vault, consent, request schema and transport are reused.
- **Task record:** `docs/tasks/AI-CLOUD-TEXT-TOKEN-PREFLIGHT-ERROR-CLASSIFICATION-20261208.md` records the live evidence and narrow diagnostic follow-up.
- **CI:** PENDING on the new exact branch HEAD; all five §15 PR gates must be SUCCESS before merge. After merge, rerun owner-only Cloud Text E2E against the actual merge SHA.
- **Scope boundary:** no model/vendor assumption is made from the legacy TokenRouter Chat Completions test fixture; no retry, fallback, replay, provider switch, token-budget relaxation or new feature.


## 204. 2026-12-08 Cloud Text HTTP rejection diagnostics merged

- **PR:** #807 merged as `233515ea4c484af81a90bf3bae5804fbfd65c0d5`; final PR HEAD `3fe625c30af9af84aa27c1613de5ef8fd2dd7091`.
- **Code:** Responses generic non-2xx failures now preserve only operation phase and numeric status; existing specialized status mappings remain unchanged.
- **Tests:** preflight and generation HTTP 400 regressions verify phase/status classification and provider-body non-disclosure. The pre-existing incomplete-output regression remains.
- **PR gates:** Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License all SUCCESS on final PR HEAD.
- **Post-merge Push:** Fork License SUCCESS; Flutter regression IN_PROGRESS at record time. Android arm64/JVM Push evidence must also be checked for the exact merge SHA.
- **Remaining live acceptance:** owner-dispatched real Cloud Text Provider E2E against exact merge SHA `233515ea4c484af81a90bf3bae5804fbfd65c0d5`. Do not mark Cloud Text Provider E2E PASS until the real call succeeds.


## 205. 2026-12-09 Cloud Text live Provider endpoint rejection

- **Live evidence:** owner-dispatched workflow [run 48180460431](https://github.com/just2512/nihaixia-app/actions/runs/48180460431), target SHA `233515ea4c484af81a90bf3bae5804fbfd65c0d5`, executed the real Text Provider request and failed in the token-count preflight with `AI_OPENAI_RESPONSES_TOKEN_COUNT_HTTP_REJECTED_404`. Structured generation was not reached. Image, Audio, Embedding and Reranking jobs were SKIPPED and were not dispatched as independent runs.
- **Interpretation boundary:** HTTP 404 proves that the configured request URL did not resolve to a supported token-count resource at that endpoint. It does not by itself distinguish an incorrect Base URL/path from a Provider that does not implement the required Responses `/responses/input_tokens` operation. Do not infer a vendor or silently change the protocol.
- **CODE evidence:** `AiOpenAiResponsesAdapter._countPath` is `/responses/input_tokens`; `_endpoint` appends that path to the configured HTTPS Base URL path. The live workflow reads `YANJI_CLOUD_TEXT_E2E_BASE_URL`, API key, model ID and context window from existing GitHub Actions Secrets. No secret value is readable through GitHub Actions metadata.
- **Next action:** owner must verify the configured Base URL and the Provider's documented Responses input-token-count endpoint/protocol without disclosing credentials. Only if the Provider documents support for the existing exact protocol should the Base URL Secret be corrected. If unsupported, stop and report the Provider incompatibility; do not add fallback, retry, alternate endpoint probing, Chat Completions switching or preflight bypass under this task.
- **Acceptance:** after a verified configuration correction, dispatch exactly one Text live E2E against the then-current merged master SHA. Require token preflight and structured generation to succeed. Do not dispatch the other four task selectors before Text passes.
- **Post-merge CI:** master Push Flutter regression, Android arm64/JVM and Fork License all SUCCESS on merge SHA `233515ea4c484af81a90bf3bae5804fbfd65c0d5`; Push-only skipped jobs are not required PR gates.
- **Scope:** diagnostic/configuration follow-up only; no production code behavior changed and no new endpoint, retry, fallback, replay, budget relaxation or Provider switching added.


## 206. 2026-12-09 Cloud Embedding App stale-snapshot rebuild failure regression

- **Task / Owner:** `AI-CLOUD-EMBEDDING-APP-REBUILD-FAILURE-RETENTION-20261209`; Remote owns the App-composition regression, exact-head CI and ledger. Local device App-path acceptance remains separately MISSING/BLOCKED by production license issuer/key-ring and model/task setup.
- **Base / PR:** `master@9052ac7c11b8e3bebc6497908a3a5d7001b76917`; PR [#815](https://github.com/just2512/nihaixia-app/pull/815), branch `test/cloud-embedding-active-generation-final-20261209`.
- **CODE:** only `test/ai_cloud_embedding_app_retrieval_test.dart` (+40 lines) plus this ledger record. The App factory test covers initial index build, unchanged-snapshot reuse, source refresh, then a Provider failure during the next stale-snapshot rebuild. It asserts the previous ACTIVE generation ID and source snapshot hash remain unchanged and failed retrieval stops before query-embedding dispatch.
- **Exact PR HEAD:** `83e382f8f2c5ff30ba93efa57112b7dcc3f16dc6`. All five §15 gates SUCCESS on this exact SHA: Branch validation (job `148168509415`), Flutter regression (run `48265137673`, job `148168509745`), Android arm64/JVM (job `148171599697`), PR required gate (job `148174246110`), Fork License (run `48265137661`).
- **Integration:** PR #815 squash-merged successfully as `c8585b873f4f274e8559663f7bd598a016de6833`. Master Push CI runs `48268868051` (Fork License) and `48268868176` (Flutter tests) were IN_PROGRESS at merge; Android Push CI must also be verified on this exact merge SHA. No Local device status is upgraded by this PR.
- **Production boundary:** no production source, database schema, retry, fallback, Provider policy, authorization policy or user-facing behavior changed. This is the Cloud App composition regression only; it does not claim Find N2 Local App-path acceptance.

## 207. 2026-12-09 Local Embedding Native runtime lease atomicity

- **Task / Owner:** Remote owns the Native dispatch correction, Local Gateway adapter update, focused Dart/JVM regressions, exact-HEAD CI and integration. Device App-path authorization and import evidence remain separately Local-owned.
- **Base:** `master@06777f9b74f975221f078cff4d0f5fd0efad5282`; branch `fix/local-embedding-native-runtime-lease-atomic-20261209`.
- **Defect:** the Local adapter previously issued Native `loadEmbeddingModel`, `embedLocalBatch` and `releaseEmbeddingModel` as three separately queued MethodChannel tasks. The process-wide executor serialized each task, not the full lease. E4B/Activity lifecycle work or a concurrent Embedding invocation could therefore run between load and inference, release the runtime early, and make the later inference fail as not-loaded.
- **Production fix:** the production adapter now sends one `embedLocalBatch` request carrying the complete model/asset identity. MainActivity performs identity-checked initialization, inference and release inside one `LocalAiActivityTaskLifecycle` queue item. Release runs in `finally`, including initialization/inference failures. No second executor, lock, Gateway, entitlement, database, model, backend or fallback is introduced. The existing individual channel methods remain for compatibility but are no longer used by the production adapter.
- **Regression coverage:** Dart verifies one atomic dispatch carrying the complete pinned asset identity and verifies inference failures do not cause a second channel dispatch. JVM policy tests verify initialize→infer→release ordering and release after initialization or inference failure.
- **Boundaries:** preserves the single `ai_access` gate, current CPU-only model contract, exact SentencePiece token budget, batch limit, response validation and runtime release policy. No SQLite schema or user-facing feature changes. Find N2 App-path remains BLOCKED until production Key Ring, legitimate License Token, imported/registered model and explicit Local Embedding selection are available.
- **Acceptance:** all five §15 required PR gates must be SUCCESS on the exact final PR HEAD; post-merge Push CI is checked separately. This code-level lifecycle fix does not claim a real Find N2 App-path PASS.

## 208. 2026-12-09 Local Embedding App-path entitlement revocation regression

- **Task / Owner:** `AI-LOCAL-EMBEDDING-APP-REVOCATION-GATE-20261209`; Remote owns the focused production App-composition regression, exact-HEAD CI and integration. Local owns only real Find N2 prerequisites and device TRACE.
- **Base / branch:** `master@b588a353da2322088dd34181e6a083258ed6e12f`; `test/local-embedding-app-revocation-gate-20261209`.
- **Gap:** PR #819 proves the explicit Local Embedding production App composition succeeds with a valid synthetic `ai_access` entitlement. The same production composition did not yet prove that losing the entitlement between index construction and a later query blocks the actual Local dispatch.
- **Change:** extend the existing SQLite-backed production App-composition test. After a successful ACTIVE index build and retrieval, revoke `ai_access`, synchronize the existing access coordinator, then assert the next query fails with `AI_ACCESS_DENIED` before another Native MethodChannel embedding dispatch. Also assert no HTTP request and no Provider credential access.
- **CI correction:** the first changed-test run exposed an assertion mismatch, not a production defect: `createIfConfigured`/Local App boundary intentionally maps revoked access to `AI_LOCAL_ACCESS_UNAVAILABLE`, rather than leaking the Gateway's lower-level `AI_ACCESS_DENIED`. The assertion was corrected to the stable App contract; the first failed run remains historical and is not counted as PASS.
- **Scope:** one existing test file and this ledger only. No production behavior, schema, entitlement definition, fallback, retry, replay, model selection or device state changes.
- **Acceptance:** all five §15 gates must be SUCCESS on the exact final PR HEAD; post-merge Push CI must be checked on the actual merge SHA. This synthetic regression is not a Find N2 App-path PASS.


## 2026-12-09 授权签发流程按实际业务收敛

- **业务规则：** App 免费内容不依赖订单；用户主动申请 AI 权限时提交 App 生成的 `YANJIR1` 设备申请码，由发行方离线签发 `YANJI1` 令牌。
- **代码改动：** `tool/license_issuer/issuer.py` 移除 `--payment-confirmed` 强制参数，`--order-id` 改为可选；默认用 `REQ-<request_id>` 作为兼容协议字段和发行记录 ID。数据库旧表/字段保留以兼容既有发行记录，不再要求付款状态。
- **安全约束：** 保留申请码完整校验、设备 P-256 proof-of-possession、设备指纹绑定、Ed25519 签名、唯一 request_id 和幂等；Token 仍为 revision 2 且仅含 `ai_access`。不改客户端授权格式和门禁。
- **文档：** 签发器 README 与授权协议同步说明无订单申请流程。
- **验收：** 新增 CLI 参数回归测试；等待 PR CI 对最终 HEAD 自动验收。设备端仍需生成真实申请码并导入签发令牌，不能由模拟测试替代。


## 209. 2026-12-10 Local Embedding App-path global AI switch revocation regression

- **Task / Owner:** `AI-LOCAL-EMBEDDING-APP-AI-TOGGLE-REVOCATION-20261210`; Remote owns the production App-composition regression, exact-HEAD CI and integration. Local device prerequisites and Find N2 TRACE remain separately Local-owned.
- **Base / branch:** `master@a557a8a7ca8941bbae54c3a5f2e3d02559ec94ab`; `test/local-embedding-app-ai-toggle-revocation-20261210`.
- **Gap:** the existing Local App-composition test proved that revoking the signed `ai_access` entitlement blocks a later query, while the global user AI preference was only covered at coordinator level. The production App path also needs proof that disabling the preference after index creation blocks dispatch.
- **Change:** extend the existing SQLite-backed production App-composition regression. Restore the valid entitlement after the entitlement-revocation assertion, disable the existing global AI preference, synchronize the existing coordinator, and assert the next query fails with the stable `AI_LOCAL_ACCESS_UNAVAILABLE` App error before another Native MethodChannel dispatch. Assert no Cloud HTTP request or credential access.
- **Scope:** one existing test file plus this ledger entry. No production behavior, database schema, authorization format, model selection, fallback, retry, replay or user-facing feature changes.
- **Acceptance:** all five §15 gates must be SUCCESS on the exact final PR HEAD; post-merge Push CI is checked separately. This synthetic composition regression is not a Find N2 device App-path PASS.

## 210. 2026-12-10 Cloud AI disclosure is one-time and context-triggered

- Remove the persistent Cloud configuration boundary card from the model configuration page.
- On the first switch to Cloud AI, show one concise disclosure that current task text, images, audio or candidate excerpts are sent to the configured Provider. Persist acknowledgement in the existing user_settings key-value table; no schema migration.
- Later Cloud selections do not repeat the dialog. Existing Provider-specific consent and dispatch-time checks remain unchanged; this acknowledgement does not grant data consent or bypass task-specific consent.
- Widget regression verifies first-use display and subsequent suppression.


## 209. 2026-12-10 Embedding exact token-budget chunk splitting

- Live Find N2 App-path reached Native Embedding inference but index construction failed before generation creation with AI_EMBEDDING_BUILD_INPUT_LIMIT_EXCEEDED: the 1,200 UTF-16-code-unit coarse chunk exceeded the pinned 512-token model limit.
- The existing index builder now uses the selected model's exact TokenCounter to recursively split over-budget chunks before creating a generation. It preserves source offsets, Unicode surrogate pairs, CRLF boundaries, source identity and exact per-chunk token counts. No character-to-token estimate is used.
- Chunking identity advances to token-budget-v2 so existing generations rebuild rather than mixing chunk boundaries.
- Regression covers long Chinese input splitting and retains fail-closed behavior for an indivisible over-limit input.
- No model, tokenizer, schema, fallback, retry or user-configurable token field changes.


## 213. 2026-12-10 Shared token-budget segmentation for index and provenance

- The first token-budget implementation exposed an integration gap: index construction split chunks by exact document TokenCounter, while current-source provenance reconstruction still used only the coarse character chunker. The two production App-composition regressions correctly failed with AI_EMBEDDING_EVIDENCE_CURRENT_CHUNK_NOT_FOUND.
- Moved exact-token splitting into the shared AiEmbeddingChunker contract. Both index construction and retrieval provenance mapping now call the same chunkWithinTokenBudget implementation and use identical per-source ordinals, chunk IDs, offsets and chunkingVersion.
- Local query token counting remains query-prefixed; current source chunking explicitly uses the document-prefixed SentencePiece counter, matching index construction. Cloud uses the existing exact Cloud counter for both.
- The shared splitter preserves source offsets and Unicode boundaries, prefers punctuation/whitespace splits, and still rejects an indivisible over-limit input before generation creation.
- This fixes the App-path mismatch rather than weakening provenance validation or dropping current-chunk checks.

## 214. 2026-12-10 Gemma 4 E4B import moved to Local model settings

- Move the fixed Gemma 4 E4B import action out of the AI conversation screen and into Settings → AI runtime → Local AI → Local model settings, alongside the existing E4B backend status and the fixed EmbeddingGemma importer.
- Keep the conversation screen's load/release controls for the active E4B session; it no longer owns model file installation.
- Update the E4B device guide to the settings-based import path. No model bytes, SHA, Native import contract, or database schema changes.


## 215. 2026-12-10 Local AI 固定双模型配置

- **固定本地模型：** Gemma 4 E4B 负责文本推理、图片理解和音频理解；EmbeddingGemma 2 Text 270M 负责文档与查询 Embedding。Find N2 不安装第三个本地 Reranker 模型，候选重排沿用现有 `SourceAwareLegacyEvidenceRanker` 确定性策略。
- **UI：** Gemma 4 E4B 导入入口放在「设置 → AI 运行方式 → 本地 AI → 本地模型配置」；对话页仅保留模型加载/释放，不再负责文件导入。Local 模型设置不显示云端式五任务模型分配。
- **EmbeddingGemma：** 输入签名固定为 512 Token，不再弹出最大 Token 输入框。文件导入并校验后，自动将唯一 Local Embedding ModelConfig 绑定到全局 Embedding TaskSelection；不要求用户再次选择模型。
- **边界：** 本地固定配置与 Cloud Provider/Model/TaskSelection 编辑隔离；不修改数据库 schema，不改变 Cloud 配置行为，不新增模型文件、Native runtime 或第三方依赖。
- **验收：** 自动化测试必须证明固定 512 传入 Native importer、Embedding TaskSelection 自动绑定、Local 设置不显示任务模型下拉框；Find N2 仍需真实重建/安装后进行 App-path TRACE，CI 不替代设备验收。

## 216. 2026-12-10 Local E4B model-management entry unification

- **Scope:** complete the already-approved migration of E4B model management into Settings → AI runtime mode → Local AI → Local model configuration. No new model, provider, runtime, schema, or product capability.
- **Production change:** the Local model settings surface owns both E4B import and load actions. A verified installed asset is rendered as an explicit imported/verified state rather than a disabled import button; the settings surface exposes the existing Native `loadModel` operation when the asset is installed but not ready.
- **Assistant surface:** remove the duplicate E4B load action and file-management controls from the assistant screen. The assistant retains only a compact runtime-status hint; actual model lifecycle actions remain in Local model settings.
- **Acceptance:** add a Local settings test for the existing Native load operation and update assistant tests to assert that duplicate load/import controls are absent. Real Find N2 E4B text/image/audio and Embedding traces remain device-owned evidence and are not upgraded by widget/CI tests.

## 216. 2026-12-10 Local E4B load/import UI ownership supersedes assistant controls

- **User-confirmed correction:** the previous §214/§215 migration was incomplete because it moved import but left the E4B load button in the assistant. That still produced two model-management surfaces and made an already-imported asset appear unavailable when the settings import button was disabled.
- **Production correction on this branch:** Local model settings now owns both existing E4B import and load actions. A verified asset is shown as imported/verified; the existing Native `loadModel` call is available there until Native reports ready. The assistant has no import/load button and only shows compact runtime status.
- **Supersedes:** §214 and §215 wording that retained the assistant's load control. No new feature, model, runtime, provider, DB field or automatic fallback is introduced.
- **Acceptance:** the Local settings widget test exercises the Native load action; assistant widget tests assert no duplicate import/load control. Real Find N2 E4B text/image/audio and Embedding index/query TRACE remain separate device evidence.

## 217. 2026-12-10 Remove persistent AI configuration-boundary card and unblock E4B re-import

- Remove the persistent configuration-boundary card from Local and Cloud model settings; retain only the actionable Cloud credential-vault failure message when relevant.
- Keep the fixed Local model setup focused on the two approved model assets and existing runtime controls.
- E4B import availability is governed by verified installed asset state and in-flight operations, not a stale Native `ready` flag. A stale ready flag must not disable import when the asset is absent or unverified.
- No model, provider, runtime, database schema, entitlement, consent or dispatch behavior changes.
- Regression covers absence of the boundary card in both scopes and import availability for an unverified asset.

## 218. 2026-12-10 App-managed fixed Local EmbeddingGemma

- **固定资产：** EmbeddingGemma 2 Text 270M 固定 revision `8c9f652b5233a80313d5c848f3656e492cf0397f`，文件长度 `164626432` bytes，SHA-256 `2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb`；输入签名固定 512 Token，768 维、L2、batch=1。用户不选择、不导入、不配置。
- **Provisioning：** 仅在 Pro `ai_access` 已授权且 AI 总开关开启时，由知识检索入口触发 Native 固定版本下载；已有文件先校验并复用，缺失/损坏才重新下载。长度、SHA、LiteRT-LM 签名和输入签名全部通过后，才原子安装到 app-private 目录并登记固定 ModelConfig/Embedding TaskSelection。
- **调用边界：** Native 下载通过既有 `runAiTask(requiresAiAccess=true)` 门禁和串行任务队列；无授权时不下载、不加载、不推理，返回既有确定性/Legacy 检索路径。知识库文档向量和查询向量都使用 Local EmbeddingGemma；文本生成选择 Cloud 不改变向量执行路径。Cloud Provider/Model/TaskSelection（含原有 Cloud Embedding/Reranker 配置）继续保留，不作为 App 知识库向量执行路径。
- **数据库兼容：** 保持 schema v10，不新增表、列或授权字段。既有 `asset_source` CHECK 仅允许 `user_import` / `legacy_native`，因此 App 管理下载沿用 v10 兼容值 `user_import`；真实来源明确写入 manifest/payload 的 `provisioning_source=app_managed_download`，不得将兼容值解释为用户手工导入。
- **Local 模型边界：** 本地仍只有 Gemma 4 E4B 与 EmbeddingGemma 2；不增加 Local Reranker，不开放 Embedding 模型导入入口、TaskSelection 或 Token 参数。重排继续使用 `SourceAwareLegacyEvidenceRanker`。
- **验收状态：** 本分支已实现代码和回归覆盖；PR CI 尚待本分支最终 SHA 的完整结果。Find N2 生产 App 的真实下载/复用、生产索引构建/查询、E4B 多模态、runtime 释放与资源占用 TRACE 仍为 **MISSING / UNKNOWN**，Android CI 不替代设备验收。

## 219. 2026-12-11 E4B import remains available when Native status is unknown

- **Defect:** the Local settings E4B import button was disabled when the Native status query failed and the local status remained null, even though import is an independent existing Native operation and the button is the recovery path.
- **Correction:** gate import only on an in-flight status read or conflicting import/load/backend update. A failed status read remains visibly reported; it does not disable the existing import action. Native import retains its existing entitlement, integrity, lifecycle and error handling.
- **Regression:** simulate getModelStatus returning a PlatformException, assert the fixed E4B import control remains enabled, then invoke importModel and verify the successful imported/verified state replaces the transient status error.
- **Scope:** LocalAiBackendSettingsTile, its existing widget test, and this ledger entry only. No model, runtime, backend, entitlement, database, fallback, retry or user-facing feature added.
- **Acceptance:** exact-HEAD Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License must all succeed. Real Find N2 import and model loading remain device evidence.

## 220. 2026-12-11 固定 Local 模型栈与远端收尾验收

- **当前主线：** `master@b9bc85101abd1cbde538405681e3a6ae9b44b38d`。本条为当前状态快照，覆盖 §218 中“PR CI 尚待最终 SHA”这一合并前状态；§218 的模型/运行合同和历史过程仍保留。
- **固定 Local 资产与调用合同：** Gemma 4 E4B 承担文本/图片/音频；EmbeddingGemma 2 Text 270M 由 App 按 §218 App-managed provisioning 管理，512 Token / 768 维 / L2 / batch=1；知识库文档与查询向量始终走 Local EmbeddingGemma，即使生成模式为 Cloud；Local 不部署 Reranker，继续 `SourceAwareLegacyEvidenceRanker`。Cloud Provider/Model/TaskSelection 和 Cloud Reranker 保持原有独立合同。
- **代码合入：** PR #836（固定 EmbeddingGemma app-managed provisioning）merge `8d3ed60877c54bc71f4fd5e558cbf6d4dd0c3562`；PR #837（Native status unknown 时恢复 E4B 导入）merge `4604d70d34de44cbcab234de2b56cc400493daf4`；PR #838（授权令牌键盘避让回归）merge `93eae179010356a45b1f632dc0a4d1ef1cc4afea`。三个 PR 的精确最终 HEAD 均通过 Branch validation、Flutter regression、Android arm64/JVM、PR required gate、Fork License 五项检查。
- **CI 并行优化：** PR #840 merge `47b53bfd9e44e1d0ffc0f88b7dc713fd4b4d880d`。普通生产代码 PR 仍执行完整 Flutter regression + Android arm64/JVM + Branch validation + Fork License。严格 `docs/*` PR 只省略全量 Flutter 和 Android APK/JVM；仍执行全仓静态/策略检查、`docs/**` 路径约束、`test/version_source_policy_contract_test.dart`、Fork License 和 required gate；非 `docs/**` 改动由 Branch validation 拒绝。
- **设备交接：** PR #839 merge `b9bc85101abd1cbde538405681e3a6ae9b44b38d`，更新唯一 Find N2 交接单，固定 App-managed EmbeddingGemma 参数、Local/Cloud 向量验收边界和当前 Debug-signed 非破坏性升级流程。其 docs-only PR 精确 HEAD `369a5427e71bf30b5b8e9e1971961e8e84b2ee1f` 的 Branch validation 15/15、版本/交接契约测试 4/4、Fork License、PR required gate 均 PASS；Flutter full-suite 与 Android APK/JVM 按 docs-only 策略 SKIPPED，不计 PASS，也不构成代码回归失败。
- **最新 master Push：** merge `b9bc851` 后 Push run `48677655157` 的 Flutter regression 与 Android arm64/JVM 在本条编写时仍 IN_PROGRESS；Fork License run `48677655172` SUCCESS；Push 事件的 Branch validation 显示 SKIPPED，不作为 PASS。设备构建前必须再次确认该 merge SHA 的 Flutter/Android Push 均 SUCCESS。
- **Find N2 状态边界：** 远端代码与自动化门禁完成不等于真实设备完成。设备真实下载/复用 EmbeddingGemma、Local 索引构建/查询、Cloud 生成下 Local Embedding、E4B 文本/图片/音频、授权 Gate、撤权阻断、原签名无损覆盖和键盘实机显示仍必须从当前设备取得 TRACE。当前远端未执行这些设备操作；状态维持 MISSING / NOT RE-RUN。设备现存 Debug signer `c49d…` 与原 Release signer `ddbd…` 不同，禁止用 Release signer 覆盖当前 Debug 安装，也禁止卸载/清数据/重导入模型或 Token。仅在本机原 Debug keystore 与已安装证书匹配、生产 Key Ring 覆盖当前 Token issuer 且最新 master Push CI 成功时，才能使用既有 Debug-signed validation path。
- **范围：** 本轮没有新增产品功能、模型、Reranker、数据库 schema、fallback、授权权益或 Native runtime；只完成既有设计的代码合入、验收和执行台账状态对齐。

## 221. 2026-12-11 Local Embedding chunk-boundary input correction and error-code preservation

- **当前主线：** `master@a71905bef626ed4880cee8802d40a7fb00d629ad`，在 `89135e6812c571dfb3f5cf93291d1dce497bec3f` 基线上连续集成两个互不冲突的代码切片。
- **根因闭环：** `AiEmbeddingChunker` 必须保留原始 chunk/source 文本及 trailing newline，以维持原文拼接、UTF-16 offsets、chunk hash 和来源溯源；旧 `AiLocalEmbeddingInput` 却拒绝首尾空白，导致合法 chunk 在 Native DTO 边界抛出 `AI_LOCAL_EMBEDDING_INPUT_INVALID`。上层 `AiCloudEmbeddingAppRetrieval._errorCode` 原先不识别稳定 `ArgumentError` 错误码，又把根因遮蔽为通用 `AI_EMBEDDING_RETRIEVAL_FAILED`。
- **PR #843：** branch `fix/embedding-argument-error-code-20261211`，head `80de2f864bc8dfb9ce22bf3c32d4e5b04e4c0680`，merge `00902f96fdffe1454b7e58d3b87a71bd12f0b797`。仅修改 `lib/services/ai_cloud_embedding_app_retrieval.dart` 与其测试；仅保留符合稳定 uppercase code 格式的 `ArgumentError.message`，其他非 code 错误继续走原通用 fallback。精确 PR HEAD 的 Branch validation、Flutter regression、Android arm64/JVM、PR required gate、Fork License 均 SUCCESS。合并后 Push run `48756061504`：Flutter regression 与 Android arm64/JVM SUCCESS；Push 事件的 Branch validation 和 PR required gate 为 SKIPPED，不记为 PASS。
- **PR #842：** branch `fix/local-embedding-input-normalization-20261211`，最终 head `f1df22a0859e8d0e21cd640909a8d45391753744`，merge `a71905bef626ed4880cee8802d40a7fb00d629ad`。PR #843 合入后将该独立分支重放至新 master，并对最终 head 重新执行完整验收。仅修改 `lib/services/ai_local_embedding_gateway_adapter.dart` 与其测试；只在 Native DTO 构造边界执行 `trim()`，空文本和超长文本仍拒绝，原始 chunk 和源文内容不改。最终 head 的 Branch validation、Flutter regression、Android arm64/JVM、PR required gate 均 SUCCESS；Fork License run `48756298083` SUCCESS。合并后 Push run `48757545321` 在本条记录时仍 IN_PROGRESS，后续必须检查最终状态。
- **并行与文件所有权：** 两个 PR 均从相同主线起步，生产文件与测试文件集合完全不重叠；先合入错误码映射，再把 DTO 修复分支重放到新 master 并按新 SHA 完整验收。没有串行等待前一分支完成才启动后一分支。
- **范围：** 不修改 chunker、索引/数据库 schema、模型文件、512 Token / 768 维 / L2 / batch=1 合同、Reranker、检索排序、授权、fallback 或用户界面；没有新增产品功能。
- **剩余验收：** Find N2 真实 App-path 的 EmbeddingGemma 下载/复用、生产索引构建与查询、Cloud generation + Local Embedding、授权 Gate 与 runtime 资源/释放 TRACE 仍为 LOCAL ONLY / MISSING / UNKNOWN。CI 不替代真实设备验收；设备安装继续使用交接单的 Debug signer + 正式 Key Ring 非破坏性覆盖流程。

## 222. 2026-12-11 First answer no longer waits for Local EmbeddingGemma provisioning or full index build

- **当前主线：** `master@bda717d2b36b116eb82acaa5d345f1234e59b758`，PR #848 已合并。#848 的代码精确 HEAD 为 `3243553c21b405f9544ca57efff422f11058ebed`，merge commit `bda717d2b36b116eb82acaa5d345f1234e59b758`。
- **PR #847 已合入：** `feat/embedding-index-progress-callback-20261211`，merge commit `bb9d7369faf925fd1dd87edc9779009f2edb5188`。最终 PR HEAD `97ac8c12f6468a2f697a340ab4971500c8680a7d` 的 Branch validation、Flutter regression、Android arm64/JVM、PR required gate、Fork License 五项均 SUCCESS；合并后 master Push 的 Flutter 与 Android 均 SUCCESS。
- **PR #848 已合入：** `fix/embedding-index-first-answer-20261211`，最终 HEAD `3243553c21b405f9544ca57efff422f11058ebed` 的 Branch validation、Flutter 全量 regression、Android arm64/JVM、PR required gate、Fork License 五项均 SUCCESS。旧候选 `310a77d1` 的 Branch validation 历史失败来自唯一一条新增 `unnecessary_non_null_assertion` warning；只删除了测试中的冗余 `!`，未放宽 lint 或改全仓门禁。合并后 master Push run `48812993629` 的 Flutter / Android 与 Fork License run `48812993824` 在本条更新时仍 IN_PROGRESS，须按 merge SHA `bda717d2` 检查终态。
- **PR #849 文档同步：** `docs/first-answer-background-index-20261211`，当前待重基分支已在完整模型方案 §21、五层架构 §10.10、AI 能力审计 §18.8、索引任务卡与本台账补充同一执行时序。PR #849 当前 HEAD `6dd4a5c31ba400cbe4a2c364f0cb8d3bd2358bd2`，原 base 为 `bb9d7369...`；因 #848 已推进 master 至 `bda717d2...`，须基于新主线重放文档变更后再验收/合并。docs-only 应按仓库策略执行 Branch validation、Fork License、PR required gate；Flutter/Android SKIPPED 不计 PASS。
- **首问关键路径：** `_cloudEmbeddingRetrievalForTurn` 首次不会创建 App-managed Local Embedding runtime，直接使用现有 classic retrieval/evidence pipeline；本轮不等待 EmbeddingGemma 下载/校验、tokenizer 初始化、完整经典源目录读取或全库向量索引生成。E4B/Cloud 生成、会话持久化与 final-render 完成本轮后，才在后台创建固定 Local Embedding runtime，重新校验既有授权门禁、固定模型身份和源快照。
- **经典检索行为：** 本轮 `embeddingBatch == null` 时继续走原 `AssistantKnowledgeContextBuilder.buildWithSourcesAsync`、既有经典检索和证据排序；未把空结果伪装成向量命中，也未改动已有知识证据规则。
- **索引生命周期：** 已有 ACTIVE generation 的模型 ID/fingerprint/维度/归一化/tokenizer/chunking/source snapshot 均匹配时复用；否则在本轮回答之后排队，通过原 `AiEmbeddingIndexBuildService` 创建新 generation。构建期间后续问题仍走经典检索；完成身份与数据校验并原子激活后，后续问题才使用 Local query embedding + vector retrieval。失败不激活不完整 generation，原 ACTIVE generation 保留，失败可见，后续用户轮次重新校验前置条件。
- **界面进度（历史实现，已被后续产品决策取代）：** PR #847 曾将准备阶段、completed/total batches、seal/activation 和失败状态展示在对话流。该进度卡已由 PR #857 按“后台静默构建、不打扰用户”要求移除；当前 UI 不显示索引进度、准备提示、批次数、失败横幅或剩余时间。内部批次/代际状态仍由 SQLite 与 builder 自动化验收。
- **固定模型与授权边界：** 仍然只有 E4B + §218 固定 EmbeddingGemma 2 Text 270M（512 token、768维、L2、batch=1）；Local 不增加 Reranker 模型，继续 `SourceAwareLegacyEvidenceRanker`。Embedding 下载、加载、tokenizer访问和推理仍受 Pro `ai_access` 与 AI 总开关保护。DB schema v10、Cloud Provider/Model/TaskSelection、Native Gateway 与原子代际存储合同均不改。
- **本地模型文件/运行时：** EmbeddingGemma 不是编译进 APK 的第二个大模型；Native 在 App 私有目录 `files/ai_models/embeddinggemma-2-text-270m.litertlm` 通过固定不可变 revision URL 下载，先校验字节长度、SHA-256、LiteRT-LM magic 与模型元数据，已存在且验证匹配时复用。模型 Runtime 不是常驻内存：Native 每个 batch 将 initialize → infer → release 放在一个 process-serial lease 内，避免 E4B 与 Embedding 同时争用 RAM/Native queue。
- **设备边界：** Find N2 的首问实测耗时、App-managed下载/复用、完整索引耗时/内部批次、后续向量查询以及 E4B 不被后台任务抢占的真实 TRACE 仍为 LOCAL ONLY / MISSING / UNKNOWN。Android CI 不替代设备验收；继续遵循 `docs/local-real-device-acceptance-handoff.md` §24 / §7.1，严禁卸载/清数据/手动放模型或 Token。
- **范围：** 无新增模型、Reranker、数据库字段、设置项、用户模型选择、Provider、Cloud fallback、自动重试循环或新产品入口；仅调整首次问答与既有 Local Embedding 完整索引的执行时序。历史进度卡不再属于当前产品 UI。

## 223. 2026-12-11 App-managed Local Embedding asset provisioning queue isolation

- **根因：** PR #848 已让首个 Assistant turn 先回答、后准备固定 EmbeddingGemma 与索引，但 Native `ensureBundledEmbeddingModel` 仍通过 `runAiTask` 提交到 `LocalAiProcessExecutor`。165 MB 首次下载、完整文件校验和模型文件元数据检查占住该单线程队列，后续 E4B 请求仍需等下载结束。
- **修正：** 新增进程级单线程 `LocalAiAssetProvisioningProcessExecutor`，只承载既有 App-managed 固定资产下载/校验；`ensureBundledEmbeddingModel` 使用独立 Activity 生命周期门禁并继续执行同一 `AiModelAccessGate`。E4B 的 Engine/Conversation、Native 模型导入/加载、Embedding 单批次 initialize→infer→release lease 仍使用原 `LocalAiProcessExecutor`，Embedding runtime 不与 E4B 并发加载或推理。
- **完整性边界：** 不改固定模型 revision、164626432-byte 长度、SHA-256、LiteRT-LM/512-token 输入签名、应用私有目录、校验后原子安装、schema v10、授权或 Local/Cloud 行为。资产准备仍为单线程串行，不创建第三个模型或新 runtime。
- **回归：** Native JVM 测试占住资产准备队列，并验证原推理队列中的任务能在资产准备结束前完成；精确 PR HEAD 的 Branch validation、Flutter regression、Android arm64/JVM、PR required gate 与 Fork License 仍须全部 SUCCESS。
- **设备边界：** Find N2 必须实测首问完成后后台下载期间，后续 E4B turn 能继续响应；并核对下载/复用、索引构建/查询和 runtime 释放 TRACE。Android CI 不替代真实设备验收。


## 224. 2026-12-12 Local Embedding runtime session reuse (Remote implementation)

- **Task:** LOCAL-EMBEDDING-RUNTIME-SESSION-REUSE-20261212; Remote owns Dart/Native code, focused regressions, PR, docs, and CI. Local owns Find N2 measurements/TRACE.
- **Baseline:** master@3cb7428cd02aef828ac0918b79d2f5380bba5e2b; independent branch perf/local-embedding-runtime-session-reuse-20261212.
- **Root cause corrected:** the previous Native embedLocalBatch wrapper initialized the 164,626,432-byte EmbeddingGemma Engine, inferred one batch, and released it on every channel call. With the fixed maxBatchItems=1, full indexing repeatedly paid model initialization and XNNPack partitioning.
- **Implementation:** loadLocalEmbeddingModel already reuses an initialized Engine when the pinned model/asset identity matches. Batch dispatch now uses that reuse path without per-call release. The existing index builder owns a single release callback: it releases once after all document batches and before generation sealing/activation, and attempts cleanup when any batch/persistence step fails. E4B loading still releases Embedding before E4B initialization; both continue through the same process-serial Native executor.
- **Preserved contracts:** fixed EmbeddingGemma revision, byte length/SHA, tokenizer and 512-token limit, 768-dimension L2 output, maxBatchItems=1, source/chunk identity, generation checksum/atomic activation, ai_access, global AI switch, Local/Cloud routing and deterministic ranker. No new model, schema, task selection, model setting, cloud fallback, or UI surface.
- **Regression coverage:** multiple Local batches require exactly one session release after the complete generation; a second-batch failure still releases the Native runtime and leaves the staged generation FAILED. PR #855 exact HEAD CI passed all five gates (Android arm64/JVM, Flutter full regression, Dart analyze/changed tests, Fork License boundary and PR required gate); merged 2026-12-12 as master commit deda97306bdcf93d532d48b6661665cb4eda64f7.
- **Device boundary:** Find N2 cold/warm initialization, full-index elapsed time, E4B interruption/reload, peak memory, temperature/power, later vector queries and release TRACE remain LOCAL ONLY / MISSING / UNKNOWN. No performance ratio or device PASS is inferred from CI.

## 225. 2026-12-12 Cloud single multimodal model and App-owned retrieval

- **Task:** CLOUD-SINGLE-MULTIMODAL-MODEL-20261212; Remote owns resolver/UI/tests/docs/CI. No schema migration or destructive cleanup.
- **Baseline:** master@deda97306bdcf93d532d48b6661665cb4eda64f7; independent branch feat/cloud-single-multimodal-model-20261212.
- **Primary multimodal model:** one explicit TextReasoning selection. Image and Audio inherit it through resolver-generated inherit selection, not separate saved model IDs. Without a primary text model, stale explicit Image/Audio model rows are ignored. Cloud attachments are exposed only for the built-in openai-responses / openai-responses-v1 multimodal adapter.
- **Retrieval:** fixed Local EmbeddingGemma 2 remains injected by App composition, including Cloud generation; all persisted Embedding selections are ignored by the generic resolver. No separate Reranker is constructed in production chat; existing AiHybridEvidenceRankingPolicy / SourceAwareLegacyEvidenceRanker remains in use.
- **Settings:** Cloud scope lists only Cloud TextReasoning model configurations, hides per-task model assignment cards and task-kind picker, and labels the single primary model as the multimodal text/image/audio model. Creating a model automatically binds it as primary; existing alternatives expose only “设为当前云端大模型”, with current usage marked in the tile. Legacy task/model rows remain intact for compatibility but are ignored by the unified Cloud route.
- **Regression:** resolver tests cover implicit Image/Audio inheritance, legacy Image override prevention, and ignoring Cloud Embedding/Reranker rows; screen test covers hidden task pickers, hidden legacy Image model and no task-kind editing.
- **Cloud boundary/UI:** the one-time disclosure appears only when Cloud runtime is first selected. Persistent Local/Cloud configuration-boundary text and per-provider consent-status paragraphs are removed. The “数据范围授权” action and all actual consent gates remain available/enforced.
- **Production reranker callsite:** LocalAiInterviewScreen returns only its test-injected reranker seam; it no longer creates AiCloudRerankerAppIntegration from persisted task rows. A regression retains a legacy Cloud Reranker row and proves the turn still answers using deterministic App ranking. The chat E4B status indicator is read-only and contains no separate Settings navigation instruction.
- **Unchanged:** Local E4B configuration, E4B runtime, native model exclusivity, database schema, entitlement checks, credential vault, provider consent, adapter request contracts and unsupported-protocol fail-closed behavior.

## 226. 2026-12-12 Crash-resumable Local Embedding index

- **Task:** LOCAL-EMBEDDING-INDEX-RESUME-20261212; Remote owns store/builder/retrieval, regression tests, docs and CI. Local owns Find N2 kill/relaunch/elapsed-time acceptance.
- **Baseline:** master@e7a6e4f15edff833b9df27a3b50fb42923e95074; independent branch feat/resumable-local-embedding-index-20261212.
- **Restart identity:** deterministic generation ID covers Local model config/fingerprint, dimension/normalization, tokenizer, full source snapshot hash, chunker version and index schema version.
- **Upgrade compatibility:** retrieval discovers an unfinished BUILDING/VALIDATING generation by complete identity, including old timestamp-based generation IDs. If several match, the one with the most committed vectors is selected.
- **Resume contract:** reads durable vectors from BUILDING/VALIDATING, verifies exact reconstructed source/chunk metadata and contiguous prefix, reuses only verified rows, and submits only missing chunks. A full VALIDATING generation goes directly to atomic activation without re-embedding. Corrupt/non-prefix records fail closed.
- **Preserved:** SQLite vector/index schema, Float32 vectors, model bytes/SHA, tokenizer/512-token contract, 768-dimensional L2 vectors, maxBatchItems=1, Native E4B/Embedding mutual exclusion, checksum and prior ACTIVE generation.
- **Tests:** close/reopen DB with one committed legacy timestamp batch and assert only remaining 3 chunks embed; close/reopen a fully VALIDATING generation and assert zero embedding calls before activation.
- **Lifecycle limit:** the background Future stops if Android terminates the process. Committed transactions remain persisted and resume on next app entry; this does not claim OS background execution after force-stop and adds no WorkManager/notification/service dependency.



## 227. 2026-12-12 Silent background index UX contract reconciliation

- **Reason:** The implementation/UI consolidation merged after §21 / §10.10 / §18.8 had been written. Those older paragraphs still required a visible preparation/batch progress card, contradicting the user's later requirement that indexing remain silent and not disturb the assistant conversation.
- **Current contract:** The first answer completes through existing classic retrieval before fixed Local Embedding provisioning/index work starts. Full-corpus indexing is not presented as an assistant progress card, banner, batch counter or remaining-time estimate. Later turns continue using classic retrieval while no exact matching ACTIVE generation exists.
- **Internal acceptance:** Generation status and committed-vector count remain durable in SQLite. Builder/retrieval tests continue to assert phase/batch behavior, exact source/model identity, contiguous-prefix resume, atomic activation, preservation of the prior ACTIVE generation and fail-closed behavior; those internal checks are not user-facing UI.
- **Process boundary:** Android process termination stops the in-memory background Future; already committed batches remain in SQLite. The next app session resumes after the next assistant turn has completed. This is not OS-scheduled work after force-stop and introduces no WorkManager/notification/foreground-service dependency.
- **No scope expansion:** No new UI, model, worker, database schema, setting, notification or fallback is introduced. This entry only reconciles existing specification wording with the merged implementation.


## 228. 2026-12-12 Find N2 E4B Native session recovery after Embedding

- **Tracking:** GitHub Issues are disabled in this repository (Create Issue returns HTTP 410); this task is therefore registered in the Remote implementation ledger and PR # only.
- **Device evidence:** Find N2 / Android 16 trace 1454d45fba9e0a1a648e4ea92857da27 reports RETRIEVAL, CONTEXT_ASSEMBLY and MODEL_INPUT SUCCEEDED followed by NATIVE_INFERENCE UNKNOWN (NATIVE_CALL_FAILED).
- **Code evidence:** Embedding initialization releases E4B Engine/Conversation to honour memory exclusivity. Embedding release does not restore E4B. Prior ensureActiveConversation required E4B refs to be non-null and did not probe an existing Native Conversation. sendLocalReasoningMessage and attachment reasoning both pass through this boundary.
- **Implementation:** branch fix/e4b-session-recovery-after-embedding-20261212 adds a pre-inference Native Conversation health probe. If Embedding is resident, E4B Engine/Conversation is missing, or the token-count probe fails, it preserves completed transcript, releases stale E4B handles safely and reloads the fixed E4B asset through loadLocalModel using the existing preferred backend. No separate model or automatic replay is introduced.
- **Regression:** LocalAiInferenceReadinessPolicyTest covers Embedding resident, missing Native references, failed probe and healthy-runtime no-op. Exact PR HEAD CI remains the acceptance gate.
- **Preserved:** one-model-at-a-time memory contract, fixed E4B model/SHA, GPU/CPU backend preference, ai_access, pending-turn semantics, UNKNOWN execution status and the existing no-automatic-replay boundary.
- **Find N2 acceptance:** run after an ACTIVE Embedding generation and after force-stop/relaunch. Verify E4B initialization precedes generation; capture trace stage results, backend, Native logs and peak memory. Device status remains MISSING until evidence is attached.

## 229. 2026-12-12 Find N2 ROUTE-to-RETRIEVAL stall diagnostics

- **Tracking:** GitHub Issues are disabled in this repository (Create Issue returns HTTP 410); Remote tracking is in this ledger and PR #862.
- **Device evidence:** Find N2 trace 7cc0aefbbe97f6cb825b76c805f2df4c records INPUT and ROUTE SUCCEEDED only; no RETRIEVAL stage follows and the existing ACTIVE vector count remains 6801.
- **Candidate await:** _sendTextWithKnowledgeContext awaits the session-state snapshot before the retrieval method. Snapshot reads the bounded transcript and TCM task state from SQLite; neither previously had a timeout or per-step trace. Optional contextual-entry resolution also precedes retrieval.
- **Implementation:** branch diag/route-retrieval-stall-20261212 records privacy-safe route dependency start/completed/failed/timeout markers, applies 8-second bounds to the two snapshot reads and contextual-entry resolution, and adds retrieval entry/completion/failure markers. Transcript timeout remains UNKNOWN; TCM task timeout remains partial. No user text, snapshot facts, attachment data or credentials are recorded.
- **Regression:** two widget tests hold the transcript and TCM task-state futures open and prove bounded answer continuation, route timeout markers, retrieval entry and trace-content privacy.
- **Device acceptance:** reproduce with the existing 6801-vector ACTIVE generation on Find N2 and identify which exact await reaches timeout/completion. Capture trace timeline and logcat. No root cause is claimed until that evidence is observed; no unrelated routing/index redesign is included.

## 230. 2026-12-12 Find N2 E4B Native inference error details

- **Tracking:** GitHub Issues creation is disabled for this repository (HTTP 410); the Remote implementation ledger and this PR are the tracking record.
- **Device evidence:** Find N2 at master@6328ee366c1b72e0e57dfc6d5187370f1e5a3a1b: latest Push CI (Flutter, Android arm64/JVM, Fork License) PASS; no-loss upgrade PASS; ROUTE→RETRIEVAL PASS on traces e3be8b2d / 8961f0f1; two E4B text attempts FAIL after MODEL_INPUT SUCCEEDED with NATIVE_INFERENCE `NATIVE_CALL_FAILED` (about 1.1s); image/audio UNKNOWN; index performance and crash-resume MISSING because ACTIVE=6801 and no legal BUILDING generation was available.
- **Code evidence:** Kotlin `runAiTask` returns Native Exception message as MethodChannel error details. Dart assistant catches `PlatformException`, but previously traced only generic `NATIVE_CALL_FAILED`. Native message therefore reached the error presentation but not the NATIVE_INFERENCE JSONL event.
- **Recovery interpretation:** absence of `LocalAiSessionRecovery` markers means no reload-required/restored branch was observed. It does not prove the readiness guard was never invoked; a healthy-session check may return without reload. Do not label session invalidation as root cause.
- **Minimal change:** preserve the PlatformException code and bounded message in optional NATIVE_INFERENCE metadata fields `native_error_code` and `native_error_message`; keep stable `error_code=NATIVE_CALL_FAILED` and status UNKNOWN.
- **Privacy:** normalize whitespace, remove control characters, cap message at 512 characters; no chat text/prompt/response/attachment content, model assets, tokens or provider credentials. Existing Debug-only, default-off, local 500-event/7-day writer remains the only sink; no auto-upload.
- **Regression:** `AiTraceRecorder` tests cover normalization, size cap and separate stable/native codes; assistant widget test injects a PlatformException and checks code/message remain on the same trace ID's NATIVE_INFERENCE event.
- **Preserved:** all Kotlin model lifecycle, E4B/Embedding exclusivity, GPU/CPU preference, authorization, first-turn fallback, UNKNOWN/no-replay semantics, Cloud, retrieval and index contracts.
- **Next device check:** install the diagnostic build with the existing matching signer and production Key Ring; enable Debug TRACE explicitly and repeat the E4B text request once. Read local `native_error_code` / `native_error_message` for that trace_id and correlate with logcat. No fix for the underlying native error is claimed before that evidence is reviewed.

## 231. 2026-12-12 Bounded recovery for transient entitlement initialization failures

- **Task:** ENTITLEMENT-TRANSIENT-STARTUP-RECOVERY-20261212; Remote owns the Dart service policy, focused regression tests, this ledger entry and CI. Find N2 owns real Keystore/startup acceptance.
- **Evidence baseline:** master@4ac152460e7b69d7f401f65a8cda286ff80289fa. EntitlementService wrapped each platform operation in a 2-second bound; a transient TimeoutException or temporary storage/Keystore/provider failure published temporarilyUnavailable, and initialize() then cached that completed state until explicit refresh or process restart. The active Token file and issuer were observed to persist, so Token loss was not established.
- **Minimal correction:** after a full verification attempt ends in temporarilyUnavailable, perform exactly one delayed retry in the same refresh generation. Newer explicit refreshes supersede the pending retry. unlicensed, malformed/invalid/revoked/wrong-device Token, missing or invalidated device key and all other non-temporary states are not retried. No device key is created, no cached entitlement is trusted, and only a fresh complete signature/device-key verification can publish active.
- **Timeout/race contract:** every platform operation remains individually bounded by the existing 2-second timeout; the bounded retry delay is 300 ms. Token replacement and restoration await the full bounded verification rather than imposing an outer 2-second timeout that would terminate the caller's wait before the retry can complete. Existing generation checks prevent stale verification from publishing after a newer refresh.
- **Regression:** test/entitlement_service_test.dart proves an initial transient read timeout recovers on the single retry to the valid existing Token, and that a second timeout remains fail-closed. Existing no-token/no-key-creation, invalid-token, challenge-key match and token replacement tests remain in the same suite.
- **Not claimed:** this does not identify whether Find N2's transient failure is Keystore cold-start latency, provider unavailability or another platform delay. Device cold-start/re-entry repetition, existing-token preservation and Native gate state remain MISSING until the existing handoff procedure supplies real-device evidence. No UI, schema, model, runtime route, authorization entitlement or activation flow is added.

## 232. 2026-12-12 E4B structured-response prompt contract and device boundary

- **Baseline:** PR #875 merge `fbe9aca5fb37d954e4601f8d81c35ba5d12cd17c`; exact PR HEAD `c349ec5a44452738cb571159d96c9b598693d914` passed Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License.
- **Implementation:** `StructuredReasoningResponsePromptPolicy.jsonOnlyContractRule` is appended to the existing Native E4B system instruction only for turns carrying App structured-response metadata. It requires one contract-shaped JSON object and directs the model to use the contract's `INSUFFICIENT_EVIDENCE` result rather than prose when required fields cannot be supplied. A focused JVM test verifies the conditional rule. PR #870's parser tolerance for Markdown JSON fences remains in the same production path.
- **Boundary:** this is a prompt constraint plus parser compatibility, not a mathematical guarantee that E4B always obeys JSON-only output. Structured response validation remains fail-closed; malformed model output is rejected and not persisted as a successful turn. Find N2 generated-response compliance after the merged build remains MISSING until a real E4B device trace and response are captured.

## 233. 2026-12-12 D4 automatic Native readiness refresh on root-tab activation

- **Baseline:** master `12c939916d9b6756b909a88ce59c158a28b8b0e7`; the root shell uses an `IndexedStack`, so the AI screen remains mounted while Settings is selected. `initState()` therefore does not run again when the user returns to AI; a manually available status button did not guarantee the user-observed settings-to-AI handoff would synchronize automatically.
- **Correction:** `HomeScreen` supplies the current root-tab activity state to the retained `LocalAiInterviewScreen`. A false-to-true tab activation calls the existing `_refreshStatus()` only when no refresh or send is already active. It reads Native readiness; it does not import, load, release, reload or otherwise mutate E4B, and it does not clear or recreate the conversation.
- **Regression:** `home_screen_entry_test.dart` exercises Settings → AI on the real root navigation with a counting LocalAiService fake and asserts another status read occurs on return. `local_ai_interview_screen_test.dart` covers the widget's inactive-to-active transition directly.
- **Device boundary:** code/Widget regression is not proof of Find N2 runtime synchronization. Confirm after the next approved no-loss build that loading E4B in Settings and returning to the AI tab updates readiness and enables the existing composer without restart; device result remains MISSING until observed.
## 234. 2026-12-13 Find N2 2.0.0+8050 device retest report

- **Evidence source:** user-provided local Claude Code report at D:\app\output\find-n2\2026-12-13-fb37518\; Remote did not access the local evidence directory or operate the device.
- **Tested baseline:** master@fb37518dcf26ba2a7f4e0730daa2cd2ecda91bed; installed package com.nihaisha.nihaisha_app, 2.0.0+8050, APK SHA-256 2dbb5b508ab625f9e7f9c31c0976e1ce9db45f7ebd50b704791c6ddc1418285a, Debug signer SHA-256 c49d9270147c00f1ed48fd6a3d50a31786126b1d62e134188706950a6f70507d.
- **Device outcome:** D1 PASS (five startup/navigation cycles, 708B Token unchanged); D2 PASS for one turn (52.6s, trace 2d5fc2e1…); D3 REJECT (REASONING_RESPONSE_FIELD_INVALID, parseable JSON but field validation failed twice; trace 2d5fc2e1e9d967b818e162c3ccff8a47); D4 PASS (Settings→AI readiness refreshed, composer enabled); D5 UNKNOWN (temperature/peak memory/XNNPack init counts missing); D6 MISSING (ACTIVE=6801 preserved, no full rebuild/force-stop resume test); D7 PASS (~0.13s); token keyboard UNKNOWN; Cloud text + Local Embedding MISSING.
- **Interpretation:** the 4096-token budget issue was not observed in the one tested turn, but this is not an exhaustive context test. D3 is a real remaining rejection; syntactically valid JSON is insufficient if required V1 fields/types or evidence links fail validation. D6 does not prove the post-#880 progress UI because the tested build predates #880.
- **Next build requirement:** installed versionCode is now 8050. The next no-loss package must be 2.0.0+8051; do not reuse 8050, downgrade, uninstall or clear app data. Keep signer, applicationId, production Key Ring, Token, E4B, EmbeddingGemma and ACTIVE generation unchanged.
- **Privacy/data boundary:** no Token, private key, provider secret, database content, model binary or conversation text was copied into this ledger.

## 235. 2026-12-13 Next no-loss device build baseline 2.0.0+8051

- **Reason:** Find N2 local retest report establishes installed versionCode=8050; Android requires a strictly higher versionCode for in-place upgrade. The existing version policy requires monotonic build numbers for the shared applicationId.
- **Change:** increment only the app build number from 2.0.0+8050 to 2.0.0+8051 in the single source pubspec.yaml and synchronize README/version policy/unique device handoff. Product versionName remains 2.0.0. No application feature, model, runtime, schema, signing identity, provider or user setting changes.
- **Gate:** test/version_source_policy_contract_test.dart and tool/check_version_source.sh must pass. 2.0.0+8051 is PREPARATION / NOT RELEASED; it is not an APK build or release claim.
- **Install preconditions:** current master Push Flutter and Android arm64/JVM plus Fork License must be SUCCESS; device versionCode/signer and existing local Debug keystore must be re-read; production Key Ring issuer must match the existing Token. Only then may the approved no-loss arm64 build be installed with adb install -r.
## 236. 2026-12-13 D3 structured response contract follow-up

- **Device evidence baseline:** Find N2 on 2.0.0+8050 / code master@fb37518 returned parseable JSON but rejected it with REASONING_RESPONSE_FIELD_INVALID twice; trace 2d5fc2e1e9d967b818e162c3ccff8a47. The device result remains REJECT until a new installed build passes the existing full decoder/adapter validation and persists/displays normally.
- **PR #881 merge:** commit 0949e36b26d776bd557b0b99ec3b8fba10fa07fd specifies exact V1 field types/enums, valid minimal JSON envelope, string-array shapes, and evidence ID scope in both Native prompt and request-local response metadata. No response codec/adapter relaxation.
- **PR #883 merge:** commit 886ed6336665de59ed73544557b160d205b15892 explicitly requires an evidence-backed ANSWER to cite at least one real rankedEvidence[].evidenceId when rankedEvidence is non-empty. Empty references are permitted only when no ranked evidence exists (or responseKind is not an evidence-backed ANSWER). The Native policy and Dart request formatter carry the same condition, with paired Kotlin/Flutter regressions.
- **Validation:** PR #883 exact HEAD 412eaeb9e8ecf43292aff65e64899016864d071a passed Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License. Merge-commit Push CI must still be checked separately.
- **Preserved:** ReasoningResponseCodec, ReasoningKnowledgeAnswerAdapter, evidence allowlists, citation verification, fail-closed rejection, UNKNOWN/no-replay, action proposal explicit confirmation, model/token budget, entitlement and database contracts are unchanged.
- **Not claimed:** prompts constrain model behavior but cannot guarantee an E4B completion. D3 device re-test remains MISSING/REJECT until the exact 8051 build returns a response accepted by the existing full V1 validator. No retry or response-validation bypass is added.

## 237. 2026-12-13 About page brand mark background removal

- **PR #882 merge:** commit 84104c54197eee24ec8c8bb0b3cd81650a54d5da wraps only the About-page use of the existing launcher PNG with a ColorFilter matrix that removes the cold-white tile while preserving the existing red mark and antialiased edges.
- **Preserved:** Android launcher/adaptive icon resources and background remain unchanged; no new image asset, package dependency, provider, setting or model is added. Widget and decoded-pixel regression verifies filtered canvas corners are transparent and red mark pixels remain.
- **Device boundary:** tested 8050 APK predates #882; the corrected About-page logo remains MISSING on Find N2 until verified on the next approved no-loss 8051 build.

## 238. 2026-12-13 D3 field-level rejection diagnostics

- **Device evidence:** Find N2 2.0.0+8050 / master@fb37518dcf26ba2a7f4e0730daa2cd2ecda91bed returned parseable JSON twice but the existing V1 codec rejected it as REASONING_RESPONSE_FIELD_INVALID; trace 2d5fc2e1e9d967b818e162c3ccff8a47. The response body, prompt and field values are not stored here.
- **Remote correction in PR #885:** split the existing aggregate check into seven equivalent fail-closed checks and return only the failing field name (responseKind, status, segments, referencedEvidenceIds, unknowns, conflicts, or omittedEvidenceIds). No model-provided value or conversation content is included in diagnostics.
- **Preserved:** all required fields, enum/type rules, non-empty segment requirement, duplicate checks, ranked/known evidence binding, source provenance, action allowlists, UNKNOWN/no-replay and successful-history persistence behavior remain unchanged.
- **Validation:** exact-HEAD checks must all pass after the ledger correction; current Find N2 result remains REJECT until a new 2.0.0+8051-or-later installed build returns a response accepted by the unchanged full decoder/adapter and displays/persists it normally.

## 239. 2026-12-13 D3 constrained JSON generation merged

- **Merge baseline:** PR #886 exact HEAD `2c9d08b3242fd57a3e3d52ca311cd082aeeb092d` passed Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License; squash merge `35616118a58316a78a1b1a60f0b63c959049cfea`. PR #885 exact integrated HEAD `393d5f7e74ba1ef441d0f9d8ec455736aef594fd` independently passed the same five gates; squash merge `5dc74a933871eb135e262b78cbfc556396de37e2`.
- **Constrained generation:** the existing LiteRT-LM 0.18.0 `ResponseFormat.json` API is applied to the existing structured text/image/audio turns. The schema binds the response requestId, constrains the V1 envelope, response-kind/status enums, required fields and attachment shape. It adds no model, package dependency, user option or new runtime route.
- **Supported-schema boundary:** LLGuidance's supported subset does not include JSON Schema `uniqueItems`; the Native schema does not emit it. The unchanged Dart `ReasoningResponseCodec` remains responsible for duplicate list rejection and all semantic/request/evidence/provenance checks. No validation bypass was added.
- **Runtime compatibility:** the application does not opt into speculative decoding/MTP. Keep it OFF with this LiteRT-LM 0.18.0 constrained-decoding path; do not enable MTP together with `ResponseFormat.json` until the upstream incompatibility is resolved and the exact E4B device/model combination is qualified.
- **Field diagnostics:** PR #885 now exposes only the failed field name for the seven existing structural checks; it never logs a model field value, prompt or response body. It is diagnostic, not a relaxation.
- **Device boundary:** the only supplied Find N2 test is 2.0.0+8050 / `fb37518`, before #881–#886. D3 remains REJECT on that build. It remains MISSING/REJECT until a no-loss 2.0.0+8051 build runs text, image and audio structured turns and the unchanged full Dart codec/adapter accepts and persists/displays the result. CI success is not device acceptance.
- **Next build:** device-reported installed versionCode is 8050; use 8051 from current `pubspec.yaml`, retain the existing signer/production Key Ring/Token/models/ACTIVE generation, and verify current master Push Flutter, Android arm64/JVM and Fork License all SUCCESS before `adb install -r`.


## 240. 2026-12-14 Find N2 2.0.0+8051 About 页面无损验收与 8052 交接

- **设备证据来源：** 用户提供的 Find N2 本地 Claude Code 实测报告；设备标识 `b2b45b8f`，型号 PGU110。Remote 未直接访问本地证据目录。
- **构建来源：** PR #888 exact HEAD `21d3905e7065bfa0721fe113c957ad0fdfd2d6d6`；PR #888 已 squash merge 到 master，merge commit `be81854fb56b33ca359ca3fb11fef537187c3d01`。设备当前安装内容来源于该 #888 分支 APK。
- **APK 身份：** package `com.nihaisha.nihaisha_app`；version `2.0.0+8051`；APK SHA-256 `1975e99d3919e838792c41caca061e05cfa7f9df0be77600f803f16f7a999f9a`；signer SHA-256 `c49d9270147c00f1ed48fd6a3d50a31786126b1d62e134188706950a6f70507d`。设备安装后从 `/data/app` 拉回包与本地 APK 完全一致。
- **设备结果：** 原位 `adb install -r` PASS；About Logo 浅/深色主题均 PASS；About 页面背景浅/深色均 PASS；当前专业版授权有效、Token 输入区域隐藏，Token 键盘 NOT_APPLICABLE；未卸载、未清数据、未换 signer，既有 ACTIVE generation `local-embedding-1796989903301446` / 6801 vectors 未改变。
- **证据文件：** `D:\app\output\find-n2\2026-12-13-logo-branch\about-light-8051.png`、`about-dark-8051.png`、`settings-auth-hidden-8051.png`。本地报告称临时文件已删除；已合并本地分支列表仅 master，无可删除项，worktree 使用的分支保留。
- **PR #888 集成门禁：** 精确 HEAD 的 Branch validation、Flutter regression、Android arm64/JVM、PR required gate 和 Fork License 全部 SUCCESS；Find N2 的 #888 About 页面实测现已 PASS。仅记录本次真实覆盖的项目，不将 D3、媒体、索引性能、断点续建或 Cloud+Local Embedding升级为 PASS。
- **下一版本约束：** 当前设备已安装 versionCode 8051，下一次 no-loss build 必须使用 `2.0.0+8052`；保持 applicationId、原 signer、Token、E4B、EmbeddingGemma 和 ACTIVE=6801。不得用 CI ABI 验证 APK 安装。
- **并行集成状态：** PR #889 exact synced HEAD `9718d341bc822e7a7532e35f47822fedf3a34b2e` 五项门禁均 SUCCESS，已于 merge commit `1a2056989a3d252654dad80d4614f0b39e82404f` 合入；其 master Push Flutter / Android arm64-JVM / Fork License 均 SUCCESS。PR #890 exact HEAD `7632586dcb49b3c399585a587f1f16dfe212e4a3` 的 Branch validation、Flutter regression、Android arm64/JVM、PR required gate、Fork License 全部 SUCCESS，已于 `ad21f3aaa7bdffe681e506cc5ec5ef7e79f9551e` 合入；统一版本源现为 `2.0.0+8052`。PR #891 的 4096-token UNKNOWN 预算修复正在同步到该最新主线，并将在同步后的精确 HEAD 上重新执行全部门禁。
- **后续条件：** PR #891 同步后的五项门禁通过并合入后，必须确认最终 master Push Flutter、Android arm64/JVM、Fork License 全部 SUCCESS，才允许本地使用原签名构建 8052。8051 设备报告未测试结构化 D3、首次索引性能/自然断点续建、图片音频和 Cloud 生成 + Local Embedding；仍按 MISSING/UNKNOWN 处理。


## 241. 2026-12-14 Find N2 8052 no-loss build version-source integration

- **Baseline:** PR #888 merge `be81854f`, PR #889 merge `1a205698`; PR #890 exact HEAD `7632586dcb49b3c399585a587f1f16dfe212e4a3` passed Branch validation, Flutter regression, Android arm64/JVM, PR required gate and Fork License, then squash-merged as `ad21f3aaa7bdffe681e506cc5ec5ef7e79f9551e`.
- **Version:** the single `pubspec.yaml` source and README, version policy, device handoff and ledger now report `2.0.0+8052`; the user-reported Find N2 installed baseline remains `2.0.0+8051`. `version_source_policy_contract_test.dart` verifies the exact 8051-to-8052 next no-loss transition.
- **Scope:** version/document/test-only. No Dart/Kotlin runtime, model, database, authorization, applicationId, signing identity, UI, or device data changed. 8052 is a candidate source version, not an APK build or installed release.
- **Merge gate:** PR #890 merge-commit Push Flutter regression, Android arm64/JVM and Fork License all SUCCESS. The next 8052 device package must include the later PR #891 Native token-budget correction and be built from the final current master after its own Push CI passes.
- **Device constraints:** preserve applicationId `com.nihaisha.nihaisha_app`, signer `c49d9270147c00f1ed48fd6a3d50a31786126b1d62e134188706950a6f70507d`, existing professional Token, E4B, EmbeddingGemma and ACTIVE generation 6801. Install only by `adb install -r`; no uninstall, data clear, same-version overwrite, signer change, or CI ABI APK installation.

## 242. 2026-12-14 Local E4B UNKNOWN token-observation fallback bypass

- **Baseline:** master@ad21f3aaa7bdffe681e506cc5ec5ef7e79f9551e (PR #888 About true-alpha asset, PR #889 Markdown/silent-index correction, and PR #890 version 8052 preparation merged).
- **Defect:** `LocalAiMessageInputPolicy.boundedRetrievedContext` returned the legacy 7,000-character retrieved-context cap unchanged whenever both `modelContextLimitObservation.maxContextTokens` and the current Native `Conversation.getTokenCount()` were UNKNOWN. This bypassed the known LiteRT-LM enforced 4096-token ceiling precisely when both observations were unavailable. The same method also raised any smaller positive model-declared context limit to at least 1024 via `coerceAtLeast(1024)`, contrary to its documented “smaller declared limit wins” rule.
- **Correction in branch:** when the live Conversation token count is UNKNOWN, omit only additional retrieved-evidence text for that turn instead of fabricating a zero-token cache estimate. When the live count is observed but ModelInfo metadata is UNKNOWN, apply the existing 4096 fallback and enforce the lower of the declared and Native hard limits. Remove the artificial 1024 floor.
- **Preserved:** completed Native transcript and SQLite history are unchanged; no old turn is removed, truncated or replayed. The current user text, SessionState and structured protocol are not silently altered. No model, tokenizer, Provider, database schema, UI, retry loop or configuration is added.
- **Regression:** `LocalAiConversationHistoryPolicyTest` covers UNKNOWN live count, fallback 4096 when ModelInfo is unknown but KV count observed, and a smaller 512-token model declaration. This is a prompt-input policy unit test; it does not establish the full E4B prompt fits on Find N2.
- **Device boundary:** prior user-reported 8051 acceptance covers About Logo/background and data integrity, not long-history 4096-token budgeting. D3/long-context remains MISSING until Find N2 TRACE records live KV tokens and a structured text turn passes without Native INVALID_ARGUMENT. If actual model system/SessionState/protocol content itself exceeds the enforced ceiling, diagnose that exact input segment with device evidence before further changes; do not truncate completed history speculatively.


## 243. 2026-12-14 PR #891 合入与 8052 本地设备验收放行

- **当前主线：** PR #891 已 squash 合入，最终 master 为 `04b2ca662f2223238ea1a62f6db2fbfba618548b`。该提交将 Native 会话 Token 数 UNKNOWN 时的额外 RAG 注入改为本轮省略，并在 ModelInfo UNKNOWN、Native KV count 已知时使用 4096 hard-cap；小于 4096 的模型声明上限优先。
- **PR 精确 HEAD 门禁：** #891 精确 HEAD 的 Branch validation、Flutter regression、Android arm64/JVM、PR required gate、Fork License 均 SUCCESS。合入后 master Push workflow `49204956828` 的 Flutter regression 与 Android arm64/JVM 均 SUCCESS；Fork License workflow `49204956869` SUCCESS。Push 事件中 PR-only Branch validation / PR required gate 为 SKIPPED，不将其写成 PASS，也不影响已通过的 PR 门禁。
- **设备构建边界：** 当前版本源为 `2.0.0+8052`，Find N2 最新用户报告的安装版本为 `2.0.0+8051`。8052 目前只是主线版本源，不是 CI 可安装包，也尚无本轮本地签名 APK；Android CI APK 仅用于 ABI/JVM 验证。只有本机现有 Debug signer、生产 Key Ring/现有 Token issuer、设备 applicationId 与 versionCode 预检均匹配，才可按唯一设备交接单执行原签名 `adb install -r`。
- **本次未宣称设备通过：** D3 结构化文本/媒体回答与 Markdown 展示、4096 长上下文、EmbeddingGemma 首次/完整索引耗时与资源占用、BUILDING 中断后的续建、Cloud 单一生成模型 + Local EmbeddingGemma 均须在 8052 真机产生新的脱敏 TRACE / 设备记录；历史 8050/8051 结果与本次 CI 不得替代。
- **范围：** 本节只登记已合入代码与 CI 证据、明确设备放行边界；不新增功能、模型、UI、配置、数据库字段、后台 Worker 或设备操作。Find N2 的唯一交接单仍由本地设备执行者更新；不得由 Remote 虚构或改写设备证据。


## 244. 2026-12-14 Find N2 2.0.0+8052 实机结果回填与剩余缺陷

- **来源：** 用户提供的本地 Claude Code 设备报告；Remote 未直接操作设备或读取本机证据文件。设备细节与状态同步登记至唯一交接单 §32。
- **包身份/无损：** Find N2 PGU110，`2.0.0+8052` / versionCode 8052；APK SHA-256 `8a87b17c50a8e3c559a3b2c3a518619a5c868fbd0dea22297d6e41fabd37a641`；signer `c49d9270147c00f1ed48fd6a3d50a31786126b1d62e134188706950a6f70507d`；据报告 `adb install -r` 覆盖升级成功，未卸载/清数据。
- **设备 PASS：** D1 启动/授权；短上下文 D2（三轮、没有 4096 INVALID_ARGUMENT；不代表近上限长上下文）；D3 两轮结构化文本回答均通过 V1 校验及持久化；Markdown；D4 Settings→AI 状态同步；一张合成图片理解；Token/两个模型文件/ACTIVE=6801 保持。
- **设备 REJECT：** E4B 音频：首轮 `REASONING_RESPONSE_INVALID_JSON`；后两轮转写复述上一轮中医回答，未转写播放的“一二三四五 / 天气晴朗”。结构化协议允许响应返回不表示音频已被正确理解。
- **设备 UNKNOWN：** D5 性能仅部分观测：推理 76–95 秒，PSS 2,662,408 KB、RSS 2,792,700 KB、电池 28.8°C、热区 35.5–37.0°C；无校准的内存峰值及完整温度/初始化计数。
- **设备 MISSING：** D6 没有自然 BUILDING，故首次索引耗时、Native Embedding 初始化次数和断点续建均未测试；Cloud+Local Embedding 因没有 Provider/凭据配置未测试；近 4096 长上下文也未覆盖。
- **数据边界：** Token 708 bytes、E4B 3,659,530,240 bytes、EmbeddingGemma 164,626,432 bytes、ACTIVE generation `local-embedding-1796989903301446` / 6801 vectors 未改变；本次没有删除或重建用户数据。
- **Remote 后续：** 已开独立 PR #893 修正现有 ASR 提示和配套单测；仅修改请求指令，要求当前音频作为唯一转写来源、简体中文 ASR、数字规范及历史对话隔离。保留既有 16 kHz mono WAV、Native AudioFile、V1 结构验证、ai_access 和 no-replay。PR 合并后仍需 Find N2 复测，不能将当前 REJECT 预先改成 PASS。
- **并行剩余项：** 模型下载当前只有 Hugging Face 固定 URL（30s connect / 180s read），没有 Range 续传、镜像或用户选择本地文件能力；Embedding 离线导入会增加新的用户入口，本轮未擅自实现。候选方案与风险在本轮回复中说明，实施须先取得用户对新增入口的明确授权。


## 245. 2026-12-14 Find N2 8052 已安装后的 8053 无损复测版本准备

- **设备基线：** 用户提供的 Find N2 8052 报告已登记 §244 / 交接单 §32；当前安装 versionCode=8052，APK SHA-256 `8a87b17c50a8e3a559a3b2c3a518619a5c868fbd0dea22297d6e41fabd37a641`，原 Debug signer `c49d9270147c00f1ed48fd6a3d50a31786126b1d62e134188706950a6f70507d`。
- **版本修改：** 仅递增唯一版本源 `pubspec.yaml` 从 `2.0.0+8052` 至 `2.0.0+8053`；同步 README、版本规范、唯一设备交接单、版本契约测试和本台账。versionName=2.0.0、applicationId、签名、模型、运行时、数据库、授权和 UI 均不变。
- **原因：** 8052 已安装，Android 原位覆盖要求更高 versionCode；不能在同号 8052 上覆盖新的音频代码，也不能通过卸载/清数据回避系统限制。
- **验收门槛：** `test/version_source_policy_contract_test.dart` 与 `tool/check_version_source.sh` 必须通过；PR 精确 HEAD 全部必要门禁 SUCCESS，合并后 master Push Flutter / Android arm64-JVM / Fork License SUCCESS。8053 仅是候选源码版本，不是 APK 或 Release。
- **音频修复集成：** PR #893 精确 HEAD `c25a865c9300f7b44c469bc6664c9af8af71a708` 的 Branch validation、Flutter regression、Android arm64/JVM、PR required gate、Fork License 五项均 SUCCESS；已 squash 合入为 `a72cac594c4877c12a5e8e0e9859a334a59f5f7d`，当前 master 已包含该修复。
- **8053 版本分支同步：** PR #895 原版本分支已在远端同步到 #893 合并后的 master，集成提交为 `600517b47ea39613a32a57c85a44829bbdc4b67d`（master 为第一父提交、原版本分支为第二父提交；未强推）。比较结果仅有既定六个版本/交接文件差异，ahead 10 / behind 0。随后同步修正了设备交接单中已过期的 #893 状态和 master 基线；CI 必须以 PR #895 当前 HEAD 为准，不能沿用任何同步前 SHA 的门禁结果。
- **设备后续：** PR #895 当前 HEAD 五项必要门禁全部 SUCCESS 并合并后，确认合并后最终 master Push Flutter、Android arm64/JVM、Fork License 全部 SUCCESS，再以最新 master 原 Debug signer/生产 Key Ring 本地构建 8053。安装前复核设备版本、签名、Token、E4B、EmbeddingGemma 和 ACTIVE=6801；只允许 `adb install -r`。不得卸载、清数据、换 signer、重导模型或删除 ACTIVE generation.


## 246. 2026-12-15 Find N2 8053 实机验收与 Assistant 文字输入决策

- **设备来源：** 用户提供 Find N2 PGU110 实测报告。`2.0.0+8053` / versionCode 8053，applicationId `com.nihaisha.nihaisha_app`，signer `c49d9270147c00f1ed48fd6a3d50a31786126b1d62e134188706950a6f70507d`；APK SHA-256 `00a6388690485c6105cbbfcc2df7013b2479e110a9c4d301a9aa38851a852c74`，大小 136,615,502 B，arm64-v8a only，apksigner verify PASS。
- **覆盖升级/数据：PASS（据报告）。** `adb install -r` 成功，设备实读 8053，回拉 base.apk 与本地 APK 逐字节一致。Token 708 B、E4B 3,659,530,240 B、EmbeddingGemma 164,626,432 B、ACTIVE `local-embedding-1796989903301446` / 6801 vectors 未改变；会话 65→67、消息 64→78 仅为本轮测试新增。
- **音频：REJECT。** 实际音源已进入录音。首次 transcriptDraft 插入音源不存在的“你好”；segments 重复同一转写；同会话下一条音频复读上一轮内容，被 `REPEATED_OUTPUT_LOOP` fail-closed 拒绝。结构化 V1 通过不能证明 ASR 正确。
- **用户决定：** 关闭 Assistant 语音问答，统一文字输入。新工作分支 `fix/assistant-text-only-input-20261215` 移除 Assistant 对话页录音控件、录音器实例、麦克风权限请求、录音状态/临时文件和 Cloud Audio dispatch；文字与既有图片附件保留。旧音频数据/DTO/历史读取兼容不删除；不触碰其它页面/媒体能力、模型资产或数据库 schema。
- **验收：** Widget 测试覆盖 Assistant composer 无录音控件、文字输入仍启用、发送有效；图片路径仍有既有回归；Cloud Audio Task 不再从 Assistant 启动，内部遗留 audio attachment fail-closed。最终以精确 PR HEAD CI + 8054 Find N2 真机复测为准。
- **清理：** 据用户报告，本地已合并分支列表仅 master，无待删分支；本轮临时 worktree/测试音频/XML/任务目录已清理，TRACE 已关闭。铃声通道调试期可能到 16/16，原值未知，不声称已精确恢复。


## 247. 2026-12-15 Find N2 8053 已安装后的 8054 无损验收准备

- **版本：** 唯一版本源 `pubspec.yaml` 从 `2.0.0+8053` 提升为 `2.0.0+8054`，同步 README、版本规范和既有版本源契约测试。versionName、applicationId、signer、数据库 schema、Token、E4B、EmbeddingGemma、授权与 ACTIVE generation 均不变。8054 仅为 PREPARATION / NOT RELEASED。
- **范围：** 8054 验收仅验证 Assistant 文字输入、原有图片输入、文本回答 V1 协议/展示/持久化、历史兼容和数据无损；语音问答已按用户决定关闭，不再列为需要恢复/调优的功能。
- **放行：** 当前文字输入修复 PR 精确 HEAD 五项门禁全部 SUCCESS 并合并；最终 master Push Flutter、Android arm64/JVM、Fork License 全部 SUCCESS；本机只读核验设备 versionCode 8053、原 Debug signer、生产 Key Ring、Token 和模型身份后，才允许本地构建并 `adb install -r` 8054。
- **禁止：** 不卸载、不清数据、不换 signer、不重导 Token/模型、不删除 ACTIVE=6801，不安装 Actions ABI 验证 APK。


## 248. 2026-12-15 Assistant 约 75 秒响应时间证据缺口与处理

- **现有证据：** 8052 报告 E4B `NATIVE_INFERENCE` 约 80.1 秒，D5 报告推理约 76–95 秒；8053 报告 Assistant 实际运行后端 CPU。未报告保存的 `preferredBackend`、GPU fallback reason 和完整阶段耗时。
- **索引边界：** 现有完整模型方案 §21 要求本轮答复结束后才启动 Embedding 下载/索引构建；故不能仅以索引历史耗时解释当前回合约 75 秒等待。
- **下一动作：** 本地只读采集同一 trace 的 INPUT / ROUTE / RETRIEVAL / MODEL_INPUT / NATIVE_INFERENCE / FINAL_RENDER 耗时、Native backend、preferredBackend、backendFallbackReason、KV token observation；使用同一文字、同一上下文在现有 GPU/CPU 设置间可逆 A/B，并恢复原偏好。没有采样的指标保持 UNKNOWN。
- **性能边界：** 保留 E4B、FLOAT32 GPU 正确性保护、当前输出/上下文/证据、V1 结构化校验、重复输出门禁、no-replay 与历史兼容。不得缩小模型、减少输出、删证据或放宽校验来制造表面提速。若需要 CPU thread / LiteRT-LM / MTP 代码优化，先验证锁定 API、JSON constrained decoding 兼容和设备质量，再建立独立实现批次。


## 250. 2026-12-16 工作流集成：#899 索引测试与 #900 延迟 TRACE

- **#899（索引断点续建测试）：** PR 合并为 `90251eb2d46316c257f5f9b62ebf20e5fcc7fb87`。纯测试切片，4 条 fail-closed 断言（重复启动 ACTIVE 拒绝、非前缀续建拒绝、chunk 身份重绑拒绝、可续建发现要求精确 model fingerprint）；Branch validation、Flutter regression、Android arm64、Fork License、PR required gate 五项 SUCCESS；生产代码零改动，ACTIVE=6801 未动。
- **#900（延迟 TRACE）：** PR 合并为 `142082d2f6d67fb0028fa76327da3602676d7696`。在 Native 结构化推理调用处记录 `stage=dispatch`、`route=native_reasoning_channel`、`duration_ms` 与 `backend`；TRACE 默认关闭，未新增/改名 schema，推理/采样/输出/证据/结构化校验不变。行为级测试（注入 recorder，断言每轮恰好 1 条 dispatch 且 backend 原样透传；删除生产 record 会使测试变红）与生产改动配对，五项门禁 SUCCESS。
- **8052 证据复核：** 成功轮 `30d85c0f` MODEL_INPUT→NATIVE_INFERENCE 80.12 s（整轮 81.24 s）、`89f635a7` 99.22 s（整轮 100.36 s）；RETRIEVAL 31–358 ms；约 98.7% 时间落在该区间（仍含 Dart decode/finalize/SQLite，是 Native 生成上界，prefill/decode 拆分 UNKNOWN）。8052 CPU 为用户设置偏好而非 GPU fallback（所选后端 CPU、无 fallback 红字）；GPU 实际初始化与性能仍 UNKNOWN。
- **PR #898（MTP）：** 已同步到 master `90251eb2`，head `ddf1babac2ff960db4a41a01f34b9ff795a0abc1`，11 文件；4 处 EngineConfig 全接入、`lenience=0.0f`、FLOAT32 GPU 保护与 4096/ResponseFormat 未动；五项门禁 SUCCESS、MERGEABLE/CLEAN。**按用户决定保持 OPEN**：MTP ON/OFF 真机耗时、PSS/RSS、温度、多轮结构化质量尚未验收（当前 Find N2 未连接），不得以 CI 合并。
- **下一动作：** Find N2 连接后按 8054 流程无损安装，先做 CPU/GPU 与 MTP ON/OFF 受控测量并采集 dispatch/阶段耗时；索引真机 kill/relaunch 续建、下载断点续传与 D5/D6 能力审计仍 MISSING/UNKNOWN。


## 251. 2026-12-16 E4B MTP Find N2 真机对照（PR #898 保持 OPEN）

- **构建：** PR #898 head `ddf1babac2ff960db4a41a01f34b9ff795a0abc1`，LiteRT-LM 0.20.1；同一分支构建 MTP ON（`enabled=true`）与 OFF（仅本地 `enabled=false`，未提交）。两 APK 均 2.0.0+8054、Debug signer c49d…507d、仅 arm64-v8a；ON SHA-256 `c3021978…`，OFF `a50eac3e…`。8053 → `adb install -r` Success，Token 708 B、E4B/Embedding 大小与 mtime、ACTIVE local-embedding-1796989903301446/6801 全程未变。
- **测量（Find N2，CPU 偏好，TRACE，新会话，同一英文问题）：** ON MODEL_INPUT→NATIVE_INFERENCE 60.46 s / 57.03 s（整轮 61.62 / 58.18 s）；OFF 64.75 s / 63.53 s（整轮 65.89 / 64.34 s）。均值 ON 58.75 s vs OFF 64.14 s，约 -8.4%；短回答、单机、各 2 样本。
- **质量：** 4 轮均 V1 RESULT_VALIDATION/PERSISTENCE SUCCEEDED、UI 正常渲染，结构化中文三段回答，未见复读或拒答；constrained decoding 未被 MTP 破坏。
- **资源：** ON 推断后 PSS 3,618,704 KB（单轮）/4,200,711 KB（二轮）；OFF 单轮 2,662,488 KB（最接近同相位对照约 +0.96 GB / +36%）。温度 ON 23.8/24.8 °C、OFF 25.7 °C，无过热信号。内存升高信号明显，需匹配相位复测与 Native 分配分析。
- **判定：** 速度有改进信号，但“内存无可接受回归”未满足；**PR #898 保持 OPEN，不合并**。未测 prefill/decode 拆分、token 数、GPU 路径、同会话多轮压力与长时间稳定性。
- **设备恢复：** 对照完成后已重装官方 master `6126dbb9` 构建的 2.0.0+8054（MTP 未合并代码不留设备），随后再核 Token/模型/ACTIVE。

## 252. 2026-12-27 Native 输入预算：会话结构化记忆按精确 Token 预算压缩；单次 Native 提示统一预算门

- **基线：** `master@67706317ab8a3eb0125e78dde45526751bc93027`；分支 `fix/ai-input-budget-session-state-20261227`。只改 Native 输入预算预检（Kotlin）与测试，不改模型、4096 上限、Schema、证据校验或 no-replay 语义。
- **真实缺陷（Find N2，20261226-r2）：** 同一会话第 2 轮后再点「问 AI 解读当前方剂」，`SessionStateSnapshot` 随会话 user_original facts 增长（会话状态 136 → 293 → 402 tokens）；`requiredContext` 路径清空历史后仍 4117 / 4187 > 4096，被 `AI_INPUT_BUDGET_REQUIRED_EVIDENCE_EXCEEDED` 失败关闭，多轮对话被阻断。原因是 `LocalAiMessageInputPolicy.prepare` 只压缩 history 与检索 context，从不压缩可选会话记忆。
- **修复：** `LocalAiMessageInputPolicy.prepare` 在历史清空后、必需证据仍无法完整进入预算时，用真实 SentencePiece tokenizer 对可选的 sessionState 做整行前缀压缩（保留头部与尽量多完整行，尾部追加显式 `sessionStateOmissionMarker` 提示；连提示都放不下则整节省略，不强塞 marker）。必需证据、当前问题、系统指令、结构化协议永不裁剪；仍放不下则保持 fail-closed。新增 `LocalAiPreparedMessage.sessionStateTruncated` 与 `reasoning_budget` 日志字段 `sessionStateTruncated=`。
- **单次 Native 提示统一预算门：** `resolveAssistantIntent`、`extractBaziSlots`、`understandTcmInterviewAnswer`、`extractSymptoms` 四条只受字符上限约束的 Native 单次提示，在创建会话前用同一 tokenizer + 同一 `templateOverheadReserveTokens` 计 `prompt + systemInstruction`，超 4096 抛 `AI_INPUT_BUDGET_EXCEEDED`（未调用本地模型），不再依赖引擎 `INVALID_ARGUMENT`。
- **测试：** `LocalAiMessageInputPolicyTest` 新增 requiredContext 会话记忆压缩（整节省略 / 整行前缀+marker / 超长事实行 / 可选路径 / 多轮 requiredContext / 单次提示门）用例；`gradle :app:testDebugUnitTest --no-daemon --offline` 全量 213 条通过、0 失败。
- **验收：** 待 PR 五项门禁；Find N2 实测（同一会话多轮方剂解读不再被预算门拒绝、`sessionStateTruncated` 日志）仍为 MISSING，需设备验证。

## 253. 2026-12-27 单次 Native 提示词的 4096-token 前置预算门禁

- **主线程基线：** `origin/master` = `67706317ab8a3eb0125e78dde45526751bc93027`。该基线的主推理路径（`sendLocalReasoningMessage` / `sendLocalReasoningAttachmentMessage`）已用钉住的 Gemma SentencePiece tokenizer（`LocalAiGemmaSentencePieceTokenizer`，fixture sha256 `e594c8a9…`）在 `prepare()` 中按 system/history/sessionState/context/protocol/user 各段精确计数，加 `templateOverheadReserveTokens=320` 与 `outputReserveTokens=512`，`totalReserved > 4096` 或 `inputTokens > 4096` 时在 `sendMessage` 之前 fail-closed。
- **缺陷：** 四个单次 Native 提示词（`resolveAssistantIntent`、`extractBaziSlots`、`understandTcmInterviewAnswer`、`extractSymptoms`）不经过 `prepare()`，此前只有字符上限，没有任何 token 预算检查；合法上限输入用真实 tokenizer 实测：意图分类 4221 tokens（template 412 + system 33 + 2000 汉字 1727 + 6 候选 JSON 2049）、问诊槽位 7060（含 5000 汉字 user_context 4166）、症状整理 12720（含 10000 汉字 source 8636 与十问 schema ≈1036）、八字参数 2274。前两者与历史设备值 `4242 >= 4096` 同类，超过后直接进入 `sendMessage` 由 LiteRT-LM prefill 以 `INVALID_ARGUMENT` 拒绝（`tasks.cc: num_tokens >= max_num_tokens(4096)`）。
- **口径核对：** 4242 是 LiteRT-LM 自身 tokenizer 对完整输入（system + history + modelInput + chat template/约束 schema）的计数（prefill 报错原值）；App 侧精确 tokenizer 与 Native 实测一致（Find N2 r4：内容 3258 tokens → Native prefill 3271，差 13；旧校准差 304），320 模板预留与 512 输出预留提供余量。历史官方 8054（master `6126dbb9`）仍是 617 行字符启发式（`chars/2` 估固定段且不计 system 1281 tokens、无总和检查），是旧 APK 上 4242 类错误的口径来源。
- **修正（本分支 `fix/ai-single-shot-budget-gate-20261227`）：** 新增 `LocalAiSingleShotPromptBudgetPolicy`：`evaluate()` 用同一真实 tokenizer 计 prompt + system 并加模板预留 320，`inputTokenCount >= 4096` 或 `inputTokenCount + 512 > 4096` 即抛 `AI_INPUT_BUDGET_EXCEEDED`；`sendChecked()` 是唯一生产发送形态——先计数/记日志（`single_shot_budget`），再 `createConversation`/`sendMessage`/`close`，超预算时不创建会话、不调用 send。四个单次路径全部改走 `sendChecked`。按 LiteRT-LM `>= 4096` 语义，4095 为 Native 可接受上界；默认合同额外保留 512 输出余量（有效上界 3584）。
- **保留：** 不新增模型/依赖/配置/数据库字段/后台任务；不裁剪单次提示词内容、不降级结构化校验/证据绑定；推理路径 `prepare()` 合同与校验不变；Dart 侧已存在的 `AI_INPUT_BUDGET_EXCEEDED` 前置拒绝分类可处理该失败（意图分类回落确定性 L0，症状整理/问诊槽位/八字显示错误，无重试、无 pending）。
- **回归：** `LocalAiMessageInputPolicyTest` 新增 5 条：4095 放行 / 4096、4097、4242 在创建会话与 send 前拦截（计数假 Native 断言 create=0、send=0）；默认 512 输出预留边界 3584/3585 且 4095 仍拦截；prompt+system 真实 tokenizer 计费与各字段守恒；正常提示词调用一次 Native；真实 tokenizer 超长症状整理提示词拦截。定向 29 tests / 0 failures；全量 Android JVM 单测 BUILD SUCCESSFUL。
- **设备边界：** Find N2 真机复测（原始失败场景、正常长上下文场景）结果以本轮设备记录为准；CI 与单测不替代真机证据。

## 254. 2026-12-28 r12 工作流 A：工具执行结果只投影一次（r12 重做 #916）

- **基线：** `master@67706317ab8a3eb0125e78dde45526751bc93027`；分支 `fix/ai-tool-result-single-projection-20261228`（r12 工作流 A）。编号说明：`## 252`/`## 253` 由本分支同时合入的 PR #921 提供；本条目按主线顺序接续编号。
- **真实根因（同 #916）：** `lib/screens/local_ai_interview_screen.dart` 的工具提案执行完成路径把 `execution.actualArguments` 与 `execution.resultValues` 拼入 `resultKnowledge.text`（`【App 工具实际执行结果】…`）；同一组参数和结果又经 `ReasoningRequest.executionResults` 投影为 Native `reasoningContext`，同一结果在一次请求中重复进入 Native，浪费 4096-token 输入预算。
- **修复：** 删除 `toolResultContext` 拼装，`resultKnowledge.text` 只保留本轮检索到的 `knowledge.text`；工具实际参数、结果、执行状态与安全信息只经唯一的结构化 `executionResults` 传递；evidenceId/sourceId 绑定、只读解释、状态校验、V1 结构化验证与 no-replay 语义不变。
- **回归：** Core-5 工具执行后解释测试新增断言：`executionResults.resultValues` 仍含 `签文=第七签`，且同一轮 `sentContexts.last` 不得包含 `第七签`。
- **变更范围：** `lib/screens/local_ai_interview_screen.dart`、`test/local_ai_interview_screen_test.dart` 与本台账；不改工具执行器、权限、业务计算、持久化、模型、Token 上限或用户可见结果。
- **已核对已存在于 master 的旧 PR 内容：** #908（`b4c03698` 工具直达/结构化工具结果投影，`tool_result_reasoning_projection.dart` 等与 master 相同）、#905（`requiresEvidenceWhenRankedEmpty`、`isRecoverableFailureCode`、`StructuredReasoningResponsePromptPolicy` 文本已在 master）、#904 的 Dart 部分（`maxModelVisibleKnownEvidenceIdCharacters` 已在 master）、#909（`formula_classic_mentions.dart`、`ai_context_prompt_builder.dart` 等与 master 相同）。#904 的 Kotlin 预算实现与 #921 冲突，不移植。
- **验收：** 定向 + 全量 Flutter + 静态分析 + license inventory + CI 五项门禁绑定最终 HEAD；Find N2 的 `MODEL_INPUT` 对照 TRACE 与工具闭环设备证据待设备验收。

## 255. 2026-12-28 r12 工作流 C：知识页节气卡高度约束与统一品牌标记（移植 #910 未合并部分）

- **基线：** `master@67706317ab8a3eb0125e78dde45526751bc93027`；分支 `fix/ai-tool-result-single-projection-20261228`（与 §254 同一 r12 集成分支）。
- **已存在于 master 的 #910 部分：** `lib/utils/fold_aware_routes.dart`（route 级 MediaQuery 合并 live padding/viewPadding/viewInsets/systemGestureInsets，修复 push 路由状态栏 padding 丢失）与 `test/fold_aware_routes_test.dart` 已在 master，本轮不重复。
- **本轮移植：** `lib/screens/knowledge_screen.dart` 增加 `resizeToAvoidBottomInset` 参数（嵌入 AdaptiveHomeNavigation 时传 false，避免 ColorOS 双重 inset）并用 `LayoutBuilder` 将节气卡限制在内容区 35% 高度内且可滚动；`lib/widgets/solar_term_card.dart` 紧凑布局；`lib/widgets/adaptive_home_navigation.dart` 顶部 Logo 改用已验证的 `assets/images/brand_mark.png`；`lib/screens/home_screen.dart` 传 `resizeToAvoidBottomInset: false`；Android `launch_background.xml`（含 v21）、`drawable-xxxhdpi/launch_brand_mark.png`、`web/favicon.png` 与 `web/icons/Icon-*.png` 统一为同一品牌标记；新增 `test/brand_logo_consistency_test.dart`、`test/knowledge_formula_layout_overflow_test.dart`；`.reuse/dep5` 与 `docs/fork-license-file-inventory.json` 登记 10 个新增/修改路径（counts changed 1252 / added 1080 / modified 172 / APACHE 166 / FORK 720）。
- **变更范围：** 仅 UI 布局/品牌资源与测试、许可元数据；不改模型、授权、协议、数据库或工具执行。
- **验收：** 定向与全量 Flutter 测试、静态分析、license inventory、CI 五项门禁绑定最终 HEAD；Find N2 全页面状态栏/溢出/折叠屏真机检查待设备验收。

## 256. 2026-12-28 r14 Worker A：结构化回答输出长度上限，修复 4096 窗口截断导致的结构化拒绝

- **基线：** `ca523425ade39654569cdc0de503104454812753`（PR #922 head）；分支 `work/r14-a-ai-chain-20261228`，commit `11fa3d15`。
- **根因：** `outputReserveTokens=512` 仅发送前门禁（`inputTokens+512<=4096`），不是生成上限：Native `ConversationConfig`/`sendMessage` 未传 `maxOutputToken`，受约束 JSON schema 的 `segments`/`unknowns`/`conflicts` 无长度上限，模型自由生成直到 4096 KV 窗口截断（Find N2 桂枝汤 prefill 3255 + decode 841 = 4096 → `invalid json … Unterminated string likelyTruncated: true` → REJECTED ×2）。成功样本也普遍 >512 预留（麻黄附子细辛汤 636；麻黄汤 569–772）。
- **修复：** `StructuredReasoningResponseSchemaPolicy` 的约束 schema 增加 `segments` maxItems=2 / items.maxLength=300，`unknowns` / `conflicts` maxItems=2 / items.maxLength=60；`ReasoningRequestPromptFormatter` 的 responseContract.fieldTypes 同步声明。未改 4096 门限、outputReserve 512、证据要求、required 字段/枚举、Dart fail-closed、DB schema、模型、LiteRT-LM、Benchmark 门控。
- **测试：** Kotlin `StructuredReasoningResponseSchemaPolicyTest`、Dart `reasoning_request_prompt_formatter_test`（含 consistency）23 passed，相关套件 54 passed；真机验收待集成构建。
- **风险：** 回答正文约 ≤600 字（2×300），超长方剂解释会更精炼；LLGuidance 真机是否执行 maxItems/maxLength 需真机验证。

## 257. 2026-12-28 r14 Worker D：上游 34 commits 实际同步（3 项移植）

- **基线：** 同上；分支 `work/r14-d-upstream-sync-20261228`，commits `0a327eca`（#33 消渴穴）、`19641f31`（#10 繁体输入可搜）、`905112b6`（#34 症状自查）、`372ced31`（docs §23）。
- **范围核验（GitHub API）：** compare `c0f14e77…7d9cb898` ahead 34 / behind 0，与归档 TSV 一致（未变化）；upstream main `64e00c88`。
- **同步结果（34 项）：** 已同步 3（#33 `lib/data/acupoint_repository.dart` 消渴穴撞词修复；#10 `lib/data/chinese_convert.dart` + `formula_repository`/`herb_repository`/`classic_search_service` 三处检索入口繁简归一；#34 `lib/screens/symptom_check_screen.dart` 十问一页勾选，入口挂 ToolsScreen 中医区（旧 ChatScreen 已退役））；已存在 6；BLOCKED 4（#9/#16/#26/#27 语料批处理）；REJECT 21。未整体 cherry-pick。详见 `docs/upstream-sync-ledger.md` §23。
- **测试：** 13 个相关测试文件 60/60 通过；analyze 无 error/warning。新增/修改路径已在集成侧登记 license inventory（见 §259）。

## 258. 2026-12-28 r14 Worker B：横屏 NavigationRail 溢出与内经标题省略修复

- **基线：** 同上；分支 `work/r14-b-ui-pages-20261228`，commit `14e2ddfa`。
- **修复：** `lib/widgets/adaptive_home_navigation.dart` NavigationRail `scrollable: true`（横屏逻辑高 ~384dp 时底部溢出 16px）；`lib/screens/neijing_knowledge_screen.dart` AppBar 标题 `titleSpacing: 8` + `FittedBox(scaleDown)`（4 个 action 把「黄帝内经 · 速查」挤成省略）；新增 `test/adaptive_home_navigation_test.dart` 短窗口回归。
- **覆盖：** 60 文件矩阵 57 已进入（r13 MISSING 16 项补齐 + 40 页）、1 退役 chat_screen（MISSING）、2 非页面；字体缩放 1.3 / 键盘 / 横屏 / 深色模式实测（设备设置已恢复原值）；折叠屏 UNKNOWN。

## 259. 2026-12-28 r14 集成与并行执行（Worker A/B/D 合入；C/E/F 只读/治理）

- **合并：** `a7fc3dcb`（A）、`c6a5a549`（D）、`66a39a86`（B）、`48d3addd`（license registration）；分支 `work/r14-integration-20261228`（基于 ca523425）。
- **License：** inventory changed 1260 / added 1085 / modified 175 / deleted 15；APACHE 169 / FORK 725 / KB 363 / TP 3；`python tool/check_fork_license_inventory.py` PASS。
- **Worker C 性能分析（PARTIAL，无代码改动）：** TTFT 100% 来自 prefill（TTFT = prefillTokens/prefillTps + 0.10s，system instruction 占 prefill 39–40%）；sendMs = prefill + decode；backend=cpu 是用户偏好而非 GPU fallback，但 `reasoning_actual`/`engine_init` 日志不打印 preferredBackend/fallbackReason（日志盲区）；首问优先/后台静默索引/退出续建/原子切换成立（发现 I1/I2/I3 风险，未改）；无安全可落地优化。
- **Worker E 治理（PASS）：** 删 WSL 遗留测试树 291 MiB；无可执行迁移；branch 55 / worktree 21 未变；0 分支删除；C 盘检查范围与 UNKNOWN 已记录。
- **Worker F CI 监测（PASS）：** 17 个 open PR 基线；监测 17 轮无 head 变化；#913 历史失败为 docs-only 规则（.gitignore）。
- **待办：** 集成构建真机验收、新 HEAD CI、PR #922 更新。

## 260. 2026-12-29 r15 Worker A：真实 maxOutputToken 上限 + 全响应信封字段边界（回应 PR #922 复核意见）

- **基线：** `0d72246a66c42be48dc3047fc97ec6b961408245`；分支 `work/r15-a-schema-budget-20261229`，commit `847bb98f`。
- **确认 API：** LiteRT-LM 0.18.0 `ConversationConfig.maxOutputToken` 与 `Conversation.sendMessage(..., maxOutputToken: Integer?, ..., responseFormat)`（AAR 字节码核对，null→native -1，positive-or-null 校验）。接入：`maxOutputToken = 4096 − prepared.inputTokenCount`（恒 ≥512；图片路径 ≥1024），文本/图片两条 reasoning sendMessage 均传参，`reasoning_budget`/`reasoning_actual`/`attachment_budget` 日志记录 `maxOutputToken`。
- **全字段边界（约束 schema + Dart responseContract 同步）：** segments 2×200、unknowns/conflicts 2×40、referencedEvidenceIds/omittedEvidenceIds 4×96、actionProposal proposalId 48 / capabilityId 32 / arguments 固定键 `value,unit,standard,term`×32（additionalProperties=false）、图片 observations 4×120、音频 transcriptDraft 400。用真实 Gemma SentencePiece tokenizer（fixture embeddinggemma2-tokenizer.model.gz）测：空信封 64、主答案（2×200+1 id）469、全 notes 619、图片最大 ~949、音频 ~863、全字段同时最大 960（>512 floor、≤1024 附件路径）——极端全满在贴近最大 input（cap=512）时仍可能被 cap 截断 → fail-closed，未私自提高 outputReserve，作为未决决策提交。
- **未改：** 4096 门限、outputReserve 512、templateReserve 320、证据绑定、codec、no-replay、DB 持久化、模型、LiteRT 版本。
- **测试：** JVM 224/0/0/0；SchemaPolicyTest 7 passed；Dart formatter 20 passed；相关 9 套件 109 passed。

## 261. 2026-12-29 r15 Worker B：系统指令去重（prefill Token 下降）

- 分支 `work/r15-b-latency-20261229`，commit `b68d066f`。
- 改 `MainActivity.kt` systemInstruction 文本（1281 → 879 tokens，−402，−31.4%）：删除与每轮 roleContext/responseContract/schema 重复的规则文本、合并重复的确定性执行/验证规则；保留角色边界、安全规则、证据约束、授权规则、失败语义、attachmentResult。
- 同一 r14 桂枝汤请求：inputTokens 3441→3039、totalReserved 3953→3551、prefillTokens 3134→2732（−12.8%）、TTFT 预计 ≈51.03→≈44.5s；decode 不变。
- 流式：LiteRT-LM 0.18.0 有回调/Flow/Stream API，但与受约束 JSON fail-closed 流程无兼容且安全落地点，未引入新依赖。
- **测试：** JVM 223/0/0/0。

## 262. 2026-12-29 r15 Worker C：同 generation 并发索引构建 single-flight 拒绝 + 续建测试

- 分支 `work/r15-c-index-20261229`，commit `ee2687f3`。
- `AiEmbeddingIndexBuildService.build` 加进程级 single-flight：同一 generation 并发调用立即抛 `AI_EMBEDDING_GENERATION_BUILD_IN_PROGRESS`（不读写任何行）。根因：根助理 tab 与情境助手弹层各自持有独立 retrieval 实例，可同时为同一 deterministic generationId 调 build，竞争同一批 chunk 会把共享 generation 标 FAILED 并丢失已提交前缀（旧 ACTIVE 不受影响）。
- 新增 5 条测试（并发拒绝、不完整 VALIDATING 不可激活且保留旧 ACTIVE、全量已提交未封存 BUILDING 续建、BUILDING 不能直接激活、封存后向量缺失不可激活且保留旧 ACTIVE）。目标 3 文件 56 passed（基线 51）。
- 四问答案：正常退出/系统杀进程/force-stop → 进程内 Future 中止、generation 保持 BUILDING/VALIDATING、在途 batch 回滚、旧 ACTIVE 保留；已提交 SQLite 批次保留；下次打开在下一轮回答之后自动续建；真机自然 BUILDING 强停续建等为 UNKNOWN（待设备窗口）。

## 263. 2026-12-29 r15 Worker D：上游 34 commits 续同步切片（金匮原文引用块 + 药材别名）+ ledger §24

- 分支 `work/r15-d-upstream-20261229`，commits `4f298769`（#16 切片）、`24b8f93b`（#9 切片）、`adf5d8d9`（docs §24）。
- 范围核验：upstream master 仍 `7d9cb898`，compare `c0f14e77...7d9cb898` ahead 34/behind 0，与归档 TSV 一致。修正 r14 统计：GitHub commits API 最多 300 files（#16 实际 521、#9 360、#26 19、#27 240）。
- #16 `a0380f2a` 金匮原文引用块切片：322 张 `assets/jingui/clause_*.md` 标题下插入 `> 标题原文`（+2/−0），同步 `assets/guji/classic_index.json.gz` 322 条 `x`（1399 条 entry 顺序/keys 不变，逐条校验），新增 `test/jingui_verse_quote_slice_test.dart`，更新 `markdown_doc_contextual_selection_test`。跳过 31 问曰单标题卡/2 带删改/2 同名多卡/98 fork 拆分卡。
- #9 `688d6b30` 药材别名切片：`herb_repository.dart` 新增 29 条医案简写/异体/错字映射（上游 34 新键 −4 石菖蒲（fork 无水菖蒲→水菖蒲）−1 天南星已存在），29 目标名均在 herbs.json；未引入医案简体化/方剂合并/药库重写。
- 34 项最终计数：已同步 3 / 已存在 6 / BLOCKED 4（#9 #16 #26 #27，其中 #9/#16 已有切片落地）/ REJECT 21。

## 264. 2026-12-29 r15 Worker E：知识库/内经页短屏、横屏与 IME 溢出修复

- 分支 `work/r15-e-ui-20261229`，commit `7565ca75`。
- 修 5 处真实溢出：knowledge_screen 本草 tab（横屏 28px / 2.0 字 4.3px / 短屏+IME 45px / 横屏+IME 78px）、search_tab（横屏筛选 109px / 360×640+200% 横向 91px）、acupuncture_screen 4 子页（402×640+200%+IME 33px）、neijing_search_screen（键盘+短屏 6–10px）、neijing_entries_screen（横屏+IME/200% 37px）——改法为可滚动约束头部 + 自然高度 chip 行 + Expanded 结果区。
- 新增 `test/r15_layout_safety_test.dart`（785 行 55 tests，含太阳病/桂枝汤详情/方剂详情/内经/工具/知识库/折叠姿态显式测试）；新测试+14 相关文件 130 passed；analyze 干净；颜色审计 PASS。真机折叠态仍 UNKNOWN。

## 265. 2026-12-29 r15 集成（A/B/C/D/E 合入；F/G 治理/监测）
- 合并：`a70c34aa`(A) → `4c37ecc3`(B) → `12a490e9`(C) → `9a5e3e34`(D) → `530f831f`(E) → `23f85756`(license 325 路径) → 本 ledger 条目；无合并冲突。
- License：changed 1585 / added 1087 / modified 498 / deleted 15；APACHE 169 / FORK 727 / KB 686 / TP 3；`check_fork_license_inventory.py` PASS；颜色审计 PASS。
- 待补：全量测试、CI 精确 HEAD、设备窗口与最终报告。

## 266. 2026-12-29 强制并行开发代码交付约束

- **用户明确要求：** `nihaixia-app` 内部多条开发流水线必须同时产出代码。单一调度入口统一分配任务、监控进度、处理依赖；多个 Worker 在独立 worktree 直接修改代码；Worker 完成后立即运行定向测试并提交；CI 等待期间继续其他独立任务；最终统一核验差异、Commit SHA、测试结果和集成 PR。
- **本轮正式落地：** 新增 `docs/parallel-execution-protocol.md`，作为仓库级强制执行约束。开发 Worker 必须有产品实现代码提交并进入本轮集成分支/PR；只有审计、测试报告、文档分析或未集成孤立提交均不算交付；无代码的开发流水线必须标记 FAIL。只读 CI 监测、设备操作、清理治理和远端审查单独分类，不得冒充开发流水线。
- **并发要求：** 所有无依赖且文件边界不冲突的开发 Worker 在同一调度批次启动；独立 worktree/branch；共享文件唯一 Integration Worker 写入；单 Worker 阻塞不得暂停其他独立 Worker；CI 等待不构成全局串行屏障。
- **验收与度量：** 每条流水线报告产品代码差异、commit、定向测试、构建/运行证据和集成 SHA；记录峰值/平均并行度、重叠率、交接损耗、交付墙钟时间。代码交付率 = 成功进入集成分支的开发流水线数 / 登记开发流水线总数，目标 100%。SKIPPED/旧 SHA/UNKNOWN 不得 PASS。
- **r15 作为执行样本：** A `847bb98f`、B `b68d066f`、C `ee2687f3`、D `4f298769`/`24b8f93b`、E `7565ca75` 均有真实代码提交；报告记载五条开发流水线已集成到 PR #922。设备 MISSING 只影响设备验收，不否定独立代码提交。
- **基线与边界：** 本规范只约束执行和交付机制，不改变固定模型、AI 安全、证据引用、数据库、离线优先、兼容性及数据保护要求；不授权自动合并 PR。
- **本条提交：** 并行执行约束文档新增于 PR #922 工作分支；本条台账用于记录约束生效。后续运行必须按该文档验收，不得只在任务书中重复口头要求。

## 267. 2026-12-29 r16 Worker A：结构化输出预留 1024 + 模板开销收紧 64 + 单次提示词保留 512

- **基线：** `8d01e978`；分支 `work/r16-a-schema-budget-20261229`，commits `b2d2afbd`、`45f75284`（4 文件 +228/−51：LocalAiConversationHistoryPolicy.kt、StructuredReasoningResponseSchemaPolicy.kt、LocalAiMessageInputPolicyTest.kt、StructuredReasoningResponseSchemaPolicyTest.kt）。
- **预算：** `outputReserveTokens` 512 → **1024**（结构化推理；全字段同时最大实测 **980** ≤ 1024，余量 44）；`templateOverheadReserveTokens` 320 → **64**（0.18.0 实测 prefill=content+13；旧 304 为旧校准）；文本输入上限 3584 → **3072**（4096−1024），附件输入 3072 → 2560（cap 下限 1536）；单次提示词（intent/slot/symptom extraction）保留 512 输出预留（独立常量 `LocalAiSingleShotPromptBudgetPolicy.outputReserveTokens`，避免 r11 已接受的 3071-token 问诊输入被新拒）；`maxOutputTokenFor(input)=4096−input`，require ≥1024；prefill+cap = input−51+4096−input = 4045 ≤ 4096。
- **Tokenizer 实测**（真实 Gemma SentencePiece，fixture embeddinggemma2-tokenizer.model.gz）：文本全字段 980、图片全字段 1459（≤1536）、音频 1373（≤1536）、主答案 469、全 notes 619、空信封 64；放宽评估：segments 2×220 全字段 1020（余量 4，不放宽）、2×240=1060>1024 → 保留 2×200/2×40 边界，未截短方剂解读。
- **方剂请求（production system=879）**：仅改 1024 不收紧模板时 桂枝汤 3166/4190、麻黄汤 3100/4124 会被拒；收紧模板 64 后 桂枝汤 2910/3934/cap 1186、麻黄汤 2844/3868/cap 1252、麻黄附子细辛汤 2759/3783/cap 1337 → 全部通过。
- **测试：** 全量 Android JVM 229 tests / 0 failures；Dart 相关 7 套件 83 passed。真机待设备窗口。

## 268. 2026-12-29 r16 Worker B：Dart 侧 schemaConstrained 协议去重 + SessionState 压缩

- 分支 `work/r16-b-latency-20261229`，commit `d7917ca7`（8 文件 +317/−85，全部 Dart 产品+测试）。
- 新增 `schemaConstrained` 模式仅用于 Native 本地请求（Native 已用 ResponseFormat.json schema 约束，Dart 每轮 protocol 不再复述字段名/枚举/长度/附件形状；云端仍用完整契约）；保留语义契约（status 绑定、模式空证据规则、omission 绑定、ACTION_PROPOSAL 授权、执行状态、失败语义、userText/session/sourceId 边界）。SessionState 去重标识/版本字段、知识块重复指令、候选资料边界文案缩短。
- **真实 tokenizer 同输入对照**：学习 protocol 883→507（−376，−42.6%）；多轮 884→507；tools 792→428；tool-result 848→472；image 885→456；SessionState 空 91→86；多轮 227→201；guarded context 669→650；普通检索知识块 268→247；首轮桂枝汤预计再 −≈400 tokens（prefill ≈ −14%）。
- **测试：** 定向 Dart 5 文件 78 passed；analyze 8 文件无 error/warning。未改 Kotlin（A 边界）；真实全量由集成跑。真机 A/B 待设备窗口。

## 269. 2026-12-29 r16 Worker C：active-index 身份快查、schema 版本身份守卫与恢复测试

- 分支 `work/r16-c-index-recovery-20261229`，commit `c60c2929`（6 文件 +838/−3：ai_vector_index_store.dart、ai_cloud_embedding_app_retrieval.dart、ai_embedding_index_build_service.dart、3 个测试）。
- 修复 r14 I2：`ensureLocalIndex` 不再每轮 `loadActiveSnapshot()` 全量解码 6801×768 向量只比对 generation 元数据 → 新增 `AiVectorIndexStore.getActiveGeneration()`（仅读 ACTIVE 行 + 至少一行向量存在性，空/多 ACTIVE fail-closed）；修 `existingMatches` 漏检 `indexSchemaVersion`（schema 漂移会排队重建）；新增 `debugResetInFlightBuildsForTest()` 以测进程死亡后 in-flight 重建。
- **测试：** 定向 5 文件 90 passed（索引 3 文件 66，基线 56，+10）；全量 3003 passed / 15 skipped / 0 failed。崩溃恢复状态机（每批单事务、DB 重开续建、VALIDATING 直接激活、manifest SHA、ACTIVE CAS 切换、旧 ACTIVE 保留）经核验成立。真机强停续建待设备窗口。

## 270. 2026-12-29 r16 Worker D：工具确定性导航 + 工具结果单次投影与引证

- 分支 `work/r16-d-tool-router-20261229`，commit `41c17ef3`（6 产品文件 + 4 测试，+580/−41）。
- 显式「打开/进入 X」导航由 App 确定性路由优先（`assistant_tool_router.dart` navigationVerbs / isExplicitNavigationTo / matchExplicitNavigation；orchestrator 优先解析；screen `_requestTool` 直接 `_openTool(pageOwnsInput: true)`，不先调模型、不先追问缺参）；完整参数集直接 Headless 执行，缺必需参数才追问；`sendToolResultAnswer` 统一 executionResults 投影（修 automatic/consultation 静默丢弃 executionResults 的断链）；结果解释必须引用 `assistant-tool-invocation:` evidenceId（否则 REASONING_RESPONSE_TOOL_RESULT_NOT_CITED）；无法投影时 fail-closed 不调用模型；工具执行记录弹窗不再暴露原始状态枚举/内部参数键。
- **测试：** router+projection 44、orchestrator 套件、handoff widget 19 passed；analyze 6 文件 0 error。全量由集成跑；真机待设备窗口。
- **集成冲突解决：** `reasoning_request_prompt_formatter.dart`（B 重写 + D 在 rules 加 executionResults 权威规则）→ 保留 B schemaConstrained 并在两处 rules 加 D 规则；`local_ai_interview_screen.dart` tools 分支 → 用 D 的 `sendToolResultAnswer` 并保留 B 的候选资料边界文案。

## 271. 2026-12-29 r16 Worker E：EmbeddingGemma 离线本地文件导入

- 分支 `work/r16-e-embedding-import-20261229`，commit `104c98ea`（8 文件 +811/−39）。
- 复用既有 Android `ACTION_OPEN_DOCUMENT` 选择器模式（无新依赖、不打包模型、无云端 fallback）：`LocalEmbeddingModelImporter.kt` 增加 `provisioningSource` 白名单（app_managed_download/local_file_import）与 tokenizer 段 SHA 校验；`MainActivity.kt` 新增 `importEmbeddingModel`（requestCode 8428）走系统文件选择器、前后 `aiModelAccessGate.requireAccess()`、临时文件校验后原子替换；`local_ai_service.dart` 新增 `importEmbeddingModel()`；`local_ai_embedding_asset_import_service.dart` 新增 `importFromLocalFile()`（byteLength 164,626,432、revision/tokenizer/维度/SHA 固定值校验，绑定 `model_embeddinggemma2_text_270m_8c9f652`）；`ai_model_settings_screen.dart` 本地模型配置区新增「EmbeddingGemma 文件导入」入口（不新增重复模型选择界面）。
- **测试：** 定向 Dart 4 文件 +100 passed；全量 +3000 ~15 passed；JVM 20/0/0/0。真机导入流程待设备窗口。

## 272. 2026-12-29 r16 集成（A–E 全部合入）
- 顺序：`6a49a545`(license: protocol 文档) → `5f2f0533`(merge C) → `52c71031`(merge E) → `6341c1b0`(merge A) → merge B → `eb0bc0c2`(merge D，2 冲突解决) → `6e9c08b4`(license: 新增 test) → 本 ledger 条目。
- 代码交付率 5/5 = 100%。后续复跑与设备窗口结果见 §273。
## 273. 2026-12-29→30 r16 设备窗口、回归修复与最终集成验收
- 集成续 commit（PR #922 分支 `work/r12-tool-result-and-ui-20261228`，最终头 `e3cd1230`）：`2d0e562d`(ledger §267–§272) → `0bb5fd73`(fix tools: 显式页面工具路由补记 toolExecution notStarted，恢复 Page Tool TRACE 契约) → `9f8170d8`(fix ai: 契约补「仅 ACTION_PROPOSAL 时包含 actionProposal」，真机证明无效) → `e3cd1230`(fix ai: grammar 级 allowlist 闸门) → 本条目。
- 真机回归与根因：`0bb5fd73` 上 桂枝汤「问 AI 解读当前方剂」3/3 REJECTED `REASONING_RESPONSE_UNEXPECTED_ACTION_PROPOSAL`（r14 基线 FINALIZED）。调试构建抓取模型原始输出：responseKind=ANSWER 且 `actionProposal={"proposalId":"N/A","capabilityId":"N/A","arguments":{}}`（E4B 把可选字段填占位符）。`9f8170d8` 文本规则无效；`e3cd1230`：Dart 仅当 `allowedCapabilityIds` 非空传 `allow_action_proposal=true`；Native `schemaFor(..., allowActionProposal=false)` 移除 `actionProposal` 属性并把 responseKind 枚举去掉 ACTION_PROPOSAL。默认 true 保持旧 schema 形状。
- 最终真机验证（`e3cd1230` int3.apk sha `69c6e61c…`，Find N2 b2b45b8f，CPU）：桂枝汤 FINALIZED（input 2508 / totalReserved 3532 / maxOutput 1588 / prefill 2458 / decode 321 / ttft 40.26s）；麻黄附子细辛汤 FINALIZED（2519/3543/1577/2469/317/40.51s）；经方换算「问 AI 解释当前换算」FINALIZED（tools，2188/3212/1908/2138/235/33.87s，引用真实结果 46.875 克）；「入口→五运六气推算」直接打开（无模型调用）PASS；EmbeddingGemma 系统文件选择器导入成功 + 坏文件拒绝且当前模型未破坏 PASS；standalone 两阶段索引验收 phase1 OK → force-stop → phase2 OK（续嵌 2、共 3 向量、checksum `758a119f…`，测试目录清理，生产 ACTIVE `local-embedding-4aa6172d…` 6838 向量不变）PASS。未在真机执行：D 的中文自由输入文本路由/缺参追问（adb 无法输入中文）→ PARTIAL（单测覆盖）。
- 测试/门禁 @`e3cd1230`：full flutter test +3022 ~15 全过；flutter analyze 0 error / 0 warning（517 info）；gradle `:app:testDebugUnitTest` BUILD SUCCESSFUL；color audit PASS；fork license PASS（1588 changed paths）；CI 精确 SHA `e3cd1230…` 5/5 SUCCESS。
- 设备收尾：恢复官方 8054（base.apk sha `2f25aafb…` 一致）、force-stop、`stay_on_while_plugged_in=0`、清理设备端本轮推送的测试文件。证据与报告：`D:\app\output\find-n2\20261229-r16\report.md`、`evidence/device/r16-device-verification.md`。
## 274. 2026-12-30 r17 六路并行代码交付（Native 前缀克隆 / 方剂质量 / 工具 NL / 索引性能 / 布局 / 上游同步）
- 基线 `c89e9f3b`；集成分支 `work/r17-integration-20261230`，PR #922 分支头见本条提交。
- **Worker A** `6e7fa88c`（5 文件 +503/−20）：确认 LiteRT-LM 0.20.2 不存在（Google Maven 最新 0.20.1）；升 0.20.1，`Conversation.clone()` + `prefillPrefaceOnInit` 引入 Engine 级 preface 会话：首轮（空历史）clone preface，多轮 clone 干净 base，克隆会话发送后关闭；移除正常路径 `post_send_cleanup` 重建（只保留 finalize_commit 一次重建）；新增 `preface_prefill`/`conversation_clone`/`post_send_cleanup mode=`/`reasoning_turn_wall` 日志；JVM 33 suites / 235 tests 通过。
- **Worker B** `3deaa69b`+`47852108`（3 文件 +853/−9）：方剂上下文标注讲稿观点与古籍原文 + 必达要点清单（+141 chars 桂枝汤）；新增上下文方剂解读质量门（fail-closed）：`REASONING_RESPONSE_FORMULA_INTERPRETATION_INCOMPLETE`（覆盖不足）与 `REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM`（无据/冒充原文/编造剂量）；新增 7 测试，定向 137 passed。
- **Worker C** `29a6d783`+`10e47a8b`（7 文件 +1187/−314）：自然语言工具意图匹配（口语动作词/类别导航/具体工具优先）；跨模式显式打开直通；单缺项追问 `primaryMissingParameter`；仅 SUCCEEDED 携 sourceIds；Embedding 失败不丢已执行工具结果；定向 257 passed（+11）。
- **Worker D** `16b83fb7`…`bada7299`（4 文件 +959/−110）：流式 seql 校验（256 行/页，输出逐字节一致）、分页向量校验/加载、去重复编码、`addVectors` 多行 batch（单批单事务）；300 向量首次构建 979→784ms、seal+activate 160→122ms（−24%）、续建 223→164ms（−26%）；新增 `test/ai_embedding_index_perf_test.dart`。
- **Worker E** `16819207`（6 文件 +752/−65）：修复玉匣灵兆/小六壬/节气/梅花/诊断历史大字号溢出，新增 `test/r17_layout_matrix_test.dart`；集成修复 `9c239f9f` 移除该矩阵对已退役 ChatScreen 的引用（恢复 chat_screen_retirement_audit 通过）。
- **Worker F** `da2af7dd`…`37786dcc`（38 文件 +528/−47）：上游 34 项中新同步 #25（抵当丸见于经典）、#31（书名号拆词）、#26（15 张伤寒卡夹注→引用块）、#16 追加 8 张金匮引用块、#27 代码切片（傷/條字表、经典库列表全文搜索）；34 项最终：已同步 6 / 已存在 6 / BLOCKED 3（均有切片）/ REJECT 19。
- 集成：merge `d3a8df94`(B) → `c1a32a07`(A) → `32c44d0a`(D) → `11f9e5c2`(E) → `e4022339`(F) → `0e2185df`(C) → `9c239f9f`(test fix) → `23d8193a`(license 登记 28 路径，1616 changed paths) → 本 ledger 提交。集成门禁 @23d8193a：flutter test **+3231 ~15 全过**；analyze 0 error / 0 warning（509 info）；JVM BUILD SUCCESSFUL；color audit PASS；fork license PASS（1616）。
- 设备：02:20 起设备锁屏（6 位 PIN）无法自动解锁；07:10 adb 无设备 → r17 真机验收（A 克隆 A/B、B 解读质量、C 中文输入、E 真机布局、E 导入回归、C 索引强停）全部 **MISSING**，仅代码/单测/WSL 门禁为 PASS。
## 275. 2026-12-30 r17 追加：Worker E 修订合入（弹层/键盘/横屏）+ 集成修复
- Worker E 被恢复后 amend：`4f53f0b9`（9 文件 +971/−142；新增 yuxiaji/dream 记录弹层 SafeArea+SingleChildScrollView、saved_charts 排盘方式弹层可滚动、minggua 八字详批卡头部 Expanded/Flexible；布局矩阵扩至 179 场景）。
- 集成合入 `c2e99dbb`（唯一冲突 test/r17_layout_matrix_test.dart add/add，取 E 版后再次移除 legacy ChatScreen 4 场景 → 171）；`c36c9139` 修复 E 引入的硬编码 `Colors.grey`（yuxiaji_omen_screen.dart:337 → `Theme.of(ctx).colorScheme.onSurfaceVariant`，color audit 恢复 PASS）。
- 最终门禁 @`c36c9139`：flutter test **+3235 ~15 全部通过**；analyze 0 error / 0 warning（509 info）；license PASS（1616）；color audit PASS；JVM 沿用 @`9c239f9f`（Kotlin 未再变）BUILD SUCCESSFUL。
- 最终集成 SHA 见本条提交（`c36c9139` 之后仅本 ledger 提交）。
## 276. 2026-12-30 r18 六路并行代码交付（输入越界/方剂深度/工具 NL/真流式索引/全路由布局/上游 #9）
- 基线 `a1f7bb9e`；集成分支 `work/r18-integration-20261230`；最终头见本条提交。
- **Worker A** `659d9e41`（3 文件 +542/−25）：`prepare` 用真实 tokenizer 计入 Gemma 4 每轮 `<|turn>` 模板 framing（64+20×kept），严格校验 `inputTokenCount ≤ 4095` 与 `input+attachmentReserve ≤ 4095`；附件 512 预留统一进入上限复核；新增 `requireReadyForNativeSend` 在 sendMessage 前复核（越界统一 `AI_INPUT_BUDGET_EXCEEDED`，不产生 UNKNOWN）；preface 前缀预算校验 + clone/preface 生命周期修复（移除 send/catch 无条件 `conversationContainsEphemeralContext=true` 多余重建）；JVM 33 suites / 244 tests。
- **Worker B** `9105686d`（2 文件 +510/−50）：r17 质量门复核（可被字段罗列凑过、追问误拒、提示与门限不对齐）；质量门拆三维——结构完整 `..._INCOMPLETE`、证据充分 `..._UNSUPPORTED_EVIDENCE_CLAIM`、内容深度新增 `..._SHALLOW`（需药名+关系子句、比例表述、承认 UNKNOWN）；作用域收窄（仅整条深读触发结构/深度门限，窄追问只做证据检查）；checklist 与门限一一对应；测试基于真实 formulas.json/clause_014/clause_287。
- **Worker C** `4da51901`/`93f6c450`/`9bc52a01`/`8e377252`/`d48f9f15`（6 文件 +1192/−351）：歧义（类别澄清 `allowModelSelection=false`、`看看/算一下` 不误触发、`梅花针` 复合词、`怎么打开` 非导航）；参数识别（中文/斜杠/号日期、中文时刻、中文数字/半量剂量、裸 `开穴`/`剂量换算`）；结果解释 roleContext 改为结果专用（禁复述工具名/状态枚举/内部参数键/来源标识）；FAILED/NO_RESULT 不进时间线/不调模型；定向 271 passed。
- **Worker D** `0ae031e0`+`fa81507b`（4 文件 +775/−164）：真 page-at-a-time 恢复——`scanStoredVectors`（单读事务 256 行/页，逐行解码/身份校验/回调后释放，同时流式算 canonical checksum）、`sealStoredGeneration`（单事务 validating→count→流式校验→原子写入）；删除 `records`/`_validateAndOrderResumedPrefix`；`_ChunkManifestIndex`（排序 List<int>+二分，去全量 Map）；6838 规模：**峰值存活向量 6837→1**、校验 1007→752 ms、checksum 逐字节一致、完整恢复 2894 ms（embed_calls=1）。
- **Worker E** `4d2d43be`（14 文件 +1222/−87）：宽屏/横屏侧栏整条 SafeArea（Logo 不再压状态栏）；节气卡 35%→24% 且键盘/短屏隐藏；方剂/本草筛选 45%→36%、搜索 55%→40%、针灸/内经 45%→38%；医案库/古籍目录/经典库/节日查询键盘+横屏溢出修复（ConstrainedBox+滚动）；症状自查/关煞/收藏弹层 SafeArea；Logo 审计无第二套资源；新增 `test/r18_route_layout_matrix_test.dart`（125 tests）；联合 401 passed。
- **Worker F** `917bdfd4`/`8fe81221`/`3a5724d8`（26 文件 +178/−29）：#9 切片——18 张伤寒卡补 `####` 标题 + 索引同步、`diagnostic_engine.dart` 昼日烦躁→干姜附子汤/心中结痛→栀子豉汤 + formulas.json 修正 + 新测试；上游台账 §26；34 项：已同步 6 / 已存在 6 / BLOCKED 3（均有切片）/ REJECT 19（逐项代码级复核）。
- 集成：merge `ff7b06ba`(D) → `0640beaf`(B) → `d80275bf`(F) → `13dcd761`(A) → `8a60061f`(C) → `92c10dbd`(E) → `c1bc142e`(license 登记 18 路径，1634 changed paths) → 本 ledger 提交。门禁 @c1bc142e：flutter test **+3386 ~15 全过**；analyze 0 error/0 warning（505 info）；JVM BUILD SUCCESSFUL；license PASS（1634）；color audit PASS。
## 277. 2026-12-30 r19 六路并行代码交付（Native 耗时拆解/方剂拒绝修复/工具闭环/索引生命周期/布局Logo/上游#27讲稿）
- 基线 `f7e47a3d`；集成分支 `work/r19-integration`；最终头见本条提交。
- **Worker A** `6640ef8b`（6 文件 +675/−44）：拆解 r18 五条实测——`ttftSeconds` 在 0.20.1 clone 路径为 runtime 恒定值（12.4–13.1s 非请求 TTFT），真实首字 wall = prefill 阶段 22.7–25.6 s（r16 ≈40.2 s，−38%）；正常回合 = prefill 25.1s(45%) + decode 28.9s(52%) + clone 1.4s + 其他 0.08s；decode 255–381 @9.37–10.20 tps 无冗余；实测热点=畸形输出跑到旧 cap 1441（多解 417 tokens≈41 s）→ `maxOutputToken` 收紧为 schema 可证 envelope（text 1024 / attachment 1536），不缩短合法回复；`reasoning_actual` 增 prefillPhaseMs/decodePhaseMs/sendUnaccountedMs/decodeAtCap/finishReason=UNKNOWN；新增 `reasoning_turn_finalize`、`preface_prefill replaced/invalidation`；JVM 33 suites/255 tests。
- **Worker B** `ff220a23`（4 文件 +209/−9）：r18 三次拒绝逐次诊断——(1) INVALID_JSON decode=cap 1441、rawLength 2170/trimmed 448 空白至 cap、停止原因 UNKNOWN；(2) INCOMPLETE decode 271；(3) INCOMPLETE decode 255，实际回复 105 字两段（远小于 400 上限；首失败点=煎服法 STAGE_7，其次禁忌/条文，结构补齐后仍缺配伍/比例/UNKNOWN）→ 非字符上限、非质量门误判、是内容未覆盖+提示词未遵循；修复：`_formulaCoverageChecklist` 重写为两段（每段约 200 字）可执行计划；schemaConstrained 契约新增 `referencedEvidenceIds` 只能逐字取本轮 rankedEvidence.evidenceId（禁 sourceId/module:id/历史/session_state，修旧会话 UNRANKED 误引）；`invalidJsonDiagnostics` 增空白计数；质量门与 fail-closed 未动；测试 40+5+22 passed、Native schema JVM 通过。
- **Worker C** `24ba6542`（7 文件 +704/−99）：补 开穴/换算器/命盘库/节气 别名与 排八字/排四柱/排紫微 等动作词；排盘/起卦类别与复合意图（「帮我排盘并解释」等）统一确定性澄清（`allowModelSelection=false`）；易经动爻、梅花多方式 `AMBIGUOUS_METHOD_SELECTION`、无效日期不滚动（2026-02-30）；`handlePage` 契约/参数错误禁解释、SUCCEEDED 但值空视为失败、非成功 sourceIds 恒空、禁复述内部参数键；定向 189 passed。
- **Worker D** `efc0e9d7`（5 文件 +836/−146）：SQLite 分组原子提交 `commitGroupSize=32`（事务 6841→216，仍按 maxBatchItems=1 推理）；`sealAndActivateGeneration` 单事务单次 256 行/页流式扫描完成 count/身份/checksum+manifest+CAS 退休旧 ACTIVE+激活；恢复前缀校验 `computeChecksum:false`；6838 规模：首次构建 10.6→2.5 s、恢复 2.9→1.7 s、rows_read 13678→6839 / 20516→13677、峰值存活向量仍 1（≤256）。
- **Worker E** `2bc53f03`（7 文件 +838/−44）：修复 7 项真实 RenderFlex 溢出（八字四柱空亡/胎元、大运步骤条、解析卡头部、本草最长药名、穴位别名等）+ 紫微整屏按字号保可读盘宽并纵向滚动；Logo 权威母版 `docs/images/logo.svg` 一致性与 `test/r19_layout_matrix_test.dart`（22 用例）；联合 483 passed；PARTIAL（真机 MISSING）。
- **Worker F** `b33112ae`（11 文件 +130/−3）+`8133624d`（ledger）：从上游 #27 `ffff7ba4` 移植 6 张缺失宋本伤寒讲稿卡（clause_119/120/121/122/123/326_upstream.md，seq 396–401，classic_index 1399→1405，golden 仅 sha 变）；宋本79/206 已同源；余 3 张（宋本20/23/117，标题含桂字）因改变「桂枝」检索前 40 命中顺序保留 BLOCKED；34 项计数不变（已同步 6/已存在 6/BLOCKED 3/REJECT 19，切片 +6 卡）。
- 集成：merge `5349ff37`(B) → `d778a11e`(D) → `e4e7ec84`(C) → `b1712088`(E) → `688fbc35`(F) → `614037ce`(A) → `0646c089`(license 登记 8 路径，1642 changed paths) → 本 ledger 提交。门禁 @0646c089：flutter test **+3434 ~15 全过**；analyze 0 error/0 warning（505 info）；JVM BUILD SUCCESSFUL；license PASS（1642）；color audit PASS。
## 278. 2026-12-30 r19 追改（真机发现方剂深度门误拒）与设备窗口结果
- 真机（Find N2，r19-int.apk=0ee38e2b 代码，13:41 后设备由用户连接解锁）：桂枝汤新会话两轮均在 B 门槛被拒——运行 A `UNSUPPORTED_EVIDENCE_CLAIM`（seg1 复用讲稿表述无归属）；加归属后运行 B 写作完整两段回复（定位/古籍原文/煎服法/禁忌/五味药剂量角色/比例/配伍/「讲稿观点」）却被判 `FORMULA_INTERPRETATION_SHALLOW`：hasRelationship 要求同一标点子句内 ≥2 药名+关系词（模型分句书写），且无条件要求 UNKNOWN（证据已含全部核心字段）。
- **Worker B 追改 `d41d0924`**（2 文件 +117/−18）：hasRelationship 改答案级（仍要求 ≥2 药名+关系词）；`_evidenceHasMissingCoreFields` 仅在证据缺核心字段（证候/禁忌/煎服法/古籍/某药剂量）时强制 UNKNOWN/MISSING；证据 fail-closed 未动（编造剂量/现代单位/证据外方名/冒充原文/无归属复用讲稿表述仍拒）；新增运行 B 真实文本正例回归。合并 `8797d3b5`。
- 修复后真机（`r19-fix.apk` sha `bf1a3cba…`=8797d3b5 代码）：**桂枝汤 新会话 FINALIZED**（conv 203，msg 486/488，397 字两段+待确认项；e2e 89924ms：prefillPhase 24384 / decode 486… decodePhaseMs 48706 / validate 51 / rebuild 1743；decodeTokens 469 / prefill 1902 / maxOutputToken 1024）；**麻黄附子细辛汤 FINALIZED**（conv 163，284 字两段；e2e 74377ms；明确「古籍原文未载」不编造 + UNKNOWN 标注）。
- 同窗口其他真机证据：AI tab「入口→五运六气推算」直开页面且无新 reasoning_budget（3→3，未调模型）；工具→经方剂量换算器「问 AI 解释当前换算」**FINALIZED**（conv 138；e2e 76471ms；正确引用 1 两=15.625 克/汉制）；r19-int 上 `maxOutputToken=1024`、`reasoning_actual` 含 prefillPhaseMs/decodePhaseMs/decodeAtCap/finishReason=UNKNOWN、`reasoning_turn_finalize` 均按 A 设计输出。
- 设备收尾：恢复官方 8054（base.apk sha `2f25aafb…` 一致）、force-stop、`stay_on_while_plugged_in=0`、清 /sdcard 截屏；证据 `find-n2/20261230-r19/evidence/device/`。
## 279. 2026-12-30→31 r20 能力收口批次（六条能力流水线 + 最终能力矩阵）
- 基线 `b21d74c4`；集成分支 `work/r20-integration`；最终头见本条提交。首次建立「最终能力矩阵」（`find-n2/20261230-r20/gates/final-capability-matrix.md`）：原始方案 §1–18 → 34 项有效能力合同 + 5 项被后续架构取代（S1 Local 选择/Local Reranker/Assistant 音频/app_managed_download/Cloud Embedding-Reranker 检索路径）。
- **A Local E4B** `4df7662a`（5 文件 +336/−19）：0.20.1 无 finish/stop reason、无 stop sequence、EngineConfig 无线程旋钮；decode 与 schema 信封吻合；唯一有据热点=eviction 淘汰后预发送 base 重建未被 PREFACE_CLONE 使用 → 延迟重建；GPU 首轮 preface OpenCL 缺失错误绕过既有 CPU 单次重试回归修复（`createRequestConversationForSendWithGpuFallback`）；观测补全；JVM 33 suites/259 tests。
- **B EmbeddingGemma** `bcc23f13`（5 文件 +246/−15）：后台索引构建期用户再问一轮 → Native `REASONING_PENDING_TURN_MUST_BE_FINALIZED_OR_REJECTED` 被当致命致 generation FAILED 丢前缀；映射稳定网关码并保留 BUILDING 下轮续建；E4/E5 十环闭环代码复核 PASS。
- **C Cloud Runtime** `bff0e017`（10 文件 +289/−10）：C1–C6 调用链核验 PASS + 4 修复（Cloud Text contextWindowTokens 空值误拒、instructions 字面 \n、Cloud Image 超时/断网 UNKNOWN 丢失、200 信封错误码拆分）；Cloud 套件 142 passed；真实供应商 E2E MISSING。
- **D AI 业务闭环** `d4c34747`（10 文件 +331/−34）：桂枝汤 seg2 200 字 schema 截断（r19 真机）→ 清单+formatter 改两句各≤200 字、句末收尾、讲稿观点可选优先省略；非方剂模块字段归属标注；omittedEvidenceIds 禁 sourceId/历史 ID；工具 4 缺口（澄清取消死循环/今天明天后天开穴日期/pending args 清理/裸节气黄历动作词）；295 定向 passed。
- **E 产品体验** `054725cd`（7 文件 +?）：6 项真实弹窗/键盘/溢出缺陷修复 + `ScrollableDialogFrame` + `test/r20_dialog_keyboard_layout_test.dart`（13 用例）；集成修复 `44185602`：`create_folder_dialog_test`/`city_search_dialog_test` 改 `Dialog` 基类定位（原 AlertDialog 断言失效，语义不变）。
- **F 上游同步** `dd7f71b3`+`871dc698`：上游 #9 方剂库切片——新增桂苓甘草龙骨牡蛎汤 + 10 首方剂别名/讲稿/煎服法；327→328；金样仅 formulaData.sha 变。
- 集成：merge `1635a92b`(B) → `17e5c054`(A) → `4895b6ae`(F) → `1424f58b`(C) → `c148684e`(D) → `c65b144c`(E) → `4d7afa2a`(license 3 路径，1645 changed paths) → `44185602`(fix test) → 本 ledger 提交。门禁 @`44185602`：license PASS（1645）、color PASS、flutter test **+3467 ~15 全过**、analyze 0 error/0 warning（505 info）、JVM BUILD SUCCESSFUL。
## 280. 2026-12-31 r21 审核转代码交付批次（能力审核 / 上游 main 同步审核 / r21 成果审核）
- 背景：r20 头 `dba1251e`；能力矩阵 34 项有效合同（11/34 双 PASS）。上游方向纠偏：唯一上游源=upstream `main` `64e00c88`（相对共同祖先 `c0f14e77` 739 commits、6102 files），旧 master `7d9cb898`（34 commits）不再追踪。审核阶段约束：仅用已有 r21 worktree/分支、不建新配置目录、不改共享文件；每个登记 Worker 必须交产品代码。
- **Worker A 上游 main 同步** `bad44122`+`413a491d`+`3e82b8e4`（9 文件 +485/−32）：切片地图与不移植结论写入 `docs/upstream-sync-ledger.md` §29。（1）方剂别名+成链切片（上游 `fcd71ad9`/`dc397a3f`/`cdce0249`/`8fe708cb`）：`assets/data/formulas.json` 20 首安全别名（总数 328 不变，8 处撞 fork 独立变体跳过，修肾气丸斜杠别名）、`lib/data/formula_repository.dart` `aliasNames` 过滤+白名单+`getByName` 别名精确匹配、`lib/screens/markdown_doc_screen.dart` 成链并入别名、`lib/services/ai_context_resolver.dart` formulaAssetVersion pin 更新、金样仅 formulaData.sha256 变、新增 `test/formula_upstream_main_alias_slice_test.dart`（8 用例）。（2）医案展示切片（上游 `8f699a25`）：`lib/data/medical_case_data.dart` `displayName` 收敛（首句/≤18 逗号累加/硬截 20+…，1256 条全 ≤21 字）、`findRelatedCases` 改比原始 diagnosis、新增 `test/medical_case_title_slice_test.dart`（6 用例）。不移植：穴位数据整库（约 600 commits，408→401、400 条重写，撞 fork 408 断言/8 重复变体/资产 pin，列下一批离散切片）、天纪命理、Web、OpenCC、问倪师 AI、辨证规则 172→230、医案+233/药材整库（1256/465/1955 契约冲突）。
- **Worker B AI 业务闭环 D1–D6 复核** `3b867586`（5 文件 +180/−31）：D2/D3/D5/D6 代码复核 PASS 无改动；D1 修复 2 缺口——小六壬/梅花「后天」改走 `_relativeCalendarDate(includeNow:false)`（梅花不再静默回退今天）、子午流注时刻正则扩到全部十二地支时辰并进 UNPARSED_TIME 追问 HH:mm；D4 修复穴位/针灸上下文归属字段名（entry 内 needling/moxibustion/contraindication/clinicalNotes；acupoints/notes/medicalCase/source）。测试 +237 定向、+5 屏幕用例。
- **Worker C r21 成果审核** `cbffa488`（3 文件 +729/−56）：`test/r21_probe_test.dart` 无法编译（MeiHuaScreen 拼写/seedBookmarks 闭包）→ 修正并转正为 `test/r21_experience_layout_matrix_test.dart`（29 用例，200% 字号×暗色×状态栏/手势条/IME）；暴露并修复 2 个真实缺陷——`lib/screens/app_dialogs.dart` 关于弹窗更新日志行 Row→Wrap（200% 溢出 279/237px）、`lib/screens/minggua_calculator_screen.dart` 命卦卦象弹层包 SingleChildScrollView（横屏 200% 溢出 28px）。`.github/PULL_REQUEST_TEMPLATE.md` 伪脏定性：工作区内容与 HEAD 小写 `pull_request_template.md` blob `f7174935` 逐字节相同（case-insensitive + autocrlf），不提交；正确处置需独立 PR 删其一并更新 dep5/inventory（遗留，未做）。
- 集成：merge `8f04e61c`(C) → `13678832`(B) → `b2180519`(A) → `7f928050`(license 登记 3 新测试路径；1646→1649 changed paths：APACHE_AND_FORK 173 / FORK 742 / KB 731 / TP 3) → 本 ledger 提交。门禁 @`7f928050`：license PASS（1649）、color audit PASS、flutter test **+3512 ~15 全过**、analyze 0 error / 0 warning（506 info）、JVM `:app:testDebugUnitTest` BUILD SUCCESSFUL（33 suites/259）。
- 设备：adb 无设备（r21 全程未连接）；设备项 MISSING：B §6 的 4 项复测（后天梅花/小六壬、寅时辰时开穴追问、穴位针灸归属）、D3 截断复测。遗留：PR 模板大小写冲突独立处置、穴位离散切片下一批。
## 281. 2026-12-31 r22 批次（金匮勘误切片 / 320dp 全页面体验 / Embedding 闭环核验 / 穴位 BLOCKED / Find N2 E4B 实测）
- 基线 `439a77f5`（PR #922 r21 头）；上游唯一源 upstream main `64e00c88`（未变）；Find N2 `b2b45b8f` 本轮已连接。
- **前提纠正（任务书主张 vs 核验）**：金匮 2 + 伤寒 16 upstream-only 文件、本草 336 文件（335 讲稿）在 HEAD 均已存在且与 upstream main 逐字节一致（历史 master PR #198/#199/#201 已合入）→ B（本草讲稿库）无缺口（`bencao_lecture_index_test`+`navigation_test` +5 passed），登记只读核验、不计开发流水线；A 转为真实缺口：upstream main `3dbf3399`/`fcd71ad9` 金匮讲稿勘误。
- **Worker A 金匮讲稿勘误切片** `11e8bec7`（10 文件 +182/−15）：clause_068（猪苓字散→猪苓散）、139（栝蒌薤白半夏汤）、232（标题→白虎加人参汤方 上消）、236（栝蒌瞿麦丸）、246（越婢加术汤）、328（黄芩加半夏生姜汤）+ clause_111 大黄蛰虫丸/大黄蟅虫丸 3 处；clause_269 跳过（fork 为 1 行问句卡）；不引入 main 整库标点/异体字改写。`classic_index.json.gz` 定点重算 6 条 entry（1405 条总数/顺序不变；sha `a91eb5e0…`→`daa4a5f7…`）；未整库重跑 `tool/build_classic_search_index.py`（既有 bug：`"assets/"+src` 对 `*_lecture` 产出错误 `assets/bencao/...`/`assets/zhenjiu/...`，整库重跑会致 bencao 重复 335 条并改 golden；列下一批独立任务）；golden 仅 classicIndex.sha256 变；新 `test/r22_jingui_errata_slice_test.dart`（3 tests）；定向 19 文件 131 passed。
- **Worker C 全应用 320dp 体验** `d6e1287c`（9 文件 +1090/−117）：r15–r21 矩阵从未覆盖 320dp；修复 8 类真实缺陷——yijing_result 动爻标题 Row 34px、yunqi 多卡标题 Row 6px、ziwuliuzhu 结果卡标题 Row 6px、dream 320x568/200%+IME 纵向 51px、guansha 同场景 2px、almanac_cards 通胜要览行 8.3px、ziwei_chart 宫格 320dp 100/130/200% 溢出 2.8–47px + 八字行 39px + 全屏窄视口不横滚、diagnosis_history dispose 后 setState；新 `test/r22_experience_layout_matrix_test.dart`（+181 passed；r15–r21+editorial 回归 453 passed）。
- **Worker D EmbeddingGemma 查询→证据闭环**：READ-ONLY: NO GAP（7 项审计全 PASS：query 同模型指纹/512 token、仅 ACTIVE 且全身份匹配 generation、chunk→source/contentHash 映射、CandidateEvidence provenance、失败 fail-closed 不换模型、hybrid 确定性排序、首问 classic）；15 文件 238 passed + `local_ai_interview_screen_test` 105 passed。观察（未改）：Local query 无 Dart 侧超时；每轮全量 snapshot+重建 chunk 性能待观察。
- **Worker E 穴位离散切片**：BLOCKED（未改任何文件）。400 条 common 条目全部改写非空 clinicalNotes（fill_only=0、typ-only=0、最小编辑距离 16）；fork-only 8 条均被 main 合并/更名/删除（禾髎/和髎/通谷/渊液/阳关/人中/五里 → 正规名；反关脉穴删除并入偏历/阳溪）；字段补空 170/176/220 均伴随 clinicalNotes 改写。放宽为「字段补空忽略 clinicalNotes」有 13 条候选（肺经 7 + 经外奇穴 6），需决策。
- **Worker F Find N2 E4B 实测（§30）**：APK `r22-int.apk` sha `08bf3f6d…`（439a77f5 debug arm64 benchmark）；6 样本（3 FINALIZED / 3 REJECTED）。CPU fresh 1 轮 cpu2 e2e 81.2s（prefill 27.79 / decode 49.09 / rebuild 1.32）；GPU fresh 1 轮 gpu3 e2e 82.1s（prefill 10.37 / decode 50.37 / unaccounted 8.98 / cleanup 4.53 / rebuild 6.13）→ GPU prefill −62.7% 被未归因+清理+重建抵消，e2e 基本持平；backend/preferredBackend 均如实 gpu（无 fallback）；gpu2/cpu3 均 `INVALID_JSON` 跑到 cap 1024（尾随空白 942/831；e2e 126.2/147.4s）；cpu1 `UNSUPPORTED_EVIDENCE_CLAIM`；`reasoning_budget observed=0` 恒 0；ModelInfo context UNKNOWN；contextual 路由无 RETRIEVAL 分段。设备偏好已恢复 cpu、模型已释放、官方 8054 `2f25aafb…` 已恢复、`stay_on_while_plugged_in=0`。
- 集成：merge `acd75b4d`(A) → `40d00e32`(C) → `9058fb9e`(license 4 路径：1653 changed paths，APACHE_AND_FORK 174 / FORK 744 / KB 732 / TP 3) → 本 ledger + upstream-sync-ledger §30 提交。门禁 @代码头 `9058fb9e`：license PASS（1653）、color audit PASS、flutter test **+3696 ~15 全过**、analyze 0 error / 0 warning（506 info）、JVM `:app:testDebugUnitTest` BUILD SUCCESSFUL（33 suites/259）。
- 设备：F 自建测试会话 206–209 留在 App 历史（UI 删除被自动模式分类器拦截，未绕过，待人工删除）；设备复测项：C 的 320dp 真机观感 UNKNOWN、D 的 Embedding Find N2 TRACE 仍 MISSING。
- 下一批：穴位 13 条候选决策；`search_tab.dart` 别名联想小切片；`build_classic_search_index.py` asset 前缀修复；GPU 未归因/清理/重建开销 + INVALID_JSON cap 截断诊断（F 线索 1/2）；设备 C 真机复验。
## 282. 2026-12-31→2027-01-01 r23 端到端用户工作流交付批次（问答闭环 / 工具闭环 / 方剂深度解读 / 后台索引断点续建 + 历史工作区清理）
- 基线 `10957ad3`（PR #922 r22 头）；上游源 `64e00c88` 未变；Find N2 `b2b45b8f` 全程连接；r23 新增 5 个 worktree/分支（A/B/C/D/integration，自 `10957ad3`），r21/r22 工作区原样保留。
- **第一阶段工作区清理**（`find-n2/20261231-r23/gates/r23-cleanup-record.md`）：worktree 68→25（回收 42 个已合并、仅伪脏、非 r21/r22 历史 worktree，2477.1 MB；对伪脏确认哈希==HEAD 小写 blob 后以 assume-unchanged 使 status 干净再普通 `git worktree remove`，全程无 --force/-D/clean）；保留 24（r21 7 + r22 5 + 未合并 10 + 真实未提交 2）；本地分支 102 未删（`git branch -d` 因未合入 master 拒绝）；`work/r12-tool-result-and-ui-20261228` 本地分支快进至 `10957ad3`；C 盘只读核查（1 个疑似遗留 `C:\Users\Jerry\UsersJerryAppDataLocalTemplibsqlite3.arm64.android.so` 1.8MB 待用户决定，未迁移）；受保护文件 sha 未变。
- **前提纠偏**：任务书要求「先完成历史工作区清理」已做；未重复 Embedding 查询闭环/本草/金匮/伤寒导入。任务书 C 的「用户能完成完整学习任务」以真实设备验收为准，本轮设备验收暴露并修复了 1 个集成回归（见 C-fix）。
- **Worker A 完整问答闭环** `5e53cafe`（11 文件 +1094/−29）：① `REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM` 由 schema 归 evidence + 文案修正（r22 F 线索 6）；② Native `Input token ids are too long` 原变 `LOCAL_AI_ERROR`/泄漏原始参数/账本 UNKNOWN → 新增 Kotlin `LocalAiNativePrefillOverflowPolicy`（JVM 4 用例）+ MainActivity 最小归类 `AI_INPUT_BUDGET_EXCEEDED`，Dart 同步识别，UI 可读中文、原文仅进 TRACE；③ `AssistantReasoningTurnLedger` 恢复文案按 durable failureCode 区分预算/传输/工具/协议。E2E 5 例（`test/r23_assistant_workflow_e2e_test.dart`）；定向 8 文件 +267 passed；JVM 34 suites/263 tests。未完成（如实）：INVALID_JSON 尾随空白跑 cap 属模型/受约束解码行为（cap 1024 与 schema 980 吻合，不改语法/门禁）；恢复长历史仍字符界；observed=0 未改。
- **Worker B 工具调用与解释闭环** `b9b9275d`（17 文件 +829/−148）：① 节气 `打开` 由澄清改确定性直开；补云气/子午流注/黄历/剂量口语动作词与别名；② 子午流注/经方剂量/黄历/梅花/小六壬/易经/八字/紫微 8 个工具页「返回 AI 助手」由旧式 String 改真实 `AssistantToolResult`（含结果字段/实际参数/sourceIds/disclaimer），五运六气复用 `YunQiToolService.execute`；③ `YunQiToolService`/`AlmanacToolService` 快照 displaySummary 改 `toUserVisibleText()` 去工具名/执行状态/参数/来源 dump。定向 11 文件 227 passed + 页面回归 41；新增 `test/r23_tool_page_return_test.dart`（5 页返回）。
- **Worker C 方剂深度学习闭环** `7648928f`（7 文件 +897/−16）：① `FormulaRelatedContextService` 确定性派生最多 3 首相关方剂（加减 + 同类鉴别）经 resolveFormula→prompt→adapter 全链路；质量门允许相关方剂条目、纳入讲稿观点归属、新增鉴别/加减追问覆盖门；② 截断标题讲稿（`…` 结尾）匹配 + heading 原文回退（剥条文序号），麻黄附子细辛汤挂真实伤寒论 315 条文；新 `test/r23_formula_deep_workflow_test.dart` 5 例（桂枝汤/麻黄附子细辛汤/小柴胡汤/无据边界/追问）。**C-fix `8bb4f370`**（6 文件 +389/−180）：设备验收发现集成后桂枝汤上下文 1758 字符 -> 必需证据 1630 tokens 超 4096 预算（`AI_INPUT_BUDGET_REQUIRED_EVIDENCE_EXCEEDED` 4623/4864），改为确定性字符预算打包（adapter 上限 1000 字符；相关方剂降至 1 加减 + 1 鉴别，仅名称/组成药名/主治≤30字；压缩规则与清单），每方完整上下文：桂枝汤 1758→993、麻黄附子细辛汤 1532→849、小柴胡汤 1980→991，全库 328 首 ≤999 字符；定向 19 文件 +218 passed；质量门/追问门/证据要求不放宽。
- **Worker D 后台索引断点续建真实验收（设备验收任务，无代码改动）**：Find N2 全流程 PASS——首问 classic（Q1 372ms/无 Embedding 加载；generation 4221 直到答后 17:34:09 才创建）→ BUILDING 中途 17:40:18 `am force-stop`（prekill 640 向量 → postkill 768=24×32 保留、journal 0B、integrity ok、旧 ACTIVE 4aa6 完好）→ 重开 App Q2 答后从 768 前缀续建（768→1088→1952→2304→3360→6844，同 generation/created_at）→ 构建期 Q3 对话 FINALIZED（`E4B_RELOAD_REQUIRED_EMBEDDING_RUNTIME_RESIDENT`→`E4B_NATIVE_SESSION_RESTORED` 互斥；无进度 UI；打断后仍 building）→ 19:13 原子激活（4221 active/6844/checksum `f01caed0…`/snapshot `24fb4e7a…`，旧 ACTIVE retired）→ Q5 激活后首次向量检索 PASS（RETRIEVAL 298s、4 个 source_ids、query embedding 加载、E4B 重载、contextChars 3512 vs classic 216），但该轮模型输出未引用证据被拒 `REASONING_RESPONSE_ANSWER_WITHOUT_EVIDENCE`（未持久化；非检索/索引失败）。**关键发现（未改代码）**：①[高] 查询侧每次向量检索全量重建源目录 + 6844 chunk/token 计数，设备实测 ≈296s（真正 query embed+排序 ~1.4s），建议单独立项缓存已验证 chunk manifest；②[中] 向量检索后模型未引用证据被拒；③[低] 遗留异源 BUILDING `9e1b…`(1344) 不清理；VALIDATING 中途 kill 未单独演练（单事务瞬态，单测覆盖）。
- **Worker E 集成 APK 设备验收（设备验收任务，无代码）**：r23-int.apk（`e5f528fc…`，A+B+C 首版）——Flow1 B 工具直开「打开五运六气」PASS（tap→`explicit_page_tool` 0.75s、1s 内页面可见、无 MODEL_INPUT/NATIVE_INFERENCE/无 E4B）；Flow2 桂枝汤 FAIL：未调模型即 `AI_INPUT_BUDGET_REQUIRED_EVIDENCE_EXCEEDED`（必需证据 1630、4623/4864>4096），A 文案/不泄漏/历史恢复文案验证 PASS。**E-fix 复测**（r23-int2.apk `1f9bf87a…`，含 C-fix）：**2/2 FINALIZED**——run1（自动，恢复 conv 207）budget totalReserved=4091（inputTokens 3067、context 975、sessionState 251）、`ttft=12.703s`、prefillTokens 2132、decodeTokens 491、sendMs 81002、e2eMs 98364、backend=cpu/fallback=none、source_ids `formula:guizhi_tang`、答 357 字（含栝蒌桂枝汤「加栝蒌根」与麻黄汤鉴别）；run2（干净新会话 conv 221）totalReserved=3959（sessionState 131）、ttft 12.702s、decode 452、e2eMs 80027、答 311 字（含栝蒌桂枝汤）。观察：[中] 两轮无显式「讲稿观点」归属与 UNKNOWN/MISSING 标注；相关方剂覆盖不稳定（run1 有麻黄汤鉴别、run2 仅栝蒌桂枝汤）；autoSend 与手动重置竞争；Flow3（工具结果→AI 解释）与鉴别追问真机未跑（NOT_RUN）。
- 集成链：`703d1faf`(A) → `84254e50`(C) → `e8de5d9d`(B) → `f30c51c3`(license 5 新路径：1653→1658，FORK 744→749；2 Kotlin + 3 tests) → `45803a8b`(C-fix) → 本 ledger 提交。门禁 @`45803a8b`（代码头）：license PASS（1658）、color audit PASS、flutter test **+3720 ~15 全过**（C-fix 后；C-fix 前 +3719）、analyze 0 error / 0 warning（506 info）、JVM BUILD SUCCESSFUL（34 suites/263 tests，Kotlin 自 f30c51c3 未变）。CI @最终头：见报告/PR。
- 清理：WSL r23 构建树删除；r23 temp/find-n2 证据保留；r23 5 个 worktree/分支保留；设备待收尾恢复官方 8054、stay_on=0；新增测试会话（D: 211–214；E: 215–218；E-fix: 219–221，207 被追加）待人工清理。
- 下一批：查询侧 chunk 重建缓存（296s→秒级）并复测 Q5 类答案引用；方剂答案讲稿观点显式归属与 UNKNOWN 标注质量；遗留 BUILDING generation 清理策略；INVALID_JSON cap 根因设备取证；E 的 Flow3 / 鉴别追问真机补测；设备测试会话清理。
## 283. 2027-01-01 r24 批次（Worker A Chunk Manifest Cache 实验 296s→2.97s——已按裁决剥离、非当前交付 / 方剂来源归属门 + 三轮真机复测 / 工具结果→AI 解释真机 / INVALID_JSON 与长历史取证）
- 基线 `e55fd6f4`（PR #922 r23 头）；上游 main `64e00c88` 未变；Find N2 `b2b45b8f` 全程连接；r24 新建 worktree：`r24-A-cache`、`r24-B-attribution`、`r24-integration`（后被并发会话占用，调度方改用 `r24-int-b`）。
- **并发会话异常**：r24 期间另一会话在 PR 分支 `work/r12-tool-result-and-ui-20261228` 推送了 `afd48a42`（invalidJsonDiagnostics 增加 requestId + truncationAssessment/truncationHint）与 `4ea76313`（测试），并在 `r24-integration` worktree 执行 checkout 到 PR 分支留下 15 项 dirty/UU 冲突与 `.claude/skills/*` 暂存文件（未触碰）。调度方从本地 `work/r24-integration`（cd734598）新建 `r24-int-b`，无冲突合并 `4ea76313`（`87537c99`），保留对方提交；旧 worktree 冲突现场原样保留未清理（待用户处理）。
- **Worker A 查询侧 Chunk Manifest Cache（历史实验实现；已按 Owner 裁决从最终整合代码中剥离，非当前交付）** `e6bb2dcd`（6 文件 +1595/−43；`ai_embedding_chunk_manifest_cache.dart` 与对应测试已删除，不属于当前交付）：新 `ai_embedding_chunk_manifest_cache.dart`（`AiEmbeddingChunkManifestIdentity` 11 字段：generationId/sourceSnapshotHash/modelConfigId/modelFingerprint/dimension/normalization/tokenizerId/tokenizerRevision/chunkingVersion/maxInputTokens/indexSchemaVersion；不可变 manifest 浅引用同一批 source/chunk + 精确 tokenCounts；单槽 `shared` 缓存，身份不符即 evict）；`ai_embedding_classic_source_catalog.dart` 进程级单飞投影+snapshotHash 缓存；`ai_cloud_embedding_app_retrieval.dart` ensureLocalIndex 用 loadSnapshot；`ai_cloud_embedding_vector_retrieval_service.dart` 按完整 identity 复用 manifest.chunks（命中 0 次 chunkWithinTokenBudget / 0 次文档 tokenizer），全部 fail-closed 分支先 invalidate，新增 Debug-only `AI_EMBEDDING_RETRIEVAL_PERF`；`ai_embedding_index_build_service.dart` 激活成功后发布 manifest。新测试 19 例；定向 19+33+30+3+60 全过；analyze 0/0。**设备实测（E；仅属该已剥离的历史实验实现，非当前版本性能）**：冷（重启后首次向量检索）`RETRIEVAL 307,006ms`（perf total_ms 306,858；`manifest_cache_hit=false`、`chunk_manifest_builds=1`、`document_tokenizer_calls=10187`）；**热（同进程第二次）`RETRIEVAL 2,974ms`（perf total_ms=2,847；`manifest_cache_hit=true`、tokenizer=0、builds=0、source_catalog_loads=0/累计1、query_embedding_ms=944、similarity_rank_ms=333）→ 该实验实现热查询 <3s（对 r23 298s ≈100×；仅历史实验数据，当前版本性能结论为 MISSING）**；source_ids 与 r23 Q5 同集合（4 个）；E4B/Embedding 互斥正常；内存 VmHWM ≈4.90GB（15GB 设备高峰 free≈0.84GB）；跨进程持久化需新 schema，按 §24 止步未做（重启后首问仍 ~307s）。
- **交付事实校准（2027-01-01，Owner 裁决方案 A；PR #922 与 master `0d389814` 整合 merge `52c94242`）**：① `e6bb2dcd` 是历史实验实现（r24 Worker A 的并行 chunk manifest 缓存），不是当前交付；② Find N2 热查询 2,974ms 与冷 307,006ms（约 100×）实测来自该现已删除的并行缓存实现，作为真实历史实验数据保留，但不得归属于当前 PR #922 整合版或 master #925，也不得写成当前版本性能 PASS；③ 该实现已按 Owner 裁决从最终整合代码中剥离：删除 `lib/services/ai_embedding_chunk_manifest_cache.dart` 与 `test/ai_embedding_chunk_manifest_cache_test.dart`（1063 行），回退 `ai_embedding_classic_source_catalog.dart` 快照缓存，移除 app_retrieval/index_build 的 manifestCache 接线与 `AI_EMBEDDING_QUERY_INDEX_SCHEMA_VERSION_MISMATCH` 查询门；④ 当前唯一 chunk manifest 缓存实现是 master `0d389814`（#925）的轻量 manifest（`AiEmbeddingChunkManifestKey`/轻量 `AiEmbeddingChunkManifest` + `mapFromManifest`，不持有完整 chunks/sources 文本）；⑤ #925 缓存的 Find N2 首次/命中耗时与 PSS/RSS 尚未完成真机验收，状态 MISSING。
- **Worker B 方剂答案来源归属（开发）** `cc3bd596` → B-fix `5e9bbf3d` → B-fix2 `cfe97874`（3 提交，adapter+prompt+测试）：① `_formulaCoverageChecklist` 讲稿观点由可选改必选（有讲稿标「讲稿观点/讲稿整理观点（非古籍原文）」；无讲稿「讲稿观点：MISSING」；缺古籍「古籍原文：MISSING」；出处不明 UNKNOWN）；② 新增整方来源归属门 `_formulaSourceAttributionFailure`（讲稿归属/AI归纳/无讲稿 MISSING 披露；fail-closed）；③ `_formulaDepthFailure` 增无古籍/出处 UNKNOWN 披露要求；古籍无 book 时渲染「出处 UNKNOWN」并禁止写死典籍名；④ B-fix：新增**仅 debug 的 `[FormulaGate] gate/code/sub` 子原因诊断（不含正文）**+ 标签变体容错（AI分析/归纳/推断、讲稿/倪师等）+ 清单 241 字符；⑤ B-fix2：清单显式要求字面「剂量比例」「配伍」（249 字符），补语义等价 relation/ratio 词，全库 328 首 modelContext ≤1000 字符（最大 ≤992）。定向 20 文件 +228 passed。**真机三轮（E）**：r1（cc3bd596）**0/3**（桂枝汤 SHALLOW、麻黄附子细辛汤 UNSUPPORTED、小柴胡汤 INCOMPLETE；decode 464/422/407 正常）；r2（B-fix）**1/3**（麻黄附子细辛汤 **FINALIZED** 323 字：讲稿观点/AI归纳/古籍原文《伤寒论·三一五》/相关方剂麻黄附子甘草汤[加减]；桂枝汤 SHALLOW `relationship_missing`；小柴胡汤 SHALLOW `ratio_missing`）；r3（B-fix2）**1/2**（小柴胡汤 **FINALIZED** 373 字 171/200：讲稿观点（非古籍原文）/方义属AI归纳/古籍原文伤寒论条文99/剂量比例/配伍；桂枝汤仍 `relationship_missing`，probe aiSynthesis=false）。**最新逐方结果：麻黄附子细辛汤、小柴胡汤 FINALIZED（2/3），桂枝汤仍被既有 depth 门 `relationship_missing` 拒绝（连续 3 轮，非新归属门）；归属标注目标在 3/3 回答均已出现（probe lectureMarker/aiAttribution=true）。** 观察：小柴胡汤称诸药均以「两」为单位（半夏半升、大枣十二枚不实）；麻黄附子细辛汤出处写「伤寒论·三一五」；均未强制提相关方剂。
- **Worker C 工具结果→AI 解释真机验收（设备只读）**：r23-int2.apk（e55fd6f4 代码）**PASS**——「打开五运六气」直开（无模型调用）→「将本次推算结果带回助手对话」→ 解释轮 FINALIZED（e2eMs 70,928、ttftSeconds 15.312、inputTokens 2536、totalReserved 3560、protocol 1058 含 executionResults、sourceIds `local-engine:yunqi` + `assistant-tool-invocation:tool-…`）；解释阶段无 TOOL_EXECUTION（只读 allowedCapabilityIds=[]），无重复执行；持久化 conv 223 msg 549–553。无阻断性代码缺陷（低优先观察：解释轮 PERSISTENCE 缺 conversation_id；工具气泡无 disclaimer）。
- **Worker D INVALID_JSON/长历史取证（设备只读）**：r23-int2 上 3 新样本（小青龙汤/conv145 长历史/桂枝汤）0 次 INVALID_JSON（decode 470/250/394、decodeAtCap=false）；r23-int2 累计 6 样本 0 次；r22 gpu2/cpu3 为唯一复现——`parseOffset==trimmedLength`、`Unexpected end of input`、`endsWithClosingBrace=false`、`leadingWhitespaceLength=0` → 模型写出 ~515/649 字符**未闭合 JSON** 后持续输出尾随空白至 cap 1024（非「完整 JSON+空白」）；0.20.1 无 finish/stop/流式 API，原始文本不落日志 → 具体字段/EOS 为 UNKNOWN；Dart 可得字段清单与 `invalidJsonDiagnostics`（仅 logcat）已梳理。长历史 conv 145（恢复 10 轮）→ `historyKept=0/10`、`history=0`、`sessionState=959`、`context=144`、`inputTokens=2868`、`totalReserved=3892`、FINALIZED（msg 556–559，NO_RESULTS 回答）——历史被预算全部逐出且不加系统说明；`observed=0` 根因=读未发送的基线 `aiConversation.getTokenCount()`（发送在 clone 上；B1 clone prefill=1933）；`historyBudgetEvicted` 日志取值早于 retainNewestTurns（逐出当轮恒 0）。候选：Native finish/EOS 或 SDK 升级、语法层脱敏隔离实验、invalidJsonDiagnostics 白名单字段入账本/TRACE、observed 对象修正、逐出日志时机、历史逐出是否短提示（合同决策）。并发提交 `afd48a42` 已为 invalidJsonDiagnostics 增加 requestId/truncationAssessment（非本调度 Worker，保留）。
- 集成链：`1bc3b228`(A) → `0297118a`(B) → `b7ab26be`(license 3 新路径：1658→1661，FORK 749→752) → `cd3d9912`(r23 e2e fixture 补（AI归纳）；修复全量测试发现的集成回归) → `cd734598`(merge B-fix) → `87537c99`(merge 并发 4ea76313) → `62a945a4`(merge B-fix2) → 本 ledger 提交。门禁 @`62a945a4`：license PASS（1661）、color PASS、flutter test **+3749 ~15 全过**（FT_EXIT=0）、analyze 0 error / 0 warning（508 info）、JVM BUILD SUCCESSFUL（34 suites/263 tests）。CI @最终头：见报告/PR。
- 设备收尾：恢复官方 8054、force-stop、`stay_on_while_plugged_in=0`、偏好 cpu；新增测试会话（225–238 等）待人工清理。
- 下一批：桂枝汤 `relationship_missing` 处置（提示/清单已三次迭代；选项：细化提示+小样本 eval、或质量方评估 depth 门对「仅列药名+角色」的回答容错、或接受拒绝）；#925 轻量 Chunk Manifest 缓存（当前唯一实现，master `0d389814`）的 Find N2 首次/命中耗时与 PSS/RSS 真机验收（MISSING；原「查询侧 manifest 跨进程持久化」属已剥离的 Worker A 实验实现，不再作为待办）；向量检索后答案质量（Q2/Q3 context 被压到 171/50 tokens、回答「未检索到具体方剂」却 FINALIZED）；小柴胡汤剂量单位陈述错误与条号准确性（质量方）；observed/逐出日志时机修复；旧 r24-integration worktree 冲突现场与 `.claude/skills/*` 暂存（并发会话遗留）待用户处置。

## 284. 2027-01-01→02 r25 批次（上游 master 34 commits 真实 merge 同步 + 方剂回答质量修复 + 长历史对话边界与预算正确性）

- 基线：fork `master`/`origin/master` `0d3898141d06908903d1cbe06a1e0e06cf2c0fad`；上游 `master` `7d9cb8989e7ca3ef073ac4dfaebdf6ab3a8096e5`（refs/remotes/upstream/master 由 GitHub API 逐对象重建并按原 SHA 校验；34 个上游独有提交，merge base `c0f14e77a7fb721fc332576d21fef5f100392d0b`，清单 `find-n2/20270101-r25/gates/upstream-34-commits.tsv`）；PR #922 启动头 `52c94242`（并发会话合并 master 0d389814 后的 r12/r23/r24 分支）。
- **并发会话**：r25 期间另一会话在 PR #922 分支再推 `9bf5f5de`（§283 校准）+ `db8a1455`（bounded evidence_trace observability，改 ai_trace/assistant_knowledge_context/adapter/local_ai_interview_screen 及测试），并曾推送 `8c95707a` 之外的同步分支？否（8c95707a 为本轮集成方推送）。集成方以 merge `79d46e01` 保留其成果；`local_ai_interview_screen.dart` 4 处冲突按「C 历史边界字段 + evidence_trace 字段并存」解决，`withHistoryBudget` 透传 trace 字段。
- **Worker A（开发/上游同步）**：分支 `work/r25-upstream-sync-20270101`，base `0d389814` → 真实 `git merge --no-ff` 上游 `7d9cb898`：merge `9ef4e11d`（parents `0d389814`+`7d9cb898`）→ 修整 `75fef4c6`（license 960 新增/24 删除）+`34c6eaf3`+`3094b20f`+`d5c3cb99`+`34c62b69`（normalizeQuery 改纯 Dart 3786 表，消除 OpenCC MethodChannel 在 widget test 悬空；刷新黄金夹具）+`ace010f3`+`ba50830d`/`4f6c65b1`（同步台账 §31 + PR #926 链接）→ 集成方补 `8c95707a`（品牌修正）。34/34 `merge-base --is-ancestor` PASS；`066f0baa` revert 保留（`assets/jingui_lecture/**` 0 文件，与上游 tip 文件集合一致）。PR **#926**（https://github.com/just2512/nihaixia-app/pull/926，OPEN，base master，head `8c95707a`，MERGEABLE/CLEAN）；CI on `8c95707a`：PR required gate / Flutter regression tests / Android arm64 / Branch validation ×2 / Fork license ×2 全部 **pass**（push 触发 run 的 heavy jobs 按规则 skipping）。本地门禁：License PASS（2205/39）、color PASS、analyze 0 error/0 warning、Flutter 全量 2950 passed/15 skipped/0 failed、JVM 206 tests、APK `sync-a25.apk` sha `ef08fd82…`。Find N2：DEVICE MISSING（Worker A 不碰 adb）。首跑 31 个失败清零（23 个 OpenCC 悬空为真实合并缺陷；2 路由/审计契约；6 数据/黄金夹具）。
- **Worker B（产品开发）**：分支 `work/r25-B-formula-quality-20270101`（base `52c94242`）提交 `615abe39`+`6f847d18`：① 桂枝汤 `relationship_missing` 根因=深度门 `_relationMarkers` 未覆盖真实讲稿证据的集体关系表述「调和营卫」（证据/相关方剂 2 条/上下文 986≤1000 均到位；非截断/非数据缺失）；`_relationMarkers` 增 12 个证据支撑关系词（不进 `_aiSynthesisMarkers`，`调和诸药` 仍不算关系），probe 增 content-free `relation=`/`ratio=`；② 小柴胡汤剂量单位错误根因=聚合单位断言「均以两为单位」逃过数字+单位 token 校验（数据/上下文/输出映射正确）；新增 `_formulaDoseUnitClaimFailure` fail-closed 门（绑定点名药味原载剂量，支持排除/其余措辞，跳过古籍 quote/他方名句），提示词规则行长度中性改为「原载剂量须逐味保留数值与原单位；不同单位不合并，不得说“均以某单位”。」。未放宽任何门/预算。测试：4 文件 70 passed；全量（615abe39）3767 passed/15 skipped/0 failed；analyze 0/0/506 info。设备（b25.apk=615abe39）：桂枝汤 4 试 FINALIZED；小柴胡 0/5（2 ai_synthesis_missing、2 新 quantity 门 unsupported_unit_claim、1 decode 1024）；麻黄 0/2 ai_synthesis_missing → 1/3；最终头复验 PENDING。
- **Worker C（产品开发）**：分支 `work/r25-C-history-budget-20270101`（base `52c94242`）提交 `11728cbb`+`989dab4e`：`LocalAiHistoryBudgetState` 四态（FULL_HISTORY_KEPT/PARTIAL/ALL_HISTORY_EVICTED/REQUEST_OVER_BUDGET）+ `historyBudgetEvicted`/`historyBudgetState` 改为 `retainNewestTurns` 后读取实际结果 + 全部逐出时用户可见固定边界提示并持久化 metadata（不泄漏正文/模型参数；不伪造摘要/不自动重放/不改裁剪策略）；observed=0 根因（基线 aiConversation 未发送，实际发送在 clone）按代码核实仅记录。JVM 35 suites/275 tests（新增 12/12，BUILD SUCCESSFUL 1m25s）；Flutter 全量 3773 passed；新增单测 6/6、屏幕 108/108；analyze 0/0；color PASS；2 新增测试路径 license 由集成登记。
- **集成（唯一 Integration）**：worktree `r25-integration` 分支 `work/r25-integration-20270101`（base `52c94242`）：
  - `e7232a65` #925 基线增量裁决移植：#925（AiEmbeddingChunkManifestKey/Manifest/mapFromManifest、单槽实例缓存、full identity、in-flight、失败清除）保留；仅移植 r24 A 独有增量——AiEmbeddingClassicSourceCatalog 进程级单飞投影+缓存 snapshot hash+loadSnapshot()、retrieval 复用 loader 已验证 hash（无 loader 时保持计算 fallback）、app_retrieval 就绪检查用缓存 hash、debug-only `AI_EMBEDDING_RETRIEVAL_PERF manifest_cache_hit/snapshot_hash_source/total_ms` 日志；不移植 index-build 发布共享缓存路径（与 #925 单槽设计不兼容，避免第二套缓存）。
  - `9c37961a` 两份并行协议统一：`docs/parallel-execution-protocol.md` 为唯一强制规范（§0 六条：一个调度入口/独立 worktree/开发 Worker 必须产品代码/紧密耦合同批集成/CI 等待不阻塞/不虚报不自动合并 master）；`docs/ai-parallel-execution-protocol.md` 转为 AI 工作流附件（保留 A/C/D/E/F/G 范围、L0-L4、台账字段），删除冲突的「每 PR 只集成一切片/禁止打包」条款。
  - `6c88bf68`(merge B)、`346f3ada`(merge C)、`2f9e83f5`(license 登记 C 2 路径，1664 paths)。
  - `15d60245` merge A 同步分支 `d5c3cb99`（71 冲突）：30 shanghan+22 jingui 条文资产取上游宋本统一版最终态（fork `_upstream.md` 6 文件作为 r22 历史资产保留在树中）；`assets/data/formulas.json` 字段级合并——上游 314 条最终态（合并 14 同方重复条目，新增桂苓甘草龙骨牡蛎汤）+ 重放 fork 独有 22 处字段（别名/关键词/1 处解释）；chinese_convert/classic_lecture_data/herb_repository/classic_search_service/formula_detail_screen/diagnostic_rules/build_classic_search_index.py 及相关测试取上游；symptom_check_screen/chat_screen/acupoint_repository 取 fork；`test/formula_intro_test.dart` 按上游删除（由 formula_index_test 取代）；classic_index.json.gz 与 formula_index.json 由工具按合并资产重建（classic_index 1735 条：讲稿 1314+古籍 421；formula_index 314 方/279 命中/708 条）；`bea25d46` license 对账（补齐 31 条 fork 路径→PASS 2256 changed paths/39 deletions：APACHE_AND_FORK 173 / FORK 753 / KB 1327 / THIRD 3）。
  - `05d4b65b` merge A 最终头 `4f6c65b1`（含 golden 刷新/纯 Dart 归一/夹具/台账；台账冲突按「HEAD §22–§30 + A 的 r25 节顺延为 §31」合并）。
  - `88175a77` 产品修复：`FormulaClassicContextService._loadCorpus` 改以 `FormulaMentionIndex` 预索引为首选候选（原按宋本截断篇名匹配会漏麻黄附子细辛汤/抵当丸等）+ 标题匹配兜底；`_classicFormulaAliases` 识别宋本词序「麻黄细辛附子汤」；同步后三首方剂经典条文归一为桂枝汤·一二/麻黄附子细辛汤·三〇一/小柴胡汤·九六；更新 12 个 fork 数据切片测试到同步基线（总数 314、新条号/quote、上游原文引用块保留古写与 fork 校订并存、石菖蒲正名、clause_450 五引用块、宋本卡位等）。
  - `58516351` 品牌统一（9 处上游旧品牌引用改「研纪」，`audit_product_brand.py --strict` PASS）+ golden 元数据刷新增量（仅 sourceManifest 2 个 sha256：classicIndex `37a9de20…`、formulaData `42798f75…`；查询 total/候选/上下文组成不变）+ 余下 2 个测试适配。
  - `79d46e01` merge 并发会话 `db8a1455`（evidence_trace）+ `aba4e24c`（移除未用 import）。
  - 本地门禁（最终头 `aba4e24c`/内容等同 `79d46e01`+import 清理）：License PASS（2256/39）、color PASS、version PASS、brand audit PASS、analyze Exit 0（0 error/0 warning，506–507 info）、Flutter 全量 **3795 passed / 15 skipped / 0 failed**（4m35s）、JVM **35 suites / 275 tests / 0 fail / 0 error / 0 skip**（BUILD SUCCESSFUL 1m31s）、APK `evidence/r25-int-final.apk`（sha256 `6bb41d32520cb1c61082c6675d4f761668ffb2755abbdd539c6f4d5922a0926a`）。
- **设备（Find N2 `b2b45b8f`，`r25-int-final.apk`，CPU E4B，TRACE 开）**：见下（待热查询复验完成后补齐）。
- **清理**：见最终报告 §F。
- **设备（Find N2 `b2b45b8f`，`r25-int-final.apk` sha256 `6bb41d32520cb1c61082c6675d4f761668ffb2755abbdd539c6f4d5922a0926a`，pid 9821，CPU E4B，TRACE 开；证据 `evidence/r25-final-device/`）**：
  - 方剂：桂枝汤 **FINALIZED PASS**（第 1 次即通过，req `5a03b9f66ac01e128b76e844efa92406`，e2e 75,025ms，TTFT 11.87s；probe seg 139,143 lectureMarker=true aiSynthesis=false aiAttribution=false relation=true ratio=true classicPresent=true relatedCount=2；答案含讲稿观点「五味药调和营卫」/古籍原文/剂量比例/相关方剂 2 条）；麻黄附子细辛汤 **0/3**（3 次均 `source_attribution UNSUPPORTED sub=ai_synthesis_missing`，probe relation/ratio/classic/lectureMarker 均 true 但 aiAttribution=false，模型漏「AI归纳」归属标注）；小柴胡汤 **0/4**（① decodeTokens=1024 截断 INVALID_JSON 类；② `lecture_attribution_missing`；③ `lecture_reuse_unattributed` 1 段 200 字；④ 被 r25 B 新增 `quantity UNSUPPORTED sub=unsupported_unit_claim` 门拦下真实「均以两为单位」断言）。最终头真机方剂合计 **1/3 FINALIZED**；与 B 分支 b25 结果同为 1/3（通过的仍为桂枝汤），失败均为模型输出未满足既有来源归属/协议门或新增正确性门，非崩溃、未放宽门。
  - 长历史边界（C）：真机日志实测 `historyBudgetState=ALL_HISTORY_EVICTED historyKept=0/1 historyBudgetEvicted=1`（05:21 麻黄、05:29 桂枝汤）与 `historyKept=0/3 historyBudgetEvicted=3`（08:02 冷检索轮）、`historyKept=0/1 historyBudgetEvicted=4`（08:05 热检索轮）；桂枝汤、Q3、Q4 UI 实际显示边界提示「本轮此前的完整对话历史因本地模型输入预算未能带入，本次回答未参考这些历史轮次；历史记录仍完整保留在 App 中。」；「全部逐出不再静默」真机生效。
  - 向量检索最终头复验（**热查询 PASS**）：同步后旧 ACTIVE 索引（`local-embedding-4221c118…`，快照 24fb4e7a…，6844 向量）与新语料快照 af12d7f4… 不匹配 → 自动重建新 generation `local-embedding-bffa1089…`（06:17:11 首次启动 160 向量后因 Q2 触发 E4B 重载打断；06:28:52 续建，07:43:57 active，6851 向量，checksum 35c9cfef…；旧代 retired）。重建期间 Q1/Q2/Q2b 回退 classic FINALIZED（contextChars=216，e2e 49,995/62,284/~56,000ms）。新 ACTIVE 后：**冷** Q3（req `637ff185b8eea7eaf0b0baa247a3c347`，08:02:05）`AI_EMBEDDING_RETRIEVAL_PERF manifest_cache_hit=false snapshot_hash_source=cached total_ms=298740`（298.7s），`historyKept=0/3 ALL_HISTORY_EVICTED`，`contextChars=3583 inputTokens=2989 totalReserved=4013`，FINALIZED（e2e 76,834ms，TTFT 13.82s）；**热** Q4（同进程第二次向量检索，req `f9ba2c43f12af88612599c96b4ab8d85`，08:05:34）`AI_EMBEDDING_RETRIEVAL_PERF manifest_cache_hit=true snapshot_hash_source=cached total_ms=2880`（**2.88s < 3s 目标**；cold→hot ≈ 103.7×），`historyKept=0/1 historyBudgetEvicted=4 ALL_HISTORY_EVICTED`，`contextChars=3583 inputTokens=2992 totalReserved=4016`，FINALIZED（e2e 84,078ms，TTFT 14.33s）。r24 热查询 2.974s（trace）/2.847s（perf）证据保留，最终头复验为 perf total_ms=2,880ms。端到端答案内容：Q3/Q4 均 FINALIZED 但模型称「检索到的证据ID…未明确关联到具体方剂条目」（向量检索命中证据 3583 字进入上下文，答案内容质量仍为观察项）。
  - 设备数据：新代 active 后 `ai_embedding_vectors` 6851（旧代 6844/6838/6801/1344 保留）；DB `db-after.sqlite` 130,199,552 B；终态 RSS 4.37GB/PSS 4.28GB（Embedding+E4B 切换后）；收尾已恢复官方 8054（`lastUpdateTime=08:10:20`）、`stay_on_while_plugged_in=0`、force-stop。

## 285. 2027-01-02 r26 批次（方剂回答质量 / 结构化截断分类 / 向量冷路径 / 证据闭环计数 + 最终头真机复验）

- 基线：`5de949ae5f21e9d50685e8266d93723f25dd61f9`（PR #922 当前 HEAD，OPEN/MERGEABLE/CLEAN；base master `0d389814`）；上游 master `7d9cb8989e7ca3ef073ac4dfaebdf6ab3a8096e5` 未变。r25 的 PR #926（`8c95707a`）仍 OPEN。集成目标：新分支 `work/r26-integration-20270102` → 新 PR **#927**（先以 #922 分支为 base 的堆叠 PR 创建；**PR #922 于 2027-01-02 11:45:11 +0800 由远端合并入 master `cfcd54ac`** 后，base 改为 master——master 内容与 `5de949ae` 完全相同，PR #927 diff 仍仅 r26 增量 35 文件；再 merge origin/master 使分支不落后并触发 pull_request CI；不合并 master、不关闭现有 PR）。
- 并行：四个独立 worktree（`r26-A-formula`、`r26-B-structured`、`r26-C-coldpath`、`r26-D-evidence`）同批并发；A/C/D 约 09:23 启动、B 09:26 启动（首启被 auto 模式分类器瞬时拦截后原样重试）；首次产品提交时间：D `10:35`、A `10:41`、C `10:58`、B `11:24`；集成合并时间：D `10:42`(`beb43000`)、A `10:47`(`d98eff0c`)、C `11:01`(`1f1c6fd2`)、B `11:36`(`8678062b`)；license 登记 `848544c1`。
- **Worker A（开发，`aba3b127`，5 文件 +367/−19）**：① 麻黄附子细辛汤 r25 3/3 `ai_synthesis_missing` = 证据门误拒：`_aiSynthesisMarkers` 含讲稿原文「合力」「表里双解」（26/314 首讲稿同样冲突，注释与列表自相矛盾）→ 新增 `_hasNonLectureAiSynthesisMarker`/`_hasLectureAiSynthesisMarker`（只要求讲稿之外的分析词；讲稿归属门仍强制；model 自加「配伍/相配/共奏」仍拒），probe 新增 `aiLectureQuote=`；② 小柴胡 `lecture_attribution_missing`/`lecture_reuse_unattributed` = 模型漏标归属（门正确），诱因是旧 2×200 必达要点把「讲稿观点」排在相关方剂之后、第 2 段恒 199/200 → 重排（必标讲稿观点→余量内相关方剂、必须写两段、逐味按原单位），清单 252→256、314 首上下文最大 998≤1000；35 字剂量规则等长改写点名「禁写“均以两/某单位”」；③ 未放宽任何门/预算/200 字。定向 5 文件 78 passed；analyze 0/0/506 info。
- **Worker B（开发，`ec1c4a89`，19 文件 +1043/−126）**：输出 cap 真实来源=`LocalAiMessageInputPolicy.maxStructuredReplyOutputTokens` 固定 1024（文本）/1536（附件）；schema 上限 980/1459/1373 均在 cap 内；r25 `1efe5939` 全量 logcat 实锤：650 字符未闭合 JSON + 832 字符尾随空白至 cap，`decodeTokens=1024 decodeAtCap=true`；旧缺陷：Native 的 `decodeAtCap/decodeTokens/maxOutputTokens` 只进 logcat 未回传 Dart（与普通 INVALID_JSON 同归、`truncationAssessment` 恒 UNKNOWN）、`EMPTY_MODEL_RESPONSE` 被误归 internalProtocolBinding、`maxOutputTokenFor` 死代码。修复：`LocalAiGenerationBoundary`（含显式 `finishReason=UNKNOWN`；LiteRT-LM 0.20.1 `javap` 复核无 finish/stop API）经 channel 回传两条发送路径；`ReasoningResponseCodec.classifyParseFailure` 仅 `INVALID_JSON && decodeAtCap` 升级 `REASONING_RESPONSE_TRUNCATED_AT_OUTPUT_CAP`（diagnostics 保留原 INVALID_JSON，response 仍 null）；空回复改可恢复 `EMPTY_MODEL_RESPONSE`；UI 截断/空回复专用恢复提示；删除死函数；不自动重试、不改 4096/证据门。全量 Flutter 3812 passed，JVM 35/276。对 A 范围 3 处、`local_ai_interview_screen.dart` 4 处窄 hunk（合并后与 A 无冲突）。
- **Worker C（开发，`270675c1`，7 文件 +1411/−65，新增 `test/ai_embedding_manifest_reuse_test.dart`）**：冷路径根因=查询时首次构建 manifest 对 6851 chunk 逐块纯 Dart SentencePiece 分词（WSL JIT 实测 10,227 次 countTokens ≈149s，对应设备 298.7s；source catalog/hash/粗切/排序均非主因）。优化：① `AiEmbeddingIndexBuildService` 把构建期精确 bounded manifest 按完整 11 字段 key 发布到进程单槽（查询 `manifest_source=published`，0 分词）；② `AiEmbeddingChunker.reconstructPersistedChunks` + `AiEmbeddingChunkManifest.fromVerifiedChunks`：确定性 chunker 重建分段，逐块复算 chunkId+contentHash 与持久化全等、source 闭合才接受（仅 Local 固定 512 预算；其他预算/异常/不匹配回退精确分词 fail-closed）；匹配真实 1735 源/6851 chunk 重建 0 mismatch（WSL JIT 2,090–2,359ms+261–304ms）；③ debug-only `AI_EMBEDDING_RETRIEVAL_PERF` 扩展 `manifest_source/document_tokenizer_calls/resolve_model_ms/snapshot_load_ms/source_snapshot_ms/manifest_ms/query_tokens_ms/query_embedding_ms/rank_ms/map_ms/total_ms`；`AiEmbeddingChunkManifestEntry.tokenCount` int→int?（仅 2 处测试读取）。未改 schema/Kotlin/排序/候选数/证据。定向 143+50 passed；analyze 0/0/506。
- **Worker D（开发，`defb3adc`，3 文件 +170/−14）**：复核 `5de949ae` PASS；发现 P1 真实缺陷：`assistant_knowledge_context.dart` 追加证据块 `endOffset=buffer.length` 含 `writeln` 尾换行，最终 `rawResult.trim()` 去掉它 → 预算未满（Q5 used 4111/6500）时最后 1 条完整证据恒被判 `truncated` 并从 `rankedEvidence`/model-input 剔除（6 候选→5→4 假象；正文其实仍在 guarded 上下文）。修复 `_evidenceBlockContentEnd`（buffer.length-1）用于 4 处块尾；6500 上限/来源解析/引用校验/拒绝规则不变；新增 2 测试（6 候选预算内全进 + 超 6500 仍截断）；golden `ai_retrieval_golden_metadata.json` 7 处语义字段（桂枝汤基线第 6 块 clause_017 恢复 presented/ranked）。低证据量 FINALIZED（`INSUFFICIENT_EVIDENCE`/`OBSERVED_EMPTY`）经协议核对合规非缺陷。定向 53+103+112 passed；analyze 0/0/506。
- **集成**：license 登记 C 新测试路径（inventory 2257/39，FORK_COMMERCIAL 754，dep5 CRLF 精确插入）；快速门禁 color/brand/version PASS；analyze（CI 口径 `--no-fatal-infos`）Exit 0 0/0/506；Flutter 全量 **3829 passed / 15 skipped / 0 failed**（首跑 1 例 `create_folder_dialog_test` sqflite 共享测试库 locked 环境 flake：单跑 2/2 通过 + 全量复跑全绿）；JVM **35 suites / 276 tests / 0 fail / 0 error / 0 skip**；APK `evidence/r26-int-final.apk` sha256 `9e132a44593317b4de466927b9fd684de955164cab8a1acd2785c01dca7858e1`；PR #927 base=#922 分支（堆叠）。
- **Find N2 真机（`r26-int-final.apk`，CPU E4B，TRACE 开，pid 8689，12:20→14:17；证据 `evidence/device/`）**：
  - 方剂 **2/3 FINALIZED**：桂枝汤 FINALIZED（12:30，req `6f17b240…`，e2e 92,691ms，probe lectureMarker=true aiAttribution=true aiLectureQuote=false relation=true ratio=true relatedCount=2）；**麻黄附子细辛汤 FINALIZED**（12:34，req `1cfb56cf…`，e2e 73,500ms，probe aiSynthesis=true aiLectureQuote=true aiAttribution=true——r25 0/3 已修复）；小柴胡汤 **0/5**：①12:45 `decodeTokens=1024` 截断 → B 新诊断 `truncationAssessment=TRUNCATED_AT_OUTPUT_CAP, originalFailureCode=REASONING_RESPONSE_INVALID_JSON, finishReason=UNKNOWN, decodeAtCap=true`（raw 1472/trimmed 641/尾空白 831）+ UI「本轮学习助手回复在本地模型输出上限处被截断…可以缩短问题或减少本轮附带资料后重新发送」；②12:48 `lecture_reuse_unattributed`；③12:50 `lecture_attribution_missing`；④12:53 `lecture_reuse_unattributed`；⑤13:15 `quantity UNSUPPORTED sub=unsupported_quantity_claim`（probe lectureMarker/aiAttribution 均 true）。
  - 结构化截断（B）：上条真机实证；空回复分类仅单测覆盖（DEVICE MISSING）。
  - 向量冷/热（C，主 AI 屏新会话 97 字 prompt，首问 classic 216 字符，第二问起 embedding）：Q1（13:19）classic 后 `decodeTokens=1024` 截断 REJECTED（同类截断）；**冷 Q2**（req=b5574600…，13:22:57）`AI_EMBEDDING_RETRIEVAL_PERF manifest_cache_hit=true manifest_source=reconstructed snapshot_hash_source=cached document_tokenizer_calls=0 resolve_model_ms=7 snapshot_load_ms=996 source_snapshot_ms=0 manifest_ms=4732 query_tokens_ms=1548 query_embedding_ms=1416 rank_ms=316 map_ms=11 total_ms=9032` → **9.03s**（r25 冷 298,740ms，≈33×）；**热 Q3**（14:07:09）`manifest_source=instance … manifest_ms=1 query_tokens_ms=2 query_embedding_ms=760 rank_ms=239 map_ms=3 total_ms=2002` → **2.0s**（r25 2,880ms）；冷/热 `source_ids`（6 条）与 chunk_id 顺序完全一致（bencao 333_增补灶心土、shanghan clause_040、neijing 75_着至教论篇、jingui clause_109、jingui clause_084、bencao 329_增补薤白）；VmHWM 4,881,044 kB / PSS 1,128,780 kB / RSS 1,205,988 kB。
  - 证据闭环（D）：Q2 trace RETRIEVAL `candidate_count=6 budget_kept=6 context_ranked=6 source_resolution 6/6`，budget used 3835/6500，`truncated_evidence_ids=[] omitted_evidence_ids=[]`；MODEL_INPUT `model_input_evidence_count=6 known=6 context_characters={guarded:3583,supplemental:5418,session_state:257}`（r25 Q5 为 4/6）。
  - **新发现（跨修复交互，未在 r26 内解决）**：6 条证据进入 `reasoning_context` 后 Native 预检按真实 tokenizer 计 **4383~4387 > 4096 → `AI_INPUT_BUDGET_EXCEEDED`**（系统 879 + 模型输入 2416~2420 + 模板 64 + 输出 1024；`NATIVE_INFERENCE UNKNOWN`、`PERSISTENCE NOT_STARTED NATIVE_TURN_NOT_PERSISTED`、UI「本轮输入超出本地模型 4096 token 预算，未调用本地模型…」）。r25 Q3/Q4 在 5 条证据时 totalReserved=4013 刚好通过，但当时 `contextTruncated=true, context=0`（证据正文被裁光、模型只收到 ID）→ 向量→答案闭环从未真正送达证据正文；修复后 fail-closed 明确拒绝。未放宽 4096。下一轮方向：压缩模型可见协议元数据（6/6 时 `rankedEvidence` 与 `knownEvidenceIds` 重复列出同一批 191 字符 evidenceId）、或按完整证据块裁剪 optional evidence 并记录 omitted、或缩短 evidenceId 形态（属协议决策）。
  - 设备收尾：官方 8054 恢复（`lastUpdateTime=2027-01-02 14:17:37`）、`stay_on_while_plugged_in=0`、force-stop；未清理用户数据/模型/会话；DB `db-after.sqlite` 130,224,128 B（quick_check ok，723 消息）；本轮新增会话/拒绝轮未清理（待常规清理）。
- **清理与保护**：r26 WSL 树（`/home/actions/r26-{a26,b26,c26,d26,int26}`）与临时目录收尾处理见 r26 报告 §F；受保护文件（`pubspec.lock`/`app-keyring.json`/`build-baseline.sh`）SHA 未变；`D:\app` 主 checkout 未动（master `7f35eb34`）。
