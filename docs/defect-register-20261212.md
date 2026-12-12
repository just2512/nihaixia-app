# Find N2 缺陷登记总表（2026-12-12）

- 基线：`4ac152460e7b69d7f401f65a8cda286ff80289fa`（main，含 #866）
- 设备：Find N2 / PGU110 / Android 16 (SDK 36) / ColorOS PGU110_16.0.5.1001(CN01) / 1080×2120 @450dpi
- 设备安装：`2.0.0+8050`，Debug signer `c49d9270147c00f1ed48fd6a3d50a31786126b1d62e134188706950a6f70507d`
- 资产：E4B `0b2a8980…`、EmbeddingGemma `2d079ee2…`、索引 `ACTIVE 6801` 均在
- 说明：**按 Jerry 指令，本地已停止一切代码修复；以下缺陷全部交由远端处理。**

## D1（严重）：App 退出再进入后专业版授权丢失，需反复重启才恢复

- **现象**：每次退出 App 再进入，专业版授权变为「暂时无法核验 / 暂时无法确认授权」，AI 被锁；连续重启多次后才恢复「已激活 · 永久授权」。
- **不是 Token 丢失**：`no_backup/yanji_license/active_license.token` 始终存在（708 bytes），issuer `yanji-2026-12-09`、`features=[ai_access]` 未变，Key Ring `active` 未变。是**运行时校验超时**。
- **代码证据**（`lib/services/entitlement_service.dart`）：
  - `initializationTimeout = 2s`（第 74 行），对 `getDeviceKey()`（133）、`checkPrivateKeyUsability()`（149/152）、`verify()`（166）每一步都套 `.timeout(...)`。
  - 任一步 `TimeoutException` → `_temporarilyUnavailable(LicenseFailureReason.initializationTimeout)`（171-175 行），界面显示「授权检查超时，请稍后重试」。
  - 全文件 **无任何自动重试/Timer/周期复检**（grep `retry|Timer|periodic|recheck` 无命中）；超时后只能靠进程重启重新走一遍。
- **推断根因（待远端定论）**：冷启动/后台恢复时原生 Keystore 首调超过 2 秒即被判超时；重启若干次直到某次在 2 秒内完成才恢复。属「校验预算过紧 + 超时后无重试/无降级」。
- **影响**：本地 AI 实际不可用；用户每次冷启动都可能被锁。

## D2（已修复，真机已验证）：E4B 输入超出 4096 token 上下文窗口

- 证据：`native_error_message` = `Failed to call nativeSendMessage: INVALID_ARGUMENT: Input token ids are too long. Exceeding the maximum number of tokens allowed: 4572 >= 4096`
- 根因：`LocalAiMessageInputPolicy.prepare` 只按字符限制（检索资料 7000 字符、元数据 24000 字符），无 token 预算。
- 修复：PR **#869**（CI 全绿）。真机验证：同一问句已出现 `NATIVE_INFERENCE SUCCEEDED`（此前从未成功）。

## D3（未闭合）：E4B 回复不是 JSON 对象，协议拒绝

- 证据：trace `1a2ab1860dcedd9875b356183304d401` → `MODEL_OUTPUT FAILED: REASONING_RESPONSE_INVALID_JSON`；debug 形状诊断（零内容）`len=239 shape=other`。
- 含义：模型回了约 239 字中文纯文本，既非 JSON 也非 Markdown 围栏。
- 已提交：PR **#870**（剥围栏容忍，CI 全绿——但本场景 shape=other，**不适用**）；PR **#871**（系统指令强制「只输出单一 JSON 对象」，待 CI/真机）。

## D4（未闭合）：AI 页加载 E4B 后状态不刷新，无刷新入口

- 现象：设置里加载 E4B 成功，回 AI 页仍显示「已导入，当前未运行」，输入框禁用，只能重启（重启又卸载 E4B）。
- 根因：`_status` 只在 `initState` 读一次（`local_ai_interview_screen.dart:657`）；`HomeScreen` 用 `IndexedStack` 常驻标签页；该横幅无刷新入口。
- 已提交：PR **#868**（加刷新按钮 + 配对测试，head `3d7b4078`，CI 运行中）。

## D5（观察项，未修复）：E4B 生成耗时约 75 秒

- 证据：`MODEL_INPUT 10:17.047 → NATIVE_INFERENCE SUCCEEDED 11:32.347`（约 75 秒，CPU 后端）。
- 用户侧表现为「正在回复」长时间无响应。是否可接受由远端判定（模型/后端/参数不在本次修改范围）。

## D6（历史项）：首次知识库索引构建 3.5 小时

- 证据：generation `local-embedding-1796989903301446`，0→6801 向量约 3.5 小时；logcat 反复 `XNNPack weight cache loaded` + `Replacing N nodes`。
- 远端已有 #855（generation 内复用 Engine）/#858（断点续建）；**真机耗时验收仍为 MISSING**（现有 ACTIVE 6801 直接复用，未触发全量构建）。

## D7（历史项，真机曾 PASS）：ROUTE→RETRIEVAL 卡死

- 历史 trace：`knowledge_retrieval:entered` → `RETRIEVAL SUCCEEDED` → `completed`（#862 生效）。最新主线复验仍待做。

## 当前远端 PR

| PR | 内容 | 状态 |
|---|---|---|
| #868 | AI 页刷新按钮 + 配对测试 | CI 运行中 |
| #869 | E4B 4096-token 上下文预算 | CI 全绿，真机已验证 |
| #870 | Markdown 围栏容忍 + 形状诊断 | CI 全绿（本场景不适用） |
| #871 | 系统指令强制 JSON-only | 刚推送 |

## 未做/待远端

- D1 授权超时：**未做任何修复**，交由远端设计（建议：放宽/分段校验预算、超时后自动重试或后台复检、避免把可恢复超时呈现为未授权）。
- D3 真机复验需装含 #871 的包；按指令本地暂停构建与安装。
