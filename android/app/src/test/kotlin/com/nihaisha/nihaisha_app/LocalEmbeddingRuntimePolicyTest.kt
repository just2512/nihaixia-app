package com.nihaisha.nihaisha_app

import java.io.File
import java.security.MessageDigest
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test

class LocalEmbeddingRuntimePolicyTest {
    private fun temporaryDirectory(prefix: String): File =
        kotlin.io.path.createTempDirectory(prefix).toFile()

    private fun identity(
        privateRelativePath: String = "ai_models/embeddinggemma-2-text-270m.litertlm",
        fingerprint: String = "2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb",
        dimension: Int = 768,
        normalization: String = "l2",
        maxInputTokens: Int = 512,
        maxBatchItems: Int = 1
    ) = LocalEmbeddingRuntimeIdentity(
        modelConfigId = "embedding-model-config",
        localAssetId = "embedding-local-asset",
        modelIdentifier = "litert-community/embeddinggemma-2-text-270m-litert-lm",
        modelRevision = "8c9f652b5233a80313d5c848f3656e492cf0397f",
        modelFingerprint = fingerprint,
        privateRelativePath = privateRelativePath,
        byteLength = 164626432L,
        dimension = dimension,
        normalization = normalization,
        maxInputTokens = maxInputTokens,
        maxBatchItems = maxBatchItems
    )

    private fun metadata(
        dimension: Int = 768,
        inputLengths: IntArray = intArrayOf(128, 256, 512, 1024, 2048, 8192),
        supportsCpu: Boolean = true
    ) = LocalEmbeddingModelMetadata(
        dimension = dimension,
        inputLengthOptions = inputLengths,
        supportsCpu = supportsCpu
    )

    @Test
    fun acceptsTheVerifiedEmbeddingGemmaAssetContract() {
        LocalEmbeddingRuntimePolicy.validateIdentity(identity())
    }

    @Test
    fun rejectsDifferentFingerprintDimensionAndUnknownInputLimit() {
        assertThrows(IllegalArgumentException::class.java) {
            LocalEmbeddingRuntimePolicy.validateIdentity(identity(fingerprint = "a".repeat(64)))
        }
        assertThrows(IllegalArgumentException::class.java) {
            LocalEmbeddingRuntimePolicy.validateIdentity(identity(dimension = 512))
        }
        assertThrows(IllegalArgumentException::class.java) {
            LocalEmbeddingRuntimePolicy.validateIdentity(identity(maxInputTokens = 0))
        }
    }

    @Test
    fun validatesRuntimeDimensionInputLengthsAndCpuSupport() {
        LocalEmbeddingRuntimePolicy.validateModelMetadata(identity(), metadata())

        assertThrows(IllegalArgumentException::class.java) {
            LocalEmbeddingRuntimePolicy.validateModelMetadata(identity(), metadata(dimension = 512))
        }
        assertThrows(IllegalArgumentException::class.java) {
            LocalEmbeddingRuntimePolicy.validateModelMetadata(identity(maxInputTokens = 768), metadata())
        }
        assertThrows(IllegalArgumentException::class.java) {
            LocalEmbeddingRuntimePolicy.validateModelMetadata(identity(), metadata(inputLengths = intArrayOf(0, 512)))
        }
        assertThrows(IllegalArgumentException::class.java) {
            LocalEmbeddingRuntimePolicy.validateModelMetadata(identity(), metadata(supportsCpu = false))
        }
    }

    @Test
    fun acceptsOnlyTheAppPrivateEmbeddingModelPath() {
        val appFiles = temporaryDirectory("local-embedding-policy-")
        try {
            val model = LocalEmbeddingRuntimePolicy.resolveModelFile(
                appFiles,
                "ai_models/embeddinggemma-2-text-270m.litertlm"
            )
            assertEquals(
                File(File(appFiles, "ai_models"), "embeddinggemma-2-text-270m.litertlm").canonicalPath,
                model.canonicalPath
            )
            assertThrows(IllegalArgumentException::class.java) {
                LocalEmbeddingRuntimePolicy.resolveModelFile(
                    appFiles,
                    "../shared/embeddinggemma-2-text-270m.litertlm"
                )
            }
            assertThrows(IllegalArgumentException::class.java) {
                LocalEmbeddingRuntimePolicy.resolveModelFile(
                    appFiles,
                    "ai_models/../shared/embeddinggemma-2-text-270m.litertlm"
                )
            }
        } finally {
            appFiles.deleteRecursively()
        }
    }

