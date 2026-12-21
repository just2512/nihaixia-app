package com.nihaisha.nihaisha_app

import java.io.File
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
        assertEquals(1574, tokenizer.countTokens(loadSystemInstruction()))
    }

    private fun loadSystemInstruction(): String {
        var directory: File? = File(".").absoluteFile
        var mainFile: File? = null
        while (directory != null) {
            val candidate = File(
                directory,
                "android/app/src/main/kotlin/com/nihaisha/nihaisha_app/MainActivity.kt"
            )
            if (candidate.isFile) {
                mainFile = candidate
                break
            }
            directory = directory.parentFile
        }
        requireNotNull(mainFile) { "MainActivity.kt not found" }
        val policyFile = File(mainFile.parentFile, "StructuredReasoningResponsePromptPolicy.kt")
        val main = mainFile.readText(Charsets.UTF_8).replace("\r\n", "\n")
        val policy = policyFile.readText(Charsets.UTF_8).replace("\r\n", "\n")
        val rawInstruction = Regex(
            "private val systemInstruction = \"\"\"\\n(.*?)\\n    \"\"\"\\.trimIndent\\(\\)",
            RegexOption.DOT_MATCHES_ALL
        ).find(main)!!.groupValues[1]
        val rawRule = Regex(
            "val jsonOnlyContractRule: String = \"\"\"\\n(.*?)\\n    \"\"\"\\.trimIndent\\(\\)",
            RegexOption.DOT_MATCHES_ALL
        ).find(policy)!!.groupValues[1]
        fun trimIndent(text: String): String {
            val lines = text.split("\n").toMutableList()
            if (lines.isNotEmpty() && lines.first().isBlank()) lines.removeAt(0)
            if (lines.isNotEmpty() && lines.last().isBlank()) lines.removeAt(lines.size - 1)
            val indent = lines.filter { it.isNotBlank() }
                .minOfOrNull { it.length - it.trimStart().length } ?: 0
            return lines.joinToString("\n") { line ->
                if (line.length >= indent) line.substring(indent) else line
            }
        }
        val rule = trimIndent(rawRule)
        return trimIndent(
            rawInstruction.replace(
                "\${StructuredReasoningResponsePromptPolicy.jsonOnlyContractRule}",
                rule
            )
        )
    }
}
