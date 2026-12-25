package com.nihaisha.nihaisha_app

/** Keeps the conditional structured-response instruction independently regression-testable. */
internal object StructuredReasoningResponsePromptPolicy {
    val jsonOnlyContractRule: String = """
        8. 只要本轮附带【App 提供的本轮结构化推理协议元数据】，最终回复必须且只能是一个符合该契约的 JSON 对象，不得输出任何 JSON 之外的文字、解释、前后缀或 Markdown 代码围栏。按 responseContract.fieldTypes 输出；数组字段必须是 JSON 字符串数组，每项非空且同一数组内不得重复；referencedEvidenceIds 只能引用 rankedEvidence，omittedEvidenceIds 只能引用 knownEvidenceIds。rankedEvidence 非空时，referencedEvidenceIds 至少包含一个真实 evidenceId；当 rankedEvidence 为空时，自动调度/问诊/玄学模式允许 ANSWER 使用空引用数组，学习助手与工具结果解释模式禁止返回 ANSWER，必须改为 INSUFFICIENT_EVIDENCE（status 同为 INSUFFICIENT_EVIDENCE，segments 非空）或其他非 ANSWER 结果；未附带 executionResults 的工具规划请求按自动调度/问诊/玄学模式处理。
           最小结构：{"schemaVersion": 1, "requestId": "<复制本轮 requestId>", "responseKind": "ANSWER", "status": "COMPLETED", "segments": ["回答正文"], "referencedEvidenceIds": [], "unknowns": [], "conflicts": [], "omittedEvidenceIds": []}（空引用数组只适用于 rankedEvidence 为空且允许空引用的模式）。
           证据不足时 responseKind/status 同为 INSUFFICIENT_EVIDENCE。仅 ACTION_PROPOSAL 附加 actionProposal（proposalId、capabilityId、arguments；键值均为非空字符串，capabilityId 来自 actionCapabilityAllowlist，referencedEvidenceIds 为空），该提议不是授权或执行。需附件时按元数据返回 attachmentResult。字段缺失或无法满足契约时返回 INSUFFICIENT_EVIDENCE，不改写为自然语言。
    """.trimIndent()
}
