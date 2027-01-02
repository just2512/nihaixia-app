import '../data/ai_model_config_repository.dart';
import '../models/ai_local_model_asset.dart';
import '../models/ai_model_config.dart';
import 'local_ai_service.dart';

/// Provisioning for the one App-pinned EmbeddingGemma asset after ai_access
/// is open. Model bytes live in Android app-private storage; only verified
/// metadata is persisted in the existing model/asset tables.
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
  static const String expectedSha256 =
      '2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb';
  static const int expectedByteLength = 164626432;
  static const String expectedModelRevision =
      '8c9f652b5233a80313d5c848f3656e492cf0397f';
  static const String expectedTokenizerId = 'embeddinggemma_sentencepiece';
  static const String appManagedDownloadSource = 'app_managed_download';
  static const String localFileImportSource = 'local_file_import';

  /// Installs or reuses the pinned asset and binds it to the App's fixed
  /// Embedding task. No user model picker or task choice is involved.
  Future<AiLocalModelAsset> ensureConfigured() async {
    final payload = await _localAiService.ensureBundledEmbeddingModel();
    return _persistVerifiedAsset(
      payload,
      expectedProvisioningSource: appManagedDownloadSource,
    );
  }

  /// Imports the same pinned EmbeddingGemma from a user-selected local file
  /// through the Android system document picker. Returns null only when the
  /// user cancels the picker; a rejected file throws without touching the
  /// currently installed asset.
  Future<AiLocalModelAsset?> importFromLocalFile() async {
    final payload = await _localAiService.importEmbeddingModel();
    if (payload == null) return null;
    return _persistVerifiedAsset(
      payload,
      expectedProvisioningSource: localFileImportSource,
    );
  }

  Future<AiLocalModelAsset> _persistVerifiedAsset(
    Map<String, dynamic> payload, {
    required String expectedProvisioningSource,
  }) async {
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
        requiredString('provisioning_source') != expectedProvisioningSource ||
        asset.maxInputTokens != embeddingGemmaMaxInputTokens ||
        asset.embeddingDimension != 768 ||
        asset.embeddingNormalization != 'l2' ||
        asset.maxBatchItems != 1 ||
        asset.installStatus != 'installed' ||
        asset.byteLength != expectedByteLength ||
        asset.modelRevision != expectedModelRevision ||
        asset.tokenizerId != expectedTokenizerId ||
        asset.tokenizerRevision != expectedModelRevision ||
        asset.sha256.toLowerCase() != expectedSha256) {
      throw StateError('AI_LOCAL_EMBEDDING_PROVISION_IDENTITY_MISMATCH');
    }

    // The managed download and local-file import paths describe the same
    // immutable asset space with different provisioning provenance. Never
    // overwrite an already registered asset's manifest/notice: the repository
    // forbids manifest changes while ModelConfigs reference the asset.
    final existingAsset = await _repository.getLocalAsset(asset.localAssetId);
    if (!_isAlreadyRegistered(existingAsset, asset)) {
      await _repository.saveLocalAsset(asset);
    }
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

    return asset;
  }

  bool _isAlreadyRegistered(
    AiLocalModelAsset? existing,
    AiLocalModelAsset incoming,
  ) {
    if (existing == null) return false;
    return existing.installStatus == incoming.installStatus &&
        existing.modelIdentifier == incoming.modelIdentifier &&
        existing.taskKind == incoming.taskKind &&
        existing.assetSource == incoming.assetSource &&
        existing.runtimeAdapterId == incoming.runtimeAdapterId &&
        existing.modelFormat == incoming.modelFormat &&
        existing.privateRelativePath == incoming.privateRelativePath &&
        existing.byteLength == incoming.byteLength &&
        existing.sha256.toLowerCase() == incoming.sha256.toLowerCase() &&
        existing.modelRevision == incoming.modelRevision &&
        existing.tokenizerId == incoming.tokenizerId &&
        existing.tokenizerRevision == incoming.tokenizerRevision &&
        existing.maxInputTokens == incoming.maxInputTokens &&
        existing.embeddingDimension == incoming.embeddingDimension &&
        existing.embeddingNormalization == incoming.embeddingNormalization &&
        existing.maxBatchItems == incoming.maxBatchItems &&
        existing.licenseId == incoming.licenseId &&
        existing.licenseUrl == incoming.licenseUrl;
  }
}
