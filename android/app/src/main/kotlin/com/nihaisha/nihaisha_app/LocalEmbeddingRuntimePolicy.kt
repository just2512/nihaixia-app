package com.nihaisha.nihaisha_app

import com.google.ai.edge.litertlm.BackendType
import com.google.ai.edge.litertlm.ModelInfo
import com.google.ai.edge.litertlm.Modality
import java.io.File
import java.io.FileInputStream
import java.io.RandomAccessFile
import java.security.MessageDigest
import kotlin.math.abs
import kotlin.math.sqrt

internal data class LocalEmbeddingRuntimeIdentity(
    val modelConfigId: String,
    val localAssetId: String,
    val modelIdentifier: String,
    val modelRevision: String,
    val modelFingerprint: String,
    val privateRelativePath: String,
    val byteLength: Long,
    val dimension: Int,
    val normalization: String,
    val maxInputTokens: Int,
    val maxBatchItems: Int
)

internal data class LocalEmbeddingModelMetadata(
    val dimension: Int,
    val inputLengthOptions: IntArray,
    val supportsCpu: Boolean
)

internal object LocalEmbeddingRuntimePolicy {
    const val MODEL_IDENTIFIER =
        "litert-community/embeddinggemma-2-text-270m-litert-lm"
    const val MODEL_REVISION = "8c9f652b5233a80313d5c848f3656e492cf0397f"
    const val MODEL_FILE_NAME = "embeddinggemma-2-text-270m.litertlm"
    const val MODEL_SHA256 =
        "2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb"
    const val MODEL_BYTE_LENGTH = 164626432L
    const val TOKENIZER_MODEL_OFFSET = 32768L
    const val TOKENIZER_MODEL_BYTE_LENGTH = 4689013
    const val TOKENIZER_MODEL_SHA256 =
        "e594c8a90eb08d8bda498ff4747977dc827ae0c3c56b5c0d41a605a22d02ef03"
    const val EMBEDDING_DIMENSION = 768
    const val NORMALIZATION = "l2"
    const val MAX_BATCH_ITEMS = 1
    const val MODEL_DIRECTORY = "ai_models"

    private const val SEARCH_QUERY_PREFIX = "task: search result | query: "
    private const val DOCUMENT_PREFIX = "title: "

    fun validateIdentity(identity: LocalEmbeddingRuntimeIdentity) {
        requireTrimmed(identity.modelConfigId, "AI_LOCAL_EMBEDDING_MODEL_CONFIG_ID_INVALID")
        requireTrimmed(identity.localAssetId, "AI_LOCAL_EMBEDDING_ASSET_ID_INVALID")
        require(identity.modelIdentifier == MODEL_IDENTIFIER) {
            "AI_LOCAL_EMBEDDING_MODEL_UNSUPPORTED"
        }
        require(identity.modelRevision == MODEL_REVISION) {
            "AI_LOCAL_EMBEDDING_MODEL_REVISION_MISMATCH"
        }
        require(identity.modelFingerprint.equals(MODEL_SHA256, ignoreCase = true)) {
            "AI_LOCAL_EMBEDDING_MODEL_FINGERPRINT_MISMATCH"
        }
        require(identity.byteLength == MODEL_BYTE_LENGTH) {
            "AI_LOCAL_EMBEDDING_MODEL_SIZE_MISMATCH"
        }
        require(identity.dimension == EMBEDDING_DIMENSION) {
            "AI_LOCAL_EMBEDDING_DIMENSION_MISMATCH"
        }
        require(identity.normalization == NORMALIZATION) {
            "AI_LOCAL_EMBEDDING_NORMALIZATION_UNSUPPORTED"
        }
        require(identity.maxInputTokens > 0) {
            "AI_LOCAL_EMBEDDING_INPUT_LIMIT_UNKNOWN"
        }
        require(identity.maxBatchItems in 1..MAX_BATCH_ITEMS) {
            "AI_LOCAL_EMBEDDING_BATCH_LIMIT_UNSUPPORTED"
        }
        validatePrivateRelativePath(identity.privateRelativePath)
    }

