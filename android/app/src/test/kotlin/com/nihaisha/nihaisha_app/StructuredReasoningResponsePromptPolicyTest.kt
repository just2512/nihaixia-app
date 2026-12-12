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
}
