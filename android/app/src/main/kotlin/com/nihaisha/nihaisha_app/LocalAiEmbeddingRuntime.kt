package com.nihaisha.nihaisha_app

import com.google.ai.edge.litertlm.Backend
import com.google.ai.edge.litertlm.EmbeddingEngine
import com.google.ai.edge.litertlm.EmbeddingEngineConfig
import com.google.ai.edge.litertlm.EmbeddingOptions
import com.google.ai.edge.litertlm.InputData
import java.io.File

internal enum class LocalEmbeddingPurpose(val isDocument: Boolean) {
    DOCUMENT(true),
    QUERY(false)
}

internal data class LocalEmbeddingText(
    val text: String,
    val title: String? = null,
    val tokenCount: Int
)

/**
 * Activity-owned LiteRT-LM Embedding session. The Activity serial executor
 * owns every lifecycle and inference call; this class creates no worker.
 */
internal class LocalAiEmbeddingRuntime(
    val identity: LocalEmbeddingRuntimeIdentity,
    private val modelFile: File,
    private val cacheDirectory: File
) : AutoCloseable {
    private var engine: EmbeddingEngine? = null
    private var modelMetadata: LocalEmbeddingModelMetadata? = null

    val isInitialized: Boolean
        get() = engine?.isInitialized() == true

    fun initialize(): Map<String, Any> {
        check(engine == null) { "AI_LOCAL_EMBEDDING_ALREADY_INITIALIZED" }
        LocalEmbeddingRuntimePolicy.verifyModelFile(modelFile, identity)
        val metadata = LocalEmbeddingRuntimePolicy.inspectModelMetadata(modelFile)
        LocalEmbeddingRuntimePolicy.validateModelMetadata(identity, metadata)
        if (!cacheDirectory.exists() && !cacheDirectory.mkdirs()) {
            throw IllegalStateException("AI_LOCAL_EMBEDDING_CACHE_DIRECTORY_UNAVAILABLE")
        }

        val candidate = EmbeddingEngine(
            EmbeddingEngineConfig(
                modelPath = modelFile.absolutePath,
                backend = Backend.CPU(),
                cacheDir = cacheDirectory.absolutePath,
                maxInputLength = identity.maxInputTokens
            )
        )
        // A failed native initialize must not be closed: LiteRT-LM does not
        // guarantee that an uninitialized handle can safely be released.
        candidate.initialize()
        engine = candidate
        modelMetadata = metadata
        return status()
    }

    fun embedBatch(
        inputs: List<LocalEmbeddingText>,
        purpose: LocalEmbeddingPurpose
    ): Map<String, Any> {
        LocalEmbeddingRuntimePolicy.validateBatchSize(
            inputs.size,
            identity.maxBatchItems
        )
        require(inputs.all { it.tokenCount in 1..identity.maxInputTokens }) {
            "AI_LOCAL_EMBEDDING_TOKEN_BUDGET_INVALID"
        }
        val prefixedInputs = inputs.map { item ->
            LocalEmbeddingRuntimePolicy.applyTaskPrefix(
                item.text,
                document = purpose.isDocument,
                title = item.title
            )
        }
        val active = engine
            ?: throw IllegalStateException("AI_LOCAL_EMBEDDING_RUNTIME_NOT_LOADED")
        check(active.isInitialized()) {
            "AI_LOCAL_EMBEDDING_RUNTIME_NOT_INITIALIZED"
        }

        val responses = active.computeEmbeddingBatch(
            prefixedInputs.map { text -> listOf(InputData.Text(text)) },
            EmbeddingOptions(
                normalize = identity.normalization == "l2",
                insertSpecialTokens = true,
                outputSize = identity.dimension
            )
        )
        require(responses.size == prefixedInputs.size) {
            "AI_LOCAL_EMBEDDING_RESPONSE_COUNT_MISMATCH"
        }
        val vectors = responses.map { response ->
            LocalEmbeddingRuntimePolicy.validateVector(
                response.embedding,
                identity.dimension,
                identity.normalization
            ).map { it.toDouble() }
        }
        return mapOf(
            "model_config_id" to identity.modelConfigId,
            "local_asset_id" to identity.localAssetId,
            "model_fingerprint" to identity.modelFingerprint.lowercase(),
            "dimension" to identity.dimension,
            "normalization" to identity.normalization,
            "purpose" to purpose.name.lowercase(),
            "vectors" to vectors
        )
    }

    fun status(): Map<String, Any> = mapOf(
        "loaded" to isInitialized,
        "model_config_id" to identity.modelConfigId,
        "local_asset_id" to identity.localAssetId,
        "model_identifier" to identity.modelIdentifier,
        "model_fingerprint" to identity.modelFingerprint.lowercase(),
        "dimension" to identity.dimension,
        "normalization" to identity.normalization,
        "max_input_tokens" to identity.maxInputTokens,
        "supported_input_lengths" to
            (modelMetadata?.inputLengthOptions?.toList() ?: emptyList<Int>()),
        "max_batch_items" to identity.maxBatchItems,
        "requested_backend" to "cpu"
    )

    override fun close() {
        val current = engine ?: return
        // Clear references before close to prevent subsequent calls racing release.
        engine = null
        modelMetadata = null
        if (current.isInitialized()) current.close()
    }
}