    fun validateModelMetadata(
        identity: LocalEmbeddingRuntimeIdentity,
        metadata: LocalEmbeddingModelMetadata
    ) {
        validateIdentity(identity)
        require(metadata.dimension == identity.dimension) {
            "AI_LOCAL_EMBEDDING_MODEL_METADATA_DIMENSION_MISMATCH"
        }
        require(metadata.inputLengthOptions.isNotEmpty()) {
            "AI_LOCAL_EMBEDDING_MODEL_INPUT_LENGTHS_UNKNOWN"
        }
        require(metadata.inputLengthOptions.all { it > 0 }) {
            "AI_LOCAL_EMBEDDING_MODEL_INPUT_LENGTHS_INVALID"
        }
        require(identity.maxInputTokens in metadata.inputLengthOptions) {
            "AI_LOCAL_EMBEDDING_INPUT_LIMIT_UNSUPPORTED_BY_MODEL"
        }
        require(metadata.supportsCpu) {
            "AI_LOCAL_EMBEDDING_CPU_BACKEND_UNSUPPORTED"
        }
    }

    fun inspectModelMetadata(modelFile: File): LocalEmbeddingModelMetadata {
        require(modelFile.isFile) { "AI_LOCAL_EMBEDDING_ASSET_MISSING" }
        return ModelInfo.from(modelFile.absolutePath).use { modelInfo ->
            val embedding = modelInfo as? ModelInfo.Embedding
                ?: throw IllegalArgumentException("AI_LOCAL_EMBEDDING_MODEL_TYPE_MISMATCH")
            val dimension = embedding.dimension()
                ?: throw IllegalStateException("AI_LOCAL_EMBEDDING_MODEL_DIMENSION_UNKNOWN")
            val inputLengths = embedding.signatureSelection()
                ?: throw IllegalStateException("AI_LOCAL_EMBEDDING_MODEL_INPUT_LENGTHS_UNKNOWN")
            val cpu = embedding.supportedBackends(Modality.TEXT)
                .contains(BackendType.CPU)
            LocalEmbeddingModelMetadata(
                dimension = dimension,
                inputLengthOptions = inputLengths,
                supportsCpu = cpu
            )
        }
    }

    fun resolveModelFile(filesDirectory: File, privateRelativePath: String): File {
        validatePrivateRelativePath(privateRelativePath)
        val root = File(filesDirectory, MODEL_DIRECTORY).canonicalFile
        val candidate = File(filesDirectory, privateRelativePath).canonicalFile
        val rootPrefix = root.path + File.separator
        require(candidate.path.startsWith(rootPrefix)) {
            "AI_LOCAL_EMBEDDING_PATH_OUTSIDE_PRIVATE_MODEL_DIRECTORY"
        }
        require(candidate.name == MODEL_FILE_NAME) {
            "AI_LOCAL_EMBEDDING_MODEL_FILE_NAME_MISMATCH"
        }
        return candidate
    }

    fun verifyModelFile(file: File, identity: LocalEmbeddingRuntimeIdentity) {
        validateIdentity(identity)
        require(file.isFile) { "AI_LOCAL_EMBEDDING_ASSET_MISSING" }
        require(file.length() == identity.byteLength) {
            "AI_LOCAL_EMBEDDING_MODEL_SIZE_MISMATCH"
        }
        val digest = MessageDigest.getInstance("SHA-256")
        FileInputStream(file).use { input ->
            val buffer = ByteArray(1024 * 1024)
            while (true) {
                val read = input.read(buffer)
                if (read < 0) break
                if (read == 0) continue
                digest.update(buffer, 0, read)
            }
        }
        val actual = digest.digest().joinToString("") { byte ->
            "%02x".format(byte.toInt() and 0xff)
        }
        require(actual.equals(identity.modelFingerprint, ignoreCase = true)) {
            "AI_LOCAL_EMBEDDING_MODEL_HASH_MISMATCH"
        }
    }

    /**
     * Reads the tokenizer section embedded in the pinned private LiteRT-LM
     * bundle. This verifies the full pinned container length and the exact
     * tokenizer range digest; the full model SHA is rechecked before inference.
     */
    fun readEmbeddingTokenizerModelBytes(modelFile: File): ByteArray {
        require(modelFile.isFile) { "AI_LOCAL_EMBEDDING_ASSET_MISSING" }
        require(modelFile.length() == MODEL_BYTE_LENGTH) {
            "AI_LOCAL_EMBEDDING_MODEL_SIZE_MISMATCH"
        }
        return readVerifiedFileRange(
            file = modelFile,
            offset = TOKENIZER_MODEL_OFFSET,
            length = TOKENIZER_MODEL_BYTE_LENGTH,
            expectedSha256 = TOKENIZER_MODEL_SHA256
        )
    }

