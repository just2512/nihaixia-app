import '../data/ai_model_config_repository.dart';
import '../models/ai_local_model_asset.dart';
import '../models/ai_model_config.dart';
import '../models/ai_provider_config.dart';
import '../models/ai_task_model_selection.dart';
import 'ai_credential_vault.dart';

/// Stable, non-sensitive configuration failures returned by the task resolver.
class AiTaskModelResolutionException implements Exception {
  const AiTaskModelResolutionException(this.code);

  final String code;

  @override
  String toString() => 'AiTaskModelResolutionException($code)';
}

/// The result of resolving one task at call time.
///
/// [requestedTaskKind] is the task requested by the caller. For an explicit
/// configuration it equals [modelConfig.taskKind]. For an explicit
/// image/audio inheritance it remains image/audio while [modelConfig] is the
/// selected text_reasoning model. No capability is inferred from model names.
class AiResolvedTaskModel {
  const AiResolvedTaskModel({
    required this.requestedTaskKind,
    required this.selectionMode,
    this.modelConfig,
    this.provider,
    this.localAsset,
    this.credentialRef,
  });

  final AiTaskKind requestedTaskKind;
  final AiTaskModelSelectionMode selectionMode;
  final AiModelConfig? modelConfig;
  final AiProviderConfig? provider;
  final AiLocalModelAsset? localAsset;

  /// An opaque vault reference only. The secret itself is never retained here.
  final String? credentialRef;

  bool get deterministicUnconfigured => modelConfig == null;

  String get adapterId =>
      provider?.protocolAdapterId ?? localAsset?.runtimeAdapterId ?? '';

  String get protocolId =>
      provider != null
          ? modelConfig?.apiProtocolId ?? ''
          : localAsset?.modelFormat ?? '';
}

/// Re-resolves the user's task selection and validates every referenced object
/// before a request may be dispatched. It does not probe a provider or runtime.
class AiTaskModelResolver {
  AiTaskModelResolver({
    required AiModelConfigRepository repository,
    required AiCredentialVault credentialVault,
    AiTaskModelSelection? taskSelectionOverride,
  })  : _repository = repository,
        _credentialVault = credentialVault,
        _taskSelectionOverride = taskSelectionOverride;

  final AiModelConfigRepository _repository;
  final AiCredentialVault _credentialVault;
  final AiTaskModelSelection? _taskSelectionOverride;

  Future<AiResolvedTaskModel> resolve(
    AiTaskKind requestedTaskKind,
  ) async {
    final selection = await _readSelection(requestedTaskKind);
    if (selection == null) {
      // An absent retrieval-task selection preserves the existing deterministic
      // retrieval/ranking path. Generative tasks never silently inherit.
      if (_canRemainDeterministic(requestedTaskKind)) {
        return AiResolvedTaskModel(
          requestedTaskKind: requestedTaskKind,
          selectionMode: AiTaskModelSelectionMode.deterministicUnconfigured,
        );
      }
      throw const AiTaskModelResolutionException('AI_MODEL_NOT_CONFIGURED');
    }
    return _resolveSelection(requestedTaskKind, selection);
  }

