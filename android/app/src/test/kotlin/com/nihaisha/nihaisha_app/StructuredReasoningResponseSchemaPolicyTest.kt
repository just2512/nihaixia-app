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
        for (field in listOf("referencedEvidenceIds", "omittedEvidenceIds")) {
            val array = properties[field] as Map<*, *>
            assertEquals(
                StructuredReasoningResponseSchemaPolicy.maxEvidenceIdItems,
                array["maxItems"]
            )
            assertEquals(
                StructuredReasoningResponseSchemaPolicy.maxEvidenceIdLength,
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
        assertEquals(
            StructuredReasoningResponseSchemaPolicy.maxProposalIdLength,
            (proposalProperties["proposalId"] as Map<*, *>)["maxLength"]
        )
        assertEquals(
            StructuredReasoningResponseSchemaPolicy.maxCapabilityIdLength,
            (proposalProperties["capabilityId"] as Map<*, *>)["maxLength"]
        )
        val arguments = proposalProperties["arguments"] as Map<*, *>
        assertEquals("object", arguments["type"])
        assertEquals(false, arguments["additionalProperties"])
        val argumentProperties = arguments["properties"] as Map<*, *>
        assertEquals(
            StructuredReasoningResponseSchemaPolicy.actionArgumentKeys.toSet(),
            argumentProperties.keys
        )
        for (key in StructuredReasoningResponseSchemaPolicy.actionArgumentKeys) {
            val valueSchema = argumentProperties[key] as Map<*, *>
            assertEquals("string", valueSchema["type"])
            assertEquals(
                StructuredReasoningResponseSchemaPolicy.maxActionArgumentValueLength,
                valueSchema["maxLength"]
            )
        }
    }

    @Test
    fun schemaWithoutAllowlistedCapabilityCannotEmitActionProposal() {
        val schema = StructuredReasoningResponseSchemaPolicy.schemaFor(
            "request-123",
            allowActionProposal = false
        )
        val properties = schema["properties"] as Map<*, *>
        assertNull(properties["actionProposal"])
        assertEquals(
            listOf("ANSWER", "CLARIFICATION", "REFUSAL", "INSUFFICIENT_EVIDENCE"),
            (properties["responseKind"] as Map<*, *>)["enum"]
        )
        assertEquals(false, schema["additionalProperties"])
        assertEquals(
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
            ),
            schema["required"]
        )
        val image = StructuredReasoningResponseSchemaPolicy.schemaFor(
            "request-image",
            "image",
            allowActionProposal = false
        )
        assertNull((image["properties"] as Map<*, *>)["actionProposal"])
        // The default keeps the full proposal contract (cloud/legacy callers).
        assertNotNull(
            (StructuredReasoningResponseSchemaPolicy.schemaFor("request-123")["properties"]
                as Map<*, *>)["actionProposal"]
        )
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
            StructuredReasoningResponseSchemaPolicy.maxImageObservationItems,
            imageObservations["maxItems"]
        )
        assertEquals(
            StructuredReasoningResponseSchemaPolicy.maxImageObservationItemLength,
            ((imageObservations["items"] as Map<*, *>)["maxLength"])
        )
        val audioTranscript = (audioResult["properties"] as Map<*, *>)["transcriptDraft"] as Map<*, *>
        assertEquals(
            StructuredReasoningResponseSchemaPolicy.maxAudioTranscriptDraftLength,
            audioTranscript["maxLength"]
        )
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

    @Test
    fun structuredGenerationCapIsTheSchemaProvenEnvelopeNotTheWindowHeadroom() {
        // The pre-send gate accepts inputTokenCount <= 4096 - 1024 = 3072.
        // The decode cap is fixed at the schema-proven envelope (1024 text,
        // 1536 attachment); it must never grow to the remaining KV window.
        assertEquals(
            1024,
            LocalAiMessageInputPolicy.maxStructuredReplyOutputTokens(
                inputTokenCount = 2400,
                additionalReservedTokens = 0
            )
        )
        assertEquals(
            1024,
            LocalAiMessageInputPolicy.maxStructuredReplyOutputTokens(
                inputTokenCount = 3072,
                additionalReservedTokens = 0
            )
        )
        assertEquals(
            1536,
            LocalAiMessageInputPolicy.maxStructuredReplyOutputTokens(
                inputTokenCount = 2560,
                additionalReservedTokens = LocalAiMessageInputPolicy.attachmentReservedTokens
            )
        )
        for (inputTokens in listOf(1024, 2400, 2910, 3072)) {
            val cap = LocalAiMessageInputPolicy.maxStructuredReplyOutputTokens(
                inputTokenCount = inputTokens,
                additionalReservedTokens = 0
            )
            assertEquals(LocalAiMessageInputPolicy.outputReserveTokens, cap)
            assertTrue(
                inputTokens + cap <= LocalAiMessageInputPolicy.enforcedContextTokens
            )
            assertTrue(cap >= LocalAiMessageInputPolicy.outputReserveTokens)
        }
        try {
            LocalAiMessageInputPolicy.maxStructuredReplyOutputTokens(
                inputTokenCount = 3073,
                additionalReservedTokens = 0
            )
            throw AssertionError("A window below the envelope must be rejected.")
        } catch (expected: IllegalStateException) {
            assertTrue(expected.message!!.contains("STRUCTURED_RESPONSE_DECODE_WINDOW_BELOW_ENVELOPE"))
        }
    }

    @Test
    fun serializedAnswerPathsFitTheirMeasuredGemmaTokenBudget() {
        val tokenizer = LocalAiTestTokenizers.gemma
        val requestId = "0123456789abcdef0123456789abcdef"

        val primaryAnswer = responseJson(
            requestId = requestId,
            segments = List(StructuredReasoningResponseSchemaPolicy.maxSegmentItems) {
                zh(StructuredReasoningResponseSchemaPolicy.maxSegmentItemLength)
            },
            referencedEvidenceIds = listOf(evidenceId(requestId, "candidate:1", 45)),
            unknowns = emptyList(),
            conflicts = emptyList(),
            omittedEvidenceIds = emptyList()
        )
        val primaryTokens = tokenizer.countTokens(primaryAnswer)
        assertEquals(469, primaryTokens)
        assertTrue(
            "primary deep answer must fit the 1024-token reserve: $primaryTokens",
            primaryTokens <= LocalAiMessageInputPolicy.outputReserveTokens
        )

        val answerWithNotes = responseJson(
            requestId = requestId,
            segments = List(StructuredReasoningResponseSchemaPolicy.maxSegmentItems) {
                zh(StructuredReasoningResponseSchemaPolicy.maxSegmentItemLength)
            },
            referencedEvidenceIds = listOf(evidenceId(requestId, "candidate:1", 45)),
            unknowns = List(StructuredReasoningResponseSchemaPolicy.maxNoteItems) {
                zh(StructuredReasoningResponseSchemaPolicy.maxNoteItemLength)
            },
            conflicts = List(StructuredReasoningResponseSchemaPolicy.maxNoteItems) {
                zh(StructuredReasoningResponseSchemaPolicy.maxNoteItemLength)
            },
            omittedEvidenceIds = emptyList()
        )
        val answerWithNotesTokens = tokenizer.countTokens(answerWithNotes)
        assertEquals(619, answerWithNotesTokens)
        assertTrue(
            "answer with all notes must fit the 1024-token reserve: $answerWithNotesTokens",
            answerWithNotesTokens <= LocalAiMessageInputPolicy.outputReserveTokens
        )

        val imageAnswer = responseJson(
            requestId = requestId,
            segments = List(StructuredReasoningResponseSchemaPolicy.maxSegmentItems) {
                zh(StructuredReasoningResponseSchemaPolicy.maxSegmentItemLength)
            },
            referencedEvidenceIds = listOf(evidenceId(requestId, "candidate:1", 45)),
            unknowns = emptyList(),
            conflicts = emptyList(),
            omittedEvidenceIds = emptyList(),
            attachmentResult = "\"attachmentResult\":{\"type\":\"image\",\"observations\":[" +
                List(StructuredReasoningResponseSchemaPolicy.maxImageObservationItems) {
                    "\"${zh(StructuredReasoningResponseSchemaPolicy.maxImageObservationItemLength)}\""
                }.joinToString(",") + "]}"
        )
        val imageTokens = tokenizer.countTokens(imageAnswer)
        assertEquals(947, imageTokens)
        assertTrue(
            "image primary response must fit the 1024-token reserve: $imageTokens",
            imageTokens <= LocalAiMessageInputPolicy.outputReserveTokens
        )

        val audioAnswer = responseJson(
            requestId = requestId,
            segments = List(StructuredReasoningResponseSchemaPolicy.maxSegmentItems) {
                zh(StructuredReasoningResponseSchemaPolicy.maxSegmentItemLength)
            },
            referencedEvidenceIds = listOf(evidenceId(requestId, "candidate:1", 45)),
            unknowns = emptyList(),
            conflicts = emptyList(),
            omittedEvidenceIds = emptyList(),
            attachmentResult = "\"attachmentResult\":{\"type\":\"audio\",\"transcriptDraft\":\"" +
                zh(StructuredReasoningResponseSchemaPolicy.maxAudioTranscriptDraftLength) + "\"}"
        )
        val audioTokens = tokenizer.countTokens(audioAnswer)
        assertEquals(861, audioTokens)
        assertTrue(
            "audio primary response must fit the 1024-token reserve: $audioTokens",
            audioTokens <= LocalAiMessageInputPolicy.outputReserveTokens
        )
    }

    @Test
    fun longEvidenceAndToolArgumentBoundariesAreSerializedAndMeasured() {
        val tokenizer = LocalAiTestTokenizers.gemma
        val requestId = "0123456789abcdef0123456789abcdef"
        val ids = List(StructuredReasoningResponseSchemaPolicy.maxEvidenceIdItems) { index ->
            evidenceId(requestId, "candidate:$index", StructuredReasoningResponseSchemaPolicy.maxEvidenceIdLength)
        }
        val evidenceResponse = responseJson(
            requestId = requestId,
            segments = listOf("a"),
            referencedEvidenceIds = ids,
            unknowns = emptyList(),
            conflicts = emptyList(),
            omittedEvidenceIds = ids
        )
        val evidenceTokens = tokenizer.countTokens(evidenceResponse)
        assertTrue(
            "max-length evidence id arrays alone must fit the 1024-token reserve: $evidenceTokens",
            evidenceTokens <= LocalAiMessageInputPolicy.outputReserveTokens
        )

        val proposalResponse = responseJson(
            requestId = requestId,
            segments = listOf("a"),
            referencedEvidenceIds = emptyList(),
            unknowns = emptyList(),
            conflicts = emptyList(),
            omittedEvidenceIds = emptyList(),
            actionProposal = maxActionProposal()
        )
        val proposalTokens = tokenizer.countTokens(proposalResponse)
        assertTrue(proposalTokens <= LocalAiMessageInputPolicy.outputReserveTokens)

        val fullMax = responseJson(
            requestId = requestId,
            segments = List(StructuredReasoningResponseSchemaPolicy.maxSegmentItems) {
                zh(StructuredReasoningResponseSchemaPolicy.maxSegmentItemLength)
            },
            referencedEvidenceIds = ids,
            unknowns = List(StructuredReasoningResponseSchemaPolicy.maxNoteItems) {
                zh(StructuredReasoningResponseSchemaPolicy.maxNoteItemLength)
            },
            conflicts = List(StructuredReasoningResponseSchemaPolicy.maxNoteItems) {
                zh(StructuredReasoningResponseSchemaPolicy.maxNoteItemLength)
            },
            omittedEvidenceIds = ids,
            actionProposal = maxActionProposal()
        )
        val fullMaxTokens = tokenizer.countTokens(fullMax)
        // Every variable text field at its schema maximum (segments + notes +
        // both evidence arrays + actionProposal) is measured with the real
        // Gemma tokenizer at 980 tokens, inside the 1024-token output reserve.
        assertEquals(980, fullMaxTokens)
        assertTrue(
            "full all-field maximum must fit the 1024-token output reserve: $fullMaxTokens",
            fullMaxTokens <= LocalAiMessageInputPolicy.outputReserveTokens
        )
    }

    @Test
    fun attachmentFullEnvelopesFitTheAttachmentInputFloor() {
        val tokenizer = LocalAiTestTokenizers.gemma
        val requestId = "0123456789abcdef0123456789abcdef"
        val ids = List(StructuredReasoningResponseSchemaPolicy.maxEvidenceIdItems) { index ->
            evidenceId(requestId, "candidate:$index", StructuredReasoningResponseSchemaPolicy.maxEvidenceIdLength)
        }
        val imageFull = responseJson(
            requestId = requestId,
            segments = List(StructuredReasoningResponseSchemaPolicy.maxSegmentItems) {
                zh(StructuredReasoningResponseSchemaPolicy.maxSegmentItemLength)
            },
            referencedEvidenceIds = ids,
            unknowns = List(StructuredReasoningResponseSchemaPolicy.maxNoteItems) {
                zh(StructuredReasoningResponseSchemaPolicy.maxNoteItemLength)
            },
            conflicts = List(StructuredReasoningResponseSchemaPolicy.maxNoteItems) {
                zh(StructuredReasoningResponseSchemaPolicy.maxNoteItemLength)
            },
            omittedEvidenceIds = ids,
            actionProposal = maxActionProposal(),
            attachmentResult = "\"attachmentResult\":{\"type\":\"image\",\"observations\":[" +
                List(StructuredReasoningResponseSchemaPolicy.maxImageObservationItems) {
                    "\"${zh(StructuredReasoningResponseSchemaPolicy.maxImageObservationItemLength)}\""
                }.joinToString(",") + "]}"
        )
        val imageFullTokens = tokenizer.countTokens(imageFull)
        // Attachment path: inputTokens <= 4096 - 1024 - 512 = 2560, so the
        // decode cap floor is 1536.
        val attachmentCapFloor =
            LocalAiMessageInputPolicy.maxStructuredReplyOutputTokens(
                inputTokenCount = 2560,
                additionalReservedTokens = LocalAiMessageInputPolicy.attachmentReservedTokens
            )
        assertEquals(1536, attachmentCapFloor)
        assertEquals(1459, imageFullTokens)
        assertTrue(
            "image full all-field maximum must fit the 1536-token attachment floor: $imageFullTokens",
            imageFullTokens <= attachmentCapFloor
        )

        val audioFull = responseJson(
            requestId = requestId,
            segments = List(StructuredReasoningResponseSchemaPolicy.maxSegmentItems) {
                zh(StructuredReasoningResponseSchemaPolicy.maxSegmentItemLength)
            },
            referencedEvidenceIds = ids,
            unknowns = List(StructuredReasoningResponseSchemaPolicy.maxNoteItems) {
                zh(StructuredReasoningResponseSchemaPolicy.maxNoteItemLength)
            },
            conflicts = List(StructuredReasoningResponseSchemaPolicy.maxNoteItems) {
                zh(StructuredReasoningResponseSchemaPolicy.maxNoteItemLength)
            },
            omittedEvidenceIds = ids,
            actionProposal = maxActionProposal(),
            attachmentResult = "\"attachmentResult\":{\"type\":\"audio\",\"transcriptDraft\":\"" +
                zh(StructuredReasoningResponseSchemaPolicy.maxAudioTranscriptDraftLength) + "\"}"
        )
        val audioFullTokens = tokenizer.countTokens(audioFull)
        assertEquals(1373, audioFullTokens)
        assertTrue(
            "audio full all-field maximum must fit the 1536-token attachment floor: $audioFullTokens",
            audioFullTokens <= attachmentCapFloor
        )
    }

    private fun maxActionProposal(): String =
        "\"actionProposal\":{\"proposalId\":\"" +
            "p".repeat(StructuredReasoningResponseSchemaPolicy.maxProposalIdLength) +
            "\",\"capabilityId\":\"" +
            "c".repeat(StructuredReasoningResponseSchemaPolicy.maxCapabilityIdLength) +
            "\",\"arguments\":{" +
            StructuredReasoningResponseSchemaPolicy.actionArgumentKeys.joinToString(",") { key ->
                "\"$key\":\"" +
                    "v".repeat(StructuredReasoningResponseSchemaPolicy.maxActionArgumentValueLength) +
                    "\""
            } + "}}"

    private fun responseJson(
        requestId: String,
        segments: List<String>,
        referencedEvidenceIds: List<String>,
        unknowns: List<String>,
        conflicts: List<String>,
        omittedEvidenceIds: List<String>,
        actionProposal: String? = null,
        attachmentResult: String? = null
    ): String {
        val parts = mutableListOf(
            "\"schemaVersion\":1",
            "\"requestId\":\"$requestId\"",
            "\"responseKind\":\"ANSWER\"",
            "\"status\":\"COMPLETED\"",
            "\"segments\":[" + segments.joinToString(",") { "\"$it\"" } + "]",
            "\"referencedEvidenceIds\":[" +
                referencedEvidenceIds.joinToString(",") { "\"$it\"" } + "]",
            "\"unknowns\":[" + unknowns.joinToString(",") { "\"$it\"" } + "]",
            "\"conflicts\":[" + conflicts.joinToString(",") { "\"$it\"" } + "]",
            "\"omittedEvidenceIds\":[" +
                omittedEvidenceIds.joinToString(",") { "\"$it\"" } + "]"
        )
        if (actionProposal != null) parts += actionProposal
        if (attachmentResult != null) parts += attachmentResult
        return "{" + parts.joinToString(",") + "}"
    }

    private fun evidenceId(requestId: String, suffix: String, length: Int): String =
        ("$requestId:$suffix:" + "x".repeat(length)).take(length)

    private fun zh(characters: Int): String =
        zhUnit.repeat((characters / zhUnit.length) + 1).take(characters)

    private companion object {
        const val zhUnit = "桂枝汤由桂枝、芍药、生姜、大枣、甘草组成，功能解肌发表、调和营卫，" +
            "主治外感风寒表虚证，症见发热头痛、汗出恶风、鼻鸣干呕、脉浮缓。" +
            "方中桂枝解肌发表、散风寒，芍药敛阴和营，二者等量相配，调和营卫；" +
            "生姜助桂枝散寒，大枣助芍药和营，甘草调和诸药。" +
            "临床应用需结合汗出、恶风、脉缓等辨证要点，并注意与麻黄汤鉴别：" +
            "麻黄汤治无汗表实证，桂枝汤治有汗表虚证。"
    }
}
