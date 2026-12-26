# nihaixia-app 本地执行与工作区治理

本文件是仓库级 Claude Code 执行约束。它规范协作和本地存储，不改变产品架构、运行时行为、模型、数据库或数据契约。

## 0. 不可突破的边界

- 离线优先、学习研习定位；不得擅自改成诊疗软件或通用 Agent 平台。
- 必须遵守：
  - `docs/ai-local-cloud-model-development-plan.md`
  - `docs/ai-layered-runtime-architecture.md` §10.7
  - `docs/ai-capability-audit.md` §18
  - `docs/ai-modernization-execution-ledger.md` §151
- 这些文件定义架构、数据安全、功能边界和验收合同，不规定死板施工顺序。可以替换低效实现，但必须保持合同和兼容性。
- 真实运行结果优先于文档、测试文件存在或 CI 配置。状态只能使用 PASS / REJECT / MISSING / UNKNOWN；SKIPPED、NOT_APPLICABLE 不等于 PASS。
- 禁止未经授权清除 Token、E4B、EmbeddingGemma、生产数据库、ACTIVE generation、用户消息/会话、模型、密钥或签名材料。
- 禁止自动合并 master；PR 达到验收条件后等待人工合并授权。
- 禁止为追求速度放宽模型输出 schema、evidence 校验、失败状态或 no-replay 语义。

## 1. 唯一仓库与路径标准

固定路径如下，不得自行发明第二套 clone/worktree 根目录：

| 用途 | 唯一路径 |
|---|---|
| Canonical checkout（唯一主 clone） | `D:\app` |
| 所有临时 feature worktree | `D:\app-worktrees\<branch-slug>` |
| 长期验收证据、报告、APK、日志 | `D:\app\output\` |
| 本地构建缓存、包缓存、Claude 会话数据、临时文件 | `D:\app\output\cache\`、`D:\app\output\temp\` |

硬性规定：

1. 不得在 `D:\app\worktrees`、D 盘根目录、`D:\app-acceptance`、`D:\app-worktrees` 以外新建 clone/worktree。
2. 不得为只读 Agent 创建 clone 或 worktree。
3. 不得把代码、构建产物、临时文件、Claude Code 项目会话、项目专用缓存写入 C 盘。
4. 启动 Claude Code 前，将 `CLAUDE_CONFIG_DIR` 指向 D 盘的项目专用路径；将 `CLAUDE_CODE_TMPDIR`、`TEMP`、`TMP`、`GRADLE_USER_HOME`、`PUB_CACHE`、`ANDROID_USER_HOME` 指向 D 盘。Windows 下 Claude Code 会在 `CLAUDE_CODE_TMPDIR` 指定目录后自动追加 `\claude\`，因此该变量直接指向本轮 `$temp`，不得手动再追加一层 `claude`。`CLAUDE_CONFIG_DIR` 重定向 Claude 的设置/会话/插件目录，以及 `~/.claude.json` 和 `~/.claude/.credentials.json` 的存储位置；`.claude.json` 与 `.credentials.json` 都必须位于 `$CLAUDE_CONFIG_DIR` 根目录下。若无法确认配置生效，停止写操作并报告，禁止继续向 C 盘写入。
5. Claude Code 自身的配置、会话历史和插件需要迁移时，先复制并核验，再切换 `CLAUDE_CONFIG_DIR`；不得直接删除 C 盘旧目录。确认新路径正常使用且旧数据已完整迁移后，才可清理旧的项目专用副本。
6. Android SDK、JDK、Flutter SDK 等共享工具链若在 C 盘，不得直接删除或盲目迁移；先确认目录是否被其他项目共用。只迁移本项目专属文件和缓存。
7. `D:\app\output` 中的验收报告、基线、日志、APK、SHA-256 和必要取证必须保留，不得被临时清理脚本删除。

### 每次启动的 PowerShell 环境

先由执行者确认 D 盘容量充足，然后在启动 Claude Code 的同一 PowerShell 窗口执行：

```powershell
$ErrorActionPreference = "Stop"
$root = "D:\app"
$runId = Get-Date -Format "yyyyMMdd-HHmmss"
$cache = Join-Path $root "output\cache"
$temp = Join-Path $root "output\temp\$runId"
$claudeConfig = Join-Path $cache "claude"

New-Item -ItemType Directory -Force $cache, $temp, $claudeConfig | Out-Null

$env:CLAUDE_CONFIG_DIR = $claudeConfig
$env:CLAUDE_CODE_TMPDIR = $temp
$env:TEMP = $temp
$env:TMP = $temp
$env:GRADLE_USER_HOME = Join-Path $cache "gradle"
$env:PUB_CACHE = Join-Path $cache "pub"
$env:ANDROID_USER_HOME = Join-Path $cache "android-user"
$env:GRADLE_OPTS = "-Djava.io.tmpdir=$temp"

Set-Location $root

