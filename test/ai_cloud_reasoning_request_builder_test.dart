import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/ai_cloud_text_request.dart';
import 'package:nihaisha_app/models/reasoning_request.dart';
import 'package:nihaisha_app/models/session_state_snapshot.dart';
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

SessionStateSnapshot _sessionState() => SessionStateSnapshot(
      sessionId: 42,
      revision: 'private-revision-1',
      status: SessionStateStatus.restored,
      facts: [
        SessionStateFact(
          factId: 'private-fact-id',
          key: 'learningTopic',
          value: '用户已确认正在学习',
          provenance: SessionFactProvenance.userConfirmed,
          sourceIds: const ['private-source-id'],
        ),
        SessionStateFact(
          factId: 'private-source-fact',
          key: 'sourceReference',
          value: '不得发送的来源引用',
          provenance: SessionFactProvenance.sourceReference,
          sourceIds: const ['private-reference-id'],
        ),
      ],
      evidenceReferences: const [
        SessionEvidenceReference(
          sourceId: 'private-evidence-source-id',
          sourceVersion: 'private-version',
          evidenceId: 'private-evidence-id',
          chunkId: 'private-chunk-id',
        ),
      ],
      activeTaskId: 'private-task-id',
      diagnostics: const ['PRIVATE_DIAGNOSTIC'],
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
    test('preserves user text and redacts session and source identifiers', () {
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
        sessionState: _sessionState(),
      );

      expect(cloud.authorization?.providerId, 'provider-a');
      expect(cloud.authorization?.allowUserText, isTrue);
      expect(cloud.authorization?.allowSessionState, isTrue);
      expect(cloud.authorization?.allowKnowledge, isTrue);
      final prompt = cloud.messages.map((m) => m.content).join('\n');
      expect(cloud.messages.last.role, AiCloudTextRole.user);
      expect(cloud.messages.last.content, request.userText);
      expect(prompt, contains('阴阳互根互用'));
      expect(prompt, contains('用户已确认正在学习'));
      expect(prompt, isNot(contains('private-source-id')));
      expect(prompt, isNot(contains('private-reference-id')));
      expect(prompt, isNot(contains('private-evidence-source-id')));
      expect(prompt, isNot(contains('private-version')));
      expect(prompt, isNot(contains('private-evidence-id')));
      expect(prompt, isNot(contains('private-chunk-id')));
      expect(prompt, isNot(contains('private-fact-id')));
      expect(prompt, isNot(contains('private-task-id')));
      expect(prompt, isNot(contains('private-revision-1')));
      expect(prompt, isNot(contains('PRIVATE_DIAGNOSTIC')));
      expect(prompt, isNot(contains('local://source/1')));
    });

    test('separates the knowledge heading from body with a real newline', () {
      final cloud = AiCloudReasoningRequestBuilder.build(
        selectedProviderId: 'provider-a',
        consent: _consent,
        reasoningRequest: _request(),
        knowledge: _knowledge(),
        roleContext: '当前角色：学习助手。',
        sessionState: null,
      );

      expect(
        cloud.messages.map((message) => message.content),
        contains('【本轮允许使用的本地资料正文】\n资料正文：阴阳互根互用。'),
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
          sessionState: null,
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
          sessionState: null,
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
        sessionState: _sessionState(),
      );

      final prompt = cloud.messages.map((m) => m.content).join('\n');
      expect(prompt, isNot(contains('用户已确认正在学习')));
      expect(prompt, isNot(contains('不得发送的来源引用')));
      expect(prompt, isNot(contains('不得发送的资料正文')));
      expect(cloud.authorization?.allowSessionState, isFalse);
      expect(cloud.authorization?.allowKnowledge, isFalse);
      expect(prompt, isNot(contains('private-source-id')));
      expect(prompt, contains('解释本轮资料的核心观点'));
    });

    test(
      'refuses knowledge content duplicated into role context without scope',
      () {
        const consent = AiCloudReasoningConsent(
          providerId: 'provider-a',
          confirmedProviderId: 'provider-a',
          allowUserText: true,
          allowSessionState: false,
          allowKnowledge: false,
        );
        final knowledge = _knowledge(
          includeEvidence: false,
          text: '仅供本地使用的检索摘录：这段内容不得发送到云端。',
        );
        final roleContext =
            '当前角色：学习助手。\n${knowledge.modelContextText}';

        expect(knowledge.modelContextText, isNotEmpty);
        expect(
          () => AiCloudReasoningRequestBuilder.build(
            selectedProviderId: 'provider-a',
            consent: consent,
            reasoningRequest: _request(),
            knowledge: knowledge,
            roleContext: roleContext,
            sessionState: null,
          ),
          throwsA(
            isA<AiCloudReasoningRequestException>().having(
              (error) => error.code,
              'code',
              'AI_CLOUD_KNOWLEDGE_SCOPE_NOT_AUTHORIZED',
            ),
          ),
        );
      },
    );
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
          sessionState: null,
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

    test(
      'rejects references not produced by the supplied knowledge result',
      () {
        final forgedRequest = _request(
          ranked: const [
            ReasoningEvidenceReference(
              evidenceId: 'invented-evidence-id',
              sourceId: 'local-source-1',
            ),
          ],
          known: const ['invented-evidence-id'],
        );

        expect(
          () => AiCloudReasoningRequestBuilder.build(
            selectedProviderId: 'provider-a',
            consent: _consent,
            reasoningRequest: forgedRequest,
            knowledge: _knowledge(),
            roleContext: '当前角色：学习助手。',
            sessionState: null,
          ),
          throwsA(
            isA<AiCloudReasoningRequestException>().having(
              (error) => error.code,
              'code',
              'AI_CLOUD_EVIDENCE_REQUEST_MAPPING_MISMATCH',
            ),
          ),
        );
      },
    );

    test(
      'rejects known evidence IDs absent from the supplied knowledge result',
      () {
        expect(
          () => AiCloudReasoningRequestBuilder.build(
            selectedProviderId: 'provider-a',
            consent: _consent,
            reasoningRequest: _request(known: const ['invented-evidence-id']),
            knowledge: _knowledge(),
            roleContext: '当前角色：学习助手。',
            sessionState: null,
          ),
          throwsA(
            isA<AiCloudReasoningRequestException>().having(
              (error) => error.code,
              'code',
              'AI_CLOUD_KNOWN_EVIDENCE_CANDIDATE_UNKNOWN',
            ),
          ),
        );
      },
    );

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
          sessionState: null,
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
            sessionState: null,
          ),
          throwsA(isA<AiCloudReasoningRequestException>()),
        );
      }
    });

    test('allows provider-authorized knowledge without ranked evidence', () {
      final knowledge = AssistantKnowledgeContextResult(
        text: '用户授权的个人学习笔记：阴阳互根，不代表资料已被权威性核验。',
        sources: const [],
        status: AssistantKnowledgeRetrievalStatus.retrieved,
        knownEvidenceIds: const [],
        rankedEvidence: const [],
      );

      final cloud = AiCloudReasoningRequestBuilder.build(
        selectedProviderId: 'provider-a',
        consent: _consent,
        reasoningRequest: _request(),
        knowledge: knowledge,
        roleContext: '当前角色：学习助手。',
        sessionState: null,
      );

      final prompt = cloud.messages
          .map((message) => message.content)
          .join('\n');
      expect(prompt, contains('用户授权的个人学习笔记'));
      expect(prompt, contains('rankedEvidence 只是本轮来源追溯和引用范围'));
      expect(prompt, contains('该列表为空时不得编造来源引用'));
      expect(prompt, isNot(contains('【本轮已完整提供、允许引用的证据 ID】')));
      expect(prompt, isNot(contains('evidenceId=')));
      expect(cloud.messages.last.content, _request().userText);
    });

    test('rejects a snapshot belonging to a different conversation', () {
      final mismatched = SessionStateSnapshot(
        sessionId: 43,
        revision: 'rev',
        status: SessionStateStatus.restored,
        facts: const [],
        evidenceReferences: const [],
      );
      expect(
        () => AiCloudReasoningRequestBuilder.build(
          selectedProviderId: 'provider-a',
          consent: _consent,
          reasoningRequest: _request(),
          knowledge: _knowledge(includeEvidence: false),
          roleContext: '当前角色：学习助手。',
          sessionState: mismatched,
        ),
        throwsA(
          isA<AiCloudReasoningRequestException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_SESSION_STATE_SESSION_MISMATCH',
          ),
        ),
      );
    });
  });
}
