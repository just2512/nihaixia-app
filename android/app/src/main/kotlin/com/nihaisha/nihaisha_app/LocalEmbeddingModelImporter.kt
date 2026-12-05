package com.nihaisha.nihaisha_app

import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.InputStream
import java.security.MessageDigest

internal data class LocalEmbeddingImportContract(
    val modelDirectory: String,
    val fileName: String,
    val modelIdentifier: String,
    val modelRevision: String,
    val sha256: String,
    val byteLength: Long,
    val modelFormat: String,
    val runtimeAdapterId: String,
    val licenseId: String,
    val licenseUrl: String,
    val notice: String,
    val magic: ByteArray
) {
    init {
        require(
            modelDirectory.isNotBlank() &&
                modelDirectory == modelDirectory.trim() &&
                !modelDirectory.contains('/') &&
                !modelDirectory.contains('\\') &&
                modelDirectory != "." &&
                modelDirectory != ".."
        )
        require(fileName.isNotBlank() && fileName == fileName.trim())
        require(!fileName.contains('/') && !fileName.contains('\\'))
        require(modelIdentifier.isNotBlank() && modelRevision.isNotBlank())
        require(sha256.matches(Regex("^[a-fA-F0-9]{64}$")))
        require(byteLength > magic.size && magic.isNotEmpty())
        require(modelFormat.isNotBlank() && runtimeAdapterId.isNotBlank())
        require(licenseId.isNotBlank() && licenseUrl.isNotBlank() && notice.isNotBlank())
    }

    companion object {
        fun embeddingGemma2Text270m() = LocalEmbeddingImportContract(
            modelDirectory = "ai_models",
            fileName = "embeddinggemma-2-text-270m.litertlm",
            modelIdentifier = "litert-community/embeddinggemma-2-text-270m-litert-lm",
            modelRevision = "8c9f652b5233a80313d5c848f3656e492cf0397f",
            sha256 = "2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb",
            byteLength = 164626432L,
            modelFormat = "litertlm-embedding",
            runtimeAdapterId = "litertlm-embedding",
            licenseId = "Apache-2.0",
            licenseUrl = "https://www.apache.org/licenses/LICENSE-2.0",
            notice = "EmbeddingGemma 2 Text 270M; LiteRT Community; Apache-2.0",
            magic = byteArrayOf(0x4c, 0x49, 0x54, 0x45, 0x52, 0x54, 0x4c, 0x4d)
        )
    }
}

internal data class LocalEmbeddingImportedAsset(
    val modelIdentifier: String,
    val modelRevision: String,
    val sha256: String,
    val privateRelativePath: String,
    val byteLength: Long,
    val modelFormat: String,
    val runtimeAdapterId: String,
    val licenseId: String,
    val licenseUrl: String,
    val notice: String
)

/**
 * Installs only the exact model artifact described by [contract].
 *
 * The importer validates size, SHA-256 and container magic before replacing
 * an existing file. Temporary and backup files stay beside the target so
 * rename/rollback never crosses filesystems. It does not register a ModelConfig
 * or TaskModelSelection; those remain explicit, separate user actions.
 */