if ((git rev-parse --show-toplevel).Trim() -ne $root) {
    throw "Not in canonical checkout: $root"
}
```

若原有 Claude Code 配置仍在 C 盘，必须在所有旧 Claude 进程正常退出后再做最终同步：将 `%USERPROFILE%\.claude` 的内容复制到 `$claudeConfig`，将 `%USERPROFILE%\.claude.json` 复制到 `$claudeConfig\.claude.json`，将 `%USERPROFILE%\.claude\.credentials.json` 复制到 `$claudeConfig\.credentials.json`；保留文件属性并比较源/目标文件数和 SHA-256，不读取或输出凭据内容。目标目录 ACL 必须限制为当前用户、SYSTEM 和本机 Administrators；先检查继承 ACL，不得扩大其它账户的读取权限。当前运行中的会话文件先归档/同步，不得直接覆盖或删除。`D:\app\output\cache\.claude.json` 只是历史镜像副本，不能替代 `$claudeConfig\.claude.json`。启动全新会话时不得使用指向 C 盘旧 transcript 的 `--resume` 路径。交互会话中通过 `/status` 确认配置来源，并验证新会话记录写入 D 盘。

## 2. 主线基线与分支命名

每个任务批次只创建一个写入 worktree。命名规则：

- 远端/本地分支：`work/<短任务名>-YYYYMMDD`
- Worktree：`D:\app-worktrees\<短任务名>-YYYYMMDD`
- 同日同名任务确实需要第二轮时，先查重并使用 `-r2`、`-r3`，禁止随机产生大量 clone。
- 纯文档约束可使用 `docs/<短任务名>-YYYYMMDD`。

每次创建 worktree 前：

```powershell
Set-Location D:\app
git fetch origin --prune
$base = (git rev-parse origin/master).Trim()
git status --short
git worktree list --porcelain
git branch --merged origin/master
```

- 基线必须记录精确的 `origin/master` SHA。
- 若主 checkout 有用户未提交变更，禁止 checkout、reset、stash、clean 或覆盖主 checkout；从已验证 SHA 创建独立 worktree。
- 不允许把文档基线、旧 PR base 或上轮 SHA 当作当前基线。
- 一个批次只有一个集成 Owner / 唯一集成写入者。

创建 worktree：

```powershell
$branch = "work/<short-task>-YYYYMMDD"
$path = "D:\app-worktrees\<short-task>-YYYYMMDD"
if (Test-Path $path) { throw "Worktree path already exists: $path" }
if (git branch --list $branch) { throw "Branch already exists: $branch" }
git worktree add -b $branch $path origin/master
```

## 3. Agent 并行与文件所有权

并行的目标是减少交接，不是最大化 Agent 数量。

1. 一个任务批次最多一个可写集成 worktree；只读 Agent 共享同一批次的代码快照，不创建 clone。
2. 每个文件在一个批次内必须有唯一写入者。其他 Agent 可以审查、测试或给补丁建议，不得同时编辑同一文件。
3. 以下文件属于共享冲突区，默认由集成 Worker 独占写入：
   - `android/app/src/main/kotlin/com/nihaisha/nihaisha_app/MainActivity.kt`
   - `lib/screens/local_ai_interview_screen.dart`
   - `lib/services/reasoning_request_prompt_formatter.dart`
   - `.reuse/dep5`
   - `docs/fork-license-file-inventory.json`
   - 数据库 schema / migration 文件
   - 同一请求/响应 DTO、Provider、索引 generation 和失败语义的跨层合同文件
4. 独立 Worker 必须获得明确的文件白名单、输入/输出合同、验收测试和禁止触碰路径。
5. 同一批次中，共享文件冲突不得靠自动接受 ours/theirs、批量 cherry-pick 冲突策略或后期人工猜测解决。
6. 可独立工作流：只读源码审计、无共享文件的独立测试、文档核对、构建诊断。遇到 403/429/供应商延迟，按 2/4/8/16/30/60 秒退避；受阻 Agent 停止占用共享文件，其他无冲突任务继续。

## 4. 共享许可元数据：唯一 Owner

- `docs/fork-license-file-inventory.json` 承载路径状态、分类、许可表达式、rights status 和人工分类理由；它包含法律/来源判断，不得完全由文件名或 Git diff 猜测生成。
- `.reuse/dep5` 是 REUSE 路径/许可证覆盖元数据，必须与 Inventory 精确一致。
- 现有 `tool/check_fork_license_inventory.py` 是**校验器**：核对固定 upstream 基线、HEAD 变更路径、分类状态、删除路径、DEP5 覆盖、许可表达式和许可证副本。它不是生成器。
- 因此当前不得声称已有自动生成命令。每个功能 PR 的 Worker 不得各自修改这两份共享文件；由 Integration Worker 在完整批次结束后统一更新并运行校验。
- 任何未来的 DEP5 渲染器必须以人工审查过的 Inventory 为输入，确定性地生成 DEP5，并提供稳定排序、幂等性测试、缺失/重复路径测试和现有 checker 回归。不得自动推断/更改 classification、rights_status、license 或 reason。
- 禁止宽泛 Git 合并策略、忽略差异或自动选 ours/theirs。

集成阶段运行：

```powershell
python tool/check_fork_license_inventory.py
```

## 5. 验收、PR 与 CI

一个完整交付批次的顺序：

1. 精确 master 基线、任务依赖图和文件所有权。
2. 只运行与改动边界相关的定向测试，先缩短反馈周期。
3. 完成该批次全部改动后再运行静态分析、完整 Flutter 回归、Android/JVM 测试、许可校验。
4. 只在工作区 clean 且差异边界正确时 commit/push/开 PR。
5. GitHub CI 检查必须绑定当前 PR HEAD SHA；不得引用旧 SHA 的历史 PASS。
6. 五项 PR 门禁：Branch validation、Flutter regression、Android arm64/JVM、PR required gate、Fork License。每一项均需 SUCCESS；SKIPPED / NOT_APPLICABLE 不算 PASS。
7. CI 失败必须读取失败 Job/Step 日志，定位具体失败后才修复；禁止只凭 Run 标题猜原因。
8. PR 满足验收后等待人工合并授权；禁止 Claude Code 或远端 Worker 自动合并 master。
9. 合并后重新 fetch master，记录 merge commit SHA，并核查合并后 Push CI；Push 事件中被跳过的 PR-only gate 不计 PASS。
10. 设备要求只能以指定设备真实 TRACE 验收；模拟器、JVM、CI 不能替代 Find N2。

## 6. 分支、Worktree 和临时文件清理（每轮必做）

每次 Claude Code 运行都必须清理本轮临时文件；每个已合并本地分支必须清除。

### 安全删除条件

- 已合并分支：先确认分支 tip 是当前 `origin/master` 的祖先；然后确认对应 worktree 工作区 clean、无进程占用、无未跟踪用户数据，再移除 worktree 并用 `git branch -d` 删除分支。
- 已推送但 PR 尚未合并的分支：只有在工作区 clean、`HEAD` 与对应 `origin/<branch>` 完全一致、所有本地提交均已推送且该 worktree 不再活跃时，才允许删除本地 worktree/本地分支；远端 PR 和远端分支保留。
- 未推送提交、未提交改动、未知文件或不能证明已远端保存：禁止删除；先归档到 D 盘并校验。
- 不得使用 `git branch -D`、`git worktree remove --force`、`git clean -fdx`。
- 不得在主 checkout 上运行破坏性清理。
- 远端分支只在 PR 已合并或其差异已被明确替代、确认没有独有内容，并且记录处置理由后才能删除；未合并 PR 不自动关闭。

### 每轮清理命令

```powershell
Set-Location D:\app
git fetch origin --prune

