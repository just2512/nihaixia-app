# Find N2 真机 Embedding 六项 TRACE（Stage 5 设备实测）

- 日期：2026-12-04
- 执行方式：`adb shell am instrument -w -e modelPath /data/local/tmp/embeddinggemma-2-text-270m.litertlm com.nihaisha.nihaisha_app.test/androidx.test.runner.AndroidJUnitRunner`
- 结果：`OK (6 tests)`，`Time: 23.372`，6/6 全 PASS（`......`）

## 绑定指纹

| 项 | 值 |
|---|---|
| 代码基线 commit | `master@70a28d7f4b686ecd9b8949b621ba0f86f608c44e` |
| app-debug.apk SHA256 | `3f023a96ee81d2c89c641d3a794e312454b2d88ce5c3124987d3e409d1c09ef2` |
| app-debug-androidTest.apk SHA256 | `8c1f74ff3d98f8a3eb8d89701fac0466b0050a2431aeb28c24ed75f4cb2bbc0b` |
| 设备 | `b2b45b8f` / OPPO `PGU110`（Find N2）/ Android `16`（SDK 36） |
| 模型文件 | `embeddinggemma-2-text-270m.litertlm`，SHA256 `2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb`，size `164626432` |

## 六项实测值（从 `EmbeddingDeviceTrace` logcat 原文摘录）

| # | 项 | 实测 | 判定 |
|---|---|---|---|
| 1 | 单条维度/范数 | `dimension=768`，`l2norm=0.99999985` | **OBSERVED** |
| 2 | Batch 3 基数/维度一致 | `count=3 dimension=768` | **OBSERVED** |
| 3 | L2 normalize | `dimension=768 l2norm=0.99999965`（单位范数） | **OBSERVED** |
| 4 | Batch20 峰值内存 | `nativePss before 447688kB / peak 488280kB / after 485348kB` | **OBSERVED** |
| 5 | 温度 | thermal_zone36=`49.7C`、34=`47.7C`、29=`45.3C`、42=`44.6C`…（`-273.0C`/`0.0C` 为无感测/厂区） | **OBSERVED** |
| 6 | 生命周期/失败恢复 | before-init 抛 IllegalStateException ✓、double-init 抛 ✓、close 后 compute 抛 ✓、re-init+compute 恢复 `dim=768` ✓ | **OBSERVED** |

## 结论

- **输出维度 = 768**（此前 UNKNOWN，现已真机实测确认）。
- 输出**全有限**（`allFinite` 断言全过），且**已 L2 归一化**（default 与 normalize=true 均 ≈ 单位范数）。
- 生命周期契约（未初始化抛错 / 重复 init 抛错 / close 后抛错 / 重新 init 恢复）全部符合 SDK 语义。
- 峰值 nativePss ≈ 488MB（batch-20 采样），SOC 温度最高 zone36 = 49.7°C。
- **六项 TRACE 从 UNKNOWN 提升为 OBSERVED / PASS**；不把设备测量再标 UNKNOWN。

关联：此实测针对 `EmbeddingDeviceTraceTest`（master 现版），非生产接线；生产调度仍须复用 AiModelAccessGate + E4B 串行队列（后续独立任务）。