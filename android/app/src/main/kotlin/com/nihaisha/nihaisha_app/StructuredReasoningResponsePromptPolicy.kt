package com.nihaisha.nihaisha_app

/** Keeps the conditional structured-response instruction independently regression-testable. */
internal object StructuredReasoningResponsePromptPolicy {
    val jsonOnlyContractRule: String = """
        8. 只要本轮附带【App 提供的本轮结构化推理协议元数据】，最终回复必须且只能是一个符合该契约的 JSON 对象：
           不得输出任何 JSON 之外的文字、解释、前后缀或 Markdown 代码围栏；字段缺失或无法满足契约时，
           返回契约允许的 INSUFFICIENT_EVIDENCE 结果，而不是改写成自然语言回答。
    """.trimIndent()
}