# 输出所有链接 worktree 及本地已合并分支；逐项核验后执行，不得盲删。
git worktree list --porcelain
git branch --merged origin/master

# 对已合并且 clean 的目标 worktree：
git worktree remove <exact-clean-worktree-path>
git branch -d <exact-merged-local-branch>

# 只清除本轮唯一 temp 子目录；先确认本轮进程已经退出。
if ($temp -and $temp.StartsWith("D:\app\output\temp\") -and (Test-Path $temp)) {
    Remove-Item -LiteralPath $temp -Recurse -Force
}
```

构建缓存只清理确认属于本项目、可重新生成且没有活跃进程占用的目录。共享 Gradle、Flutter、Android SDK、JDK 缓存不得未经核对就删除。

## 7. C 盘迁移和清理规则

- 用户要求项目相关文件只保存在 D 盘。启动 Claude Code 前必须先设置 D 盘 `CLAUDE_CONFIG_DIR`、`CLAUDE_CODE_TMPDIR`、TEMP/TMP、Gradle、Pub 和 Android user cache 路径。
- 迁移前先对 C 盘项目专用数据做清单、大小、文件数、SHA-256；复制到 D 盘后做同样核验；验证新路径可用后再删除旧的项目专用副本。
- 不得删除整个 `%TEMP%`、`%USERPROFILE%\.gradle`、`%LOCALAPPDATA%`、Android SDK、Flutter SDK 或共享缓存。
- C 盘目录若可能被其他项目共用，先归类为 SHARED / UNKNOWN，不得删除。只迁移/清理可明确归属 nihaixia-app 的内容。
- 清理报告必须列出 C 盘每个迁移/删除路径、大小、校验结果及释放空间。没有本机文件系统访问权限时，状态必须是 MISSING，不能声称已清理。

## 8. 执行方式与最终报告

- 本地 Claude Code 是持续执行引擎：一次启动完成任务分析、分派、读码、实现、定向测试、修复、完整验收、PR 和本轮清理；不得每完成一个微任务就等待远端。
- 远端只在批次完成后审查架构、代码差异、许可证边界、CI 和集成，不负责每个微步骤的持续轮询。
- 启动先恢复已有任务/PR/CI，不重复创建已有工作。
- 任务阻塞时标记具体 blocker 和最优处置，继续无依赖任务；禁止为已在本地的模型重复跑无意义下载/代理网络测试。
- 每轮结束报告：master SHA、分支/worktree 清单、清理路径、D/C 空间变化、变更文件边界、测试命令和结果、PR/CI 的准确 HEAD SHA、设备 TRACE，以及 PASS/REJECT/MISSING/UNKNOWN。
- 没有输出证据的内容必须标 MISSING/UNKNOWN，不得推测完成。
