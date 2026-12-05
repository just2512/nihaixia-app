package com.nihaisha.nihaisha_app

/**
 * Closes every resident Local AI resource in deterministic dependency order.
 * One close failure must not prevent attempts to release the remaining handles.
 */
internal object LocalAiModelResourceReleasePolicy {
    fun closeAll(
        closeConversation: () -> Unit,
        closeReasoningEngine: () -> Unit,
        closeEmbeddingEngine: () -> Unit
    ) {
        var failure: Throwable? = null
        listOf(closeConversation, closeReasoningEngine, closeEmbeddingEngine).forEach { close ->
            try {
                close()
            } catch (error: Throwable) {
                if (failure == null) {
                    failure = error
                } else if (error !== failure) {
                    failure?.addSuppressed(error)
                }
            }
        }
        failure?.let {
            throw IllegalStateException("本地 AI 模型资源未能全部释放", it)
        }
    }
}
