package com.nihaisha.nihaisha_app

import org.junit.Assert.assertTrue
import org.junit.Test

class StructuredReasoningResponsePromptPolicyTest {
    @Test
    fun requiresContractJsonOnlyAndFailureSemanticsWhenProtocolMetadataIsPresent() {
        val rule = StructuredReasoningResponsePromptPolicy.jsonOnlyContractRule

        assertTrue(rule.contains("只要本轮附带【App 提供的本轮结构化推理协议元数据】"))
        assertTrue(rule.contains("必须且只能是一个符合该元数据 responseContract 的 JSON 对象"))
        assertTrue(rule.contains("不得输出 JSON 之外的文字、解释、前后缀或 Markdown 围栏"))
        assertTrue(rule.contains("同一数组内不重复"))
        assertTrue(rule.contains("INSUFFICIENT_EVIDENCE"))
        assertTrue(rule.contains("status 同为 INSUFFICIENT_EVIDENCE，segments 非空"))
        assertTrue(rule.contains("不改写为自然语言"))
        assertTrue(rule.contains("需附件时按元数据返回 attachmentResult"))
    }

    @Test
    fun preservesActionProposalAuthorizationBoundary() {
        val rule = StructuredReasoningResponsePromptPolicy.jsonOnlyContractRule

        assertTrue(rule.contains("ACTION_PROPOSAL 只是提案，不是授权或执行"))
        assertTrue(rule.contains("referencedEvidenceIds 必须为空"))
        assertTrue(rule.contains("capabilityId 限于 actionCapabilityAllowlist"))
    }

    @Test
    fun delegatesContractDetailsToPerRequestMetadataInsteadOfRestatingThem() {
        // The per-request protocol metadata already carries requiredFields,
        // fieldTypes, evidence rules, mode-specific empty-evidence policy and
        // the minimal envelope; the JSON schema enforces the envelope shape.
        // The fixed system rule must not duplicate that per-request detail.
        val rule = StructuredReasoningResponsePromptPolicy.jsonOnlyContractRule

        assertTrue(!rule.contains("\"schemaVersion\": 1"))
        assertTrue(!rule.contains("最小结构"))
        assertTrue(!rule.contains("自动调度/问诊/玄学模式允许 ANSWER 使用空引用数组"))
        assertTrue(!rule.contains("学习助手与工具结果解释模式禁止返回 ANSWER"))
        assertTrue(!rule.contains("每项非空且同一数组内不得重复"))
    }
}
