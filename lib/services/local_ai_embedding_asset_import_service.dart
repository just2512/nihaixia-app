import 'package:flutter/services.dart';

import '../data/ai_model_config_repository.dart';
import '../models/ai_local_model_asset.dart';
import '../models/ai_model_config.dart';

/// Bridges the Android private-file importer to the existing AI asset
/// repository. Model bytes remain outside SQLite and outside the APK.
class LocalAiEmbeddingAssetImportService {
  LocalAiEmbeddingAssetImportService({
    required AiModelConfigRepository repository,
    MethodChannel? channel,
  })  : _repository = repository,
        _channel = channel ?? const MethodChannel('com.nihaisha.app/local_ai');

  final AiModelConfigRepository _repository;
  final MethodChannel _channel;

  /// Returns null only when the user cancels the system file picker.
  ///
  /// [maxInputTokens] is a compiled LiteRT-LM input signature length, not an
  /// estimate derived from characters. Exact per-input SentencePiece token
  /// counting is not exposed by LiteRT-LM 0.18.0 and remains a separate gap.
  Future<AiLocalModelAsset?> importModel({
    required int maxInputTokens,
  }) async {
    if (maxInputTokens <= 0) {
      throw ArgumentError('AI_LOCAL_EMBEDDING_INPUT_LIMIT_INVALID');
    }

    final payload = await _channel.invokeMapMethod<String, dynamic>(
      'importEmbeddingModel',
      {'max_input_tokens': maxInputTokens},
    );
    if (payload == null) return null;

    String requiredString(String key) {
      final value = payload[key];
      if (value is! String || value.trim().isEmpty) {
        throw StateError('AI_LOCAL_EMBEDDING_IMPORT_RESPONSE_INVALID_$key');
      }
      return value;
    }

    int requiredInt(String key) {
      final value = payload[key];
      if (value is! int || value <= 0) {
        throw StateError('AI_LOCAL_EMBEDDING_IMPORT_RESPONSE_INVALID_$key');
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
    if (asset.taskKind != AiTaskKind.embedding ||
        asset.maxInputTokens != maxInputTokens ||
        asset.installStatus != 'installed' ||
        asset.sha256.toLowerCase() !=
            '2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb') {
      throw StateError('AI_LOCAL_EMBEDDING_IMPORT_IDENTITY_MISMATCH');
    }

    await _repository.saveLocalAsset(asset);
    return asset;
  }
}
