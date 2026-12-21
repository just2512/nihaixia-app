package com.nihaisha.nihaisha_app

import java.io.ByteArrayInputStream
import java.io.File
import java.security.MessageDigest
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class LocalEmbeddingModelImporterTest {
    private val magic = "LITERTLM".toByteArray(Charsets.US_ASCII)
    private val validBytes = magic + "fixture-embedding-model".toByteArray(Charsets.UTF_8)

    private fun sha256(bytes: ByteArray): String =
        MessageDigest.getInstance("SHA-256").digest(bytes)
            .joinToString("") { "%02x".format(it.toInt() and 0xff) }

    private fun temporaryDirectory(): File =
        kotlin.io.path.createTempDirectory("local-embedding-import-").toFile()

    @Test
    fun streamsAndVerifiesTheExactByteLengthDigestAndContainerHeader() {
        val files = temporaryDirectory()
        try {
            val temporary = File(files, "embedding.litertlm.importing")
            val result = LocalEmbeddingModelImportFilePolicy.copyAndVerify(
                source = ByteArrayInputStream(validBytes),
                temporaryFile = temporary,
                expectedByteLength = validBytes.size.toLong(),
                expectedSha256 = sha256(validBytes),
                expectedMagic = magic
            )
            assertTrue(temporary.isFile)
            assertArrayEquals(validBytes, temporary.readBytes())
            assertTrue(result.byteLength == validBytes.size.toLong())
            assertTrue(result.sha256 == sha256(validBytes))
        } finally {
            files.deleteRecursively()
        }
    }

    @Test
    fun rejectsWrongHashWrongMagicAndWrongByteLengthWithoutPartialFiles() {
        val files = temporaryDirectory()
        try {
            val temporary = File(files, "embedding.litertlm.importing")
            assertThrows(IllegalArgumentException::class.java) {
                LocalEmbeddingModelImportFilePolicy.copyAndVerify(
                    ByteArrayInputStream(validBytes),
                    temporary,
                    validBytes.size.toLong(),
                    "0".repeat(64),
                    magic
                )
            }
            assertFalse(temporary.exists())

            assertThrows(IllegalArgumentException::class.java) {
                LocalEmbeddingModelImportFilePolicy.copyAndVerify(
                    ByteArrayInputStream(validBytes),
                    temporary,
                    validBytes.size.toLong() + 1,
                    sha256(validBytes),
                    magic
                )
            }
            assertFalse(temporary.exists())

            assertThrows(IllegalArgumentException::class.java) {
                LocalEmbeddingModelImportFilePolicy.copyAndVerify(
                    ByteArrayInputStream(validBytes),
                    temporary,
                    validBytes.size.toLong(),
                    sha256(validBytes),
                    "NOTMODEL".toByteArray(Charsets.US_ASCII)
                )
            }
            assertFalse(temporary.exists())
        } finally {
            files.deleteRecursively()
        }
    }

    @Test
    fun preservesExistingAssetOnInvalidInputAndReplacesOnlyVerifiedTemporaryFile() {
        val files = temporaryDirectory()
        try {
            val target = File(files, "embedding.litertlm")
            val temporary = File(files, "embedding.litertlm.importing")
            val previous = "previous verified bytes".toByteArray()
            target.writeBytes(previous)

            assertThrows(IllegalArgumentException::class.java) {
                LocalEmbeddingModelImportFilePolicy.copyAndVerify(
                    ByteArrayInputStream(validBytes),
                    temporary,
                    validBytes.size.toLong(),
                    "f".repeat(64),
                    magic
                )
            }
            assertArrayEquals(previous, target.readBytes())

            LocalEmbeddingModelImportFilePolicy.copyAndVerify(
                ByteArrayInputStream(validBytes),
                temporary,
                validBytes.size.toLong(),
                sha256(validBytes),
                magic
            )
            LocalEmbeddingModelImportFilePolicy.replaceAtomically(temporary, target)
            assertArrayEquals(validBytes, target.readBytes())
            assertFalse(temporary.exists())
            assertFalse(File(files, "embedding.litertlm.previous").exists())
        } finally {
            files.deleteRecursively()
        }
    }

    @Test
    fun restoresThePreviousPrivateAssetAfterAnInterruptedReplacement() {
        val files = temporaryDirectory()
        try {
            val target = File(files, "embedding.litertlm")
            val backup = File(files, "embedding.litertlm.previous")
            val temporary = File(files, "embedding.litertlm.importing")
            val previous = "previous verified bytes".toByteArray()
            backup.writeBytes(previous)
            temporary.writeBytes("partial incoming data".toByteArray())

            LocalAiModelImportRecovery.recover(target)

            assertArrayEquals(previous, target.readBytes())
            assertFalse(backup.exists())
            assertFalse(temporary.exists())
        } finally {
            files.deleteRecursively()
        }
    }

    @Test
    fun refusesUnsafeBackupAndTemporaryPathsDuringRecovery() {
        val files = temporaryDirectory()
        try {
            val target = File(files, "embedding.litertlm")
            val backup = File(files, "embedding.litertlm.previous")
            backup.mkdirs()
            assertThrows(IllegalStateException::class.java) {
                LocalAiModelImportRecovery.recover(target)
            }
        } finally {
            files.deleteRecursively()
        }
    }

    @Test
    fun preservesExistingAssetAndDeletesTemporaryWhenAtomicReplacementCannotStart() {
        val files = temporaryDirectory()
        try {
            val target = File(files, "embedding.litertlm")
            val temporary = File(files, "embedding.litertlm.importing")
            val previous = File(files, "embedding.litertlm.previous")
            val existing = "existing verified bytes".toByteArray()
            target.writeBytes(existing)
            temporary.writeBytes(validBytes)
            previous.mkdirs()

            val error = assertThrows(IllegalArgumentException::class.java) {
                LocalEmbeddingModelImportFilePolicy.replaceAtomically(temporary, target)
            }

            assertEquals(
                "AI_LOCAL_EMBEDDING_EXISTING_ASSET_CANNOT_BE_PRESERVED",
                error.message
            )
            assertArrayEquals(existing, target.readBytes())
            assertFalse(temporary.exists())
            assertTrue(previous.isDirectory)
        } finally {
            files.deleteRecursively()
        }
    }

    @Test
    fun interruptedSourceStreamLeavesNoTemporaryFileAndPreservesExistingAsset() {
        val files = temporaryDirectory()
        try {
            val target = File(files, "embedding.litertlm")
            val temporary = File(files, "embedding.litertlm.importing")
            val existing = "existing verified bytes".toByteArray()
            target.writeBytes(existing)
            val dropping = object : java.io.InputStream() {
                private var index = 0
                override fun read(): Int {
                    if (index < 4) return validBytes[index++].toInt()
                    throw java.io.IOException("source stream interrupted")
                }
            }

            assertThrows(java.io.IOException::class.java) {
                LocalEmbeddingModelImportFilePolicy.copyAndVerify(
                    source = dropping,
                    temporaryFile = temporary,
                    expectedByteLength = validBytes.size.toLong(),
                    expectedSha256 = sha256(validBytes),
                    expectedMagic = magic
                )
            }

            assertArrayEquals(existing, target.readBytes())
            assertFalse(temporary.exists())
        } finally {
            files.deleteRecursively()
        }
    }
}
