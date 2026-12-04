import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/ai_cloud_text_request.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/reasoning_request.dart';
import 'package:nihaisha_app/models/reasoning_response.dart';
import 'package:nihaisha_app/services/ai_cloud_reasoning_dispatcher.dart';
import 'package:nihaisha_app/services/ai_cloud_reasoning_request_builder.dart';
import 'package:nihaisha_app/services/ai_model_gateway.dart';
import 'package:nihaisha_app/services/ai_openai_chat_completions_adapter.dart';
import 'package:nihaisha_app/services/ai_openai_responses_adapter.dart';
import 'package:nihaisha_app/services/assistant_knowledge_context.dart';

const _consent = AiCloudReasoningConsent(
  providerId: 'provider-a',
  confirmedProviderId: 'provider-a',
  allowUserText: true,
  allowSessionState: false,
  allowKnowledge: true,
);

ReasoningRequest _request({
  String requestId = 'cloud-request-1',
  String mode = 'learning',
  List<String> capabilities = const [],
  List<ReasoningEvidenceReference> ranked = const [
    ReasoningEvidenceReference(
      evidenceId: 'evidence-1',
      sourceId: 'source-1',
    ),
  ],
  List<String> known = const ['evidence-1'],
}) =>
    ReasoningRequest(
      requestId: requestId,
      sessionId: 42,
      userText: '解释本轮资料的核心观点',
      mode: mode,
      responseSchemaVersion: 1,
      rankedEvidence: ranked,
      knownEvidenceIds: known,
      allowedCapabilityIds: capabilities,
    );

AssistantKnowledgeContextResult _knowledge() => AssistantKnowledgeContextResult(
      text: '本地资料正文：阴阳互根互用。',
      sources: const [
        AssistantKnowledgeSourceReference(
          sourceId: 'source-1',
          sourceLabel: '本地资料',
          title: '资料标题',
          localBacklink: 'local://source/1',
        ),
      ],
      status: AssistantKnowledgeRetrievalStatus.retrieved,
      knownEvidenceIds: const ['evidence-1'],
      rankedEvidence: const [
        AssistantKnowledgeEvidenceReference(
          evidenceId: 'evidence-1',
          sourceId: 'source-1',
        ),
      ],
    );

String _answer({String requestId = 'cloud-request-1'}) => jsonEncode({
      'schemaVersion': 1,
      'requestId': requestId,
      'responseKind': 'ANSWER',
      'status': 'COMPLETED',
      'segments': ['本轮资料说明了阴阳互根关系。'],
      'referencedEvidenceIds': ['evidence-1'],
      'unknowns': [],
      'conflicts': [],
      'omittedEvidenceIds': [],
    });

