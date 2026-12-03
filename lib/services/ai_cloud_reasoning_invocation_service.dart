import '../models/ai_model_config.dart';
import '../models/ai_provider_config.dart';
import '../models/reasoning_request.dart';
import '../models/reasoning_response.dart';
import '../models/session_state_snapshot.dart';
import 'ai_cloud_reasoning_dispatcher.dart';
import 'ai_cloud_reasoning_request_builder.dart';
import 'ai_task_model_resolver.dart';
import 'assistant_knowledge_context.dart';

typedef AiCloudReasoningConsentLoader = Future<AiCloudReasoningConsent?>
    Function(AiProviderConfig provider);

typedef AiCloudReasoningDispatch = Future<AiCloudReasoningDispatchResult>
    Function({
  required String selectedProviderId,
  required String selectedModelConfigId,
  required AiCloudReasoningConsent consent,
  required ReasoningRequest reasoningRequest,
  required AssistantKnowledgeContextResult knowledge,
  required String roleContext,
  required SessionStateSnapshot? sessionState,
});

/// Stable failure at the explicit TaskSelection → consent → Dispatcher edge.
/// It never contains a prompt, secret, credential reference or Provider error.
class AiCloudReasoningInvocationException implements Exception {
  const AiCloudReasoningInvocationException(this.code);

  final String code;

  @override
  String toString() => 'AiCloudReasoningInvocationException($code)';
}

/// Production composition for the explicitly selected Cloud text-reasoning
/// task. It does not choose a Provider, collect user consent, access secrets,
/// call the network, retry, or fall back to a Local model.
class AiCloudReasoningInvocationService {
  AiCloudReasoningInvocationService({
    required Future<AiResolvedTaskModel> Function() resolveTextModel,
    required AiCloudReasoningConsentLoader loadConsent,
    required AiCloudReasoningDispatch dispatch,
  })  : _resolveTextModel = resolveTextModel,
        _loadConsent = loadConsent,
        _dispatch = dispatch;

  factory AiCloudReasoningInvocationService.fromDependencies({
    required AiTaskModelResolver taskModelResolver,
    required AiCloudReasoningConsentLoader loadConsent,
    required AiCloudReasoningDispatcher dispatcher,
  }) =>
      AiCloudReasoningInvocationService(
        resolveTextModel: () =>
            taskModelResolver.resolve(AiTaskKind.textReasoning),
        loadConsent: loadConsent,
        dispatch: dispatcher.dispatch,
      );

  final Future<AiResolvedTaskModel> Function() _resolveTextModel;
  final AiCloudReasoningConsentLoader _loadConsent;
  final AiCloudReasoningDispatch _dispatch;

  Future<AiCloudReasoningDispatchResult> dispatchText({
    required ReasoningRequest reasoningRequest,
    required AssistantKnowledgeContextResult knowledge,
    required String roleContext,
    required SessionStateSnapshot? sessionState,
  }) async {
    // The current Chat Completions adapter is deliberately text-only. Never
    // route attachments or action/tool proposals through this entry point.
    if (reasoningRequest.attachmentType != null ||
        reasoningRequest.attachmentPromptGenerated ||
        reasoningRequest.mode == 'tools' ||
        reasoningRequest.allowedCapabilityIds.isNotEmpty) {
      throw const AiCloudReasoningInvocationException(
        'AI_CLOUD_TEXT_ONLY_REQUEST_REQUIRED',
      );
    }

    final AiResolvedTaskModel resolved;
    try {
      resolved = await _resolveTextModel();
    } on AiTaskModelResolutionException catch (error) {
      throw AiCloudReasoningInvocationException(error.code);
    } on Object {
      throw const AiCloudReasoningInvocationException(
        'AI_CLOUD_TASK_SELECTION_UNAVAILABLE',
      );
    }

    if (resolved.requestedTaskKind != AiTaskKind.textReasoning) {
      throw const AiCloudReasoningInvocationException(
        'AI_CLOUD_TASK_KIND_MISMATCH',
      );
    }

    final model = resolved.modelConfig;
    if (model == null || model.taskKind != AiTaskKind.textReasoning) {
      throw const AiCloudReasoningInvocationException(
        'AI_CLOUD_TEXT_MODEL_NOT_CONFIGURED',
      );
    }
    if (!model.enabled) {
      throw const AiCloudReasoningInvocationException(
        'AI_CLOUD_TEXT_MODEL_DISABLED',
      );
    }
    if (model.runtimeKind != AiRuntimeKind.cloud) {
      // This is an explicit Cloud entry point. Do not turn a Cloud failure
      // into a Local inference or silently select another Provider.
      throw const AiCloudReasoningInvocationException(
        'AI_CLOUD_SELECTED_MODEL_NOT_CLOUD',
      );
    }

    final provider = resolved.provider;
    if (provider == null ||
        !provider.enabled ||
        model.providerId != provider.providerId) {
      throw const AiCloudReasoningInvocationException(
        'AI_CLOUD_PROVIDER_SELECTION_INVALID',
      );
    }

    final AiCloudReasoningConsent? consent;
    try {
      consent = await _loadConsent(provider);
    } on Object {
      throw const AiCloudReasoningInvocationException(
        'AI_CLOUD_CONSENT_UNAVAILABLE',
      );
    }
    if (consent == null) {
      throw const AiCloudReasoningInvocationException(
        'AI_CLOUD_CONSENT_REQUIRED',
      );
    }
    if (consent.providerId != provider.providerId ||
        consent.confirmedProviderId != provider.providerId) {
      throw const AiCloudReasoningInvocationException(
        'AI_CLOUD_PROVIDER_CONSENT_MISMATCH',
      );
    }
    if (!consent.allowUserText) {
      throw const AiCloudReasoningInvocationException(
        'AI_CLOUD_USER_TEXT_SCOPE_NOT_AUTHORIZED',
      );
    }

    // Dispatcher binds both exact IDs into Gateway.invoke. Gateway resolves
    // the selection again and is still the only owner of entitlement, access,
    // credential, token-budget and adapter checks.
    try {
      return await _dispatch(
        selectedProviderId: provider.providerId,
        selectedModelConfigId: model.modelConfigId,
        consent: consent,
        reasoningRequest: reasoningRequest,
        knowledge: knowledge,
        roleContext: roleContext,
        sessionState: sessionState,
      );
    } on AiCloudReasoningDispatchException {
      rethrow;
    }
  }
}
