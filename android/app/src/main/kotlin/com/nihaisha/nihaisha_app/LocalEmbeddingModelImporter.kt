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
 * Installs only the exact, user-supplied EmbeddingGemma 2 Text 270M bundle.
 *
 * This verifies bytes and LiteRT-LM model metadata. It does not initialize an
 * inference engine, certify a publisher signature, or claim device runtime
 * acceptance. The selected input length must be one of the compiled model
 * signatures; maxBatchItems stays at one until Find N2 memory traces justify
 * increasing it.
 */
internal object LocalEmbeddingModelImporter {
    private const val MAX_BATCH_ITEMS = 1
    private val expectedMagic = "LITERTLM".toByteArray(Charsets.US_ASCII)

    fun install(
        source: InputStream,
        filesDirectory: File,
        maxInputTokens: Int,
        newAssetId: String
    ): LocalEmbeddingImportedAsset {
        require(newAssetId.isNotBlank() && newAssetId == newAssetId.trim()) {
            "AI_LOCAL_EMBEDDING_ASSET_ID_INVALID"
        }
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
            require(modelMetadata.dimension == LocalEmbeddingRuntimePolicy.EMBEDDING_DIMENSION) {
                "AI_LOCAL_EMBEDDING_MODEL_METADATA_DIMENSION_MISMATCH"
            }
            require(maxInputTokens in modelMetadata.inputLengthOptions) {
                "AI_LOCAL_EMBEDDING_INPUT_LIMIT_UNSUPPORTED_BY_MODEL"
            }
            require(modelMetadata.supportsCpu) {
                "AI_LOCAL_EMBEDDING_CPU_BACKEND_UNSUPPORTED"
            }

            val manifest = buildString {
                append("{")
                append("\"manifest_version\":1,")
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
                    .append(modelMetadata.dimension).append(",")
                append("\"embedding_normalization\":\"l2\",")
                append("\"input_length_options\":[")
                    .append(modelMetadata.inputLengthOptions.joinToString(","))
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
            // Commit the verified file only after every persisted metadata
            // field and its manifest have been built successfully.
            LocalEmbeddingModelImportFilePolicy.replaceAtomically(temp, target)
            return LocalEmbeddingImportedAsset(
                localAssetId = newAssetId,
                privateRelativePath = "ai_models/${target.name}",
                byteLength = verified.byteLength,
                sha256 = verified.sha256,
                dimension = modelMetadata.dimension,
                inputLengthOptions = modelMetadata.inputLengthOptions.toList(),
                maxInputTokens = maxInputTokens,
                maxBatchItems = MAX_BATCH_ITEMS,
                manifestJson = manifest
            )
        } catch (error: Throwable) {
            temp.delete()
            throw error
        }
    }
}
