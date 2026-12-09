# 研纪 AI 授权离线签发

本工具只负责验证用户从 App 导出的设备申请码，并签发绑定该设备的 AI 授权令牌。**不使用销售订单、不核验付款、不接入支付平台或账号服务。** App 内容默认免费；用户需要 AI 功能时向发行方申请授权即可。

## 用户操作

1. 用户打开 App「设置 → 专业版授权 → 生成设备申请」，复制 `YANJIR1...` 申请码并发给发行方。
2. 发行方使用本工具签发 `YANJI1...` 令牌，并通过约定渠道回传给用户。
3. 用户在 App 授权页导入令牌。令牌只绑定生成申请码的设备。

## 发行方首次准备

Python 3.12+：

```bash
python -m pip install -r tool/license_issuer/requirements.txt
python tool/license_issuer/issuer.py keygen --key-id yanji-2026-12-09
```

私钥和密钥环默认保存在 `~/.yanji-license-issuer/`，不进入仓库、GitHub Secret、APK 或聊天记录。发行方公钥配置到 App Release 的 `YANJI_LICENSE_KEY_RING`；Secret 只放公钥，不放私钥。私钥使用独立口令加密，并在不同介质保留备份。

## 每次签发

将用户提供的完整申请码保存为 `request.txt`，执行：

```bash
python tool/license_issuer/issuer.py issue \\
  --request-file request.txt \\
  --key-id yanji-2026-12-09 \\
  --private-key ~/.yanji-license-issuer/keys/yanji-2026-12-09.private.pem \\
  --out active_license.token
```

工具提示输入私钥口令。成功后把 `active_license.token` 交还用户。也可省略 `--out`，令牌会输出到终端。不要把令牌提交到仓库或公开渠道。

签发器会校验申请格式、App/Product ID、P-256 设备公钥、指纹和设备私钥持有证明；同一申请重复提交会幂等返回原令牌。默认发行记录 ID 由申请 `request_id` 自动生成，不需要用户提供订单号。历史 `--order-id` 参数仅为兼容旧记录保留，不代表销售订单或付款状态。

新令牌固定为 `protocol_revision=2`、`features=["ai_access"]`，使用现有 Ed25519 发行密钥签名并绑定设备。不会改变客户端 Token 格式、设备密钥或授权门禁。

## 重新申请 / 更换设备

设备密钥丢失或更换设备时，用户在新设备重新生成申请码，发行方按普通首次签发流程签发新令牌。离线永久令牌不能远程即时撤销；旧设备若仍可运行，旧令牌仍可能有效。不要把发行端记录状态误认为远程撤销。

## 本地记录

默认 SQLite 文件：`~/.yanji-license-issuer/data/orders.sqlite3`（沿用旧文件名以兼容已有记录）。其中保存申请 ID、申请摘要、设备指纹、Key ID、签发时间和令牌，用于防重复签发及审计；不保存客户姓名、手机号或聊天内容。不要删除旧数据库来“重置”发行记录。

## 安全边界

- 生产私钥只在发行方受控设备上使用；不上传 GitHub、不发给用户。
- App Release Key Ring 只包含公钥，按 `docs/release-license-keyring-configuration.md` 配置。
- 发行密钥必须备份并验证可恢复；遗失私钥将无法继续签发。
- 客户端离线验签，发行端无法即时远程撤销已发出的永久令牌。
- 本工具只签发 App 内统一 `ai_access` 权益，不拆分本地/云端/Embedding 等子权益。
