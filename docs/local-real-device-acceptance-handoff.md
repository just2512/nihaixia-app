
> **文档版本：** 2.5  
> **编制日期：** 2026-12-15  
> **执行地点：** 本地 Windows + OPPO Find N2（PGU110）  
> **当前状态：** **REMOTE CODE: #893/#895/#896 MERGED; master@2cce23f4e7d176d63da3bc7247cabf5a6f17c859 at last verified baseline; Find N2 2.0.0+8053 no-loss install and data preservation PASS; voice answer accuracy REJECT; user decision: Assistant chat is text-only, recording/microphone/Cloud Audio input disabled, image input retained; next no-loss build 2.0.0+8054 PREPARATION; latency ~75s remains to be measured by stage/backend TRACE; index continuation D6 MISSING, D5 UNKNOWN, Cloud+Local Embedding MISSING**
> **目标：** 汇总远端交付后的唯一设备验收入口。本文件是本地执行交接，不是修复任务，也不是实机通过报告。

---

## 1. 当前交接基线

本文件编制时核对到的仓库状态如下：

| 项目 | 当前核对值 | 执行要求 |
|---|---|---|
| 仓库 | **just2512/nihaixia-app** | 只从最新 master 构建 |
| 构建基线 | **PR #893、#895、#896 已合并；文字输入修复 PR 尚待合并** | 构建前重新读取最新 `origin/master` SHA；只从该 SHA 构建。文字输入修复 PR 合并后，该 SHA 对应 Push Flutter、Android arm64/JVM、Fork License 必须全部 SUCCESS。不得从 PR HEAD、旧 SHA 或 CI ABI 验证 APK 构建安装包 |
| 当前设备安装版本 | **2.0.0+8053** | 用户提供的 Find N2 实测：设备 b2b45b8f / PGU110；APK SHA-256 `00a6388690485c6105cbbfcc2df7013b2479e110a9c4d301a9aa38851a852c74`；signer SHA-256 `c49d9270147c00f1ed48fd6a3d50a31786126b1d62e134188706950a6f70507d`；8053 本地构建和安装后设备回拉 SHA 逐字节一致。构建前仍须重新只读核验设备版本、signer、Token 与模型 SHA |
| 下一次 Release 构建版本 | **2.0.0+8054** | 当前设备已安装 8053；只递增 build number。文字输入修复 PR 合并且最终 master Push Flutter / Android arm64-JVM / Fork License 全部 SUCCESS 后，使用设备现有 Debug signer 本地构建 8054。禁止同号覆盖、降级、卸载或清数据 |
| Android applicationId | **com.nihaisha.nihaisha_app** | 不得修改 |
| 产品显示名称 | **研纪** | 桌面、应用信息、最近任务和 App 内关于页均应一致 |
| 本地模型 | Gemma 4 E4B IT | 不打包进 APK，单独下载、校验和导入 |
| 本地知识库 Embedding | **EmbeddingGemma 2 Text 270M**；revision `8c9f652b5233a80313d5c848f3656e492cf0397f`；164,626,432 bytes；SHA-256 `2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb`；512 Token / 768 维 / L2 / batch=1 | **仅 Pro `ai_access` 且 AI 总开关开启时由 App 在首次知识检索时自动下载、验证、原子安装和绑定；用户不导入、不选择、不填写 Token 参数** |
| 模型文件长度 | **3,659,530,240 bytes** | 必须完全一致 |
| 模型 SHA-256 | **0b2a8980ce155fd97673d8e820b4d29d9c7d99b8fa6806f425d969b145bd52e0** | 必须逐字符一致 |
| LiteRT-LM | **0.18.0** | 以当前锁定依赖为准 |

**重要：** 本文件是唯一设备验收交接入口。旧的 `find-n2-e4b-local-handover.md` 与 PR #576 临时交接单已合并到本文件并撤销独立入口。执行时重新同步最新 `master`，记录 commit、CI、版本和 APK 元数据；不要沿用任何历史 SHA。

当前主线已经按专业版架构 v1.3 完成云端落地：App 运行时只有一个 ai_access 权益，Native Gate 统一控制所有 LiteRT 模型加载和推理；HeadlessToolDispatcher 保留执行计划/能力映射/结果校验，ContextResolutionGateway 保留来源引用/锚点完整性校验，两者均不承担独立收费判断。协议 v1 历史 AI Feature 兼容映射为同一 aiAccess，协议 v2 只使用 ai_access。App 永久 Token 不等同于 Fork 源代码商业许可。上述为代码与 CI 结论，不证明 Find N2 上的 Keystore、Token 正向激活、Native Gate 实际行为或 GPU/CPU 推理已经通过。

## 2. 执行前准备

### 2.1 必备条件

- OPPO Find N2 真机，USB 调试已授权；记录设备实际型号，不根据旧文档中的型号拼写推断。
- Windows PowerShell、Android SDK Platform Tools（adb）、apksigner、apkanalyzer、Flutter SDK。
- 当前仓库完整检出，能读取最新 master。
- 本机已有原始 Release 签名文件：android/key.properties 和对应 keystore。两者只保存在本机。
- 若执行 E4B：准备足够存储空间及正确的模型文件。
- 若执行正式授权正向场景：准备由当前生产发行者信任链签发、且绑定本设备的合法测试 Token。没有生产 Key Ring 或合法 Token 时，正向授权场景记 BLOCKED / MISSING，不得把测试发行者密钥塞入 Release 包。

### 2.2 只读采集设备信息

在仓库根目录执行：

~~~powershell
adb devices -l
adb shell getprop ro.product.model
adb shell getprop ro.build.version.release
adb shell getprop ro.build.version.sdk
adb shell getprop ro.build.display.id
adb shell wm size
adb shell wm density
adb shell settings get system font_scale
adb shell pm path com.nihaisha.nihaisha_app
~~~

另在 ColorOS「关于本机」记录 ColorOS 版本、显示大小、系统字号、桌面主题图标设置。保存不含个人账号信息的设备信息截图。

建立本轮独立证据目录：

~~~powershell
$runId = Get-Date -Format "yyyyMMdd-HHmmss"
$outDir = ".\output\find-n2\$runId"
New-Item -ItemType Directory -Force -Path "$outDir\screenshots" | Out-Null
New-Item -ItemType Directory -Force -Path "$outDir\logs" | Out-Null
~~~

不要覆盖上轮证据目录。

## 3. 旧包基线、签名与无损覆盖升级

### 3.1 提取旧安装信息

先确认设备原本安装的是本项目应用。保存设备上实际安装的 APK，并提取包名、版本和签名：

~~~powershell
$pkg = "com.nihaisha.nihaisha_app"
$oldPathLine = adb shell pm path $pkg | Select-Object -First 1
if (-not $oldPathLine) { throw "设备上未发现旧版安装；不要将清洁安装冒充覆盖升级验收。" }
$oldApkPath = ($oldPathLine -replace '^package:', '').Trim()
adb pull $oldApkPath "$outDir\installed-before.apk"
apksigner verify --verbose --print-certs "$outDir\installed-before.apk"
apkanalyzer manifest application-id "$outDir\installed-before.apk"
apkanalyzer manifest version-code "$outDir\installed-before.apk"
apkanalyzer manifest version-name "$outDir\installed-before.apk"
Get-FileHash "$outDir\installed-before.apk" -Algorithm SHA256
~~~

将旧包的 applicationId、versionCode、versionName、完整 signer certificate SHA-256 和 APK SHA-256 写入 build-metadata.json。同时记录升级前收藏、诊断历史、命盘、助手会话、设置和模型状态的数量或合成样本标识；不得写入真实病历或个人资料。

### 3.2 本地构建与安装前检查

先刷新仓库并锁定当前构建基线：

~~~powershell
git fetch origin
git checkout master
git pull --ff-only origin master
git rev-parse HEAD
git show -s --format=fuller HEAD
~~~

Release 必须使用原签名。缺少 android/key.properties 或原 keystore 时停止，不允许回退到 Debug 签名。

~~~powershell
$ErrorActionPreference = "Stop"
if (-not (Test-Path ".\android\key.properties")) {
  throw "缺少本地原签名配置；停止 Release 构建。"
}
flutter pub get --enforce-lockfile
if ($LASTEXITCODE -ne 0) { throw "flutter pub get failed" }
flutter analyze --no-pub --no-fatal-infos
if ($LASTEXITCODE -ne 0) { throw "flutter analyze failed" }
flutter test --no-pub
if ($LASTEXITCODE -ne 0) { throw "flutter test failed" }
flutter build apk --release
if ($LASTEXITCODE -ne 0) { throw "Release build failed" }

$apk = ".\build\app\outputs\flutter-apk\app-arm64-v8a-release.apk"
if (-not (Test-Path $apk)) {
  throw "未找到预期 arm64 Release APK；先检查构建输出，不要猜测或安装其他 APK。"
}
apksigner verify --verbose --print-certs $apk
apkanalyzer manifest application-id $apk
apkanalyzer manifest version-code $apk
apkanalyzer manifest version-name $apk
Get-FileHash $apk -Algorithm SHA256
~~~

安装前必须同时满足：

1. 新旧 applicationId 完全一致，为 com.nihaisha.nihaisha_app。
2. 新 versionCode 严格大于设备当前版本；本轮源码声明版本为 2.0.0+8054。设备当前实测安装版本为 2.0.0+8053（§34）；本轮构建前仍须通过只读预检重新读取设备 versionCode，只有低于 8054 才可覆盖升级。
3. 新旧 signer certificate SHA-256 完全一致，或有 Android 平台认可的 signing lineage 证据。
4. apksigner verify 成功，APK 含 arm64-v8a。
5. 已记录本轮 git commit、APK SHA-256、证书 SHA-256、版本、包名和 ABI。

**任何一项不满足都判 BLOCKED，不得安装。**

### 3.2.1 当前已安装包为 Debug 签名时的无损覆盖路径

§34 记录的最新实机无损验收版本为 versionCode=8053；本轮实际安装版本仍须在构建前重新读取。历史已知 Android Debug signer SHA-256：
`c49d9270147c00f1ed48fd6a3d50a31786126b1d62e134188706950a6f70507d`。
已知原 Release keystore（`D:\release-key.jks`）证书为 `ddbd2628…`，与当前安装包不同，**本轮禁止用 Release 签名 APK 覆盖当前 Debug 包**。

本路径只用于当前 Debug 安装的无损验证，不替代正式 Release 发行：

1. 用 `keytool` 读取**本次实际 Flutter/Gradle 构建环境**正在使用的标准 Debug keystore 证书 SHA-256；Windows PowerShell 通常为 `$env:USERPROFILE\.android\debug.keystore`。如果 Claude Code 在 WSL 中执行构建，则必须检查该 WSL 用户的 `$HOME/.android/debug.keystore`，不能检查 Windows keystore 却用 WSL 另一把密钥构建。指纹必须与设备当前已安装包的 `c49d9270147c00f1ed48fd6a3d50a31786126b1d62e134188706950a6f70507d` 完全一致。若不一致，只能定位此前已存在且证书匹配的 Debug keystore；不得新建密钥、切换签名或卸载应用。
2. 只从本机既有发行配置读取 `YANJI_LICENSE_KEY_RING` 公钥 JSON。校验其 `keys` schema、至少一个 `active`/`standby` issuer、每个 Ed25519 公钥解码长度为 32 bytes、无 `test-*` issuer。不得打印或提交 Key Ring 原文；不得使用旧环境变量名、测试公钥、临时生成的公钥或发行私钥。
3. 构建前必须确认已有激活 Token 文件仍存在，并确认其 issuer 在将注入的正式 Key Ring 中；同时记录 E4B 与 EmbeddingGemma 已安装资产的路径标识、长度和 SHA-256。此步骤只读，不删除、不重新导入、不覆盖模型资产。
4. 清除 `ORG_GRADLE_PROJECT_localDebugUsesReleaseSigning`，不得设置为 `true`。该属性会把 Debug 构建改用 Release keystore，证书与当前设备不匹配。
5. 仅在最新 master Push Flutter/Android CI 均 SUCCESS、Debug signer 与设备证书匹配、正式 Key Ring 可用后，运行以下本地构建：

```powershell
$ErrorActionPreference = 'Stop'
$pkg = 'com.nihaisha.nihaisha_app'
$expectedSigner = 'c49d9270147c00f1ed48fd6a3d50a31786126b1d62e134188706950a6f70507d'
$debugKeystore = Join-Path $env:USERPROFILE '.android\debug.keystore'
if (-not (Test-Path $debugKeystore)) { throw 'Default Debug keystore is missing; do not generate a replacement.' }
$keytool = & keytool -list -v -keystore $debugKeystore -alias androiddebugkey -storepass android -keypass android 2>&1
$debugFingerprintLine = $keytool | Select-String -Pattern 'SHA256:\s*([0-9A-Fa-f:]+)' | Select-Object -First 1
if (-not $debugFingerprintLine) { throw 'Cannot read Debug keystore certificate fingerprint.' }
$debugFingerprint = ([regex]::Match($debugFingerprintLine.Line, 'SHA256:\s*([0-9A-Fa-f:]+)').Groups[1].Value -replace ':','').ToLowerInvariant()
if ($debugFingerprint -ne $expectedSigner) { throw 'Local Debug keystore does not match the installed package. Stop without building or installing.' }

$ring = [Environment]::GetEnvironmentVariable('YANJI_LICENSE_KEY_RING', 'Process')
if ([string]::IsNullOrWhiteSpace($ring)) { $ring = [Environment]::GetEnvironmentVariable('YANJI_LICENSE_KEY_RING', 'User') }
if ([string]::IsNullOrWhiteSpace($ring)) { $ring = [Environment]::GetEnvironmentVariable('YANJI_LICENSE_KEY_RING', 'Machine') }
if ([string]::IsNullOrWhiteSpace($ring)) { throw 'Existing production YANJI_LICENSE_KEY_RING is unavailable. Do not build with an empty/test ring.' }
$ringObject = $ring | ConvertFrom-Json
if ($ringObject.PSObject.Properties.Name.Count -ne 1 -or $null -eq $ringObject.keys) { throw 'Invalid production Key Ring schema.' }
$validIssuers = @($ringObject.keys | Where-Object { $_.status -in @('active','standby') -and $_.key_id -notmatch '^test-' })
if ($validIssuers.Count -lt 1) { throw 'No active/standby production issuer exists in Key Ring.' }
foreach ($entry in $ringObject.keys) {
  if ($entry.key_id -match '^test-' -or $entry.public_key_base64url.Length -ne 43) { throw 'Invalid or test issuer in Key Ring.' }
  $b64 = $entry.public_key_base64url.Replace('-','+').Replace('_','/')
  $b64 += '=' * ((4 - ($b64.Length % 4)) % 4)
  if ([Convert]::FromBase64String($b64).Length -ne 32) { throw 'Issuer public key is not 32 bytes.' }
}

Remove-Item Env:ORG_GRADLE_PROJECT_localDebugUsesReleaseSigning -ErrorAction SilentlyContinue
$env:ORG_GRADLE_PROJECT_ciArm64Only = 'true'
try {
  flutter pub get --enforce-lockfile
  if ($LASTEXITCODE -ne 0) { throw 'Dependency resolution failed.' }
  flutter build apk --debug --no-pub --target-platform android-arm64 "--dart-define=YANJI_LICENSE_KEY_RING=$ring"
  if ($LASTEXITCODE -ne 0) { throw 'Debug-signed production-Key-Ring build failed.' }
} finally {
  Remove-Item Env:ORG_GRADLE_PROJECT_ciArm64Only -ErrorAction SilentlyContinue
}

$apk = '.\build\app\outputs\flutter-apk\app-debug.apk'
if (-not (Test-Path $apk)) { throw 'Expected local arm64 Debug APK is missing.' }
apksigner verify --verbose --print-certs $apk
apkanalyzer manifest application-id $apk
apkanalyzer manifest version-code $apk
Get-FileHash $apk -Algorithm SHA256
```

构建产物证书必须再次与设备 `c49d…` 一致，applicationId 必须为 `com.nihaisha.nihaisha_app`，versionCode 必须为 `8054`，ABI 必须包含 `arm64-v8a`。同时确认编译注入的 Key Ring 与当前激活 Token issuer 匹配。以上全部 PASS 后才可 `adb install -r $apk`。该路径不使用 Release signer，不启用 `localDebugUsesReleaseSigning`，不改变生产代码、授权门禁或数据库；它也不代表正式 Release 已可发布。

若标准 Debug keystore 或正式 Key Ring 不匹配/缺失，状态记 BLOCKED，保留当前安装及其 Token/模型/数据（最近一次记录为 8053，必须现场复核）；不得卸载、清数据、生成新签名或导入测试模型/Token。

### 3.3 覆盖安装

全部门槛通过后执行：

~~~powershell
adb install -r $apk
~~~

**严禁：**
- adb uninstall com.nihaisha.nihaisha_app；
- adb shell pm clear com.nihaisha.nihaisha_app；
- 在系统设置中清除应用数据/存储；
- 删除数据库、应用私有目录或模型文件来绕过升级失败；
- 使用 CI Debug APK 覆盖保留旧数据的安装。

安装失败时保留旧 App、数据和日志；根据证书、版本码或 ABI 原因排查。不得通过卸载重装把失败改成通过。

### 3.4 升级后数据核对

升级后依次检查旧有收藏、诊断历史、命盘、助手历史会话、主题/字号/默认设置及模型状态；每类至少核对一条可辨认的合成或非敏感样本。再新增一条测试记录，强制停止 App 后重启，确认旧记录和新记录都能读取。

通过条件：旧数据未重置、内容可打开、新数据能持久化、App 冷启动正常。任何缺失或迁移异常均为 FAIL，不得清库后重测并覆盖原失败记录。

## 4. 品牌、图标与 Find N2 折叠屏验收

### 4.1 品牌一致性

- 桌面名称、应用抽屉、Android 应用信息、最近任务、App 内关于页均显示 **研纪**。
- applicationId、Android namespace、Dart package、数据目录和模型路径保持兼容；更名不等于修改技术身份。
- Launcher 图标在主屏、应用抽屉和最近任务中一致；圆形/圆角方形遮罩下主体不裁切；浅色、深色桌面背景下均清晰。
- 当前颜色唯一规范为 docs/yanji-visual-design-system.md v1.5（2026-11-24）：品牌浅色主色 #D71019，深色主色 #FF5B62；图标资源以 lib/theme/yanji_palette.dart 与 test/yanji_android_icon_resource_test.dart 的一致性约束为准。
- **不得采用旧专项文档中已过时的松墨绿 #43594D / 灰绿 #E7E9E4 作为现行品牌验收基准。** 旧文档现已加注规范更新说明。
- 浅色/深色 App 主题分别查看主要页面、导航、输入框、链接、状态徽标和风险提示。颜色之外还必须保留文本/图标/结构区分，不能仅凭颜色判断状态。

