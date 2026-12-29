package com.nihaisha.nihaisha_app

/**
 * Keeps the conditional structured-response instruction independently regression-testable.
 *
 * Per-request field types, evidence rules, mode-specific empty-evidence policy
 * and the minimal envelope live in the Dart
 * ReasoningRequestPromptFormatter.responseContract and the ResponseFormat
 * JSON schema; this fixed rule only states the invariant boundaries and failure
 * semantics, so the system instruction does not duplicate the per-request contract.
 */
internal object StructuredReasoningResponsePromptPolicy {
    val jsonOnlyContractRule: String = """
        7. 只要本轮附带【App 提供的本轮结构化推理协议元数据】，最终回复必须且只能是一个符合该元数据 responseContract 的 JSON 对象，不得输出 JSON 之外的文字、解释、前后缀或 Markdown 围栏；同一数组内不重复；ACTION_PROPOSAL 只是提案，不是授权或执行，其 referencedEvidenceIds 必须为空，capabilityId 限于 actionCapabilityAllowlist；证据不足、字段缺失或无法满足契约时返回 INSUFFICIENT_EVIDENCE（status 同为 INSUFFICIENT_EVIDENCE，segments 非空），不改写为自然语言；需附件时按元数据返回 attachmentResult。
    """.trimIndent()
}
