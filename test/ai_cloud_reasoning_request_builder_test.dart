import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/ai_cloud_text_request.dart';
import 'package:nihaisha_app/models/reasoning_request.dart';
import 'package:nihaisha_app/services/ai_cloud_reasoning_request_builder.dart';
import 'package:nihaisha_app/services/assistant_knowledge_context.dart';

const _consent = AiCloudReasoningConsent(
  providerId: 'provider-a',
  confirmedProviderId: 'provider-a',
  allowUserText: true,
  allowSessionState: true,
  allowKnowledge: true,
);

ReasoningRequest _request({
  String mode = 'learning',
  ReasoningAttachmentType? attachmentType,
  List<String> capabilities = const [],
  List<ReasoningEvidenceReference> ranked = const [],
  List<String> known = const [],
}) =>
    ReasoningRequest(
      requestId: 'request-123',
      sessionId: 42,
      userText: '解释本轮资料的核心观点',
      mode: mode,
      responseSchemaVersion: 1,
      rankedEvidence: ranked,
      knownEvidenceIds: known,
      allowedCapabilityIds: capabilities,
      attachmentType: attachmentType,
    );

AssistantKnowledgeContextResult _knowledge({
  bool includeEvidence = true,
  String text = '资料正文：阴阳互根互用。',
}) =>
    AssistantKnowledgeContextResult(
      text: text,
      sources: includeEvidence
          ? const [
              AssistantKnowledgeSourceReference(
                sourceId: 'local-source-1',
                sourceLabel: '本地资料',
                title: '资料标题',
                localBacklink: 'local://source/1',
              ),
            ]
          : const [],
      status: includeEvidence
          ? AssistantKnowledgeRetrievalStatus.retrieved
          : AssistantKnowledgeRetrievalStatus.noResults,
      knownEvidenceIds: includeEvidence ? const ['evidence-1'] : const [],
      rankedEvidence: includeEvidence
          ? const [
              AssistantKnowledgeEvidenceReference(
                evidenceId: 'evidence-1',
                sourceId: 'local-source-1',
              ),
            ]
          : const [],
    );

