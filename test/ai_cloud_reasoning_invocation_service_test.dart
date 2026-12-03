import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/models/reasoning_request.dart';
import 'package:nihaisha_app/models/reasoning_response.dart';
import 'package:nihaisha_app/services/ai_cloud_reasoning_dispatcher.dart';
import 'package:nihaisha_app/services/ai_cloud_reasoning_invocation_service.dart';
import 'package:nihaisha_app/services/ai_cloud_reasoning_request_builder.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';
import 'package:nihaisha_app/services/assistant_knowledge_context.dart';

AiProviderConfig _provider({String id = 'provider-a', bool enabled = true}) =>
    AiProviderConfig(
      providerId: id,
      displayName: 'Provider',
      protocolAdapterId: 'provider-chat-v1',
      baseUrl: 'https://api.example.test/v1',
      credentialRef: 'vault-ref-1',
      enabled: enabled,
      createdAt: DateTime.utc(2026, 12, 3),
    );

AiModelConfig _cloudModel({
  String id = 'cloud-text-1',
  String providerId = 'provider-a',
  bool enabled = true,
}) =>
    AiModelConfig(
      modelConfigId: id,
      displayName: 'Cloud text',
      taskKind: AiTaskKind.textReasoning,
      runtimeKind: AiRuntimeKind.cloud,
      modelIdentifier: 'chat-model',
      providerId: providerId,
      apiProtocolId: 'chat-completions-v1',
      enabled: enabled,
      contextWindowTokens: 32768,
      maxOutputTokens: 4096,
    );

AiModelConfig _localModel() => AiModelConfig(
      modelConfigId: 'local-text-1',
      displayName: 'Local text',
      taskKind: AiTaskKind.textReasoning,
      runtimeKind: AiRuntimeKind.local,
      modelIdentifier: 'local-model',
      localAssetId: 'local-asset-1',
      contextWindowTokens: 4096,
      maxOutputTokens: 1024,
    );

ReasoningRequest _request({
  String mode = 'learning',
  ReasoningAttachmentType? attachmentType,
  bool attachmentPromptGenerated = false,
  List<String> allowedCapabilities = const [],
}) =>
    ReasoningRequest(
      requestId: 'cloud-request-1',
      sessionId: 42,
      userText: '解释本轮资料',
      mode: mode,
      responseSchemaVersion: 1,
      attachmentType: attachmentType,
      attachmentPromptGenerated: attachmentPromptGenerated,
      allowedCapabilityIds: allowedCapabilities,
    );

AssistantKnowledgeContextResult _knowledge() =>
    const AssistantKnowledgeContextResult(
      text: '本地资料内容',
      status: AssistantKnowledgeRetrievalStatus.retrieved,
    );

AiCloudReasoningConsent _consent({
  String providerId = 'provider-a',
  String confirmedProviderId = 'provider-a',
  bool allowUserText = true,
  bool allowSessionState = false,
  bool allowKnowledge = false,
}) =>
    AiCloudReasoningConsent(
      providerId: providerId,
      confirmedProviderId: confirmedProviderId,
      allowUserText: allowUserText,
      allowSessionState: allowSessionState,
      allowKnowledge: allowKnowledge,
    );

AiCloudReasoningDispatchResult _dispatchResult() =>
    AiCloudReasoningDispatchResult(
      decoded: ReasoningResponseDecodeResult(
        status: ReasoningResponseStatus.completed,
        diagnostics: const [],
        response: ReasoningResponse(
          requestId: 'cloud-request-1',
          responseKind: ReasoningResponseKind.answer,
          status: ReasoningResponseStatus.completed,
          segments: const ['完成'],
          referencedEvidenceIds: const [],
          unknowns: const [],
          conflicts: const [],
          omittedEvidenceIds: const [],
        ),
      ),
    );

AiResolvedTaskModel _resolvedCloud({
  AiProviderConfig? provider,
  AiModelConfig? model,
}) =>
    AiResolvedTaskModel(
      requestedTaskKind: AiTaskKind.textReasoning,
      selectionMode: AiTaskModelSelectionMode.explicit,
      modelConfig: model ?? _cloudModel(),
      provider: provider ?? _provider(),
      credentialRef: 'vault-ref-1',
    );