    @Test
    fun validatesBatchBoundsAndRejectsNonFiniteOrIncorrectVectors() {
        LocalEmbeddingRuntimePolicy.validateBatchSize(1, 1)
        assertThrows(IllegalArgumentException::class.java) {
            LocalEmbeddingRuntimePolicy.validateBatchSize(0, 1)
        }
        assertThrows(IllegalArgumentException::class.java) {
            LocalEmbeddingRuntimePolicy.validateBatchSize(2, 1)
        }

        val expected = FloatArray(768)
        expected[0] = 0.6f
        expected[1] = 0.8f
        assertArrayEquals(
            expected,
            LocalEmbeddingRuntimePolicy.validateVector(expected, 768, "l2"),
            0.0f
        )
        assertThrows(IllegalArgumentException::class.java) {
            LocalEmbeddingRuntimePolicy.validateVector(floatArrayOf(Float.NaN), 768, "l2")
        }
        assertThrows(IllegalArgumentException::class.java) {
            LocalEmbeddingRuntimePolicy.validateVector(FloatArray(768), 768, "l2")
        }
        assertThrows(IllegalArgumentException::class.java) {
            LocalEmbeddingRuntimePolicy.validateVector(floatArrayOf(1f, 0f), 512, "l2")
        }
    }

    @Test
    fun readsOnlyThePinnedTokenizerRangeAndRejectsCorruptOrOutOfBoundsRanges() {
        val directory = temporaryDirectory("local-embedding-tokenizer-range-")
        try {
            val file = File(directory, "bundle.bin")
            val content = byteArrayOf(10, 11, 12, 13, 14, 15, 16, 17)
            file.writeBytes(content)
            val tokenizerBytes = byteArrayOf(13, 14, 15)
            val expectedSha = MessageDigest.getInstance("SHA-256")
                .digest(tokenizerBytes)
                .joinToString("") { byte -> "%02x".format(byte.toInt() and 0xff) }

            assertArrayEquals(
                tokenizerBytes,
                LocalEmbeddingRuntimePolicy.readVerifiedFileRange(
                    file = file,
                    offset = 3L,
                    length = tokenizerBytes.size,
                    expectedSha256 = expectedSha
                )
            )
            assertThrows(IllegalArgumentException::class.java) {
                LocalEmbeddingRuntimePolicy.readVerifiedFileRange(
                    file = file,
                    offset = 3L,
                    length = tokenizerBytes.size,
                    expectedSha256 = "0".repeat(64)
                )
            }
            assertThrows(IllegalArgumentException::class.java) {
                LocalEmbeddingRuntimePolicy.readVerifiedFileRange(
                    file = file,
                    offset = 7L,
                    length = 3,
                    expectedSha256 = expectedSha
                )
            }
        } finally {
            directory.deleteRecursively()
        }
    }

    @Test
    fun appliesTheOfficialAsymmetricSearchPrefixContract() {
        assertEquals(
            "title: none | text: 原文片段",
            LocalEmbeddingRuntimePolicy.applyTaskPrefix("  原文片段  ", document = true)
        )
        assertEquals(
            "title: 伤寒论 | text: 原文片段",
            LocalEmbeddingRuntimePolicy.applyTaskPrefix("原文片段", document = true, title = "伤寒论")
        )
        assertEquals(
            "task: search result | query: 咳嗽病因",
            LocalEmbeddingRuntimePolicy.applyTaskPrefix("  咳嗽病因  ", document = false)
        )
        assertThrows(IllegalArgumentException::class.java) {
            LocalEmbeddingRuntimePolicy.applyTaskPrefix("   ", document = true)
        }
        assertThrows(IllegalArgumentException::class.java) {
            LocalEmbeddingRuntimePolicy.applyTaskPrefix("x", document = true, title = "bad\ntitle")
        }
    }

    @Test
    fun nativeRuntimeLeaseRunsInitializeInferenceAndReleaseAsOneOrderedOperation() {
        val events = mutableListOf<String>()
        val result = LocalEmbeddingRuntimeLeasePolicy.execute(
            initialize = { events.add("initialize") },
            operation = { events.add("inference"); 768 },
            release = { events.add("release") }
        )
        assertEquals(768, result)
        assertEquals(listOf("initialize", "inference", "release"), events)
    }

    @Test
    fun nativeRuntimeLeaseReleasesAfterInitializationFailure() {
        val events = mutableListOf<String>()
        assertThrows(IllegalStateException::class.java) {
            LocalEmbeddingRuntimeLeasePolicy.execute(
                initialize = { events.add("initialize"); throw IllegalStateException("init failed") },
                operation = { events.add("inference"); 1 },
                release = { events.add("release") }
            )
        }
        assertEquals(listOf("initialize", "release"), events)
    }

    @Test
    fun nativeRuntimeLeaseReleasesAfterInferenceFailure() {
        val events = mutableListOf<String>()
        assertThrows(IllegalArgumentException::class.java) {
            LocalEmbeddingRuntimeLeasePolicy.execute(
                initialize = { events.add("initialize") },
                operation = { events.add("inference"); throw IllegalArgumentException("inference failed") },
                release = { events.add("release") }
            )
        }
        assertEquals(listOf("initialize", "inference", "release"), events)
    }

}
