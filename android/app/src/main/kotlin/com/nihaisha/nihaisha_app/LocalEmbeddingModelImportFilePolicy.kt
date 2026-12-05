package com.nihaisha.nihaisha_app

import java.io.File
import java.io.InputStream
import java.security.MessageDigest

internal data class VerifiedLocalEmbeddingFile(
    val byteLength: Long,
    val sha256: String
)

/**
 * Streaming byte verification and replace/rollback policy. Kept independent
 * from ModelInfo/JNI so ordinary JVM tests can exercise install transactions.
 */
internal object LocalEmbeddingModelImportFilePolicy {
    fun copyAndVerify(
        source: InputStream,
        temporaryFile: File,
        expectedByteLength: Long,
        expectedSha256: String,
        expectedMagic: ByteArray
    ): VerifiedLocalEmbeddingFile {
        require(expectedByteLength > 0) { "AI_LOCAL_EMBEDDING_EXPECTED_SIZE_INVALID" }
        require(Regex("^[a-fA-F0-9]{64}$").matches(expectedSha256)) {
            "AI_LOCAL_EMBEDDING_EXPECTED_SHA_INVALID"
        }
        require(expectedMagic.isNotEmpty()) { "AI_LOCAL_EMBEDDING_EXPECTED_MAGIC_INVALID" }

        temporaryFile.parentFile?.let { parent ->
            if (!parent.exists() && !parent.mkdirs()) {
                throw IllegalStateException("AI_LOCAL_EMBEDDING_TEMP_DIRECTORY_UNAVAILABLE")
            }
        }
        val digest = MessageDigest.getInstance("SHA-256")
        var totalBytes = 0L
        try {
            source.use { input ->
                temporaryFile.outputStream().buffered().use { output ->
                    val buffer = ByteArray(1024 * 1024)
                    while (true) {
                        val count = input.read(buffer)
                        if (count < 0) break
                        if (count == 0) continue
                        totalBytes += count
                        require(totalBytes <= expectedByteLength) {
                            "AI_LOCAL_EMBEDDING_MODEL_SIZE_EXCEEDED"
                        }
                        digest.update(buffer, 0, count)
                        output.write(buffer, 0, count)
                    }
                }
            }
            require(totalBytes == expectedByteLength && temporaryFile.length() == expectedByteLength) {
                "AI_LOCAL_EMBEDDING_MODEL_SIZE_MISMATCH"
            }
            val actualSha = digest.digest().joinToString("") {
                "%02x".format(it.toInt() and 0xff)
            }
            require(actualSha.equals(expectedSha256, ignoreCase = true)) {
                "AI_LOCAL_EMBEDDING_MODEL_HASH_MISMATCH"
            }
            val magic = ByteArray(expectedMagic.size)
            temporaryFile.inputStream().use { input ->
                var offset = 0
                while (offset < magic.size) {
                    val count = input.read(magic, offset, magic.size - offset)
                    if (count < 0) break
                    offset += count
                }
                require(offset == expectedMagic.size && magic.contentEquals(expectedMagic)) {
                    "AI_LOCAL_EMBEDDING_MODEL_FORMAT_INVALID"
                }
            }
            return VerifiedLocalEmbeddingFile(totalBytes, actualSha)
        } catch (error: Throwable) {
            temporaryFile.delete()
            throw error
        }
    }

    fun replaceAtomically(temporaryFile: File, targetFile: File) {
        require(temporaryFile.isFile) { "AI_LOCAL_EMBEDDING_TEMP_FILE_MISSING" }
        val parent = targetFile.parentFile
            ?: throw IllegalArgumentException("AI_LOCAL_EMBEDDING_MODEL_DIRECTORY_INVALID")
        if (!parent.exists() && !parent.mkdirs()) {
            throw IllegalStateException("AI_LOCAL_EMBEDDING_MODEL_DIRECTORY_UNAVAILABLE")
        }
        val backup = File(parent, targetFile.name + ".previous")
        var backupCreated = false
        try {
            if (targetFile.exists()) {
                require(targetFile.isFile && targetFile.renameTo(backup)) {
                    "AI_LOCAL_EMBEDDING_EXISTING_ASSET_CANNOT_BE_PRESERVED"
                }
                backupCreated = true
            }
            if (!temporaryFile.renameTo(targetFile)) {
                throw IllegalStateException("AI_LOCAL_EMBEDDING_ATOMIC_INSTALL_FAILED")
            }
            if (backupCreated && backup.exists() && !backup.delete()) {
                throw IllegalStateException("AI_LOCAL_EMBEDDING_STALE_BACKUP_CLEANUP_FAILED")
            }
        } catch (error: Throwable) {
            temporaryFile.delete()
            if (backupCreated && backup.exists()) {
                if (targetFile.exists() && !targetFile.delete()) {
                    error.addSuppressed(
                        IllegalStateException("AI_LOCAL_EMBEDDING_NEW_ASSET_ROLLBACK_FAILED")
                    )
                }
                if (!targetFile.exists() && !backup.renameTo(targetFile)) {
                    error.addSuppressed(
                        IllegalStateException("AI_LOCAL_EMBEDDING_PREVIOUS_ASSET_RESTORE_FAILED")
                    )
                }
            }
            throw error
        }
    }
}
