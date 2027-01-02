# 上游同步执行台账

> 本文件约束 `just2512/nihaixia-app` 对原始仓库的增量吸收。同步源固定为
> `jangviktor-web/nihaixia-app:main`；禁止将上游分支整仓合并到本仓库。
> 状态只表示本台账所列范围，不得从源码存在、上游 CI 通过或提交说明推定本仓库验收通过。

## 1. 本轮固定基线

| 项目 | 值 |
|---|---|
| 本仓库集成分支 | `master` |
| 本仓库基线 HEAD | `09a3a00148aba99eb03d6f7cd99f6791e66ff936` |
| 唯一上游源 | `jangviktor-web/nihaixia-app` |
| 上游分支 | `main`（上游默认分支；不再使用其旧 `master`） |
| 上游基线 HEAD | `4c66bd3af3c45523033ebcb68e1afba45f429351` |
| 共同祖先 | `c0f14e77a7fb721fc332576d21fef5f100392d0b` |
| 核验日期 | 2026-11-16 |

本轮 Compare API 核验：本仓库相对上游 main 领先 1242、落后 632 个提交。基于共同祖先的文件树比较：上游单方面变化 3064 个文件、本仓库单方面变化 330 个文件、双方均修改 40 个路径；其中 37 个路径的双方最终内容不同，另有 3 个路径是本仓库删除而上游仍修改。文件树统计包含 Web 构建输出等生成文件，不能直接当作应同步的源码数量。

## 2. 不可覆盖的本仓库边界

以下内容是同步硬约束：

1. 保持本仓库 `master` 为唯一集成基线；功能切片从最新 `master` 或已合入的同步基线派生独立分支，经 PR、小批量验收后集成。
2. 保留本仓库产品规范、AI 能力审计、AI 执行台账和并行工作协议。任何上游内容不得降低这些规范的要求。
3. 保留本仓库 AI 现代化实现：问诊控制器、确定性诊断规则、Headless Capability、AI 对真实业务结果的解释、知识来源 ID、TRACE、Find N2 适配和现有数据清理边界。共享文件必须手工语义合并。
4. 不恢复上游自动更新提示/下载链路。当前本仓库已删除 `lib/services/update_service.dart` 和 `test/update_download_sources_test.dart`；不得重新引入启动时检查上游 Release、弹窗或自动下载。
5. 不恢复上游 `.github/workflows/gitee-sync.yml`，除非另有明确的镜像同步决策。
6. 不复制上游 `docs/web/**`、Pages bundle、缓存、打包产物或版本发布文件。源码和资源整合完成后，使用本仓库自己的构建命令生成 Pages。
7. 不直接继承上游 `pubspec.yaml` 的版本号、README 下载地址、Release Notes、APK 或签名配置。发布版本由本仓库单独管理；升级兼容必须验证 applicationId、签名证书、versionCode 和旧库迁移。
8. 不以提交说明代替核验。数据文件要校验条目数、主键、引用、来源及原文；生成索引需证明输入、排序、映射与幂等性。

权威约束文件：
- `docs/product-positioning-and-boundaries.md`
- `docs/ai-capability-audit.md`
- `docs/ai-modernization-execution-ledger.md`
- `docs/ai-parallel-execution-protocol.md`

## 3. 第一批：经典资料、本草资料、穴位功能

### 3.1 本草讲稿库

| 上游提交 | 文件范围 | 决策 | 原因 / 验收条件 |
|---|---|---|---|
| `b120bc04cd6894ac329c94d05401d2c5cb2fd085` | `assets/bencao_lecture/**`（upstream/main 当前 336 个文件，含 335 篇讲稿及索引/资源） | `ACCEPT_CANDIDATE / IMPLEMENTATION_PENDING` | 上游 main 已有讲稿资产及配套阅读/索引实现。按仓库声明的 Apache-2.0 许可口径同步并保留许可、版权与归属信息；验收文件清单、索引映射、资源引用、搜索/详情跳转和现有功能回归。不要求重新考证纸本底本，不重复审核已有医学资料。导入时保留 fork 自有 `herbs.json`，不整文件覆盖。 |
| `b120bc04cd6894ac329c94d05401d2c5cb2fd085` | `lib/data/bencao_lecture_data.dart`、`bencao_lecture_index.dart`、`bencao_library_screen.dart`、药材双向联动及搜索入口 | `ACCEPT_CANDIDATE / IMPLEMENTATION_PENDING` | 与讲稿资产同一切片集成，避免悬空入口；复用 fork 现有药材详情、路由和搜索基础设施，人工合并映射，不覆盖现有药材记录。 |

备注：上游 `docs/bencao_ingestion_plan.md` 是 2026-11-01 的历史计划，仍写 SHELVED；但当前 main 已存在 336 个本草资产及完整阅读/索引代码。该状态与当前文件树不一致，按过期计划记录，不得作为本仓库暂停同步的依据。

### 3.2 针灸穴位功能

| 上游提交 | 文件范围 | 决策 | 验收条件 |
|---|---|---|---|
| `e7d1edaec63b9cebf3e0d81f6e9f47db703a9ce1` | `lib/screens/acupoint_detail_screen.dart`、`test/acupoint_sparse_detail_test.dart` | `ACCEPT_CANDIDATE` | 移植同经络左右滑动及 State 更新逻辑；合并本仓库现有 AI/页面改造；验证边界不循环、纵向滚动不被抢占、同位置换穴时标题与内容同步。 |
| `b8146d3a17d4934045770142f3b9faf73e6ca9bd` | `lib/screens/acupoint_detail_screen.dart`、`lib/screens/bookmarks_screen.dart` | `ACCEPT_CANDIDATE` | 复用既有 bookmarks 表，不新增收藏表；核对收藏类型/路由跳转及已有药材、方剂收藏不回归。 |
| `e9aab33003048d47191b1530c35f5b3188c13f75` | `lib/screens/acupuncture_screen.dart`、`test/acupoint_sparse_detail_test.dart` | `ACCEPT_CANDIDATE` | 字段稀疏穴位仍可打开详情；验证原有列表筛选、详情入口及异常降级。 |
| `cbb72f05a3ed00242319b474c5de7f1bcdefe61b` | `lib/screens/acupoint_detail_screen.dart`、`test/acupoint_detail_layout_test.dart` | `ACCEPT_CANDIDATE` | 属性文字改为可换行容器；保留现有主题样式；运行 320dp/大字号几何回归。 |
| `df410b47eaa32d76680d83536e28b87bef0e9c3f` | `assets/zhenjiu_lecture/acupoint_index.json`、`tool/import_renji_zhenjiu.py`、`tool/reindex_zhenjiu_index.py` | `ACCEPT_CANDIDATE` | 先核对输入讲稿未变化；复算 9 个跨经重名穴过滤规则；验证篇目归属、索引键及重建幂等性。不得运行会重写全部讲稿正文的旧导入器。 |
| `0fa22644b185b6383114fb12893524a7e353a905` | `lib/data/acupoint_repository.dart` | `ACCEPT_CANDIDATE` | 只评估 `跗阳/附阳`、`譩譆/譩嘻` 异体字映射；与本仓库别名表合并，确认正反向解析一致，不覆盖其他别名规则。 |

以下上游提交不随 UI 功能一并引入：

| 上游提交 | 文件范围 | 决策 | 原因 |
|---|---|---|---|
| `97498712911264054d20d23537b5df4bb21a688d` | `assets/data/acupoints.json` | `HOLD / DOMAIN_REVIEW` | 该提交批量改写 401 条临床心悟格式并清理内容。它不只是 UI 格式修复，涉及医学文本的删改、字段归属和含义；必须按条目审查差异及来源，不能整文件覆盖。 |
| `16487d0a61fd14e878d44097b5f4a72bb418f295` | `CHANGELOG.md`、三语 README、`RELEASE_NOTES.md`、`pubspec.yaml`、`release_notes/**`、`docs/web/**` 等 | `REJECT_AS_RELEASE_BUNDLE` | 上游发版信息、下载链接、版本号、Screenshots 和 Web 构建产物不属于本仓库发布，不直接同步。可单独吸收经验证的源代码修复，不能照搬整个 release commit。 |

第一批总状态：`PARTIAL`。穴位功能与医案方名异写已合入；经典/本草正文因权利来源证据缺失仍 HOLD。

## 4. 第二批：共享逻辑专项复核

| 文件/领域 | 当前状态 | 处理要求 |
|---|---|---|
| `lib/engine/diagnostic_engine.dart`、`diagnostic_rules.dart` | `NOT_STARTED` | 对照规则差异，检查 canonical keys、分支遮蔽、合病/兼病可达性、脉舌问诊映射及回归；禁止整文件覆盖。 |
| `lib/data/medical_case_data.dart`、`database_helper.dart`、医案资产 | `NOT_STARTED` | 检查 schema、迁移、旧库保留、来源 ledger、主键和引用完整性；先做只读差异盘点，再做最小迁移。 |
| `lib/screens/chat_screen.dart`、`main.dart`、首页/设置/知识库共享页面 | `NOT_STARTED` | 保护本仓库 AI 调度、模式边界、Headless 工具、TRACE、折叠屏布局和更新机制；按函数/调用链移植。 |
| `pubspec.yaml`、`android/app/build.gradle.kts`、CI | `NOT_STARTED` | 逐项比较依赖、SDK、签名、ABI 和 workflow；不继承上游版本号，不引入上游 release/update 工作流。 |

## 5. 验收证据和状态定义

统一采用：`NOT_STARTED / IN_PROGRESS / PASS / PARTIAL / FAIL / BLOCKED / UNKNOWN`。

每个完成条目必须记录：
- 上游 commit SHA 与上游文件路径；
- 本仓库工作分支、base SHA、head SHA；
- 实际变更文件和语义合并说明；
- 测试名称/命令、真实结果、CI workflow 与 run ID；
- 数据迁移/索引检查结果；
- 未完成项、风险、回滚方式。

未运行的测试记为 `UNKNOWN`；只有局部通过记为 `PARTIAL`；上游提交自身的测试结论不得直接记作本仓库 PASS。涉及 Find N2、APK 覆盖安装和签名的项目必须等待本地设备证据。

## 6. 本轮下一步

1. 集成金匮 2 个、伤寒 16 个 upstream-only 资产，并只追加对应索引项；不得覆盖 fork 已有条文或本地独有条目。
2. 集成本草 336 个资产文件及上游已有的索引、阅读、药材双向联动和搜索代码；复用 fork 465 味药库，不整表替换。
3. 第二批按已存在能力做差异收敛：辨证引擎已有逻辑标记 ALREADY_PRESENT；医案、数据库和共享页面只吸收明确缺口，不重写 AI 现代化链路。
4. 只运行受本轮实际代码/资产变更影响的定向检查及必要 CI；不为追求测试数量增加泛化测试。

## 7. 2026-11-16 第一批穴位切片执行记录

