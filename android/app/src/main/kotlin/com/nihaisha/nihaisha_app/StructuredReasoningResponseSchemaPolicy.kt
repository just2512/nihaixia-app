package com.nihaisha.nihaisha_app

import com.google.ai.edge.litertlm.ResponseFormat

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

    fun responseFormat(
        requestId: String,
        attachmentType: String? = null
    ): ResponseFormat = ResponseFormat.json(schemaFor(requestId, attachmentType))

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
            "segments" to stringArray(minItems = 1),
            "referencedEvidenceIds" to stringArray(uniqueItems = true),
            "unknowns" to stringArray(uniqueItems = true),
            "conflicts" to stringArray(uniqueItems = true),
            "omittedEvidenceIds" to stringArray(uniqueItems = true),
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

    private fun stringArray(
        minItems: Int? = null,
        uniqueItems: Boolean = false,
        itemMaxLength: Int? = null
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
            if (uniqueItems) put("uniqueItems", true)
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
                    uniqueItems = true,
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