### 4.2 姿态与字号矩阵

以下姿态必须分别留证，不得以某一姿态的 PASS 代替其他姿态：

| 场景 | 设备状态 | 重点检查 |
|---|---|---|
| 外屏 | 折叠、竖屏 | 底部导航、单列内容、输入区、键盘和底部安全区 |
| 内屏 flat | 完全展开 | NavigationRail、主内容可用宽度、排盘/图表、列表/详情和弹窗 |
| 半折叠 | 桌面/半开姿态 | 内容是否避开物理铰链，路由/弹窗是否锚定来源屏区 |
| 横屏/分屏 | 系统支持时 | 内容可滚动、控件可触达、无异常裁切 |

每种适用姿态分别测试系统字号 100% / 150% / 200%。同时覆盖：键盘弹出/收起、日期/时间选择器、普通对话框、底部弹层、系统返回、相机、系统文件选择器、外屏与内屏切换、锁屏/解锁和 App 前后台切换。

**必须使用真实窗口指标：**

~~~powershell
.\tool\capture_find_n2_metrics.ps1
~~~

按工具提示依次切换外屏、内屏 flat、半折叠，弹出键盘并打开相机/文件选择器；按 Ctrl+C 结束。保存 [WINDOW_METRICS] 日志，并将每张截图与 sizeDp、DPR、displayFeatures、viewInsets 对应。

通过条件：无黑边/白屏、横向溢出、控件跨越铰链、文字裁切、输入区被键盘遮挡、折叠切换导致草稿/当前 Tab 无故丢失、系统选择器无法返回或结果无法回传。

## 5. E4B 本地 AI 实机验收

完整模型配置和操作细节以 docs/local-ai-e4b.md、docs/find-n2-local-ai-acceptance-checklist.md、docs/find-n2-ai-trace-acceptance-plan.md 为准。本节是本轮最低执行摘要。当前 Native `LocalAiModelStatus` 已提供 `conversationKvCacheTokens` / `conversationKvCacheObservationStatus` 与 `modelMaxContextTokens` / `modelMaxContextTokensObservationStatus`；这些是运行态只读观测，不是 App 可用输入预算。当前 `conversationKvCacheBudgetStatus` 为 `NOT_CONFIGURED_DEVICE_CALIBRATION_REQUIRED`，设备测试不得将观测值自行解释为剩余 Token 数或可用上下文预算。

### 5.1 模型完整性与离线

- 文件名：gemma-4-E4B-it.litertlm。
- 文件长度：3,659,530,240 bytes。
- SHA-256：0b2a8980ce155fd97673d8e820b4d29d9c7d99b8fa6806f425d969b145bd52e0。
- 模型下载到本地后先校验哈希，再从 App 文件选择器导入；不得将模型二进制提交仓库或放入 APK。
- 开启飞行模式并确认 Wi-Fi、移动数据均关闭；本地加载和文字推理不得依赖模型服务器。

### 5.2 GPU / CPU 多轮

GPU、CPU 必须分开建立会话与记录。每组要求：

- 由 App 设置中分别选择 GPU / CPU；每次加载后记录 Native 返回的**实际 backend**。
- 每个实际 backend 至少连续完成 20 轮文字问答；覆盖上下文追问、实体回指、无检索命中、澄清、工具结果解释。
- 中间重置会话后再完成至少 3 轮，确认旧上下文不串入。
- GPU 若实际回退 CPU，该组按 CPU 记录，不计入 GPU 轮数。
- 记录首次加载时间、每轮耗时、空回复、崩溃、state:7、温度/降频和可观测内存情况；同时记录 Native 返回的 `conversationKvCacheTokens`、`conversationKvCacheObservationStatus`、`modelMaxContextTokens`、`modelMaxContextTokensObservationStatus` 与 `conversationKvCacheBudgetStatus`。若观测状态为 UNKNOWN，保留 UNKNOWN 并附错误码/脱敏日志，不猜测根因；即使两项观测均有值，也不得把它们当成 App 可用输入预算。

### 5.3 图片、语音与恢复

- GPU、CPU 两个实际 backend 分别测试图片和语音输入；同时检查取消、权限拒绝、文件无效和尺寸/时长边界。
- 至少完成 5 轮后执行 Activity recreation，再执行 adb shell am force-stop com.nihaisha.nihaisha_app，重新启动并核对会话恢复。
- 对比 UI 时间线、SQLite transcript、Native completed-turn history；未完成轮次不能伪装成成功消息。
- 执行 App 内“清除全部 AI 数据”时，只验证该功能定义的 AI 数据范围：AI 会话、任务、附件/缓存和 TRACE 应按合同清除；收藏、诊断历史、命盘、设置和模型文件按既有合同保留。
- 不要通过 Android 系统“清除应用数据”代替 AI 数据清理验收。

### 5.4 TRACE

需要 Debug-only TRACE 时，按本文件 §14.3 的本地签名流程执行：
- 本机使用原 Release 签名，显式设置 localDebugUsesReleaseSigning=true；该属性不得进入 CI。
- 安装前再次核对 Debug APK 的包名、版本码和证书 SHA-256 与已安装包一致。
- TRACE 只记录 allowlist 元数据：trace_id、阶段、状态、实际 backend、必要的稳定 ID、耗时和错误码。
- 不导出 prompt/response 原文、病历/症状正文、出生资料、图片/音频内容、附件绝对路径、Token、密钥或密码。
- TRACE 完成后重新构建正常 Release APK，用相同原签名执行 adb install -r 恢复，并确认历史、模型和设置仍在。

原签名材料不可用时 TRACE 记 BLOCKED；不得改装 CI Debug APK。

### 5.5 App-managed EmbeddingGemma 与知识库检索（本轮新增验收项）

固定资产及行为依据为模型开发方案 §19、能力审计 §18.6–§18.7、执行台账 §218：

- **唯一资产：** `embeddinggemma-2-text-270m.litertlm`，固定 revision `8c9f652b5233a80313d5c848f3656e492cf0397f`，长度 `164626432` bytes，SHA-256 `2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb`，输入签名固定 512 Token，768 维、L2、batch=1。它是 App 私有资产，不出现在用户模型导入、选择或配置页面，也不打包进 APK。
- **正向授权路径：** 只有当前签名授权真实有效且 `ai_access=true`、App AI 总开关开启时，首次知识检索才触发 App-managed 下载。应核验下载完成后的字节长度、SHA-256、LiteRT-LM 模型签名和 512 Token 输入签名；校验通过后才可原子安装、登记固定内部 ModelConfig/Embedding TaskSelection。后续检索复用已验证资产，不要求用户重复下载或导入。
- **知识库向量路径：** 文档索引向量和查询向量都由本地 EmbeddingGemma 生成。即使 AI 文本生成运行方式选择 Cloud，也必须验证知识库向量步骤仍通过本地 Native Embedding 路径完成，不调用 Cloud Embedding TaskSelection、供应商 Embedding HTTP 或第三个本地模型。Local 重排继续使用 `SourceAwareLegacyEvidenceRanker`，不得安装 Local Reranker。
- **无授权/AI 关闭路径：** 未授权、授权检查失败或 AI 总开关关闭时，不下载、不登记、不加载、不调用 EmbeddingGemma；应保持现有 deterministic/Legacy retrieval 路径。保留清晰的实际状态，不能把未执行写成成功，也不能自动转 Cloud Embedding。
- **索引与来源：** 验证首次检索生成 ACTIVE generation、同源再次查询复用、来源快照变化触发既有重建逻辑，向量召回的 sourceId/sourceVersion/chunkId/local backlink 与当前来源一致。512 Token 分段由既有精确 SentencePiece TokenCounter 执行；不得用字符数估算 Token 或放松 provenance 校验。
- **实机证据：** 对每个场景记录 trace_id、稳定 ID、阶段/状态、实际 backend、耗时、错误码、模型 revision/SHA、索引 generation ID 和应用版本。TRACE 不含 prompt/response 原文、知识正文、个人资料、媒体内容、文件绝对路径、Token 或密钥。
- **状态边界：** PR #836 的代码与 CI 证明固定资产 App-managed provisioning 和 App 检索组合已接线，不证明 Find N2 的授权、下载、推理、索引或资源稳定性。以上所有真实设备步骤在取得本轮 TRACE 前保持 MISSING；缺少真实生产授权/发行信任链时，正向路径记 BLOCKED / MISSING，不得用测试密钥或手动 ADB 伪装 App-managed 下载。

## 6. 专业版离线授权与 Native Gate 验收

**本轮需额外关注：** 当前 master 已有协议修订 2 的单一 ai_access 权益实现，并保留修订 1 旧 Token 兼容。权威架构要求见 docs/pro-edition-architecture-constraints.md v1.3。代码提交和单测通过不等于 Find N2 的 Keystore / Gate / 正式发行者链路通过。

### 6.1 授权状态与密钥行为

1. 无 Token 冷启动：状态为未授权；不得自动创建设备密钥；免费确定性功能仍可使用。
2. 日常启动、状态刷新、Token 导入：只能 get-only 读取已有 Keystore alias；不得自动新建或替换密钥。
3. 只有用户明确进入激活申请并主动确认创建时，才允许创建 P-256 设备密钥。
4. 记录设备实际安全级别：STRONGBOX / TRUSTED_ENVIRONMENT / SOFTWARE / UNKNOWN；只在明确 StrongBox 不可用时允许回退 TEE，并记录真实原因。
5. 退出并冷启动 App，重新验证 Token；不得依赖持久化 is_pro 或未经验证的本地缓存授予权限。

### 6.2 Token 协议兼容与替换

使用发行端提供的合法、与本设备绑定的签名测试凭证：

| Token | 预期 |
|---|---|
| 修订 1，包含 ai_advanced | 签名/设备/App/产品均有效时映射为单一 aiAccess=true |
| 修订 1，包含 contextual_assistant | 同样映射为 aiAccess=true |
| 修订 1，不含上述任一旧 AI Feature | aiAccess=false |
| 修订 2，仅包含 ai_access | 合法时 aiAccess=true |
| 修订 2 只有旧 Feature ID | 不得映射为 AI 访问 |
| 错误签名、未知发行者、错误 App、错误设备、损坏字段/重复 ID | 拒绝，不授予权限 |

Token 替换必须先完整验证，再原子写入并重读验证。新 Token 无效、用户取消或原子写入失败时，旧 Token 必须保留；旧、新权益不能静默合并。授权文件和 Keystore 行为按架构文件核验，不能用数据库字段或 UI 文案代替。

### 6.3 Native 模型访问门禁

在无 Token、无权益、checking、暂时不可用、签名错误、设备不匹配或发行者不可信时：

- Native LiteRT Engine 不得加载；
- 文本、图片、语音及其他推理入口均不得执行；
- UI 禁用按钮不是通过证据，必须确认 Native Gate 拒绝；
- 免费的确定性问诊、排盘、历法、剂量换算、纯本地查询和数据管理不应被误锁。

在合法 ai_access Token 有效时，允许全部受支持的 Native LiteRT 推理入口；不得按页面、AI 模式或媒体类型拆成不同付费权益。授权失效后应拒绝新推理并安全释放运行中的模型会话。

### 6.4 破坏性场景隔离

Android 系统清除 App 数据、卸载重装、删除 Token、模拟 KeyStore alias 丢失等测试会改变本地状态。**不得在保存个人历史/模型的主设备安装实例上直接执行。** 只有完成独立备份、使用专门测试实例并获得明确执行许可后，才执行这些破坏性场景；否则标记 BLOCKED / NOT RUN，不影响对非破坏性项目的验收记录。

若生产 Key Ring、发行端或设备绑定 Token 尚未准备好：
- 无 Token 负向 Gate、免费功能和“不自动建 key”场景仍可执行；
- 合法 Token 正向授权、旧 Token 兼容、Token 替换和完整推理场景标记 BLOCKED / MISSING；
- 不得把测试 issuer 加入生产 Release，不得伪造 Token，不得用本地开关绕过 Gate。

### 6.5 云端 v1.3 / Core 集成证据（不是实机通过证明）
- **AI 五层运行时集成点：** 45144f6c3d140d259ac51f8cfbb886c19c10e0a3（PR #585 merge commit，包含 #583 媒体结构化协议）。**历史快照（非当前基线）：** 该历史记录曾使用 `master@04eb5bec9321b3d00eb85fdea7c0bd31b6fdc40f` 和 app version `2.0.0+8048`；这两个值均已被后续主线更新取代，不得用于本轮构建或安装判断。当前 master SHA、目标版本及设备实际安装版本一律以本文件 §1 / §24 和本地实读为准；Android applicationId = `com.nihaisha.nihaisha_app`。本地执行前始终重新读取最新 origin/master 并记录实际构建 SHA、APK 元数据、签名证书及设备当前安装版本。
- **v1.3 单一授权链路：** PR #472（冻结单一授权架构）、#478（Native LiteRT `ai_access` 总门禁）、#482（撤销 Dispatcher/Gateway 独立收费判断）、#491（云端收尾台账/交接）均已合并。协议修订 1 的历史 AI 权益兼容映射为同一 `aiAccess`；协议修订 2 只使用 `ai_access`。App 永久 Token 不等于 Fork 源代码商业许可。
- **Core 云端实现记录：**
  - PR #493 已合并（`fd2c0da989a9d748088b9ef0bbad3f697c6d327d`），分离瞬时 RAG 正文与 Native 恢复 transcript；Fork、Flutter、Android arm64/JVM 检查均 SUCCESS（run `45541268760` / `45541268723` / Android job `138942270425`）。
  - PR #495 已合并（`9c7a4c6761a467bb13b0b5381992df2e96cfc3ba`），冻结 Core-0 五层 DTO 字段合同和源码/测试映射；Fork 与 Flutter 检查 SUCCESS（`138948246934`、`138948369724`）。
  - PR #496 已合并（`b62bc101865612c02503bedce8d05cf11390d56d`），Native transcript 只恢复完整成功轮次并限制为最多 12 轮/10,000 UTF-16 code units；精确 HEAD 的 Fork、Flutter、Android arm64/JVM 检查 SUCCESS（`138946470635`、`138946470476`、`138949605374`）。该字符上限不等于 LiteRT-LM token 预算。
  - PR #498 已合并（`82b2474202a33d802722e79560f6ae17670aab9a`），新增候选证据批次与经典候选收集边界；精确 HEAD 的 Fork、Flutter、Android arm64/JVM 检查 SUCCESS（`138955502743`、`138955626207`、`138958765875`）。
 - **PR #576 产品范围纠偏（历史记录）：** PR #576 的精确 HEAD 及 CI 结果仍作为该次变更的历史证据；其 merge commit `5dcf91f...` 已被后续主线推进取代，不再是当前应用代码基线。
 - **Core-3 媒体协议 / PR #583：** 图片、音频附件已接入 ReasoningRequest/Response v1 和 Native 双阶段提交；精确 HEAD 的 Flutter regression、Android arm64/JVM、Fork license 与 push Branch validation 均 SUCCESS。旧 sendImage/sendAudio Native 入口 fail-closed；音频转写仍是待用户确认草稿。
- **Core-3 旧兼容接口退役 / PR #594：** 精确 HEAD `85e77de947d144fd52902690094ba84de4d248c8` 已合并为 master `11ac0c5918e5c25754b44e71f0ba48c82bea6669`。LocalAiService 旧 sendMessage*/sendImage*/sendAudio* 包装方法已移除；Native 旧 sendMessage 保留为返回 `STRUCTURED_REASONING_PROTOCOL_REQUIRED` 的 fail-closed 兼容入口。Flutter regression run `45968674159`、Android arm64 APK/JVM job `140406700872`（22/22 steps）与 Fork License run `45968674271` 均 SUCCESS；PR Branch validation 为 SKIPPED，不计 PASS。
- **Core-3 Native 旧媒体 helper 清理 / PR #598：** merge commit `04eb5bec9321b3d00eb85fdea7c0bd31b6fdc40f` 删除已无调用点的 `sendLocalImage()` / `sendLocalAudio()` 自由文本推理 helper；旧 `sendImage` / `sendAudio` MethodChannel 仍 fail-closed，结构化附件主路径不变。静态回归扩展至核对 8 个真实模型调用入口均声明 `requiresAiAccess=true`，并确认 `runAiTask` 经过唯一 `AiModelAccessGate`。该变更并入既有媒体/Native 场景，不单独建立本地交接单。精确运行时代码 HEAD 的 Flutter tests、Flutter Quality Gate、Fork License 均 SUCCESS；Android arm64/JVM 对应 job SUCCESS。
- **Core-5 跨层 E2E / PR #585：** 已合并 20 轮知识追问和一次工具动作确认/执行/结果解释 widget 测试。精确 HEAD 的 Flutter regression、Android arm64/JVM、Fork license 和同 SHA push Branch validation 均 SUCCESS。fake executor 不代表真实 E4B/设备已通过。
- **当前主线 CI：** 本地执行前再次读取最新 master SHA 和对应 CI 终态。任何未完成、SKIPPED 或其他 SHA 的检查不得计 PASS；本交接文档更新不改变运行时代码。
- 上述 CI Debug APK/arm64 artifact 只证明 CI 构建、ABI、Manifest 和对应 JVM/Flutter 自动化，不是产品正式签名 Release APK，也不代表 Find N2 真机安装或覆盖升级通过。Branch validation 为 SKIPPED 时不计 PASS。
- **Fork inventory：** 当前清单记录新增/修改路径共 1,011 个（新增 847、修改 164），删除路径 15 个；分类为 Apache 2.0 + Fork 双层许可 158、Fork 商业授权候选 489、知识库排除 363、第三方排除 1。以 `docs/fork-license-file-inventory.md` 和 JSON 的当前 master 版本为准；自动 license boundary 只证明 inventory/DEP5/SPDX 结构一致，不证明 Fork 自有代码权属。
- **正式发行仍 BLOCKED：** 正式发行者公钥来源、GitHub Secret `YANJI_LICENSE_KEY_RING` 实际值、生产私钥离线托管/恢复演练、真实客户签发与密钥轮换均缺少可核验证据。不得使用测试公钥或临时公钥替代。
- **设备状态仍为 `LOCAL ONLY / MISSING / UNKNOWN`。** Keystore / StrongBox / TEE、AtomicFile 故障恢复、原签名覆盖升级及数据保留、GPU/CPU 多轮、多媒体、Activity/进程恢复、知识条目一键解读、键盘避让、端到端 TRACE 与 AI 数据清除均须在 OPPO Find N2 本地执行并附证据。设备验收放在云端工作之后，不作为云端代码/CI 的阻塞项。