  /// Resolves an explicitly configured task selection, or returns null only
  /// when no selection row exists.
  ///
  /// This is the routing probe for callers that preserve a legacy runtime when
  /// the user has not configured TaskSelection. A malformed, unavailable,
  /// disabled, or otherwise invalid explicit selection still throws the same
  /// stable error as [resolve]; it must never be mistaken for "unconfigured"
  /// and must not trigger an automatic Local/Cloud fallback.
  Future<AiTaskModelSelection?> _selectionFor(AiTaskKind taskKind) async {
    final override = _taskSelectionOverride;
    if (override != null && override.taskKind == taskKind) {
      return override;
    }

    // Knowledge vectors are App-owned Local EmbeddingGemma 2; a legacy
    // persisted Cloud Embedding/Reranker selection must never override that
    // fixed path or replace the deterministic evidence ranker.
    // Knowledge retrieval is App-owned: production injects its fixed Local
    // EmbeddingGemma 2 selection through the override above. Never resolve a
    // persisted Embedding or Reranker task row into another model/runtime.
    if (taskKind == AiTaskKind.reranking) {
      return null;
    }
    if (taskKind == AiTaskKind.embedding) {
      final legacySelection =
          await _repository.getTaskSelection(AiTaskKind.embedding);
      if (legacySelection?.selectionMode !=
          AiTaskModelSelectionMode.explicit) {
        return null;
      }
      final modelId = legacySelection!.modelConfigId;
      final model = modelId == null || modelId.trim().isEmpty
          ? null
          : await _repository.getModelConfig(modelId);
      // Keep the established explicit Local asset path and its fail-closed
      // validation. Ignore Cloud Embedding records; App production injects
      // its pinned EmbeddingGemma 2 override before reaching this branch.
      if (model != null && model.runtimeKind == AiRuntimeKind.cloud) {
        return null;
      }
      return legacySelection;
    }

    // Text, image and audio share exactly one primary model in both runtimes.
    // A stale per-modality row cannot become a second model. If there is no
    // explicitly selected primary text model, media resolution stays absent.
    if (taskKind == AiTaskKind.imageUnderstanding ||
        taskKind == AiTaskKind.audioUnderstanding) {
      final textSelection =
          await _repository.getTaskSelection(AiTaskKind.textReasoning);
      if (textSelection?.selectionMode ==
          AiTaskModelSelectionMode.explicit) {
        return AiTaskModelSelection(
          taskKind: taskKind,
          selectionMode: AiTaskModelSelectionMode.inheritTextReasoning,
        );
      }
      // Preserve an explicit historical inherit marker only to fail closed
      // when the primary model is missing; ignore stale per-modality model IDs.
      final legacySelection = await _repository.getTaskSelection(taskKind);
      return legacySelection?.selectionMode ==
              AiTaskModelSelectionMode.inheritTextReasoning
          ? legacySelection
          : null;
    }

    return _repository.getTaskSelection(taskKind);
  }

  Future<AiResolvedTaskModel?> resolveIfConfigured(
    AiTaskKind requestedTaskKind,
  ) async {
    final selection = await _readSelection(requestedTaskKind);
    if (selection == null) return null;
    return _resolveSelection(requestedTaskKind, selection);
  }

  Future<AiTaskModelSelection?> _readSelection(
    AiTaskKind requestedTaskKind, {
    String unavailableCode = 'AI_TASK_SELECTION_UNAVAILABLE',
  }) async {
    try {
      return await _selectionFor(requestedTaskKind);
    } on Object {
      throw AiTaskModelResolutionException(unavailableCode);
    }
  }

  Future<AiResolvedTaskModel> _resolveSelection(
    AiTaskKind requestedTaskKind,
    AiTaskModelSelection selection,
  ) async {
    if (selection.taskKind != requestedTaskKind) {
      throw const AiTaskModelResolutionException(
        'AI_TASK_SELECTION_KIND_MISMATCH',
      );
    }

    switch (selection.selectionMode) {
      case AiTaskModelSelectionMode.explicit:
        return _resolveModel(
          requestedTaskKind: requestedTaskKind,
          modelConfigId: selection.modelConfigId,
          selectionMode: selection.selectionMode,
          expectedModelTaskKind: requestedTaskKind,
        );
      case AiTaskModelSelectionMode.inheritTextReasoning:
        if (requestedTaskKind != AiTaskKind.imageUnderstanding &&
            requestedTaskKind != AiTaskKind.audioUnderstanding) {
          throw const AiTaskModelResolutionException(
            'AI_TASK_CANNOT_INHERIT_TEXT_REASONING',
          );
        }
        final textSelection = await _readSelection(
          AiTaskKind.textReasoning,
          unavailableCode: 'AI_TEXT_REASONING_SELECTION_UNAVAILABLE',
        );
        if (textSelection == null ||
            textSelection.selectionMode !=
                AiTaskModelSelectionMode.explicit) {
          throw const AiTaskModelResolutionException(
            'AI_MODEL_NOT_CONFIGURED',
          );
        }
        return _resolveModel(
          requestedTaskKind: requestedTaskKind,
          modelConfigId: textSelection.modelConfigId,
          selectionMode: selection.selectionMode,
          expectedModelTaskKind: AiTaskKind.textReasoning,
        );
      case AiTaskModelSelectionMode.deterministicUnconfigured:
        if (!_canRemainDeterministic(requestedTaskKind)) {
          throw const AiTaskModelResolutionException(
            'AI_TASK_CANNOT_USE_DETERMINISTIC_UNCONFIGURED',
          );
        }
        return AiResolvedTaskModel(
          requestedTaskKind: requestedTaskKind,
          selectionMode: selection.selectionMode,
        );
    }
  }

