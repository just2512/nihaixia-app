import '../models/ai_model_config.dart';
import 'ai_credential_vault.dart';
import 'ai_runtime_access_coordinator.dart';
import 'entitlement_service.dart';
import 'ai_task_model_resolver.dart';
import 'ai_token_budget_policy.dart';

/// One task adapter registered for an exact runtime/protocol contract.
///
/// Stage 2 defines this boundary but intentionally registers no provider
/// adapter. Provider-specific JSON, SSE, and real network calls belong to
/// Stage 3 and later.
abstract interface class AiModelTaskAdapter {
  String get adapterId;
  String get protocolId;
  Set<AiTaskKind> get supportedTasks;

  Future<Object?> invoke({
    required AiResolvedTaskModel model,
    required Object request,
    String? credential,
  });
}

/// Exact token-budget evidence supplied by a model-specific tokenizer,
/// Provider preflight endpoint, or selected Local Runtime.
///
/// The provider receives the same request and short-lived credential that will
/// be dispatched. It must not log or retain request contents or credentials.
class AiTokenBudgetPreflight {
  const AiTokenBudgetPreflight({
    required this.evidence,
    required this.protocolOverheadTokens,
  });

  const AiTokenBudgetPreflight.unknown()
      : evidence = null,
        protocolOverheadTokens = null;

  final AiTokenCountEvidence? evidence;
  final int? protocolOverheadTokens;
}

/// Sanitized, stable failure emitted by an exact token-preflight provider.
/// Implementations must expose only a non-sensitive machine-readable code.
abstract interface class AiTokenBudgetPreflightFailure implements Exception {
  String get code;
}

abstract interface class AiTokenBudgetEvidenceProvider {
  Future<AiTokenBudgetPreflight> preflight({
    required AiResolvedTaskModel model,
    required Object request,
    String? credential,
  });
}

class AiModelTaskAdapterRegistry {
  AiModelTaskAdapterRegistry(Iterable<AiModelTaskAdapter> adapters)
      : _adapters = List<AiModelTaskAdapter>.unmodifiable(adapters);

  final List<AiModelTaskAdapter> _adapters;

  AiModelTaskAdapter? find(AiResolvedTaskModel model) {
    final matches = _adapters.where((adapter) {
      return adapter.adapterId == model.adapterId &&
          adapter.protocolId == model.protocolId &&
          adapter.supportedTasks.contains(model.requestedTaskKind);
    }).toList(growable: false);

    if (matches.length > 1) {
      throw const AiModelGatewayException('AI_ADAPTER_REGISTRY_AMBIGUOUS');
    }
    return matches.isEmpty ? null : matches.single;
  }
}

/// Stable, non-sensitive errors at the unified model-call boundary.
class AiModelGatewayException implements Exception {
  const AiModelGatewayException(this.code);

  final String code;

  @override
  String toString() => 'AiModelGatewayException($code)';
}

/// The only allowed model dispatch boundary for local and cloud task adapters.
///
/// Every invocation checks the latest coordinator snapshot, resolves the
/// current task selection again, requires an exact registered adapter, and
/// reads a cloud secret only immediately before invoking that adapter.
class AiModelGateway {
  AiModelGateway({
    required AiRuntimeAccessCoordinator accessCoordinator,
    required AiTaskModelResolver taskModelResolver,
    required AiCredentialVault credentialVault,
    required AiModelTaskAdapterRegistry adapterRegistry,
    AiTokenBudgetEvidenceProvider? tokenBudgetEvidenceProvider,
    AiTokenBudgetPolicy tokenBudgetPolicy = const AiTokenBudgetPolicy(),
  })  : _accessCoordinator = accessCoordinator,
        _taskModelResolver = taskModelResolver,
        _credentialVault = credentialVault,
        _adapterRegistry = adapterRegistry,
        _tokenBudgetEvidenceProvider = tokenBudgetEvidenceProvider,
        _tokenBudgetPolicy = tokenBudgetPolicy;

  final AiRuntimeAccessCoordinator _accessCoordinator;
  final AiTaskModelResolver _taskModelResolver;
  final AiCredentialVault _credentialVault;
  final AiModelTaskAdapterRegistry _adapterRegistry;
  final AiTokenBudgetEvidenceProvider? _tokenBudgetEvidenceProvider;
  final AiTokenBudgetPolicy _tokenBudgetPolicy;