void main() {
  group('AiCloudReasoningDispatcher', () {
    test('builds scoped request, pins exact selection and decodes response',
        () async {
      var callCount = 0;
      AiTaskKind? capturedTaskKind;
      Object? sentRequest;
      String? capturedProviderId;
      String? capturedModelConfigId;
      final usage = const AiOpenAiChatCompletionsUsage(
        promptTokens: 91,
        completionTokens: 24,
        totalTokens: 115,
      );

      final dispatcher = AiCloudReasoningDispatcher(
        invokeGateway: ({
          required AiTaskKind taskKind,
          required Object request,
          String? expectedProviderId,
          String? expectedModelConfigId,
        }) async {
          callCount++;
          capturedTaskKind = taskKind;
          sentRequest = request;
          capturedProviderId = expectedProviderId;
          capturedModelConfigId = expectedModelConfigId;
          return AiOpenAiChatCompletionsResponse(
            content: _answer(),
            usage: usage,
          );
        },
      );

      final result = await dispatcher.dispatch(
        selectedProviderId: 'provider-a',
        selectedModelConfigId: 'model-a',
        consent: _consent,
        reasoningRequest: _request(),
        knowledge: _knowledge(),
        roleContext: '当前角色：学习助手。',
        sessionState: null,
      );

      expect(callCount, 1);
      expect(capturedTaskKind, AiTaskKind.textReasoning);
      expect(capturedProviderId, 'provider-a');
      expect(capturedModelConfigId, 'model-a');
      expect(sentRequest, isA<AiCloudTextRequest>());
      final request = sentRequest! as AiCloudTextRequest;
      expect(request.messages.last.role, AiCloudTextRole.user);
      expect(request.messages.last.content, '解释本轮资料的核心观点');
      expect(
        request.messages.map((message) => message.content).join('\n'),
        contains('阴阳互根互用'),
      );
      expect(result.decoded.status, ReasoningResponseStatus.completed);
      expect(result.isUsable, isTrue);
      expect(result.usage?.promptTokens, 91);
      expect(result.usage?.completionTokens, 24);
    });

    test('provider consent mismatch fails before invoking Gateway', () async {
      var calls = 0;
      final dispatcher = AiCloudReasoningDispatcher(
        invokeGateway: ({
          required taskKind,
          required request,
          expectedProviderId,
          expectedModelConfigId,
        }) async {
          calls++;
          return AiOpenAiChatCompletionsResponse(content: _answer());
        },
      );

      await expectLater(
        dispatcher.dispatch(
          selectedProviderId: 'provider-b',
          selectedModelConfigId: 'model-a',
          consent: _consent,
          reasoningRequest: _request(),
          knowledge: _knowledge(),
          roleContext: '当前角色：学习助手。',
          sessionState: null,
        ),
        throwsA(
          isA<AiCloudReasoningDispatchException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_PROVIDER_CONSENT_MISMATCH',
          ),
        ),
      );
      expect(calls, 0);
    });

    test('denied knowledge scope fails before invoking Gateway', () async {
      var calls = 0;
      final dispatcher = AiCloudReasoningDispatcher(
        invokeGateway: ({
          required taskKind,
          required request,
          expectedProviderId,
          expectedModelConfigId,
        }) async {
          calls++;
          return AiOpenAiChatCompletionsResponse(content: _answer());
        },
      );
      const noKnowledgeConsent = AiCloudReasoningConsent(
        providerId: 'provider-a',
        confirmedProviderId: 'provider-a',
        allowUserText: true,
        allowSessionState: false,
        allowKnowledge: false,
      );

      await expectLater(
        dispatcher.dispatch(
          selectedProviderId: 'provider-a',
          selectedModelConfigId: 'model-a',
          consent: noKnowledgeConsent,
          reasoningRequest: _request(),
          knowledge: _knowledge(),
          roleContext: '当前角色：学习助手。',
          sessionState: null,
        ),
        throwsA(
          isA<AiCloudReasoningDispatchException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_KNOWLEDGE_SCOPE_NOT_AUTHORIZED',
          ),
        ),
      );
      expect(calls, 0);
    });

    test('tool and capability requests are rejected before Gateway dispatch',
        () async {
      var calls = 0;
      final dispatcher = AiCloudReasoningDispatcher(
        invokeGateway: ({
          required taskKind,
          required request,
          expectedProviderId,
          expectedModelConfigId,
        }) async {
          calls++;
          return AiOpenAiChatCompletionsResponse(content: _answer());
        },
      );

      await expectLater(
        dispatcher.dispatch(
          selectedProviderId: 'provider-a',
          selectedModelConfigId: 'model-a',
          consent: _consent,
          reasoningRequest: _request(
            mode: 'tools',
            capabilities: const ['calendar.write'],
          ),
          knowledge: _knowledge(),
          roleContext: '当前角色：学习助手。',
          sessionState: null,
        ),
        throwsA(
          isA<AiCloudReasoningDispatchException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_TOOL_REASONING_NOT_SUPPORTED',
          ),
        ),
      );
      expect(calls, 0);
    });

    test('attachment requests do not enter the text-only Gateway path',
        () async {
      var calls = 0;
      final dispatcher = AiCloudReasoningDispatcher(
        invokeGateway: ({
          required taskKind,
          required request,
          expectedProviderId,
          expectedModelConfigId,
        }) async {
          calls++;
          return AiOpenAiChatCompletionsResponse(content: _answer());
        },
      );

      final attachmentRequest = ReasoningRequest(
        requestId: 'cloud-request-1',
        sessionId: 42,
        userText: '解释图片',
        mode: 'learning',
        responseSchemaVersion: 1,
        rankedEvidence: const [],
        knownEvidenceIds: const [],
        attachmentType: ReasoningAttachmentType.image,
      );
      await expectLater(
        dispatcher.dispatch(
          selectedProviderId: 'provider-a',
          selectedModelConfigId: 'model-a',
          consent: _consent,
          reasoningRequest: attachmentRequest,
          knowledge: const AssistantKnowledgeContextResult(
            text: '',
          ),
          roleContext: '当前角色：学习助手。',
          sessionState: null,
        ),
        throwsA(
          isA<AiCloudReasoningDispatchException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_ATTACHMENT_NOT_SUPPORTED',
          ),
        ),
      );
      expect(calls, 0);
    });

    test('maps Gateway selection and entitlement failures to stable codes',
        () async {
      final dispatcher = AiCloudReasoningDispatcher(
        invokeGateway: ({
          required taskKind,
          required request,
          expectedProviderId,
          expectedModelConfigId,
        }) async {
          throw const AiModelGatewayException('AI_PROVIDER_SELECTION_CHANGED');
        },
      );

      await expectLater(
        dispatcher.dispatch(
          selectedProviderId: 'provider-a',
          selectedModelConfigId: 'model-a',
          consent: _consent,
          reasoningRequest: _request(),
          knowledge: _knowledge(),
          roleContext: '当前角色：学习助手。',
          sessionState: null,
        ),
        throwsA(
          isA<AiCloudReasoningDispatchException>().having(
            (error) => error.code,
            'code',
            'AI_PROVIDER_SELECTION_CHANGED',
          ),
        ),
      );
    });

    test('rejects an unexpected Adapter result rather than trusting its shape',
        () async {
      final dispatcher = AiCloudReasoningDispatcher(
        invokeGateway: ({
          required taskKind,
          required request,
          expectedProviderId,
          expectedModelConfigId,
        }) async =>
            {'content': _answer(), 'usage': {'prompt_tokens': 90}},
      );

      await expectLater(
        dispatcher.dispatch(
          selectedProviderId: 'provider-a',
          selectedModelConfigId: 'model-a',
          consent: _consent,
          reasoningRequest: _request(),
          knowledge: _knowledge(),
          roleContext: '当前角色：学习助手。',
          sessionState: null,
        ),
        throwsA(
          isA<AiCloudReasoningDispatchException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_REASONING_RESPONSE_TYPE_INVALID',
          ),
        ),
      );
    });

    test('a request-id mismatch is returned as UNKNOWN, not success', () async {
      final dispatcher = AiCloudReasoningDispatcher(
        invokeGateway: ({
          required taskKind,
          required request,
          expectedProviderId,
          expectedModelConfigId,
        }) async =>
            AiOpenAiChatCompletionsResponse(
          content: _answer(requestId: 'another-request'),
        ),
      );

      final result = await dispatcher.dispatch(
        selectedProviderId: 'provider-a',
        selectedModelConfigId: 'model-a',
        consent: _consent,
        reasoningRequest: _request(),
        knowledge: _knowledge(),
        roleContext: '当前角色：学习助手。',
        sessionState: null,
      );

      expect(result.decoded.status, ReasoningResponseStatus.unknown);
      expect(result.isUsable, isFalse);
      expect(
        result.decoded.diagnostics,
        ['REASONING_RESPONSE_REQUEST_ID_MISMATCH'],
      );
    });

    test('Gateway is invoked once; there is no retry or provider fallback',
        () async {
      var calls = 0;
      final dispatcher = AiCloudReasoningDispatcher(
        invokeGateway: ({
          required taskKind,
          required request,
          expectedProviderId,
          expectedModelConfigId,
        }) async {
          calls++;
          throw const AiModelGatewayException('AI_ACCESS_DENIED');
        },
      );

      await expectLater(
        dispatcher.dispatch(
          selectedProviderId: 'provider-a',
          selectedModelConfigId: 'model-a',
          consent: _consent,
          reasoningRequest: _request(),
          knowledge: _knowledge(),
          roleContext: '当前角色：学习助手。',
          sessionState: null,
        ),
        throwsA(
          isA<AiCloudReasoningDispatchException>().having(
            (error) => error.code,
            'code',
            'AI_ACCESS_DENIED',
          ),
        ),
      );
      expect(calls, 1);
    });

    test('accepts typed Responses API result through shared decoder',
        () async {
      const usage = AiOpenAiResponsesUsage(
        promptTokens: 91,
        completionTokens: 24,
        totalTokens: 115,
      );
      final dispatcher = AiCloudReasoningDispatcher(
        invokeGateway: ({
          required taskKind,
          required request,
          expectedProviderId,
          expectedModelConfigId,
        }) async => AiOpenAiResponsesResponse(
          content: _answer(),
          usage: usage,
        ),
      );
      final result = await dispatcher.dispatch(
        selectedProviderId: 'provider-a',
        selectedModelConfigId: 'model-a',
        consent: _consent,
        reasoningRequest: _request(),
        knowledge: _knowledge(),
        roleContext: '当前角色：学习助手。',
        sessionState: null,
      );
      expect(result.decoded.status, ReasoningResponseStatus.completed);
      expect(result.isUsable, isTrue);
      expect(result.usage?.promptTokens, 91);
      expect(result.usage?.completionTokens, 24);
    });
  });
}
