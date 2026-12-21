package com.nihaisha.nihaisha_app

import org.junit.Assert.assertTrue
import org.junit.Test

class StructuredReasoningResponsePromptPolicyTest {
    @Test
    fun requiresExactlyOneContractJsonObjectOnlyWhenProtocolMetadataIsPresent() {
        val rule = StructuredReasoningResponsePromptPolicy.jsonOnlyContractRule

        assertTrue(rule.contains("只要本轮附带【App 提供的本轮结构化推理协议元数据】"))
        assertTrue(rule.contains("必须且只能是一个符合该契约的 JSON 对象"))
        assertTrue(rule.contains("不得输出任何 JSON 之外的文字、解释、前后缀或 Markdown 代码围栏"))
        assertTrue(rule.contains("INSUFFICIENT_EVIDENCE"))
    }

    @Test
    fun explainsExactV1FieldTypesAndProvidesAValidMinimalEnvelope() {
        val rule = StructuredReasoningResponsePromptPolicy.jsonOnlyContractRule

        assertTrue(rule.contains("\"schemaVersion\": 1"))
        assertTrue(rule.contains("\"requestId\": \"<复制本轮 requestId>\""))
        assertTrue(rule.contains("\"segments\": [\"回答正文\"]"))
        assertTrue(rule.contains("\"referencedEvidenceIds\": []"))
        assertTrue(rule.contains("\"unknowns\": []"))
        assertTrue(rule.contains("\"conflicts\": []"))
        assertTrue(rule.contains("\"omittedEvidenceIds\": []"))
        assertTrue(rule.contains("每项非空且同一数组内不得重复"))
        assertTrue(rule.contains("rankedEvidence 非空时，referencedEvidenceIds 至少包含一个真实 evidenceId"))
        assertTrue(rule.contains("学习助手与工具结果解释模式禁止返回 ANSWER"))
        assertTrue(rule.contains("自动调度/问诊/玄学模式允许 ANSWER 使用空引用数组"))
        assertTrue(rule.contains("空引用数组只适用于 rankedEvidence 为空且允许空引用的模式"))
        assertTrue(rule.contains("actionProposal"))
        assertTrue(rule.contains("attachmentResult"))
    }
}