    internal fun readVerifiedFileRange(
        file: File,
        offset: Long,
        length: Int,
        expectedSha256: String
    ): ByteArray {
        require(file.isFile) { "AI_LOCAL_EMBEDDING_TOKENIZER_ASSET_MISSING" }
        require(offset >= 0L && length > 0) {
            "AI_LOCAL_EMBEDDING_TOKENIZER_RANGE_INVALID"
        }
        require(Regex("^[a-fA-F0-9]{64}$").matches(expectedSha256)) {
            "AI_LOCAL_EMBEDDING_TOKENIZER_SHA_INVALID"
        }
        require(offset <= file.length() - length.toLong()) {
            "AI_LOCAL_EMBEDDING_TOKENIZER_RANGE_OUT_OF_BOUNDS"
        }

        val bytes = ByteArray(length)
        RandomAccessFile(file, "r").use { source ->
            source.seek(offset)
            source.readFully(bytes)
        }
        val actualSha256 = MessageDigest.getInstance("SHA-256")
            .digest(bytes)
            .joinToString("") { byte -> "%02x".format(byte.toInt() and 0xff) }
        require(actualSha256.equals(expectedSha256, ignoreCase = true)) {
            "AI_LOCAL_EMBEDDING_TOKENIZER_HASH_MISMATCH"
        }
        return bytes
    }

    fun validateBatchSize(inputCount: Int, maxBatchItems: Int) {
        require(inputCount in 1..maxBatchItems && maxBatchItems <= MAX_BATCH_ITEMS) {
            "AI_LOCAL_EMBEDDING_BATCH_SIZE_INVALID"
        }
    }

    fun applyTaskPrefix(
        text: String,
        document: Boolean,
        title: String? = null
    ): String {
        val normalized = text.trim()
        require(normalized.isNotEmpty()) { "AI_LOCAL_EMBEDDING_INPUT_EMPTY" }
        if (!document) return SEARCH_QUERY_PREFIX + normalized
        val normalizedTitle = title?.trim()?.takeIf { it.isNotEmpty() } ?: "none"
        require(!normalizedTitle.contains('\n') && !normalizedTitle.contains('\r')) {
            "AI_LOCAL_EMBEDDING_DOCUMENT_TITLE_INVALID"
        }
        return DOCUMENT_PREFIX + normalizedTitle + " | text: " + normalized
    }

    fun validateVector(
        values: FloatArray,
        expectedDimension: Int,
        normalization: String
    ): FloatArray {
        require(expectedDimension == EMBEDDING_DIMENSION) {
            "AI_LOCAL_EMBEDDING_DIMENSION_UNSUPPORTED"
        }
        require(values.size == expectedDimension) {
            "AI_LOCAL_EMBEDDING_VECTOR_DIMENSION_MISMATCH"
        }
        require(values.all { it.isFinite() }) {
            "AI_LOCAL_EMBEDDING_VECTOR_NON_FINITE"
        }
        if (normalization == "l2") {
            val norm = sqrt(values.sumOf { it.toDouble() * it.toDouble() })
            require(norm.isFinite() && abs(norm - 1.0) <= 1e-3) {
                "AI_LOCAL_EMBEDDING_VECTOR_NORMALIZATION_MISMATCH"
            }
        } else {
            throw IllegalArgumentException("AI_LOCAL_EMBEDDING_NORMALIZATION_UNSUPPORTED")
        }
        return values.copyOf()
    }

    private fun validatePrivateRelativePath(value: String) {
        require(value.isNotBlank() && value == value.trim()) {
            "AI_LOCAL_EMBEDDING_PRIVATE_PATH_INVALID"
        }
        require(!value.startsWith("/") && !value.contains('\\')) {
            "AI_LOCAL_EMBEDDING_PRIVATE_PATH_INVALID"
        }
        val components = value.split('/')
        require(
            components.size == 2 &&
                components[0] == MODEL_DIRECTORY &&
                components[1] == MODEL_FILE_NAME &&
                components.none { it.isBlank() || it == "." || it == ".." }
        ) {
            "AI_LOCAL_EMBEDDING_PRIVATE_PATH_INVALID"
        }
    }

    private fun requireTrimmed(value: String, code: String) {
        require(value.isNotBlank() && value == value.trim()) { code }
    }
}

/**
 * Runs a task while owning its Native runtime lease inside one serialized task.
 * Release is attempted after initialization or execution failure as well.
 */
internal object LocalEmbeddingRuntimeLeasePolicy {
    fun <T> execute(
        initialize: () -> Unit,
        operation: () -> T,
        release: () -> Unit
    ): T {
        try {
            initialize()
            return operation()
        } finally {
            release()
        }
    }
}
