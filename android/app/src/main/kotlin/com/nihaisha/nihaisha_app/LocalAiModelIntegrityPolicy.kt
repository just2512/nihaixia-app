package com.nihaisha.nihaisha_app

import java.io.File
import java.security.MessageDigest

/**
 * Streaming integrity helpers for the large on-device Gemma model.
 * The entire model is never loaded into memory to calculate its digest.
 */
object LocalAiModelIntegrityPolicy {
    fun sha256(file: File): String {
        require(file.isFile) { "模型文件不是普通文件" }
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().buffered().use { input ->
            val buffer = ByteArray(1024 * 1024)
            while (true) {
                val count = input.read(buffer)
                if (count < 0) break
                if (count == 0) continue
                digest.update(buffer, 0, count)
            }
        }
        return digest.digest().joinToString("") {
            "%02x".format(it.toInt() and 0xff)
        }
    }

    fun matches(actualSha256: String, expectedSha256: String): Boolean =
        actualSha256.equals(expectedSha256, ignoreCase = true)

    /**
     * Validates an ordered batch returned by an Embedding runtime.
     *
     * This function never normalizes or reorders vectors. It verifies the
     * runtime's declared output contract and returns defensive copies so
     * callers cannot mutate the validated values through their input arrays.
     */
    fun validateEmbeddingBatch(
        vectors: List<FloatArray>,
        expectedCount: Int,
        expectedDimension: Int,
        normalization: String,
        l2Tolerance: Double = 1e-3
    ): List<FloatArray> {
        require(expectedCount > 0) { "embedding batch must not be empty" }
        require(vectors.size == expectedCount) { "embedding batch count mismatch" }
        require(expectedDimension > 0) { "embedding dimension must be positive" }
        require(normalization == "none" || normalization == "l2") {
            "unsupported embedding normalization"
        }
        require(l2Tolerance.isFinite() && l2Tolerance >= 0.0) {
            "embedding normalization tolerance is invalid"
        }

        return vectors.map { vector ->
            require(vector.size == expectedDimension) { "embedding dimension mismatch" }
            require(vector.all { it.isFinite() }) {
                "embedding contains a non-finite value"
            }
            if (normalization == "l2") {
                val norm = kotlin.math.sqrt(
                    vector.sumOf { it.toDouble() * it.toDouble() }
                )
                require(norm > 0.0 && kotlin.math.abs(norm - 1.0) <= l2Tolerance) {
                    "embedding is not L2-normalized"
                }
            }
            vector.copyOf()
        }
    }
}
