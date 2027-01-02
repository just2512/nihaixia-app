package com.nihaisha.nihaisha_app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class LocalAiGemmaSentencePieceTokenizerTest {
    @Test
    fun matchesPinnedGemmaSentencePieceReferenceTokenCounts() {
        val tokenizer = LocalAiTestTokenizers.gemma
        val samples = listOf(
            "" to 0,
            "中医" to 1,
            "麻黄汤的组成" to 5,
            "请解释桂枝汤的组成与配伍" to 10,
            "Hello world" to 2,
            " hello  world " to 4,
            "第一行\n第二行\r\n第三行" to 9,
            "Unicode: é e\u0301 ＡＢＣ 🧪🚀 <bos>" to 15,
            (
                "【方剂】桂枝汤\n组成：桂枝、芍药、生姜、大枣、甘草。\n" +
                    "功用：解肌发表，调和营卫。\n主治：外感风寒表虚证。\n"
                ).repeat(8) to 408
        )
        for ((text, expected) in samples) {
            assertEquals(
                "token count mismatch for $text",
                expected,
                tokenizer.countTokens(text)
            )
        }
    }

    @Test
    fun rejectsCorruptOrWrongTokenizerBytesFailClosed() {
        val error = assertThrows(LocalAiTokenCounterUnavailableException::class.java) {
            LocalAiGemmaSentencePieceTokenizer.fromModelBytes(ByteArray(32))
        }
        assertTrue(error.message!!.startsWith("AI_INPUT_BUDGET_TOKENIZER_"))
    }

    @Test
    fun countsTheProductionSystemInstructionWithoutCharacterRatioEstimation() {
        // Reference count pin for the current base+protocol rule string from the
        // exact Gemma tokenizer fixture (system prompt is not approximated by chars).
        // r15 Worker B: deduplicated against the per-request role context and the
        // per-request protocol responseContract; 1281 -> 879 tokens (-402/turn).
        val tokenizer = LocalAiTestTokenizers.gemma
        assertEquals(879, tokenizer.countTokens(LocalAiTestTokenizers.productionSystemInstruction()))
    }

    @Test
    fun productionSystemInstructionKeepsRoleSafetyEvidenceAuthorizationAndFailureRules() {
        val instruction = LocalAiTestTokenizers.productionSystemInstruction()

        // Role boundaries.
        assertTrue(instruction.contains("问诊助手"))
        assertTrue(instruction.contains("学习助手"))
        assertTrue(instruction.contains("工具助手"))
        assertTrue(instruction.contains("玄学助手"))
        assertTrue(instruction.contains("TcmInterviewConversationController / DiagnosticEngine"))
        assertTrue(instruction.contains("支持 Headless 时在当前对话内调度"))
        assertTrue(instruction.contains("不用于医疗、法律、投资或其他重大决策"))

        // Safety rules.
        assertTrue(instruction.contains("提示立即拨打120或前往急诊"))
        assertTrue(instruction.contains("不开展病情分级、临床分诊或急救操作指导"))
        assertTrue(instruction.contains("不得自行发明医学阈值或处置规则"))
        assertTrue(instruction.contains("标记为“用户自述”"))

        // Evidence constraints and failure semantics.
        assertTrue(instruction.contains("只有 App 已真实执行且参数、结果、来源均通过校验的数据"))
        assertTrue(instruction.contains("未执行、失败或状态未知时必须如实说明"))
        assertTrue(instruction.contains("解释知识库内容时只依据本轮实际检索到的本地条目"))
        assertTrue(instruction.contains("status 同为 INSUFFICIENT_EVIDENCE，segments 非空"))
        assertTrue(instruction.contains("不改写为自然语言"))

        // Authorization boundary.
        assertTrue(instruction.contains("ACTION_PROPOSAL 只是提案，不是授权或执行"))
        assertTrue(instruction.contains("capabilityId 限于 actionCapabilityAllowlist"))
    }
}
