package com.nihaisha.nihaisha_app

import java.io.ByteArrayInputStream
import java.io.File
import java.security.MessageDigest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.assertThrows
import org.junit.Test

class LocalEmbeddingModelImporterTest {
    private val magic = byteArrayOf(0x4c, 0x49, 0x54, 0x45, 0x52, 0x54, 0x4c, 0x4d)
    private val validBytes = magic + "fixture-embedding-model".toByteArray(Charsets.UTF_8)

    private fun contract(
        directory: String = "ai_models",
        bytes: ByteArray = validBytes
    ) = LocalEmbeddingImportContract(
        modelDirectory = directory,
        fileName = "embedding.litertlm",
        modelIdentifier = "fixture/embedding-model",
        modelRevision = "fixture-revision",
        sha256 = sha256(bytes),
        byteLength = bytes.size.toLong(),
        modelFormat = "litertlm-embedding",
        runtimeAdapterId = "litertlm-embedding",
        licenseId = "Apache-2.0",
        licenseUrl = "https://www.apache.org/licenses/LICENSE-2.0",
        notice = "Fixture model notice",
        magic = magic.copyOf()
    )

    private fun sha256(bytes: ByteArray): String =
        MessageDigest.getInstance("SHA-256").digest(bytes)
            .joinToString("") { "%02x".format(it.toInt() and 0xff) }

    private fun temporaryDirectory(): File =
        kotlin.io.path.createTempDirectory("local-embedding-import-").toFile()

    @Test
    fun importsVerifiedArtifactToPrivatePathAndReturnsImmutableIdentity() {
        val files = temporaryDirectory()
        try {
            val importer = LocalEmbeddingModelImporter(contract())
            val asset = importer.importModel(ByteArrayInputStream(validBytes), files)
            val target = File(File(files, "ai_models"), "embedding.litertlm")

            assertTrue(target.isFile)
            assertTrue(target.readBytes().contentEquals(validBytes))
            assertTrue(importer.isInstalled(files))
            assertEquals("fixture/embedding-model", asset.modelIdentifier)
            assertEquals("fixture-revision", asset.modelRevision)
            assertEquals(sha256(validBytes), asset.sha256)
            assertEquals("ai_models/embedding.litertlm", asset.privateRelativePath)
            assertEquals(validBytes.size.toLong(), asset.byteLength)
            assertEquals("Apache-2.0", asset.licenseId)
            assertFalse(File(target.parentFile, target.name + ".importing").exists())
            assertFalse(File(target.parentFile, target.name + ".previous").exists())
        } finally {
            files.deleteRecursively()
        }
    }

    @Test
    fun rejectsWrongHashAndWrongMagicWithoutInstallingPartialFile() {
        val files = temporaryDirectory()
        try {
            val importer = LocalEmbeddingModelImporter(contract())
            val changedBytes = validBytes.copyOf().apply { this[this.lastIndex] = 0x21 }
            assertThrows(IllegalArgumentException::class.java) {
                importer.importModel(ByteArrayInputStream(changedBytes), files)
            }
            assertFalse(importer.isInstalled(files))

            val wrongMagic = validBytes.copyOf().apply { this[0] = 0x00 }
            val wrongMagicImporter = LocalEmbeddingModelImporter(contract(bytes = wrongMagic))
            assertThrows(IllegalArgumentException::class.java) {
                wrongMagicImporter.importModel(ByteArrayInputStream(wrongMagic), files)
            }
            assertFalse(wrongMagicImporter.isInstalled(files))
        } finally {
            files.deleteRecursively()
        }
    }

    @Test
    fun preservesPreviouslyInstalledArtifactWhenNewInputFailsValidation() {
        val files = temporaryDirectory()
        try {
            val importer = LocalEmbeddingModelImporter(contract())
            importer.importModel(ByteArrayInputStream(validBytes), files)
            val target = File(File(files, "ai_models"), "embedding.litertlm")
            val changedBytes = validBytes.copyOf().apply { this[this.lastIndex] = 0x22 }

            assertThrows(IllegalArgumentException::class.java) {
                importer.importModel(ByteArrayInputStream(changedBytes), files)
            }
            assertTrue(target.readBytes().contentEquals(validBytes))
            assertTrue(importer.isInstalled(files))
        } finally {
            files.deleteRecursively()
        }
    }

    @Test
    fun restoresVerifiedBackupAfterInterruptedReplacement() {
        val files = temporaryDirectory()
        try {
            val importer = LocalEmbeddingModelImporter(contract())
            val target = File(File(files, "ai_models"), "embedding.litertlm")
            val parent = target.parentFile
            assertTrue(parent.mkdirs())
            val backup = File(parent, target.name + ".previous")
            backup.writeBytes(validBytes)
            target.writeBytes("corrupt-target".toByteArray(Charsets.UTF_8))
            File(parent, target.name + ".importing").writeBytes("partial".toByteArray(Charsets.UTF_8))

            assertTrue(importer.recoverInterruptedImport(files))
            assertTrue(target.readBytes().contentEquals(validBytes))
            assertFalse(backup.exists())
            assertFalse(File(parent, target.name + ".importing").exists())
            assertTrue(importer.isInstalled(files))
        } finally {
            files.deleteRecursively()
        }
    }

    @Test
    fun refusesToReplaceAnUnverifiedBackupOrEscapeThePrivateDirectory() {
        val files = temporaryDirectory()
        try {
            val importer = LocalEmbeddingModelImporter(contract())
            val target = File(File(files, "ai_models"), "embedding.litertlm")
            assertTrue(target.parentFile.mkdirs())
            File(target.parentFile, target.name + ".previous")
                .writeBytes("unverified-backup".toByteArray(Charsets.UTF_8))

            assertThrows(IllegalStateException::class.java) {
                importer.importModel(ByteArrayInputStream(validBytes), files)
            }
            assertFalse(target.exists())
            assertThrows(IllegalArgumentException::class.java) {
                LocalEmbeddingModelImporter(contract(directory = "../outside"))
            }
        } finally {
            files.deleteRecursively()
        }
    }
}
