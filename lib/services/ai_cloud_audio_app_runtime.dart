import '../data/ai_cloud_reasoning_consent_repository.dart';
import '../data/ai_model_config_repository.dart';
import '../models/ai_cloud_audio_request.dart';
import 'ai_cloud_audio_invocation_service.dart';
import 'ai_credential_vault.dart';
import 'ai_http_transport.dart';
import 'ai_model_gateway.dart';
import 'ai_openai_responses_audio_adapter.dart';
import 'ai_runtime_access_coordinator.dart';
import 'ai_task_model_resolver.dart';
import 'ai_token_budget_policy.dart';

class AiCloudAudioAppRuntimeException implements Exception {
  const AiCloudAudioAppRuntimeException(this.code);

  final String code;

  @override
  String toString() => 'AiCloudAudioAppRuntimeException($code)';
}

/// Cloud audio composition over the existing app-wide access gate,
/// resolver, secure Vault, provider consent repository and unified Gateway.
class AiCloudAudioAppRuntime {
  AiCloudAudioAppRuntime._({
    required AiCloudAudioInvocationService invocation,
    required AiHttpTransport transport,
    required bool ownsTransport,
  })  : _invocation = invocation,
        _transport = transport,
        _ownsTransport = ownsTransport;

  final AiCloudAudioInvocationService _invocation;
  final AiHttpTransport _transport;
  final bool _ownsTransport;

  static Future<AiCloudAudioAppRuntime> create({
    required AiRuntimeAccessCoordinator accessCoordinator,
    AiModelConfigRepository? repository,
    AiCloudReasoningConsentRepository? consentRepository,
    AiCredentialVault? credentialVault,
    AiHttpTransport? transport,
  }) async {
    await accessCoordinator.synchronize();
    if (!accessCoordinator.canUseCloudAi) {
      throw const AiCloudAudioAppRuntimeException(
        'AI_CLOUD_ACCESS_UNAVAILABLE',
      );
    }

    final configRepository = repository ?? AiModelConfigRepository();
    final AiCredentialVault vault;
    try {
      // The existing ai_access + AI preference gate is checked before
      // constructing platform secure storage or reading credentials.
      vault = credentialVault ?? AiCredentialVault();
    } on AiCredentialVaultException catch (error) {
      throw AiCloudAudioAppRuntimeException(error.code);
    } on Object {
      throw const AiCloudAudioAppRuntimeException(
        'AI_CREDENTIAL_VAULT_UNAVAILABLE',
      );
    }

    final resolver = AiTaskModelResolver(
      repository: configRepository,
      credentialVault: vault,
    );
    final httpTransport = transport ?? AiHttpTransport();
    final ownsTransport = transport == null;
    final consentStore =
        consentRepository ?? AiCloudReasoningConsentRepository();
    try {
      final adapter = AiOpenAiResponsesAudioAdapter(
        transport: httpTransport,
        loadConsent: consentStore.loadForProvider,
      );
      final gateway = AiModelGateway(
        accessCoordinator: accessCoordinator,
        taskModelResolver: resolver,
        credentialVault: vault,
        adapterRegistry: AiModelTaskAdapterRegistry([adapter]),
        tokenBudgetEvidenceProvider: adapter,
        tokenBudgetPolicy: const AiTokenBudgetPolicy(),
      );
      return AiCloudAudioAppRuntime._(
        invocation: AiCloudAudioInvocationService.fromDependencies(
          taskModelResolver: resolver,
          loadConsent: consentStore.loadForProvider,
          gateway: gateway,
        ),
        transport: httpTransport,
        ownsTransport: ownsTransport,
      );
    } on Object {
      if (ownsTransport) httpTransport.close();
      rethrow;
    }
  }

  Future<AiCloudAudioResponse> dispatchAudio(
    AiCloudAudioRequest request,
  ) =>
      _invocation.dispatchAudio(request);

  void dispose() {
    if (_ownsTransport) _transport.close();
  }
}