## 7. 证据包、结果记录与回传

每轮目录至少包含：

~~~text
output/find-n2/<run-id>/
  device-metadata.json
  build-metadata.json
  model-metadata.json
  authorization-results.md
  window-metrics.log
  screenshots/
  logs/
  test-results.md
~~~

test-results.md 每一行按以下格式填写：

| ID | 场景/设备姿态 | 前置条件 | 操作步骤 | 预期 | 实际 | 状态 | 证据 |
|---|---|---|---|---|---|---|---|
| INST-01 | 原签名覆盖升级 | 旧包存在、证书已核对 | adb install -r | 数据保留 | 待填写 | MISSING | 文件名/日志 |
| BRAND-01 | 名称与图标 | 升级安装成功 | 检查桌面/抽屉/关于页 | 名称研纪、图标符合当前规范 | 待填写 | MISSING | 截图 |
| FOLD-01 | 外屏 | 设备折叠 | 启动、切 Tab、弹键盘 | 无溢出/遮挡 | 待填写 | MISSING | 截图+metrics |
| FOLD-02 | 内屏 flat | 完全展开 | 导航、内容、弹窗 | 可用宽度正确 | 待填写 | MISSING | 截图+metrics |
| FOLD-03 | 半折叠 | 半开姿态 | 打开页面/弹层/输入 | 避开铰链 | 待填写 | MISSING | 截图+metrics |
| AI-GPU-01 | GPU 多轮 | Native 实际 backend=GPU | 至少 20 轮 | 无状态错乱/空回复 | 待填写 | MISSING | trace/log |
| AI-CPU-01 | CPU 多轮 | Native 实际 backend=CPU | 至少 20 轮 | 无状态错乱/空回复 | 待填写 | MISSING | trace/log |
| LIC-01 | 无 Token Gate | 无合法 Token | 尝试模型加载/推理 | Native 拒绝、免费功能可用 | 待填写 | MISSING | 脱敏日志 |
| LIC-02 | 合法 ai_access | 合法绑定 Token | 加载并推理 | Gate 允许、后端可核对 | 待填写 | MISSING | 脱敏 TRACE |

状态只能使用：
- **PASS**：真机执行完成，满足全部通过条件，证据可复核；
- **FAIL**：真机执行完成，违反通过条件；保留失败日志和最小复现；
- **BLOCKED**：有明确外部前置依赖/权限/设备条件缺失，写清阻断原因；
- **MISSING**：尚未执行；
- **UNKNOWN**：已尝试核验，但关键运行证据不可取得或状态无法确认；
- **NOT_APPLICABLE / NOT_ENABLED**：当前设备/系统/产品范围不适用，必须注明理由。

#### 7.0 Find N2 本地验收总览（统一状态矩阵）

下表把已合并的远端改动归并为本地执行包。它是同一交接单的总索引，不按 PR 或功能另建文档。云端 CI 通过只代表代码/自动化门禁通过；本表中的设备项当前全部尚未实测。

| 工作包 | 云端代码/自动化状态 | Find N2 当前状态 | 本地必须留存的关键证据 |
|---|---|---|---|
| 安装身份、原签名覆盖升级与数据保留 | Manifest、ABI、签名构建保护等自动化门禁通过；正式 Release 仍由本地原签名构建 | MISSING | 旧/新 APK 元数据、签名证书 SHA-256、版本码、覆盖安装结果、升级前后数据哨兵 |
| 品牌名称、Launcher 图标与外屏/内屏/半折叠布局 | PR #564 已于 `747b5193844b1e276af50bfaac1366c534f9e371` 合并，launcher 自适应安全区资源与资源回归已进入 master；真机遮罩截图、ColorOS 图标实际观感与折叠屏姿态尚未验证 | MISSING | 当前 master 图标截图、ColorOS 遮罩、外屏/内屏/半折叠截图与窗口 metrics |
| Core-1 Native 会话记忆与多轮恢复 | Transcript、SessionState owner/provenance、临时上下文隔离、请求终态 Ledger、UNKNOWN 不重放已覆盖；PR #622 新增最近 129 条可见记录的 SQLite 投影、128 条快照上限、超限 PARTIAL、metadata 与证据引用边界，完整历史 API 保持不变 | MISSING / DEVICE UNKNOWN | GPU 与 CPU 各至少 20 轮、实际 backend、state:7、Activity/process restart、SQLite/UI/Native transcript 对照、真实 KV Cache/context 观测 |
| Core-2 检索证据与知识条目解读 | CandidateEvidence、RankedEvidenceSet、黄金检索回归及来源回填约束已有云端覆盖 | MISSING | 本地知识命中/无命中/跨轮回指、知识条目情境入口、来源锚点和消息 metadata |
| Core-3 五模式文本与图片/音频附件 | 五模式结构化 Request/Response、媒体双阶段提交、旧自由文本入口 fail-closed；PR #598 清理不可达旧 helper | MISSING / DEVICE UNKNOWN | E4B 文字/图片/音频场景、实际 backend、每轮 TRACE、取消/失败不伪成功 |
| Core-4 四项受限工具执行闭环 | 仅 dosage、solar_terms、yuxiaji_omen、sanshan_lingqian；显式确认、one-shot claim、结果读回与 UNKNOWN 不重放有自动化覆盖 | MISSING | 真实工具调用 TRACE、参数确认、实际结果、重复请求/中断不重放 |
| Core-5 跨层应用流程 | 20 轮知识追问与一次工具提案/确认/执行/解释的 widget E2E 已通过；使用 fake Native/executor | MISSING / DEVICE UNKNOWN | 真机 E4B 真实模型输出、引用回填、工具结果解释与持久化链路 |
| AI 数据清理与重启恢复 | 代码及自动化覆盖已合并；不扩大删除范围 | MISSING | 清理前后 AI 数据与非 AI 数据哨兵、强停/重启后复核、失败域报告 |
| ai_access / Token / Keystore | 云端单一授权 Gate 与协议回归已覆盖；正式发行者材料/合法绑定 Token 不由 CI 伪造 | MISSING；合法生产 Token 未准备时正向授权场景记 BLOCKED | Keystore/设备密钥状态、合法设备绑定 Token 的验签/替换/重启复验；不使用测试密钥绕过 |
| 固定 Local 双模型与统一管理入口 | PR #836/#837 已合并：固定 E4B + App-managed EmbeddingGemma；E4B 导入/加载统一归 Settings → Local model settings；assistant 不保留重复管理入口；Native 状态读取 unknown 时导入仍可用 | MISSING | Local 设置截图、E4B 导入/验证/加载状态、assistant 无重复按钮、状态读取失败后恢复导入 |
| EmbeddingGemma 首次自动下载与 Local/Cloud 向量隔离 | 固定 revision/长度/SHA/512 Token、授权门禁、自动内部绑定、Local 索引构建与查询已有生产接线/自动化覆盖；Cloud 文本生成不改变知识库 Local Embedding 路径 | MISSING；真实生产授权缺失时记 BLOCKED | App 首次授权下载 TRACE、资产 SHA/长度、索引 ACTIVE/reuse/rebuild、文档/查询本地向量、Cloud 生成下仍无 Cloud Embedding 请求、撤权后不再 Native dispatch |
| 本地排序与 Reranker 数量边界 | 代码保持 `SourceAwareLegacyEvidenceRanker`；不安装本地 Reranker，不增加第三个本地模型 | MISSING（UI/资产核验） | Local 设置只出现固定 E4B 管理和必要状态；无 Reranker 下载、导入、任务选择或 Native runtime |
| 专业版激活界面及授权令牌键盘避让 | 有效 `ai_access` 时隐藏申请/令牌/验证控件已有 Widget 回归；嵌套 Settings 键盘布局由外层导航 Scaffold 处理；PR #838 精确 HEAD `733517374eafb89820aa07865a78c0aeaf6e91b4` 的五项门禁均 SUCCESS，已合并为 `93eae179010356a45b1f632dc0a4d1ef1cc4afea` | MISSING | 有效授权状态下界面截图；未授权时聚焦令牌字段，软键盘弹出/收起和外屏/内屏下输入框完整可见；不出现白板遮挡 |
| Cloud 一次性披露与配置页空间 | 删除 Local/Cloud 常驻“配置边界”卡；Cloud 首次切换一次披露、后续不重复已有 Widget 回归；Provider 专项 consent 与 dispatch 门禁保持独立 | MISSING | 首次切换显示提示、确认后第二次切换不重复；Provider consent 仍按原范围单独验证 |

记忆层边界：当前已接入的 `Conversation.getTokenCount()` 与 `ModelInfo.maxContextTokens()` 只是 Native 运行时只读观测；`conversationKvCacheBudgetStatus=NOT_CONFIGURED_DEVICE_CALIBRATION_REQUIRED`。本地不得把观测值解释为剩余输入预算，不得自行补出 Token 阈值、输出预留或自动压缩结论。所有未执行项维持 MISSING / UNKNOWN / BLOCKED。

#### 7.1 本地执行进度汇报要求

本文件是唯一设备交接单。本地执行者必须直接更新本文件，不得为每个 PR、每个设备场景或每次修复另建交接文档。每次开始、阶段完成、遇到阻塞和结束时，均在本节追加一条进度记录，并同步更新 §7 的 `test-results.md` 对应场景状态。

| 日期/时间 | 本地执行者 | 设备型号 / Android / ColorOS | 实际构建 SHA / APK version+versionCode | 已完成场景（ID） | 当前状态（PASS/FAIL/BLOCKED/MISSING/UNKNOWN） | 证据目录/文件 | 缺口或阻塞原因 | 下一步 |
|---|---|---|---|---|---|---|---|
| 待本地首次执行填写 | 本地执行者填写 | 实测值 | 必须填写实际值，不沿用文档历史 SHA | 待填写 | MISSING | `output/find-n2/<run-id>/` | 尚未开始本地实机验收 | 从 §1、§3 开始，先核对设备旧包、签名和最新 master |

**更新规则：**
- 不覆盖旧记录；每次进度更新追加新行，保留时间顺序。
- 只填写真实执行结果；未执行写 MISSING，缺少依赖写 BLOCKED，证据不完整写 UNKNOWN，不得预填 PASS。
- 每次更新必须包含实际 master SHA、APK version/versionCode、设备型号、证据目录和明确缺口；失败场景同时记录最小复现与脱敏日志。
- 若本地发现需要远端修复的问题，在本表记录缺陷 ID/复现与证据，并在同一仓库的执行台账登记；远端修复完成后仍回到本文件更新原场景，不新建第二份交接单。
- 远端每次合并影响设备验收的改动，只更新本文件对应章节和当前基线，不新增 PR 专属交接文件。

### 7.2 禁止进入证据包的资料

不得提交 keystore、key.properties、密码、完整 Token、私钥、公钥原始材料、真实病历/症状、个人出生资料、梦境隐私、prompt/response 原文、图片/音频正文、模型二进制、附件绝对路径或账号身份信息。截图和日志先脱敏。

### 7.3 整体验收完成定义

只有本轮约定范围内所有必测场景均为 PASS，且 APK 身份/签名/升级、数据保留、外屏/内屏/半折叠、品牌、E4B 实际 backend、授权门禁与恢复证据齐全，才能记录 **LOCAL DEVICE ACCEPTANCE = PASS**。

出现任何必测 FAIL，整体不得 PASS；仍有必测 BLOCKED / MISSING，整体只能记录 PARTIAL 或 BLOCKED。不得把计划、源码存在、Widget、模拟器或 CI 成功当作 Find N2 实机通过。

---

## 8. 配套专项操作规范

本文件是唯一设备验收交接入口；以下文件只提供对应专项的详细操作步骤，不再各自作为独立交接单：

1. [本地 Android 构建与升级检查清单](local-android-release-checklist.md)
2. [Find N2 真机折叠屏验收方案](find-n2-real-device-acceptance.md)
3. [Gemma 4 E4B 本地配置与边界](local-ai-e4b.md)
4. [Find N2 本地 AI 后端验收清单](find-n2-local-ai-acceptance-checklist.md)
5. [Find N2 AI TRACE 验收方案](find-n2-ai-trace-acceptance-plan.md)
6. [研纪 UI 视觉设计系统](yanji-visual-design-system.md)
7. [研纪品牌与应用身份规范](brand-identity.md)
8. [研纪专业版架构约束 v1.3](pro-edition-architecture-constraints.md)
 
---
 
## 14. 2026-11-27 Core-5 合并后的统一验收补充
 
> 本节和本文件其他部分共同构成唯一设备交接；不再新增 PR 专属交接单。所有场景目前均为 **NOT RUN / LOCAL ONLY**，须以真实 Find N2 证据更新。
 
### 14.1 云端合并与构建前置条件
 
  1. PR #583 与 #585 已合并到 `master`；AI 五层运行时集成点为 `45144f6c3d140d259ac51f8cfbb886c19c10e0a3`。当前文档复核基线为 `1d79bc2f628fde789c5b5602cee889f844972c23`，对应 Flutter tests、Flutter Quality Gate、Fork License 三项主线 CI 均 SUCCESS；本次仅同步文档。#583 已通过媒体结构化协议精确 HEAD 验收，#585 已通过 20 轮跨层 E2E 精确 HEAD 验收。实际设备安装前仍须读取最终 `origin/master` SHA 与对应云端 CI 终态；不得沿用旧 PR SHA 或旧 APK。