internal class LocalEmbeddingModelImporter(
    private val contract: LocalEmbeddingImportContract =
        LocalEmbeddingImportContract.embeddingGemma2Text270m()
) {
    private val temporarySuffix = ".importing"
    private val backupSuffix = ".previous"

    fun importModel(input: InputStream, filesDirectory: File): LocalEmbeddingImportedAsset =
        try {
            importModelInternal(input, filesDirectory)
        } finally {
            runCatching { input.close() }
        }

    private fun importModelInternal(
        input: InputStream,
        filesDirectory: File
    ): LocalEmbeddingImportedAsset {
        val target = resolveTarget(filesDirectory)
        val parent = target.parentFile
            ?: throw IllegalStateException("AI_LOCAL_EMBEDDING_MODEL_DIRECTORY_UNAVAILABLE")
        if (!parent.exists() && !parent.mkdirs()) {
            throw IllegalStateException("AI_LOCAL_EMBEDDING_MODEL_DIRECTORY_CREATE_FAILED")
        }

        recoverInterruptedImport(target)
        val temporary = File(parent, target.name + temporarySuffix)
        val backup = File(parent, target.name + backupSuffix)
        if (temporary.exists() && !temporary.delete()) {
            throw IllegalStateException("AI_LOCAL_EMBEDDING_STALE_TEMP_CLEANUP_FAILED")
        }

        try {
            val actual = copyAndHash(input, temporary)
            require(actual.byteLength == contract.byteLength) {
                "AI_LOCAL_EMBEDDING_MODEL_SIZE_MISMATCH"
            }
            require(actual.sha256.equals(contract.sha256, ignoreCase = true)) {
                "AI_LOCAL_EMBEDDING_MODEL_HASH_MISMATCH"
            }
            require(actual.header.contentEquals(contract.magic)) {
                "AI_LOCAL_EMBEDDING_MODEL_FORMAT_INVALID"
            }

            // The selected input is fully verified before treating an already
            // installed identical artifact as an idempotent no-op.
            if (isVerifiedFile(target)) {
                temporary.delete()
                return importedAsset()
            }
            if (backup.exists() && !isVerifiedFile(backup)) {
                throw IllegalStateException("AI_LOCAL_EMBEDDING_BACKUP_STATUS_UNKNOWN")
            }
            if (backup.exists() && !backup.delete()) {
                throw IllegalStateException("AI_LOCAL_EMBEDDING_BACKUP_CLEANUP_FAILED")
            }
            val hadTarget = target.exists()
            if (hadTarget && !target.renameTo(backup)) {
                throw IllegalStateException("AI_LOCAL_EMBEDDING_MODEL_BACKUP_FAILED")
            }
            if (!temporary.renameTo(target)) {
                if (hadTarget) backup.renameTo(target)
                throw IllegalStateException("AI_LOCAL_EMBEDDING_MODEL_INSTALL_FAILED")
            }
            if (!isVerifiedFile(target)) {
                target.delete()
                if (hadTarget && backup.exists()) backup.renameTo(target)
                throw IllegalStateException("AI_LOCAL_EMBEDDING_INSTALLED_FILE_REVERIFY_FAILED")
            }

            // The replacement is verified before deleting the previous file.
            if (backup.exists()) backup.delete()
            return importedAsset()
        } catch (error: Throwable) {
            if (temporary.exists()) temporary.delete()
            if (!isVerifiedFile(target) && isVerifiedFile(backup)) {
                if (target.exists()) target.delete()
                backup.renameTo(target)
            }
            throw error
        }
    }

    fun recoverInterruptedImport(filesDirectory: File): Boolean =
        recoverInterruptedImport(resolveTarget(filesDirectory))

    fun isInstalled(filesDirectory: File): Boolean =
        isVerifiedFile(resolveTarget(filesDirectory))

    fun resolveTarget(filesDirectory: File): File {
        val filesRoot = filesDirectory.canonicalFile
        val root = File(filesRoot, contract.modelDirectory).canonicalFile
        require(root.parentFile == filesRoot) {
            "AI_LOCAL_EMBEDDING_PATH_OUTSIDE_PRIVATE_FILES_DIRECTORY"
        }
        val target = File(root, contract.fileName).canonicalFile
        require(target.parentFile == root) {
            "AI_LOCAL_EMBEDDING_PATH_OUTSIDE_PRIVATE_MODEL_DIRECTORY"
        }
        return target
    }

    private fun recoverInterruptedImport(target: File): Boolean {
        val parent = target.parentFile ?: return false
        val temporary = File(parent, target.name + temporarySuffix)
        val backup = File(parent, target.name + backupSuffix)

        if (isVerifiedFile(target)) {
            if (temporary.exists()) temporary.delete()
            if (backup.exists() && isVerifiedFile(backup)) backup.delete()
            return false
        }

        if (isVerifiedFile(backup)) {
            if (target.exists() && !target.delete()) {
                throw IllegalStateException("AI_LOCAL_EMBEDDING_CORRUPT_TARGET_CLEANUP_FAILED")
            }
            if (!backup.renameTo(target)) {
                throw IllegalStateException("AI_LOCAL_EMBEDDING_BACKUP_RESTORE_FAILED")
            }
            if (temporary.exists()) temporary.delete()
            return true
        }

        if (backup.exists()) {
            throw IllegalStateException("AI_LOCAL_EMBEDDING_BACKUP_STATUS_UNKNOWN")
        }
        if (temporary.exists() && !temporary.delete()) {
            throw IllegalStateException("AI_LOCAL_EMBEDDING_STALE_TEMP_CLEANUP_FAILED")
        }
        return false
    }

    private data class CopyResult(
        val byteLength: Long,
        val sha256: String,
        val header: ByteArray
    )

    private fun copyAndHash(input: InputStream, destination: File): CopyResult {
        val digest = MessageDigest.getInstance("SHA-256")
        val header = ByteArray(contract.magic.size)
        var headerBytes = 0
        var totalBytes = 0L
        input.use { source ->
            FileOutputStream(destination).use { output ->
                val buffer = ByteArray(1024 * 1024)
                while (true) {
                    val count = source.read(buffer)
                    if (count < 0) break
                    if (count == 0) continue
                    totalBytes += count
                    require(totalBytes <= contract.byteLength) {
                        "AI_LOCAL_EMBEDDING_MODEL_SIZE_EXCEEDED"
                    }
                    digest.update(buffer, 0, count)
                    if (headerBytes < header.size) {
                        val copied = minOf(count, header.size - headerBytes)
                        buffer.copyInto(header, headerBytes, 0, copied)
                        headerBytes += copied
                    }
                    output.write(buffer, 0, count)
                }
                output.fd.sync()
            }
        }
        return CopyResult(
            byteLength = totalBytes,
            sha256 = digest.digest().joinToString("") { "%02x".format(it.toInt() and 0xff) },
            header = header
        )
    }

    private fun isVerifiedFile(file: File): Boolean {
        if (!file.isFile || file.length() != contract.byteLength) return false
        val digest = MessageDigest.getInstance("SHA-256")
        val header = ByteArray(contract.magic.size)
        var headerBytes = 0
        FileInputStream(file).use { input ->
            val buffer = ByteArray(1024 * 1024)
            while (true) {
                val count = input.read(buffer)
                if (count < 0) break
                if (count == 0) continue
                digest.update(buffer, 0, count)
                if (headerBytes < header.size) {
                    val copied = minOf(count, header.size - headerBytes)
                    buffer.copyInto(header, headerBytes, 0, copied)
                    headerBytes += copied
                }
            }
        }
        val hash = digest.digest().joinToString("") { "%02x".format(it.toInt() and 0xff) }
        return header.contentEquals(contract.magic) &&
            hash.equals(contract.sha256, ignoreCase = true)
    }

    private fun importedAsset() = LocalEmbeddingImportedAsset(
        modelIdentifier = contract.modelIdentifier,
        modelRevision = contract.modelRevision,
        sha256 = contract.sha256.lowercase(),
        privateRelativePath = "${contract.modelDirectory}/${contract.fileName}",
        byteLength = contract.byteLength,
        modelFormat = contract.modelFormat,
        runtimeAdapterId = contract.runtimeAdapterId,
        licenseId = contract.licenseId,
        licenseUrl = contract.licenseUrl,
        notice = contract.notice
    )
}
