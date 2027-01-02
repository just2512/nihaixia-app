package com.nihaisha.nihaisha_app

import java.io.File
import java.io.InputStream

internal data class LocalEmbeddingImportedAsset(
    val localAssetId: String,
    val privateRelativePath: String,
    val byteLength: Long,
    val sha256: String,
    val dimension: Int,
    val inputLengthOptions: List<Int>,
    val maxInputTokens: Int,
    val maxBatchItems: Int,
    val manifestJson: String
)

/**
 * Installs the App-pinned EmbeddingGemma 2 Text 270M bundle into app-private
 * storage. Bytes are obtained from the immutable upstream model revision by
 * the caller; this class verifies the pinned digest and LiteRT-LM signature.
 *
 * Existing verified bytes are reused. A missing or corrupt file is replaced
 * atomically only after a newly downloaded copy passes every check.
 */
internal object LocalEmbeddingModelImporter {
    private const val MAX_BATCH_ITEMS = 1
    private val expectedMagic = "LITERTLM".toByteArray(Charsets.US_ASCII)

    fun ensureInstalled(
        openSource: () -> InputStream,
        filesDirectory: File,
        maxInputTokens: Int,
        newAssetId: String
    ): LocalEmbeddingImportedAsset {
        validateRequest(newAssetId, maxInputTokens)
        val target = LocalEmbeddingRuntimePolicy.resolveModelFile(
            filesDirectory,
            "ai_models/${LocalEmbeddingRuntimePolicy.MODEL_FILE_NAME}"
        )
        if (target.isFile && target.length() == LocalEmbeddingRuntimePolicy.MODEL_BYTE_LENGTH) {
            val existing = runCatching {
                val identity = LocalEmbeddingRuntimeIdentity(
                    modelConfigId = "model_$newAssetId",
                    localAssetId = newAssetId,
                    modelIdentifier = LocalEmbeddingRuntimePolicy.MODEL_IDENTIFIER,
                    modelRevision = LocalEmbeddingRuntimePolicy.MODEL_REVISION,
                    modelFingerprint = LocalEmbeddingRuntimePolicy.MODEL_SHA256,
                    privateRelativePath = "ai_models/${LocalEmbeddingRuntimePolicy.MODEL_FILE_NAME}",
                    byteLength = LocalEmbeddingRuntimePolicy.MODEL_BYTE_LENGTH,
                    dimension = LocalEmbeddingRuntimePolicy.EMBEDDING_DIMENSION,
                    normalization = LocalEmbeddingRuntimePolicy.NORMALIZATION,
                    maxInputTokens = maxInputTokens,
                    maxBatchItems = MAX_BATCH_ITEMS
                )
                LocalEmbeddingRuntimePolicy.verifyModelFile(target, identity)
                val metadata = LocalEmbeddingRuntimePolicy.inspectModelMetadata(target)
                validateMetadata(metadata, maxInputTokens)
                LocalEmbeddingRuntimePolicy.readEmbeddingTokenizerModelBytes(target)
                buildAsset(
                    target = target,
                    verified = VerifiedLocalEmbeddingFile(
                        byteLength = LocalEmbeddingRuntimePolicy.MODEL_BYTE_LENGTH,
                        sha256 = LocalEmbeddingRuntimePolicy.MODEL_SHA256
                    ),
                    metadata = metadata,
                    maxInputTokens = maxInputTokens,
                    newAssetId = newAssetId
                )
            }.getOrNull()
            if (existing != null) return existing
        }
        return install(
            source = openSource(),
            filesDirectory = filesDirectory,
            maxInputTokens = maxInputTokens,
            newAssetId = newAssetId
        )
    }

    const val PROVISIONING_SOURCE_APP_MANAGED_DOWNLOAD = "app_managed_download"
    const val PROVISIONING_SOURCE_LOCAL_FILE_IMPORT = "local_file_import"

    fun install(
        source: InputStream,
        filesDirectory: File,
        maxInputTokens: Int,
        newAssetId: String,
        provisioningSource: String = PROVISIONING_SOURCE_APP_MANAGED_DOWNLOAD
    ): LocalEmbeddingImportedAsset {
        validateRequest(newAssetId, maxInputTokens, provisioningSource)
        val target = LocalEmbeddingRuntimePolicy.resolveModelFile(
            filesDirectory,
            "ai_models/${LocalEmbeddingRuntimePolicy.MODEL_FILE_NAME}"
        )
        val parent = target.parentFile
            ?: throw IllegalStateException("AI_LOCAL_EMBEDDING_MODEL_DIRECTORY_INVALID")
        if (!parent.exists() && !parent.mkdirs()) {
            throw IllegalStateException("AI_LOCAL_EMBEDDING_MODEL_DIRECTORY_UNAVAILABLE")
        }

        val temp = File(parent, target.name + ".importing")
        LocalAiModelImportRecovery.recover(target)
        try {
            val verified = LocalEmbeddingModelImportFilePolicy.copyAndVerify(
                source = source,
                temporaryFile = temp,
                expectedByteLength = LocalEmbeddingRuntimePolicy.MODEL_BYTE_LENGTH,
                expectedSha256 = LocalEmbeddingRuntimePolicy.MODEL_SHA256,
                expectedMagic = expectedMagic
            )
            val modelMetadata = LocalEmbeddingRuntimePolicy.inspectModelMetadata(temp)
            validateMetadata(modelMetadata, maxInputTokens)
            // Verify the embedded SentencePiece section digest before commit so
            // a bad tokenizer can never replace the current private asset.
            LocalEmbeddingRuntimePolicy.readEmbeddingTokenizerModelBytes(temp)

            // Commit the verified file only after every persisted metadata
            // field and its manifest have been built successfully.
            val asset = buildAsset(
                target = target,
                verified = verified,
                metadata = modelMetadata,
                maxInputTokens = maxInputTokens,
                newAssetId = newAssetId,
                provisioningSource = provisioningSource
            )
            LocalEmbeddingModelImportFilePolicy.replaceAtomically(temp, target)
            return asset
        } catch (error: Throwable) {
            temp.delete()
            throw error
        }
    }

