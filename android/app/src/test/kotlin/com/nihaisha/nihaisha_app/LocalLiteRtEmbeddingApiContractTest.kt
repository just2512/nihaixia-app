package com.nihaisha.nihaisha_app

import com.google.ai.edge.litertlm.Backend
import com.google.ai.edge.litertlm.EmbeddingEngine
import com.google.ai.edge.litertlm.EmbeddingEngineConfig
import com.google.ai.edge.litertlm.EmbeddingOptions
import com.google.ai.edge.litertlm.EmbeddingResponse
import com.google.ai.edge.litertlm.InputData
import kotlin.math.abs
import kotlin.math.sqrt
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test

/**
 * Compile-time and pure contract checks for the pinned LiteRT-LM 0.18.0
 * Embedding API. No model bundle is present in CI, so this test deliberately
 * does not initialize native inference.
 */
class LocalLiteRtEmbeddingApiContractTest {
    @Test
    fun embeddingEngineConfigAcceptsExactlyOneModelSource() {
        val config = EmbeddingEngineConfig(
            modelPath = "/test-only/embedding-model.litertlm",
            backend = Backend.CPU(),
            cacheDir = "/test-only/cache",
            maxInputLength = 512
        )

        assertEquals("/test-only/embedding-model.litertlm", config.modelPath)
        assertEquals(512, config.maxInputLength)

        assertThrows(IllegalArgumentException::class.java) {
            EmbeddingEngineConfig()
        }
        assertThrows(IllegalArgumentException::class.java) {
            EmbeddingEngineConfig(
                modelPath = "/test-only/model.litertlm",
                modelFd = 7
            )
        }
    }

    @Test
    fun embeddingOptionsKeepAllModelSpecificChoicesExplicit() {
        val options = EmbeddingOptions(
            normalize = true,
            insertSpecialTokens = true,
            outputSize = 768
        )

        assertEquals(true, options.normalize)
        assertEquals(true, options.insertSpecialTokens)
        assertEquals(768, options.outputSize)
    }

    @Test
    fun pinnedApiExposesTextInputAndSynchronousEmbeddingCall() {
        // This function is intentionally not invoked without a verified model.
        // Its body makes Kotlin compile-check InputData.Text, EmbeddingEngine,
        // computeEmbedding(List<InputData>, EmbeddingOptions), and response.
        fun compileOnly(engine: EmbeddingEngine): EmbeddingResponse =
            engine.computeEmbedding(
                listOf(InputData.Text("task: search query | text: sample")),
                EmbeddingOptions(normalize = true)
            )

        assertEquals("compile-only", compileOnlyName())
    }

    @Test
    fun vectorContractAcceptsFiniteExpectedDimensionAndUnitNorm() {
        val vector = floatArrayOf(0.6f, 0.8f)
        assertArrayEquals(
            vector,
            validateVector(vector, expectedDimension = 2, requireL2Normalized = true),
            0.0f
        )
    }

    @Test
    fun vectorContractRejectsWrongDimensionNonFiniteAndUnexpectedNorm() {
        assertThrows(IllegalArgumentException::class.java) {
            validateVector(floatArrayOf(1f), expectedDimension = 2, requireL2Normalized = false)
        }
        assertThrows(IllegalArgumentException::class.java) {
            validateVector(floatArrayOf(Float.NaN, 0f), expectedDimension = 2, requireL2Normalized = false)
        }
        assertThrows(IllegalArgumentException::class.java) {
            validateVector(floatArrayOf(2f, 0f), expectedDimension = 2, requireL2Normalized = true)
        }
    }

    private fun compileOnlyName(): String = "compile-only"

    private fun validateVector(
        values: FloatArray,
        expectedDimension: Int,
        requireL2Normalized: Boolean
    ): FloatArray {
        require(expectedDimension > 0) { "expected dimension must be positive" }
        require(values.size == expectedDimension) { "embedding dimension mismatch" }
        require(values.all { it.isFinite() }) { "embedding contains a non-finite value" }
        if (requireL2Normalized) {
            val norm = sqrt(values.sumOf { it.toDouble() * it.toDouble() })
            require(abs(norm - 1.0) <= 1e-3) { "embedding is not L2-normalized" }
        }
        return values.copyOf()
    }
}
