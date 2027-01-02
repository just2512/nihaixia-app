package com.nihaisha.nihaisha_app

/**
 * JSON Schema constraints for the existing ReasoningResponse v1 envelope.
 *
 * The schema constrains only syntax and field types at generation time. Dart's
 * ReasoningResponseCodec remains authoritative for semantic consistency,
 * request/evidence binding, capability allowlists and provenance validation.
 */
internal object StructuredReasoningResponseSchemaPolicy {
    private val baseRequiredFields = listOf(
        "schemaVersion",
        "requestId",
        "responseKind",
        "status",
        "segments",
        "referencedEvidenceIds",
        "unknowns",
        "conflicts",
        "omittedEvidenceIds"
    )

    /**
     * Complete response-JSON budget for the 4096-token window.
     *
     * The window is shared by prefill and decode, and outputReserveTokens=1024
     * is the headroom the pre-send gate guarantees after a maximal accepted
     * input (text: inputTokens <= 4096 - 1024 = 3072; attachment:
     * inputTokens <= 4096 - 1024 - 512 = 2560). LiteRT-LM 0.18.0 supports a
     * real decode cap (the Conversation `sendMessage` `maxOutputToken` parameter),
     * so MainActivity passes `maxOutputTokenFor(prepared.inputTokenCount)`
     * instead of letting generation run into the KV window.
     *
     * The schema bounds below cover every variable output field, not only
     * segments. With the pinned Gemma tokenizer (fixture
     * embeddinggemma2-tokenizer.model.gz):
     * - empty envelope: 64 tokens;
     * - primary deep answer (2 segments x 200 chars + 1 evidence id): 469 tokens;
     * - with all four note items (2 x 40 chars each in unknowns/conflicts): 619;
     * - all optional fields at their simultaneous maximum (segments + notes +
     *   both evidence id arrays + actionProposal): 980 tokens, inside the
     *   1024-token output reserve with a 44-token margin;
     * - image primary (observations 4 x 120 + 2 x 200 segments + 1 id): 947;
     *   image full all-field maximum: 1459, inside the attachment path's
     *   >= 1536-token cap (additionalReserve=512);
     * - audio primary (transcriptDraft 400 + 2 x 200 segments + 1 id): 861;
     *   audio full all-field maximum: 1373, also inside >= 1536.
     * Relaxing segments to 2 x 240 would push the text all-field maximum to
     * 1060 (> 1024), so the r15 bounds stay; 2 x 220 measures 1020 with only a
     * 4-token margin and is not worth the truncation risk. This is the reason
     * the cap uses the actual per-request prepared headroom rather than a blind
     * 1024 cut.
     */
    internal const val maxSegmentItems = 2
    internal const val maxSegmentItemLength = 200
    internal const val maxNoteItems = 2
    internal const val maxNoteItemLength = 40

    internal const val maxEvidenceIdItems = 4
    internal const val maxEvidenceIdLength = 96

    internal const val maxProposalIdLength = 48
    internal const val maxCapabilityIdLength = 32
    internal const val maxActionArgumentValueLength = 32
    internal val actionArgumentKeys = listOf("value", "unit", "standard", "term")

    internal const val maxImageObservationItems = 4
    internal const val maxImageObservationItemLength = 120
    internal const val maxAudioTranscriptDraftLength = 400

    /**
     * Hard LiteRT-LM decode cap for one structured response. It equals the
     * remaining KV window after the prepared input and is never below the
     * 1024-token outputReserve floor because LocalAiMessageInputPolicy.prepare
     * already rejected any input whose totalReserve exceeds 4096.
     */
    internal fun maxOutputTokenFor(preparedInputTokenCount: Int): Int {
        val cap = LocalAiMessageInputPolicy.enforcedContextTokens -
            preparedInputTokenCount
        require(cap >= LocalAiMessageInputPolicy.outputReserveTokens) {
            "STRUCTURED_RESPONSE_GENERATION_CAP_BELOW_RESERVE"
        }
        return cap
    }

    private val responseKindsWithoutProposal = listOf(
        "ANSWER",
        "CLARIFICATION",
        "REFUSAL",
        "INSUFFICIENT_EVIDENCE"
    )

    private val responseKinds = listOf(
        "ANSWER",
        "CLARIFICATION",
        "ACTION_PROPOSAL",
        "REFUSAL",
        "INSUFFICIENT_EVIDENCE"
    )

    private val modelStatuses = listOf(
        "COMPLETED",
        "INSUFFICIENT_EVIDENCE"
    )

