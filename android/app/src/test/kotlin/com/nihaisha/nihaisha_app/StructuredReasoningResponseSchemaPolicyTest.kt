package com.nihaisha.nihaisha_app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class StructuredReasoningResponseSchemaPolicyTest {
    @Test
    fun textSchemaConstrainsTheExistingV1EnvelopeAndBindsRequestId() {
        val schema = StructuredReasoningResponseSchemaPolicy.schemaFor("request-123")
        assertEquals("object", schema["type"])
        assertEquals(false, schema["additionalProperties"])

        val properties = schema["properties"] as Map<*, *>
        assertEquals(listOf(1), (properties["schemaVersion"] as Map<*, *>)["enum"])
        assertEquals(listOf("request-123"), (properties["requestId"] as Map<*, *>)["enum"])
        assertEquals(
            listOf("ANSWER", "CLARIFICATION", "ACTION_PROPOSAL", "REFUSAL", "INSUFFICIENT_EVIDENCE"),
            (properties["responseKind"] as Map<*, *>)["enum"]
        )
        assertEquals(
            listOf("COMPLETED", "INSUFFICIENT_EVIDENCE"),
            (properties["status"] as Map<*, *>)["enum"]
        )
        assertEquals("array", (properties["segments"] as Map<*, *>)["type"])
        assertEquals(1, (properties["segments"] as Map<*, *>)["minItems"])
        assertEquals(
            StructuredReasoningResponseSchemaPolicy.maxSegmentItems,
            (properties["segments"] as Map<*, *>)["maxItems"]
        )
        assertEquals(
            StructuredReasoningResponseSchemaPolicy.maxSegmentItemLength,
            ((properties["segments"] as Map<*, *>)["items"] as Map<*, *>)["maxLength"]
        )
        for (field in listOf("unknowns", "conflicts")) {
            val array = properties[field] as Map<*, *>
            assertEquals(
                StructuredReasoningResponseSchemaPolicy.maxNoteItems,
                array["maxItems"]
            )
            assertEquals(
                StructuredReasoningResponseSchemaPolicy.maxNoteItemLength,
                (array["items"] as Map<*, *>)["maxLength"]
            )
        }
        // Uniqueness is checked by the unchanged Dart codec; do not emit
        // uniqueItems because it is outside LLGuidance's supported schema subset.
        for (field in listOf(
            "referencedEvidenceIds",
            "unknowns",
            "conflicts",
            "omittedEvidenceIds"
        )) {
            assertNull((properties[field] as Map<*, *>)["uniqueItems"])
        }
        assertEquals(
            StructuredReasoningResponseSchemaPolicy.schemaFor("request-123")["required"],
            schema["required"]
        )
        assertNull(properties["attachmentResult"])
        assertTrue((schema["required"] as List<*>).containsAll(
            listOf(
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
        ))
    }

    @Test
    fun textSchemaKeepsActionProposalShapeStrictWithoutAuthorizingIt() {
        val schema = StructuredReasoningResponseSchemaPolicy.schemaFor("request-123")
        val properties = schema["properties"] as Map<*, *>
        val proposal = properties["actionProposal"] as Map<*, *>
        assertEquals(false, proposal["additionalProperties"])
        assertEquals(
            listOf("proposalId", "capabilityId", "arguments"),
            proposal["required"]
        )
        val proposalProperties = proposal["properties"] as Map<*, *>
        val arguments = proposalProperties["arguments"] as Map<*, *>
        assertEquals("object", arguments["type"])
        assertEquals("string", (arguments["additionalProperties"] as Map<*, *>)["type"])
    }

    @Test
    fun imageAndAudioSchemasRequireTheirExactAttachmentShapes() {
        val image = StructuredReasoningResponseSchemaPolicy.schemaFor("request-image", "image")
        val audio = StructuredReasoningResponseSchemaPolicy.schemaFor("request-audio", "audio")
        val imageProperties = image["properties"] as Map<*, *>
        val audioProperties = audio["properties"] as Map<*, *>
        val imageResult = imageProperties["attachmentResult"] as Map<*, *>
        val audioResult = audioProperties["attachmentResult"] as Map<*, *>

        assertTrue((image["required"] as List<*>).contains("attachmentResult"))
        assertTrue((audio["required"] as List<*>).contains("attachmentResult"))
        assertEquals(false, imageResult["additionalProperties"])
        assertEquals(false, audioResult["additionalProperties"])
        assertEquals(
            listOf("image"),
            ((imageResult["properties"] as Map<*, *>)["type"] as Map<*, *>)["enum"]
        )
        assertEquals(
            listOf("audio"),
            ((audioResult["properties"] as Map<*, *>)["type"] as Map<*, *>)["enum"]
        )
        assertEquals(
            listOf("type", "observations"),
            imageResult["required"]
        )
        assertEquals(
            listOf("type", "transcriptDraft"),
            audioResult["required"]
        )
        val imageObservations = (imageResult["properties"] as Map<*, *>)["observations"] as Map<*, *>
        assertNull(imageObservations["uniqueItems"])
        assertEquals(
            500,
            ((imageObservations["items"] as Map<*, *>)["maxLength"])
        )
        val audioTranscript = (audioResult["properties"] as Map<*, *>)["transcriptDraft"] as Map<*, *>
        assertEquals(8000, audioTranscript["maxLength"])
    }

    @Test
    fun validatesSchemaInputsBeforeMainActivityCreatesNativeResponseFormat() {
        assertTrue(StructuredReasoningResponseSchemaPolicy.schemaFor("request-123").isNotEmpty())
        assertTrue(StructuredReasoningResponseSchemaPolicy.schemaFor("request-123", "image").isNotEmpty())
        assertTrue(StructuredReasoningResponseSchemaPolicy.schemaFor("request-123", "audio").isNotEmpty())
        try {
            StructuredReasoningResponseSchemaPolicy.schemaFor("")
            throw AssertionError("An empty request ID must be rejected.")
        } catch (expected: IllegalArgumentException) {
            assertTrue(expected.message!!.contains("REQUEST_ID_EMPTY"))
        }
        try {
            StructuredReasoningResponseSchemaPolicy.schemaFor("request-123", "video")
            throw AssertionError("An unsupported attachment type must be rejected.")
        } catch (expected: IllegalArgumentException) {
            assertTrue(expected.message!!.contains("ATTACHMENT_TYPE_UNSUPPORTED"))
        }
    }
}
