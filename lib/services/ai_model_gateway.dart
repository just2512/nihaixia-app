import '../models/ai_model_config.dart';
import 'ai_credential_vault.dart';
import 'ai_runtime_access_coordinator.dart';
import 'entitlement_service.dart';
import 'ai_task_model_resolver.dart';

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
  })  : _accessCoordinator = accessCoordinator,
        _taskModelResolver = taskModelResolver,
        _credentialVault = credentialVault,
        _adapterRegistry = adapterRegistry;

  final AiRuntimeAccessCoordinator _accessCoordinator;
  final AiTaskModelResolver _taskModelResolver;
  final AiCredentialVault _credentialVault;
  final AiModelTaskAdapterRegistry _adapterRegistry;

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

    if (resolved.deterministicUnconfigured) {
      throw const AiModelGatewayException(
        'AI_TASK_REMAINS_DETERMINISTIC_UNCONFIGURED',
      );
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

    String? credential;
    if (resolved.provider != null) {
      final reference = resolved.credentialRef;
      if (reference == null || reference.isEmpty) {
        throw const AiModelGatewayException('AI_CREDENTIAL_MISSING');
      }
      try {
        credential = await _credentialVault.readCredential(reference);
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

    // Re-check after all asynchronous resolution and Vault work. Cloud
    // requests must not depend on Native acknowledgement; Local requests must.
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