    private fun validateRequest(
        newAssetId: String,
        maxInputTokens: Int,
        provisioningSource: String = PROVISIONING_SOURCE_APP_MANAGED_DOWNLOAD
    ) {
        require(newAssetId.isNotBlank() && newAssetId == newAssetId.trim()) {
            "AI_LOCAL_EMBEDDING_ASSET_ID_INVALID"
        }
        require(maxInputTokens == 512) {
            "AI_LOCAL_EMBEDDING_INPUT_LIMIT_INVALID"
        }
        require(
            provisioningSource == PROVISIONING_SOURCE_APP_MANAGED_DOWNLOAD ||
                provisioningSource == PROVISIONING_SOURCE_LOCAL_FILE_IMPORT
        ) {
            "AI_LOCAL_EMBEDDING_PROVISIONING_SOURCE_INVALID"
        }
    }

    private fun validateMetadata(
        metadata: LocalEmbeddingModelMetadata,
        maxInputTokens: Int
    ) {
        require(metadata.dimension == LocalEmbeddingRuntimePolicy.EMBEDDING_DIMENSION) {
            "AI_LOCAL_EMBEDDING_MODEL_METADATA_DIMENSION_MISMATCH"
        }
        require(maxInputTokens in metadata.inputLengthOptions) {
            "AI_LOCAL_EMBEDDING_INPUT_LIMIT_UNSUPPORTED_BY_MODEL"
        }
        require(metadata.supportsCpu) {
            "AI_LOCAL_EMBEDDING_CPU_BACKEND_UNSUPPORTED"
        }
    }

    private fun buildAsset(
        target: File,
        verified: VerifiedLocalEmbeddingFile,
        metadata: LocalEmbeddingModelMetadata,
        maxInputTokens: Int,
        newAssetId: String,
        provisioningSource: String = PROVISIONING_SOURCE_APP_MANAGED_DOWNLOAD
    ): LocalEmbeddingImportedAsset {
        val manifest = buildString {
            append("{")
            append("\"manifest_version\":1,")
            append("\"asset_source\":\"user_import\",")
            append("\"provisioning_source\":\"").append(provisioningSource).append("\",")
            append("\"task_kind\":\"embedding\",")
            append("\"runtime_adapter_id\":\"litertlm_embedding_v1\",")
            append("\"model_format\":\"litertlm\",")
            append("\"model_identifier\":\"")
                .append(LocalEmbeddingRuntimePolicy.MODEL_IDENTIFIER).append("\",")
            append("\"model_revision\":\"")
                .append(LocalEmbeddingRuntimePolicy.MODEL_REVISION).append("\",")
            append("\"model_file_name\":\"")
                .append(LocalEmbeddingRuntimePolicy.MODEL_FILE_NAME).append("\",")
            append("\"byte_length\":").append(verified.byteLength).append(",")
            append("\"sha256\":\"").append(verified.sha256).append("\",")
            append("\"embedding_dimension\":")
                .append(metadata.dimension).append(",")
            append("\"embedding_normalization\":\"l2\",")
            append("\"input_length_options\":[")
                .append(metadata.inputLengthOptions.joinToString(","))
                .append("],")
            append("\"max_input_tokens\":").append(maxInputTokens).append(",")
            append("\"max_batch_items\":").append(MAX_BATCH_ITEMS).append(",")
            append("\"tokenizer_id\":\"embeddinggemma_sentencepiece\",")
            append("\"tokenizer_revision\":\"")
                .append(LocalEmbeddingRuntimePolicy.MODEL_REVISION).append("\",")
            append("\"query_prefix\":\"task: search result | query: {query}\",")
            append("\"document_prefix\":\"title: {title or none} | text: {content}\",")
            append("\"license_id\":\"Apache-2.0\"")
            append("}")
        }
        return LocalEmbeddingImportedAsset(
            localAssetId = newAssetId,
            privateRelativePath = "ai_models/${target.name}",
            byteLength = verified.byteLength,
            sha256 = verified.sha256,
            dimension = metadata.dimension,
            inputLengthOptions = metadata.inputLengthOptions.toList(),
            maxInputTokens = maxInputTokens,
            maxBatchItems = MAX_BATCH_ITEMS,
            manifestJson = manifest
        )
    }
}
