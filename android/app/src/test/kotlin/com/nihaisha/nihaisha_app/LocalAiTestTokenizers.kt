package com.nihaisha.nihaisha_app

import java.io.File

internal object LocalAiTestTokenizers {
    val gemma: LocalAiTokenCounter by lazy {
        val gzip = fixtureFile().readBytes()
        LocalAiGemmaSentencePieceTokenizer.fromGzipBytes(gzip)
    }

    private fun fixtureFile(): File {
        var directory: File? = File(".").absoluteFile
        while (directory != null) {
            val candidate = File(
                directory,
                "test/fixtures/embeddinggemma2-tokenizer.model.gz"
            )
            if (candidate.isFile) return candidate
            directory = directory.parentFile
        }
        error("LHA test fixture missing: test/fixtures/embeddinggemma2-tokenizer.model.gz")
    }

    /** The production base+protocol-rule system instruction from MainActivity. */
    fun productionSystemInstruction(): String {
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
