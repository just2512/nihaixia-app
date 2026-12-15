# 研纪独立版本管理规范

> 状态：生效（版本源码候选已提交，正式 APK 未发布）
> 生效日期：2026-11-22
> 维护仓库：just2512/nihaixia-app

**当前项目版本**：`2.0.0+8054`  
**同 applicationId 已知最高 Android versionCode**：`8053`

本文件是研纪产品版本治理的权威规范。README、pubspec.yaml、App 更新日志与 CI guard 必须与本文件保持一致。

## 1. 版本体系

项目采用 SemVer 产品版本与独立 Android 构建号：

MAJOR.MINOR.PATCH+BUILD

- MAJOR.MINOR.PATCH 是研纪自己的产品版本，不跟随上游编号。
- BUILD 映射为 Android versionCode，必须严格单调递增。
- pubspec.yaml 是唯一可编辑版本来源；Gradle 只读取 Flutter 提供的 versionName/versionCode，不得另设第二套版本变量。
- 1.11.x 及更早编号保留为历史版本，不再继续该序列。

**2.0.0 是研纪首个独立主版本基线**，标志独立产品版本序列开始，不表示本版本 APK 已发布或设备升级已通过。

## 2. 产品版本递增规则

| 级别 | 递增条件 | 典型变更 |
|---|---|---|
| MAJOR | 产品定位、关键架构、核心数据契约或兼容边界发生重大变化 | 产品代际切换、关键流程重构、需明确迁移策略的不兼容变化 |
| MINOR | 在现有产品边界内增加向后兼容的重要能力 | 新学习模块、独立业务能力、主要工作流 |
| PATCH | 不改变既有产品契约的修复或小幅改进 | Bug 修复、稳定性、性能、兼容性、局部 UI 修订 |

版本级别由本项目实际交付决定，不由上游发布节奏、日期、提交数量或分支 ahead/behind 数量决定。普通提交不要求逐次 bump；形成新可交付版本时才按本规范更新。

## 3. Android 构建号与共享 applicationId

1. pubspec.yaml 中的 +BUILD 映射到 Android versionCode；MAJOR.MINOR.PATCH 映射到 versionName。
2. 本仓库当前应用版本为 2.0.0+8054。已核验上游 jangviktor-web/nihaixia-app 的历史 pubspec.yaml 仍为 1.11.34+8047。
3. 本仓库和上游使用相同 Android applicationId：com.nihaisha.nihaisha_app。Find N2 已有实机记录确认当前安装版本为 2.0.0+8053，因此下一次非破坏性验收构建使用 2.0.0+8054，构建号严格高于已知最高值 8053。设备实际安装版本仍须在构建前只读复核。
4. 该上限是已核验代码版本源及本轮 Find N2 实机报告的保守基线，不等同于对所有历史分发包的完整盘点。**Find N2 当前安装包的实际 versionCode 必须在本地重新读取**；若设备值不低于 8054，不得安装本版本，须先重新评估构建号。
5. versionCode 更高只是安装升级的必要条件之一；覆盖安装还要求签名证书兼容。不得更换原签名密钥、applicationId、数据目录或数据库身份来绕过系统校验。
6. 本版本不改变 applicationId、既有签名配置、数据库 schema、持久化目录或用户数据。