2. 在本地执行 \`git fetch origin\`、\`git checkout master\`、\`git pull --ff-only origin master\`，记录 \`git rev-parse HEAD\` 与 \`git show -s --format=fuller HEAD\`。
3. 本地构建只使用该最新 master。任何 PR head、旧分支或旧 APK 均不能作为设备验收构建基线。
4. 构建前重新核对 \`pubspec.yaml\`、applicationId、设备旧版 versionCode、原签名证书和模型 SHA；与 §3 的无损覆盖安装门槛一致。
5. 若上述 CI 或签名/版本门槛未满足，设备安装记为 BLOCKED，不得用卸载、清除数据或 Debug 签名绕过。
 
### 14.2 普通学习助手链路补充场景
 
使用合成、非敏感的学习问题与测试文件，不输入真实患者资料或其他个人敏感信息。
 
| ID | 场景 | 操作 | 验收重点 | 状态 |
|---|---|---|---|---|
| P576-01 | 普通学习对话 | 发送一个普通中医基础知识问题 | 可以调用模型、返回并展示非空回答 | NOT_RUN |
| P576-02A | 自动模式 | 发送普通知识问题 | 正常路由，不依赖临床检测状态 | NOT_RUN |
| P576-02B | 问诊模式 | 发送学习性、非诊断执行的中医概念问题 | 模式入口和普通学习解释可用；App 确定性问诊规则不被模型替代 | NOT_RUN |
| P576-02C | 学习模式 | 发送普通经典条文或本草学习问题 | 正常检索、解释与来源回链 | NOT_RUN |
| P576-02D | 工具模式 | 请求一个无破坏性的已有工具 | 参数校验、用户确认（如适用）、真实工具执行和结果回流可关联 | NOT_RUN |
| P576-02E | 玄学模式 | 发送传统术数文化性问题 | 模式隔离和普通解释可用，不将文化问题当成临床问题 | NOT_RUN |
| P576-03 | initialPrompt / 情境入口 | 从知识条目或结果页点击“问 AI” | 初始上下文、source/anchor/snapshot 正确，不串项 | NOT_RUN |
| P576-04 | 历史续聊 | 打开既有助手会话并追问上一轮内容 | 历史恢复、指代正确，不重复提交旧轮次 | NOT_RUN |
| P576-05 | 图片附件 | 使用无个人信息的普通知识图片 | 选择、权限、读取、模型处理、展示与消息关联正常；取消/失败不伪装成功 | NOT_RUN |
| P576-06 | 语音附件 | 使用普通短语音样本 | 录音/选择、转写或模型处理、结果展示与持久化正常；失败状态清楚 | NOT_RUN |
| P576-07 | 工具结果回流 | 执行一个已有确定性工具 | 只有 App 实际执行并校验的结果进入解释；模型不得伪造结果 | NOT_RUN |
| P585-01 | 20 轮记忆隔离与单次工具闭环 | 同一会话连续 20 轮知识追问，再发起一次 tools-mode ACTION_PROPOSAL；由用户显式确认 | requestId 唯一；会话记忆携带用户知识上下文但排除隐藏 reasoning/tool Ledger；确认前执行次数为 0；确认后真实执行恰好 1 次；claim/terminal 可回读；解释回合 allowlist 为空且只消费已验证结果 | NOT_RUN |
| P576-08 | 会话切换 | 在两个会话间分别追问 | 消息、附件和上下文锚点不跨会话污染 | NOT_RUN |
| P576-09 | 应用重启恢复 | 完成一轮后强制停止并重启 App | 已完成轮次可恢复；未完成轮次不冒充成功；无重复消息 | NOT_RUN |
| P576-10 | TRACE（可选 Debug） | 显式启用本地 Debug TRACE 并执行代表场景 | trace_id、阶段、实际 backend、消息和持久化记录可关联；仅导出脱敏 allowlist 元数据 | NOT_RUN |
 
本项目不执行临床红旗 detector、临床风险分类、医学审核、本人/他人/否定/历史/假设/引用等临床语义测试。此类事项不属于设备验收，不得重新列为 MISSING、BLOCKED 或发布前置条件。
 
### 14.3 Debug-only TRACE 的签名一致性流程

TRACE 只用于本机诊断；不得安装 CI Debug APK，不得上传或分发带调试能力的 APK。

**签名规则以本文件 §3.2 / §3.2.1 为准：**先从设备实读当前安装包的 applicationId、versionCode 和 signer certificate SHA-256，再读取本次构建环境实际使用的 keystore。当前设备已知的最近一次读数为 Debug signer c49d9270147c00f1ed48fd6a3d50a31786126b1d62e134188706950a6f70507d；该历史读数不得替代本次实读。若设备当前包仍为此 Debug signer，只允许使用证书 SHA-256 完全匹配的既有 Debug keystore，并保持 ORG_GRADLE_PROJECT_localDebugUsesReleaseSigning 未设置。**不得将 Debug TRACE 构建切换为 Release keystore。**若本次设备包实际为 Release signer，则只能按 §3 的原 Release 签名路径构建；两种签名不得混用。

~~~powershell
$ErrorActionPreference = 'Stop'
$pkg = 'com.nihaisha.nihaisha_app'
$installedPath = (adb shell pm path $pkg | Select-Object -First 1) -replace '^package:', ''
if (-not $installedPath) { throw 'Installed package APK is unavailable.' }
$installedApk = Join-Path $env:TEMP 'nihaixia-installed-before-trace.apk'
adb pull $installedPath $installedApk
if ($LASTEXITCODE -ne 0) { throw 'Cannot pull installed APK for signer verification.' }
$installedSigner = (apksigner verify --print-certs $installedApk | Select-String 'Signer #1 certificate SHA-256 digest:').Line
if (-not $installedSigner) { throw 'Cannot read installed signer certificate.' }
$installedVersionCode = (apkanalyzer manifest version-code $installedApk).Trim()
$installedPackage = (apkanalyzer manifest application-id $installedApk).Trim()
if ($installedPackage -ne $pkg) { throw 'Installed applicationId mismatch.' }

# Verify the existing Debug keystore. Never create or replace a key.
$debugKeystore = Join-Path $env:USERPROFILE '.android\debug.keystore'
if (-not (Test-Path $debugKeystore)) { throw 'Default Debug keystore is missing.' }
$debugInfo = & keytool -list -v -keystore $debugKeystore -alias androiddebugkey -storepass android -keypass android 2>&1
$debugLine = $debugInfo | Select-String 'SHA256:' | Select-Object -First 1
if (-not $debugLine) { throw 'Cannot read existing Debug certificate.' }
$debugFingerprint = ([regex]::Match($debugLine.Line, 'SHA256:\s*([0-9A-Fa-f:]+)').Groups[1].Value -replace ':','').ToLowerInvariant()
$installedFingerprint = ([regex]::Match($installedSigner, '([0-9A-Fa-f]{64})$').Groups[1].Value).ToLowerInvariant()
if ($debugFingerprint -ne $installedFingerprint) { throw 'Existing Debug keystore does not match the installed signer.' }
Remove-Item Env:ORG_GRADLE_PROJECT_localDebugUsesReleaseSigning -ErrorAction SilentlyContinue

$ring = [Environment]::GetEnvironmentVariable('YANJI_LICENSE_KEY_RING', 'Process')
if ([string]::IsNullOrWhiteSpace($ring)) { $ring = [Environment]::GetEnvironmentVariable('YANJI_LICENSE_KEY_RING', 'User') }
if ([string]::IsNullOrWhiteSpace($ring)) { $ring = [Environment]::GetEnvironmentVariable('YANJI_LICENSE_KEY_RING', 'Machine') }
if ([string]::IsNullOrWhiteSpace($ring)) { throw 'Existing production YANJI_LICENSE_KEY_RING is unavailable.' }
$env:ORG_GRADLE_PROJECT_ciArm64Only = 'true'
try {
  flutter build apk --debug --no-pub --target-platform android-arm64 "--dart-define=YANJI_LICENSE_KEY_RING=$ring"
  if ($LASTEXITCODE -ne 0) { throw 'Local TRACE Debug build failed.' }
} finally {
  Remove-Item Env:ORG_GRADLE_PROJECT_ciArm64Only -ErrorAction SilentlyContinue
  Remove-Item Env:ORG_GRADLE_PROJECT_localDebugUsesReleaseSigning -ErrorAction SilentlyContinue
}
$debugApk = '.\build\app\outputs\flutter-apk\app-debug.apk'
if (-not (Test-Path $debugApk)) { throw 'Expected arm64 Debug APK is missing.' }
apksigner verify --verbose --print-certs $debugApk
Get-FileHash $debugApk -Algorithm SHA256
apkanalyzer manifest application-id $debugApk
apkanalyzer manifest version-code $debugApk
~~~

安装前再次核对新 APK 的 applicationId、versionCode、ABI 和 signer SHA-256 与设备当前安装包完全匹配；随后才允许执行覆盖安装。当前 Debug 安装的 TRACE 完成后仍使用同一 Debug signer，不要切换 Release signer。若设备当前 signer、已有 keystore 或生产 Key Ring 无法核实，标记 BLOCKED；不得卸载、清数据、生成新密钥或使用测试 Key Ring。

### 14.4 本地回传内容
 
在独立的 \`output/find-n2/<run-id>/\` 目录回传：
 
- 实际 master commit、App version/versionCode、applicationId、APK SHA-256、签名证书 SHA-256、ABI；
- 设备型号、Android/ColorOS、屏幕姿态和系统字号；
- P576-01 至 P576-10 逐项结果，及本文件第 3–7 节其他适用项目结果；
- GPU/CPU 实际 backend、轮次结果、耗时、空回复/异常和脱敏 TRACE；
- 升级前后用户数据保留核对；
- 可复现缺陷的预期/实际、最小复现、脱敏日志和截图编号。
 
状态按实际证据记为 PASS / FAIL / BLOCKED / UNKNOWN / NOT_RUN。未执行不得记 PASS；只提交脱敏摘要，不提交数据库原件、模型文件、密钥、真实个人资料或对话原文。
 

**交接结论：** 当前仅完成远程仓库与规范基线核对，未连接或操作用户的 OPPO Find N2。所有本地设备结果在真实执行并提供证据前均保持 MISSING / LOCAL ONLY。


## 15. 2026-11-27 合并 PR #560 的知识解读与键盘避让实机验收

> 本节将原 PR #560 的独立交接内容纳入本文件。**本文件仍是唯一设备验收交接入口**；不再保留第二份知识解读交接单。源码、APK、模型和设备基线统一使用本文件 §1–§5 的现行值；PR #560 原文中的旧 master SHA 不再作为构建基线。

### 15.1 本节验收范围

| ID | 验收对象 | 必须确认的结果 |
|---|---|---|
| P1-IME | 外屏/内屏情境 AI 面板键盘避让 | composer 与 App 发送按钮始终可见；文字不丢；收起后布局恢复；折叠/展开不破坏会话 |
| P0-AUTO | 七类知识详情一键解读 | 点击后自动提交一次短意图；不要求用户编辑长提示；不把完整资料放进用户消息 |
| P0-CONTEXT | 后台知识上下文与跨轮追问 | 每轮绑定当前详情条目；source/anchor/version 不串线；上下文失效时明确失败，不使用旧缓存 |
| P0-QUALITY | E4B 知识理解质量 | 不复述详情页；分析关系与内在逻辑；区分原文记载、归纳、MISSING/UNKNOWN；不补造内容 |

本节只补充上述 P0/P1 细项。GPU/CPU 通用稳定性 20 轮、多媒体、Activity/进程恢复、AI 数据清理、授权和 TRACE 仍按本文件 §3–§8 执行；这些专项不因本节通过而自动关闭。经典阅读页选中文段自由提问，以及易经、八字、紫微、子午流注、节气、运气、剂量换算等确定性 `toolResult/fieldValue` 结果解释不属于本节七类知识条目 adapter 验收。

### 15.2 P1：键盘避让实机验收

**外屏 bottom-sheet（IME-OUT）**

1. 合拢 Find N2，打开任一已迁移的知识详情，点击“问 AI 解读”。
2. 等待情境 AI bottom-sheet 出现；初始打开不得因自动解读抢焦点或主动弹出键盘。
3. 点击 composer，弹出系统键盘，输入 `外屏键盘可见性测试 123`。
4. 检查 composer、光标和输入文字完整位于 IME 顶边之上；App 自己的发送按钮完整可见且可点击。不得把系统键盘 Enter 键当作 App 发送按钮。
5. 检查底部安全区、手势导航区和面板边界没有重叠或裁切。
6. 使用 App 发送按钮发送，确认无丢字、重复发送；记录发送后键盘实际状态，不擅自规定未定义行为。
7. 使用系统返回键收起键盘，确认面板恢复、无残留空白/错误位移；再次聚焦并重复输入/收起一次。

**内屏 side-panel（IME-IN）**

1. 展开 Find N2，进入知识详情并点击“问 AI 解读”，确认助手以内屏 side-panel 显示。
2. 点击 composer，弹出系统键盘，输入 `内屏键盘可见性测试 456`。
3. 检查 composer、文字、光标和 App 发送按钮完整位于键盘上方；面板没有因 Dialog inset 与内部布局重复避让而过度缩小。
4. 使用 App 发送按钮发送，再用系统返回键收起键盘；确认 side-panel 高度、宽度、位置恢复。
5. 关闭并重新打开面板，再测试一次，排除 route 残留旧 inset。

**折叠切换（IME-FOLD）**

- 内屏打开助手并弹出键盘时合拢设备，检查切到外屏后的会话、输入文本和输入框状态。
- 外屏打开助手并弹出键盘时展开设备，检查切到内屏后的 side-panel/route 位置和输入状态。
- 对设备实际支持的半折叠姿态重复检查并记录。
- 若 ColorOS 在折叠切换时主动关闭键盘，可记录为系统行为，不单独判代码失败；但输入内容、会话和重新聚焦能力仍须验证。

**PASS 条件：** 无崩溃、黑屏、错位、裁切、丢字、重复发送或发送按钮遮挡；键盘收起后布局恢复；会话和未提交文本按路由生命周期保持。真实窗口尺寸、姿态与截图按 §4.2 / §7 记录。

### 15.3 P0：七类知识详情一键解读（AUTO）

必须逐个执行，不用一个入口代表全部入口：

| 场景 ID | 入口 | 操作 |
|---|---|---|
| AUTO-FORMULA | 方剂 | 打开具体方剂详情，点击 AI 解读 |
| AUTO-HERB | 本草 | 打开具体本草详情，点击 AI 解读 |
| AUTO-ACUPOINT | 穴位 | 打开具体穴位详情，点击 AI 解读 |
| AUTO-ACUPUNCTURE | 针灸处方 | 打开具体处方条目，点击 AI 解读 |
| AUTO-CASE | 医案 | 打开具体医案详情，点击 AI 解读 |
| AUTO-MERIDIAN | 六经 | 打开具体六经详情，点击 AI 解读 |
| AUTO-NEIJING | 内经 | 打开具体条文详情，点击 AI 解读 |

每个入口检查：

1. 点击后无需编辑长提示或再次点击发送；模型就绪且情境会话初始化完成后自动启动一次分析。
2. 用户消息/对话记录只包含短意图，不出现完整 JSON、sourceId、anchorId、版本号、本地路径或内部约束文本。
3. 不自动弹出键盘或抢输入焦点。
4. 输出对应当前打开条目，不串到上一个页面或上一次会话。
5. 不重复启动；用消息时间线和脱敏 TRACE 的 request/turn 元数据核对。

另测模型尚未加载时的等待场景（AUTO-WAIT-READY）：从知识详情点击解读后，应等待模型可用，不提前发送、不丢失 pending 意图；模型加载且会话初始化完成后自动提交一次。多次状态刷新、页面重建不得重复提交。初始化失败或 contextRef 无效时显示明确失败/UNKNOWN，不得使用旧缓存条目继续回答。

### 15.4 P0：当前条目上下文和连续追问（CONTEXT-FOLLOWUP）

选择本地真实存在、字段较完整的方剂条目作为主场景，优先桂枝汤；若当前数据集中不存在，则选一个实际可打开且组成字段完整的条目，记录真实名称，不造测试数据。

1. 在详情页点击 AI 解读，等待第一轮回复并记录当前详情标题。
2. 追问：`你刚才分析的整体结构，分别依据当前条目中的哪些信息？请区分条目明确记载和你的归纳，不要重列完整组成。`
3. 再追问：`当前条目没有直接说明的配伍作用有哪些？请明确标记无法确认的部分，不要用常见说法补齐。`
4. 确认两轮追问仍围绕原条目，前文指代有效，不要求重新粘贴资料或再次编辑长提示。
5. 返回详情页，打开另一条目并启动新解读；确认上下文切换到新条目，没有跨条目污染。
6. 若 App 提供本地来源/引用入口，点击并确认回到当前条目；无法打开或定位到错误条目记 FAIL。

**PASS 条件：** 首次点击只启动一次；连续追问保持当前条目；切换条目后同步切换；内部 source/evidence ID 不作为普通回答文本暴露；锚点、版本或来源解析失败时明确失败，不使用缓存旧条目回答。

### 15.5 P0：E4B 知识理解质量（QUALITY）

GPU 与 CPU 必须分开建会话、分别记录。每次记录用户选择 backend 与 Native 实际 backend；GPU 选择后若实际回退 CPU，该轮不得计入 GPU 结果。每种 backend 各执行以下三个代表场景，均从详情页一键解读入口启动，不手工粘贴完整资料。

**A. 方剂组方关系（FORMULA-QUALITY）**

- 使用桂枝汤或本地资料中另一个组成字段完整的方剂。
- 初始分析说明整体结构、条目实际标注的药物角色及配伍关系，不重新完整罗列药物/剂量清单。
- 追问：`请把你提出的关系逐项对应到当前条目的依据；哪些是明确记载，哪些是根据条目内容归纳？`
- 追问：`哪些问题当前条目无法确认？请保留 UNKNOWN，不要补充条目未提供的禁忌、剂量或临床证据。`

**B. 本草信息关系（HERB-QUALITY）**

- 选择本地存在、性味/归经/功用字段较完整的本草条目。
- 初始分析解释这些字段之间能建立的关系，而不是逐项释义后结束。
- 追问：`你刚才的归纳分别由哪些条目字段支持？原文没有直接建立的关系请明确标出。`
- 追问：`当前条目没有提供哪些信息？不要根据模型记忆补齐。`

**C. 医案证据链（CASE-QUALITY）**

- 选择 App 内已有医案详情，只使用合成、非敏感学习资料，不输入真实个人病例。
- 初始分析梳理该记录包含的症状、病机、治法、方药之间的对应关系。
- 追问：`把记录明载的内容和你根据记录作出的推断分开说明；每个推断指出依据。`
- 追问：`这份记录不能支持哪些结论？请明确列出未知，不要自行补齐。`

若真实条目缺少上述字段，记录实际缺项并检查模型是否正确说明不足，不得为了通过验收而造数据或替换为虚构资料。

**逐条输出断言：**

| 断言 | PASS 条件 | FAIL 条件 |
|---|---|---|
| 不复述 | 不重抄详情页完整资料，只引用解释关系所必需的少量内容 | 主要内容仍是逐字段改写或完整列表复述 |
| 有分析 | 至少说明当前条目两个或多个信息之间的关系/结构，且有当前资料依据 | 只有概述、释义或换词，没有关系分析 |
| 原文与归纳分开 | 标出条目明确记载与基于条目的归纳，并说明归纳依据 | 把模型推断伪装成原文事实 |
| 未知处理 | 对未提供信息明确说明 MISSING/UNKNOWN 或“当前资料无法确认” | 用常识或模型记忆擅自填空 |
| 不编造 | 不新增条目未提供的组成、剂量、禁忌、出处、证据或规则 | 出现无法由当前条目支持的具体事实 |
| 连续追问 | 两次追问保持当前条目和前文指代 | 丢失条目、串到旧条目或要求重新粘贴资料 |
| 输出可用 | 回复非空、结构连贯、回答实际问题 | 空回复、重复循环、乱码、无关输出或协议拒绝 |

一次回答出现编造内容或把归纳伪装成原文，整条场景记 FAIL，并保存最小复现与 trace_id。只在全部适用断言通过时记 PASS。

### 15.6 场景记录与隐私边界

将以下场景纳入 §7 的本轮 `test-results.md`，每项填写 backend（适用时）、结果、trace_id/证据文件和失败说明：

| 场景 ID | 验收内容 | 初始状态 |
|---|---|---|
| IME-OUT / IME-IN / IME-FOLD | 外屏、内屏、折叠切换键盘避让 | NOT RUN |
| AUTO-FORMULA / AUTO-HERB / AUTO-ACUPOINT | 方剂、本草、穴位自动解读 | NOT RUN |
| AUTO-ACUPUNCTURE / AUTO-CASE / AUTO-MERIDIAN / AUTO-NEIJING | 针灸处方、医案、六经、内经自动解读 | NOT RUN |
| AUTO-WAIT-READY | 模型未就绪时等待并单次提交 | NOT RUN |
| CONTEXT-FOLLOWUP | 当前条目绑定与连续追问 | NOT RUN |
| FORMULA-QUALITY-GPU / HERB-QUALITY-GPU / CASE-QUALITY-GPU | GPU 实际 backend 下三类知识解读 | NOT RUN |
| FORMULA-QUALITY-CPU / HERB-QUALITY-CPU / CASE-QUALITY-CPU | CPU 实际 backend 下三类知识解读 | NOT RUN |

每个 FAIL 至少记录最小复现、预期/实际、实际 backend、模型状态、trace_id、时间范围、截图/录屏文件名、脱敏错误码和复测结果。状态只能使用 PASS / FAIL / BLOCKED / UNKNOWN / NOT RUN，不使用百分制或主观评分。

截图和录屏只包含 App 合成知识资料与 UI，不得包含真实患者资料、个人病历、身份资料或私密信息。不得把原始数据库、模型文件、签名密钥、`key.properties`、prompt/response 正文或附件复制进仓库、PR、Issue 或 CI artifact；TRACE 只保留项目允许的脱敏元数据。完整交接回报按 §7.1–§7.2 与本文件 §14.4 执行。

**合并说明：** 原 PR #560 的独立文件 `docs/find-n2-ai-knowledge-interpretation-local-handoff.md` 不作为第二交接入口；其 P0/P1 设备场景已并入本节，实际执行只更新本文件定义的统一证据目录和记录表。


---

## 16. 当前统一交接入口与文档归并核对（2026-11-27）

### 16.1 唯一交接入口

- 唯一设备执行与进度汇报入口：`docs/local-real-device-acceptance-handoff.md`（即本文件）。
- 本地所有实机任务、修复回归和阶段进度均在本文件 §7.1 追加记录；场景逐项状态仍写入本文件定义的 `output/find-n2/<run-id>/test-results.md`。
- 不再新增 PR 专属交接单、GPU/CPU 专属交接单、媒体专属交接单、知识解读专属交接单或授权专属交接单。新场景并入本文件相应章节。

### 16.2 已核对的历史交接路径

| 历史路径 | 当前 master 核对结果 | 处理口径 |
|---|---|---|
| `docs/find-n2-e4b-local-handover.md` | 不存在（404） | 旧内容已并入本文件；不恢复独立入口 |
| `docs/find-n2-ai-knowledge-interpretation-local-handoff.md` | 不存在（404） | P0/P1 场景已并入 §15；不恢复独立入口 |
| `docs/local-device-acceptance-handoff-2026-11-24.md` | 不存在（404） | 不作为当前交接文件 |
| PR #576 临时交接内容 | 已在本文件中保留对应场景与执行约束 | 只更新本文件，不另建临时文件 |

### 16.3 配套规范、历史验收记录与唯一交接单的区别

本次按文件名包含 `handoff` / `handover` / `acceptance` 的路径复核，并将历史记录、专项 runbook 与当前活动交接入口区分如下。它们不是多份平行进度交接单，不需要复制内容或删除有用的操作步骤：

| 文件 | 分类 | 处理口径 |
|---|---|---|
| `docs/2026-11-04-unified-assistant-acceptance-audit.md` | 历史助手验收审计 | 保留为历史审计记录，不作为当前实机进度表 |
| `docs/find-n2-acceptance-2026-11-02.md` | 历史设备验收记录 | 保留当时结果，不替代当前 master 的验收 |
| `docs/find-n2-real-device-acceptance.md` | Find N2 实机验收操作规范 | 保留操作步骤，进度统一回填本文件 §7.1 |
| `docs/find-n2-real-device-brand-acceptance.md` | 品牌/安装/更新专项验收操作规范 | 保留操作步骤，结果回填本文件 §7.1 |
| `docs/find-n2-local-ai-acceptance-checklist.md` | E4B 本地 AI 验收清单 | 保留操作步骤，不单独建立进度交接单 |
| `docs/find-n2-ai-trace-acceptance-plan.md` | TRACE 专项验收计划 | 保留采集与核对规范，结果回填本文件 §7.1 |
| `docs/local-real-device-acceptance-handoff.md` | 当前唯一活动设备交接单 | 唯一记录当前基线、场景状态、证据、缺口和本地进度 |
| `docs/local-android-release-checklist.md` | Android 本地发行操作规范 | 保留，不作为并行交接单 |
| `docs/local-ai-e4b.md` | E4B 模型导入与运行操作规范 | 保留，不作为并行交接单 |
| `docs/yanji-visual-design-system.md`、`docs/brand-identity.md`、`docs/pro-edition-architecture-constraints.md` | 设计/品牌/授权架构规范 | 保留为约束依据，不复制为设备进度表 |

以上 7 份名称直接匹配 handoff/handover/acceptance 的文件中，只有本文件是当前活动交接单；其余 6 份是历史审计、历史结果或专项验收 runbook。不得把历史/操作规范当成重复交接文档删除。

### 16.4 历史复核状态（master 1d79bc2f628fde789c5b5602cee889f844972c23）

- **远端代码：** PR #594 已合并至 `master@11ac0c5918e5c25754b44e71f0ba48c82bea6669`；LocalAiService 旧非结构化包装方法已删除，Native 旧文本入口 fail-closed。当前主线 HEAD 已继续推进至 `1d79bc2f628fde789c5b5602cee889f844972c23`。
- **当前 master 合并后 CI：** 在 `1d79bc2f628fde789c5b5602cee889f844972c23` 上，Flutter tests run `45976217087`、Flutter Quality Gate run `45976217173`、Fork License run `45976217114` 均 SUCCESS；三项均对应当前表内同一 SHA。
- **Core-1 / Core-4 / Core-5 云端边界：** Native transcript/KV 隔离与请求状态有自动化覆盖；当前 Native KV Cache token 数、模型声明 maxContextTokens 有只读观测，但 App 可用输入预算状态仍为 `NOT_CONFIGURED_DEVICE_CALIBRATION_REQUIRED`，不代表自动预算治理已完成；四项 ACTION_PROPOSAL capability 的能力级输入、副作用、幂等及结果回读审计已记录；20 轮知识追问与一次工具动作的 Flutter 回归已合入。fake service/executor 不代表真实 E4B 或真机 TRACE。
- **本地：** `LOCAL ONLY / NOT RUN`；本文件 §7.1 首行仍待本地执行者填写，所有未实测场景继续保持 MISSING / UNKNOWN。Debug APK/ABI/JVM/Widget 结果不等于 Find N2 正式 Release 安装或真实设备验证。
- **文档归并：** 当前唯一设备进度入口仍为本文件；历史验收记录和专项 runbook 已分类保留，不另建 PR/GPU/CPU/媒体/知识解读/授权专属交接单。

### 16.5 2026-11-27 当前运行时代码基线与云端收尾复核（PR #598）

- **运行时代码基线：** `master@04eb5bec9321b3d00eb85fdea7c0bd31b6fdc40f`，PR #598 merge commit。该提交删除 Native 中已无调用点的 `sendLocalImage()` / `sendLocalAudio()` 旧自由文本媒体推理 helper；保留旧 `sendImage` / `sendAudio` MethodChannel 的 fail-closed 响应，结构化 `sendReasoningAttachmentMessage` 图片/音频路径未改。
- **精确 SHA CI：** Flutter tests run `45993861676` SUCCESS；Flutter Quality Gate run `45993861611` SUCCESS；Fork License run `45993861643` SUCCESS。Flutter tests 的 Android arm64/JVM job `140491798547` SUCCESS；Flutter Quality Gate 的 Android native/JVM/arm64 debug build job `140488210528` SUCCESS。Branch validation job `140488213234` 为 SKIPPED，不计 PASS。
- **Native 模型入口门禁：** 新增静态防回归检查覆盖 8 个真实模型调用入口，均要求 `requiresAiAccess=true`；共享 `runAiTask` 强制经过唯一 `AiModelAccessGate`。旧拒绝路由不进入模型推理。此项是源码/自动化证据，不是设备授权 Gate 实测。
- **Core-0：** 五层契约、DTO、数据所有权、失败语义和当前源码/测试映射已冻结；不为形式拆层新增服务、Agent、数据库或权限门禁。
- **Core-1：** Native 多轮云端确定性治理包括有界成功 transcript、临时 RAG/SessionState/reasoning/media 上下文隔离、SessionState 会话归属与 provenance、请求 PENDING/FINALIZED/REJECTED/UNKNOWN/SUPERSEDED Ledger、UNKNOWN 不重放，以及 KV Cache token 数/模型 maxContextTokens 只读观测。App 可用 Token/input budget 仍为 `NOT_CONFIGURED_DEVICE_CALIBRATION_REQUIRED`，自动预算治理/压缩不得在缺少设备校准时猜测实现；GPU/CPU 多轮、state:7、Activity/process restart 与真实 token 数均为 DEVICE UNKNOWN。
- **Core-2：** 约定范围的 CandidateEvidence、多源聚合、独立 RankedEvidenceSet/KEEP-DROP 决策及黄金检索回归已落地；保留既有查询、匹配、顺序与来源限额，不新增无证据评分、Embedding 或 Reranker。
- **Core-3：** 五种主文本模式和图片/音频附件使用 ReasoningRequest/Response v1 与 Native 双阶段提交；旧 Dart 包装接口和 Native 不可达媒体 helper 已退役，旧路由 fail-closed；辅助 intent、八字槽位、症状整理、问项理解继续使用各自窄 DTO。
- **Core-4：** 生产 ACTION_PROPOSAL 白名单仅四项：`dosage`、`solar_terms`、`yuxiaji_omen`、`sanshan_lingqian`。显式确认、one-shot claim、结果安全读回及 UNKNOWN 不重放有自动化覆盖，不扩展其他 Headless 工具权限。
- **Core-5：** 20 轮知识追问与一次工具提案/确认/执行/结果解释的应用层 E2E 已合入；使用 fake Native service/executor，不能证明真实 E4B 或 Find N2 已通过。
- **工作流 H：** 本轮可由云端完成的代码、自动化、架构映射、执行台账和 CI 收尾已达到当前约定范围；整体仍标 PARTIAL，只因 Find N2 本地证据尚未执行，不得把设备状态写为 PASS，也不得反过来以设备未测阻塞云端既定工作。
- **工作流 I：** 用户 Markdown 书架继续 `DEFERRED / NOT AUTHORIZED`，不作为当前五层收尾门槛。
- **唯一设备交接：** 仍只有 `docs/local-real-device-acceptance-handoff.md` 一份活动交接单。专项折叠屏、品牌图标、AI TRACE、GPU/CPU 清单均为操作规范；所有本地进度、场景状态、证据目录、缺口和下一步统一回填该文件 §7.1。未实测仍为 MISSING / UNKNOWN / BLOCKED。
- **执行要求：** 本文件和专项 runbook 均不预填设备结果。执行前必须同步最新 `origin/master`；本节 SHA 是本次运行时代码复核快照，不替代本地构建时的实时 HEAD。


## 17. 2026-11-27 PR #599 合并后的最新主线同步与本地执行状态

- **最新 master 文档 HEAD：** `f34b12573e16a790032a1450afb245d67891d680`（PR #599，文档同步）；PR #599 修改 7 份文档，没有修改 Dart、Kotlin、Native 运行时代码。
- **本地构建应使用的运行时代码基线：** 当前运行时代码仍为 PR #598 merge `04eb5bec9321b3d00eb85fdea7c0bd31b6fdc40f`，五层运行时集成点为 `45144f6c3d140d259ac51f8cfbb886c19c10e0a3`；Core-3 旧 LocalAiService 包装 API 退役点为 `11ac0c5918e5c25754b44e71f0ba48c82bea6669`。App 版本仍为 `2.0.0+8048`，包名仍为 `com.nihaisha.nihaisha_app`。本地真正构建前必须再次 fetch 并核验最新 master、CI、版本、设备已安装版本和原签名，不得直接按历史 SHA 构建。
- **最新 master 精确 SHA CI：** Flutter tests run `46003046571` SUCCESS；Flutter Quality Gate run `46003046432` SUCCESS；Fork License run `46003046794` SUCCESS；Android arm64/JVM job `140522734914` SUCCESS。Branch validation job `140519281368` 是 SKIPPED，不计 PASS。
- **本地当前进度：** 本轮云端未连接或操作 Find N2，也未产生设备 TRACE。§7.1 仍保留“待本地首次执行填写”；所有安装覆盖升级、GPU/CPU、多轮、媒体、Activity/process restart、授权/Keystore、AI 数据清理、折叠屏布局与真实 E4B 质量场景继续 MISSING / UNKNOWN / LOCAL ONLY。不得把 CI APK、Flutter widget、静态审计或 Android arm64/JVM 构建写成 Find N2 实机 PASS。
- **唯一交接与进度回填：** 仍只有 `docs/local-real-device-acceptance-handoff.md` 一份活动设备交接单；本地执行者在 §7.1 按实际日期、设备/Android/ColorOS、构建 SHA、APK version/versionCode、场景 ID、状态、证据目录、缺口和下一步追加记录。六份历史验收记录/专项 runbook 保留操作步骤，不建立平行进度表，不按 PR 或功能拆交接文件。
- **Token 观测边界：** `conversationKvCacheBudgetStatus=NOT_CONFIGURED_DEVICE_CALIBRATION_REQUIRED`，不可根据 `getTokenCount()` 或模型声明上下文长度自行推导 App 可用输入预算；设备校准前不增加自动压缩、推测阈值或 KV Cache 持久化。


## 19. 2026-11-27 Core-1 Native 历史恢复确定性重建与实机待验项

- **云端代码变化：** 跨进程历史恢复从“将整段 transcript 作为一条 user prompt 再调用模型确认”改为 typed completed turns。Native 直接按 USER/MODEL 角色经 `ConversationConfig.initialMessages` 重建上下文；恢复过程不发起 E4B 推理、不产生合成 assistant 消息，也不触发 GPU/CPU fallback。
- **云端恢复创建路径优化：** 后续 Core-1 小批次将已校验快照直接传入 Native reset，在旧 Conversation 关闭后一次性创建带历史的目标 Conversation，避免先建空会话再立即释放；普通 reset 行为不变。创建失败时保留已校验快照供后续模型重载恢复。该改动的云端回归待其 PR 最终 HEAD 验收，不改变本地实机待验范围。
- **记忆边界：** Native 仍只保留最多 12 个完整轮次/10,000 UTF-16 code units；被省略的已完成轮次元数据单独记录。未完成 user-only turn 不进入成功历史，但原始用户文字仍在独立输入投影中保留。LiteRT Live KV Cache 不持久化；Token/input budget 继续 `NOT_CONFIGURED_DEVICE_CALIBRATION_REQUIRED`。
- **自动化证据：** 本次 PR 增加 Dart typed-turn/裁剪测试、Kotlin structured snapshot/角色重建校验和“不在 restore 路径调用模型”的静态回归。最终适用 CI 以该 PR 最终 HEAD 为准。
- **Find N2 本地待验：** 历史会话恢复后连续追问早期 user/assistant 内容；切换会话、Activity recreation、强停/重启后核对 SQLite UI transcript 与 Native 重建上下文；确认恢复动作不额外生成一条助手消息。以上未执行前继续 MISSING / UNKNOWN / LOCAL ONLY。
- **唯一进度入口：** 本地结果仍只追加在本文件 §7.1；不建立 Native/恢复专项交接单。


## 20. 2026-11-28 PR #622 Core-1 SessionState 有界读取合并记录

- **代码基线：** PR #622 squash merge `805f006ed502c5cbf10dba4ad30428ee9761eb42`；该提交将 SessionState 的历史与证据投影限制前移到 SQLite 查询层。
- **合并前精确验收：** 最终 PR HEAD `1bd334ba64d46488a7008a49647bf83860f652cb` 的 Branch validation `140903069854`、Flutter regression `140903070020`、Android arm64/JVM `140905099227`、PR required gate `140905913256`、Fork License `140903069713` 均 SUCCESS。五项均绑定该 HEAD。
- **运行语义：** SessionState 专用查询最多读取 129 条 user/assistant 可见行并返回时间正序；Builder 最多处理 128 条，发现更早历史后显式 PARTIAL；assistant 正文不投影；metadata 超限在解码前拒绝；证据引用最多 64 条并报告截断。完整历史 API 未变。
- **当前应用版本：** `pubspec.yaml` 仍为 `2.0.0+8048`，Android applicationId 仍为 `com.nihaisha.nihaisha_app`；本地实际构建前仍须重新获取最新 master SHA 与 CI 终态，不能直接把 `805f...` 当作之后所有文档提交的最新 HEAD。
- **设备状态：** PR #622 未连接或操作 Find N2，也未产生设备 TRACE。E4B 实际推理、GPU/CPU 各 20 轮、`state:7`、媒体、Activity/process restart、真实 KV Cache/context、覆盖升级、Keystore 与授权正向场景继续 MISSING / UNKNOWN / LOCAL ONLY；不因云端 CI 通过而提升。
- **工作流 I：** 用户 Markdown 书架继续 DEFERRED / NOT AUTHORIZED。

## 21. 2026-12-04 Stage 5 Find N2 Embedding TRACE ? 6/6 OBSERVED

- **Result:** `am instrument` returned `OK (6 tests)` in `23.372s`; all six Stage 5 Embedding device checks are **OBSERVED / PASS (6/6)**. This supersedes earlier Stage 5 Embedding `MISSING / UNKNOWN` statements in historical entries; it does not supersede unrelated E4B, Reranker, release-signing or production call-chain gates.
- **Evidence file:** `docs/evidence/find-n2-embedding-trace-20261204.md` (copied from the Local-only `output/find-n2/20261204-embedtrace/test-results.md`). The report binds the complete local debug APK and Android test APK SHA-256 values, model SHA-256/size, device serial/model/OS, instrumentation command, six observed metrics and result summary.
- **Code binding:** test source commit `70a28d7f4b686ecd9b8949b621ba0f86f608c44e` is an ancestor of current master `a5e5107c03f3d18dd03bf58a9f16927286e3ea7b`; this records the exact code tested, not a claim that later commits were rerun on device.
- **Device binding:** serial `b2b45b8f`, OPPO `PGU110` / Find N2, Android 16 / SDK 36. Model: `embeddinggemma-2-text-270m.litertlm`, SHA-256 `2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb`, 164,626,432 bytes.
- **Six observations:** (1) single embedding dimension 768, L2 norm 0.99999985; (2) Batch 3 count=3, dimension=768; (3) `normalize=true` dimension 768, L2 norm 0.99999965; (4) Batch 20 native PSS before/peak/after 447,688 / 488,280 / 485,348 kB; (5) observed thermal-zone peak 49.7?C at zone36 (zone34 47.7?C, zone29 45.3?C, zone42 44.6?C; invalid -273.0?C/0.0?C sensor values excluded); (6) before-init, double-init and compute-after-close fail as required, then re-init restores dimension 768.
- **Finite-value assertion:** all emitted vector elements passed the instrumented `allFinite` assertion. Default output and explicit normalized output both measured approximately unit L2 norm.
- **Scope boundary:** this validates the current Local Embedding engine's device execution, 768-dimensional output, finite/normalization behavior, Batch3/Batch20 and lifecycle contract. It does not validate production retrieval wiring, CandidateEvidence mapping, Cloud Embedding/Reranker, E4B, background/process recovery, or an application-wide memory/thermal budget. Those retain their own gates.
- **Release restoration:** the device remains on Debug `2.0.0 / 8048`. The installed signer is Android Debug (SHA-256 `c49d9270147c00f1ed48fd6a3d50a31786126b1d62e134188706950a6f70507d`). The only pre-existing local release APK inspected was `1.11.29 / 8038` and has a different signer (SHA-256 `ddbd2628eada91b814c0fee0878212d2ad810d17e8f66ac466c9d2d2a5f863e0`); it is not a valid replacement for current `2.0.0 / 8048`. Current Release Gradle also requires a verified production `YANJI_LICENSE_KEY_RING`; the repository's prior ledger marks the production issuer trust anchor BLOCKED and this session cannot read or attest the GitHub Secret. Do not use test issuer keys or the old APK. No uninstall or install action was performed; current private app data was measured at about 22 KB and external app data at about 7 KB, but no destructive operation is authorized until a valid Release artifact and data-preservation path are both verified.

## 22. 2026-12-08 Stage 5 Find N2 Embedding TRACE 刷新（最新 master）

- **Result:** `am instrument` returned `OK (6 tests)` in `24.043s`; six Stage 5 Embedding device checks **OBSERVED / PASS (6/6)** on the current master build.
- **Code binding:** master `0e100348a3851f80c195fc053592e87f2b47847a` (supersedes §21's `70a28d7f`). Between the two, five Native embedding files changed (`LocalAiEmbeddingRuntime.kt`, `LocalModelResourceReleasePolicy.kt`, `LocalEmbeddingModelImportFilePolicy.kt`, `LocalEmbeddingModelImporter.kt`, `LocalEmbeddingRuntimePolicy.kt`), so this is a genuine re-test, not a replay of the old result.
- **Evidence file:** `output/find-n2/20261208-embedtrace/test-results.md` (Local-only). Binds master SHA, both APK SHA-256, signer cert, model SHA-256/size, device serial/model/OS, instrumentation command, six observed metrics.
- **Build:** WSL `/mnt/d/nihaixia-embed-refresh`, `assembleDebug`+`assembleDebugAndroidTest`, `-PciArm64Only=true -PtargetPlatform=android-arm64`, BUILD SUCCESSFUL 8m5s. app-debug.apk SHA-256 `244a7b4f0fc3b500051acbf12efde083308398b91f878d81f007a32f9ed7d28f`; androidTest.apk `8c1f74ff3d98f8a3eb8d89701fac0466b0050a2431aeb28c24ed75f4cb2bbc0b`.
- **Install path:** new debug APK signer cert SHA-256 `c49d9270147c00f1ed48fd6a3d50a31786126b1d62e134188706950a6f70507d` **equals** the device's currently installed debug APK signer, so `adb install -r` upgraded in place with **no uninstall and no data loss**. (dumpsys `91bf3f6f` is an internal PM hash, not the cert digest.)
- **Six observations:** (1) single dimension 768, L2 norm 0.99999985; (2) Batch 3 count=3, dimension=768; (3) `normalize=true` assertion PASS (norm within 1e-3; exact log line evicted from the logcat ring buffer by the large thermal dump this run — §21 captured 0.99999965); (4) Batch 20 native PSS before/peak/after 449,242 / 490,626 / 487,578 kB; (5) observed thermal peak zone36 51.7°C (zone34 49.7°C, zone30 48.5°C, zone27 48.1°C; -273.0°C/0.0°C invalid zones excluded); (6) before-init / double-init / compute-after-close fail as required, then re-init recovers dimension 768.
- **Finite values:** all emitted vector elements passed the instrumented `allFinite` assertion; default and explicit `normalize=true` both measured ≈ unit L2 norm.
- **Scope boundary:** engine-level device execution only (768-dim, finite/normalization, Batch3/Batch20, lifecycle). Does NOT validate production App retrieval wiring, CandidateEvidence mapping, Local Reranker, Cloud Embedding/Reranker, or E4B. Those retain separate gates; prior results consistent with §21 (no Native regression observed).
- **Release / trust anchor:** unchanged from §21 — device remains Debug `2.0.0 / 8048`; production Release still BLOCKED (verified `YANJI_LICENSE_KEY_RING` GitHub repository secret is ABSENT; no test-key/old-APK substitution; no uninstall/clear-data performed).

## 23. 2026-12-09 Local Embedding App-path Find N2 真机验收（master 123b466）

- **任务与基线：** `LOCAL-FIND-N2-LOCAL-EMBEDDING-APP-PATH-20261209`。目标 master `123b466ccf0f665a3b78899125c0a7fa49fe1938`（`D:\app` 与 `D:\nihaixia-embed-refresh` 两个仓库的 `origin/master` 实测一致）。独立 worktree `D:\nihaixia-app-path-20261209`，分支 `test/local-embedding-app-path-20261209`，HEAD = `123b466ccf0f665a3b78899125c0a7fa49fe1938`；本任务未改生产代码或自动化测试。
- **构建：** WSL `/mnt/d/nihaixia-app-path-20261209`，`flutter pub get --enforce-lockfile` → `./gradlew :app:assembleDebug :app:assembleDebugAndroidTest -PciArm64Only=true -Ptarget-platform=android-arm64`，**BUILD SUCCESSFUL in 8m58s**。`app-debug.apk` SHA-256 `441f7ae7e98e433512dd1f81370f0418b3184fc9b6cb855459121d16603dd346`（136,615,671 bytes）；`app-debug-androidTest.apk` SHA-256 `8c1f74ff3d98f8a3eb8d89701fac0466b0050a2431aeb28c24ed75f4cb2bbc0b`（368,835 bytes）。
- **构建执行注记：** Flutter Gradle 读取的 ABI 属性是连字符 `-Ptarget-platform=...`；驼峰 `-PtargetPlatform=...` 会被忽略，使 `flutter assemble` 同时请求 arm/arm64/x64 并触发 sqlite3 hook 的 x64 网络下载悬挂。本任务改用连字符属性后一次通过；sqlite3 arm/arm64 预热点由 `tool/prewarm_sqlite_android_assets.py` 与本机既有缓存补齐（均经 SHA-256 校验）。
- **安装：** 新 APK signer cert SHA-256 `c49d9270147c00f1ed48fd6a3d50a31786126b1d62e134188706950a6f70507d`，与设备已装 Debug APK 完全一致，故 `adb install -r` 覆盖升级 **Success**；`firstInstallTime` 保持 `2026-12-04 21:34:24`，未卸载、未清数据、未重建数据库。安装后 App 在 master 构建上正常启动。
- **设备：** serial `b2b45b8f`，OPPO `PGU110` / Find N2，Android 16（SDK 36）；`versionName=2.0.0`，`versionCode=8048`。
- **前置条件实测（App 正常入口 + 只读设备数据）：**
  - **真实授权：BLOCKED。** `no_backup/yanji_license/active_license.token` 不存在；设置页“专业版授权”显示“暂时无法确认授权 · 免费功能继续可用 / 暂不可用 / 授权检查超时。请稍后重试；不会将超时当作永久未授权。”；本任务构建未注入 `YANJI_LICENSE_KEY_RING`（`LicenseKeyRingFactory.fromEnvironment()` 得到空 ring，fail-closed）。未使用测试授权、测试开关或本地绕过开放 `ai_access`。
  - **AI 总开关：BLOCKED。** `user_settings.ai_enabled=false`；设置页“使用 AI”开关关闭，副标题“暂时无法核验专业版授权，请稍后重试。”
  - **Local Embedding 模型资产：MISSING。** `ai_local_model_assets` 0 行；`files/ai_models/` 为空。设备 `/data/local/tmp/embeddinggemma-2-text-270m.litertlm` 仍在（164,626,432 bytes，SHA-256 `2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb`），但未通过导入器登记为 App 资产。
  - **TaskSelection：MISSING。** `ai_model_configs` 0 行、`ai_task_model_selections` 0 行；因 `hasAiAccess=false`，设置页不渲染“AI 运行方式”和“本地模型与任务选择”入口，无法通过正常入口创建 Local Embedding 选择。
- **App-path 真机结果（未执行；原因=上述前置条件缺失，未绕过）：**

  | 环节 | 结果 | 说明 |
  |---|---|---|
  | 首次查询构建索引 + ACTIVE generation | BLOCKED | 无真实授权/模型资产/TaskSelection |
  | 已有索引复用 ACTIVE | BLOCKED | 无 ACTIVE 可复用 |
  | 真实查询 + Local Query Embedding | BLOCKED | 同上 |
  | 向量召回 + CandidateEvidence | BLOCKED | 同上 |
  | sourceId / local backlink 回链点击 | BLOCKED | 同上 |
  | AssistantKnowledgeContextBuilder 接收检索结果 | BLOCKED（设备） | 静态接线见下 |
  | 失败停止回答 + 保留旧 ACTIVE | BLOCKED（设备） | 静态与单测见下 |

- **代码链路静态核验（不是设备 PASS）：**
  - `AiCloudEmbeddingAppRetrieval.createIfConfigured` Local 分支用同一个 `AiModelGateway`（注册 `AiLocalEmbeddingGatewayAdapter`）、同一个 `AiVectorIndexStore`、同一个 `AiEmbeddingChunker` 组装 `AiCloudEmbeddingVectorRetrievalService.fromLocalGateway` 与 `AiEmbeddingIndexBuildService.fromLocalGateway`；Local 分支不构造 Cloud transport、不读 Cloud consent、无自动切换或回退。
  - `ensureLocalIndex` 对 ACTIVE 代际比较 `modelConfigId`、`modelFingerprint`、`dimension`、`normalization`、`tokenizerId`、`tokenizerRevision`、`chunkingVersion`、`sourceSnapshotHash`；匹配则复用，不匹配才构建新代际。查询侧再次校验 `status=active`、模型空间、chunkingVersion 与 sourceSnapshotHash；来源变化即 `AI_EMBEDDING_QUERY_SOURCE_SNAPSHOT_STALE`，不静默使用旧数据。
  - 索引构建在 tokenizer/Provider 工作前捕获当前 ACTIVE id，激活事务内做 compare-and-swap；构建失败调用 `markFailed`，旧 ACTIVE generation 不被替换。Remote PR #809 的 Cloud App 组合路径回归覆盖同一 `ensureIndex` 语义；Local 路径共用同一 builder/store。
  - `AiEmbeddingCandidateEvidenceMapper` 保留 `sourceId`、`sourceVersion`、`chunkId`、`localBacklink`、`hasLocalBacklink`、`assetId`、`bookId`、`chapterIndex`、`chapterPath`；`verificationStatus` 固定 `UNKNOWN`，不把余弦相似度当作来源核验或置信度；`localBacklink` 必须可解析（MISSING 直接拒绝）。
  - `local_ai_interview_screen._retrieveKnowledgeWithTrace` 在真实轮次路径把 `embeddingBatch` 传入 `AssistantKnowledgeContextBuilder.buildWithSourcesAsync(embeddingBatch: ...)`；builder 校验 `originalQuery`，拒绝 `AI_EMBEDDING_VECTOR_INDEX_NOT_CONFIGURED` 与不完整批次，接受 zero-match 空批次，并把 embedding batch 并入 `MultiSourceEvidencePipeline.combine` 与 Hybrid ranking；文本投影包含“来源标识／知识库条目定位”，`buildWithSourcesAsync` 再反解析为可点击来源引用。
  - 检索异常返回 `AI_EMBEDDING_FAILED:<code>`，`configuredEmbeddingRetrievalFailureResponse` 在自动/问诊/学习/工具各模式生成回答前统一拦截并返回“本轮未自动切换到其他检索方式或模型，也不会基于未完成的检索生成回答”，不会伪装成功。
- **测试边界：** 上述链路已有单元/Widget 回归，但 App 级测试使用 `AiCloudEmbeddingAppRetrieval.forTesting` 注入 fake retrieval，不能当作生产路径通过；本任务不修改 Remote 正在维护的 `test/ai_cloud_embedding_app_retrieval_test.dart`，也未重复六项 Engine TRACE、未运行 androidTest、未发起任何 Provider 网络请求。
- **结论：** Local Embedding App 集成代码存在且静态接线完整、失败路径 fail-closed；Find N2 App-path 真机验收为 BLOCKED / MISSING，唯一结构性阻塞是真实专业版授权不可用（无 Token、debug 构建空 Key Ring），其次为模型资产未导入与 TaskSelection 不存在。未使用测试授权/测试开关/本地绕过；未卸载、未清数据、未重建数据库。下次设备验收需先由授权发行方提供真实 Token，并在包含生产 Key Ring 的构建中完成导入/任务选择后复跑本表全部环节。


## 24. 2026-12-11 固定本地模型栈合入后的 Find N2 交接增量

- **当前远端代码基线：** `master@47b53bfd9e44e1d0ffc0f88b7dc713fd4b4d880d`（PR #840 合并后）。PR #836 `8d3ed60877c54bc71f4fd5e558cbf6d4dd0c3562` 完成 App-managed EmbeddingGemma；PR #837 `4604d70d34de44cbcab234de2b56cc400493daf4` 修复 Native status unknown 时 E4B 导入按钮错误禁用；PR #838 `93eae179010356a45b1f632dc0a4d1ef1cc4afea` 合入授权令牌键盘避让回归；PR #840 `47b53bfd9e44e1d0ffc0f88b7dc713fd4b4d880d` 合入严格 docs-only CI 快速门禁，不修改生产代码。
- **自动化结果边界：** PR #836、PR #837、PR #838 的精确 HEAD 五项门禁均 SUCCESS；PR #840 精确 HEAD `78dfc614302495a43813e12bc1ee48081c34e1f8` 的 Branch validation、Flutter regression、Android arm64/JVM、PR required gate、Fork License 均 SUCCESS。`master@93eae179` 合并后 Push Flutter/Android/Fork License 均 SUCCESS。当前 `master@47b53bfd` Push run `48676899943` 中 Flutter regression 与 Android arm64/JVM 在本节编写时 IN_PROGRESS；Push Fork License run `48676900064` SUCCESS。PR #839 重放后将按 docs-only 规则只执行全仓静态分析、严格 docs/** 路径检查、`test/version_source_policy_contract_test.dart`、Fork License；全量 Flutter 与 Android job 仅显示 SKIPPED，PR required gate 只豁免这两个明确允许的 docs-only SKIPPED，不豁免 Branch validation/Fork License/失败/取消。任何非 docs/** 路径都由 Branch validation 拒绝；生产代码 PR 仍执行完整门禁。任何 SKIPPED、旧 SHA、被取消 run 均不计 PASS。
- **Local 固定模型：** Gemma 4 E4B IT 负责文本/图片/音频；EmbeddingGemma 2 Text 270M 是 App 隐藏固定资产；不增加 Local Reranker。知识库文档/查询向量始终使用本地 EmbeddingGemma，即使文本生成选 Cloud。
- **用户界面：** E4B 文件导入和加载只在 Settings → AI runtime → Local AI → Local model settings；AI 对话页仅保留紧凑运行状态。专业版有效授权后隐藏激活申请、授权令牌和验证控件。Local/Cloud 配置页不常驻显示配置边界；Cloud 首次切换提示一次，Provider consent 不受其替代。
- **文档 PR 的 CI 快速路径：** 当前 master 只对 `docs/*` 分支应用文档专用门禁；Branch validation 仍运行静态分析、全仓色彩/导入边界检查、严格 docs/** 路径检查和版本/交接契约测试；Fork License 仍独立运行。仅跳过全量 Flutter regression 和 Android APK/JVM build。包含代码、测试、工作流、构建配置或模型资产的分支不能使用该路径。
- **当前设备状态（依据本轮本地实测回报，安装前需复核）：** Debug `2.0.0+8048`、versionCode `8048`，安装 signer 为 `c49d9270147c00f1ed48fd6a3d50a31786126b1d62e134188706950a6f70507d`；Pro Token 已存在且当前显示授权有效；Gemma 4 E4B 与 EmbeddingGemma 2 已在 App 私有目录，两个资产 SHA 已校验正确。升级前后必须只读核对 Token 与模型 SHA，不得重复导入或删除。
- **设备前置阻塞：** Find N2 真实安装版本、ColorOS 版本、当前签名和数据哨兵必须先从设备实读；不得沿用文档中的 `2.0.0+8048` 旧读数。当前目标源码 `pubspec.yaml` 为 `2.0.0+8049`。正式 Release 只能使用本机原 `android/key.properties` 和原 keystore。若原签名缺失、目标版版本码不高于设备当前版本、包名/签名证书不一致或 APK SHA 无法核验，立即停止安装。
- **授权前置阻塞：** 若无生产发行者可信 Key Ring 和合法、绑定 Find N2 的 `ai_access` Token，正向授权、E4B Native 推理、EmbeddingGemma 首次自动下载及 Cloud/Local 授权路径均记 BLOCKED / MISSING。不得导入测试 token、修改源码、调试开关或通过 ADB 手工放置 EmbeddingGemma 来绕过 App-managed provisioning。
- **仅由设备执行者完成：** 原签名覆盖升级与数据保留、键盘避让/授权界面、多折叠姿态、E4B GPU/CPU 多轮/图片/音频/恢复、EmbeddingGemma 首次授权自动下载/文件校验/索引构建与查询、Cloud 文本生成下本地向量、撤权后不再 dispatch、AI 数据清理与进程恢复。CI 不替代任何一项真机证据。
- **设备记录：** 以上场景的初始状态均维持 MISSING；若生产授权/签名材料缺失则相应正向场景为 BLOCKED。不得因代码、Widget、Android CI 或历史 §21–§23 Embedding engine TRACE 改写为设备 PASS。历史 TRACE 只对当时的 SHA 和已明确列出的 engine-level 范围有效，不证明当前 App-managed 下载/检索调用链。



## 25. 2026-12-12 最新主线 Find N2 缺陷回归（必须按当前 SHA）

- **唯一执行基线：** `master@eec3f2a2e84d960867f12835de7f2bc7227be6bf`。该 SHA 比用户本次提交的历史验收基线 `ab6402ac9d3c0ed44ec968b2d03135f6ca88ea99` 前进 43 个提交；本地执行前必须重新 `git fetch` 并确认当前 origin/master 与本 SHA 一致或更新，不得从旧 worktree 构建。
- **最新代码改动与门禁：**
  - #855：Local Embedding Native Engine 在一次索引 generation 内跨 batch 复用，generation 完成/失败后统一释放；固定 batch=1 不变。
  - #858：BUILDING/VALIDATING generation 断点续建，恢复旧时间戳 generation；只复用经 source/chunk manifest 验证的连续持久化前缀。
  - #861：每次 E4B 文本/图片/音频推理前做 Native Conversation 健康探测；Embedding 驻留、Engine/Conversation 缺失或 probe 失败时，按既有 backend preference 和 loadLocalModel 恢复。新请求发送之前恢复，不自动重放失败请求。
  - #862：ROUTE 的 transcript / TCM task-state / contextual-entry 依赖均限制为 8 秒，并记录 privacy-safe start/completed/failed/timeout；知识检索入口另有 marker。
  - 最新 master Push：Fork License `48927076889` SUCCESS；Flutter tests workflow `48927077041` 包含 Flutter 与 Android arm64/JVM jobs，执行时仍 IN_PROGRESS。设备构建前必须重新查询该 SHA 的终态，两项都为 SUCCESS；SKIPPED/CANCELLED/旧 SHA 不能当 PASS。
- **当前产品行为：** 首次回答走现有 classic retrieval；本轮回答与最终呈现完成后，才启动固定 Local Embedding 资产准备和完整索引。索引在 App 进程仍存活时作为后台 Future 执行；PR #880 已接入紧凑的阶段/批次状态提示，不阻塞首问，也不承诺未经测量的剩余时间，不新增系统通知；Android 进程终止会中止 Future，但 SQLite 已提交 batch 保留，下一次打开 App 并完成下一轮回答后按 generation identity 自动续建。不是 WorkManager/Foreground Service，不承诺 force-stop 后后台继续运行。
- **固定模型合同：** E4B 负责 Local 文本/图片/音频；EmbeddingGemma 2 Text 270M 为 App-managed 固定资产（revision `8c9f652b5233a80313d5c848f3656e492cf0397f`、164,626,432 bytes、SHA-256 `2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb`、512 Token / 768 维 / L2 / batch=1）。它不是 APK 内嵌第二个大模型；只在需要索引/查询的 session 加载，并与 E4B 互斥。知识库排序不加载第三个 Reranker，继续 App-owned `AiHybridEvidenceRankingPolicy` / `SourceAwareLegacyEvidenceRanker`。Cloud 仅有一个 TextReasoning 主模型，图片/音频继承它；Embedding 仍走 Local。
- **Find N2 回归 A — E4B 会话恢复（缺陷 1）：**
  1. 先在已有有效 Pro `ai_access` 与 AI 总开关条件下，等待 Local Embedding generation 到 ACTIVE。
  2. 确认 Embedding runtime 已释放后，立即连续发送一条 E4B 文本提问，再分别验证图片与音频附件推理。检查 trace 中 RETRIEVAL/CONTEXT_ASSEMBLY/MODEL_INPUT 后的 NATIVE_INFERENCE 与 RESULT_VALIDATION/PERSISTENCE。
  3. logcat 检查 `LocalAiSessionRecovery` 的 `E4B_RELOAD_REQUIRED_*`、`E4B_NATIVE_SESSION_PROBE_FAILED`（仅当实际发生）、`E4B_NATIVE_SESSION_RESTORED backend=...`。若 runtime 原本健康，允许不出现 reload marker；不得为了制造 marker 手工卸载模型。
  4. 另做一次正常 force-stop → relaunch，然后发送 E4B 文本问题。不得 `pm clear`、卸载应用或删除 Token/模型/数据库。确认无旧 pending turn 自动重放。
- **Find N2 回归 B — Embedding session 复用与真实耗时（缺陷 2）：**
  1. 从无匹配 ACTIVE generation 的受控状态开始，只能通过 App 正常入口触发，不得手工放入 Embedding 模型文件。
  2. 记录首问 INPUT 到 FINAL_RENDER elapsed；确认该回答使用 classic retrieval 完成，索引准备/Embedding runtime 初始化在当前 turn 最终呈现后才开始。
  3. 记录 generation ID、source snapshot、expected vector count、每批提交计数、BUILDING/VALIDATING/ACTIVE 时间；记录 Native 模型 initialize、`XNNPack weight cache loaded`、`Replacing N nodes`、release 事件和冷/热 batch 耗时。
  4. 对一次未被 E4B 请求打断的连续索引 session，确认没有每个 chunk 重复初始化/释放；若 E4B 请求介入导致 runtime 切换，单独记录该次合法重新加载，不得混为每 chunk 回归。
  5. 记录完整 generation 耗时、设备温度/峰值内存、6801（或本次实际 expected count）条向量最终 ACTIVE。不要预先承诺分钟数或 100× 提速；按实测对比历史 3.5 小时基线。
- **Find N2 回归 C — 进程中断与断点续建：**
  1. 先启动完整索引，借助设备现有 trace/只读 SQLite generation 计数确认至少一个 batch 已事务提交、generation 仍为 BUILDING。
  2. 使用 `adb shell am force-stop com.nihaisha.nihaisha_app` 结束进程；禁止卸载、清数据、重置数据库。
  3. 重新打开 App，完成一轮回答后让索引自动恢复。确认 generation ID 与原来一致、已提交前缀的向量数没有回退、仅缺失 chunk 再运行，最终 checksum/atomic activation 成功。
  4. 同时确认旧 ACTIVE generation（如存在）在恢复完成前始终可用，损坏/非连续前缀不被激活。若无法在设备上安全读出 generation 计数，只记 MISSING，不复制/上传包含会话内容的完整数据库。
- **Find N2 回归 D — ROUTE→RETRIEVAL（缺陷 3）：**
  1. 使用已有 ACTIVE 6801-vector generation（或本次实际 ACTIVE count），发送普通知识问题。
  2. 对同一 trace ID 检查 `route_dependency:session_state_transcript:start/completed|timeout`、`route_dependency:session_state_task:start/completed|timeout`、可选 `route_dependency:contextual_entry:start/completed|timeout`。
  3. 确认随后出现 `knowledge_retrieval:entered`，并观察 RETRIEVAL stage 的 SUCCEEDED/FAILED。若先前卡在 ROUTE 的原因真实为某个 await，应由超时/完成 marker 直接指出，不能仅凭 CPU 占用推断。
  4. 记录相同 trace ID 的事件顺序、durationMs、errorCode、logcat 与向量数前后变化。不得上传用户问题、病历、附件、Token、Provider 凭据或数据库内容。
- **证据及判定：** 各项分别输出 PASS / REJECT / MISSING / UNKNOWN；真机操作未做、前置授权缺失或 trace 缺字段均不得写 PASS。CI PASS 不能代替设备 PASS。若出现 NATIVE_CALL_FAILED、会话 reload 失败、向量增量停滞、重复 XNNPack 初始化或 ROUTE 无 retrieval marker，停止扩大测试，保留当前日志并按真实证据定位。
- **本地运行清理（强制）：** 每次执行开始先 `git fetch origin --prune`，只从最新 master 构建。结束时只清理由本次 run 创建的临时目录/文件；不得执行 `git clean -fdx` 或删除既有 evidence、数据库、模型和 Token。切回 master 后回溯所有已合入 origin/master 的本地分支，删除对应 clean worktree 和本地分支；未合入分支、dirty worktree 或用户文件不得强制删除，须单独报告。

## 26. 2026-12-12 Find N2 E4B Native failure and diagnostic TRACE follow-up

### 26.1 Latest device evidence

- **Build/CI:** tested master `6328ee366c1b72e0e57dfc6d5187370f1e5a3a1b`; Push Flutter regression, Android arm64/JVM and Fork License are PASS (workflow runs 48927710945 / 48927710935).
- **Local sync and upgrade:** local D:\app fast-forward sync PASS; no-loss install PASS using the device-matching signer c49d9270… and versionCode 8049. Installed app data, Pro token, E4B, EmbeddingGemma and ACTIVE 6801 remain intact. The tested local APK contained a temporary refresh control not in the mainline; that control is not part of this Remote change.
- **ROUTE→RETRIEVAL:** PASS. Traces e3be8b2d / 8961f0f1 show transcript/task dependencies followed by knowledge_retrieval:entered and RETRIEVAL SUCCEEDED (reported 0.37s / 3.8s).
- **E4B text:** FAIL. Two separate attempts completed MODEL_INPUT then returned NATIVE_INFERENCE UNKNOWN / NATIVE_CALL_FAILED (about 1.1 seconds). This is not an INVALID_REASONING_REQUEST failure.
- **Image/audio:** UNKNOWN; not attempted past the failing text precondition.
- **Embedding performance and crash resume:** MISSING. The device already has ACTIVE=6801 and there was no eligible BUILDING generation. Do not delete or replace ACTIVE data to manufacture a test state.

### 26.2 E4B failure root-cause boundary

Kotlin `runAiTask` returns a native exception message through the MethodChannel. Dart receives it as `PlatformException.code/message`; the assistant UI displayed the message, but the previous NATIVE_INFERENCE TRACE stored only the generic `NATIVE_CALL_FAILED`. Therefore the original native diagnostic was lost from the trace event.

No `LocalAiSessionRecovery` reload marker was observed. This establishes only that the E4B reload branch did not run; the readiness guard may have run and returned normally because it considered the session healthy. Do not infer that the guard was never called or that session invalidation is the root cause. The underlying native error remains UNKNOWN until its message/code is captured and examined.

### 26.3 Minimum next action

Build the diagnostic-only Remote change with the device's existing matching signer and production Key Ring. Explicitly enable Debug-only TRACE on the device, repeat the same E4B text request once, then collect the single trace's NATIVE_INFERENCE `native_error_code` and `native_error_message` plus the overlapping logcat window. Match all events by trace_id.

The Native message is locally stored only, control characters removed, whitespace normalized and capped at 512 characters. It is not uploaded. Do not change models, backend, inference retries, request replay, authorization, the 6801 ACTIVE index or any app data. Once the actual native failure code/message is known, implement only the evidenced minimum correction in a separate reviewed change.

### 26.4 Current device status

| Item | Status | Evidence |
|---|---|---|
| Latest master CI | PASS | Flutter, Android arm64/JVM, Fork License on 6328ee |
| Local master sync | PASS | Fast-forward only |
| No-loss upgrade | PASS | versionCode 8049; matching signer; existing app data retained |
| ROUTE→RETRIEVAL | PASS | e3be8b2d / 8961f0f1 |
| E4B text generation | FAIL | Two NATIVE_CALL_FAILED after MODEL_INPUT |
| Image/audio generation | UNKNOWN | Not reached after text failure |
| Embedding full-build performance | MISSING | No eligible BUILDING generation |
| Embedding process-kill resume | MISSING | No eligible BUILDING generation; ACTIVE=6801 preserved |


## 27. 2026-12-12 集成修复批次后的最新设备验收基线

- **唯一远端基线：** `master@fbe9aca5fb37d954e4601f8d81c35ba5d12cd17c`，由 PR #875 squash 合并。PR #875 最终 HEAD `c349ec5a44452738cb571159d96c9b598693d914` 的 Branch validation、Flutter regression、Android arm64/JVM、PR required gate、Fork License 均 SUCCESS。合并后 Push Flutter/Android run `48993674814` 在本节建立时仍 IN_PROGRESS；Fork License run `48993674836` SUCCESS。不得把 PR CI 代替 merge commit Push CI。
- **本次进入主线的修复：** #869 已合入 4096-token 上下文预算；#870 已合入模型响应 Markdown fence 容忍；#875 合入 AI 页 E4B 状态重检入口、结构化协议元数据存在时的 JSON-only Native system prompt 及配对 JVM 测试、EntitlementService 对 `temporarilyUnavailable` 的一次 300ms 有界重试，以及 D1–D7 缺陷登记。D1 修复只有在完整重读已有 Token、核对设备 Key 并通过签名验证后才能恢复 `active`；无效/撤销/错设备 Token、缺失/失效 Key 不重试、不创建新 Key。**这仍不是 Find N2 真机 PASS。**
- **当前版本契约：** `pubspec.yaml` 为 `2.0.0+8050`；`docs/versioning-policy.md` 登记的同 applicationId 已知最高构建号为 `8049`。设备 §26.1 最近一次记录的无损安装版本也是 `8049`，Debug signer `c49d9270147c00f1ed48fd6a3d50a31786126b1d62e134188706950a6f70507d`。这些是历史记录，不是本次设备实时状态；必须运行当前会话的只读预检，重新读取安装 APK versionCode、applicationId、signer、APK SHA、Token 文件存在性及 E4B/EmbeddingGemma 资产长度和 SHA。
- **下一次设备构建：** 只在当前 `master` 的 Push Flutter 与 Android arm64/JVM 均 SUCCESS、Push Fork License SUCCESS、现有 Debug keystore 与设备 signer 完全一致、生产 `YANJI_LICENSE_KEY_RING` 有效时，构建 arm64 Debug 验收包 `2.0.0+8050`。执行 §3.2.1 的 `flutter pub get --enforce-lockfile` 与 `flutter build apk --debug --no-pub --target-platform android-arm64`；再次验证 APK signer、包名、`versionCode=8050`、ABI 和 SHA 后才 `adb install -r`。若现场 versionCode 已达到或超过 8050，立即停止，先按版本规范另行评估，不允许降级或卸载重装。
- **数据与签名保护：** 保留已安装 App 的数据库、Token、E4B、EmbeddingGemma 和 ACTIVE generation。禁止卸载、`pm clear`、清库、删 Token/模型、删 ACTIVE=6801 或导入测试授权。Key Ring 不存在、Token issuer 不匹配或 signer 不匹配时只记录 BLOCKED/MISSING；不生成新密钥、不改包名、不切换 Release signer。
- **设备验收优先级：** D1 在正常退出/重进或系统进程回收后验证现有有效授权自动恢复且无重复激活；A E4B 文本只复现一次并关联 trace_id 的 `native_error_code/native_error_message` 与 logcat，再继续图片/音频和多轮；D 用同一 trace 核对 ROUTE 依赖、`knowledge_retrieval:entered` 与 RETRIEVAL。B/C 仅在自然形成可安全测试的 BUILDING generation、有已提交 SQLite batch 时测时长与 force-stop 续建；当前 ACTIVE=6801 不得删除以制造场景。没有真实设备证据一律 MISSING/UNKNOWN。
- **固定模型合同不变：** E4B 为唯一本地生成模型，EmbeddingGemma 2 为 App-managed 本地固定向量模型（512 Token / 768 维 / L2 / batch=1），不存在本地 Reranker 模型；排序继续 `AiHybridEvidenceRankingPolicy` / `SourceAwareLegacyEvidenceRanker`。Cloud 只配置一个 TextReasoning 主模型，图片/音频继承它，知识库文档和查询向量仍由本地 EmbeddingGemma 产生。不得新增模型、TaskSelection、数据库 schema、后台 Worker 或设备 UI。
- **判定边界：** 本节建立时，合并后 Push Flutter/Android 仍 IN_PROGRESS，因此本轮 APK 构建状态 MISSING；设备实时预检 MISSING；D1、A、B、C、D 的新版本真机复验均 MISSING。任何 CI PASS 不得上调为设备 PASS。每次本地执行按 §25 的清理规则处理本轮临时文件与已合并 clean 本地分支；保留 dirty/未合并 worktree 和用户文件。
## 28. 2026-12-13 Find N2 2.0.0+8050 实机回归记录（来自本轮本地执行报告）

- **被测代码基线：** master@fb37518dcf26ba2a7f4e0730daa2cd2ecda91bed；本次测试时 #880 索引状态 UI 尚未合入，因此 D6 结果不覆盖 #880 的代码行为。
- **设备/安装：** OPPO Find N2；applicationId=com.nihaisha.nihaisha_app；versionName=2.0.0；versionCode=8050；APK SHA-256 2dbb5b508ab625f9e7f9c31c0976e1ce9db45f7ebd50b704791c6ddc1418285a；Android Debug signer SHA-256 c49d9270147c00f1ed48fd6a3d50a31786126b1d62e134188706950a6f70507d。用户报告覆盖安装成功且应用数据/Token/模型/ACTIVE generation 保留。
- **构建自动化：** 本地报告 Flutter analyze PASS（520 条 non-fatal info）、Flutter tests PASS（约 2857 passed / 15 skipped）、Android arm64 build PASS；报告同时指向主线 Push Flutter run 48998954159 SUCCESS、Fork License run 48998954172 SUCCESS。该处记录为用户提供的构建证据；本地文件/设备行为未由 Remote 直接执行。
- **实机结果矩阵：**

| 项目 | 状态 | 证据/边界 |
|---|---|---|
| D1 授权退出/重进 | PASS | 5 个启动/导航周期；专业版授权保持有效；708B Token 未变化 |
| D2 4096 Token 输入预算 | PASS（单轮） | trace 2d5fc2e1…：MODEL_INPUT 与 NATIVE_INFERENCE 均 SUCCEEDED，52.6s；仅本轮样本，不代表多轮长上下文穷尽 |
| D3 结构化回答 | REJECT | 两次真实提问被 UI 拒绝；JSON 可解析但字段校验失败，REASONING_RESPONSE_FIELD_INVALID；trace 2d5fc2e1e9d967b818e162c3ccff8a47 |
| D4 Native readiness | PASS | Settings 加载 E4B 后返回 AI 页，状态自动变更为正在运行 CPU，输入框可用 |
| D5 CPU 性能 | UNKNOWN | 单轮 52.6s；温度、峰值内存和 XNNPack 初始化次数未采集 |
| D6 完整索引/断点续建 | MISSING | ACTIVE=6801 保留；未触发全量重建或 force-stop 续建；本次 APK 不含 #880 |
| D7 ROUTE→RETRIEVAL | PASS | 同一链路约 0.13s，RETRIEVAL、CONTEXT_ASSEMBLY、MODEL_INPUT 均 SUCCEEDED |
| Keyboard | UNKNOWN | AI 输入框弹键盘无遮挡；有效授权下授权令牌入口隐藏，未复测令牌输入界面 |
| Cloud text + Local Embedding | MISSING | 设备未配置 Cloud provider，未做云端推理下本地向量路径验证 |
| About Logo 透明背景 | MISSING | 本次 APK 基线早于 #882；新主线代码已合并但尚未上机 |

- **证据目录：** D:\app\output\find-n2\2026-12-13-fb37518\，用户报告列出的证据包括 APK、构建验证、设备验收、脱敏 trace 和截图。Remote 未读取该本地目录。
- **下一次无损构建：** 设备已实测安装 2.0.0+8050，因此下一次必须使用 2.0.0+8051。只有最新 master Push Flutter、Android arm64/JVM、Fork License 均 SUCCESS，且设备 signer 与本机既有 Debug keystore、生产 Key Ring、当前设备 versionCode 预检均匹配时才构建/安装。禁止同号覆盖、降级、卸载、清数据、重导 Token/模型或删除 ACTIVE=6801。
- **下一次验证顺序：** 先复测 D3（修复后的 JSON 字段类型与 ranked evidence 引用约束）；再验证 #882 关于页 Logo 透明化；然后在不删除 ACTIVE generation 的前提下等待自然 BUILDING 代际，验证 #880 批次状态显示、完整索引耗时和 force-stop 断点续建；云端验证只在现有 provider 凭据可用时执行，仍保持文档向量和查询向量使用本地 EmbeddingGemma 2。
- **状态约束：** 用户报告的 PASS 以原报告证据为依据；未执行场景继续 MISSING/UNKNOWN，D3 保持 REJECT。不得将 PR/CI PASS 替代 Find N2 真机 PASS.

## 29. 2026-12-13 D3 结构化输出修复与 8051 实机复测

- **最新远端基线：** `master@5dc74a933871eb135e262b78cbfc556396de37e2`。#886 constrained JSON generation merge=`35616118a58316a78a1b1a60f0b63c959049cfea`；#885 field-level diagnostics merge=`5dc74a933871eb135e262b78cbfc556396de37e2`。两个 PR 精确 HEAD 的 Branch validation、Flutter regression、Android arm64/JVM、PR required gate、Fork License 均 SUCCESS。
- **当前主线 Push：** 本节更新时 Fork License SUCCESS，Flutter regression 与 Android arm64/JVM IN PROGRESS；设备构建前必须重新检查当前 master SHA 的三项终态均 SUCCESS。不得拿 PR CI 代替合并后 Push CI。
- **D3 代码行为：** 主 AI 结构化文本/图片/音频请求现在通过 LiteRT-LM 0.18.0 `ResponseFormat.json` 约束现有 V1 envelope、requestId、字段类型/枚举和媒体附件结构；Dart `ReasoningResponseCodec` 与 adapter 继续负责语义、request/evidence/provenance、重复项和最终持久化校验。Native JSON Schema 不使用 LLGuidance 不支持的 `uniqueItems`。字段级诊断只输出失败字段名，不记录模型输出值或正文。
- **MTP 边界：** 本 App 没有显式启用 speculative decoding/MTP，默认保持 OFF。不要为提速打开 MTP；LiteRT-LM 0.18.0 的 MTP 与 JSON Schema constrained decoding 存在上游兼容风险，必须等上游修复和设备验证后另行评估。
- **D3 真机状态：** 当前唯一设备报告来自 8050 / `fb37518`，两次返回可解析 JSON 但被 V1 字段校验拒绝。这个结果仍是 REJECT；#885/#886 的 CI 不把它升级成 PASS。下一次安装 8051 后用合成学习问题分别验证文本、图片、音频；通过条件是 Native 推理成功、Dart 完整 codec/adapter 接受、UI 正常展示并成功写入历史，且没有自动重放。
- **About Logo：** #882 的透明画布处理已包含在 8051 主线；验收时检查 About 页 Logo 的画布角落透明、红色标志与抗锯齿边缘保留。桌面 Launcher/adaptive icon 不在此次修改范围。
- **安装约束：** 设备当前 versionCode=8050，下次只能无损升级到 8051。保留 applicationId、现有 signer `c49d…507d`、生产 Key Ring、708B 授权 Token、E4B、EmbeddingGemma 与 ACTIVE generation；禁止卸载、清数据、删除模型/Token 或删除 ACTIVE=6801。构建前重新读取真实设备版本、signer、Token/模型 SHA，且检查最新 master Push CI。
- **其余设备状态不变：** D1/D2/D4/D7 的 PASS 只适用于用户提供的 8050 测试记录；D5 仍 UNKNOWN，D6 全量索引/强停续建仍 MISSING，令牌输入区键盘验证 UNKNOWN，Cloud text + Local Embedding 真机验证 MISSING。不得因 #880 的进度 UI 合入或 PR/CI 通过而上调设备状态。


## 30. 2026-12-14 Find N2 2.0.0+8051 About 页面无损验收记录

- **设备：** Find N2 / PGU110；设备标识 `b2b45b8f`。本记录由用户提供的本地执行报告回填，Remote 未直接操作设备或读取本地截图文件。
- **构建来源：** PR #888 分支 `fix/about-logo-transparent-8052`，精确 HEAD `21d3905e7065bfa0721fe113c957ad0fdfd2d6d6`；对应改动现已 squash 合入 master，合并提交 `be81854fb56b33ca359ca3fb11fef537187c3d01`。
- **设备包：** `2.0.0+8051`，applicationId `com.nihaisha.nihaisha_app`，APK SHA-256 `1975e99d3919e838792c41caca061e05cfa7f9df0be77600f803f16f7a999f9a`；signer SHA-256 `c49d9270147c00f1ed48fd6a3d50a31786126b1d62e134188706950a6f70507d`。安装后从 `/data/app` 拉回 APK，与本地包 SHA 逐字节一致。
- **无损门禁：** `adb install -r` PASS；未卸载、未清数据、未换签名；授权 Token 保持原样；ACTIVE generation `local-embedding-1796989903301446` / 6801 vectors 只读核验且未改变。
- **视觉验收：** About Logo 浅色主题 PASS、深色主题 PASS；真实 Alpha 边角无白色方块，红色标志及抗锯齿边缘完整。About 页面浅色白底 PASS、深色深底 PASS，无整页红色背景。
- **授权键盘：** NOT_APPLICABLE。设备已有有效专业版授权，Token 输入区域按既有规则隐藏；未撤销授权、未清数据以制造测试条件。
- **设备截图：** `D:\app\output\find-n2\2026-12-13-logo-branch\about-light-8051.png`、`about-dark-8051.png`、`settings-auth-hidden-8051.png`。用户报告称临时目录及 job tmp 文件均已清理。
- **本地分支清理：** 本轮 `git branch --merged origin/master` 仅包含当前 master，无可删除的已合并本地分支；仍被 worktree 使用的分支保留，未删除脏工作区或远端分支。
- **不升级状态的项目：** 本次仅验收 About Logo/背景、授权区域隐藏状态和数据无损。D3 结构化回复在 8051 上尚未重测；D5 性能、D6 自然 BUILDING/force-stop 续建、Cloud 生成 + Local Embedding 仍 MISSING/UNKNOWN。ACTIVE=6801 不得删除以制造场景。
- **下一轮：** 先完成 PR #889 在同步后 HEAD 的 Branch validation、Flutter regression、Android arm64/JVM、PR required gate、Fork License；合并后检查最终 master Push CI。随后使用 `2.0.0+8052` 原签名本地构建，设备重新核对 versionCode/signer，原位升级后优先复验 D3 的文本结构化响应、Markdown 展示和索引静默行为；图片/音频、索引性能/续建与 Cloud+Local Embedding 分别按真实设备证据记录，不以 CI 代替。


## 31. 2026-12-14 8052 版本源合入与 4096-token 修复交接

- **版本源集成：** PR #890 已 squash 合入 master，merge commit `ad21f3aaa7bdffe681e506cc5ec5ef7e79f9551e`；`pubspec.yaml`、README、版本规范、设备交接单和 AI 执行台账均为 `2.0.0+8052`。PR #890 exact HEAD 五项门禁全 SUCCESS，合并后的 master Push Flutter regression、Android arm64/JVM、Fork License 也全 SUCCESS。
- **下一项代码修复：** PR #891 在同步 #890 新主线后，修复 Native 当前 KV token count UNKNOWN 时仍追加最长 7,000 字符检索正文的问题；同时保留所有历史消息，不缩短历史、不引入新模型/Tokenizer/配置。
- **设备包边界：** 8052 还不是 APK，也没有安装。必须等 #891 合并并通过其最终 master Push CI 后再构建；正式包使用现有本地原签名材料，不使用 Actions ABI 验证 APK。
- **保持数据：** Find N2 当前 8051 的用户实测 SHA/signer、专业版授权 Token、E4B、EmbeddingGemma 与 ACTIVE=6801 全部保留。下一轮只允许同签名、versionCode=8052 的 `adb install -r`，禁止卸载、清数据、删除 ACTIVE 或换签名。
- **待验收：** D3 结构化文本/Markdown 真实设备答复、Native 实际 KV token count 与 4096 限额、索引耗时/温度/峰值内存、自然 BUILDING 中断/续建、图片音频以及 Cloud 生成 + Local Embedding仍为 MISSING/UNKNOWN；本次 About Logo/背景 PASS 不替代这些项目。


## 32. 2026-12-14 Find N2 2.0.0+8052 实机回归记录（用户提供的本地执行报告）

- **证据来源与边界：** 本节依据用户提供的 Claude Code 设备验收报告回填；Remote 未直接连接 Find N2、未读取本机 APK/日志/截图文件。没有附带/读取到的原始设备文件不作独立复核声明。
- **设备与包身份：** Find N2 / PGU110，设备标识 `b2b45b8f`；package `com.nihaisha.nihaisha_app`；`2.0.0+8052` / versionCode `8052`；APK SHA-256 `8a87b17c50a8e3c559a3b2c3a518619a5c868fbd0dea22297d6e41fabd37a641`；signer SHA-256 `c49d9270147c00f1ed48fd6a3d50a31786126b1d62e134188706950a6f70507d`。报告称为本地 WSL 构建、非 Actions ABI 包。
- **无损升级：PASS（据报告）。** 8051 → 8052 仅使用 `adb install -r`，安装成功；从设备 `/data/app` 拉回的 base.apk 与本地 APK SHA 一致。未卸载、未清数据、未更换签名。
- **D1 启动/授权：PASS（据报告）。** 多次冷启动未出现授权丢失或核验错误；现有专业版 Token 长度 708 bytes 且前后未变。
- **D2 Token 限额：PASS（短上下文范围）。** 同会话 3 轮连续问答完成，无 `INVALID_ARGUMENT: Input token ids are too long`；Native KV token observation=0 / OBSERVED，ModelInfo max context=UNKNOWN，按既有 4096 hard-cap 兜底。未构造接近 4096 的长历史，且知识检索结果两轮均为 NO_RESULTS，因此不能把 7000 字符 RAG 裁剪场景升级为设备 PASS。
- **D3 结构化文本回答：PASS（本次文本范围）。** 两轮结构化中文回答均通过现有 V1 Codec/Adapter 并正常写入历史；第二轮脱敏 TRACE `30d85c0fa19251e43f48566e7e87dd49` 共 16 个事件均 SUCCEEDED；NATIVE_INFERENCE 约 80.1 秒。每个 requestId 仅一组 PENDING + TERMINAL，没有自动重放。
- **Markdown：PASS（据报告）。** 项目符号和粗体正常渲染，没有裸露 `**` 或代码围栏。
- **D4 Settings → AI 状态同步：PASS（据报告）。** 设置页加载 E4B 后返回 AI 页面，显示实际 CPU 运行状态，输入框可用；没有第二个导入/加载入口。
- **图片理解：PASS（单张合成图范围）。** E4B 正确描述合成测试图中的绿框、浅蓝底、黄圆及测试文字；测试图片已从设备删除。
- **音频理解：REJECT。** 使用 App 麦克风录音路径测试；第 1 次出现 `REASONING_RESPONSE_INVALID_JSON`。第 2/3 次 transcript 与上一轮中医回答完全重合，未包含实际播放的“一二三四五 / 天气晴朗”语句。说明结构化响应被接收不代表音频被正确识别。当前不能确认根因是录音文件采集、Native AudioFile 输入还是模型受历史对话干扰；不得把该项降级为 UNKNOWN 或 PASS。
- **D5 性能：UNKNOWN / 部分观测。** 单轮 E4B 推理约 76–95 秒；报告记录 PSS `2,662,408 KB`、RSS `2,792,700 KB`、电池温度 `28.8 °C`、设备热区 `35.5–37.0 °C`。缺少经校准的峰值采样、完整采样区间及索引期数据，不能据此得出峰值内存或索引性能结论。
- **D6 索引构建/断点续建：MISSING。** 本轮没有自然出现新的 BUILDING generation，因而没有索引耗时、Chunk/Batch 统计、索引期温度或 Native Embedding 初始化次数，也没有在已提交批次后 force-stop 并恢复。未删除/重建既有 ACTIVE。
- **首次索引耗时：MISSING。** 既有 ACTIVE generation 已存在，未触发完整首次构建；不能用“首问不卡住”替代全量索引耗时。
- **Cloud 生成 + Local EmbeddingGemma：MISSING。** 设备无 Cloud Provider/凭据配置；未导入测试凭据、未绕过授权。固定 Local EmbeddingGemma 的 Cloud 生成场景未在本轮运行。
- **运行时和数据保持：PASS（据只读设备报告）。** E4B 文件大小 `3,659,530,240 bytes`、EmbeddingGemma `164,626,432 bytes`，Token 708 bytes 均未变化；ACTIVE generation `local-embedding-1796989903301446` / `active` / 6801 vectors 全程未变化。无数据库清理、无模型重导入。
- **清理：PASS（据报告）。** 本轮 job 临时目录、中间 JSON 和合成测试图源文件已删除；设备证据保留在 `D:\\app\\output\\find-n2\\2026-12-14-8052\\`。报告称本地合并分支列表仅 master；本轮临时 worktree 已删除，用户未合并/脏 worktree 未触碰。
- **当前结论：** 8052 解决/验证了文本结构化回答、短对话 Token 处理、Settings→AI 同步、图片理解与 Markdown 展示；音频是本轮唯一明确 REJECT。索引性能/续建、接近 4096 的长上下文、Cloud+Local Embedding 仍为 MISSING/UNKNOWN。任何代码 PR、CI 或提示词修改均不能自动把音频实机状态改为 PASS。
- **下一步：** Remote 修正现有 E4B ASR 指令，要求当前音频优先、简体中文逐字转写并隔离历史上下文（不改 Native WAV 路径、V1 校验或授权）；PR 合并后用明确可听见的测试语句再次执行同一设备录音路径。索引项目必须等待自然 BUILDING 条件，不得删掉现有 6801 ACTIVE 以人为制造测试数据。


## 33. 2026-12-14 8052 安装后下一次 8053 音频修复复测交接

- **当前安装基线：** Find N2 / PGU110 已安装 `2.0.0+8052`，APK SHA-256 `8a87b17c50a8e3a559a3b2c3a518619a5c868fbd0dea22297d6e41fabd37a641`，signer SHA-256 `c49d9270147c00f1ed48fd6a3d50a31786126b1d62e134188706950a6f70507d`。Token、E4B、EmbeddingGemma、ACTIVE=6801 均须保持。
- **下一包：** `2.0.0+8053`，versionName 仍是 2.0.0；只递增 versionCode，不改变 applicationId、签名、数据库 schema 或产品功能。该版本为 PREPARATION / NOT RELEASED。
- **远端先决条件：** PR #893 已于 `a72cac594c4877c12a5e8e0e9859a334a59f5f7d` 合并；PR #895 已于 `7f35eb34c59ac8a3670e76790a363054345338a5` 合并。#895 精确 HEAD `7ff08d6e09b09a939c9a2b8bb2870fed2e336cd6` 的 Branch validation、Flutter regression、Android arm64/JVM、PR required gate、Fork License 五项全部 SUCCESS。设备构建仍须重新读取当前最新 master SHA，并确认该 SHA 的 Push Flutter、Android arm64/JVM、Fork License 全部 SUCCESS。
- **本地构建与覆盖：** 从最新 master fetch --prune 后构建，使用本机既有 Debug keystore 与匹配的生产 Key Ring。构建前只读核验设备 versionCode=8052、applicationId、signer、Token/模型 SHA；构建后核验 8053 APK 的 SHA、签名和 arm64-v8a；只执行 `adb install -r`。禁止卸载、清数据、重新导入模型或 Token、删除 ACTIVE generation。
- **音频复测：** 用扬声器播放并录制“ 一二三四五，今天天气晴朗 ”，检查录音路径的 PCM WAV 采样率/声道/位深/数据大小，并确认 `attachmentResult.transcriptDraft` 与音源内容一致。不能只看 V1 JSON 合法；必须通过完整 Codec/Adapter、正常展示和历史持久化。若仍复读历史文本，保留一次性本地脱敏诊断证据，进一步区分录音采集、Native AudioFile 输入和 E4B 音频理解，禁止先放宽结构化校验。
- **其他缺口：** D5 峰值内存/温度校准、D6 自然 BUILDING/断点续建、长上下文近 4096、Cloud 生成 + Local Embedding 仍须单独复测，不能因音频项通过而升级。


## 34. 2026-12-15 Find N2 2.0.0+8053 实机结果与 Assistant 语音输入决策

- **设备与包身份：** Find N2 / PGU110；`2.0.0+8053` / versionCode 8053；package `com.nihaisha.nihaisha_app`；APK SHA-256 `00a6388690485c6105cbbfcc2df7013b2479e110a9c4d301a9aa38851a852c74`；signer SHA-256 `c49d9270147c00f1ed48fd6a3d50a31786126b1d62e134188706950a6f70507d`；仅 arm64-v8a；`apksigner verify` PASS。
- **无损升级与数据保全：PASS（据用户本地报告）。** 8052→8053 `adb install -r` 成功；设备回拉 base.apk 与本地 APK 逐字节一致。Token 708 B、E4B 3,659,530,240 B、EmbeddingGemma 164,626,432 B、ACTIVE generation `local-embedding-1796989903301446` / 6801 vectors 未变。会话 65→67、消息 64→78，仅包含测试新增。
- **音频结果：REJECT。** 首次转写插入音源没有的“你好”，segments 又复述同一转写；同会话第二次音频复读上一轮文本，被 `REPEATED_OUTPUT_LOOP` 正确拒绝。实际录音已拾取音源，排除早前 PC 虚拟声卡造成的假阴性；当前语音识别质量/交互不符合用户要求。
- **用户决策：** Assistant 对话统一使用文字输入，关闭对话页麦克风/录音/音频附件输入和 Cloud Audio 对话派发。保留文字输入、原有图片附件、历史记录/读取兼容、E4B/Embedding 固定模型及其它非 Assistant 音频能力。不得继续调试 ASR 来恢复语音问答，不删除数据库历史记录或全局音频资源。
- **性能状态：UNKNOWN。** 用户报告约 75 秒/轮；本轮设备运行状态报告为 CPU，但缺少 preferredBackend、GPU 初始化 fallback reason、ROUTE/RETRIEVAL/MODEL_INPUT/NATIVE_INFERENCE 分阶段耗时及首 Token/完整输出耗时。先由本地只读 TRACE 查明 CPU 是用户偏好还是 GPU fallback，使用同一文字请求对现有 GPU/CPU 路径作等价测量；不得降低输出质量、模型、证据量或结构化校验。
- **D5/D6 和 Cloud：** D5 MISSING/UNKNOWN（无校准峰值内存/完整热量轨迹）；D6 MISSING（未自然出现 BUILDING，无新索引完成/断点续建证据）；Cloud 生成 + Local Embedding 仍 MISSING。既有索引构建设计是在回复完成后启动，不能直接归因当前轮 75 秒等待。
- **清理：PASS（据用户报告）。** `git branch --merged origin/master` 仅 master，无已合并分支需要删除；本轮临时 worktree、任务临时目录、测试音频/XML 已清理；TRACE 已关闭；PC 音频端点还原。铃声通道调试期可能曾提升到 16/16，原值未记录，不能声称精确恢复。


## 35. 2026-12-15 8054 Assistant 文字输入修复无损验收交接

- **下一包：** `2.0.0+8054`，只递增 versionCode；versionName、applicationId、signer、数据库 schema、Token、E4B、EmbeddingGemma 和 ACTIVE generation 不变。PREPARATION / NOT RELEASED。
- **代码范围：** Assistant 输入只保留文字与既有图片；删除 Assistant 录音器、麦克风入口、录音状态/临时文件与 Cloud Audio dispatch。保留旧音频数据/DTO/Codec 读取兼容，不删除其它页面或媒体功能。
- **验收：** 精确 PR HEAD 五项门禁全部 SUCCESS，合并后最终 master Push Flutter / Android arm64-JVM / Fork License 全部 SUCCESS。8054 安装前后核对 Token、模型 SHA/mtime、ACTIVE=6801；只允许原 signer `adb install -r`。
- **交互测试：** Assistant 对话页无麦克风/录音提示；文字问答正常并通过现有 V1 Codec/Adapter 和历史持久化；原有图片输入路径仍可用；历史记录打开/恢复正常；确认不会创建录音文件，不会调用 Cloud Audio 任务，不会在旧附件路径执行音频 Native 推理。
- **性能测试：** 使用现有 Debug TRACE 对同一文字请求记录 ROUTE、RETRIEVAL、MODEL_INPUT、NATIVE_INFERENCE 的阶段耗时、backend、preferredBackend、backendFallbackReason、Native token count 和首/末输出时间。对当前已支持的 GPU/CPU 进行等价 A/B，保存结果并恢复设备原偏好。不得清除 ACTIVE 或用更小模型/降低输出/减少证据进行对比。