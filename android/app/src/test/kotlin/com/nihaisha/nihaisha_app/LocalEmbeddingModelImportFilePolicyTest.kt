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

class LocalEmbeddingModelImportFilePolicyTest {
    private fun temporaryDirectory(prefix: String): File =
        kotlin.io.path.createTempDirectory(prefix).toFile()

    private val magic = "LITERTLM".toByteArray(Charsets.US_ASCII)
    private val content = magic + byteArrayOf(1, 2, 3, 4, 5)

    private fun sha256(bytes: ByteArray): String =
        MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") {
            "%02x".format(it.toInt() and 0xff)
        }

    @Test
    fun copiesOnlyTheExpectedBytesWithMatchingMagicAndDigest() {
        val directory = temporaryDirectory("embedding-import-")
        try {
            val temporary = File(directory, "model.importing")
            val verified = LocalEmbeddingModelImportFilePolicy.copyAndVerify(
                source = ByteArrayInputStream(content),
                temporaryFile = temporary,
                expectedByteLength = content.size.toLong(),
                expectedSha256 = sha256(content),
                expectedMagic = magic
            )
            assertEquals(content.size.toLong(), verified.byteLength)
            assertEquals(sha256(content), verified.sha256)
            assertArrayEquals(content, temporary.readBytes())
        } finally {
            directory.deleteRecursively()
        }
    }

    @Test
    fun rejectsWrongLengthDigestAndContainerMagic() {
        val directory = temporaryDirectory("embedding-import-invalid-")
        try {
            val temporary = File(directory, "model.importing")
            assertThrows(IllegalArgumentException::class.java) {
                LocalEmbeddingModelImportFilePolicy.copyAndVerify(
                    ByteArrayInputStream(content),
                    temporary,
                    content.size.toLong() + 1,
                    sha256(content),
                    magic
                )
            }
            assertFalse(temporary.exists())

            assertThrows(IllegalArgumentException::class.java) {
                LocalEmbeddingModelImportFilePolicy.copyAndVerify(
                    ByteArrayInputStream(content),
                    temporary,
                    content.size.toLong(),
                    "0".repeat(64),
                    magic
                )
            }
            assertFalse(temporary.exists())

            assertThrows(IllegalArgumentException::class.java) {
                LocalEmbeddingModelImportFilePolicy.copyAndVerify(
                    ByteArrayInputStream(content),
                    temporary,
                    content.size.toLong(),
                    sha256(content),
                    "NOTMODEL".toByteArray(Charsets.US_ASCII)
                )
            }
            assertFalse(temporary.exists())
        } finally {
            directory.deleteRecursively()
        }
    }

    @Test
    fun replacesOnlyAfterVerificationAndPreservesExistingAssetOnInvalidInput() {
        val directory = temporaryDirectory("embedding-atomic-install-")
        try {
            val target = File(directory, "embedding.litertlm")
            val temporary = File(directory, "embedding.litertlm.importing")
            val previous = "previous verified bytes".toByteArray()
            target.writeBytes(previous)

            assertThrows(IllegalArgumentException::class.java) {
                LocalEmbeddingModelImportFilePolicy.copyAndVerify(
                    ByteArrayInputStream(content),
                    temporary,
                    content.size.toLong(),
                    "f".repeat(64),
                    magic
                )
            }
            assertArrayEquals(previous, target.readBytes())

            LocalEmbeddingModelImportFilePolicy.copyAndVerify(
                ByteArrayInputStream(content),
                temporary,
                content.size.toLong(),
                sha256(content),
                magic
            )
            LocalEmbeddingModelImportFilePolicy.replaceAtomically(temporary, target)

            assertArrayEquals(content, target.readBytes())
            assertFalse(temporary.exists())
            assertFalse(File(directory, "embedding.litertlm.previous").exists())
        } finally {
            directory.deleteRecursively()
        }
    }
}