| 项目 | 记录 |
|---|---|
| 代码分支 | `sync/upstream-acupoint-code-20261116` |
| 代码分支 HEAD | `08c3ed55ba2ada20049b472e26acaaf4eed749be` |
| PR | [#194](https://github.com/just2512/nihaixia-app/pull/194) | 穴位功能 | `MERGED`；CI run `43781702971` Flutter regression 与 Android arm64 均 SUCCESS；Find N2 实机 UNKNOWN |
| 基线 | `09a3a00148aba99eb03d6f7cd99f6791e66ff936` |
| CI | [run 43781702971](https://github.com/just2512/nihaixia-app/actions/runs/43781702971)：Flutter regression 与 Android arm64 APK/单测均 `SUCCESS`；Find N2 实机 `UNKNOWN` |

本切片对应上游 SHA：
- `e7d1edaec63b9cebf3e0d81f6e9f47db703a9ce1`
- `b8146d3a17d4934045770142f3b9faf73e6ca9bd`
- `e9aab33003048d47191b1530c35f5b3188c13f75`
- `cbb72f05a3ed00242319b474c5de7f1bcdefe61b`
- `df410b47eaa32d76680d83536e28b87bef0e9c3f`
- `0fa22644b185b6383114fb12893524a7e353a905`

本仓库实际改动：
- `lib/screens/acupoint_detail_screen.dart`：同经络滑动、切换 State 重建、收藏按钮、古籍章节入口、长属性换行；保留本仓库临床心悟处方公式显示和折叠屏路由。
- `lib/screens/acupuncture_screen.dart`：稀疏字段不再阻止打开详情；保留折叠屏路由。
- `lib/screens/bookmarks_screen.dart`：支持穴位收藏打开详情；收藏图标单独分类。
- `lib/data/acupoint_repository.dart`：只纳入已核对的异体字映射，不移植上游整套全局别名算法。
- `assets/zhenjiu_lecture/acupoint_index.json`：仅更新九个跨经重名/异写穴位条目；上游 72 篇的 seq→asset 清单经核对与本仓库完全一致。
- `tool/import_renji_zhenjiu.py`：增加章节过滤和稳定排序，保留本仓库现有排除词语义；主导入入口标注为会改写全部讲稿。
- `tool/reindex_zhenjiu_index.py`：新增安全重建工具，只读 72 篇现有 Markdown 和 Dart 清单，仅写回 JSON 索引。
- 测试：新增 `test/acupoint_sparse_detail_test.dart`、`test/acupoint_detail_layout_test.dart`、`test/acupoint_index_cross_meridian_test.dart`。

核验状态：
- 文件级对照：已完成；只触及上述 10 个文件。
- 序号映射：72 篇 Dart 清单与 upstream/main 完全一致；九个索引条目的 seq 均指向预期经络章节。
- 自动验收：PR #194 / #195 云端门禁通过；PR #193、#196 各自最新 head 的验收状态见对应 PR Checks。
- Find N2 真机滑动、收藏持久化、古籍跳转、折叠屏分栏：`UNKNOWN`，需要设备实测。
- 未合并，未改变 `master`。



## 8. 2026-11-16 第二批共享逻辑专项复核

本节是只读差异审计及独立小切片记录。不得把上游旧提交直接 cherry-pick 到当前主线；共享文件以当前 fork 的业务行为、AI 能力规范和数据来源约束为准。

### 8.1 辨证引擎与规则

| 上游提交 | 上游变化 | fork 现状 | 决策 |
|---|---|---|---|
| `c241e695b2d63f1096aa4607ed2f1c7100ea336b` | 增加 `answerZhenJia`、`healthyBaselineOk`、寒热真假线索参与真假寒热辨别；并调整十问流程与结果说明 | fork 的 `diagnostic_engine.dart` 已有上述接口与流程；当前 `getSimilarityRanking` 已返回 `List<(String, double)>` | `ALREADY_PRESENT / NO_PORT`。不能按上游版本覆盖；后续如复核，只比较具体规则分支及合病/兼病可达性。 |
| `f938728fe70095498abca60b5baf64058ad3d0f8` | 口语语料参与方剂相似度排序，委托 `FormulaMatcher.rank` | fork 已采用浮点相似度返回类型，但需保留本仓库现有规则和评分输入契约 | `PARTIAL / REVIEW_REQUIRED`。不单独替换诊断引擎；任何语料排序变化须用现有黄金用例验证，不得影响确定性诊断结论。 |
| `be4bf6b31e1630be293443ef12bcc90d927ac111` | 将寒热真假线索表移入 `DiagnosticRules.zhenJiaClueKeys`，新增一页式症状自查入口 | fork 的 `chat_screen.dart` 仍持有局部线索表；fork 不存在 `lib/screens/symptom_check_screen.dart` | `OPTIONAL_REFACTOR / NOT_PORTED`。只提取常量不改变诊断行为；一页式自查是独立交互产品任务，先确认与当前 AI 问诊流程的关系，再实施。 |

硬约束：不得覆盖 fork 的 `diagnostic_engine.dart`、`diagnostic_rules.dart`、`formula_rules.dart`。诊断结论必须仍来自实际规则执行结果；AI 解释与治疗知识讲解遵守现有产品规范。

### 8.2 医案索引与来源

| 上游提交 | 上游变化 | fork 现状 | 决策 |
|---|---|---|---|
| `5574ae07bed13bf3f6cdaefd3fc46764ad1b1fe3` | 医案方名异写索引 | `lib/data/medical_case_data.dart`、`test/medical_case_formula_alias_extract_test.dart` | `ACCEPTED / PASS`，PR #195 已合入；只收录唯一映射方名异写，过滤非方名称号并跳过歧义别名；医案原文、序号和 source ledger 未改；CI run `43782949576` Flutter regression 与 Android arm64 均 SUCCESS |
| `7e02db56686b0e683de9aa19b4135ff10256e167` | 增加穴位名抽取、`diagnosisNorm`、`matchesNormalized`，用于症状→穴位→医案扩展检索 | fork 的 `assistant_knowledge_context.dart` 已存在医案和穴位分开的检索/引用链，医案引用会读取来源账本 | `HOLD / RETRIEVAL_GOLDEN_REQUIRED`。不把新索引字段直接加到 MedicalCase；须先证明它能改善现有 AI 检索黄金集，且每条召回仍携带稳定 sourceId 与来源状态。 |
| `688d6b30fddc31e0683570bb9029ed38f9666755` | 批量简体化医案、删除占位/不可用记录、修改方药和药材映射、调整条目总量 | fork 保留 1256 条实质病例及原始 seq，并增加逐条 `source_ledger.json` 来源状态 | `REJECT_AS_BULK_DATA_SYNC`。不整表覆盖、不重排 seq、不删除病例。任何内容纠错或删例必须逐条审计原文、身份、来源、引用、AI 检索影响和回归。 |

### 8.3 SQLite / 数据库迁移

| 上游提交 | 上游变化 | fork 现状 | 决策 |
|---|---|---|---|
| `47d7e5b11f9e4d67428866ff84f2cc57fc4a7d01` | 旧问倪师 AI 对话表 `llm_sessions/llm_turns`，数据库 version 5→6 | fork 数据库 version 7，已有 `assistant_conversations`、`assistant_messages`、`tcm_interview_tasks` 等 AI 现代化表和事务/生命周期实现 | `REJECT_OLD_SCHEMA`。禁止将上游 v6 migration 覆盖到 fork v7；保留当前会话持久化、数据清除与恢复行为。 |
| `6260574ee566cdb759452c0256306a0b8066003c` | 引入 Web SQLite 条件工厂 | fork DB helper 与平台文件/AI 数据边界已有差异；上游实现未覆盖 fork 的 v7 AI 表 | `HOLD / PLATFORM_SCOPE_REVIEW`。仅在明确需要浏览器持久化数据库时，单独核对 Web 工厂、资产、测试和数据隔离；不得与 Android 数据库迁移合并。 |

### 8.4 共享页面与启动链路

| 上游提交 | 上游变化 | 决策 |
|---|---|---|
| `2d228f67268ab006b846c173489cd56930fef5b2`、`1318bd960e4d25575ead3ee19c1a9bc8473aeb25` | Home/Chat 宽屏侧边导航、PageBody、选项 chip 换行及编译修正 | `HOLD / RESPONSIVE_SCOPE`。可作为 Web 桌面端独立候选；不得替换 fork 当前 Find N2 折叠屏路由和 AI 页面状态。 |
| `7e02db56686b0e683de9aa19b4135ff10256e167`、`47d7e5b11f9e4d67428866ff84f2cc57fc4a7d01` | 上游旧「问倪师AI」端点设置、单独会话持久化与清除入口 | `REJECT_AS_OLD_AI_IMPLEMENTATION`。不得替换本仓库 AI orchestrator、Tool Router、TRACE、会话表和数据清除边界。 |
| 上游 `main.dart` 并行加载提交 `f72869e397fa5d1cad54c28f27dfbbfee92a5be0` | 将八个仓库的串行启动改为 `Future.wait` | `HOLD / LOAD_DEPENDENCY_CHECK`。先逐个确认 Repository.load 无共享状态依赖、初始化顺序和失败降级语义，再决定是否独立移植。 |

### 8.5 PR 与当前验收状态

| PR | 工作范围 | 状态 |
|---|---|---|
| [#193](https://github.com/just2512/nihaixia-app/pull/193) | 同步台账 | Draft / OPEN；仅一个文档文件，当前 head 与 Checks 以 PR 页面为准 |
| [#194](https://github.com/just2512/nihaixia-app/pull/194) | 穴位 UI、讲稿索引与安全重建工具 | MERGED；CI run `43781702971` Flutter regression 与 Android arm64 均 SUCCESS；实机 UNKNOWN |
| [#195](https://github.com/just2512/nihaixia-app/pull/195) | 医案唯一方名异写抽取 | MERGED；CI run `43782949576` Flutter regression 与 Android arm64 均 SUCCESS |

以上 PR 均从 fork 当前 master 的 `09a3a00148aba99eb03d6f7cd99f6791e66ff936` 单独派生，不把台账分支或未验收代码合入 master。PR/CI 的最终结论以对应 head SHA 的实际检查为准。


## 10. 第一批经典与本草资产的实际差异（2026-11-16）

### 10.1 金匮与伤寒

| 目录 | upstream/main 文件数 | fork 当前文件数 | upstream-only 文件 | 决策 |
|---|---:|---:|---|---|
| `assets/jingui/` | 433 | 453 | `clause_453.md`、`clause_454.md` | `ACCEPT_CANDIDATE / INTEGRATION_PENDING`；只追加 2 个文件及对应索引项，保留 fork 的其余条目 |
| `assets/shanghan/` | 395 | 380 | `176_board.jpg`、4 篇六经附录、`clause_380.md`—`clause_390.md` | `ACCEPT_CANDIDATE / INTEGRATION_PENDING`；只追加 16 个文件及对应索引项，保留 fork 的 `clause_000.md` 和其他本地内容 |
| `assets/neijing/` | 无新增路径 | 有既有文件差异 | 需要看具体差异是否造成学习功能缺口 | `REVIEW_ONLY_IF_BEHAVIORAL_GAP`；不重复审核整库 |

这些文件已经存在于 upstream/main 的实际文件树。当前同步不要求补齐纸本版本、卷页、影印本坐标；应保留原始文件、索引语义和仓库许可/归属信息。只有遇到文件本身明确标示的第三方单独许可或排除声明，才对该文件单独处理，不把个别例外扩大成整书阻塞。

### 10.2 本草讲稿库

上游 `assets/bencao_lecture/` 当前有 336 个文件（335 篇讲稿正文及配套索引/资源），并已提供 `bencao_lecture_data.dart`、`bencao_lecture_index.dart`、`bencao_library_screen.dart`、药材反向联动和搜索入口。上游 `docs/bencao_ingestion_plan.md` 的 SHELVED 状态是 2026-11-01 的历史计划，与当前 main 的真实资产/功能状态不一致，不构成同步阻断。

- `assets/bencao_lecture/**`：`ACCEPT_CANDIDATE / INTEGRATION_PENDING`；按原文件导入并检查数量、文件名/序号、Markdown 资产引用。
- 本草索引、阅读、联动和搜索代码：`ACCEPT_CANDIDATE / INTEGRATION_PENDING`；与资产同一切片集成，避免悬空入口。
- upstream 与 fork 根目录 `LICENSE` 文件 SHA 均为 `261eeb9e9f8b2b4b0d119366dda99c6fd7d35c64`，声明 Apache-2.0。同步时保留该许可、版权和归属信息；不额外要求纸本底本或独立授权材料作为整批技术同步前置条件。此记录说明仓库声明的许可口径，不对未核实的第三方权属作法律保证。
- fork 已有 `assets/data/herbs.json` 465 味结构化药库，当前 SHA 与 upstream 不同；保留 fork 数据，不整文件覆盖，只合并讲稿必要映射。

工程验收聚焦实际可用性：资产注册、索引映射、药材详情双向跳转、搜索命中及现有药库回归，不重复开展整库医学审核。

### 10.3 第一批当前交付边界

- 针灸穴位功能：PR #194 已合入 master；Flutter regression 与 Android arm64 CI 均 PASS；Find N2 真机验收 UNKNOWN。
- 金匮/伤寒新增条文与附录：待从 upstream/main 小批量追加，保留 fork 原有条目。
- 本草 335 篇讲稿正文及阅读入口：待集成上游现有 336 文件资产及配套代码；不再受纸本考证或整库权利审查阻塞。
- 上游 `docs/web/**` 和发版生成文件：REJECT，不复制。

## 11. 经典/本草内容对应的上游提交 SHA 补录

| 内容 | 上游提交 SHA | 说明 |
|---|---|---|
| 金匮新增/讲解条文 | `688d6b30fddc31e0683570bb9029ed38f9666755` | 包含 `clause_453.md`、`clause_454.md` 的条文卡讲解更新 |
| 金匮条文原文引用块 | `a0380f2afd7531e084c61a6db2e758499aab8560` | 为条文卡补原文引用块；现代讲解仍需独立来源核验 |
| 伤寒补录条文 | `ffff7ba46d8906473ac2084736e68dc1c6fd0efb` | 补录条文 380—390 等内容，现代讲稿文本不能整批复制 |
| 伤寒宋本统一与附录/排版 | `741afaa685c4307afb78dd116eefcab067a1d711` | 涉及 `clause_380.md`、`clause_390.md` 和四篇六经附录；需同时复核版本及讲解来源 |
| 伤寒条文编号修订 | `1ac793216168031ca0bd204783d64c4535299fa6` | 条文 381 编号/标准条号修订 |
| 伤寒原文标点统一 | `f9f0d05991e5a0c15934afce6710d33365163d2e` | 全库标点格式调整 |
| 本草 335 篇讲稿库 | `b120bc04cd6894ac329c94d05401d2c5cb2fd085` | 新增本草讲稿正文、索引和药材双向联动 |

上述 SHA 用于追踪上游具体变更。实际采纳以文件树差异、fork 侧索引/资源引用检查和本仓库 CI 为准；不要求对既有内容重新考古或重复医学审核。


## 12. 2026-11-16 CI 增量复核

| PR | 当前 head | CI 运行 | 结果 | 解释 |
|---|---|---|---|---|
| #194 穴位功能 | `08c3ed55ba2ada20049b472e26acaaf4eed749be` | [43781702971](https://github.com/just2512/nihaixia-app/actions/runs/43781702971) | Flutter regression SUCCESS；Android arm64 APK/单测 SUCCESS；branch validation SKIPPED | MERGED；Find N2 实机 UNKNOWN |
| #195 医案方名异写 | `99c6832f523750f7b616f4304885bb9f08b425d9` | [43782949576](https://github.com/just2512/nihaixia-app/actions/runs/43782949576) | Flutter regression SUCCESS；Android arm64 APK/单测 SUCCESS；branch validation SKIPPED | MERGED |
| #193 上游同步台账 | 当前 PR 文档 head（以页面元数据为准） | [43785885645](https://github.com/just2512/nihaixia-app/actions/runs/43785885645) | Flutter regression IN_PROGRESS；branch validation SKIPPED | Draft，等待检查完成 |

PR #194 与 PR #195 的云端门禁均已通过并合入；Find N2 真机项仍保留 UNKNOWN。PR #193 只包含同步台账文档，等待最新 head CI。


## 13. 合并与重放基线更新（2026-11-16）

| 项目 | 新状态 | 证据 |
|---|---|---|
| 集成主线 | `master` 已从 `09a3a00148aba99eb03d6f7cd99f6791e66ff936` 前进到 `31ed1c7a16e5ebe2b7a355dd76b915d9f3ba764a` | PR #194、#195 已分别 squash merge |
| PR #194 | `MERGED` | [合并提交 `5a9c0271`](https://github.com/just2512/nihaixia-app/commit/5a9c027150f89f730e1c4d9614fcae7f3e7862ac)；Flutter regression 与 Android arm64 APK/单测均 `SUCCESS`；真机仍 `UNKNOWN` |
| PR #195 | `MERGED` | [合并提交 `31ed1c7a`](https://github.com/just2512/nihaixia-app/commit/31ed1c7a16e5ebe2b7a355dd76b915d9f3ba764a)；run `43782949576` Flutter regression 与 Android arm64 均 `SUCCESS` |
| PR #193 | `DRAFT / OPEN` | 已重放到最新 master `31ed1c7a`；只包含 `docs/upstream-sync-ledger.md`；最新 head / Checks 以 PR 元数据为准 |

### #195 最终 CI 记录

PR #195 最新 head `99c6832f523750f7b616f4304885bb9f08b425d9` 的 run `43782949576`：Flutter regression 与 Android arm64 均 `SUCCESS`；已 squash 合入 master，合并提交 `31ed1c7a16e5ebe2b7a355dd76b915d9f3ba764a`。

PR #195 已完成合入，当前 master 已前进至 `31ed1c7a16e5ebe2b7a355dd76b915d9f3ba764a`。

### 重放规则

PR #195 曾以 `5a9c0271` 为父提交独立重放、验收后合入；PR #193 已重新以最新 master `31ed1c7a` 为唯一父提交重放，只保留台账一个文件。
- #195：`lib/data/medical_case_data.dart`、`test/medical_case_formula_alias_extract_test.dart`
- #193：`docs/upstream-sync-ledger.md`

没有把 #193 台账或 #195 医案代码混入 #194 穴位功能提交；本次重放也没有更改已验收代码内容。


## 14. 2026-11-16 第二轮复核：AI 结果真实性门禁

### 14.1 当前主线与唯一上游源
- 当前集成基线：`master @ 31ed1c7a16e5ebe2b7a355dd76b915d9f3ba764a`。
- 当前唯一上游源：`jangviktor-web/nihaixia-app:main @ 4c66bd3af3c45523033ebcb68e1afba45f429351`。
- 本轮未发现 upstream/main 有新的 HEAD 变化；不做整仓合并或盲目同步。
- PR #194（穴位）与 PR #195（医案方名异写）均已完成独立小批量集成；各自 CI 证据见第 12 节。

### 14.2 复核发现与代码切片
- 发现 `AssistantToolResult.validateFor()` 允许 `status=SUCCEEDED` 且 `sourceIds=[]`；结构化字段存在并不证明结果经过 App 业务执行或能追溯来源。
- 发现旧式 Page Tool String 回传被包装成 SUCCEEDED，并被赋予 `local-page-tool:<toolId>`；页面路由身份不是业务执行来源。
- 发现未验证的 UNKNOWN 旧文本在后续轮次及历史恢复时可能被重新放进模型 transcript。
- 独立分支 `work/assistant-verified-tool-results-20261116` / PR [#196](https://github.com/just2512/nihaixia-app/pull/196) 只改：
  - `lib/models/assistant_tool_result.dart`
  - `lib/screens/local_ai_interview_screen.dart`
  - `test/assistant_tool_result_test.dart`
  - `test/assistant_tool_result_handoff_test.dart`
  - `docs/assistant-tool-capability-audit.md`
- 当前 PR head：`d7373e36e6c1fb7e071d982b51b3b5ef8f6ff7a5`；GitHub Actions run [43785779751](https://github.com/just2512/nihaixia-app/actions/runs/43785779751) 正在运行，验收状态保持 `IN_PROGRESS`，不得预先记 PASS。

### 14.3 结果真实性边界
- SUCCEEDED 必须带真实业务来源标识；空 sourceIds 的 success 被拒绝，`local-page-tool:` 页面路由标识被拒绝作为来源。
- 未结构化的 legacy String 页面回传降为 UNKNOWN；仍可在用户时间线查看，但不触发 AI 解读，不写入当前模型 transcript。
- 历史恢复时，旧记录若状态 UNKNOWN 或来源包含 `local-page-tool:`，仍可见，但不回放给模型。
- 本地 deterministic executors 的成功结果继续由各自 App executor 提供 `local-engine:`、`local-data:`、`local-rule:` 等真实标识；缺少来源不能通过通用占位标识绕过。
- 没有修改 `DiagnosticEngine`、`DiagnosticRules`、`TcmInterviewConversationController`、排盘/历法/五运六气/剂量/方剂计算；没有修改 AI Orchestrator、ToolRouter、KnowledgeContextBuilder、数据库 schema 或更新机制。

### 14.4 当前待办
1. 等待 PR #196 最新 head 的 Flutter regression 与 Android arm64 CI；只在二者通过后合并。
2. PR #193 台账文档分支重放到当前 master 后，核实最新 head 和文档 CI，再合并。
3. 金匮/伤寒增量与本草讲稿阅读层转入小批量集成；上游 LICENSE/NOTICE 按原样保留，个别明确例外按文件处理，不设全库阻塞。
4. Find N2 实机滑动/折叠屏/本地 E4B 多轮与工具端恢复测试仍为设备侧 UNKNOWN；CI 不替代实机证据。


## 15. 2026-11-16 当前状态与第二轮验收
- PR #194：MERGED；Flutter regression 与 Android arm64 均 PASS；Find N2 实机操作仍 UNKNOWN。
- PR #195：MERGED；Flutter regression 与 Android arm64 均 PASS；未修改医案原文、序号或来源台账。
- PR #196：Draft / OPEN；head `d7373e36e6c1fb7e071d982b51b3b5ef8f6ff7a5`；CI run [43785779751](https://github.com/just2512/nihaixia-app/actions/runs/43785779751) 仍在运行；未合并。
- PR #193：Draft / OPEN；已以 master `31ed1c7a` 为父提交重放，只包含同步台账文档；CI/Checks 以 PR 页面最新 head 为准，避免将台账自身的旧 head 或旧 run 写成当前状态。
- 经典/本草新增资产尚未进入 fork；状态为集成待办，不是来源考古或全库授权阻塞。

## 16. 2026-11-16 最终收口记录（本节为当前状态权威）

> 前文 §§1、12—15 保留各阶段快照与审计轨迹；若其中 master SHA、PR 状态或 CI 状态与本节不同，以本节和 GitHub 当前 PR/Actions 元数据为准。

### 16.1 当前同步基线

| 项目 | 当前值 |
|---|---|
| 集成分支 | just2512/nihaixia-app:master |
| 当前 master HEAD（本节写入时） | 2a9929fa30c2c3a9728c08f7645825addf4a90e7 |
| 唯一上游同步源 | jangviktor-web/nihaixia-app:main |
| upstream/main HEAD（本节写入时） | 4c66bd3af3c45523033ebcb68e1afba45f429351 |
| 上游 HEAD 是否发生新变化 | 本轮重新核对未发现变化；不需要重跑整仓差异审计 |

### 16.2 已合入 master 的小批量切片

| PR | 合并提交 | 内容范围 | 云端验收 |
|---|---|---|---|
| #194 | 5a9c027150f89f730e1c4d9614fcae7f3e7862ac | 穴位滑动、收藏、稀疏详情、长属性换行、古籍入口、跨经索引消歧 | run 43781702971 Flutter regression + Android arm64 APK/单测均 SUCCESS |
| #195 | 31ed1c7a16e5ebe2b7a355dd76b915d9f3ba764a | 医案方名唯一异写归一；跳过非方名与歧义别名 | run 43782949576 Flutter regression + Android arm64 APK/单测均 SUCCESS |
| #196 | 2ab2d9e68d125feb8b0d0ef1b35aef6cc1e97afe | 业务结果来源/参数真实性门禁；UNKNOWN 和旧 Page String 不进入模型事实上下文 | run 43787526563 Flutter regression + Android arm64 均 SUCCESS；run 43787521411 静态分析、changed tests 和 pairing SUCCESS |
| #197 | 2a9929fa30c2c3a9728c08f7645825addf4a90e7 | 玉匣灵兆本机时辰查询接入助手对话 Headless 执行；特殊观察占法保留原页面 | run 43790380338 Flutter regression + Android arm64 构建/单测均 SUCCESS；run 43790378186 静态分析、changed tests 和 pairing SUCCESS |

PR #197 的结果边界：
- 当前时辰查询使用 App 本机 DateTime.now() 和现有 kYuXiaJiShiChenOmens 本地数据，返回实际时间、UTC 偏移、时辰、对应条文和 sourceId local-data:yuxiaji-omen。
- “鸦鸣鹊噪方向”“占灯花法”需要用户实际观察；助手不会将其误作当前时辰查询，也不会让 AI 猜测来向或灯芯形态。
- 对话解释明确限定为民俗文本释义，不是科学预测或医学诊断；不得从面热、眼跳、耳鸣、心惊、肉颤等文本推断疾病、病因或健康风险。
- 新工具复用原页面的时辰纯函数，不新增第二套算法、Agent/DAG、ToolRouter、数据库表或诊断规则。

### 16.3 AI / App 业务边界复核结论

当前产品规范、能力审计、执行台账和代码链一致遵守以下原则：

1. **AI 是交互与理解中枢，不是业务规则和计算引擎。** AI 识别意图、提取参数、判断缺项、追问、选择 App 已有能力，并解释经过校验的结果。
2. **App 执行确定性业务。** 排盘、规则问诊、时辰/历法、剂量换算等仍由 App 原有引擎或受控本地 executor 执行；不允许模型自行计算、覆盖或伪造结果。
3. **仅已执行且校验的真实结果进入 AI 事实上下文。** 结果必须为 SUCCEEDED，具有结构化 values、实际参数（若该工具有参数）和可追溯 sourceIds，并通过 validateFor() / validateArgumentsMatch()。FAILED、CANCELLED、NO_RESULT、UNKNOWN 或仅页面路由标识不得作为事实交给模型。
4. **医学诊断必须有双重依据。** 诊断结论来自 App 确定性规则实际执行；每条医学判断还必须有本地知识库可追溯 sourceId 支持。知识库无证据时标记 MISSING，不由模型记忆或推断补成诊断。
5. **同一助手对话完成闭环。** 用户提出需求后由 AI 识别和追问，App 后台执行现有能力，校验通过后在当前对话解释结果；只有确需用户提供方向、形态等现场观察的功能，才进入原页面完成输入。

当前助手能力注册表：
- 18 个 Headless deterministic/data executors；
- 5 个 Page-only 浏览入口（古籍、知识库、医案、诊断历史、重症资料）；
- 1 个 Inline deterministic structured diagnosis workflow。
- Page-only 浏览入口不是待补齐的“后台计算器”，不为增加 Headless 数量而改写。
- 问诊助手、工具助手、学习助手、玄学大师共用现有对话、知识检索和结果解释边界；命理/民俗结果只支持文化释义，不可升级为医学诊断。

### 16.4 保护项核验

- 本轮没有修改 DiagnosticEngine、DiagnosticRules、FormulaRules、问诊规则/题目、排盘引擎、剂量计算算法或数据库 schema。
- 保留 docs/product-positioning-and-boundaries.md、docs/ai-capability-audit.md、docs/ai-modernization-execution-ledger.md 和并行执行协议。
- 没有恢复上游自动更新提示、启动检查、自动下载或 Gitee 同步；手动更新机制未被覆盖。
- 没有将上游 Pages bundle、Release 版本/下载链接、签名配置或构建产物带入主线。

### 16.5 尚未关闭的真实阻塞

| 项目 | 状态 | 关闭条件 |
|---|---|---|
| 金匮/伤寒新增条文与附录 | INTEGRATION_PENDING | 追加 upstream-only 的 2 个金匮文件和 16 个伤寒文件，补齐索引引用并做定向资产测试；不覆盖 fork 本地条目 |
| 本草 335 篇讲稿与阅读入口 | INTEGRATION_PENDING | 集成 upstream 已有 336 个资产及配套入口/索引/联动，复用 fork 465 味药库；检查文件/资源映射、阅读和搜索，不做整库重审 |
| OPPO Find N2 实机验收 | UNKNOWN | 用户设备实测同经络滑动、收藏持久化、古籍跳转、内外屏/半折叠布局 |
| Native E4B 实机多轮 | UNKNOWN | Find N2 实测多轮、取消、重建/恢复、强制停止重启与 TRACE；云端 CI 不替代设备证据 |

以上剩余项分别属于代码/资产集成待办和真实设备验收项；不存在以纸本考据或整库权利核验阻塞经典/本草同步的要求。云端 CI 不替代 Find N2 真机证据，也不得为了标记完成而降低验收标准。

### 16.6 当前 PR #193

PR #193 仅新增本文件；本节落到当前 master 2a9929fa 后，分支必须以该 SHA 为唯一父提交重放，compare 应为 ahead 1 / behind 0。台账 PR 的 CI 只验文档变更，不替代上表四条代码 PR 的验收证据。

## 17. 2026-11-16 同步范围纠偏与当前执行口径（覆盖前述历史 HOLD）

本节为当前执行口径；前文 §§3、6、10、14—16 中将本草/经典整批内容设为“纸本版本/来源权利链核验完成前不得同步”的 HOLD，均以本节为准撤销。此前该门槛是执行台账自行增加的过度保守条件，不是用户明确提出的产品要求，也不是本仓库产品规范要求。项目目标是诊疗全过程学习，不是古籍考古；不能把上游已经存在的学习资料和功能长期搁置在纸本考据流程中。

### 17.1 已核实的事实

| 范围 | upstream/main | fork master | 当前差异与处理 |
|---|---|---|---|
| 本草讲稿 | `assets/bencao_lecture/` 336 个文件，含 335 篇讲稿正文及索引/资源；另有 `bencao_lecture_data.dart`、`bencao_lecture_index.dart`、`bencao_library_screen.dart` 和药材联动/搜索实现 | 没有 `assets/bencao_lecture/` 及对应阅读层；已有 `assets/data/herbs.json` 465 味结构化药库 | 补本草讲稿阅读层和关联能力；保留 fork 的 465 味药库，不覆盖 upstream/fork 内容差异 |
| 金匮 | 433 个文件 | 453 个文件 | upstream-only 为 `clause_453.md`、`clause_454.md`；仅追加并注册这 2 项 |
| 伤寒 | 395 个文件 | 380 个文件 | upstream-only 为 `176_board.jpg`、4 篇六经附录及 `clause_380.md`—`clause_390.md`；仅补这 16 项，保留 fork 的 `clause_000.md` 和其他本地内容 |
| 穴位 | 上游已有同经络切换、稀疏字段详情等改进 | PR #194 已合入 | 云端 Flutter regression 与 Android arm64 检查通过；Find N2 实机仍为设备侧 UNKNOWN |
| 医案别名 | 上游提供唯一方名异写索引变更 | PR #195 已合入 | 只合唯一可判定别名，不覆盖医案正文和来源台账 |

上游本草源提交：`b120bc04cd6894ac329c94d05401d2c5cb2fd085`。金匮增量：`688d6b30fddc31e0683570bb9029ed38f9666755`、`a0380f2afd7531e084c61a6db2e758499aab8560`。伤寒增量：`ffff7ba46d8906473ac2084736e68dc1c6fd0efb`、`741afaa685c4307afb78dd116eefcab067a1d711`、`1ac793216168031ca0bd204783d64c4535299fa6`、`f9f0d05991e5a0c15934afce6710d33365163d2e`。

### 17.2 许可和来源口径

- upstream 与 fork 当前根目录 `LICENSE` 文件 SHA 均为 `261eeb9e9f8b2b4b0d119366dda99c6fd7d35c64`，声明 Apache License 2.0。同步时保留许可证、版权/归属声明及明确的 NOTICE/文件级许可信息。
- 不再要求纸本底本、版本卷页、影印本坐标或额外书面授权证明作为整批技术同步的前置门槛。上游 `docs/bencao_ingestion_plan.md` 中 2026-11-01 的 SHELVED 记载属于历史计划，已与当前 main 的实际资产/功能状态不一致。
- 本台账不对任何未核实的第三方权属作法律保证。若同步时实际发现某个文件含明确的第三方单独许可、版权排除声明或来源冲突，只对该文件单独处理；不得将个别例外扩大成整类资料或整套知识库的阻塞。
- 既有且可定位的医学知识不重复开展整库医学审核。只检查新增文件本身的结构完整性、资产路径、索引映射和现有 App 引用是否正确；内容问题有具体证据时才按具体条目修复。

### 17.3 原定实施顺序与完成状态

1. **经典增量**：已完成。金匮2篇 Markdown；伤寒16个 upstream-only 文件（15篇 Markdown + 1张板书图）。上游宋本第176条与 fork 本地同路径条文冲突，另存 `clause_176_upstream.md` 并建立独立阅读项，未覆盖本地原文。
2. **本草讲稿**：已完成。336个上游资产（335篇讲稿 + 索引）、阅读清单/页面、药材详情反向关联、搜索索引和 AI sourceId/backlink 已集成；本地465味药库保持原样。
3. **第二批共享逻辑**：已完成审计并收敛。辨证已有能力标记 `ALREADY_PRESENT`；医案1256条、原始序号与来源账本保护；旧数据库v6不覆盖fork v7；共享页面无已证明的迁移收益，不作代码搬运。
4. **验收**：PR #198、#199、#201、#202 均已独立合并；对应 Flutter regression 与要求的 Android arm64 门禁通过。后续仅剩 Find N2 真机验收，不再安排无目标的云端扩展测试。


### 17.4 当前状态（2026-11-16 第一批及第二批云端收口）

- 当前集成基线：`just2512/nihaixia-app:master @ 8d0b3e1c77167dcbd6e94588fb9ae56e1162d759`。
- 唯一 upstream source：`jangviktor-web/nihaixia-app:main @ 4c66bd3af3c45523033ebcb68e1afba45f429351`；本轮核验时上游 HEAD 未变化。
- PR #193—#202 中相关 PR #198、#199、#200、#201、#202 均已合并；经典、本草和阅读导航/板书补充均已进入 master。
- AI 结果真实性门禁、问诊/工具/学习/玄学四类助手、确定性业务执行、知识来源引用及手动更新机制保留。
- PR #198：run `43799309770` Flutter regression + Android arm64 均 SUCCESS。
- PR #199：run `43800855316` Flutter regression + Android arm64 均 SUCCESS。
- PR #201：run `43810936336` Flutter regression SUCCESS，新增阅读入口与药材反向跳转 Widget 点击验收。
- PR #202：run `43813263514` Flutter regression + Android arm64 均 SUCCESS。
- PR #202 合并后 master commit `8d0b3e1c77167dcbd6e94588fb9ae56e1162d759` 的 post-merge Flutter regression / Quality Gate 已启动；以该 master SHA 的最新 Actions 结果为准。
- Find N2 真机阅读跳转、内外屏/半折叠布局和 Native E4B 多轮/恢复仍为设备侧 UNKNOWN；云端 CI 不替代设备证据。



## 18. 2026-11-16 经典资料增量切片（独立分支实施）

### 18.1 文件差异结论

- 基线：`master @ c69b5ba95f2ac50516cfcb184f1467a285a73545`。
- 上游：`jangviktor-web/nihaixia-app:main @ 4c66bd3af3c45523033ebcb68e1afba45f429351`。
- 金匮：新增路径仅 `clause_453.md`、`clause_454.md`；共同的 431 个路径中有 423 个内容 SHA 不同。
- 伤寒：上游独有16个文件由15篇 Markdown（11个 `clause_380.md`—`clause_390.md` + 4篇六经附录）及1张 `176_board.jpg` 构成；共同的379个原路径内容 SHA 全部不同。
- 为处理 `clause_176.md` 同路径冲突，PR #202 将上游宋本第176条另存为 fork 专用路径 `clause_176_upstream.md`，并保留原始 `176_board.jpg`；该重命名副本用于避免路径冲突，不计入上游原始16个 upstream-only 文件数量。
- fork 原 `clause_176.md` 实为本地整理的第186条，内容不同且不引用该板书；现通过独立阅读条目解决，不覆盖本地原文，也不把两种讲解混成一条。

### 18.2 实施范围

- 上游来源提交：金匮 `688d6b30fddc31e0683570bb9029ed38f9666755`、`a0380f2afd7531e084c61a6db2e758499aab8560`；伤寒 `ffff7ba46d8906473ac2084736e68dc1c6fd0efb`、`741afaa685c4307afb78dd116eefcab067a1d711`、`1ac793216168031ca0bd204783d64c4535299fa6`、`f9f0d05991e5a0c15934afce6710d33365163d2e`。
- `classic_lecture_data.dart`：初次增量在现有伤寒380项之后分配 seq 380—394；PR #202 再为独立“上游宋本176”阅读项分配 seq 395（伤寒阅读清单共396项）。金匮在现有453项后分配 seq 453—454。原有本地 seq 和 asset 不改。
- 阅读入口分别标识上游追加条文、附录和“上游176”，不把上游宋本第176条与 fork 本地第186条混为一条。
- 搜索：保留 fork 的 `classic_index.json.gz`；增量索引按白名单接纳15篇新增伤寒 Markdown、独立 `clause_176_upstream.md` 及2篇金匮 Markdown；上游索引原始路径只映射到独立本地路径，不覆盖同名条文。
- 定向验收：阅读资产逐条加载；新增金匮/伤寒关键词可搜索；已有文件路径与内容保持不变。

### 18.3 合并与 CI 结果

- PR [#198](https://github.com/just2512/nihaixia-app/pull/198)：MERGED；merge commit `d10e52fba8d829532dd5fbbe627073fdce1562f6`。
- PR [#202](https://github.com/just2512/nihaixia-app/pull/202)：MERGED；merge commit `8d0b3e1c77167dcbd6e94588fb9ae56e1162d759`，补齐上游伤寒第16项板书资料。
- PR #198 Actions run [43799309770](https://github.com/just2512/nihaixia-app/actions/runs/43799309770)：Flutter regression 与 Android arm64 Debug APK/ABI、Manifest、Native unit tests 均 SUCCESS。
- PR #202 Actions run [43813263514](https://github.com/just2512/nihaixia-app/actions/runs/43813263514)：Flutter regression 33/33 steps 与 Android arm64 19/19 steps 均 SUCCESS。
- 初次高频搜索断言曾受搜索展示前40条限制；已改用新增条文特征短语 `胃中寒冷故也` 精确断言 `clause_380.md`。未改搜索上限、排序或降低原断言。
- PR #202 新增 `test/shanghan_upstream_board_test.dart`：实际渲染 Markdown 并断言板书为 `AssetImage(assets/shanghan/176_board.jpg)`；原始 `clause_176.md` 未被修改。
- Find N2 真机阅读布局、内外屏/半折叠排版仍为设备侧 UNKNOWN；云端 CI 不替代设备验收。



## 19. 2026-11-16 本草讲稿阅读与双向关联切片（最新 master 独立集成分支）

### 19.1 上游已有实现与 fork 差异

- 唯一来源：`jangviktor-web/nihaixia-app:main @ 4c66bd3af3c45523033ebcb68e1afba45f429351`。
- 来源提交：`b120bc04cd6894ac329c94d05401d2c5cb2fd085`。
- 上游 `assets/bencao_lecture/` 共 336 个文件：335 篇 Markdown 正文及 `herb_index.json`；上游已提供阅读清单、反向关联索引和阅读页面。
- fork 原有 `assets/data/herbs.json` 为 465 味药材，保留原文件及其别名、字段、临床心悟内容，不做覆盖或批量改写。

### 19.2 fork 侧集成范围

- 新增上游 336 个本草讲稿资产、`bencao_lecture_data.dart`、`bencao_lecture_index.dart` 和 `bencao_library_screen.dart`。
- 在本草知识页增加“讲稿”入口，复用现有 `ClassicLibraryScreen`、`MarkdownDocScreen` 和 Fold-aware 路由。
- 在药材详情页增加按需加载的“讲义讲解”回链；点击药材命中篇目后进入原讲稿，并复用现有 Markdown 方剂/药材链接解析，不新增详情页面体系。
- 将 `assets/bencao_lecture/` 注册为 Flutter 资产；经典索引构建脚本增加本草来源。
- 经典搜索服务从已有 supplemental gzip 索引中只接纳 `source=bencao` 且路径位于 `assets/bencao_lecture/*.md` 的条目；以 `source:asset` 去重，主索引或补充索引重复时不产生双份命中。
- AI 学习上下文复用 `ClassicSearchService` 和既有来源反查机制；新增本草检索结果必须保留稳定 `bencao:assets/bencao_lecture/<file>.md` sourceId 与本地回链，不能仅把文本裸传给模型。

### 19.2A 原仓库资料与许可口径

- 原仓库已完成本草讲稿整理与产品化：`assets/bencao_lecture/` 336个文件、335篇讲稿、`herb_index.json`、`bencao_lecture_data.dart`、`bencao_lecture_index.dart`、`bencao_library_screen.dart` 及导入脚本均已存在；本次工作是复用上游实现并适配 fork 接口，不是重新考订或重编整套资料。
- 本轮核验的上游 README 声明项目采用 Apache License 2.0，根目录 LICENSE 与 fork 的 LICENSE blob SHA 相同；讲稿文件头标注为“倪海厦《人纪·神农本草经》讲稿（书面整理）”，生成脚本记录其输入源文件名。同步保留了 LICENSE、原始资料标识与上游资产内容。
- 这说明仓库声明的许可口径与资料标识，不等同于对原始讲稿著作权作独立法律鉴定；本工程任务不要求额外纸本版本、卷页坐标或书面授权证明作为代码同步前置条件。此前把整批资料置于“来源/权利链核验完成前 HOLD”是执行台账自行加设的过度门槛，不是用户要求或产品规范，已撤销。
- 资料来源信息的用途是学习引用时区分“经典原文”“倪师课堂讲稿/书面整理”和 App 自行生成的索引；不把现代课堂讲解包装成古籍原文，也不将工程工作扩展成考古项目。

### 19.3 药材索引映射

- 上游 `herb_index.json` 有 440 个药名键、2301 条篇目引用；逐项核对 seq 均位于 0..334，未发现非法序号或同一药名下的重复 seq。
- fork 465 味药库中有 439 个索引键可精确匹配。
- 唯一未匹配键：`石菖蒲（九节菖蒲）`。fork 当前药库没有石菖蒲/九节菖蒲条目，不为提高覆盖率而新增药材或将其错误映射到其他药材；该条目保持未关联，待真实数据依据出现后再处理。
- 未覆盖本地 465 味药材的任何记录，也不以讲稿别名反向改写药库正名。

### 19.4 定向验收

- `test/bencao_lecture_index_test.dart`：335 条阅读清单、真实药名命中、seq 范围、资产路径与正文可加载、未知药名返回空列表。
- `test/classic_lecture_assets_test.dart`：逐项加载335篇本草讲稿资产。
- `test/classic_search_test.dart`：用“丹砂”验证本草讲稿进入全文搜索。
- `test/assistant_knowledge_context_test.dart`：验证本草查询返回 lecture 类型、稳定 sourceId 和有效本地回链。
- `test/classic_search_backlink_test.dart`：验证本草 sourceId 可反查到同一索引条目。
- PR [#201](https://github.com/just2512/nihaixia-app/pull/201) 新增 `test/bencao_lecture_navigation_test.dart`：Widget 级点击本草阅读入口及药材详情“讲义讲解”命中项，断言实际打开的 Markdown title/asset 与索引一致；run [43810936336](https://github.com/just2512/nihaixia-app/actions/runs/43810936336) SUCCESS。
- 首轮 AI 检索黄金快照在本草补充索引加入后，仅三个经典查询总命中数变化：桂枝汤 200→208、桂枝 300→331、伤寒论 125→141；前40条命中顺序、sourceIds、sourceCounts、本地回链状态、context textLength 和 context sourceIds 均与旧基线一致。新数值按 CI 实际输出回填，不更改排序、capturedCount 或断言门槛。
- PR/CI 和实际运行状态以本草集成 PR 最新 head 的 Actions 为准；Find N2 设备侧阅读跳转和折叠屏布局仍需实机验证，不能用 CI 替代。

### 19.5 最新主线重放与保护项

- 集成分支：`sync/upstream-bencao-integrated-20261116`；父提交为最新 `master @ d10e52fba8d829532dd5fbbe627073fdce1562f6`；与 master 比较 `ahead 1 / behind 0`。
- 本切片包含 336 个上游资产文件及 14 个本草相关源代码/测试/台账文件；336 个资产 blob SHA 与 upstream/main 文件清单逐项一致。
- 重放时明确排除旧分支的 `lib/data/classic_lecture_data.dart`、`lib/screens/shanghan_jingui_screen.dart` 和 `test/fixtures/ai_retrieval_golden_metadata.json`，保留刚合入 master 的经典阅读清单、动态序号路由、搜索修复和经典黄金快照。
- `ClassicSearchService` 同时保留经典17路径白名单和本草335篇白名单，按 `source:asset` 去重；无同名覆盖、重复检索命中或第二套检索器。
- fork 本地 `herbs.json` 465 条、别名和临床心悟内容保持不变；不修改诊断规则、医案正文、数据库 schema、AI Orchestrator/ToolRouter、版本号、签名或手动更新机制。
- PR [#199](https://github.com/just2512/nihaixia-app/pull/199) 已合并：head `a7a23d9bdb877236e61fe76d80bf7b6556bf7bb6`，merge commit `fd330edbde5e524bf422485f98f36de17589784b`。
- Actions run [43800855316](https://github.com/just2512/nihaixia-app/actions/runs/43800855316)：Flutter regression `SUCCESS`（静态分析、AI/Native 定向门禁、AI retrieval golden snapshot、全量 Dart regression 均通过）；Android arm64 Debug APK、ABI/SHA-256、Manifest、原生单测及 XML 报告检查 `SUCCESS`。
- CI artifacts：Android ABI/APK evidence `14196403850`；Android unit-test reports `14196796702`；AI retrieval golden snapshot `14196571192`。
- 黄金快照仅三个总命中数按新讲稿索引的实测结果更新：桂枝汤 208、桂枝 331、伤寒论 141；前40条命中顺序、sourceIds、sourceCounts、本地回链状态、上下文 sourceIds/textLength 均保持。
- 本地 Find N2 的讲稿打开、药材回链与折叠屏布局仍为设备侧 `UNKNOWN`。

## 20. 2026-11-16 第二批共享业务逻辑复核结论（覆盖历史初步状态）

### 20.1 辨证规则

- fork `DiagnosticEngine` 已包含 `answerZhenJia`、`healthyBaselineOk`、`getSimilarityRanking` 等上游接口。对比方法声明，fork 有54个方法、upstream/main 有48个；未发现 upstream-only 方法，fork 另有脏腑证据、脉舌评估和合病必答追问等6个方法。此为接口面盘点，不宣称所有分支语义已逐行等价；没有发现需从上游补入的缺失入口。
- fork 与 upstream/main 的 `lib/engine/formula_matcher.dart` blob SHA 同为 `05d2c983e25dc82640efe4710147383bf1ef7cb5`，`lib/engine/formula_rules.dart` blob SHA 同为 `a97fde39651d2318ab173f47412f0bfb6a1675e2`，两文件内容完全一致；fork 已包含口语语料 `oral/indicators`、否定命中过滤、加权召回和基线非劣化排序。历史表中该项 `PARTIAL / REVIEW_REQUIRED` 当前状态为 `ALREADY_PRESENT / NO_PORT`。
- 上游 `DiagnosticRules.zhenJiaClueKeys` 与 fork `ChatScreen._zhenJiaClueKeys` 的9组 label/key 映射完全一致；差异只是常量归属位置。抽取到规则类属于可选整理，不改变业务输出；没有证据证明能修复当前缺陷，本轮不移植。
- 合病/兼病、canonical key 和分支遮蔽的后续核验只针对有明确失败场景的规则，不做整文件同步或无目标规则重构。

### 20.2 医案数据库与来源

- fork `assets/medical_cases/cases_table.md` 仍为1256条原始记录；`source_ledger.json` 有1256条对应记录，内部 seq 保持原主键。
- 来源账本状态中 10 条 `VERIFIED`、1246 条 `MISSING`；此处 `MISSING` 表示相应外部书目/原文定位证据尚未完成，不表示医案记录缺失。不能据此删例或改写内容。
- PR #195 已只吸收唯一映射的方名异写索引，未改医案正文、序号或来源账本。
- 上游医案批量简体化、删除记录、改写处方和序号的变更拒绝整批同步；如发现具体文本错误，按单条证据处理。

### 20.3 SQLite 与会话数据

- fork `DatabaseHelper` 当前 schema version 7，已含统一助手会话、消息、结构化问诊任务及数据清理生命周期。
- upstream/main 旧数据库为 version 6，使用旧 `llm_sessions/llm_turns`；标记 `REJECT_OLD_SCHEMA`，不回退版本、不覆盖 migration、不引入第二套会话表。

### 20.4 检索与共享页面

- fork `AssistantKnowledgeContextBuilder` 已分别检索医案、穴位和经典资料，并为结果生成稳定 sourceId / 本地详情回链。上游增加穴位规范化字段目前没有检索黄金集收益证据，保持 `HOLD / RETRIEVAL_GOLDEN_REQUIRED`。
- upstream/main 的 `main.dart` 以 `Future.wait` 并行加载八个仓库；fork 目前串行加载。尚无 Find N2 上的启动耗时对照证据，标记 `HOLD / NO_BENCHMARK`，不为代码形式一致而改变启动顺序。
- 上游宽屏侧栏、Home/Chat 页面和旧 AI 聊天页不能直接覆盖 fork 的 Find N2 折叠屏路由及统一助手状态；没有可复现交互缺口时不移植。
- 第二批本轮不修改生产诊断规则、医案正文、数据库 schema、AI Orchestrator/ToolRouter、共享页面或手动更新机制；仅将已存在能力标记为 `ALREADY_PRESENT`，对没有性能/行为证据的改动保持 HOLD/REJECT。

### 20.5 与 AI 产品边界的关系

本轮共享逻辑审计继续遵守：
1. AI 负责意图理解、缺参澄清、工具选择和结果解释；App 原有确定性代码执行问诊辨证、排盘、剂量和本地数据查询。
2. 只有真实执行且经过参数/结果/sourceId 校验的数据进入 AI 事实上下文。
3. 医学诊断结论必须对应 App 既有规则执行及本地知识库可追溯依据；AI 解释、比较、归纳和跨轮追问，不得将模型推断伪装为诊断或原文。

第二批除确实证明的缺口外不再扩展实现；后续仅保留 Find N2 本地 E4B/折叠屏实际验收及明确复现的软件问题。


## 21. 2026-11-16 第一批与第二批最终收口

### 21.1 第一批：经典与本草资料

- 金匮：追加2篇 Markdown。
- 伤寒：同步上游16个 upstream-only 文件（15篇 Markdown + 1张板书图）；因 `clause_176.md` 路径与 fork 本地条文冲突，另建 `clause_176_upstream.md` 独立阅读项，不覆盖本地文件。
- 本草：336个资产文件（335篇 Markdown + 索引）；阅读页、药材详情反向关联、全文搜索、AI sourceId/backlink 和 Widget 点击跳转均完成。
- fork 的465味药材库未替换；索引440个键/2301条关联已完成完整性测试，439个键精确匹配，唯一未匹配“石菖蒲（九节菖蒲）”保持未关联。
- PR #198、#199、#201、#202 均已合并；各 PR 对应 Flutter regression 与要求的 Android arm64 门禁通过。PR #200 已收口同步台账。
- 第一批工程集成完成。唯一未在云端完成的是 Find N2 真机内外屏、半折叠阅读和触控跳转验收。

### 21.2 第二批：共享业务逻辑

- 辨证规则：FormulaMatcher/FormulaRules 与 upstream/main 完全同 SHA；DiagnosticEngine 方法面没有 upstream-only 入口；真假寒热线索9组键值映射一致。没有实际缺口，标记 `ALREADY_PRESENT / NO_PORT`，不重写规则。
- 医案：本地1256条记录、原始序号及1256条 source ledger 保持；只保留此前已合并的唯一方名异写检索索引，不做整库覆盖。
- 数据库：fork schema v7 保留；拒绝上游旧 v6 schema 覆盖。
- 共享页面：未发现足以抵消回归风险的实际收益，不搬运旧 AI 聊天页、宽屏导航或启动加载写法；Find N2、自有助手会话和手动更新机制保持。
- 第二批审计完成，无需额外生产代码 PR。只有复现出具体行为缺陷时再开窄范围修复。

### 21.3 AI / App 边界（继续作为产品硬约束）

1. AI 是交互与理解中枢：理解自然语言、识别意图、抽取参数、发现缺项、追问澄清、选择 App 已有能力，并在同一助手对话中承接用户、执行结果和解释。
2. 问诊辨病辨证、排盘、历法、剂量换算等确定性业务仍由 App 原有控制器、规则和计算代码执行。AI 不伪造计算结果、不覆盖规则、不代算。
3. 只有成功执行、参数与结果已校验、来源标识可追溯的结果才进入 AI 事实性上下文。失败、取消、无结果或 UNKNOWN 不得被包装为成功。
4. 诊断教学结果必须来自 App 既有规则执行，并关联本地知识库依据；AI 负责解释、比较、归纳、引用和跨轮追问，不凭自身推断生成诊断，也不把课堂讲稿伪装成经典原文。
5. 问诊助手、工具助手、学习助手、玄学大师都可解读真实业务结果；玄学工具按本地排盘/历法算法和资料来源解释，不伪造排盘，不包装医学诊断。

### 21.4 当前剩余事项

- 云端第一批验收已收口；主线 `master @ 8d0b3e1c77167dcbd6e94588fb9ae56e1162d759` 的 PR #202 合并后 Flutter regression / Quality Gate 以当前 Actions 为准。
- Find N2 真机：讲稿打开、药材详情反向跳转、板书图片显示、内屏/外屏/半折叠布局、助手对话中真实工具执行后的跨轮解释及 Native E4B 多轮/恢复。以上属于设备侧验证，云端不可代替。
- 除上述设备侧验收或出现可复现的软件缺陷外，本轮同步计划不再追加新功能、整库复核或泛化测试。



## 22. 2026-12-26 upstream 旧 master 34 commits 审计与「消渴穴」切片

### 22.1 基线

| 项目 | 值 |
|---|---|
| 本仓库基线 | `origin/master` = `67706317ab8a3eb0125e78dde45526751bc93027` |
| 本轮审计对象 | `jangviktor-web/nihaixia-app:master` = `7d9cb8989e7ca3ef073ac4dfaebdf6ab3a8096e5` |
| 共同祖先 | `c0f14e77a7fb721fc332576d21fef5f100392d0b` |
| 分叉 | 本仓库领先 2717 / 落后 34（GitHub Compare API 复核） |
| 上游默认分支 | `main` = `64e00c8828d2a508a456cb91b6e0439ba29c18a0`（2026-12-11）；相对旧 master 领先 709 / 落后 4 |

- §1 约定唯一上游源为 upstream `main`。旧 `master` 停在 2026-11-07，已非活动分支；其最后 4 个提交（`5e3974d3`、`81c2c495`、`cb45fc9a`、`7d9cb898`）涉及的 `lib/screens/symptom_check_screen.dart`、`assets/data/formula_index.json`、`tool/build_formula_index.py`、`lib/data/formula_mention_index.dart` 在 upstream `main` 中均已存在。
- 本轮只审计与分类，不 merge、不整体 cherry-pick。
- 方法：GitHub API 读取 34 个提交与逐提交文件清单（1,411 个文件路径），与本地 `origin/master` blob、既有实现及 2026-11-06 同步审计、2026-11-16 同步台账对照分类。

### 22.2 逐提交分类

分类：`APPLY` / `ALREADY_PRESENT` / `CONFLICT_REDESIGN` / `REJECT` / `UNKNOWN`。

| # | upstream commit | 内容 | 分类 | 依据 |
|---|---|---|---|---|
| 1 | `7b3d9b45` | 药名归一表修正 | ALREADY_PRESENT | 2026-11-06 已选择性吸收（`0edd7f1b`、`74a58b3b`）；本地 `herb_repository.dart` 含 菥蓂子→析蓂子、庵闾子→奄闾子、山羊角→羖羊角 等 |
| 2 | `b120bc04` | 本草讲稿 335 篇 + 双向联动 | ALREADY_PRESENT | 2026-11-16 已集成（PR #199/#201）；本地 `assets/bencao_lecture/` 336 文件 |
| 3 | `12ad0ab4` | README 截图更新 | REJECT | fork 保留自有 README、截图与版本线（2026-11-06 审计 SKIP） |
| 4 | `d1792b24` | gitee-sync 工作流 + 上传脚本 | REJECT | 与 fork 更新隔离矛盾；本地 `.github/workflows/gitee-sync.yml` 不存在 |
| 5 | `63e4f0e2` | 金匮讲稿 30 篇 + 版本 bump | REJECT | 上游随后由 #7 撤回；本地无 `assets/jingui_lecture/` |
| 6 | `ef17b6d7` | 方剂「见于经典」预索引 | ALREADY_PRESENT | fork 自有运行时实现 `lib/services/formula_classic_mentions.dart`；不引入上游 `formula_index.json` 第二套索引 |
| 7 | `066f0baa` | revert 金匮讲稿 | ALREADY_PRESENT | 上游撤回提交；fork 未吸收 #5，无影响 |
| 8 | `1ac79321` | 条文 381 编号撞号修正 | REJECT | fork 采用 1955-chongqing-398 条号体系；本地 `assets/shanghan/clause_380.md` 为「三八〇 哕」条文，与上游不同 |
| 9 | `688d6b30` | 条文讲解覆盖/问答卡/医案简体化/药材索引 | CONFLICT_REDESIGN | 整批语料改写与 fork 自有底本冲突；仅按 11-16 白名单吸收金匮 2 篇与伤寒 15 篇 |
| 10 | `9be168f7` | 繁体输入可搜 + 异体字规范化 | CONFLICT_REDESIGN | fork 已有 `lib/data/chinese_convert.dart` 简繁归一；不覆盖自有检索实现 |
| 11 | `fe6dcf2f` | 繁体显示开关（OpenCC） | REJECT | 新依赖与包体；版本线不继承 |
| 12 | `e2f86fd9` | 繁体显示共享服务 | REJECT | 依赖 #11，fork 未采用 |
| 13 | `ed07329e` | 繁体切换按钮 | REJECT | 依赖 #11 |
| 14 | `65e80314` | release v1.11.30+8043 | REJECT | 版本号由本仓库单独管理（当前 `2.0.0+8053`） |
| 15 | `00ff0d03` | README 回填包体积 | REJECT | 同上 |
| 16 | `a0380f2a` | 839 条文卡补原文引用块 | CONFLICT_REDESIGN | fork 条文资产独立校订，不批量覆盖（11-06 HOLD） |
| 17 | `5a2f79a2` | 条文原文补齐清单 | REJECT | 上游审计材料，不引入 |
| 18 | `f9f0d059` | 全库标点统一 | REJECT | 格式批量改写，可能覆盖 fork 校订 |
| 19 | `6e6374e8` | 条文格式审计报告+工具 | REJECT | 上游审计材料，不引入 |
| 20 | `7db994f4` | 统一解读标记 | CONFLICT_REDESIGN | fork 自有解读标签；11-06 HOLD |
| 21 | `415279c7` | 条号标注检查清单 | REJECT | 上游审计材料 |
| 22 | `516378ee` | 宋本 398 条对照库 | REJECT | 与 fork `docs/classic-rule-source-manifest.json` 的 1955-chongqing-398 口径不兼容，不得作权威 |
| 23 | `050635c6` | 宋本标注方案预览+工具 | REJECT | 依赖 #22 |
| 24 | `3faa6328` | changelog | REJECT | 不继承上游版本记录 |
| 25 | `bc57dce0` | 抵当丸「见于经典」补关联 | REJECT | 属上游 `formula_index.json` 管线，本仓库未采用；fork 走运行时匹配 |
| 26 | `91c07d0f` | 26 处原文改引用块 | CONFLICT_REDESIGN | fork 自有条文资产，不批量覆盖 |
| 27 | `ffff7ba4` | 伤寒论条文卡全面校订 + 补录 11 条 | CONFLICT_REDESIGN | 仅 11-16 白名单采纳 15 篇 upstream-only 文件（`clause_380`–`clause_390` + 附录）；其余不覆盖 |
| 28 | `741afaa6` | 伤寒论切换宋本统一版 release | REJECT | 会改变 fork 条文 ID、文件结构与规则映射 |
| 29 | `e29610fd` | 繁中/英文 README | REJECT | fork README 自有 |
| 30 | `266674c0` | 隐私政策、三语 README、商店资料 | REJECT | fork 文档自有；本地无 `PRIVACY.md` |
| 31 | `5e3974d3` | 方剂「见于经典」书名号拆词修复 | REJECT | 属上游 `formula_index.json` / `tool/build_formula_index.py` 管线，本地无这两个文件 |
| 32 | `81c2c495` | LOCAL_ARM64_ONLY 本地单包开关 | ALREADY_PRESENT | fork 已有 `ciArm64Only` Gradle 开关（`build-apk.sh:70` 用 `-PciArm64Only=true`，CI 用 `--target-platform android-arm64`） |
| 33 | `cb45fc9a` | 穴位「消渴穴」与病名「消渴」撞词 | **APPLY** | 本地 `kShortNameLinkForm` 缺 `'消渴': '消渴穴'`，病名「消渴」会被误链；本轮已在隔离分支移植 |
| 34 | `7d9cb898` | 症状自查（十问一页勾选） | CONFLICT_REDESIGN | fork 无该页面；ChatScreen/问诊 UI 已分化，是否新增需产品决策；`zhenJiaClueKeys` 归位属可选整理（§20.1），不移植 |

分类计数：APPLY 1（#33）；ALREADY_PRESENT 5（#1 #2 #6 #7 #32）；CONFLICT_REDESIGN 7（#9 #10 #16 #20 #26 #27 #34）；REJECT 21。

### 22.3 本轮实际引入

- `lib/data/acupoint_repository.dart`：`kShortNameLinkForm` 增加 `'消渴': '消渴穴'`（来源 `cb45fc9a`）。
- `test/acupoint_link_eligibility_test.dart`：新增「消渴」病名不误链、`消渴穴` 正当引用仍链接的回归用例。
- 其余 33 项不引入，原因见 22.2。


## 23. 2026-12-28 r14 上游 34 commits 实际同步（Worker D）

### 23.1 范围核验（GitHub API 实时复核）

- 仓库：fork `just2512/nihaixia-app`，基线 `ca523425ade39654569cdc0de503104454812753`（r14 Worker D 分支 `work/r14-d-upstream-sync-20261228`）。
- `compare c0f14e77a7fb721fc332576d21fef5f100392d0b...7d9cb8989e7ca3ef073ac4dfaebdf6ab3a8096e5`：ahead 34 / behind 0；34 个 SHA、日期、标题与归档 TSV（`upstream-34-commits.tsv`）逐行一致，范围未变化。
- `compare 7d9cb898...67706317`（origin/master）：ahead 2717 / behind 34，merge-base `c0f14e77`（与 §22 一致）。
- upstream 默认分支 `main` = `64e00c8828d2a508a456cb91b6e0439ba29c18a0`（2026-12-11）；相对 `7d9cb898` ahead 709 / behind 4。
  - 旧 master 最后 4 个提交在 `main` 上以新 SHA 落地：`d3eefc0a`（消渴穴撞词）、`be4bf6b3`（症状自查，`lib/screens/symptom_check_screen.dart` blob 与 `7d9cb898` 相同 `038c07ae`）、`7f48c36d` 等；`5e3974d3`/`81c2c495` 对应功能亦在 main 存在。
  - `main` 在 2026-11-07 后继续演进且触及本轮目标文件：`acupoint_repository.dart`（`d6912693`/`77d9c563`/`67ac903b`/`0fa22644`）、`symptom_check_screen.dart`（`b9909422`/`cb889805`/`1fdd2778`/`e319c2b0`/`d52293e8`/`a1ce0782`/`d714329b`/`5b6974e5`/`7f83d7dd`/`56cf262e`，2026-11-21~22）、`formula_repository.dart`/`herb_repository.dart`（11-08~09 异写与别名）、`classic_search_service.dart`（11-07 后问倪师 AI/医案检索等）。**记录不扩大范围**：本轮只同步 34 项。

### 23.2 分批移植与 commit

| 批次 | 项 | commit | 实际改动 | 回归 |
|---|---|---|---|---|
| 1 | #33 `cb45fc9a` 消渴穴撞词（APPLY） | `0a327eca` | `lib/data/acupoint_repository.dart` 增加 `'消渴': '消渴穴'`；`test/acupoint_link_eligibility_test.dart` 新增回归并修正旧标题；补 §22 | `flutter test --no-pub test/acupoint_link_eligibility_test.dart` 6/6 通过 |
| 2 | #10 `9be168f7` 繁体输入可搜（CONFLICT_REDESIGN） | `19641f31` | `lib/data/chinese_convert.dart` +116 字（380→496）；`lib/data/formula_repository.dart`、`lib/data/herb_repository.dart`、`lib/services/classic_search_service.dart` 查询词过 `toSimplified`；新增 `test/traditional_search_test.dart` | `traditional_search_test` + `classic_search_test` + `herb_alias_search_test` + `search_tab_classic_test` 21/21 通过 |
| 3 | #34 `7d9cb898` 症状自查（CONFLICT_REDESIGN） | `905112b6` | 新增 `lib/screens/symptom_check_screen.dart`（寒热总纲 + 寒热真假线索 + 十问一页勾选）；`DiagnosticRules.zhenJiaClueKeys` 归位、旧聊天页改引用；fork 适配：旧版辨证聊天页已退役，入口改为 `ToolsScreen` 中医区卡片；新增 `test/symptom_check_screen_test.dart` | 13 个测试文件合并回归 60/60 通过（含 `symptom_check_screen_test`、`chat_screen_retirement_audit_test`、`app_capability_registry_test`、`tools_screen_editorial_layout_test` 等） |

- 未整体 cherry-pick 34 个 commits；#10 仅移植代码/测试与本轮需要的查询归一，不搬上游 166 个语料文件的批量异体字替换；#34 未新增 AI 工具路由（仅工具页入口）。

### 23.3 34 项逐项最终状态

状态口径：已同步 / 已存在 / BLOCKED / REJECT。总数 34。

| # | upstream | 内容 | 最终状态 | 说明 |
|---|---|---|---|---|
| 1 | `7b3d9b45` | 药名归一表修正 | 已存在 | `lib/data/herb_repository.dart:126-129` 含 菥蓂子→析蓂子、庵闾子→奄闾子、山羊角→羖羊角 |
| 2 | `b120bc04` | 本草讲稿 335 篇 + 双向联动 | 已存在 | `assets/bencao_lecture/` 336 文件；`lib/data/bencao_lecture_data.dart`、`lib/data/bencao_lecture_index.dart`、`lib/screens/herb_detail_screen.dart:17,44,558-630` 讲义入口 |
| 3 | `12ad0ab4` | README 截图更新 | REJECT | fork README 自有（同 §22） |
| 4 | `d1792b24` | gitee-sync 工作流/上传脚本 | REJECT | 同 §22 |
| 5 | `63e4f0e2` | 金匮讲稿 30 篇 + bump | REJECT | 同 §22 |
| 6 | `ef17b6d7` | 方剂「见于经典」预索引 | 已存在 | fork 运行时实现 `lib/services/formula_classic_mentions.dart`（`clauseIntroducesFormula`），不引入第二套索引 |
| 7 | `066f0baa` | revert 金匮讲稿 | 已存在 | 未吸收 #5，本地无 `assets/jingui_lecture/` |
| 8 | `1ac79321` | 条文 381 编号撞号 | REJECT | 同 §22 |
| 9 | `688d6b30` | 条文卡讲解 100% + 问答卡合并 + 医案简体化 + 药材索引优化 | BLOCKED | 300 文件 +11694/-18665，含 `herbs.json`、`bencao_lecture/herb_index.json`、金匮条文卡与医案整库改写；fork 药材库 466 味/自有讲稿与 1955-chongqing-398 体系独立演进，整批覆盖会砸掉自有校订，无法安全拆成小补丁，需产品或数据专项决策 |
| 10 | `9be168f7` | 繁体输入可搜 + 全库异体字规范化 | 已同步（代码/测试） | 见批次 2；上游 166 个语料文件的批量异体字替换未搬（fork 语料自有且索引为简体） |
| 11 | `fe6dcf2f` | 繁体显示开关（OpenCC） | REJECT | 同 §22 |
| 12 | `e2f86fd9` | 繁体显示共享服务 | REJECT | 依赖 #11 |
| 13 | `ed07329e` | 繁体切换按钮 | REJECT | 依赖 #11 |
| 14 | `65e80314` | release v1.11.30+8043 | REJECT | 同 §22 |
| 15 | `00ff0d03` | README 包体积 | REJECT | 同 §22 |
| 16 | `a0380f2a` | 839 张条文卡补原文引用块 | BLOCKED | 300 文件 +1495/-34；fork 条文资产（455 金匮 + 396 伤寒 + `classic_lecture_data.dart` 自有编号/结构，如 `assets/jingui/clause_017.md` 仅标题行）与上游宋本卡片不逐一对应，批量覆盖会破坏 fork 校订与搜索索引，需逐卡人工比对专项 |
| 17 | `5a2f79a2` | 条文原文补齐清单 | REJECT | 同 §22 |
| 18 | `f9f0d059` | 全库标点统一 | REJECT | 同 §22 |
| 19 | `6e6374e8` | 条文格式审计报告+工具 | REJECT | 同 §22 |
| 20 | `7db994f4` | 统一解读标记 16 张 | 已存在（等价） | fork `assets/` 中旧标记「倪师讲解（人纪讲稿节选）」0 处；解读标记已是「倪海厦解读」（228 处），无待改对象 |
| 21 | `415279c7` | 条号标注检查清单 | REJECT | 同 §22 |
| 22 | `516378ee` | 宋本 398 条对照库 | REJECT | 同 §22 |
| 23 | `050635c6` | 宋本标注方案预览 | REJECT | 依赖 #22 |
| 24 | `3faa6328` | changelog | REJECT | 同 §22 |
| 25 | `bc57dce0` | 抵当丸补关联 | REJECT | 同 §22 |
| 26 | `91c07d0f` | 26 处原文改引用块 | BLOCKED | 上游 20 文件补丁基于其宋本条文编号（如 `shanghan/clause_092.md`）；fork 同编号文件是 1955-chongqing 体系的不同条文（如 `clause_092.md` 首行「条文87：栀子厚朴枳实汤」），hunk 上下文不匹配，无法安全套用，需按 fork 编号重新定位 |
| 27 | `ffff7ba4` | 伤寒论条文卡全面校订 + 补录 11 条 | BLOCKED | 240 文件 +3819/-605；11-16 已吸收 15 篇 upstream-only 文件（`clause_380`–`clause_390` + `clause_176_upstream.md`，见 `lib/data/classic_lecture_data.dart:412-430`），其余整库覆盖与 fork 底本/规则映射冲突 |
| 28 | `741afaa6` | 伤寒论切换宋本 release | REJECT | 同 §22 |
| 29 | `e29610fd` | 繁中/英文 README | REJECT | 同 §22 |
| 30 | `266674c0` | 隐私政策、三语 README、商店资料 | REJECT | 同 §22 |
| 31 | `5e3974d3` | 方剂「见于经典」书名号拆词 | REJECT | 同 §22 |
| 32 | `81c2c495` | LOCAL_ARM64_ONLY | 已存在 | `build-apk.sh:70`、`android/app/build.gradle.kts:13,215,257-258`、CI workflows 已有 `ciArm64Only` |
| 33 | `cb45fc9a` | 消渴穴撞词 | 已同步 | 见批次 1 |
| 34 | `7d9cb898` | 症状自查（十问一页勾选） | 已同步（fork 适配入口） | 见批次 3；旧聊天页已退役，入口为工具页卡片 |

**最终计数（34 项）**：已同步 3（#10 #33 #34）；已存在 6（#1 #2 #6 #7 #20 #32）；BLOCKED 4（#9 #16 #26 #27）；REJECT 21。

### 23.4 未决与集成注意

- 许可清单：本分支未改 `.reuse/dep5` 与 `docs/fork-license-file-inventory.json`（按 r14 任务分工由集成 Worker 登记）。需登记：
  - 新增：`lib/screens/symptom_check_screen.dart`、`test/traditional_search_test.dart`、`test/symptom_check_screen_test.dart`。
  - 修改：`lib/data/acupoint_repository.dart`、`test/acupoint_link_eligibility_test.dart`、`lib/data/chinese_convert.dart`、`lib/data/formula_repository.dart`、`lib/data/herb_repository.dart`、`lib/services/classic_search_service.dart`、`lib/engine/diagnostic_rules.dart`、`lib/screens/chat_screen.dart`、`lib/screens/tools_screen.dart`、`docs/upstream-sync-ledger.md`。
- #34 未接入 `AssistantToolRouter` 统一助手工具路由，仅 `ToolsScreen` 中医区入口；如需 AI 对话内路由，需另行评估工具注册表与结果契约。
- #9/#16/#26/#27 均为语料/数据批处理，未静默丢弃；BLOCKED 原因见 23.3，后续若要做需按 fork 条文编号与自有底本单独立项、逐卡核对并重建索引。
- 本轮未使用真机；UI 回归以 widget 测试覆盖（工具页入口、自查页完整流程）。


## 24. 2026-12-29 r15 上游 34 commits 实际同步（Worker D）

### 24.1 范围核验（GitHub API + 完整补丁复核）

- upstream `master` 仍为 `7d9cb8989e7ca3ef073ac4dfaebdf6ab3a8096e5`（2026-11-07）；`compare c0f14e77...7d9cb898` = ahead 34 / behind 0，34 项 SHA/日期/标题与归档 TSV 一致，范围未变化。
- fork 基线 `0d72246a66c42be48dc3047fc97ec6b961408245`（PR #922 head）。
- **补丁文件数修正**：GitHub `commits/<sha>` API 的 `.files[]` 最多返回 300 项，r14 的 `#9 300 文件`、`#16 300 文件` 为截断值。本轮以 `commit/<sha>.patch` 完整复核：
  - `#16 a0380f2a`：521 个文件（362 金匮 + 157 伤寒条文卡 + `classic_index.json.gz` + `sh_changed.tmp`）；金匮 360 张为纯「标题副本 → `> ` 引用块」，另 2 张（`clause_052`/`clause_267`）带额外删改；伤寒 157 张全部是按条文号查原文补引/替换，非标题副本。
  - `#9 688d6b30`：360 个文件（246 伤寒 + 89 金匮 + 4 数据 JSON + `herb_index.json` + `medical_cases/cases_table.md` + 5 代码/3 测试/6 工具/2 文档）。
  - `#26 91c07d0f`：19 个文件（17 伤寒卡 + 索引/版本 + 2 审计工具/文档）。
  - `#27 ffff7ba4`：240 个文件。
- **fork 底本核验**：fork `assets/jingui`（453 个同名文件）与 `assets/shanghan`（381 个同名文件中 380 个；仅 `clause_380.md` 本地校订）在 CRLF 归一后与 upstream `#9` 父提交 `1ac79321` **逐字节一致**；fork 另有 2 张金匮（`clause_453/454`）与 15 张伤寒（#27 白名单 + 附录）upstream-only 资产。故 #9/#16/#26/#27 均为 fork 底本的下游改写，不能整文件覆盖。

### 24.2 本轮移植切片与数据完整性

| 批次 | 来源项 | commit | 实际改动 | 数据完整性核验 |
|---|---|---|---|---|
| 1 | #16 `a0380f2a` 金匮「原文式标题卡」引用块 | `4f298769` | 322 张 `assets/jingui/clause_*.md` 在标题下插入 `> 标题原文`；同步更新主索引 `assets/guji/classic_index.json.gz` 中这 322 条的正文 `x`；新增 `test/jingui_verse_quote_slice_test.dart`，并按新引用块更新 `test/markdown_doc_contextual_selection_test.dart`（`clause_450` 引用块 2→3，讲解段落锚点 `passage:0/1`→`passage:1/2`） | 主键=asset 路径：322/455 张（上游 #16 金匮 362 张中，360 张纯插入；跳过 31 张 fork 问曰单标题卡、2 张上游带额外删改、2 张同标题多卡（`clause_365/453` 诃黎勒散）、98 张 fork 拆分/自有卡）；原文=标题原文（与上游 heading 完全一致）；每张 diff 均为 +2/-0；索引 1399 条 key/顺序/v 不变，仅 322 条 jingui `x` 变更且均满足 `new_x == heading + "\n" + old_x`（脚本校验 0 例外）；未纳入 72 条历史 `assets/zhenjiu/` 旧路径（与本次无关，保持原样） |
| 2 | #9 `688d6b30` 药材别名「药材索引优化」切片 | `24b8f93b` | `lib/data/herb_repository.dart` 的 `_canonicalOf` 新增 29 条医案简写/异体/错字映射；`test/herb_alias_search_test.dart` 新增切片断言 | 主键=别名 29/34 条：上游 34 个新键中，4 条 `石菖蒲/菖蒲/昌蒲/九节菖蒲 → 石菖蒲（九节菖蒲）` 因 fork 465 味药库无「石菖蒲」条目（仅有另一味「水菖蒲」）跳过；`天南星 → 虎掌` fork 已存在；其余 29 条目标药名逐一核对均存在于 `assets/data/herbs.json`，无键冲突；来源=upstream `688d6b30`，仅取别名表，不引入上游 herbs.json 批量重写 |

- 未引入：`#9` 的 `cases_table.md` 医案简体化（会删除序号 1 占位行并把「未公開→未公开」门禁生效后的可用数改为 1089，与 fork 现有 1256 例解析/展示契约、`medical_case_data_integrity_test`、`medical_case_filter_bar_test`、`app_capability_registry_test` 冲突，需产品决策）、方剂合并、`herbs.json` 整库改写、问答卡合并；`#16` 的伤寒 157 张补引（基于上游宋本/后续编号，fork 1955 编号）与 fork 自有权重卡；`#26`（`clause_092` 等上游宋本编号与 fork 同号不同条，hunk 无法对应）；`#27` 条文整库校订/补录（11-16 已吸收 15 篇白名单，其余底本冲突）。
- 回归测试（WSL `/home/actions/r15-d`，`flutter test --no-pub`）：
  - 批次 1：`jingui_verse_quote_slice_test` + `classic_lecture_assets_test` + `classic_search_test` + `classic_search_backlink_test` + `traditional_search_test` = 32 passed；`markdown_doc_contextual_selection_test` + `shanghan_jingui_paragraph_context_test` + `classic_library_contextual_ask_entry_test` + `classic_paragraph_contextual_entry_test` + `ai_embedding_classic_source_catalog_test` + `search_tab_classic_test` = 28 passed。
  - 批次 2：`herb_alias_search_test` + `herb_backlinks_test` + `qa_herb_backlinks_test` = 19 passed。

### 24.3 34 项最终状态（r15 后）

- 已同步 3：#10 `9be168f7`、#33 `cb45fc9a`、#34 `7d9cb898`（与 §23.3 一致）。
- 已存在 6：#1 `7b3d9b45`、#2 `b120bc04`、#6 `ef17b6d7`、#7 `066f0baa`、#20 `7db994f4`、#32 `81c2c495`。
- BLOCKED 4（主体未整批同步，但 #9/#16 已有安全切片落地）：
  - #9 `688d6b30`：药材别名 29 条已同步（批次 2）；其余（问答卡合并、条文讲解覆盖、医案简体化、方剂/药库整批改写）仍 BLOCKED。
  - #16 `a0380f2a`：金匮原文式标题卡 322 张已同步（批次 1）；伤寒 157 张补引与 fork 自有权重卡仍 BLOCKED。
  - #26 `91c07d0f`：仍 BLOCKED（上游宋本编号与 fork 1955 编号不同，17 个伤寒文件无法安全套用）。
  - #27 `ffff7ba4`：仍 BLOCKED（240 文件整库校订；白名单 15 篇已存在）。
- REJECT 21：#3–#5、#8、#11–#15、#17–#19、#21–#25、#28–#31（同 §22/§23，不重新引入发布包/自动更新/不适用内容）。
- 合计 34 项：已同步 3 + 已存在 6 + BLOCKED 4（内含 #9/#16 切片）+ REJECT 21。

### 24.4 未决与集成注意

- 许可登记：本轮新增 `test/jingui_verse_quote_slice_test.dart`；修改 322 个 `assets/jingui/clause_*.md`、`assets/guji/classic_index.json.gz`、`lib/data/herb_repository.dart`、`test/herb_alias_search_test.dart`、`test/markdown_doc_contextual_selection_test.dart`、`docs/upstream-sync-ledger.md`（`.reuse/dep5` / `docs/fork-license-file-inventory.json` 由集成 Worker 登记）。
- 主索引 `classic_index.json.gz` 仍保留 72 条 `assets/zhenjiu/` 历史路径（当前目录已改名 `assets/zhenjiu_lecture/`，且索引不含 18 张后追加卡与本草，靠运行时 `upstream_increment_index.json.gz` 补齐）；本轮不扩大范围重建全量索引。
- 工作树内 `.github/PULL_REQUEST_TEMPLATE.md` 为进入本轮前已有改动，未纳入本分支提交。
- 未做真机验证；无 adb 操作。待真机验收：打开金匮「藏府经络先后病」任一卡（如 `clause_004`）确认标题下显示原文引用块；全局搜索「余藏准此」应命中 `clause_004`；药材搜索「玉金」「炙草」分别命中郁金、炙甘草且点击进入正确详情页。

## 25. 2026-12-30 r17 上游 34 commits 继续同步（Worker F）

### 25.1 范围与基线

- upstream `master` 仍为 `7d9cb8989e7ca3ef073ac4dfaebdf6ab3a8096e5`（2026-11-07）；`compare c0f14e77...7d9cb898` = ahead 34 / behind 0，范围未变化；只同步该 34 项，不扩大到 `main` 后续 709 提交。
- fork 基线 `c89e9f3b473a5c32c438360388743596af5f4936`；分支 `work/r17-f-upstream-20261230`。
- 本轮从 r15 后剩余状态出发：复核 BLOCKED 4（#9/#16/#26/#27）与 REJECT 21，落地可安全映射的代码/数据切片；未整体 cherry-pick。

### 25.2 本轮切片

| 批次 | 来源项 | commit | 实际改动 | 回归 |
|---|---|---|---|---|
| 1 | #25 `bc57dce0` + #31 `5e3974d3` | `da2af7dd` | `lib/services/formula_classic_mentions.dart`：新增 `kForcedFormulaClauseAssets`（抵当丸 → `assets/shanghan/clause_134.md`，fork 1955 编号；上游宋本 126 映射到本仓嵌入 140 条的 134 卡）与 `clauseIntroducesFormula(..., asset:)`；新增 `normalizeFormulaMentionText` 还原 `[..]`/`「」`/`『』` 拆词；`lib/screens/formula_detail_screen.dart` 传入 asset；`test/formula_intro_test.dart` 新增拆词与强制关联用例 | `formula_intro_test` 7 passed |
| 2 | #16 `a0380f2a` 剩余金匮卡 + #26 `91c07d0f` 夹注原文引用块 | `c48c987b` | #16：`assets/jingui/clause_{052,081,099,177,267,282,365,395}.md` 标题下补 `> 标题原文`（081/099/177/282/395 保留 fork 校订字 喎/痠/噉/蚘；267 删除讲解段重复引文并保留 052 小编批注）；#26：`assets/shanghan/clause_{092,134,143,152,160,169,190,191,219,226,279,281,301,309,344}.md` 把夹在讲解中的 26 处原文改为独立 `>` 引用块（保留 fork 编号/引号，不引入上游 `二0` 残留）；同步 `assets/guji/classic_index.json.gz`；新增 `test/shanghan_embedded_verse_quote_slice_test.dart`，更新 `test/jingui_verse_quote_slice_test.dart` | 两测试文件 14 passed；相关经典检索/上下文 46 passed |
| 3 | #27 `ffff7ba4` 代码切片（列表搜索/繁简修复） | `f94779ac` | `lib/data/chinese_convert.dart` 补 `傷/條` 与 26 个表外字；`lib/services/classic_search_service.dart` 新增不截断 `matchAssets`；`lib/screens/classic_library_screen.dart` 列表搜索接入索引标题+正文（300ms 防抖、代次防乱序、清空重置）；更新 `test/traditional_search_test.dart`、`test/classic_search_test.dart`、`test/knowledge_editorial_layout_test.dart`，新增 `test/classic_library_fulltext_search_test.dart` | 44 passed（含列表全文筛选 widget 测试） |
| 4 | 测试/基线夹具 | `ecdb6e9f`、`acf143f7`、`502d6144` | 修正 formula_intro 导入与 267 去重计数；更新 `test/fixtures/ai_retrieval_golden_metadata.json` 的 `classicIndex.sha256` 为 `5f835ad0…`（检索命中/上下文与 r15 保持一致） | `ai_retrieval_golden_snapshot_test` 1 passed；`formula_contextual_entry_test`+`formula_deep_analysis_prompt_test` 12 passed |

- 未引入：`#27` 的 OpenCC 全量字典（3786 条，依赖 #11 的 OpenCC 方向，fork 不采用）、`#27` 整库 240 张条文校订与 11 条补录（11-16 已吸收 15 篇白名单）、`#26` 审计工具/文档、`#16` 伤寒 157 张宋本补引与 31 张「问曰」单标题拆分卡、`#9` 医案简体化/问答卡/药库整库改写及依赖方剂合并的 `diagnostic_engine` 改名。

### 25.3 34 项最终状态（r17 后）

- 已同步 6：#10 `9be168f7`、#25 `bc57dce0`、#26 `91c07d0f`（fork 编号映射，15 张卡 26 处）、#31 `5e3974d3`、#33 `cb45fc9a`、#34 `7d9cb898`。
- 已存在 6：#1 `7b3d9b45`、#2 `b120bc04`、#6 `ef17b6d7`、#7 `066f0baa`、#20 `7db994f4`、#32 `81c2c495`。
- BLOCKED 3（均已有安全切片）：#9 `688d6b30`（r15 药材别名 29 条；其余医案简体化/问答卡/药库重写未动）、#16 `a0380f2a`（r15 322 张 + r17 8 张 = 330/362 金匮卡；剩 31 张「问曰」单标题拆分卡与伤寒 157 张）、#27 `ffff7ba4`（r17 代码切片 + 11-16 白名单 15 篇；整库 240 卡校订未动）。
- REJECT 19：#3–#5、#8、#11–#15、#17–#19、#21–#24、#28–#30（复核均违反 fork 既有约束：自有 README/版本线/发布流程、无 gitee-sync、OpenCC 新依赖、宋本编号/对照库与 1955-chongqing 口径冲突、全库标点重排、上游 changelog/审计材料）。
- 合计 34 项：已同步 6 + 已存在 6 + BLOCKED 3 + REJECT 19。

### 25.4 集成注意

- 许可登记（`.reuse/dep5` / `docs/fork-license-file-inventory.json` 由集成 Worker 处理）：新增 `test/shanghan_embedded_verse_quote_slice_test.dart`、`test/classic_library_fulltext_search_test.dart`；修改 `lib/services/formula_classic_mentions.dart`、`lib/screens/formula_detail_screen.dart`、`lib/services/classic_search_service.dart`、`lib/screens/classic_library_screen.dart`、`lib/data/chinese_convert.dart`、8 个 `assets/jingui/clause_*.md`、15 个 `assets/shanghan/clause_*.md`、`assets/guji/classic_index.json.gz`、`test/formula_intro_test.dart`、`test/jingui_verse_quote_slice_test.dart`、`test/classic_search_test.dart`、`test/traditional_search_test.dart`、`test/knowledge_editorial_layout_test.dart`、`test/fixtures/ai_retrieval_golden_metadata.json`、`docs/upstream-sync-ledger.md`。
- 未改共享文件（`docs/ai-modernization-execution-ledger.md`、`.reuse/dep5`、`docs/fork-license-file-inventory.json`、`docs/parallel-execution-protocol.md`、`pubspec.lock`、`app-keyring.json`、`build-baseline.sh`）；未做 adb/真机；未 push/merge。


## 26. 2026-12-30 r18 上游 34 commits 继续同步（Worker F）

### 26.1 范围与基线

- upstream `master` 仍为 `7d9cb8989e7ca3ef073ac4dfaebdf6ab3a8096e5`；`compare c0f14e77...7d9cb898` = ahead 34 / behind 0（r18 复核未变化）。
- fork 基线 `a1f7bb9e1bfaee865f6005ab4b600c23e06cf459`；分支 `work/r18-f-upstream-20261230`。
- 34 项分类计数保持：已同步 6 / 已存在 6 / BLOCKED 3 / REJECT 19；本轮为 #9、#27 追加可安全移植的产品切片，并复核对 6 项「已存在」与 19 项 REJECT 的代码级依据。

### 26.2 本轮切片

| 批次 | 来源项 | commit | 实际改动 | 回归 |
|---|---|---|---|---|
| 1 | #9 `688d6b30`（18 张缺标题卡） | `917bdfd4` | 18 张伤寒卡（`clause_{173,180,182,190,191,192,202,225,229,248,260,270,280,281,282,292,319,328}.md`）在首行前补 `#### 条文N（…）：标题`，沿用上游标题文本且保留 fork 正文/校订；`assets/guji/classic_index.json.gz` 对应 18 条 `t` 由 `clause_NNN` 修为条文标题（`x` 不变）；`tool/build_classic_search_index.py` 增加缺标题告警；`test/classic_lecture_assets_test.dart` 新增首行标题断言与索引标题断言 | 14 passed（4 个测试文件） |
| 2 | #9 `688d6b30`（辨证归方修正） | `8fe81221` | `lib/engine/diagnostic_engine.dart`：昼日烦躁证 甘草干姜附子汤→干姜附子汤（伤寒第61条）；心中结痛证 栀子枳实汤→栀子豉汤；`assets/data/formulas.json` 修正干姜附子汤出处/组成（原误写白头翁加甘草阿胶汤）、补栀子豉汤结痛条文与关键词；`test/formula_diagnosis_mapping_test.dart` 新增 | 48 passed（9 个测试文件） |

- 金样：`test/fixtures/ai_retrieval_golden_metadata.json` 更新 `classicIndex.sha256`（`1956cf2f…`）与 `formulaData.sha256`（`63bb9ac8…`）；检索命中/上下文与 r17 一致（仅标题与方剂数据 sha 变化）。
- 未引入：`#9` 整库药材/方剂重写与方剂去重合并、`cases_table.md` 简体化、问答卡合并、金匮卡合并重编号；`#27` 240 卡整库校订/标点统一、11 条补录（10 条为 1955 讲稿缺卡，但 1 条讲稿87 与 fork `clause_092` 重叠且新增卡会改变检索金样总命中，需内容专项）、OpenCC 全量字典。

### 26.3 BLOCKED / REJECT 复核（代码级）

- **#16 `a0380f2a` 剩余**：金匮 362 卡中 331 已带引用块；余 31 张为 fork 单标题拆分卡（如 `clause_002.md` 仅 1 行，正文在相邻卡），`test/jingui_verse_quote_slice_test.dart` 明确断言 `clause_002/006` 保持 1 行，补引用块会违反本地结构。伤寒 157 张按标题匹配 fork 137 张，其中 109 张 quote 文本已存在（仅标点差异，r17 已处理 15 张夹注）、17 张已有同义引用块、11 张为引文换行/分句差异，无安全新增。
- **#27 `ffff7ba4` 剩余**：`classic_lecture_data.dart` 新增 11 条中讲稿87（`clause_092`）fork 已有（且其原文/标题为 fork 校订版本），其余 10 条缺失但新增会改变检索金样 `total`/上下文并需新的内容校订，列为内容专项；`traditional_display.dart` 的 `normalizeQuery`/href 占位符依赖 OpenCC 插件（#11/#12 REJECT）；`markdown_doc_screen.dart` 的 `sizedImageBuilder` 在 fork 不必要——`resource:` 已由 flutter_markdown 0.7 默认 builder 映射为 `Image.asset`（`test/shanghan_upstream_board_test.dart` 通过）。
- **#9 其余**：`diagnostic_engine.dart` 剩余改名依赖方剂合并；`formula_index.json` 196 条变更绑定上游金匮 453→433 合并重编号，与 fork 455 卡不兼容；`herb_index.json`/`herbs.json`/`formulas.json` 全量重写与 fork 327 方/466 味库及校订冲突；`cases_table.md` 简体化冲突既有 1256 例契约。
- **REJECT 19 复核**：`#3/#15/#29/#30` 为 fork 自有 README/商店资料；`#4` `tool/gitee_upload_arm64.py` 为 gitee 发布脚本，fork 无 gitee-sync；`#5/#7` 金匮讲稿 30 篇上游已自行 revert，fork 无 `assets/jingui_lecture/`；`#8` 上游修其「讲稿序号 vs 宋本」撞号，fork `clause_380/381` 为 1955 编号宋本 380/381（非同一卡）；`#11/#12/#13` 引入 OpenCC 依赖及繁显开关，fork 用自研繁简表；`#14/#24/#28` 上游版本/发布记录；`#17/#19/#21` 上游审计文档/工具；`#18` 全库标点重排会覆盖 fork 校订用字；`#22/#23` 宋本 398 对照库/标注工具与 fork 1955-chongqing 口径冲突。以上均无与 fork 产品目标一致、可独立移植的安全代码。

### 26.4 34 项最终状态（r18 后）

- 已同步 6（#10 #25 #26 #31 #33 #34）、已存在 6（#1 #2 #6 #7 #20 #32）、BLOCKED 3（#9 #16 #27，均已有切片）、REJECT 19（#3–#5、#8、#11–#15、#17–#19、#21–#24、#28–#30），合计 34。
- 「已存在」复核：`#1` `herb_repository.dart:127-130` 别名；`#2` `assets/bencao_lecture/` 336 文件 + `bencao_lecture_data.dart`；`#6` `formula_classic_mentions.dart` 运行时关联；`#7` 无 `assets/jingui_lecture/`；`#20` 旧标记 0 文件、`倪海厦解读` 122 文件；`#32` `build-apk.sh:70`、`build.gradle.kts:13,215,257-258`、CI `ciArm64Only`。

### 26.5 集成注意

- 许可登记（`.reuse/dep5` / `docs/fork-license-file-inventory.json` 由集成 Worker 处理）：新增 `test/formula_diagnosis_mapping_test.dart`；修改 18 个 `assets/shanghan/clause_*.md`、`assets/guji/classic_index.json.gz`、`assets/data/formulas.json`、`lib/engine/diagnostic_engine.dart`、`test/classic_lecture_assets_test.dart`、`test/fixtures/ai_retrieval_golden_metadata.json`、`tool/build_classic_search_index.py`、`docs/upstream-sync-ledger.md`。
- 未改共享文件；未 push/merge/adb。

## 27. 2026-12-30 r19 上游 34 commits 继续同步（Worker F）

### 27.1 范围与基线

- upstream `master` 仍为 `7d9cb8989e7ca3ef073ac4dfaebdf6ab3a8096e5`；`compare c0f14e77...7d9cb898` = ahead 34 / behind 0（本轮 `gh api` 复核未变化）。
- fork 基线 `f7e47a3d257a887d0d58fd8c4f53475d70311fda`；分支 `work/r19-F-upstream-sync`。
- 本轮从 r18 后状态（已同步 6 / 已存在 6 / BLOCKED 3 / REJECT 19）出发，重点逐项复核 #27 的 11 条补录讲稿资料、#9/#16 的剩余切片；未整体 cherry-pick。

### 27.2 #27 `ffff7ba4` 补录 11 条宋本讲稿卡逐项核验

上游 `ffff7ba4` 新增 `assets/shanghan/clause_384.md`—`clause_394.md` 共 11 张卡（其中 10 张带「倪海厦解读」、1 张为宋本206），并在 `lib/data/classic_lecture_data.dart` 追加 seq 384—394。逐张取 `ffff7ba4` 原始内容与 `7d9cb898` 终态核对（10 张讲解内容一致；宋本123 仅「倪海厦解读」标题相对方剂行的位置差异），并在 fork 资产中按原文/讲解检索核验唯一性：

| 上游 #27 卡 | 宋本 / 讲稿 | fork 现状核验 | 处置 |
|---|---|---|---|
| `clause_384` 桂枝加附子汤 | 宋本20 / 二四 | fork 无「遂漏不止」「桂枝加附子汤」条文卡，仅 `clause_026`/`clause_072` 提及方名 | **未移植（golden 契约）**：标题含「桂枝」会使「桂枝」查询标题命中 37→40，挤掉当前第 38—40 位的 3 条正文命中（`clause_002/010/018`），改变检索金样前 40 命中顺序 |
| `clause_385` 桂枝麻黄各半汤 | 宋本23 / 二六 | fork 无「如疟状」本条（`clause_151/152/234` 为其他条文） | **未移植（golden 契约）**：同上，标题含「桂枝」 |
| `clause_386` 栀子厚朴汤 | 宋本79 / 八七 | fork `clause_092.md`（条文87 栀子厚朴枳实汤）已含讲稿八七条原始讲解（虚胀vs实胀、枳实功效、栀子厚朴枳实汤方、三胀满方分辨） | 已存在（同源讲稿），不重复建卡 |
| `clause_387` 桂枝加桂汤 | 宋本117 / 一三一 | fork 无「烧针令其汗」「桂枝加桂汤」条文卡（`clause_074` 仅末尾一句方名注） | **未移植（golden 契约）**：同上，标题含「桂枝」 |
| `clause_388` 宋本119 加温针必惊 | 宋本119 / 一三三 | fork 全库无「加温针，必惊」本条（`assets/jingui/clause_055.md` 为太阳中暍另一条） | **已移植** `assets/shanghan/clause_119_upstream.md` |
| `clause_389` 宋本120 误吐之过 | 宋本120 / 一三四 | fork 无「关上脉细数」 | **已移植** `assets/shanghan/clause_120_upstream.md` |
| `clause_390` 宋本121 吐之内烦 | 宋本121 / 一三五 | fork 无「不欲近衣，此为吐之内烦」（`clause_013` 为宋本11 真假寒热） | **已移植** `assets/shanghan/clause_121_upstream.md` |
| `clause_391` 宋本122 脉数为客热 | 宋本122 / 一三六 | fork 无「消谷引食」「客热」 | **已移植** `assets/shanghan/clause_122_upstream.md` |
| `clause_392` 调胃承气汤 | 宋本123 / 一三七 | fork 无「心下温温欲吐」（`clause_119` 为条文116 大柴胡汤，宋本103） | **已移植** `assets/shanghan/clause_123_upstream.md` |
| `clause_393` 宋本326 厥阴之为病 | 宋本326 / 三四〇 | fork 无「气上撞心」「食则吐蛔」 | **已移植** `assets/shanghan/clause_326_upstream.md` |
| `clause_394` 宋本206 面合色赤 | 宋本206 / 二二二 | fork `clause_204.md`（条文222）已有原文「面含赤色，不可攻之…必发黄也」及完整讲稿第222条 | 已存在（同源讲稿），不重复建卡 |

- 移植的 6 张按上游 `ffff7ba4` 原文逐字落盘，文件名采用 `clause_<宋本号>_upstream.md`（沿用 `clause_176_upstream.md` 并行资产先例），避免与 fork 既有同号文件（如 `clause_119.md` 条文116、`clause_122.md`）冲突；首行保留上游「宋本X」标题，不占用 fork「条文N」编号体系。
- 6 张内容经核对均不含「桂枝汤」「桂枝」「伤寒论」子串，因此 golden 请求的四条派生查询（原句、桂枝汤、桂枝、伤寒论）命中总数、前 40 命中顺序、候选决策与上下文均不变，仅 `classicIndex.sha256` 随索引更新。
- 唯一性复核：`加温针，必惊`、`关上脉细数`、`吐之内烦`、`消谷引食`、`心下温温欲吐`、`气上撞心` 在 fork `assets/` 均仅命中新卡（「加温针」另有金匮太阳中暍一条，属不同条文）。

### 27.3 本轮实际改动（commit `b33112ae`）

- 新增 6 张 `assets/shanghan/clause_{119,120,121,122,123,326}_upstream.md`。
- `lib/data/classic_lecture_data.dart`：`kShangHanLectures` 追加 seq 396—401（清单 396→402）。
- `assets/guji/classic_index.json.gz`：主索引 shanghan 分组末尾新增 6 条（1399→1405 条；`t` 取首行标题，`x` 用 `tool/build_classic_search_index.py` 的 `strip_markdown` 生成；gzip 保持 `mtime=0`、`filename=""`，修改前已验证原字节 round-trip 一致）。
- `test/classic_lecture_assets_test.dart`：清单长度 402 + 新增 6 卡唯一登记/首行标题断言。
- `test/classic_search_test.dart`：新增 6 条特征短语可检索、`sourceId` 可反查独立资产回归。
- `test/fixtures/ai_retrieval_golden_metadata.json`：`classicIndex.sha256` 更新为 `a91eb5e05626b98d824e1bb78b551199d7a73953ea0ba151dd56fe1e1e3b55a7`；其余字段未变（golden 测试通过）。

### 27.4 #9 / #16 / #27 剩余项复核（原始 diff 证据）

- **#16 `a0380f2a`**：`Accept: diff` 复核 521 文件 = 362 金匮 + 157 伤寒 + `classic_index.json.gz` + `sh_changed.tmp`。fork 对齐 362 张金匮中 31 张仍为单标题卡且无引用块（与 `test/jingui_verse_quote_slice_test.dart` 断言一致）；伤寒 157 张中 124 张 fork 无引用块，但抽查抽出的 `clause_008/088/089/096/259/354` 等 hunk 显示上游按自身条文序号机械插入，与 fork 同号卡内容错位（如 `clause_008` 条文9 汗吐下三法被插入「病有发热恶寒者」条文、`clause_088` 条文83 被插入「发汗后水药不得入口」、`clause_096` 插入行夹带「九十一呢」讲稿口语），无法逐卡安全移植。
- **#9 `688d6b30`**：360 文件 = 246 伤寒 + 89 金匮 + `formulas.json` / `herbs.json` / `formula_index.json` / `changelog.json` + `herb_index.json` + `cases_table.md` + 5 代码/3 测试/6 工具/2 文档。`cases_table.md` 在 #9 删除序号 1 占位行（1269→1268 表格行）、24 处 `未公開`→`未公开` 并整表繁转简，与 fork `test/medical_case_data_integrity_test.dart`（1256 条/末 seq 1257）及 `medical_case_filter_bar_test` 契约冲突；fork 方剂 327 / 药材 465 与上游 314 / 466 不同且 fork 无 `formula_index.json`；`herb_repository.dart` 的 29 条别名 r15 已同步（r19 复核 `天南星→虎掌` 删除项不影响 fork 现有表）。
- **#27 `ffff7ba4` 其余**：`lib/data/traditional_display.dart`（fork 无该文件，且 `normalizeQuery` 依赖 OpenCC 插件；fork `pubspec.yaml` 无 `opencc`）、`classic_search_service.dart` 改用 `normalizeQuery`（fork 沿用自研 `toSimplified`）、`markdown_doc_screen.dart` 的 `sizedImageBuilder`（fork `test/shanghan_upstream_board_test.dart` 在 flutter_markdown 0.7 默认资源映射下已通过）、`native_files_io.dart` 重复 import 清理（fork 无该问题）；193 张既有伤寒卡为标点/折行/整库校订向修改，与 fork 校订用字冲突，不搬运。
- **#9/#16/#27 状态**：维持 BLOCKED（本轮 #27 新增 6 条真实讲稿数据）。

### 27.5 测试证据（WSL `/home/actions/r19-f19`）

- `flutter test --no-pub test/classic_lecture_assets_test.dart test/classic_search_test.dart test/ai_retrieval_golden_snapshot_test.dart` → **22 passed**（exit 0）。
- `flutter test --no-pub test/classic_search_backlink_test.dart test/classic_library_fulltext_search_test.dart test/traditional_search_test.dart test/shanghan_embedded_verse_quote_slice_test.dart test/jingui_verse_quote_slice_test.dart test/classic_evidence_pipeline_test.dart test/shanghan_upstream_board_test.dart test/formula_intro_test.dart` → **42 passed**。
- `flutter test --no-pub test/classic_library_contextual_ask_entry_test.dart test/classic_paragraph_contextual_entry_test.dart test/knowledge_editorial_layout_test.dart test/shanghan_jingui_paragraph_context_test.dart test/markdown_doc_contextual_selection_test.dart test/formula_contextual_entry_test.dart test/formula_deep_analysis_prompt_test.dart test/search_tab_classic_test.dart test/formula_diagnosis_mapping_test.dart test/ai_embedding_classic_source_catalog_test.dart` → **45 passed**。
- `flutter analyze --no-pub lib/data/classic_lecture_data.dart test/classic_lecture_assets_test.dart test/classic_search_test.dart` → No issues found。

### 27.6 34 项最终状态（r19 后）

- 已同步 6（#10 #25 #26 #31 #33 #34）、已存在 6（#1 #2 #6 #7 #20 #32）、BLOCKED 3（#9 #16 #27，均已有切片；#27 本轮 +6 条讲稿卡）、REJECT 19（#3–#5、#8、#11–#15、#17–#19、#21–#24、#28–#30），合计 34。
- 集成注意（许可登记由集成 Worker 处理）：新增 `assets/shanghan/clause_{119,120,121,122,123,326}_upstream.md`；修改 `lib/data/classic_lecture_data.dart`、`assets/guji/classic_index.json.gz`、`test/classic_lecture_assets_test.dart`、`test/classic_search_test.dart`、`test/fixtures/ai_retrieval_golden_metadata.json`、`docs/upstream-sync-ledger.md`。未改共享文件；未 push/merge/adb。


## 28. 2026-12-31 r20 上游 34 commits 继续同步（Worker F）

### 28.1 范围与基线

- upstream `master` 仍为 `7d9cb8989e7ca3ef073ac4dfaebdf6ab3a8096e5`；`compare c0f14e77...7d9cb898` = ahead 34 / behind 0（本轮 `gh api` 复核未变化；未扩大到 upstream `main` 后续提交）。
- fork 基线 `b21d74c41a50fe625909d0488140106a320bdfc6`；分支 `work/r20-F-upstream`（未 push）。
- r19 后状态：已同步 6 / 已存在 6 / BLOCKED 3（#9 #16 #27）/ REJECT 19；本轮从原始上游 diff 继续寻找可安全移植的产品数据切片，重点复核对 #9 金匮/伤寒讲稿、#16 剩余、#27 桂枝系 3 卡。

### 28.2 本轮切片：#9 `688d6b30` 方剂库离散同步（commit `dd7f71b3`）

来源：上游 `688d6b30`（父 `1ac79321`）对 `assets/data/formulas.json` 的离散改动。fork 现有 327 首 = 上游父提交 317 首 + 10 首 fork 自有写法变体（乌头煎/新加汤/栀子厚朴枳实汤/猪膏髪煎/甘姜苓术汤/肾著汤/苓甘五味姜辛夏杏*3/蜜煎导方）；目标条目在 fork 与上游父提交逐字节一致（`干姜附子汤`/`栀子豉汤` 已被 r18 提前修正，保留 fork 版本，不回退为上游 final 的旧 `explanation`/`keywords`）。

| 处置 | 条目 |
|---|---|
| 新增 1 首（fork 原本无） | `桂苓甘草龙骨牡蛎汤`（`guiling_gancao_longgu_muli_tang`，讲稿一三二条，桂枝/甘草/牡蛎/龙骨/茯苓四两；与宋本118 四味 `桂枝甘草龙骨牡蛎汤` 区分） |
| 按上游 final 更新 10 首（fork 原值 == 上游父提交） | `厚朴生姜半夏甘草人参汤`、`四逆汤`、`栀子干姜豉汤`、`枳实栀子豉汤`、`麻黄连轺赤小豆汤`、`栀子干姜汤`、`桂枝去芍药加麻黄细辛附子汤`、`桂枝甘草龙骨牡蛎汤`、`橘枳姜汤`、`诃梨勒散`：补别名、倪师讲解/用量、煎服法与关键词 |
| 不采纳（避免覆盖 fork 数据/计数） | 上游 4 组重复条目合并删除（`厚朴人参汤`、`栀子枳实汤`、`甘草干姜附子汤`、`橘枳生姜汤`）：fork 保留独立条目，总条目 327 → **328**；不引入上游 `formula_index.json`（fork 无此索引）、`herbs.json` 整库改写、`cases_table.md` 简体化 |

数据核验：JSON round-trip 与 fork 格式逐字节一致（CRLF、2 空格缩进、无尾换行），仅上述 10 条对象替换 + 追加 1 条 + `total: 327 → 328`；方名无重复；`formulas.json` 的 git blob（LF）sha256 = `2446c564e12b28208ce7fd4d39f8407c7f47ae86ed47a1e561546f8a310ae248`，已写入 `test/fixtures/ai_retrieval_golden_metadata.json`；`classicIndex.sha256` 与 golden 四条派生查询/候选/上下文保持不变（golden 测试通过，仅 `formulaData.sha256` 变化）。

新增回归：`test/formula_upstream_r20_slice_test.dart`（6 用例：新方 5 味含茯苓与宋本118 四味区分、6 组别名、栀子干姜汤两味 vs 栀子干姜豉汤三味、其余 5 首讲解/关键词、总数 328 与无重名）。

### 28.3 #9 / #16 / #27 剩余项复核（原始 diff 证据，本轮结论：无可继续安全落地的切片）

- **#9 `688d6b30` 金匮讲稿补齐**：上游 #9 对 52 张金匮卡做了纯追加（多为给「问曰」/原文卡补 `> 原文` 与 `倪海厦解读`，如 `clause_002/015/017/115/195/429/440`）。逐项核对 fork 结构发现：fork 有意把「问曰（素句）卡」与「师曰/答卡」拆成相邻两卡（如 `clause_015` 仅 1 行问句、`clause_016` 已含完整同源讲稿；`086/087`、`346/347` 同）；把上游追加内容写入问句卡会在索引中重复同一讲稿（`油灯将灭`、`孙运璇`、`反关脉是例外的`、`冲阳穴位的脉` 等原句已在相邻 fork 卡中存在）。`clause_090/385` 两张 fork 已自行改写、与上游父提交不一致（不覆盖）。`clause_002/006` 由 `test/jingui_verse_quote_slice_test.dart` 明确断言保持 1 行。故不移植。
- **#9 `688d6b30` 伤寒讲稿补齐**：`clause_081`（芍药甘草附子汤方）讲稿已在 fork `clause_078` 完整存在；`clause_093` 总有 fork 自有讲稿；`clause_346/348/350/352/354/362` 为一行的宋本/1955 素句卡，讲稿分别在相邻 `clause_347/349/351/353/355/363`；`clause_376` 六经总结讲稿已在 `appendix_001_六经辨证总结.md`。均属 fork 拆分结构，追加会重复内容。上游 #9 新增的 3 张伤寒卡（`桂苓甘草龙骨牡蛎汤`、`栀子干姜汤`、`桂枝甘草龙骨牡蛎汤`）若进入索引，前两张正文分别含「桂枝」「伤寒论」、第三张标题含「桂枝」，会改动 golden `桂枝`/`伤寒论` 的 total/前 40 命中，不移植；其方剂数据已通过本轮公式库切片补齐。
- **#9 `688d6b30` 医案/药材**：`cases_table.md` 繁体/占位行改动与 fork `parseMedicalCaseTable` 保留全部 1256 行、不按方剂缺失过滤（`test/medical_case_data_integrity_test.dart`）冲突；`herbs.json` 整库刷新与 fork 465 味、`herb_index.json` 格式重排与 fork 索引结构不兼容；`herb_repository.dart` 34 条新键中 29 条已 r15 同步、4 条 `石菖蒲/菖蒲/昌蒲/九节菖蒲` 因 fork 无「石菖蒲」药库条目跳过。
- **#16 `a0380f2a`**：金匮仍为 331/362（余 31 张 `问曰` 单标题拆分卡，`clause_002/006` 有 1 行断言）；伤寒 157 张系上游宋本编号机械插入，与 fork 同号卡错位（r18/r19 已列 `clause_008/088/096` 证据），维持不移植。
- **#27 `ffff7ba4`**：宋本20/23/117 三张桂枝系讲稿卡标题均含「桂枝」，加入主索引会使「桂枝」标题命中 37→40、挤掉前 40 中 3 条正文命中并改变 total，违反检索金样契约，维持 BLOCKED；`traditional_display.dart`/OpenCC 全量字典仍不采用（fork 用自研 `chinese_convert.dart`；`matchAssets` 列表全文搜索 r17 已同步）。

### 28.4 测试证据（WSL `/home/actions/r20-f20`，分支树 `dd7f71b3`）

- `flutter test --no-pub test/formula_upstream_r20_slice_test.dart test/data/formula_repository_test.dart test/ai_retrieval_golden_snapshot_test.dart` → **37 passed**（exit 0；golden 仅 `formulaData.sha256` 变化，检索命中/候选/上下文不变）。
- `flutter test --no-pub test/formula_contextual_entry_test.dart test/formula_deep_analysis_prompt_test.dart test/formula_diagnosis_mapping_test.dart test/formula_intro_test.dart test/formula_rich_text_bold_test.dart test/medical_case_formula_alias_extract_test.dart test/medical_case_data_integrity_test.dart test/medical_case_filter_bar_test.dart test/medical_case_evidence_pipeline_test.dart test/classic_evidence_pipeline_test.dart` → **32 passed**（exit 0）。
- `flutter test --no-pub test/assistant_knowledge_context_test.dart test/ai_context_prompt_builder_test.dart test/context_resolution_gateway_test.dart test/assistant_provenance_integration_test.dart` → **71 passed**（exit 0）。
- `flutter analyze --no-pub test/formula_upstream_r20_slice_test.dart` → **No issues found!**
- 未跑：全量 `flutter test`（时间盒；已覆盖改动面）、真机/adb（按约束禁止）、Kotlin JVM（无 Android 改动）。

### 28.5 34 项最终状态（r20 后）

- 已同步 6（#10 #25 #26 #31 #33 #34）、已存在 6（#1 #2 #6 #7 #20 #32）、BLOCKED 3（#9 #16 #27，均已有切片；#9 本轮 +方剂库离散同步）、REJECT 19（#3–#5、#8、#11–#15、#17–#19、#21–#24、#28–#30），合计 34。
- 集成注意（许可登记由集成 Worker 处理）：新增 `test/formula_upstream_r20_slice_test.dart`；修改 `assets/data/formulas.json`、`test/fixtures/ai_retrieval_golden_metadata.json`（`formulaData.sha256`）、`docs/upstream-sync-ledger.md`。未改共享文件；未 push/merge/adb。

## 29. 2026-12-31 r21 审核阶段：上游 main 基线纠偏 + 首批真实移植（Worker A）

### 29.1 基线纠偏（同步方向）

- 唯一上游源为 upstream `main`：`64e00c8828d2a508a456cb91b6e0439ba29c18a0`（`gh api` 与本地对象均核对）。相对共同祖先 `c0f14e77a7fb721fc332576d21fef5f100392d0b`：**ahead 739 / behind 0**；与旧 `master`（`7d9cb898…`）已分叉（main 领先 709、落后 4）。
- 此前 r14–r20 追踪的「上游 34 commits」来自旧 master，§22–§28 保留为历史记录。**不再追旧 master 剩余 BLOCKED（#16/#27 桂枝系三卡、#9 伤寒/金匮讲稿等）**；后续同步只以 main 为准。
- fork 基线 `dba1251e78fb827581bf3fea42fd553f844bab07`；分支 `work/r21-A-upstream-main`（未 push）。工作级逐提交日志暂存于 `D:/app/output/temp/20261231-r21/upstream-main-739-log.txt`。

### 29.2 upstream main 切片地图（再次 `c0f14e77…main` = 739 commits / 6102 files）

按领域分类（均以 main 源码 `git diff` 对照 fork HEAD）：

- **方剂业务代码 + 数据资产**（本轮移植）：`ef17b6d7` 方剂「见于经典」预索引（fork 另有 `formula_classic_mentions.dart` 运行期方案，不引入 `formula_index.json`）；`fcd71ad9` 大黄蛰虫丸异体字；`dc397a3f` 抵挡汤；`cdce0249` 20 组异写 + `aliasNames`/链接白名单；`a47b0b13` 苦酒汤索引（仅工具）；`8fe708cb` 2 字白散放行；`d4e55b15` ALIASES 清理（仅工具）；`5574ae07` 医案方名归一（fork `31ed1c7a` 已有白名单过滤）。**本轮取 fcd71ad9/dc397a3f/cdce0249/8fe708cb 的数据与解析/成链部分**，不取旧 master 规则之外的同方合并删除，不引入 `formula_index.json`。
- **穴位数据资产（未移植，规模最大）**：约 600 个提交（`ba85530e`…`b11751b2`、`7a9a54c7`…`93c469a7` 14 批、`bc43f44c` 合并重复、`9132b59e` 删反关脉穴 等）把 `assets/data/acupoints.json` 408 → 401 条并几乎重写 400 条（needling 224→387、moxibustion 210→371、attribute 172→392）。fork 当前数据 == 共同祖先（408 条）。冲突：fork 多份测试断言 408 条与既有重复变体条目（`禾髎穴/和髎穴/通谷穴/渊液穴/五里穴/阳关穴/人中/反关脉穴`）；`ai_context_resolver.dart` 固定 `assets/data/acupoints.json@cf955d1e…` 版本；整库替换属「整库覆盖」，本轮不落地，留待按经络/高频批次的离散切片单独评估。
- **方剂库其余 / 药材 / 医案数据**：`688d6b30`（旧 master 已按离散切片同步，r20）；`herbs.json` 14972 行整库重写 + `herb_index.json` 结构重排，与 fork 465 味及索引契约冲突，不引入；`2fd328b2`/`61520ec2`/`f16dc2b0` 医案 +233 条、1278 例、新增第 13 列四诊，与 fork 1256 主键契约冲突，不引入。
- **医案展示代码**（本轮移植）：`8f699a25` 标题收敛为「首句 + 20 字上限」并修 `findRelatedCases` 回退比对；`ce190b7e`/`fa42b673` 数据清理与质量门禁（数据契约冲突，不取）；`a0f51d0f` 日期格式（数据值，不取）。
- **AI/问倪师模块**：`7e02db56` 问倪师 AI、`47d7e5b1` 会话持久化、`55c2b420` 出处审计、`b8f018e9` 禁忌入上下文、`7f48c36d` 回答内跳转、`d7d0af53` 空态自曝原因 等。fork 有自研双运行时 AI 架构（E4B/EmbeddingGemma/Cloud 单主模型），不搬运上游 `llm_service`/`llm_ask_screen`/`llm_chat_repository`。
- **天纪/命理**：`3729cbb0`…`9b8355d0`（天纪讲义/地纪/盘面图）、`f1d18a97`/`5aad32c0`/`567236c3`（紫微/八字/易经接 AI）。fork 无 `assets/tianji` 与 `tianji_section_repository`，属整块新功能域，首批不动。
- **辨证规则表**：`d714329b`…`b1c0129e` 172→230 条 + 鉴别题/可达性测试。fork `diagnostic_engine/rules` 已大幅分叉，规则逐条移植需单独审计，本轮不动。
- **页面/UI**：`be4bf6b3` 症状自查、`1fdd2778`/`e319c2b0` 自查核对（fork 已有 `symptom_check_screen` 及 r14 吸收）；`52e582dc` 移除处方公式模块、`b8146d3a` 穴位收藏、`e7d1edae` 左右滑动切换、`d6912693` 古籍原文入口、`c90c17b5` 穴位 Markdown 渲染、`e9aab330` 稀疏穴详情、`cbb72f05` 窄屏标签 等已被 fork r14 `5a9c0271` 选择性吸收；`fe6dc2f2`/`e2f86fd9`/`ed07329e` 繁体显示 OpenCC（fork 无 opencc 插件，拒绝）；`6260574e`/`2d228f67` Web 构建与宽屏布局（fork 移动端架构，不取）；`d22661b8`/`4b2e4aff` 阅读进度 mixin（fork 阅读体系不同，本轮不动）。
- **测试**：main 新增 37 个测试文件（穴位布局/定位/稀疏、AI 成链、辨证可达性/重叠、LLM 等）。fork 对已移植切片补独立回归 2 个；其余随对应功能不搬运。
- **发布/构建/文档**：v1.11.30–v1.11.35 版本 bump、三语 README、Web Pages 部署、`5504ede8` iOS 未签名 IPA、上架素材迁移 `4163889d`、demo 视频 等。fork 不引入上游版本号/发布资产。

### 29.3 本轮第一批真实移植

**切片 1 — 上游 main 方剂别名与成链（commit `bad44122`）**

- 来源：`fcd71ad9`（大黄蛰虫丸别名 + `getByName` 别名精确匹配）、`dc397a3f`（抵挡汤）、`cdce0249`（20 组异写 + `aliasNames`/`_linkWhitelist` + Markdown 成链候选并入别名）、`8fe708cb`（2 字「白散」放行）。
- 改动：
  - `assets/data/formulas.json`：20 首方剂补/改别名（大黄蟅虫丸、抵当汤、旋覆代赭石汤、旋覆花汤、木防己去石膏加茯苓芒硝汤、桂枝加厚朴杏仁汤、桂枝加黄芪汤、桂枝加龙骨牡蛎汤、桂枝去芍药加附子汤、橘皮汤、白虎加人参汤、白通加猪胆汁汤、百合鸡子黄汤、肾气丸、赤豆当归散、防己黄芪汤、麻子仁丸、麻杏甘石汤、黄芪建中汤、黄芪桂枝五物汤），总数保持 **328**、无重名；`肾气丸` 原含斜杠整串别名改为逗号分隔并补八味肾气丸。
  - **不搬运** 8 处会与 fork 独立变体条目撞名的上游别名：栀子厚朴汤（撞 `栀子厚朴枳实汤`）、桂枝去芍药加蜀漆龙骨牡蛎救逆汤（撞 `…牡蛎龙骨救逆汤`）、猪膏发煎（撞 `猪膏髪煎`）、甘草干姜茯苓白术汤（撞 `肾著汤`/`甘姜苓术汤`，保留 fork `肾着汤`）、苓甘五味三首、蜜煎方（撞 `蜜煎导方`）。
  - `lib/data/formula_repository.dart`：新增 `aliasNames` 候选过滤（≥3 字/剂型字结尾/无括注斜杠/不为正名或前缀/不与正名重复）+ 白名单（木防己长名、白通汤加猪胆汁汤/不加汤、桂枝汤去芍药方中加附子汤、白散）；`getByName` 在精确名后增加别名精确匹配；`蜜煎导` 明确不入成链。
  - `lib/screens/markdown_doc_screen.dart`：`_injectLinks` 方剂候选并入 `aliasNames`（异写/简称可点）。
  - `lib/services/ai_context_resolver.dart`：`formulaAssetVersion` 更新为新 blob（`47819d94…`；修正 r20 后既有的过期 pin）。
  - `test/fixtures/ai_retrieval_golden_metadata.json`：仅 `formulaData.sha256` 更新为 `52773a19…`（LF blob sha256）；检索金样命中/候选/上下文不变。
  - 新增 `test/formula_upstream_main_alias_slice_test.dart`（8 用例：总数/别名值/别名解析/aliasNames 过滤/Markdown 别名成链/蜜煎导排除）。

**切片 2 — 医案长标题收敛（commit `413a491d`）**

- 来源：`8f699a25`（`fix(医案): 标题收敛为「首句 + 20 字上限」…`）。
- 改动：`lib/data/medical_case_data.dart`：`displayName` 经 `_titleOf` 折叠空白→取首句（。；;）→按逗号累加到 18 字内→仍超 20 字才硬截加 `…`；诊断空回退病机同规则；`findRelatedCases` 回退比较原始 `diagnosis` 而非截断后的 `displayName`。fork 1256 条实测诊断 >20 字 81 条、病机 >20 字 292 条、最长 100 字。
- 新增 `test/medical_case_title_slice_test.dart`（6 用例：首句/逗号累加/硬截/空白与回退/相关医案不误并/真实 1256 条全部 ≤21 字）。

### 29.4 未移植原因（main 剩余）

- **穴位数据**：见 29.2；整库重写 400/408 条且改总数 408→401，需先解决 fork 既有重复变体条目与 408 断言及资产版本 pin，不适合作为首批「低冲突」切片；列为下一批优先候选（按经络/批次做离散切片）。
- **天纪/命理、Web、OpenCC、问倪师 AI、辨证规则**：属 fork 架构或产品路线冲突（不引入 OpenCC/Web/整块新域/整库覆盖/上游版本号），且 fork 已有等价或更强实现。
- **医案/药材/金匮/伤寒整库数据**：与 1256/465/1955 编号/金样契约冲突，维持离散切片原则。
- **旧 master 34 commits 剩余 BLOCKED（#16/#27）**：上游源已纠偏为 main，不再追踪。

### 29.5 测试证据（WSL `/home/actions/r21-a21`，分支树含两提交）

- `flutter test --no-pub test/formula_upstream_main_alias_slice_test.dart test/medical_case_title_slice_test.dart test/data/formula_repository_test.dart test/formula_upstream_r20_slice_test.dart test/ai_retrieval_golden_snapshot_test.dart` → **50 passed**（exit 0；golden 仅 `formulaData.sha256` 变化）。
- `flutter test --no-pub test/formula_contextual_entry_test.dart test/formula_deep_analysis_prompt_test.dart test/formula_diagnosis_mapping_test.dart test/formula_intro_test.dart test/formula_rich_text_bold_test.dart test/medical_case_data_integrity_test.dart test/medical_case_filter_bar_test.dart test/medical_case_detail_editorial_layout_test.dart test/medical_case_contextual_entry_test.dart test/medical_case_evidence_pipeline_test.dart test/medical_case_formula_alias_extract_test.dart test/medical_case_list_golden_test.dart` → **35 passed**（exit 0）。
- `flutter test --no-pub test/markdown_link_href_test.dart test/markdown_doc_contrast_test.dart test/markdown_doc_contextual_selection_test.dart test/qa_herb_click_test.dart test/search_tab_classic_test.dart test/classic_search_test.dart test/assistant_knowledge_context_test.dart test/ai_context_prompt_builder_test.dart test/context_resolution_gateway_test.dart test/assistant_provenance_integration_test.dart` → **109 passed**（exit 0）。
- 新增两测试复跑 → **13 passed**（exit 0）；`dart format --output=none --set-exit-if-changed` 新增两测试 → **0 changed**；`flutter analyze --no-pub` 两新测试 + `formula_repository.dart` + `medical_case_data.dart` → **No issues found**（`markdown_doc_screen.dart`/`ai_context_resolver.dart` 存量 `prefer_interpolation` info 与本次无关）。
- 未跑：全量 `flutter test`（时间盒）；真机/adb（按约束禁止）；`flutter analyze` 全仓（存量 info 较多）。

### 29.6 集成注意与风险

- 新增测试文件需集成 Worker 登记许可清单（`test/formula_upstream_main_alias_slice_test.dart`、`test/medical_case_title_slice_test.dart`）。
- 修改：`assets/data/formulas.json`、`lib/data/formula_repository.dart`、`lib/data/medical_case_data.dart`、`lib/screens/markdown_doc_screen.dart`、`lib/services/ai_context_resolver.dart`、`test/fixtures/ai_retrieval_golden_metadata.json`、`docs/upstream-sync-ledger.md`。
- 风险：别名成链会把正文中「张氏白散」戏称误链到三物小白散（上游已接受 1 处换 3 处）；`白散` 为 2 字候选需靠最长优先防截断；医案标题截断会改变分享文本标题与部分列表/详情标题（上游行为，`findRelatedCases` 已同步改原始诊断比对）；`formulaAssetVersion` pin 更新后旧会话缓存的 formula 上下文 ref 会按 stale 处理（与上游版本语义一致）。
- 未改共享文件；worktree 中既有 `.github/PULL_REQUEST_TEMPLATE.md` 改动未提交、未触碰（C 所有权）；未 push/merge/adb。

## 30. 2026-12-31 r22 批次：上游 main 经典勘误切片 + 穴位/本草核验

- 基线：`439a77f5`（PR #922 r21 头）；上游唯一源 upstream `main` = `64e00c88`（已核验未变）。

### 30.1 任务书前提核验（重要纠正）
- 金匮/伤寒 upstream-only 文件：main 相对 HEAD `comm -23` 差集为空；金匮 `clause_453/454`、伤寒 `clause_380–390`、`176_board.jpg`、`appendix_001–004` 共 18 个文件在 HEAD 已存在且逐 blob 与 main 一致（历史 master PR #198/#199/#201 已合入）→ 无新增文件可追加。
- 本草 336 文件（335 讲稿 + `herb_index.json`）：HEAD `assets/bencao_lecture` 与 main 逐字节一致；`bencao_lecture_data.dart`/`bencao_lecture_index.dart`/`bencao_library_screen.dart` 在 HEAD（仅 screen 与 main 差 fork +2 行）；定向测试 `bencao_lecture_index_test` + `bencao_lecture_navigation_test` +5 passed → 无缺口，只读核验。

### 30.2 本轮真实移植：金匮讲稿勘误切片（Worker A，commit `11e8bec7`）
- 来源：`3dbf3399`（金匮讲稿 7 处方名错字勘误）+ `fcd71ad9`（clause_111 大黄蟅虫丸勘误）。
- 改动：clause_068（猪苓字散→猪苓散）、139（栝萎薤白半夏汤→栝蒌薤白半夏汤）、232（标题→`白虎加人参汤方 上消`）、236（栝瞿麦丸→栝蒌瞿麦丸）、246（越加术汤→越婢加术汤）、328（黄苓加半夏生姜汤→黄芩加半夏生姜汤）；clause_111 3 处（大黄虫丸→大黄蛰虫丸；大黄虫丸→大黄蟅虫丸；大黄螗虫丸→大黄蟅虫丸）。`clause_269` 跳过（fork 为 1 行问句卡，无被改讲稿段）。仅改勘误行，不引入 main 整库标点/异体字改写。
- 索引：`assets/guji/classic_index.json.gz` 定点重算 6 条 entry（068/111/139/236/246/328；232 子标题不在 `t`/`x`），1405 条总数/顺序/序列化不变；sha 旧 `a91eb5e0…` → 新 `daa4a5f7b5a9b1952667e525937277e141e40b7f5ca62baae934ed0f7f5b826b`。未整库重跑 `tool/build_classic_search_index.py`：该脚本 `build_lecture_entries` 用 `"assets/"+src` 拼路径，对 `zhenjiu_lecture`/`bencao_lecture` 产出错误 `assets/zhenjiu/...`/`assets/bencao/...`，整库重跑会与运行时补充索引重复 335 条 bencao 并改变 golden（既有 bug，待独立任务）。
- 金样：`ai_retrieval_golden_metadata.json` 仅 classicIndex.sha256 更新，命中/候选/上下文无变化。
- 新增测试：`test/r22_jingui_errata_slice_test.dart`（3 tests）；定向 19 文件 131 passed。

### 30.3 穴位数据（Worker E）：BLOCKED
- 400 条 common 条目全部改写了非空 clinicalNotes（fill_only=0、typ-only=0、最小总编辑距离 16）；fork-only 8 条均被 main 合并/更名/删除（禾髎/和髎/通谷/渊液/阳关/人中/五里 → 正规名；反关脉穴删除并入偏历/阳溪）。
- 字段补空统计：needling 170、moxibustion 176、attribute 220，但 400/400 均伴随 clinicalNotes 改写 → 按「安全离散切片」定义无条目合格。
- 若放宽为「字段级补空、忽略 clinicalNotes」有 13 条候选（手太阴肺经 7：中府/云门/侠白/列缺/天府/孔最/尺泽；经外奇穴 6：八邪/八风/十宣/四神聪/夹脊/腰眼），需架构/产品决策后再实施；本轮未改任何穴位数据。

### 30.4 其它 main 差异（未扩大）
- `1ac79321` clause_380 编号修正：HEAD 与 main 逐字节一致，已存在。
- `fcd71ad9` 的 `lib/screens/search_tab.dart` 联想分支（toSimplified+name/alias）：HEAD `search_tab.dart:130` 仍 `f.name.contains(query)`，属方剂搜索联想小缺口，非经典资产，本轮未改（列为候选）。
- main 其余提交为整库标点/引用块/条文卡改写/异体字统一等，按离散切片原则不整库覆盖。

### 30.5 下一批候选
- 穴位 13 条「字段补空」候选（需决策）；`search_tab.dart` 联想分支小切片；`tool/build_classic_search_index.py` asset 前缀修复（会影响索引全量与 golden，需独立验证）。

## 31. 2027-01-01/02 r25 上游 master 34 commits 真实 merge 同步

### 31.1 基线与提交

| 项目 | 值 |
|---|---|
| 同步分支 | `work/r25-upstream-sync-20270101`（worktree `D:\app-worktrees\r25-A-sync`） |
| fork base | `0d3898141d06908903d1cbe06a1e0e06cf2c0fad`（origin/master） |
| upstream 对象 | `refs/remotes/upstream/master` = `7d9cb8989e7ca3ef073ac4dfaebdf6ab3a8096e5` |
| merge base | `c0f14e77a7fb721fc332576d21fef5f100392d0b` |
| merge commit | `9ef4e11d479979a5f5f0aeb502fe9209a13064ed`（parents：`0d389814…` + `7d9cb898…`，`--no-ff`） |
| PR | [#926](https://github.com/just2512/nihaixia-app/pull/926)（OPEN；仅同步分支；不合并 master，不改 PR #922） |

本分支在 merge 之后追加的修整提交：
- `75fef4c6` chore(sync): 登记 960 个合并新增路径 + 24 个上游删除到 license inventory/DEP5；颜色 token 违例 `withValues(alpha: 0.16)` 改为等价 `Color.lerp(surface, color, 0.16)`。
- `34c6eaf3` fix(sync): 删除 herb_detail 自动合并产生的重复 `_buildLectureEntry/_showLectureSheet` 与重复 import；shanghan_jingui 路由去掉与 `seqLabel` 闭包冲突的 `const`。
- `3094b20f` fix(sync): markdown 本地图片 `sizedImageBuilder` 兼容 `resource:` 前缀；本草索引测试 465→466；clause_001→clause_004 / formula_index 真实命中适配。
- `d5c3cb99` fix(sync): symptom-check/formula lecture 路由改 `FoldAwareMaterialPageRoute`；diagnostic_rules 注释去掉 `ChatScreen` 字样；方剂别名/金匮双引用/宋本段落测试适配。
- `34c62b69` fix(sync): `normalizeQuery` 改用纯 Dart 3786 条映射（OpenCC MethodChannel 在 widget test fake-async 下悬空，23 个 local_ai 测试失败）；刷新 AI 检索黄金元数据并审查差异。
- `ace010f3` fix(test): 修正两引用合成夹具的 SelectionArea 计数（仅真实 clause_450 为 4）。

### 31.2 上游 34 个提交（全部为最终 HEAD 祖先，逐条 `git merge-base --is-ancestor` 通过 34/34）

- `7b3d9b453f8491522bbdcd78a23a12d30ccf5833` — fix: 药名归一表修正（互联网裁决 7 条）
- `b120bc04cd6894ac329c94d05401d2c5cb2fd085` — feat: 《人纪·神农本草经》讲稿阅读库 335 篇 + 讲稿↔药材双向联动
- `12ad0ab47a458e00172963cf437490cfaa76e9ef` — docs: README v1.11.29 截图更新（针灸讲稿库）+ 历史版本折叠排版
- `d1792b24b8aa24d3b5c2560582fd880efa291101` — ci: gitee-sync tag 核验容错 + 本机 arm64 单包上传脚本（绝对路径 + 禁 100-continue）
- `63e4f0e2c46c59b60ba92054072d2a56593d8f04` — feat: 《人纪·金匮要略》书面版讲稿 30 篇 + bump 1.11.30+8039
- `ef17b6d77ba6cd55422be29543222bac1ecfe7c2` — feat: 方剂「见于经典」预索引 + 修复整条出处丢失 + 合并同方重复条目
- `066f0baa006d5cdf7ac1e719a3f7c44cf42fa6b4` — revert: 撤下《金匮要略》书面整理版讲稿 30 篇（与「见于经典」金匮条文卡重叠），保留本草讲稿 + 方剂预索引
- `1ac793216168031ca0bd204783d64c4535299fa6` — fix: 条文381 编号撞号修正 + 标注《伤寒论》标准条号
- `688d6b30fddc31e0683570bb9029ed38f9666755` — feat: 条文卡讲解覆盖 100% + 问答卡合并 + 医案简体化 + 药材索引优化
- `9be168f7500735b54540a6ca5cc3b3973e51ba81` — feat: 繁体输入可搜（三处检索入口繁简归一）+ 全库异体字规范化
- `fe6dcf2f403e00a480f06a70962cbf907098e7ac` — feat: 繁体显示开关（OpenCC PoC）+ 1.11.30+8042 构建
- `e2f86fd92762c8a414e15eb387cfb0dfb3fc7fdd` — refactor(繁体显示): 开关挪到阅读页 + 药材/方剂详情页正文纳入转换
- `ed07329ec894de7f19c84a94fc34955de91ad0a3` — feat(繁体显示): 药材/方剂详情页 AppBar 加繁简切换按钮
- `65e80314074db1ae95d169b592a9267436a431fc` — release: v1.11.30+8043（版本 bump + release_notes + README 下载区）
- `00ff0d03dfaa420cf8e95604a027b8454f432096` — docs: README 回填 v1.11.30 四包实测体积
- `a0380f2afd7531e084c61a6db2e758499aab8560` — fix(条文卡): 839 张卡片补齐原文引用块（原文不再只存在于标题）
- `5a2f79a20864a74f075bc0695a894da598175eab` — docs: 条文卡原文补齐清单（519 张分类明细）
- `f9f0d05991e5a0c15934afce6710d33365163d2e` — style(条文卡): 全库标点符号统一为「」+ 全角
- `6e6374e80fd56643bbc8b92e516dc47fdd049419` — docs: 条文卡格式审计报告 + 审计工具
- `7db994f4752ee3864aed90d2c60829a21ff67c19` — style(条文卡): 统一解读标记——16 张「倪师讲解（人纪讲稿节选）」→「倪海厦解读」
- `415279c7836e86e592a342df212890c44268eff5` — docs: 伤寒论条号标注检查清单
- `516378ee5c377c114975881f5612779a0ca06da1` — docs: 宋本398条对照库 + 全局对齐映射表（待审）
- `050635c64154897be35b62335b22ad9efc37217c` — docs: 宋本标注方案预览（未改卡片）+ 幂等标注工具
- `3faa63286a50be926e8bb3e4015c31733332a971` — docs: 补充 1.11.30 内容整备 changelog（构建前）
- `bc57dce00ab05b183934adbc37dc05fcdedd17c1` — fix(方剂索引): 抵当丸「见于经典」补关联（FORCED 表）
- `91c07d0fa1e841cf5ab4c76c01ab9bfbf7767e41` — fix(条文卡): 26 处夹在讲解里的原文改为 > 引用块
- `ffff7ba46d8906473ac2084736e68dc1c6fd0efb` — content: 伤寒论条文卡全面校订 + 补录 11 条 + 列表搜索/繁简修复
- `741afaa685c4307afb78dd116eefcab067a1d711` — release: v1.11.31+8044（伤寒论切换宋本统一版 + 方剂见于经典修复 + 排版规范化）
- `e29610fd9be0494d51ffb27e61d3ea0b32b24002` — docs: 新增繁体中文/英文 README，三语并列可切换
- `266674c088d5122cb281887cfa4a6c5a6c69a65c` — docs: 隐私政策、三语 README 的 Obtainium 说明、三家商店上架资料与大模型接入设计
- `5e3974d3859b6d49a4b70bd824ad3b7e0f775750` — fix: 方剂「见于经典」关联——书名号拆词导致漏挂/误挂
- `81c2c49586a801c204609e3821702a5d74b2cb47` — chore: 本地编译开关 LOCAL_ARM64_ONLY——只出 arm64 单包
- `cb45fc9a2903c373f03174d4b9b9fab36272b366` — fix: 穴位库「消渴穴」与病名「消渴」撞词
- `7d9cb8989e7ca3ef073ac4dfaebdf6ab3a8096e5` — feat: 症状自查——把十问做成一页勾选（辨证 Tab）

revert 语义：`066f0baa` 撤下《金匮要略》书面整理版讲稿 30 篇；最终树中 `assets/jingui_lecture/**` 为 0 个文件，未重新移植。`git ls-tree -r --name-only HEAD | grep -c '^assets/jingui_lecture/'` = 0。

### 31.3 22 个冲突文件及裁决依据

| 文件 | 冲突 | 裁决 |
|---|---|---|
| `.github/workflows/gitee-sync.yml` | DU（fork 删除、上游修改） | 保持删除（§2.5 不恢复上游 gitee 同步工作流） |
| `.gitignore` | 双方追加 | 双方条目并集 |
| `README.md` | 5 处（语言切换/下载区/版本/FAQ） | 保留 fork 研纪产品身份、版本与本地构建边界；不引入上游下载/Obtainium/Release 链接；上游新增 README.en/zh-Hant 保留为文档 |
| `RELEASE_NOTES.md` | 顶部版本条目 | 保留 fork 2.x 发布说明；不混入上游 1.11.30/1.11.31 发布条目 |
| `android/app/build.gradle.kts` | ABI splits 开关 | 合并 fork `ciArm64Only` 与上游 `LOCAL_ARM64_ONLY`：任一开启不做 splits |
| `assets/data/changelog.json` | 整个变更列表 | 保留 fork 2.0.0 应用内 changelog；上游版本条目未并入 |
| `lib/data/classic_lecture_data.dart` | 伤寒/金匮整表 | 采用上游最终态：伤寒宋本统一版 394 条、金匮问答合并后 433 条；fork `clause_176_upstream.md` 资产保留为未引用文件 |
| `lib/data/herb_repository.dart` | 两条映射/注释 | 保留 fork 注释（雀瓮/姑活等已一致）并接纳上游医案简写与异名映射（无重复键） |
| `lib/data/medical_case_data.dart` | 顶部注释 | 保留 fork「运行时解析、保留全部病例」说明（解析得 1256 条，跳过占位行） |
| `lib/screens/bencao_library_screen.dart` | add/add | 保留 fork 情境提问参数 + 上游 `seqLabel` |
| `lib/screens/chat_screen.dart` | import 行 | 保留双方 import；上游症状自查按钮路由改 FoldAware |
| `lib/screens/formula_detail_screen.dart` | 7 处 | 保留 fork 情境提问 clause 卡（moduleId/anchor）与 AppType；接纳上游繁体 `_t()` 与针灸/本草讲稿提及分组；删除已被预索引取代的运行时扫描残留 |
| `lib/screens/herb_detail_screen.dart` | 注释 + 自动合并重复 | 保留上游讲义讲解注释与繁体转换；重复的讲义入口方法保留 fork（缓存 future + 情境提问跳转）版本 |
| `lib/screens/knowledge_screen.dart` | 计数行/讲稿入口 | 保留 fork 主从预览 + 讲稿入口（与上游新增等价且功能更全） |
| `lib/screens/markdown_doc_screen.dart` | 加载/渲染体 | 分段落情境提问渲染 + 上游 `trMarkdown` 繁体 + `sizedImageBuilder`（兼容 `resource:assets/...`） |
| `lib/screens/shanghan_jingui_screen.dart` | 副标题/const | 采用上游宋本副标题；保留 fork 情境提问；seqLabel 适配 394/433（宋本 N / 附录 N / 补录 N） |
| `lib/services/classic_search_service.dart` | import 行 | 保留 fork yijing/minggua + 上游 traditional_display |
| `lib/services/native_files_io.dart` | import 行 | 保留 fork 仅清临时缓存的精简实现（已无重复 import/更新下载代码） |
| `pubspec.lock` | 依赖块 | fork 依赖 + 上游 `flutter_open_chinese_convert 1.0.0` |
| `pubspec.yaml` | 版本/依赖/assets | 版本保持 `2.0.0+8054`；依赖并入 OpenCC；assets 并入 `formula_index.json`；保留 fork 移除的 `prescriptions.json` |
| `test/classic_lecture_assets_test.dart` | 资产计数/用例 | 上游 394/433 + 宋本176/首行标题用例 + fork 本草335/176板书图用例 |
| `test/medical_case_filter_bar_test.dart` | 1256 vs 1089 | 保留 fork 1256 全量病例计数（fork 解析器不按方剂门禁过滤） |

### 31.4 合并后数据完整性与质量检查

- 经典列表：`kShangHanLectures` 394、`kJinguiLectures` 433。
- 经典全文索引 `assets/guji/classic_index.json.gz`：1728 条 = shanghan 394 + jingui 433 + bencao 335 + neijing 73 + zhenjiu 72 + guji 421；引用的 asset 全部存在。
- 方剂预索引 `assets/data/formula_index.json`：279 个方剂条目；伤寒 seq 均在 0..393、金匮 seq 均在 0..432；`tool/build_formula_index.py --selfcheck` PASS。
- 本草讲稿 335 篇；`herbs.json` 466 味（上游新增石菖蒲（九节菖蒲））；讲稿反向索引 440 键全部命中本地药库。
- 医案表：上游简体化并删除占位行，fork 解析器仍得到 1256 条（seq 2..1257）。
- 上游删除 22 个金匮问答已合并文件 + `assets/shanghan/clause_000.md` + `test/formula_intro_test.dart`；无悬空引用（全量测试与索引校验通过）。
- 冲突解决文件抽查：formula_detail/herb_detail/markdown_doc 保留上下文 AI 与繁体显示；`pubspec.lock`/`pubspec.yaml` YAML 解析通过；`test/classic_lecture_assets_test.dart` 全部资产可加载。

### 31.5 门禁结果（最终分支 HEAD）

| 门禁 | 命令 | 结果 |
|---|---|---|
| 34 祖先 | 逐条 `git merge-base --is-ancestor <sha> HEAD` | PASS 34/34（日志 `gates/ancestor-check.txt`） |
| License | `PYTHONUTF8=1 python tool/check_fork_license_inventory.py` | PASS：2205 changed paths / 39 deletions；APACHE_2_0_AND_FORK_COMMERCIAL 161、FORK_COMMERCIAL 720、KNOWLEDGE_BASE_EXCLUDED 1321、THIRD_PARTY_EXCLUDED 3 |
| 颜色 token | `PYTHONUTF8=1 python tool/audit_color_tokens.py --changed-only --base-ref origin/master` | PASS：无新增 token 外颜色用法 |
| Analyze | WSL `flutter analyze --no-pub` | Exit 0；0 error / 0 warning；515 info（既有风格项） |
| Flutter 全量 | WSL `flutter test --no-pub` | PASS：2950 passed / 15 skipped / 0 failed（2m56s；日志 `gates/fulltest2.log`） |
| JVM 单测 | WSL `gradle :app:testDebugUnitTest --no-daemon`（在 `android/`） | BUILD SUCCESSFUL；206 tests / 0 failures / 0 errors / 0 skipped（32 XML，1m59s）。**偏离**：上游新依赖 `flutter_open_chinese_convert` 的 buildscript 需 AGP 8.12.3 / Kotlin 2.1.0，`--offline` 缓存缺失失败，联网 Gradle 成功。 |
| Debug APK | `wsl_build_apk.sh /home/actions/r25-a25 /mnt/d/app/output/find-n2/20270101-r25/evidence/sync-a25.apk sync-a25.apk` | PASS：123.7s；142,427,342 B；SHA-256 `ef08fd82de6a1a41567a263032bcb9d0cd8ffab62d61463195eaff029a768d55` |

补充说明：
- WSL 树首次 `wsl_tree.sh` 的 `flutter pub get --offline` 因新依赖未缓存失败；对 `/home/actions/r25-a25` 一次性执行 `flutter pub get --enforce-lockfile` 联网拉取成功，后续以 `--no-pub` 运行。
- 全量首跑 31 个失败已全部定位并修复：23 个为 OpenCC MethodChannel 在 widget test 悬空（真实合并缺陷，`normalizeQuery` 改纯 Dart 表）；2 个为路由/审计契约（`FoldAware`、`ChatScreen` 注释）；6 个为上游宋本/金匮/方剂数据变化导致的固定断言/黄金夹具更新（含 1 个合并脚本误改已修正）。
- 基线对照：`0d389814` 上 `local_ai_interview_screen_test.dart` 103/103 通过，确证 merge 前无此失败。
- 同步分支 CI 以 GitHub 该 PR HEAD 实际运行为准；本台账不将本地结果外推为 CI/设备结果。
- Find N2 真机不在 Worker A 范围（DEVICE MISSING/UNKNOWN），未使用 adb。
- 未修改 `docs/ai-modernization-execution-ledger.md` 与两份并行协议；未修改 PR #922；未合并 master。

### 31.6 集成对账（r25 Integration，2027-01-02）

- 同步分支（PR #926，head `8c95707a`）经两次 merge 进入 r25 集成分支 `work/r25-integration-20270101`：`15d60245`（merge `d5c3cb99`）与 `05d4b65b`（merge `4f6c65b1`）；另 `8c95707a` 由集成方在同一同步分支追加（9 处上游旧品牌引用改「研纪」，修复 PR #926 品牌审计 CI；未改运行时代码）。
- 集成冲突裁决与同步分支差异（fork PR 分支 r21–r25 代码与新依赖叠加所致）：
  - `assets/shanghan/*.md` 30 个 + `assets/jingui/clause_*.md` 22 个：取上游宋本统一版最终态；fork r22 的 6 个 `clause_*_upstream.md` 作为历史资产保留在树中（未删除 r21/r22 成果）。
  - `assets/data/formulas.json`：以上游 314 条最终态（合并 14 同方重复条目 + 新增桂苓甘草龙骨牡蛎汤）为底，重放 fork 独有 22 处字段（别名/关键词/1 处解释）；上游已删 14 条 fork 无改动。
  - `classic_index.json.gz`（1735 条：讲稿 1314 + 古籍 421）与 `formula_index.json`（314 方 / 279 命中 / 708 条）由 `tool/build_classic_search_index.py`、`tool/build_formula_index.py` 按合并资产重建。
  - 集成侧追加产品修复 `88175a77`：`FormulaClassicContextService._loadCorpus` 改用 `FormulaMentionIndex` 预索引候选 + `_classicFormulaAliases`（宋本词序「麻黄细辛附子汤」），恢复同步后麻黄附子细辛汤/抵当丸等经典条文证据；不改变上游数据。
- PR #926 保持 OPEN（未合并 master）；其 CI on `8c95707a`：PR required gate / Flutter regression / Android arm64 / Branch validation ×2 / Fork license ×2 全 pass（push-run 的 heavy jobs 按规则 skipping）。
