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
        val tokenizer = LocalAiTestTokenizers.gemma
        assertEquals(1281, tokenizer.countTokens(LocalAiTestTokenizers.productionSystemInstruction()))
    }
}
