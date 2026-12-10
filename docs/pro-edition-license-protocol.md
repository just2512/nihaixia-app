# 研纪专业版永久授权协议（v1.3）

> 状态：协议实现规范；**尚未达到商业发行条件**。Token wire format 与 protocol_revision 仍为 v1.3/v2；AI 使用范围按 `docs/pro-edition-architecture-constraints.md` v1.4 §18 扩展。本文件定义签名授权载荷，架构文档定义运行时覆盖范围。若细节冲突，以当前架构约束为准。测试密钥与测试向量不得用于生产。

| 项目 | 值 |
|---|---|
| App ID | `com.nihaisha.nihaisha_app` |
| Product ID | `yanji_pro_lifetime` |
| Token 前缀 | `YANJI1` |
| 申请前缀 | `YANJIR1` |
| Protocol revision | `2`（兼容读取修订 1） |
| 签发模型 | 用户申请设备码、发行方离线签发、客户端离线验签 |
| 设备密钥 | Android Keystore P-256 / ECDSA SHA-256 |
| 发行者签名 | Ed25519 |


## 1. 产品与唯一 AI Feature

协议修订 2 的唯一可签发 AI Feature 为：

| Feature ID | 含义 | 修订 2 |
|---|---|---|
| `ai_access` | App 全部获准 AI 模型调用资格（本地/云端生成模型、多模态、Embedding、Reranker） | 唯一允许签发及授权的 Feature；具体运行时和任务配置由架构 v1.4 管理 |

协议修订 1 的历史 Feature `ai_advanced`、`contextual_assistant` 仍作为兼容输入识别，不再作为独立权益：
- 修订 1 Token 只要包含其中任意一个已签名 AI Feature，即映射为单一 `ai_access`；
- 修订 1 Token 不含两者时不授予 AI 访问；
- 修订 1 只允许历史验证，不再由当前 Issuer 新签发；
- 修订 2 只接受 `ai_access`，不得签入旧 ID 或其他保留 Feature。

修订 2 客户端权益计算：

```text
GrantedAiAccess =
  TokenSignatureValid
  AND TrustedIssuer
  AND SupportedProtocolRevision
  AND CorrectProductAndApplication
  AND DeviceBindingValid
  AND (
    protocol_revision == 2 AND features contains "ai_access"
    OR
    protocol_revision == 1 AND features contains "ai_advanced" or "contextual_assistant"
  )
```

未知 Feature 只记录诊断、不授予；签名、字段结构、类型和重复 ID 的格式检查继续执行。协议修订 2 的发行端签发集合固定只有 `ai_access`。

## 2. 设备授权申请：YANJIR1

### 2.1 格式与签名

```text
YANJIR1.<base64url(canonical_request_payload)>.<base64url(ecdsa_p256_der_signature)>
```

- Request Payload 使用 UTF-8、无 BOM、RFC 8785 JCS 规范化 JSON。
- Base64URL 使用 URL-safe 字符集且无填充。
- 设备私钥为 Android Keystore P-256 / secp256r1，签名为 ECDSA + SHA-256，ASN.1 DER 编码。
- 申请签名输入为 ASCII `YANJIR1.` + 原始申请 Payload Base64URL 段；验签端使用原始段，不解析后另行序列化验签。
- Request nonce 是客户端生成的 32 字节 CSPRNG 随机值，不是服务器挑战，也不代表在线防重放。

### 2.2 Request Payload 字段

| 字段 | 规则 |
|---|---|
| `schema_version` | 整数 1 |
| `request_id` | UUID，单次申请唯一 |
| `request_nonce` | 32 字节 CSPRNG，Base64URL 无填充 |
| `app_id` | 精确等于 App ID |
| `product_id` | 精确等于 Product ID |
| `issued_at` | UTC ISO-8601，仅用于审计 |
| `device_public_key_spki` | 完整 P-256 SPKI DER，Base64URL 无填充 |
| `device_key_sha256` | SPKI DER 的 SHA-256 指纹 |
| `device_key_security_level` | SOFTWARE / TRUSTED_ENVIRONMENT / STRONGBOX / UNKNOWN 客户端报告值 |

发行端必须校验申请字段、SPKI 曲线/编码、指纹重算和设备签名。安全级别只是客户端报告元数据，不是 Android Key Attestation，也不是远程硬件证明。

### 2.3 发行端防重放与幂等

