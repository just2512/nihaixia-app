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
     * Completion budget for free-text answer fields. The 4096-token window is
     * shared by prefill and decode: outputReserveTokens=512 is only a pre-send
     * gate, not a generation limit, so an unbounded schema lets a verbose
     * answer run until the KV window cuts the JSON mid-string (Find N2 桂枝汤:
     * prefill 3255 + decode 841 = 4096, rejected as truncated JSON). Bounding
     * segments/unknowns/conflicts keeps the complete envelope inside the
     * budget already verified by LocalAiMessageInputPolicy.prepare.
     */
    internal const val maxSegmentItems = 2
    internal const val maxSegmentItemLength = 300
    internal const val maxNoteItems = 2
    internal const val maxNoteItemLength = 60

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

    internal fun schemaFor(
        requestId: String,
        attachmentType: String? = null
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
                "enum" to responseKinds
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
            "referencedEvidenceIds" to stringArray(),
            "unknowns" to stringArray(
                itemMaxLength = maxNoteItemLength,
                maxItems = maxNoteItems
            ),
            "conflicts" to stringArray(
                itemMaxLength = maxNoteItemLength,
                maxItems = maxNoteItems
            ),
            "omittedEvidenceIds" to stringArray(),
            "actionProposal" to actionProposalSchema()
        )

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
            "proposalId" to nonEmptyStringSchema(),
            "capabilityId" to nonEmptyStringSchema(),
            "arguments" to mapOf(
                "type" to "object",
                "additionalProperties" to nonEmptyStringSchema()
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
                    itemMaxLength = 500
                )
            )
            "audio" -> mapOf(
                "type" to mapOf("type" to "string", "enum" to listOf("audio")),
                "transcriptDraft" to nonEmptyStringSchema(maxLength = 8000)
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
