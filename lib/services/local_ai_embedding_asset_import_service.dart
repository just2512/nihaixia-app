import '../data/ai_model_config_repository.dart';
import '../models/ai_local_model_asset.dart';
import '../models/ai_model_config.dart';
import '../models/ai_task_model_selection.dart';
import 'local_ai_service.dart';

/// Provisions the one App-pinned EmbeddingGemma asset after ai_access is open.
/// Model bytes live in Android app-private storage; only verified metadata is
/// persisted in the existing model/asset tables.
class LocalAiEmbeddingAssetImportService {
  LocalAiEmbeddingAssetImportService({
    required AiModelConfigRepository repository,
    LocalAiService? localAiService,
  })  : _repository = repository,
        _localAiService = localAiService ?? LocalAiService();

  final AiModelConfigRepository _repository;
  final LocalAiService _localAiService;

  static const int embeddingGemmaMaxInputTokens = 512;
  static const String modelConfigId = 'model_embeddinggemma2_text_270m_8c9f652';

  /// Installs or reuses the pinned asset and binds it to the App's fixed
  /// Embedding task. No user model picker or task choice is involved.
  Future<AiLocalModelAsset> ensureConfigured() async {
    final payload = await _localAiService.ensureBundledEmbeddingModel();

    String requiredString(String key) {
      final value = payload[key];
      if (value is! String || value.trim().isEmpty) {
        throw StateError('AI_LOCAL_EMBEDDING_PROVISION_RESPONSE_INVALID_$key');
      }
      return value;
    }

    int requiredInt(String key) {
      final value = payload[key];
      if (value is! int || value <= 0) {
        throw StateError('AI_LOCAL_EMBEDDING_PROVISION_RESPONSE_INVALID_$key');
      }
      return value;
    }

    final asset = AiLocalModelAsset(
      localAssetId: requiredString('local_asset_id'),
      modelIdentifier: requiredString('model_identifier'),
      taskKind: AiTaskKind.fromKey(requiredString('task_kind')),
      assetSource: requiredString('asset_source'),
      runtimeAdapterId: requiredString('runtime_adapter_id'),
      modelFormat: requiredString('model_format'),
      privateRelativePath: requiredString('private_relative_path'),
      byteLength: requiredInt('byte_length'),
      sha256: requiredString('sha256'),
      manifestJson: requiredString('manifest_json'),
      installStatus: requiredString('install_status'),
      modelRevision: requiredString('model_revision'),
      tokenizerId: requiredString('tokenizer_id'),
      tokenizerRevision: requiredString('tokenizer_revision'),
      maxInputTokens: requiredInt('max_input_tokens'),
      embeddingDimension: requiredInt('embedding_dimension'),
      embeddingNormalization: requiredString('embedding_normalization'),
      maxBatchItems: requiredInt('max_batch_items'),
      licenseId: requiredString('license_id'),
      licenseUrl: requiredString('license_url'),
      notice: requiredString('notice'),
    );
    if (asset.localAssetId != 'embeddinggemma2_text_270m_8c9f652' ||
        asset.modelIdentifier !=
            'litert-community/embeddinggemma-2-text-270m-litert-lm' ||
        asset.taskKind != AiTaskKind.embedding ||
        asset.assetSource != 'user_import' ||
        requiredString('provisioning_source') != 'app_managed_download' ||
        asset.maxInputTokens != embeddingGemmaMaxInputTokens ||
        asset.embeddingDimension != 768 ||
        asset.embeddingNormalization != 'l2' ||
        asset.maxBatchItems != 1 ||
        asset.installStatus != 'installed' ||
        asset.sha256.toLowerCase() !=
            '2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb') {
      throw StateError('AI_LOCAL_EMBEDDING_PROVISION_IDENTITY_MISMATCH');
    }

    await _repository.saveLocalAsset(asset);
    final config = AiModelConfig(
      modelConfigId: modelConfigId,
      displayName: 'EmbeddingGemma 2 Text 270M',
      taskKind: AiTaskKind.embedding,
      runtimeKind: AiRuntimeKind.local,
      modelIdentifier: asset.modelIdentifier,
      localAssetId: asset.localAssetId,
      enabled: true,
      modelRevision: asset.modelRevision,
      modelFingerprint: asset.sha256,
      tokenizerId: asset.tokenizerId,
      tokenizerRevision: asset.tokenizerRevision,
      maxInputTokens: asset.maxInputTokens,
      embeddingDimension: asset.embeddingDimension,
      embeddingNormalization: asset.embeddingNormalization,
      maxBatchItems: asset.maxBatchItems,
    );
    final existingConfig = await _repository.getModelConfig(modelConfigId);
    if (existingConfig == null ||
        existingConfig.localAssetId != config.localAssetId ||
        existingConfig.modelFingerprint != config.modelFingerprint ||
        existingConfig.maxInputTokens != config.maxInputTokens ||
        existingConfig.embeddingDimension != config.embeddingDimension ||
        existingConfig.embeddingNormalization != config.embeddingNormalization ||
        existingConfig.maxBatchItems != config.maxBatchItems ||
        !existingConfig.enabled) {
      await _repository.saveModelConfig(config);
    }

    final selection = await _repository.getTaskSelection(AiTaskKind.embedding);
    if (selection == null ||
        selection.selectionMode != AiTaskModelSelectionMode.explicit ||
        selection.modelConfigId != modelConfigId) {
      await _repository.saveTaskSelection(AiTaskModelSelection(
        taskKind: AiTaskKind.embedding,
        selectionMode: AiTaskModelSelectionMode.explicit,
        modelConfigId: modelConfigId,
      ));
    }
    return asset;
  }
}