上游版本源证据：[jangviktor-web/nihaixia-app pubspec.yaml @ 92ef759](https://github.com/jangviktor-web/nihaixia-app/blob/92ef759bd217a9433308a9c47d3c56a59ef2f2e7/pubspec.yaml)。

## 4. 唯一来源与自动校验

- pubspec.yaml 是唯一可编辑版本来源。
- README 的“当前源码版本”和“当前仓库版本”、本规范中的当前项目版本必须逐字匹配 pubspec。
- tool/check_version_source.sh 检查上述三处版本一致，并阻止 Android build number 不高于本规范登记的共享 applicationId 已知上限。
- Flutter CI 的版本源步骤必须执行该脚本；测试需覆盖正常一致、README 漂移、规范漂移和版本码不高于上限等条件。
- 不得只改 README、应用内 changelog 或 Gradle 单独制造版本号。

## 5. 本地发布与上游隔离

- 正式 APK 只能由维护者在本地使用设备当前安装包对应的原签名密钥构建、签名和验收后本地或私下交付。
- 不推送发行 Tag，不创建 GitHub Release，不上传正式签名 APK 或 keystore；GitHub Actions 只运行源码回归、Android Debug ABI / Manifest / Native 单测及 Release 签名缺失负向门禁。
- 上游版本、Tag、Release、APK 和 changelog 不构成本项目版本或发行依据。上游代码仅在明确提出需求时手动评估和小批量引入。
- 不恢复 App 启动时查询上游 Release、提示安装上游 APK 或下载上游更新的逻辑。

## 6. 历史与发布状态

- 旧 1.11.x 及更早记录保留，不改写历史记录，不再用于当前版本递增。
- assets/data/changelog.json 按产品版本倒序；新版本须排在历史版本之前。
- 2.0.0+8054 当前状态为 PREPARATION / NOT RELEASED。版本源、CI 或版本码门禁通过都不表示已生成正式 APK。
- 正式交付前仍须本地验证原签名证书、目标设备实际 versionCode、applicationId、APK SHA-256、adb install -r 和用户数据保留；证据不足时保持 UNKNOWN / LOCAL ONLY。

## 7. 变更控制

重置 Android 构建号、变更 applicationId、替换签名身份或数据目录、恢复在线 APK 发布、改用其他版本源，均属于独立高风险变更，须单独评估兼容与数据迁移，不得混入普通版本 bump。


## 8. 2026-12-14 Find N2 8051 实机基线与 8052 无损升级

- Find N2（设备序列标识由本地记录为 `b2b45b8f`，型号 PGU110）当前安装版本为 `2.0.0+8051`。用户提供的设备实测报告：安装包 SHA-256 `1975e99d3919e838792c41caca061e05cfa7f9df0be77600f803f16f7a999f9a`；signer SHA-256 `c49d9270147c00f1ed48fd6a3d50a31786126b1d62e134188706950a6f70507d`。该 APK 为 PR #888 分支 `fix/about-logo-transparent-8052`、HEAD `21d3905e7065bfa0721fe113c957ad0fdfd2d6d6` 构建，并已在设备上逐字节回拉验证。
- 设备报告确认：只执行 `adb install -r`，未卸载、未清数据、未更换 signer；About Logo 浅色/深色真实 Alpha 显示 PASS，About 页面背景浅/深色 PASS；专业版授权有效，Token 区域隐藏（Token 键盘项 NOT_APPLICABLE）；ACTIVE generation `local-embedding-1796989903301446` / 6801 vectors 未改变。
- 下一次无损验收构建必须提升为 `2.0.0+8052`。必须从 #888 已合并的最新 master、并在 #889 Markdown/静默索引修复通过最终 HEAD CI 并合入后构建；正式 APK 仍须由本地原签名材料构建，Actions ABI 验证 APK 不可安装。
- 构建前重新只读核验设备实际 versionCode、applicationId、signer、Token、E4B/EmbeddingGemma 文件身份；只在设备 versionCode < 8052、signer 与本机原签名一致、当前 master Push Flutter/Android/Fork License 均 SUCCESS 时才执行 `adb install -r`。不得同号覆盖、降级、卸载、清数据或删除 ACTIVE=6801。
- 8051 实机报告没有覆盖 D3 结构化文本/图片/音频回复验收、索引耗时/峰值内存/温度、自然 BUILDING 的 force-stop 断点续建或 Cloud 生成 + Local Embedding；这些项保持 MISSING/UNKNOWN，不能由 About 页验收升级状态。


## 9. 2026-12-14 Find N2 8052 安装基线与 8053 音频修复复测版本

- **当前设备基线：** 用户提供的 Find N2 PGU110 报告确认设备已原位安装 `2.0.0+8052` / versionCode 8052；APK SHA-256 `8a87b17c50a8e3a559a3b2c3a518619a5c868fbd0dea22297d6e41fabd37a641`，signer SHA-256 `c49d9270147c00f1ed48fd6a3d50a31786126b1d62e134188706950a6f70507d`。Token、E4B、EmbeddingGemma 和 ACTIVE=6801 保持不变。
- **下一版本：** 只将唯一版本源从 `2.0.0+8052` 提升到 `2.0.0+8053`；versionName、applicationId、签名、数据库 schema、AI 权益、模型和运行时均不变。该版本为 PREPARATION / NOT RELEASED，不代表 APK 已构建或安装。
- **设备安装门槛：** PR #893 音频修复必须先在精确 HEAD 通过 Branch validation、Flutter regression、Android arm64/JVM、PR required gate、Fork License，合并后还必须确认最新 master Push Flutter、Android arm64/JVM、Fork License 均 SUCCESS。然后从该最终 master 用本机原 Debug signer/生产 Key Ring 构建 8053；核实 package、SHA、证书和 ABI 后，才可 `adb install -r`。
- **禁止事项：** 不卸载、不清数据、不换签、不重导 Token/模型、不删除 ACTIVE generation，不安装 Actions ABI 验证 APK。
- **8053 音频复测：** 使用明确合成语句“ 一二三四五，今天天气晴朗 ”录音，确认 transcriptDraft 与实际音频逐字一致，且不复读上轮对话；必须同时通过完整 V1 Codec/Adapter、正常展示与历史持久化。结构化 JSON 成功不等于 ASR 成功。
- **其他设备缺口：** D5 校准性能/峰值内存、D6 自然 BUILDING/断点续建、接近 4096 长上下文、Cloud 生成 + Local Embedding 仍单独按真实证据验收，不因 8053 音频复测自动升级状态。


## 10. 2026-12-15 Find N2 8053 已安装与 8054 文字对话验收版本

- 当前设备基线：用户提供的 Find N2 PGU110 实测确认 2.0.0+8053 / versionCode 8053；APK SHA-256 00a6388690485c6105cbbfcc2df7013b2479e110a9c4d301a9aa38851a852c74；signer SHA-256 c49d9270147c00f1ed48fd6a3d50a31786126b1d62e134188706950a6f70507d。覆盖安装与 Token/模型/ACTIVE 保全据报告 PASS。
- 下一版本：只将唯一版本源提升到 2.0.0+8054。versionName、applicationId、签名、数据库 schema、AI 权益、固定模型与运行时均不变。该版本为 PREPARATION / NOT RELEASED。
- 交付范围：Assistant 对话输入统一为文字；移除对话页麦克风、录音状态、录音临时文件与 Cloud Audio 输入派发；保留文字对话、现有图片附件、历史记录和兼容数据读取。不得扩大到其它页面、媒体播放、文件内容或非 Assistant 音频能力。
- 安装门槛：文字输入修复 PR 精确 HEAD 五项门禁全部 SUCCESS 并合并后，确认最终 master Push Flutter、Android arm64/JVM、Fork License 全部 SUCCESS。构建前只读复核设备 versionCode=8053、applicationId、原 Debug signer、Token、E4B/EmbeddingGemma 与 ACTIVE generation；构建后核验 8054 APK SHA、签名与 arm64-v8a，只允许 adb install -r。
- 禁止事项：不卸载、不清数据、不更换签名、不重新导入模型/Token、不删除 ACTIVE generation，不安装 Actions ABI 验证 APK。
- 音频边界：8053 音频理解 REJECT；用户明确决定关闭 AI 助手录音问答并统一文字输入。不能将语音识别失败改写为 PASS，也不继续投入 ASR 提示词调优。
- 性能边界：用户报告每轮等待约 75 秒；8053 报告显示实际运行 CPU，但未提供 preferredBackend / backendFallbackReason 与分阶段耗时。全量索引在回答结束后异步启动，不应直接归因于当前轮等待。性能优化先采集本地 TRACE 并比较现有 GPU/CPU 路径；不得降低模型、输出、证据或结构化校验标准。