    /**
     * [allowActionProposal] is the request's own capability allowlist presence
     * (Dart `reasoningRequest.allowedCapabilityIds.isNotEmpty`, sent as
     * `allow_action_proposal` on the Native channel). Find N2 r16: with
     * ACTION_PROPOSAL reachable in the grammar but no allowlist entry, E4B
     * filled the optional field with placeholders ("proposalId":"N/A") on an
     * ANSWER and the codec rejected the turn. When the request cannot accept a
     * proposal, both the responseKind value and the actionProposal property are
     * removed from the grammar, matching the Dart contract rule "never return
     * ACTION_PROPOSAL when actionCapabilityAllowlist is empty".
     */
    internal fun schemaFor(
        requestId: String,
        attachmentType: String? = null,
        allowActionProposal: Boolean = true
    ): Map<String, Any?> {
        require(requestId.isNotBlank()) { "STRUCTURED_RESPONSE_SCHEMA_REQUEST_ID_EMPTY" }
        require(attachmentType == null || attachmentType == "image" || attachmentType == "audio") {
            "STRUCTURED_RESPONSE_SCHEMA_ATTACHMENT_TYPE_UNSUPPORTED"
        }

        val properties = linkedMapOf<String, Any?>(
            "schemaVersion" to mapOf(
                "type" to "integer",
                "enum" to listOf(1)
            ),
            // A one-value enum binds the generated envelope to this exact turn.
            "requestId" to mapOf(
                "type" to "string",
                "enum" to listOf(requestId)
            ),
            "responseKind" to mapOf(
                "type" to "string",
                "enum" to if (allowActionProposal) responseKinds else responseKindsWithoutProposal
            ),
            "status" to mapOf(
                "type" to "string",
                "enum" to modelStatuses
            ),
            "segments" to stringArray(
                minItems = 1,
                itemMaxLength = maxSegmentItemLength,
                maxItems = maxSegmentItems
            ),
            "referencedEvidenceIds" to stringArray(
                maxItems = maxEvidenceIdItems,
                itemMaxLength = maxEvidenceIdLength
            ),
            "unknowns" to stringArray(
                itemMaxLength = maxNoteItemLength,
                maxItems = maxNoteItems
            ),
            "conflicts" to stringArray(
                itemMaxLength = maxNoteItemLength,
                maxItems = maxNoteItems
            ),
            "omittedEvidenceIds" to stringArray(
                maxItems = maxEvidenceIdItems,
                itemMaxLength = maxEvidenceIdLength
            )
        )
        if (allowActionProposal) {
            properties["actionProposal"] = actionProposalSchema()
        }

        val requiredFields = baseRequiredFields.toMutableList()
        if (attachmentType != null) {
            properties["attachmentResult"] = attachmentSchema(attachmentType)
            requiredFields += "attachmentResult"
        }

        return linkedMapOf(
            "type" to "object",
            "properties" to properties,
            "required" to requiredFields,
            "additionalProperties" to false
        )
    }

    // LLGuidance's JSON Schema subset does not provide uniqueItems.
    // The existing Dart ReasoningResponseCodec remains the final uniqueness validator.
    private fun stringArray(
        minItems: Int? = null,
        itemMaxLength: Int? = null,
        maxItems: Int? = null
    ): Map<String, Any?> {
        val itemSchema = linkedMapOf<String, Any?>(
            "type" to "string",
            "minLength" to 1
        )
        if (itemMaxLength != null) itemSchema["maxLength"] = itemMaxLength
        return linkedMapOf<String, Any?>(
            "type" to "array",
            "items" to itemSchema
        ).apply {
            if (minItems != null) put("minItems", minItems)
            if (maxItems != null) put("maxItems", maxItems)
        }
    }

    private fun actionProposalSchema(): Map<String, Any?> = mapOf(
        "type" to "object",
        "properties" to mapOf(
            "proposalId" to nonEmptyStringSchema(maxLength = maxProposalIdLength),
            "capabilityId" to nonEmptyStringSchema(maxLength = maxCapabilityIdLength),
            // ReasoningActionProposalGate accepts only these keys across the
            // four supported capabilities; fixing the key set also bounds the
            // number of arguments and their names at grammar time.
            "arguments" to mapOf(
                "type" to "object",
                "properties" to actionArgumentKeys.associateWith { key ->
                    nonEmptyStringSchema(maxLength = maxActionArgumentValueLength)
                },
                "additionalProperties" to false
            )
        ),
        "required" to listOf("proposalId", "capabilityId", "arguments"),
        "additionalProperties" to false
    )

    private fun attachmentSchema(type: String): Map<String, Any?> {
        val properties = when (type) {
            "image" -> mapOf(
                "type" to mapOf("type" to "string", "enum" to listOf("image")),
                "observations" to stringArray(
                    minItems = 1,
                    maxItems = maxImageObservationItems,
                    itemMaxLength = maxImageObservationItemLength
                )
            )
            "audio" -> mapOf(
                "type" to mapOf("type" to "string", "enum" to listOf("audio")),
                "transcriptDraft" to nonEmptyStringSchema(
                    maxLength = maxAudioTranscriptDraftLength
                )
            )
            else -> error("STRUCTURED_RESPONSE_SCHEMA_ATTACHMENT_TYPE_UNSUPPORTED")
        }
        val required = if (type == "image") {
            listOf("type", "observations")
        } else {
            listOf("type", "transcriptDraft")
        }
        return mapOf(
            "type" to "object",
            "properties" to properties,
            "required" to required,
            "additionalProperties" to false
        )
    }

    private fun nonEmptyStringSchema(maxLength: Int? = null): Map<String, Any?> =
        linkedMapOf<String, Any?>(
            "type" to "string",
            "minLength" to 1
        ).apply {
            if (maxLength != null) put("maxLength", maxLength)
        }
}
