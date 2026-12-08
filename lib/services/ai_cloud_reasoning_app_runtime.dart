import '../data/ai_cloud_reasoning_consent_repository.dart';
import '../data/ai_model_config_repository.dart';
import '../models/ai_model_config.dart';
import '../models/ai_task_model_selection.dart';
import '../models/reasoning_request.dart';
import '../models/session_state_snapshot.dart';
import 'ai_cloud_reasoning_dispatcher.dart';
import 'ai_cloud_reasoning_invocation_service.dart';
import 'ai_credential_vault.dart';
import 'ai_http_transport.dart';
import 'ai_model_gateway.dart';
import 'ai_openai_chat_completions_adapter.dart';
import 'ai_openai_responses_adapter.dart';
import 'ai_runtime_access_coordinator.dart';
import 'ai_task_model_resolver.dart';
import 'ai_token_budget_policy.dart';
import 'assistant_knowledge_context.dart';

/// Stable failure from the explicit Cloud text-runtime composition boundary.
class AiCloudReasoningAppRuntimeException implements Exception {
  const AiCloudReasoningAppRuntimeException(this.code);

  final String code;

  @override
  String toString() => 'AiCloudReasoningAppRuntimeException($code)';
}

/// Production composition for the existing, provider-neutral Cloud reasoning
/// invocation contract. It adds no entitlement, consent, credential or routing
/// subsystem: the existing Coordinator, Vault, consent repository and Gateway
/// remain authoritative.
class AiCloudReasoningAppRuntime {
  AiCloudReasoningAppRuntime._({
    required AiCloudReasoningInvocationService invocation,
    required AiHttpTransport transport,
    required bool ownsTransport,
  })  : _invocation = invocation,
        _transport = transport,
        _ownsTransport = ownsTransport;

  final AiCloudReasoningInvocationService _invocation;
  final AiHttpTransport _transport;
  final bool _ownsTransport;

  /// Resolves the persisted text task and creates a Cloud runtime only when an
  /// explicit Cloud selection exists.
  ///
  /// Returns null when no text task is configured or the user's explicit
  /// selection is Local, leaving the existing deterministic/Local path to its
  /// caller. Malformed selections, invalid Cloud configuration, missing
  /// entitlement, disabled AI or credential/consent failures are errors and
  /// must not trigger a Local or alternate-Provider fallback.
  ///
  /// The caller must invoke this only after routing the current text task to
  /// Cloud. This factory rechecks the same process-wide ai_access + AI-switch
  /// coordinator before touching the repository or Credential Vault.
  static Future<AiCloudReasoningAppRuntime?> createIfCloudConfigured({
    required AiRuntimeAccessCoordinator accessCoordinator,
    AiModelConfigRepository? repository,
    AiCloudReasoningConsentRepository? consentRepository,
    AiCredentialVault? credentialVault,
    AiHttpTransport? transport,
  }) async {
    await accessCoordinator.synchronize();
    if (!accessCoordinator.canUseCloudAi) {
      throw const AiCloudReasoningAppRuntimeException(
        'AI_CLOUD_ACCESS_UNAVAILABLE',
      );
    }

    final configRepository = repository ?? AiModelConfigRepository();
    final AiCredentialVault vault;
    try {
      // Construct platform secure storage only after the existing access gate
      // has acknowledged active entitlement and the user's AI preference.
      vault = credentialVault ?? AiCredentialVault();
    } on AiCredentialVaultException catch (error) {
      throw AiCloudReasoningAppRuntimeException(error.code);
    } on Object {
      throw const AiCloudReasoningAppRuntimeException(
        'AI_CREDENTIAL_VAULT_UNAVAILABLE',
      );
    }

    final resolver = AiTaskModelResolver(
      repository: configRepository,
      credentialVault: vault,
    );
    final AiResolvedTaskModel? selected;
    try {
      selected = await resolver.resolveIfConfigured(AiTaskKind.textReasoning);
    } on AiTaskModelResolutionException catch (error) {
      throw AiCloudReasoningAppRuntimeException(error.code);
    } on Object {
      throw const AiCloudReasoningAppRuntimeException(
        'AI_CLOUD_TEXT_SELECTION_UNAVAILABLE',
      );
    }

    if (selected == null ||
        selected.selectionMode ==
            AiTaskModelSelectionMode.deterministicUnconfigured) {
      return null;
    }
    final model = selected.modelConfig;
    if (model == null || model.taskKind != AiTaskKind.textReasoning) {
      throw const AiCloudReasoningAppRuntimeException(
        'AI_CLOUD_TEXT_MODEL_CONFIG_INVALID',
      );
    }
    if (model.runtimeKind == AiRuntimeKind.local) {
      // Explicit Local selection is not permission to route through Cloud.
      return null;
    }
    if (model.runtimeKind != AiRuntimeKind.cloud || selected.provider == null) {
      throw const AiCloudReasoningAppRuntimeException(
        'AI_CLOUD_TEXT_PROVIDER_SELECTION_INVALID',
      );
    }

    final httpTransport = transport ?? AiHttpTransport();
    final ownsTransport = transport == null;
    final consentStore =
        consentRepository ?? AiCloudReasoningConsentRepository();
    try {
      final responsesAdapter = AiOpenAiResponsesAdapter(
        transport: httpTransport,
        loadConsent: consentStore.loadForProvider,
      );
      final chatCompletionsAdapter = AiOpenAiChatCompletionsAdapter(
        transport: httpTransport,
      );

      // Only bind the Responses preflight when it matches the persisted
      // selection. Other protocols have no exact token-count contract yet and
      // must remain TOKEN_BUDGET_UNKNOWN without invoking the wrong adapter.
      final hasMatchingResponsesPreflight =
          selected.adapterId == responsesAdapter.adapterId &&
          selected.protocolId == responsesAdapter.protocolId;
      final gateway = AiModelGateway(
        accessCoordinator: accessCoordinator,
        taskModelResolver: resolver,
        credentialVault: vault,
        adapterRegistry: AiModelTaskAdapterRegistry([
          chatCompletionsAdapter,
          responsesAdapter,
        ]),
        tokenBudgetEvidenceProvider:
            hasMatchingResponsesPreflight ? responsesAdapter : null,
        tokenBudgetPolicy: const AiTokenBudgetPolicy(),
      );
      final dispatcher = AiCloudReasoningDispatcher.fromGateway(gateway);
      final invocation = AiCloudReasoningInvocationService.fromDependencies(
        taskModelResolver: resolver,
        loadConsent: consentStore.loadForProvider,
        dispatcher: dispatcher,
      );
      return AiCloudReasoningAppRuntime._(
        invocation: invocation,
        transport: httpTransport,
        ownsTransport: ownsTransport,
      );
    } on Object {
      if (ownsTransport) httpTransport.close();
      rethrow;
    }
  }

  /// Sends one explicit text-only Cloud turn. The invocation service re-resolves
  /// the current Provider/Model, validates persisted Provider-bound consent,
  /// and passes only the matching request to the single Gateway.
  Future<AiCloudReasoningDispatchResult> dispatchText({
    required ReasoningRequest reasoningRequest,
    required AssistantKnowledgeContextResult knowledge,
    required String roleContext,
    required SessionStateSnapshot? sessionState,
  }) =>
      _invocation.dispatchText(
        reasoningRequest: reasoningRequest,
        knowledge: knowledge,
        roleContext: roleContext,
        sessionState: sessionState,
      );

  void dispose() {
    if (_ownsTransport) _transport.close();
  }
}