  Future<AiResolvedTaskModel> _resolveModel({
    required AiTaskKind requestedTaskKind,
    required String? modelConfigId,
    required AiTaskModelSelectionMode selectionMode,
    required AiTaskKind expectedModelTaskKind,
  }) async {
    if (modelConfigId == null || modelConfigId.trim().isEmpty) {
      throw const AiTaskModelResolutionException(
        'AI_EXPLICIT_SELECTION_REQUIRES_MODEL',
      );
    }

    final AiModelConfig? model;
    try {
      model = await _repository.getModelConfig(modelConfigId);
    } on Object {
      throw const AiTaskModelResolutionException(
        'AI_MODEL_CONFIG_INVALID',
      );
    }
    if (model == null) {
      throw const AiTaskModelResolutionException(
        'AI_MODEL_CONFIG_NOT_FOUND',
      );
    }
    if (model.taskKind != expectedModelTaskKind) {
      throw const AiTaskModelResolutionException(
        'AI_MODEL_TASK_KIND_MISMATCH',
      );
    }
    if (!model.enabled) {
      throw const AiTaskModelResolutionException('AI_MODEL_DISABLED');
    }

    if (model.runtimeKind == AiRuntimeKind.cloud) {
      return _resolveCloudModel(
        requestedTaskKind: requestedTaskKind,
        selectionMode: selectionMode,
        model: model,
      );
    }
    return _resolveLocalModel(
      requestedTaskKind: requestedTaskKind,
      selectionMode: selectionMode,
      model: model,
    );
  }

  Future<AiResolvedTaskModel> _resolveCloudModel({
    required AiTaskKind requestedTaskKind,
    required AiTaskModelSelectionMode selectionMode,
    required AiModelConfig model,
  }) async {
    final providerId = model.providerId;
    if (providerId == null || providerId.trim().isEmpty) {
      throw const AiTaskModelResolutionException(
        'AI_PROVIDER_CONFIG_INVALID',
      );
    }

    final AiProviderConfig? provider;
    try {
      provider = await _repository.getProvider(providerId);
    } on Object {
      throw const AiTaskModelResolutionException(
        'AI_PROVIDER_CONFIG_INVALID',
      );
    }
    if (provider == null) {
      throw const AiTaskModelResolutionException(
        'AI_PROVIDER_CONFIG_NOT_FOUND',
      );
    }
    if (!provider.enabled) {
      throw const AiTaskModelResolutionException('AI_PROVIDER_DISABLED');
    }

    final reference = provider.credentialRef;
    if (reference == null || reference.trim().isEmpty) {
      throw const AiTaskModelResolutionException('AI_CREDENTIAL_MISSING');
    }

    try {
      if (!await _credentialVault.exists(reference)) {
        throw const AiTaskModelResolutionException(
          'AI_CREDENTIAL_MISSING',
        );
      }
    } on AiTaskModelResolutionException {
      rethrow;
    } on AiCredentialVaultInvalidReferenceException {
      throw const AiTaskModelResolutionException(
        'AI_CREDENTIAL_REFERENCE_INVALID',
      );
    } on AiCredentialVaultUnknownReferenceException {
      throw const AiTaskModelResolutionException(
        'AI_CREDENTIAL_MISSING',
      );
    } on Object {
      throw const AiTaskModelResolutionException(
        'AI_CREDENTIAL_UNAVAILABLE',
      );
    }

    return AiResolvedTaskModel(
      requestedTaskKind: requestedTaskKind,
      selectionMode: selectionMode,
      modelConfig: model,
      provider: provider,
      credentialRef: reference,
    );
  }

