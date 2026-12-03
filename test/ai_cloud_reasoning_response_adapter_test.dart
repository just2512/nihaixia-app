import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/reasoning_request.dart';
import 'package:nihaisha_app/models/reasoning_response.dart';
import 'package:nihaisha_app/services/ai_cloud_reasoning_response_adapter.dart';

ReasoningRequest _request({
  String requestId = 'cloud-request-1',
  String mode = 'learning',
  ReasoningAttachmentType? attachmentType,
  bool attachmentPromptGenerated = false,
  List<String> capabilities = const [],
  List<String> rankedIds = const ['evidence-1'],
  List<String> knownIds = const ['evidence-1', 'evidence-2'],
}) =>
    ReasoningRequest(
      requestId: requestId,
      sessionId: 42,
      userText: '解释本轮已提供资料的核心观点',
      mode: mode,
      responseSchemaVersion: 1,
      rankedEvidence: [
        for (final id in rankedIds)
          ReasoningEvidenceReference(
            evidenceId: id,
            sourceId: 'local-source-$id',
          ),
      ],
      knownEvidenceIds: knownIds,
      allowedCapabilityIds: capabilities,
      attachmentType: attachmentType,
      attachmentPromptGenerated: attachmentPromptGenerated,
    );

String _answer({
  String requestId = 'cloud-request-1',
  List<String> referenced = const ['evidence-1'],
  List<String> omitted = const ['evidence-2'],
}) =>
    jsonEncode({
      'schemaVersion': 1,
      'requestId': requestId,
      'responseKind': 'ANSWER',
      'status': 'COMPLETED',
      'segments': ['本轮资料说明了阴阳互根关系。'],
      'referencedEvidenceIds': referenced,
      'unknowns': [],
      'conflicts': [],
      'omittedEvidenceIds': omitted,
    });

void main() {
  const adapter = AiCloudReasoningResponseAdapter();

  group('AiCloudReasoningResponseAdapter', () {
    test('decodes a valid response against the exact request and evidence', () {
      final result = adapter.decode(
        completionContent: _answer(),
        request: _request(),
      );

      expect(result.status, ReasoningResponseStatus.completed);
      expect(result.isUsable, isTrue);
      expect(result.response?.requestId, 'cloud-request-1');
      expect(result.response?.referencedEvidenceIds, ['evidence-1']);
      expect(result.response?.omittedEvidenceIds, ['evidence-2']);
      expect(result.diagnostics, ['REASONING_RESPONSE_V1_VALIDATED']);
    });

    test('retains EMPTY when the Provider returns no content', () {
      final result = adapter.decode(
        completionContent: ' \n\t',
        request: _request(),
      );

      expect(result.status, ReasoningResponseStatus.empty);
      expect(result.response, isNull);
      expect(result.isUsable, isFalse);
    });

    test('maps malformed JSON to PARSE_FAILED without fabricating a response', () {
      final result = adapter.decode(
        completionContent: '{"schemaVersion":',
        request: _request(),
      );

      expect(result.status, ReasoningResponseStatus.parseFailed);
      expect(result.response, isNull);
      expect(result.diagnostics, ['REASONING_RESPONSE_INVALID_JSON']);
    });

    test('keeps a response for another request UNKNOWN', () {
      final result = adapter.decode(
        completionContent: _answer(requestId: 'different-request'),
        request: _request(),
      );

      expect(result.status, ReasoningResponseStatus.unknown);
      expect(result.response, isNull);
      expect(result.diagnostics, ['REASONING_RESPONSE_REQUEST_ID_MISMATCH']);
    });

    test('rejects evidence not ranked into this request', () {
      final result = adapter.decode(
        completionContent: _answer(referenced: ['evidence-not-ranked']),
        request: _request(),
      );

      expect(result.status, ReasoningResponseStatus.unknown);
      expect(result.response, isNull);
      expect(
        result.diagnostics.single,
        'REASONING_RESPONSE_UNRANKED_EVIDENCE_REFERENCE:evidence-not-ranked',
      );
    });

    test('rejects omitted evidence not present in the known candidate set', () {
      final result = adapter.decode(
        completionContent: _answer(omitted: ['evidence-not-known']),
        request: _request(),
      );

      expect(result.status, ReasoningResponseStatus.unknown);
      expect(result.response, isNull);
      expect(
        result.diagnostics.single,
        'REASONING_RESPONSE_UNKNOWN_OMITTED_EVIDENCE:evidence-not-known',
      );
    });

    test('does not authorize a model action proposal on the cloud text path', () {
      final actionProposal = jsonEncode({
        'schemaVersion': 1,
        'requestId': 'cloud-request-1',
        'responseKind': 'ACTION_PROPOSAL',
        'status': 'COMPLETED',
        'segments': ['建议执行此动作'],
        'referencedEvidenceIds': ['evidence-1'],
        'unknowns': [],
        'conflicts': [],
        'omittedEvidenceIds': [],
        'actionProposal': {
          'proposalId': 'proposal-1',
          'capabilityId': 'calendar.write',
          'arguments': {'title': 'task'},
        },
      });
      final result = adapter.decode(
        completionContent: actionProposal,
        request: _request(),
      );

      expect(result.status, ReasoningResponseStatus.unknown);
      expect(result.response, isNull);
      expect(
        result.diagnostics,
        ['REASONING_RESPONSE_CAPABILITY_NOT_REGISTERED'],
      );
    });

    test('rejects tool-capable requests before parsing the completion', () {
      final result = adapter.decode(
        completionContent: _answer(),
        request: _request(
          mode: 'tools',
          capabilities: const ['calendar.write'],
        ),
      );

      expect(result.status, ReasoningResponseStatus.unknown);
      expect(result.response, isNull);
      expect(
        result.diagnostics,
        ['AI_CLOUD_REASONING_TOOL_SCOPE_UNSUPPORTED'],
      );
    });

    test('rejects image and audio request contracts on the text-only path', () {
      for (final type in ReasoningAttachmentType.values) {
        final result = adapter.decode(
          completionContent: _answer(),
          request: _request(attachmentType: type),
        );

        expect(result.status, ReasoningResponseStatus.unknown);
        expect(result.response, isNull);
        expect(
          result.diagnostics,
          ['AI_CLOUD_REASONING_ATTACHMENT_SCOPE_UNSUPPORTED'],
        );
      }
    });

    test('rejects a response attachment payload when no attachment was requested', () {
      final payload = jsonDecode(_answer()) as Map<String, Object?>;
      payload['attachmentResult'] = {
        'type': 'image',
        'observations': ['visible object'],
      };
      final result = adapter.decode(
        completionContent: jsonEncode(payload),
        request: _request(),
      );

      expect(result.status, ReasoningResponseStatus.parseFailed);
      expect(result.response, isNull);
      expect(
        result.diagnostics,
        ['REASONING_RESPONSE_UNEXPECTED_ATTACHMENT_RESULT'],
      );
    });
  });
}
