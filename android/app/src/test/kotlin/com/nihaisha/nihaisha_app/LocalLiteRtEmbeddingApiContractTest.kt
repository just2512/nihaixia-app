package com.nihaisha.nihaisha_app

import com.google.ai.edge.litertlm.Backend
import com.google.ai.edge.litertlm.EmbeddingEngine
import com.google.ai.edge.litertlm.EmbeddingEngineConfig
import com.google.ai.edge.litertlm.EmbeddingOptions
import com.google.ai.edge.litertlm.EmbeddingResponse
import com.google.ai.edge.litertlm.InputData
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertThrows
import org.junit.Test

/**
 * Compile-only LiteRT-LM 0.18.0 API contract.
 *
 * The AAR's EmbeddingEngine is Java 21 bytecode (class-file 65), but this
 * project's Android JVM test worker runs on Java 17 (maximum class-file 61).
 * Keep every LiteRT-LM type reference in this unreferenced helper object:
 * Kotlin compilation checks the API signatures without JUnit reflection or
 * test execution attempting to load Java 21 classes on the Java 17 worker.
 *
 * Do not reference or initialize this object from the JUnit test class.
 */
@Suppress("unused")
private object LiteRtEmbeddingApiCompileContract {
    fun constructConfig(): EmbeddingEngineConfig = EmbeddingEngineConfig(
        modelPath = "/test-only/embedding-model.litertlm",
        backend = Backend.CPU(),
        cacheDir = "/test-only/cache",
        maxInputLength = 512
    )

    fun options(): EmbeddingOptions = EmbeddingOptions(
        normalize = true,
        insertSpecialTokens = true,
        outputSize = 768
    )

    fun compute(
        engine: EmbeddingEngine,
        text: String,
        options: EmbeddingOptions
    ): EmbeddingResponse = engine.computeEmbedding(
        listOf(InputData.Text(text)),
        options
    )
}

/**
 * Runtime-independent app-side vector contract tests. No model bundle is
 * present in CI, so these tests deliberately do not initialize native inference.
 */
class LocalLiteRtEmbeddingApiContractTest {
    @Test
    fun embeddingBatchContractAcceptsOrderedFiniteVectorsAndDefensiveCopies() {
        val first = floatArrayOf(0.6f, 0.8f)
        val second = floatArrayOf(0.8f, 0.6f)
        val validated = LocalAiModelIntegrityPolicy.validateEmbeddingBatch(
            vectors = listOf(first, second),
            expectedCount = 2,
            expectedDimension = 2,
            normalization = "l2"
        )

        assertArrayEquals(first, validated[0], 0.0f)
        assertArrayEquals(second, validated[1], 0.0f)
        first[0] = 99f
        assertArrayEquals(floatArrayOf(0.6f, 0.8f), validated[0], 0.0f)
    }

    @Test
    fun embeddingBatchContractRejectsCountDimensionNonFiniteAndBadNorm() {
        assertThrows(IllegalArgumentException::class.java) {
            LocalAiModelIntegrityPolicy.validateEmbeddingBatch(
                vectors = listOf(floatArrayOf(1f, 0f)),
                expectedCount = 2,
                expectedDimension = 2,
                normalization = "none"
            )
        }
        assertThrows(IllegalArgumentException::class.java) {
            LocalAiModelIntegrityPolicy.validateEmbeddingBatch(
                vectors = listOf(floatArrayOf(1f)),
                expectedCount = 1,
                expectedDimension = 2,
                normalization = "none"
            )
        }
        assertThrows(IllegalArgumentException::class.java) {
            LocalAiModelIntegrityPolicy.validateEmbeddingBatch(
                vectors = listOf(floatArrayOf(Float.NaN, 0f)),
                expectedCount = 1,
                expectedDimension = 2,
                normalization = "none"
            )
        }
        assertThrows(IllegalArgumentException::class.java) {
            LocalAiModelIntegrityPolicy.validateEmbeddingBatch(
                vectors = listOf(floatArrayOf(2f, 0f)),
                expectedCount = 1,
                expectedDimension = 2,
                normalization = "l2"
            )
        }
    }

    @Test
    fun embeddingBatchContractRejectsUnsupportedNormalizationAndZeroNorm() {
        assertThrows(IllegalArgumentException::class.java) {
            LocalAiModelIntegrityPolicy.validateEmbeddingBatch(
                vectors = listOf(floatArrayOf(1f, 0f)),
                expectedCount = 1,
                expectedDimension = 2,
                normalization = "unit"
            )
        }
        assertThrows(IllegalArgumentException::class.java) {
            LocalAiModelIntegrityPolicy.validateEmbeddingBatch(
                vectors = listOf(floatArrayOf(0f, 0f)),
                expectedCount = 1,
                expectedDimension = 2,
                normalization = "l2"
            )
        }
    }
}
