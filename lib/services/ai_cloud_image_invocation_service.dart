import '../models/ai_cloud_image_request.dart';
import '../models/ai_cloud_reasoning_consent.dart';
import '../models/ai_model_config.dart';
import '../models/ai_provider_config.dart';
import '../models/ai_task_model_selection.dart';
import 'ai_cloud_image_dispatch_request.dart';
import 'ai_model_gateway.dart';
import 'ai_openai_responses_image_adapter.dart';
import 'ai_task_model_resolver.dart';

typedef AiCloudImageConsentLoader =
    Future<AiCloudReasoningConsent?> Function(AiProviderConfig provider);

typedef AiCloudImageGatewayInvoker = Future<Object?> Function({
  required AiTaskKind taskKind,
  required Object request,
  String? expectedProviderId,
  String? expectedModelConfigId,
});

/// Explicit image TaskSelection -> persisted provider scope -> shared Gateway.
/// It creates no second entitlement, credential, consent or routing system.
class AiCloudImageInvocationService {
  AiCloudImageInvocationService({
    required Future<AiResolvedTaskModel> Function(AiTaskKind taskKind)
        resolveTask,
    required AiCloudImageConsentLoader loadConsent,
    required AiCloudImageGatewayInvoker invokeGateway,
  })  : _resolveTask = resolveTask,
        _loadConsent = loadConsent,
        _invokeGateway = invokeGateway;

  factory AiCloudImageInvocationService.fromDependencies({
    required AiTaskModelResolver taskModelResolver,
    required AiCloudImageConsentLoader loadConsent,
    required AiModelGateway gateway,
  }) =>
      AiCloudImageInvocationService(
        resolveTask: taskModelResolver.resolve,
        loadConsent: loadConsent,
        invokeGateway: gateway.invoke,
      );

  final Future<AiResolvedTaskModel> Function(AiTaskKind taskKind)
      _resolveTask;
  final AiCloudImageConsentLoader _loadConsent;
  final AiCloudImageGatewayInvoker _invokeGateway;

  static const Set<String> _ambiguousTransportCodes = {
    'AI_HTTP_TIMEOUT',
    'AI_HTTP_NETWORK_FAILED',
    'AI_HTTP_REQUEST_FAILED',
  };

  Future<AiCloudImageResponse> dispatchImage(
    AiCloudImageRequest request,
  ) =>
      _dispatch(request);

  Future<AiCloudImageResponse> _dispatch(
    AiCloudImageRequest request,
  ) async {
    const taskKind = AiTaskKind.imageUnderstanding;
    final AiResolvedTaskModel resolved;
    try {
      resolved = await _resolveTask(taskKind);
    } on AiTaskModelResolutionException catch (error) {
      throw AiCloudImageInvocationException(error.code);
    } on Object {
      throw const AiCloudImageInvocationException(
        'AI_CLOUD_IMAGE_TASK_SELECTION_UNAVAILABLE',
      );
    }

    final model = resolved.modelConfig;
    if (model == null) {
      throw const AiCloudImageInvocationException(
        'AI_CLOUD_IMAGE_SELECTION_UNAVAILABLE',
      );
    }
    if (model.runtimeKind != AiRuntimeKind.cloud) {
      throw const AiCloudImageInvocationException(
        'AI_CLOUD_IMAGE_SELECTED_RUNTIME_NOT_CLOUD',
      );
    }
    final provider = resolved.provider;
    if (provider == null) {
      throw const AiCloudImageInvocationException(
        'AI_CLOUD_IMAGE_PROVIDER_UNAVAILABLE',
      );
    }
    final explicitImageSelection =
        resolved.selectionMode == AiTaskModelSelectionMode.explicit &&
            model.taskKind == taskKind;
    final inheritedTextSelection =
        resolved.selectionMode ==
                AiTaskModelSelectionMode.inheritTextReasoning &&
            model.taskKind == AiTaskKind.textReasoning;
    if (resolved.requestedTaskKind != taskKind ||
        (!explicitImageSelection && !inheritedTextSelection) ||
        model.providerId != provider.providerId) {
      throw const AiCloudImageInvocationException(
        'AI_CLOUD_IMAGE_TASK_MODEL_MISMATCH',
      );
    }

    final AiCloudReasoningConsent? consent;
    try {
      consent = await _loadConsent(provider);
    } on Object {
      throw const AiCloudImageInvocationException(
        'AI_CLOUD_CONSENT_STATUS_UNKNOWN',
      );
    }
    if (consent == null ||
        consent.providerId != provider.providerId ||
        consent.confirmedProviderId != provider.providerId ||
        !consent.allowUserText) {
      throw const AiCloudImageInvocationException(
        'AI_CLOUD_CONSENT_NOT_AUTHORIZED',
      );
    }

    if (!consent.allowUserImage) {
      throw const AiCloudImageInvocationException(
        'AI_CLOUD_IMAGE_SCOPE_NOT_AUTHORIZED',
      );
    }

    final dispatchRequest = AiCloudImageDispatchRequest.pin(
      image: request,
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
    } on AiOpenAiResponsesImageException catch (error) {
      // A timeout or connection loss after the request left the device leaves
      // the Provider-side outcome UNKNOWN. Preserve that failure separately
      // from deterministic pre-dispatch/HTTP rejections so callers never
      // record it as rejected or replay it automatically.
      if (_ambiguousTransportCodes.contains(error.code)) {
        throw AiCloudImageDispatchAmbiguousException(error.code);
      }
      throw AiCloudImageInvocationException(error.code);
    } on AiModelGatewayException catch (error) {
      throw AiCloudImageInvocationException(error.code);
    } on Object {
      throw const AiCloudImageInvocationException(
        'AI_CLOUD_IMAGE_DISPATCH_FAILED',
      );
    }
    if (raw is! AiCloudImageResponse) {
      throw const AiCloudImageInvocationException(
        'AI_CLOUD_IMAGE_RESPONSE_TYPE_INVALID',
      );
    }
    return raw;
  }
}

class AiCloudImageInvocationException implements Exception {
  const AiCloudImageInvocationException(this.code);

  final String code;

  @override
  String toString() => 'AiCloudImageInvocationException($code)';
}

/// Transport failure after dispatch whose Provider-side completion state is
/// UNKNOWN. It intentionally remains an [AiOpenAiResponsesImageException] so
/// the existing Assistant UNKNOWN classification applies; callers must not
/// replay the request.
class AiCloudImageDispatchAmbiguousException
    extends AiOpenAiResponsesImageException {
  const AiCloudImageDispatchAmbiguousException(super.code);

  @override
  String toString() => 'AiCloudImageDispatchAmbiguousException($code)';
}