  Future<Object?> invoke({
    required AiTaskKind taskKind,
    required Object request,
    String? expectedProviderId,
    String? expectedModelConfigId,
  }) async {
    await _accessCoordinator.synchronize();
    _requireCloudAccess();

    final AiResolvedTaskModel resolved;
    try {
      resolved = await _taskModelResolver.resolve(taskKind);
    } on AiTaskModelResolutionException catch (error) {
      throw AiModelGatewayException(error.code);
    }

    // Bind provider-scoped consent and prompt assembly to the exact selection
    // resolved for this call. A settings change between prompt creation and
    // Gateway dispatch must not silently send the same data to another vendor.
    if (expectedProviderId != null &&
        (expectedProviderId.trim().isEmpty ||
            resolved.provider?.providerId != expectedProviderId)) {
      throw const AiModelGatewayException(
        'AI_PROVIDER_SELECTION_CHANGED',
      );
    }
    if (expectedModelConfigId != null &&
        (expectedModelConfigId.trim().isEmpty ||
            resolved.modelConfig?.modelConfigId != expectedModelConfigId)) {
      throw const AiModelGatewayException(
        'AI_MODEL_SELECTION_CHANGED',
      );
    }

    if (resolved.deterministicUnconfigured) {
      throw const AiModelGatewayException(
        'AI_TASK_REMAINS_DETERMINISTIC_UNCONFIGURED',
      );
    }

    final requiresNativeGate =
        resolved.modelConfig?.runtimeKind == AiRuntimeKind.local;
    if (requiresNativeGate) {
      _requireNativeAccess();
    }

    final AiModelTaskAdapter? adapter;
    try {
      adapter = _adapterRegistry.find(resolved);
    } on AiModelGatewayException {
      rethrow;
    } on Object {
      throw const AiModelGatewayException('AI_ADAPTER_REGISTRY_INVALID');
    }
    if (adapter == null) {
      throw const AiModelGatewayException('AI_ADAPTER_NOT_REGISTERED');
    }

    // Generative calls must have a model-bound token counter before touching
    // the secret or dispatching. Unknown budgets are not treated as zero.
    if (taskKind.isGenerative && _tokenBudgetEvidenceProvider == null) {
      throw const AiModelGatewayException('TOKEN_BUDGET_UNKNOWN');
    }

    String? credential;
    if (resolved.provider != null) {
      final reference = resolved.credentialRef;
      if (reference == null || reference.isEmpty) {
        throw const AiModelGatewayException('AI_CREDENTIAL_MISSING');
      }
      credential = await _readCredential(reference);
    }

    if (taskKind.isGenerative) {
      final model = resolved.modelConfig;
      final evidenceProvider = _tokenBudgetEvidenceProvider;
      if (model == null || evidenceProvider == null) {
        throw const AiModelGatewayException('TOKEN_BUDGET_UNKNOWN');
      }

      final AiTokenBudgetPreflight preflight;
      try {
        preflight = await evidenceProvider.preflight(
          model: resolved,
          request: request,
          credential: credential,
        );
      } on AiModelGatewayException {
        // Preserve an already-sanitized Gateway rejection.
        rethrow;
      } on AiTokenBudgetPreflightFailure catch (error) {
        // Preserve only the adapter's stable code. Never expose provider body,
        // headers, credentials or exception text through the Gateway boundary.
        throw AiModelGatewayException(error.code);
      } on Object {
        throw const AiModelGatewayException('TOKEN_BUDGET_UNKNOWN');
      }

      final AiTokenBudgetDecision decision;
      try {
        decision = _tokenBudgetPolicy.evaluate(
          model: model,
          tokenEvidence: preflight.evidence,
          protocolOverheadTokens: preflight.protocolOverheadTokens,
        );
      } on Object {
        throw const AiModelGatewayException('TOKEN_BUDGET_UNKNOWN');
      }
      if (!decision.canDispatch) {
        throw AiModelGatewayException(
          decision.errorCode ?? 'TOKEN_BUDGET_UNKNOWN',
        );
      }
    }

    // The Vault can replace a secret behind the same opaque reference. Re-read
    // it after async token preflight so a rotation during that wait cannot
    // dispatch with the stale call-start secret. Secret values are compared
    // only in memory and never included in errors or diagnostics.
    if (resolved.provider != null) {
      final reference = resolved.credentialRef;
      if (reference == null || reference.isEmpty) {
        throw const AiModelGatewayException('AI_CREDENTIAL_MISSING');
      }
      final latestCredential = await _readCredential(reference);
      if (latestCredential != credential) {
        throw const AiModelGatewayException('AI_CREDENTIAL_CHANGED');
      }
      credential = latestCredential;
    }

    // Vault reads and token preflight are asynchronous. Re-resolve the complete
    // task selection immediately before dispatch so a Provider/Model/asset edit
    // during either operation cannot send this request with a stale route or
    // with a token budget measured against an obsolete model configuration.
    final AiResolvedTaskModel latestResolved;
    try {
      latestResolved = await _taskModelResolver.resolve(taskKind);
    } on AiTaskModelResolutionException catch (error) {
      throw AiModelGatewayException(error.code);
    }
    _requireSelectionUnchanged(resolved, latestResolved);

    // Re-check after all asynchronous resolution, Vault and token preflight
    // work. Cloud requests must not depend on Native acknowledgement; Local
    // requests must. A settings/entitlement change during preflight fails closed.
    if (requiresNativeGate) {
      _requireNativeAccess();
    } else {
      _requireCloudAccess();
    }

    // No credential is stored on this Gateway, adapter, registry, or resolved
    // model object. It exists only as a call argument for this invocation.
    return adapter.invoke(
      model: resolved,
      request: request,
      credential: credential,
    );
  }

