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


## 22. 2027-01-01/02 r25 上游 master 34 commits 真实 merge 同步

### 22.1 基线与提交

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

### 22.2 上游 34 个提交（全部为最终 HEAD 祖先，逐条 `git merge-base --is-ancestor` 通过 34/34）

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

### 22.3 22 个冲突文件及裁决依据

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

### 22.4 合并后数据完整性与质量检查

- 经典列表：`kShangHanLectures` 394、`kJinguiLectures` 433。
- 经典全文索引 `assets/guji/classic_index.json.gz`：1728 条 = shanghan 394 + jingui 433 + bencao 335 + neijing 73 + zhenjiu 72 + guji 421；引用的 asset 全部存在。
- 方剂预索引 `assets/data/formula_index.json`：279 个方剂条目；伤寒 seq 均在 0..393、金匮 seq 均在 0..432；`tool/build_formula_index.py --selfcheck` PASS。
- 本草讲稿 335 篇；`herbs.json` 466 味（上游新增石菖蒲（九节菖蒲））；讲稿反向索引 440 键全部命中本地药库。
- 医案表：上游简体化并删除占位行，fork 解析器仍得到 1256 条（seq 2..1257）。
- 上游删除 22 个金匮问答已合并文件 + `assets/shanghan/clause_000.md` + `test/formula_intro_test.dart`；无悬空引用（全量测试与索引校验通过）。
- 冲突解决文件抽查：formula_detail/herb_detail/markdown_doc 保留上下文 AI 与繁体显示；`pubspec.lock`/`pubspec.yaml` YAML 解析通过；`test/classic_lecture_assets_test.dart` 全部资产可加载。

### 22.5 门禁结果（最终分支 HEAD）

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
