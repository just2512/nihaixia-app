import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/data/ai_model_config_repository.dart';
import 'package:nihaisha_app/models/ai_local_model_asset.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/services/local_ai_embedding_asset_import_service.dart';
import 'package:nihaisha_app/services/local_ai_service.dart';

Map<String, Object?> _embeddingPayload({
  String provisioningSource = 'local_file_import',
  String sha256 =
      '2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb',
}) =>
    <String, Object?>{
      'local_asset_id': 'embeddinggemma2_text_270m_8c9f652',
      'model_identifier': 'litert-community/embeddinggemma-2-text-270m-litert-lm',
      'task_kind': 'embedding',
      'asset_source': 'user_import',
      'provisioning_source': provisioningSource,
      'runtime_adapter_id': 'litertlm_embedding_v1',
      'model_format': 'litertlm',
      'private_relative_path': 'ai_models/embeddinggemma-2-text-270m.litertlm',
      'byte_length': 164626432,
      'sha256': sha256,
      'manifest_json':
          '{"manifest_version":1,"provisioning_source":"$provisioningSource",'
              '"task_kind":"embedding","max_input_tokens":512}',
      'install_status': 'installed',
      'model_revision': '8c9f652b5233a80313d5c848f3656e492cf0397f',
      'tokenizer_id': 'embeddinggemma_sentencepiece',
      'tokenizer_revision': '8c9f652b5233a80313d5c848f3656e492cf0397f',
      'max_input_tokens': 512,
      'embedding_dimension': 768,
      'embedding_normalization': 'l2',
      'max_batch_items': 1,
      'license_id': 'Apache-2.0',
      'license_url': 'https://www.apache.org/licenses/LICENSE-2.0',
      'notice': 'Local file import.',
    };

/// In-memory stand-in matching the repository's immutable-asset rule.
class _MemoryConfigRepository extends AiModelConfigRepository {
  final Map<String, AiLocalModelAsset> assets = {};
  final Map<String, AiModelConfig> configs = {};
  int saveAssetCalls = 0;
  int saveConfigCalls = 0;

  @override
  Future<AiLocalModelAsset?> getLocalAsset(String localAssetId) async =>
      assets[localAssetId];

  @override
  Future<void> saveLocalAsset(AiLocalModelAsset asset) async {
    final existing = assets[asset.localAssetId];
    final referenced = configs.values
        .any((config) => config.localAssetId == asset.localAssetId);
    if (existing != null && referenced) {
      final row = asset.toDatabaseRow();
      final previous = existing.toDatabaseRow();
      for (final field in const [
        'model_identifier',
        'task_kind',
        'asset_source',
        'runtime_adapter_id',
        'model_format',
        'private_relative_path',
        'byte_length',
        'sha256',
        'manifest_json',
        'model_revision',
        'tokenizer_id',
        'tokenizer_revision',
        'max_input_tokens',
        'embedding_dimension',
        'embedding_normalization',
        'max_batch_items',
        'license_id',
        'license_url',
        'notice',
      ]) {
        if (previous[field] != row[field]) {
          throw StateError('AI_LOCAL_ASSET_IDENTITY_IN_USE_CREATE_NEW_ASSET');
        }
      }
    }
    assets[asset.localAssetId] = asset;
    saveAssetCalls++;
  }

  @override
  Future<AiModelConfig?> getModelConfig(String modelConfigId) async =>
      configs[modelConfigId];

  @override
  Future<void> saveModelConfig(AiModelConfig config) async {
    configs[config.modelConfigId] = config;
    saveConfigCalls++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.nihaisha.app/local_ai');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('local file import persists the verified asset and fixed ModelConfig',
      () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'importEmbeddingModel');
      expect(call.arguments, isNull);
      return _embeddingPayload();
    });
    final repository = _MemoryConfigRepository();
    final service = LocalAiEmbeddingAssetImportService(
      repository: repository,
      localAiService: LocalAiService(channel: channel),
    );

    final asset = await service.importFromLocalFile();

    expect(asset?.localAssetId, 'embeddinggemma2_text_270m_8c9f652');
    expect(asset?.manifestJson, contains('local_file_import'));
    expect(repository.saveAssetCalls, 1);
    expect(repository.saveConfigCalls, 1);
    final config = repository.configs[
        LocalAiEmbeddingAssetImportService.modelConfigId];
    expect(config?.taskKind, AiTaskKind.embedding);
    expect(config?.runtimeKind, AiRuntimeKind.local);
    expect(config?.modelFingerprint, asset?.sha256);
    expect(config?.maxInputTokens, 512);
  });

  test('cancelling the system picker returns null without persisting',
      () async {
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    final repository = _MemoryConfigRepository();
    final service = LocalAiEmbeddingAssetImportService(
      repository: repository,
      localAiService: LocalAiService(channel: channel),
    );

    expect(await service.importFromLocalFile(), isNull);
    expect(repository.saveAssetCalls, 0);
    expect(repository.saveConfigCalls, 0);
  });

  test('rejects a payload whose identity or provisioning source does not match',
      () async {
    for (final payload in [
      _embeddingPayload(sha256: 'f' * 64),
      _embeddingPayload(provisioningSource: 'app_managed_download'),
    ]) {
      messenger.setMockMethodCallHandler(channel, (call) async => payload);
      final repository = _MemoryConfigRepository();
      final service = LocalAiEmbeddingAssetImportService(
        repository: repository,
        localAiService: LocalAiService(channel: channel),
      );

      await expectLater(
        service.importFromLocalFile(),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_LOCAL_EMBEDDING_PROVISION_IDENTITY_MISMATCH',
        )),
      );
      expect(repository.saveAssetCalls, 0);
      expect(repository.saveConfigCalls, 0);
    }
  });

  test(
      'managed provisioning after local import keeps the verified local provenance',
      () async {
    var managed = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'importEmbeddingModel') {
        return _embeddingPayload();
      }
      managed = true;
      expect(call.method, 'ensureBundledEmbeddingModel');
      return _embeddingPayload(provisioningSource: 'app_managed_download');
    });
    final repository = _MemoryConfigRepository();
    final service = LocalAiEmbeddingAssetImportService(
      repository: repository,
      localAiService: LocalAiService(channel: channel),
    );

    final imported = await service.importFromLocalFile();
    final configured = await service.ensureConfigured();

    expect(managed, isTrue);
    expect(configured.sha256, imported?.sha256);
    expect(repository.saveAssetCalls, 1,
        reason: 'existing verified asset must not be overwritten');
    expect(repository.assets.values.single.manifestJson,
        contains('local_file_import'));
    expect(repository.saveConfigCalls, 1);
  });
}
