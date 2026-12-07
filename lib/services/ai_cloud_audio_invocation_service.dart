import '../models/ai_cloud_audio_request.dart';
import '../models/ai_cloud_reasoning_consent.dart';
import '../models/ai_model_config.dart';
import '../models/ai_provider_config.dart';
import '../models/ai_task_model_selection.dart';
import 'ai_cloud_audio_dispatch_request.dart';
import 'ai_model_gateway.dart';
import 'ai_openai_responses_audio_adapter.dart';
import 'ai_task_model_resolver.dart';

typedef AiCloudAudioConsentLoader =
    Future<AiCloudReasoningConsent?> Function(AiProviderConfig provider);

typedef AiCloudAudioGatewayInvoker = Future<Object?> Function({
  required AiTaskKind taskKind,
  required Object request,
  String? expectedProviderId,
  String? expectedModelConfigId,
});

/// Explicit audio TaskSelection -> persisted provider scope -> shared Gateway.
/// It creates no second entitlement, credential, consent or routing system.
class AiCloudAudioInvocationService {
  AiCloudAudioInvocationService({
    required Future<AiResolvedTaskModel> Function(AiTaskKind taskKind)
        resolveTask,
    required AiCloudAudioConsentLoader loadConsent,
    required AiCloudAudioGatewayInvoker invokeGateway,
  })  : _resolveTask = resolveTask,
        _loadConsent = loadConsent,
        _invokeGateway = invokeGateway;

  factory AiCloudAudioInvocationService.fromDependencies({
    required AiTaskModelResolver taskModelResolver,
    required AiCloudAudioConsentLoader loadConsent,
    required AiModelGateway gateway,
  }) =>
      AiCloudAudioInvocationService(
        resolveTask: taskModelResolver.resolve,
        loadConsent: loadConsent,
        invokeGateway: gateway.invoke,
      );

  final Future<AiResolvedTaskModel> Function(AiTaskKind taskKind)
      _resolveTask;
  final AiCloudAudioConsentLoader _loadConsent;
  final AiCloudAudioGatewayInvoker _invokeGateway;

  Future<AiCloudAudioResponse> dispatchAudio(
    AiCloudAudioRequest request,
  ) =>
      _dispatchAudio(request);

  Future<AiCloudAudioResponse> _dispatchAudio(
    AiCloudAudioRequest request,
  ) async {
    const taskKind = AiTaskKind.audioUnderstanding;
    final AiResolvedTaskModel resolved;
    try {
      resolved = await _resolveTask(taskKind);
    } on AiTaskModelResolutionException catch (error) {
      throw AiCloudAudioInvocationException(error.code);
    } on Object {
      throw const AiCloudAudioInvocationException(
        'AI_CLOUD_AUDIO_TASK_SELECTION_UNAVAILABLE',
      );
    }

    final model = resolved.modelConfig;
    if (model == null) {
      throw const AiCloudAudioInvocationException(
        'AI_CLOUD_AUDIO_SELECTION_UNAVAILABLE',
      );
    }
    if (model.runtimeKind != AiRuntimeKind.cloud) {
      throw const AiCloudAudioInvocationException(
        'AI_CLOUD_AUDIO_SELECTED_RUNTIME_NOT_CLOUD',
      );
    }
    final provider = resolved.provider;
    if (provider == null) {
      throw const AiCloudAudioInvocationException(
        'AI_CLOUD_AUDIO_PROVIDER_UNAVAILABLE',
      );
    }
    final explicitAudioSelection =
        resolved.selectionMode == AiTaskModelSelectionMode.explicit &&
            model.taskKind == taskKind;
    final inheritedTextSelection =
        resolved.selectionMode ==
                AiTaskModelSelectionMode.inheritTextReasoning &&
            model.taskKind == AiTaskKind.textReasoning;
    if (resolved.requestedTaskKind != taskKind ||
        (!explicitAudioSelection && !inheritedTextSelection) ||
        model.providerId != provider.providerId) {
      throw const AiCloudAudioInvocationException(
        'AI_CLOUD_AUDIO_TASK_MODEL_MISMATCH',
      );
    }

    final AiCloudReasoningConsent? consent;
    try {
      consent = await _loadConsent(provider);
    } on Object {
      throw const AiCloudAudioInvocationException(
        'AI_CLOUD_CONSENT_STATUS_UNKNOWN',
      );
    }
    if (consent == null ||
        consent.providerId != provider.providerId ||
        consent.confirmedProviderId != provider.providerId ||
        !consent.allowUserText) {
      throw const AiCloudAudioInvocationException(
        'AI_CLOUD_CONSENT_NOT_AUTHORIZED',
      );
    }

    if (!consent.allowUserAudio) {
      throw const AiCloudAudioInvocationException(
        'AI_CLOUD_AUDIO_SCOPE_NOT_AUTHORIZED',
      );
    }

    final dispatchRequest = AiCloudAudioDispatchRequest.pin(
      audio: request,
      provider: provider,
      model: model,
    );
    final Object? raw;
    try {
      raw = await _invokeGateway(
        taskKind: taskKind,
        request: dispatchRequest,
        expectedProviderId: provider.providerId,
        expectedModelConfigId: model.modelConfigId,
      );
    } on AiModelGatewayException catch (error) {
      throw AiCloudAudioInvocationException(error.code);
    } on Object {
      throw const AiCloudAudioInvocationException(
        'AI_CLOUD_AUDIO_DISPATCH_FAILED',
      );
    }
    if (raw is! AiCloudAudioResponse) {
      throw const AiCloudAudioInvocationException(
        'AI_CLOUD_AUDIO_RESPONSE_TYPE_INVALID',
      );
    }
    return raw;
  }
}

class AiCloudAudioInvocationException implements Exception {
  const AiCloudAudioInvocationException(this.code);

  final String code;

  @override
  String toString() => 'AiCloudAudioInvocationException($code)';
}