  Future<String> _readCredential(String reference) async {
    try {
      return await _credentialVault.readCredential(reference);
    } on AiCredentialVaultInvalidReferenceException {
      throw const AiModelGatewayException(
        'AI_CREDENTIAL_REFERENCE_INVALID',
      );
    } on AiCredentialVaultUnknownReferenceException {
      throw const AiModelGatewayException('AI_CREDENTIAL_MISSING');
    } on Object {
      throw const AiModelGatewayException('AI_CREDENTIAL_UNAVAILABLE');
    }
  }

  void _requireSelectionUnchanged(    AiResolvedTaskModel original,
    AiResolvedTaskModel current,
  ) {
    if (original.provider?.providerId != current.provider?.providerId ||
        original.credentialRef != current.credentialRef ||
        !_sameDatabaseRow(
          original.provider?.toDatabaseRow(),
          current.provider?.toDatabaseRow(),
        )) {
      throw const AiModelGatewayException('AI_PROVIDER_SELECTION_CHANGED');
    }
    if (original.requestedTaskKind != current.requestedTaskKind ||
        original.selectionMode != current.selectionMode ||
        original.adapterId != current.adapterId ||
        original.protocolId != current.protocolId ||
        !_sameDatabaseRow(
          original.modelConfig?.toDatabaseRow(),
          current.modelConfig?.toDatabaseRow(),
        ) ||
        !_sameDatabaseRow(
          original.localAsset?.toDatabaseRow(),
          current.localAsset?.toDatabaseRow(),
        )) {
      throw const AiModelGatewayException('AI_MODEL_SELECTION_CHANGED');
    }
  }

  bool _sameDatabaseRow(
    Map<String, Object?>? original,
    Map<String, Object?>? current,
  ) {
    if (identical(original, current)) return true;
    if (original == null || current == null ||
        original.length != current.length) {
      return false;
    }
    for (final entry in original.entries) {
      if (!current.containsKey(entry.key) ||
          current[entry.key] != entry.value) {
        return false;
      }
    }
    return true;
  }

  void _requireCloudAccess() {
    final snapshot = _accessCoordinator.snapshot;
    if (!snapshot.aiEnabled) {
      throw const AiModelGatewayException('AI_DISABLED');
    }
    if (snapshot.entitlementStatus != EntitlementServiceStatus.active) {
      if (snapshot.entitlementStatus == EntitlementServiceStatus.checking ||
          snapshot.entitlementStatus ==
              EntitlementServiceStatus.temporarilyUnavailable) {
        throw const AiModelGatewayException('AI_ENTITLEMENT_UNKNOWN');
      }
      throw const AiModelGatewayException('AI_ACCESS_DENIED');
    }
    if (!snapshot.aiAccessGranted) {
      throw const AiModelGatewayException('AI_ACCESS_DENIED');
    }
    if (!_accessCoordinator.canUseCloudAi) {
      throw const AiModelGatewayException('AI_ENTITLEMENT_UNKNOWN');
    }
  }

  void _requireNativeAccess() {
    _requireCloudAccess();
    final snapshot = _accessCoordinator.snapshot;
    if (snapshot.nativeEnabled != true) {
      throw const AiModelGatewayException('AI_NATIVE_GATE_NOT_CONFIRMED');
    }
    if (!_accessCoordinator.canUseAi) {
      throw const AiModelGatewayException('AI_ACCESS_DENIED');
    }
  }
}
