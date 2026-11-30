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
