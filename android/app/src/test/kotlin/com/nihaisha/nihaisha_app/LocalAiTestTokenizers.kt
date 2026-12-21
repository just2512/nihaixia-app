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
}