发行端数据库必须持久化 `request_id`、`request_nonce`、完整申请令牌 SHA-256（`request_sha256`）、订单 ID 和处理结果，并设置唯一约束：

1. 同一 `request_id` + 同一发行记录 ID + 同一 `request_sha256` 重复提交，幂等返回原签发结果。
2. 同一 `request_id` 对应不同发行记录 ID 或不同申请摘要，必须拒绝。
3. 每份设备申请默认独立生成发行记录 ID；更换设备时提交新申请并按普通流程签发。
4. 历史 `order_id` 字段及数据库表名仅为兼容保留，不构成销售订单、付款核验或账号体系。

客户端不持久化 pending request，也不做最终 Token 的 request nonce / request hash 匹配。Nonce 仅用于发行端去重和审计。

## 3. 永久授权凭证：YANJI1

### 3.1 外层格式和签名输入

```text
YANJI1.<base64url(canonical_payload)>.<base64url(ed25519_signature)>
```

Payload 使用 RFC 8785 JCS 规范化 JSON，UTF-8、无 BOM。签名输入固定为：

```text
UTF8("YANJI-PRO-LICENSE-V1\0") || canonicalPayloadBytes
```

Token 外层仍使用 `YANJI1`，但签名域前缀采用独立且固定的 `YANJI-PRO-LICENSE-V1\0`。验签端必须先按 JCS 重新计算 canonical bytes，并确认 Token 内 Payload 段就是该 canonical byte sequence；不得使用 `YANJI1.` + 原始段作为签名输入。

`features` 必须按字典序排序且无重复。字段类型固定，不使用不必要浮点数。Python Issuer 与 Dart Verifier 必须共享合法/非法向量。

### 3.2 Payload 字段

| 字段 | 规则 |
|---|---|
| `schema_version` | 整数 1 |
| `license_id` | 唯一授权 ID |
| `order_id` | 历史兼容字段；默认写入 `REQ-<request_id>` 发行记录 ID，不代表销售订单 |
| `product_id` | 固定 Product ID |
| `protocol_revision` | 整数；当前客户端只接受支持集合中的值 |
| `app_id` | 固定 App ID |
| `perpetual` | 必须为 true |
| `features` | 签名覆盖的 Feature ID 列表 |
| `device_public_key_sha256` | 当前设备公钥 SPKI DER 的 SHA-256 指纹 |
| `request_id` | 发行记录关联 ID |
| `issuer_key_id` | 发行者 Key Ring ID |
| `issued_at` | UTC 审计时间，不是过期时间 |

最终 Token **不得包含** `request_nonce`、`request_sha256`、设备报告安全级别或客户端 pending request 数据。它们属于申请和发行端记录，不是客户端授权匹配条件。

### 3.3 时间语义

- 首期没有 `expires_at`，永久授权不依赖客户端系统时钟。
- 不因 `issued_at` 晚于设备时间而拒绝。
- 不因设备时间回拨而拒绝。
- 不用 `issued_at` 推导过期或授权期限。

## 4. 协议修订兼容规则

客户端至少包含：

```text
minimumSupportedProtocolRevision = 1
supportedProtocolRevisions = {1, 2}
```

验证必须同时满足：修订号不低于最低支持修订，且属于支持集合。禁止使用 `revision >= currentRevision` 自动放行未来修订。

修订 1 与修订 2 均必须可验证。修订 1 按第 1 节兼容映射为统一 AI 权益；修订 2 只认 `ai_access`。常规 App 升级不得使仍受支持的旧 Token 失效；不得把修订 1 的签名字段按修订 2 重新解释。只有协议存在明确安全缺陷并经单独决策提高最低支持修订时，才淘汰旧格式。

## 5. Key Ring 与发行者轮换

Key Ring 由构造注入 `LicenseVerifier`，不得在 Verifier 中写测试专用分支。

| Key 状态 | 客户端验签 | 新签发 |
|---|---|---|
| active | 接受 | 允许 |
| standby | 接受 | 私钥启用后才允许 |
| retired | 接受历史凭证 | 禁止 |
| revoked / compromised | 拒绝该 Key 的全部凭证 | 禁止 |

测试公钥只能注入 Unit Test；Debug 如需测试激活，应装配独立 Debug Key Ring；Release 只装配生产公钥。Release 不得信任测试 issuer ID 或测试公钥。

备用 Key 只有在真实备用公钥已经预置于客户端时才有效。吊销某发行者 Key 会影响该 Key 签署的全部 Token；离线客户端只有更新 App 才能执行新 Key Ring 策略，无法实时远程撤销。吊销后必须按订单证据为真实客户重新签发。

