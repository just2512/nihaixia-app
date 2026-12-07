import '../data/ai_cloud_reasoning_consent_repository.dart';
import '../data/ai_model_config_repository.dart';
import '../models/ai_cloud_image_request.dart';
import 'ai_cloud_image_invocation_service.dart';
import 'ai_credential_vault.dart';
import 'ai_http_transport.dart';
import 'ai_model_gateway.dart';
import 'ai_openai_responses_image_adapter.dart';
import 'ai_runtime_access_coordinator.dart';
import 'ai_task_model_resolver.dart';
import 'ai_token_budget_policy.dart';

class AiCloudImageAppRuntimeException implements Exception {
  const AiCloudImageAppRuntimeException(this.code);

  final String code;

  @override
  String toString() => 'AiCloudImageAppRuntimeException($code)';
}

/// Cloud image composition over the existing app-wide access gate,
/// resolver, secure Vault, provider consent repository and unified Gateway.
class AiCloudImageAppRuntime {
  AiCloudImageAppRuntime._({
    required AiCloudImageInvocationService invocation,
    required AiHttpTransport transport,
    required bool ownsTransport,
  })  : _invocation = invocation,
        _transport = transport,
        _ownsTransport = ownsTransport;

  final AiCloudImageInvocationService _invocation;
  final AiHttpTransport _transport;
  final bool _ownsTransport;

  static Future<AiCloudImageAppRuntime> create({
    required AiRuntimeAccessCoordinator accessCoordinator,
    AiModelConfigRepository? repository,
    AiCloudReasoningConsentRepository? consentRepository,
    AiCredentialVault? credentialVault,
    AiHttpTransport? transport,
  }) async {
    await accessCoordinator.synchronize();
    if (!accessCoordinator.canUseCloudAi) {
      throw const AiCloudImageAppRuntimeException(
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
      throw AiCloudImageAppRuntimeException(error.code);
    } on Object {
      throw const AiCloudImageAppRuntimeException(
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
      final adapter = AiOpenAiResponsesImageAdapter(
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
      return AiCloudImageAppRuntime._(
        invocation: AiCloudImageInvocationService.fromDependencies(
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

  Future<AiCloudImageResponse> dispatchImage(
    AiCloudImageRequest request,
  ) =>
      _invocation.dispatchImage(request);

  void dispose() {
    if (_ownsTransport) _transport.close();
  }
}
