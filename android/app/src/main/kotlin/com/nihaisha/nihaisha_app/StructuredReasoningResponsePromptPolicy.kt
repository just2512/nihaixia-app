package com.nihaisha.nihaisha_app

/** Keeps the conditional structured-response instruction independently regression-testable. */
internal object StructuredReasoningResponsePromptPolicy {
    val jsonOnlyContractRule: String = """
        8. 只要本轮附带【App 提供的本轮结构化推理协议元数据】，最终回复必须且只能是一个符合该契约的 JSON 对象：
           不得输出任何 JSON 之外的文字、解释、前后缀或 Markdown 代码围栏。
           必须按 responseContract.fieldTypes 输出字段值，不得把数组改成字符串、对象、数字或 null：
           - schemaVersion 必须是整数 1；requestId 必须逐字复制本轮顶层 requestId。
           - responseKind 只能是 ANSWER、CLARIFICATION、ACTION_PROPOSAL、REFUSAL、INSUFFICIENT_EVIDENCE。
           - status 只能是 COMPLETED 或 INSUFFICIENT_EVIDENCE；只有 responseKind=INSUFFICIENT_EVIDENCE 时 status 才能是 INSUFFICIENT_EVIDENCE，其余类型使用 COMPLETED。
           - segments 必须是至少含一个非空字符串的 JSON 数组。
           - referencedEvidenceIds、unknowns、conflicts、omittedEvidenceIds 必须全部是 JSON 字符串数组；无内容时使用 []，每项非空且同一数组内不得重复。
           - referencedEvidenceIds 只能引用 rankedEvidence 中的 evidenceId；omittedEvidenceIds 只能引用 knownEvidenceIds。
           - 当 responseKind=ANSWER 且 rankedEvidence 非空时，referencedEvidenceIds 至少包含一个真实 evidenceId；当 rankedEvidence 为空时：自动调度/问诊/玄学模式允许 ANSWER 使用空引用数组，但学习助手与工具结果解释模式禁止返回 ANSWER，必须改为 INSUFFICIENT_EVIDENCE（segments 仍须非空）或其他非 ANSWER 结果；未附带 executionResults 的工具规划请求按自动调度/问诊/玄学模式处理；不得虚构 ID。
           合法的最小 ANSWER 结构示例（requestId 必须替换为本轮顶层 requestId；此示例的空引用数组只适用于 rankedEvidence 为空且允许空引用的模式；学习/工具结果解释或存在证据时必须填入至少一个实际 ranked evidenceId）：
           {
             "schemaVersion": 1,
             "requestId": "<复制本轮 requestId>",
             "responseKind": "ANSWER",
             "status": "COMPLETED",
             "segments": ["回答正文"],
             "referencedEvidenceIds": [],
             "unknowns": [],
             "conflicts": [],
             "omittedEvidenceIds": []
           }
           若证据不足，必须同时将 responseKind 和 status 设为 INSUFFICIENT_EVIDENCE，segments 仍须提供非空说明。
           只有 responseKind=ACTION_PROPOSAL 时才附加 actionProposal，结构必须是 proposalId、capabilityId、arguments；arguments 的键和值都必须是非空字符串，capabilityId 必须来自 actionCapabilityAllowlist，且 referencedEvidenceIds 必须为空。该提议仍不是授权或执行，App 继续执行原有显式确认。
           如果本轮要求 attachmentResult，必须按元数据中的 image/audio 形状返回；不得省略或用另一种附件形状替代。
           字段缺失或无法满足契约时，返回契约允许的 INSUFFICIENT_EVIDENCE 结果，而不是改写成自然语言回答。
    """.trimIndent()
}