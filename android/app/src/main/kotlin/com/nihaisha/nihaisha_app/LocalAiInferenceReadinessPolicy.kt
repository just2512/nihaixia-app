package com.nihaisha.nihaisha_app

/**
 * Decides whether an E4B Native runtime must be restored before reasoning.
 *
 * E4B and the App-managed Embedding runtime are mutually exclusive. A
 * reasoning turn may proceed only when E4B owns both Native handles and the
 * lightweight Conversation health probe succeeded.
 */
internal object LocalAiInferenceReadinessPolicy {
    fun shouldReloadE4b(
        hasEmbeddingRuntime: Boolean,
        hasEngine: Boolean,
        hasConversation: Boolean,
        nativeSessionProbeSucceeded: Boolean
    ): Boolean {
        return hasEmbeddingRuntime ||
            !hasEngine ||
            !hasConversation ||
            !nativeSessionProbeSucceeded
    }
}