void main() {
  group('AiCloudReasoningRequestBuilder', () {
    test('preserves original user text and includes consented knowledge', () {
      final request = _request(
        ranked: const [
          ReasoningEvidenceReference(
            evidenceId: 'evidence-1',
            sourceId: 'local-source-1',
          ),
        ],
        known: const ['evidence-1'],
      );

      final cloud = AiCloudReasoningRequestBuilder.build(
        selectedProviderId: 'provider-a',
        consent: _consent,
        reasoningRequest: request,
        knowledge: _knowledge(),
        roleContext: '当前角色：学习助手。',
        sessionStateContext: '会话记忆：用户已确认正在学习。',
      );

      expect(cloud.messages.last.role, AiCloudTextRole.user);
      expect(cloud.messages.last.content, request.userText);
      expect(
        cloud.messages.any((m) => m.content.contains('阴阳互根互用')),
        isTrue,
      );
      expect(
        cloud.messages.any((m) => m.content.contains('会话记忆：用户已确认正在学习')),
        isTrue,
      );
      expect(
        cloud.messages.any((m) => m.content.contains('sourceId')),
        isFalse,
      );
      expect(
        cloud.messages.any((m) => m.content.contains('local://source/1')),
        isFalse,
      );
    });

    test('requires confirmation for the exact selected provider', () {
      expect(
        () => AiCloudReasoningRequestBuilder.build(
          selectedProviderId: 'provider-b',
          consent: _consent,
          reasoningRequest: _request(),
          knowledge: _knowledge(includeEvidence: false),
          roleContext: '当前角色：学习助手。',
          sessionStateContext: '',
        ),
        throwsA(
          isA<AiCloudReasoningRequestException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_PROVIDER_CONSENT_MISMATCH',
          ),
        ),
      );
    });

    test('refuses user text when that data scope is disabled', () {
      const consent = AiCloudReasoningConsent(
        providerId: 'provider-a',
        confirmedProviderId: 'provider-a',
        allowUserText: false,
        allowSessionState: true,
        allowKnowledge: true,
      );

      expect(
        () => AiCloudReasoningRequestBuilder.build(
          selectedProviderId: 'provider-a',
          consent: consent,
          reasoningRequest: _request(),
          knowledge: _knowledge(includeEvidence: false),
          roleContext: '当前角色：学习助手。',
          sessionStateContext: '',
        ),
        throwsA(
          isA<AiCloudReasoningRequestException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_USER_TEXT_SCOPE_NOT_AUTHORIZED',
          ),
        ),
      );
    });

    test('omits session state when the session data scope is disabled', () {
      const consent = AiCloudReasoningConsent(
        providerId: 'provider-a',
        confirmedProviderId: 'provider-a',
        allowUserText: true,
        allowSessionState: false,
        allowKnowledge: false,
      );
      final cloud = AiCloudReasoningRequestBuilder.build(
        selectedProviderId: 'provider-a',
        consent: consent,
        reasoningRequest: _request(),
        knowledge: _knowledge(text: '不得发送的资料正文'),
        roleContext: '当前角色：学习助手。',
        sessionStateContext: '不得发送的会话记忆',
      );

      expect(cloud.messages.any((m) => m.content.contains('不得发送的会话记忆')), isFalse);
      expect(cloud.messages.any((m) => m.content.contains('不得发送的资料正文')), isFalse);
      expect(cloud.messages.last.content, '解释本轮资料的核心观点');
    });

    test('refuses ranked evidence when knowledge scope is disabled', () {
      const consent = AiCloudReasoningConsent(
        providerId: 'provider-a',
        confirmedProviderId: 'provider-a',
        allowUserText: true,
        allowSessionState: false,
        allowKnowledge: false,
      );

      expect(
        () => AiCloudReasoningRequestBuilder.build(
          selectedProviderId: 'provider-a',
          consent: consent,
          reasoningRequest: _request(
            ranked: const [
              ReasoningEvidenceReference(
                evidenceId: 'evidence-1',
                sourceId: 'local-source-1',
              ),
            ],
            known: const ['evidence-1'],
          ),
          knowledge: _knowledge(),
          roleContext: '当前角色：学习助手。',
          sessionStateContext: '',
        ),
        throwsA(
          isA<AiCloudReasoningRequestException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_KNOWLEDGE_SCOPE_NOT_AUTHORIZED',
          ),
        ),
      );
    });

    test('refuses references whose App source mapping is missing', () {
      expect(
        () => AiCloudReasoningRequestBuilder.build(
          selectedProviderId: 'provider-a',
          consent: _consent,
          reasoningRequest: _request(
            ranked: const [
              ReasoningEvidenceReference(
                evidenceId: 'evidence-1',
                sourceId: 'missing-source',
              ),
            ],
            known: const ['evidence-1'],
          ),
          knowledge: _knowledge(),
          roleContext: '当前角色：学习助手。',
          sessionStateContext: '',
        ),
        throwsA(
          isA<AiCloudReasoningRequestException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_EVIDENCE_SOURCE_MAPPING_MISSING',
          ),
        ),
      );
    });

    test('rejects tool proposals and media attachments on the text adapter', () {
      for (final request in [
        _request(mode: 'tools', capabilities: const ['dosage']),
        _request(attachmentType: ReasoningAttachmentType.image),
        _request(attachmentType: ReasoningAttachmentType.audio),
      ]) {
        expect(
          () => AiCloudReasoningRequestBuilder.build(
            selectedProviderId: 'provider-a',
            consent: _consent,
            reasoningRequest: request,
            knowledge: _knowledge(includeEvidence: false),
            roleContext: '当前角色：学习助手。',
            sessionStateContext: '',
          ),
          throwsA(isA<AiCloudReasoningRequestException>()),
        );
      }
    });

    test('refuses model context without request-local ranked evidence', () {
      expect(
        () => AiCloudReasoningRequestBuilder.build(
          selectedProviderId: 'provider-a',
          consent: _consent,
          reasoningRequest: _request(),
          knowledge: _knowledge(),
          roleContext: '当前角色：学习助手。',
          sessionStateContext: '',
        ),
        throwsA(
          isA<AiCloudReasoningRequestException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_KNOWLEDGE_WITHOUT_RANKED_EVIDENCE',
          ),
        ),
      );
    });
  });
}