## 6. 客户端 Token 存储与激活

### 6.1 存储

第一版只持久化一份已签名 Token 文件：

```text
context.noBackupFilesDir/yanji_license/active_license.token
```

- 路径由 Android Context 动态取得。
- 不使用独立 SQLite 授权库。
- 主数据库 `nihaisha.db` 维持 version 7，不新增授权表或迁移。
- 不保存 `is_pro` 或独立可授予权益的 Feature 列表。
- 进程启动时必须重新验签，内存快照只用于当前进程。

### 6.2 原子替换

导入新 Token 时先验证签名、Key Ring 状态、协议修订、Feature 结构、App ID 和设备公钥指纹；验证完成后通过 Android AtomicFile 或等价同目录 fsync + 原子替换写入。验证失败或写入失败必须保留旧 Token。禁止先删除旧 Token 再写入新 Token。

新 Token 是完整授权替换，不做 Feature 并集；若新 Token 权益少于旧 Token，必须展示将失去的 Feature 并由用户明确确认。

### 6.3 设备密钥接口

必须区分：

- `getDeviceKey()`：get-only，不存在时返回 keyMissing。
- `createDeviceKeyForActivation()`：仅用户主动生成激活申请时调用。
- `signActivationRequest()`：只用既有密钥，不自动生成替代密钥。
- `checkPrivateKeyUsability()`：本地挑战签名检查，不创建或替换密钥。

启动、验签、Token 导入和后台检查全部 get-only。Keystore alias 丢失或失效时不能自动创建替代密钥并沿用旧 Token。

## 7. Key/Token 验证结果

Verifier 至少区分：

- invalidFormat / invalidPayload / unsupportedSchema
- unknownIssuer / issuerCompromised / invalidIssuerKey / invalidSignature
- unsupportedRevision / wrongProduct / wrongApplication / wrongDevice
- revoked
- valid / validWithUnsupportedFeatures / validWithoutGrantedFeatures

未知或协议尚未允许的 Feature 只记录诊断、不授予；修订 2 只产生单一 `ai_access` 运行时权益，修订 1 的两个历史 AI Feature 按第 1 节兼容映射。未知发行者、错误签名、错误设备指纹和不支持协议修订必须拒绝。

## 8. 尚未完成的发布条件

本规范及测试向量通过不等于允许生产发行。生产发行仍需：真实发行者 Key Ring 和私钥离线备份/恢复演练、Release fail-closed 行为测试、权属证据、隐私/用户协议和发行渠道审查。所有尚无源码、CI 或设备证据的项目继续保持 MISSING / UNKNOWN。

## 9. 2026-11-28 v1.4 AI 使用范围补充（不改变 Token 协议）

本节记录 v1.4 架构对唯一 AI Feature 使用范围的扩展。它不修改 Token 前缀、canonical payload、签名输入、protocol_revision、旧 Token 兼容映射、Key Ring、设备绑定或 TokenStore 格式。

- 修订 2 仍只签发 ai_access；修订 1 仍按第 1 节兼容映射到同一 ai_access。没有 cloud_ai_access、embedding_access、reranker_access 或其他按模型任务拆分的签名权益。
- ai_access 表示本 App 全部获准 AI 模型调用的专业版资格，包括用户配置的本地/云端生成模型、多模态模型、Embedding 和 Reranker；用户实际选择哪些模型/供应商由专业版架构 v1.4 的任务模型配置管理。
- 运行时调用必须同时满足已验证的 ai_access 与用户保存的统一 AI 总开关开启。该开关只是用户偏好，不写入 Token、不独立授予权益；授权无效时即使偏好保留为 true，也必须 fail-closed。
- Android Native LiteRT 的模型访问继续由 AiModelAccessGate 在 Native 模型边界实施；云端 HTTP、云端多模态和云端 Embedding/Reranker 通过受控 Model Gateway 在每次请求前检查同一 EntitlementService 状态与用户开关。Provider Adapter 不能成为绕过 Gate 的可直接调用入口。
- 模型能力探测、模型名推断、供应商间/本地与云端自动切换均不属于协议或授权职责；实际任务错误由所选模型调用返回。
- AI 开关关闭或授权失效不删除 Token、模型、供应商凭证、索引或用户历史；禁止新调用，并按架构 v1.4 规定处理正在执行中的 Native/HTTP 请求状态。