void main() {
  group('AiCloudReasoningInvocationService', () {
    test('resolves explicit Cloud task, loads same-provider consent and dispatches once',
        () async {
      var consentLoads = 0;
      var dispatchCalls = 0;
      String? dispatchedProvider;
      String? dispatchedModel;
      AiCloudReasoningConsent? dispatchedConsent;

      final service = AiCloudReasoningInvocationService(
        resolveTextModel: () async => _resolvedCloud(),
        loadConsent: (provider) async {
          consentLoads++;
          expect(provider.providerId, 'provider-a');
          return _consent();
        },
        dispatch: ({
          required selectedProviderId,
          required selectedModelConfigId,
          required consent,
          required reasoningRequest,
          required knowledge,
          required roleContext,
          required sessionState,
        }) async {
          dispatchCalls++;
          dispatchedProvider = selectedProviderId;
          dispatchedModel = selectedModelConfigId;
          dispatchedConsent = consent;
          return _dispatchResult();
        },
      );

      final result = await service.dispatchText(
        reasoningRequest: _request(),
        knowledge: _knowledge(),
        roleContext: '当前角色：学习助手。',
        sessionState: null,
      );

      expect(consentLoads, 1);
      expect(dispatchCalls, 1);
      expect(dispatchedProvider, 'provider-a');
      expect(dispatchedModel, 'cloud-text-1');
      expect(dispatchedConsent, isNotNull);
      expect(result.isUsable, isTrue);
    });

    test('missing persisted consent fails before Dispatcher', () async {
      var calls = 0;
      final service = AiCloudReasoningInvocationService(
        resolveTextModel: () async => _resolvedCloud(),
        loadConsent: (_) async => null,
        dispatch: ({
          required selectedProviderId,
          required selectedModelConfigId,
          required consent,
          required reasoningRequest,
          required knowledge,
          required roleContext,
          required sessionState,
        }) async {
          calls++;
          return _dispatchResult();
        },
      );

      await expectLater(
        service.dispatchText(
          reasoningRequest: _request(),
          knowledge: _knowledge(),
          roleContext: '学习助手。',
          sessionState: null,
        ),
        throwsA(isA<AiCloudReasoningInvocationException>().having(
          (error) => error.code,
          'code',
          'AI_CLOUD_CONSENT_REQUIRED',
        )),
      );
      expect(calls, 0);
    });

    test('Provider consent identity mismatch fails before Dispatcher',
        () async {
      var calls = 0;
      final service = AiCloudReasoningInvocationService(
        resolveTextModel: () async => _resolvedCloud(),
        loadConsent: (_) async => _consent(
          providerId: 'provider-b',
          confirmedProviderId: 'provider-b',
        ),
        dispatch: ({
          required selectedProviderId,
          required selectedModelConfigId,
          required consent,
          required reasoningRequest,
          required knowledge,
          required roleContext,
          required sessionState,
        }) async {
          calls++;
          return _dispatchResult();
        },
      );

      await expectLater(
        service.dispatchText(
          reasoningRequest: _request(),
          knowledge: _knowledge(),
          roleContext: '学习助手。',
          sessionState: null,
        ),
        throwsA(isA<AiCloudReasoningInvocationException>().having(
          (error) => error.code,
          'code',
          'AI_CLOUD_PROVIDER_CONSENT_MISMATCH',
        )),
      );
      expect(calls, 0);
    });

    test('Local selection is rejected without automatic Local or Cloud fallback',
        () async {
      var consentLoads = 0;
      var calls = 0;
      final service = AiCloudReasoningInvocationService(
        resolveTextModel: () async => AiResolvedTaskModel(
          requestedTaskKind: AiTaskKind.textReasoning,
          selectionMode: AiTaskModelSelectionMode.explicit,
          modelConfig: _localModel(),
        ),
        loadConsent: (_) async {
          consentLoads++;
          return _consent();
        },
        dispatch: ({
          required selectedProviderId,
          required selectedModelConfigId,
          required consent,
          required reasoningRequest,
          required knowledge,
          required roleContext,
          required sessionState,
        }) async {
          calls++;
          return _dispatchResult();
        },
      );

      await expectLater(
        service.dispatchText(
          reasoningRequest: _request(),
          knowledge: _knowledge(),
          roleContext: '学习助手。',
          sessionState: null,
        ),
        throwsA(isA<AiCloudReasoningInvocationException>().having(
          (error) => error.code,
          'code',
          'AI_CLOUD_SELECTED_MODEL_NOT_CLOUD',
        )),
      );
      expect(consentLoads, 0);
      expect(calls, 0);
    });

    test('Disabled Provider fails before consent or Dispatcher', () async {
      var consentLoads = 0;
      var calls = 0;
      final service = AiCloudReasoningInvocationService(
        resolveTextModel: () async => _resolvedCloud(
          provider: _provider(enabled: false),
        ),
        loadConsent: (_) async {
          consentLoads++;
          return _consent();
        },
        dispatch: ({
          required selectedProviderId,
          required selectedModelConfigId,
          required consent,
          required reasoningRequest,
          required knowledge,
          required roleContext,
          required sessionState,
        }) async {
          calls++;
          return _dispatchResult();
        },
      );

      await expectLater(
        service.dispatchText(
          reasoningRequest: _request(),
          knowledge: _knowledge(),
          roleContext: '学习助手。',
          sessionState: null,
        ),
        throwsA(isA<AiCloudReasoningInvocationException>().having(
          (error) => error.code,
          'code',
          'AI_CLOUD_PROVIDER_SELECTION_INVALID',
        )),
      );
      expect(consentLoads, 0);
      expect(calls, 0);
    });

    test('tool and attachment requests are rejected before resolving or dispatching',
        () async {
      var resolutions = 0;
      var calls = 0;
      final service = AiCloudReasoningInvocationService(
        resolveTextModel: () async {
          resolutions++;
          return _resolvedCloud();
        },
        loadConsent: (_) async => _consent(),
        dispatch: ({
          required selectedProviderId,
          required selectedModelConfigId,
          required consent,
          required reasoningRequest,
          required knowledge,
          required roleContext,
          required sessionState,
        }) async {
          calls++;
          return _dispatchResult();
        },
      );

      for (final request in [
        _request(mode: 'tools', allowedCapabilities: const ['dosage']),
        _request(attachmentType: ReasoningAttachmentType.image),
        _request(
          attachmentType: ReasoningAttachmentType.audio,
          attachmentPromptGenerated: true,
        ),
      ]) {
        await expectLater(
          service.dispatchText(
            reasoningRequest: request,
            knowledge: _knowledge(),
            roleContext: '学习助手。',
            sessionState: null,
          ),
          throwsA(isA<AiCloudReasoningInvocationException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_TEXT_ONLY_REQUEST_REQUIRED',
          )),
        );
      }
      expect(resolutions, 0);
      expect(calls, 0);
    });

    test('Gateway token-budget UNKNOWN remains unchanged and never retries',
        () async {
      var calls = 0;
      final service = AiCloudReasoningInvocationService(
        resolveTextModel: () async => _resolvedCloud(),
        loadConsent: (_) async => _consent(),
        dispatch: ({
          required selectedProviderId,
          required selectedModelConfigId,
          required consent,
          required reasoningRequest,
          required knowledge,
          required roleContext,
          required sessionState,
        }) async {
          calls++;
          throw const AiCloudReasoningDispatchException(
            'TOKEN_BUDGET_UNKNOWN',
          );
        },
      );

      await expectLater(
        service.dispatchText(
          reasoningRequest: _request(),
          knowledge: _knowledge(),
          roleContext: '学习助手。',
          sessionState: null,
        ),
        throwsA(isA<AiCloudReasoningDispatchException>().having(
          (error) => error.code,
          'code',
          'TOKEN_BUDGET_UNKNOWN',
        )),
      );
      expect(calls, 1);
    });
  });
}