  Future<AiResolvedTaskModel> _resolveLocalModel({
    required AiTaskKind requestedTaskKind,
    required AiTaskModelSelectionMode selectionMode,
    required AiModelConfig model,
  }) async {
    final assetId = model.localAssetId;
    if (assetId == null || assetId.trim().isEmpty) {
      throw const AiTaskModelResolutionException(
        'AI_LOCAL_ASSET_MISSING',
      );
    }

    final AiLocalModelAsset? asset;
    try {
      asset = await _repository.getLocalAsset(assetId);
    } on Object {
      throw const AiTaskModelResolutionException(
        'AI_LOCAL_ASSET_INVALID',
      );
    }
    if (asset == null || asset.installStatus == 'missing') {
      throw const AiTaskModelResolutionException(
        'AI_LOCAL_ASSET_MISSING',
      );
    }
    if (asset.installStatus == 'invalid') {
      throw const AiTaskModelResolutionException(
        'AI_LOCAL_ASSET_INVALID',
      );
    }
    if (asset.installStatus != 'installed') {
      throw const AiTaskModelResolutionException(
        'AI_LOCAL_ASSET_STATUS_UNKNOWN',
      );
    }
    if (asset.taskKind != model.taskKind) {
      throw const AiTaskModelResolutionException(
        'AI_LOCAL_ASSET_TASK_KIND_MISMATCH',
      );
    }
    if (asset.modelIdentifier != model.modelIdentifier) {
      throw const AiTaskModelResolutionException(
        'AI_LOCAL_ASSET_MODEL_MISMATCH',
      );
    }
    if (model.modelFingerprint == null ||
        model.modelFingerprint!.toLowerCase() != asset.sha256.toLowerCase()) {
      throw const AiTaskModelResolutionException(
        'AI_LOCAL_ASSET_FINGERPRINT_MISMATCH',
      );
    }
    if (asset.modelRevision != model.modelRevision ||
        asset.tokenizerId != model.tokenizerId ||
        asset.tokenizerRevision != model.tokenizerRevision) {
      throw const AiTaskModelResolutionException(
        'AI_LOCAL_ASSET_REVISION_OR_TOKENIZER_MISMATCH',
      );
    }

    switch (model.taskKind) {
      case AiTaskKind.embedding:
        if (asset.maxInputTokens != model.maxInputTokens ||
            asset.embeddingDimension != model.embeddingDimension ||
            asset.embeddingNormalization != model.embeddingNormalization ||
            asset.maxBatchItems != model.maxBatchItems) {
          throw const AiTaskModelResolutionException(
            'AI_LOCAL_EMBEDDING_ASSET_METADATA_MISMATCH',
          );
        }
        break;
      case AiTaskKind.reranking:
        if (asset.maxInputTokens != model.maxInputTokens ||
            asset.maxCandidates != model.maxCandidates ||
            asset.outputProtocolId != model.outputProtocolId) {
          throw const AiTaskModelResolutionException(
            'AI_LOCAL_RERANKING_ASSET_METADATA_MISMATCH',
          );
        }
        break;
      case AiTaskKind.textReasoning:
      case AiTaskKind.imageUnderstanding:
      case AiTaskKind.audioUnderstanding:
        if (asset.contextWindowTokens != model.contextWindowTokens ||
            asset.maxOutputTokens != model.maxOutputTokens) {
          throw const AiTaskModelResolutionException(
            'AI_LOCAL_GENERATION_ASSET_METADATA_MISMATCH',
          );
        }
        break;
    }

    return AiResolvedTaskModel(
      requestedTaskKind: requestedTaskKind,
      selectionMode: selectionMode,
      modelConfig: model,
      localAsset: asset,
    );
  }

  bool _canRemainDeterministic(AiTaskKind taskKind) =>
      taskKind == AiTaskKind.embedding || taskKind == AiTaskKind.reranking;
}
