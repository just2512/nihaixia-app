import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/data/ai_model_config_repository.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/models/ai_local_model_asset.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_credential_vault.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MemoryCredentialStorage implements AiCredentialVaultStorage {
  final Map<String, String> values = {};
  bool failRead = false;

  @override
  Future<String?> read({required String key}) async {
    if (failRead) throw StateError('injected secure storage failure');
    return values[key];
  }

  @override
  Future<void> write({required String key, required String value}) async {
    values[key] = value;
  }

  @override
  Future<void> delete({required String key}) async {
    values.remove(key);
  }
}

void main() {
  late Directory directory;
  late AiModelConfigRepository repository;
  late _MemoryCredentialStorage storage;
  late AiCredentialVault vault;
  late AiTaskModelResolver resolver;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('ai-task-resolver-');
    DatabaseHelper.configureTestDatabase(
      'ai-task-resolver.db',
      factory: databaseFactoryFfi,
      directoryPath: directory.path,
    );
    repository = AiModelConfigRepository();
    storage = _MemoryCredentialStorage();
    vault = AiCredentialVault.forTesting(
      storage: storage,
      platform: TargetPlatform.windows,
    );
    resolver = AiTaskModelResolver(
      repository: repository,
      credentialVault: vault,
    );
  });

  tearDown(() async {
    await DatabaseHelper.closeTestDatabase();
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  });

  AiModelConfig cloudText({
    String id = 'cloud-text-1',
    String providerId = 'provider-1',
    bool enabled = true,
  }) =>
      AiModelConfig(
        modelConfigId: id,
        displayName: 'Cloud text',
        taskKind: AiTaskKind.textReasoning,
        runtimeKind: AiRuntimeKind.cloud,
        modelIdentifier: 'chat-model-id',
        providerId: providerId,
        apiProtocolId: 'chat-completions-v1',
        enabled: enabled,
        contextWindowTokens: 32768,
        maxOutputTokens: 4096,
        tokenizerId: 'provider-tokenizer',
        tokenizerRevision: 'rev-1',
      );

  Future<String?> saveProvider({
    String id = 'provider-1',
    String? credentialRef,
    bool enabled = true,
    String protocolAdapterId = 'provider-chat-v1',
  }) async {
    await repository.saveProvider(
      AiProviderConfig(
        providerId: id,
        displayName: 'Provider',
        protocolAdapterId: protocolAdapterId,
        baseUrl: 'https://api.example.test/v1',
        credentialRef: credentialRef,
        enabled: enabled,
      ),
    );
    return credentialRef;
  }

  Future<String> saveCredential() => vault.createCredential('secret-for-test');

  Future<void> saveCloudSelection({
    AiTaskKind taskKind = AiTaskKind.textReasoning,
    String? credentialRef,
    bool enabled = true,
    String modelId = 'cloud-text-1',
    String providerId = 'provider-1',
  }) async {
    await saveProvider(id: providerId, credentialRef: credentialRef);
    await repository.saveModelConfig(
      cloudText(
        id: modelId,
        providerId: providerId,
        enabled: enabled,
      ),
    );
    await repository.saveTaskSelection(
      AiTaskModelSelection(
        taskKind: taskKind,
        selectionMode: AiTaskModelSelectionMode.explicit,
        modelConfigId: modelId,
      ),
    );
  }

  AiLocalModelAsset embeddingAsset({String installStatus = 'installed'}) =>
      AiLocalModelAsset(
        localAssetId: 'local-embedding-asset',
        modelIdentifier: 'local-embedding-model',
        taskKind: AiTaskKind.embedding,
        runtimeAdapterId: 'local-embedding-runtime-v1',
        modelFormat: 'tflite',
        privateRelativePath: 'ai_models/embedding/model.tflite',
        byteLength: 1024,
        sha256: List.filled(64, 'a').join(),
        manifestJson: '{"schema":1}',
        installStatus: installStatus,
        maxInputTokens: 512,
        embeddingDimension: 384,
        embeddingNormalization: 'l2',
        maxBatchItems: 16,
      );

  AiModelConfig localEmbedding(AiLocalModelAsset asset) => AiModelConfig(
        modelConfigId: 'local-embedding-model-config',
        displayName: 'Local embedding',
        taskKind: AiTaskKind.embedding,
        runtimeKind: AiRuntimeKind.local,
        modelIdentifier: asset.modelIdentifier,
        localAssetId: asset.localAssetId,
        modelFingerprint: asset.sha256,
        modelRevision: asset.modelRevision,
        tokenizerId: asset.tokenizerId,
        tokenizerRevision: asset.tokenizerRevision,
        maxInputTokens: asset.maxInputTokens,
        embeddingDimension: asset.embeddingDimension,
        embeddingNormalization: asset.embeddingNormalization,
        maxBatchItems: asset.maxBatchItems,
      );

  test('unconfigured text reasoning fails and retrieval tasks preserve deterministic path', () async {
    await expectLater(
      resolver.resolve(AiTaskKind.textReasoning),
      throwsA(
        isA<AiTaskModelResolutionException>().having(
          (error) => error.code,
          'code',
          'AI_MODEL_NOT_CONFIGURED',
        ),
      ),
    );

    for (final task in [AiTaskKind.embedding, AiTaskKind.reranking]) {
      final resolved = await resolver.resolve(task);
      expect(resolved.deterministicUnconfigured, isTrue);
      expect(resolved.requestedTaskKind, task);
      expect(
        resolved.selectionMode,
        AiTaskModelSelectionMode.deterministicUnconfigured,
      );
    }
  });

  test('resolveIfConfigured returns null only when no Text Reasoning selection exists', () async {
    expect(
      await resolver.resolveIfConfigured(AiTaskKind.textReasoning),
      isNull,
    );
    // The strict resolver retains its previous fail-closed behavior for the
    // same absent generative selection.
    await expectLater(
      resolver.resolve(AiTaskKind.textReasoning),
      throwsA(
        isA<AiTaskModelResolutionException>().having(
          (error) => error.code,
          'code',
          'AI_MODEL_NOT_CONFIGURED',
        ),
      ),
    );
  });

  test('resolveIfConfigured resolves the selected Cloud model without changing runtime semantics', () async {
    final credentialRef = await saveCredential();
    await saveCloudSelection(credentialRef: credentialRef);

    final resolved = await resolver.resolveIfConfigured(AiTaskKind.textReasoning);

    expect(resolved, isNotNull);
    expect(resolved?.requestedTaskKind, AiTaskKind.textReasoning);
    expect(resolved?.modelConfig?.modelConfigId, 'cloud-text-1');
    expect(resolved?.modelConfig?.runtimeKind, AiRuntimeKind.cloud);
    expect(resolved?.provider?.providerId, 'provider-1');
  });

  test('resolveIfConfigured does not treat an invalid explicit selection as unconfigured', () async {
    await saveProvider();
    await repository.saveModelConfig(cloudText());
    await repository.saveTaskSelection(
      AiTaskModelSelection(
        taskKind: AiTaskKind.textReasoning,
        selectionMode: AiTaskModelSelectionMode.explicit,
        modelConfigId: 'cloud-text-1',
      ),
    );

    // Simulate a stale/corrupted persisted selection after the repository's
    // normal write-time validation has completed.
    final db = await DatabaseHelper.instance.database;
    await db.update(
      'ai_task_model_selections',
      {'model_config_id': 'missing-model'},
      where: 'task_key = ?',
      whereArgs: [AiTaskKind.textReasoning.key],
    );

    await expectLater(
      resolver.resolveIfConfigured(AiTaskKind.textReasoning),
      throwsA(
        isA<AiTaskModelResolutionException>().having(
          (error) => error.code,
          'code',
          'AI_MODEL_CONFIG_NOT_FOUND',
        ),
      ),
    );
  });

  test('explicit cloud configuration is re-resolved with opaque credential reference', () async {
    final credentialRef = await saveCredential();
    await saveCloudSelection(credentialRef: credentialRef);

    final resolved = await resolver.resolve(AiTaskKind.textReasoning);

    expect(resolved.deterministicUnconfigured, isFalse);
    expect(resolved.modelConfig?.modelConfigId, 'cloud-text-1');
    expect(resolved.provider?.providerId, 'provider-1');
    expect(resolved.credentialRef, credentialRef);
    expect(resolved.adapterId, 'provider-chat-v1');
    expect(resolved.protocolId, 'chat-completions-v1');
    expect(resolved.requestedTaskKind, AiTaskKind.textReasoning);
    expect(resolved.selectionMode, AiTaskModelSelectionMode.explicit);
  });

  test('image and audio inheritance re-read the current explicit text selection', () async {
    final credentialRef = await saveCredential();
    await saveProvider(credentialRef: credentialRef);
    await repository.saveModelConfig(cloudText());
    await repository.saveModelConfig(
      cloudText(id: 'cloud-text-2'),
    );
    await repository.saveTaskSelection(
      AiTaskModelSelection(
        taskKind: AiTaskKind.textReasoning,
        selectionMode: AiTaskModelSelectionMode.explicit,
        modelConfigId: 'cloud-text-1',
      ),
    );
    for (final task in [
      AiTaskKind.imageUnderstanding,
      AiTaskKind.audioUnderstanding,
    ]) {
      await repository.saveTaskSelection(
        AiTaskModelSelection(
          taskKind: task,
          selectionMode: AiTaskModelSelectionMode.inheritTextReasoning,
        ),
      );
      final first = await resolver.resolve(task);
      expect(first.requestedTaskKind, task);
      expect(first.modelConfig?.taskKind, AiTaskKind.textReasoning);
      expect(first.modelConfig?.modelConfigId, 'cloud-text-1');
      expect(first.selectionMode,
          AiTaskModelSelectionMode.inheritTextReasoning);
    }

    await repository.saveTaskSelection(
      AiTaskModelSelection(
        taskKind: AiTaskKind.textReasoning,
        selectionMode: AiTaskModelSelectionMode.explicit,
        modelConfigId: 'cloud-text-2',
      ),
    );
    final reResolved = await resolver.resolve(AiTaskKind.imageUnderstanding);
    expect(reResolved.modelConfig?.modelConfigId, 'cloud-text-2');
  });

  test('one Cloud multimodal model supplies Image and Audio without task selections', () async {
    final credentialRef = await saveCredential();
    await saveProvider(
      credentialRef: credentialRef,
      protocolAdapterId: 'openai-responses',
    );
    await repository.saveModelConfig(
      AiModelConfig(
        modelConfigId: 'cloud-text-1',
        displayName: 'Cloud multimodal',
        taskKind: AiTaskKind.textReasoning,
        runtimeKind: AiRuntimeKind.cloud,
        modelIdentifier: 'multimodal-model-id',
        providerId: 'provider-1',
        apiProtocolId: 'openai-responses-v1',
        contextWindowTokens: 32768,
        maxOutputTokens: 4096,
      ),
    );
    await repository.saveTaskSelection(
      AiTaskModelSelection(
        taskKind: AiTaskKind.textReasoning,
        selectionMode: AiTaskModelSelectionMode.explicit,
        modelConfigId: 'cloud-text-1',
      ),
    );

    final image = await resolver.resolve(AiTaskKind.imageUnderstanding);
    final audio = await resolver.resolve(AiTaskKind.audioUnderstanding);
    for (final resolved in [image, audio]) {
      expect(resolved.selectionMode,
          AiTaskModelSelectionMode.inheritTextReasoning);
      expect(resolved.modelConfig?.modelConfigId, 'cloud-text-1');
      expect(resolved.modelConfig?.taskKind, AiTaskKind.textReasoning);
      expect(resolved.provider?.protocolAdapterId, 'openai-responses');
      expect(resolved.protocolId, 'openai-responses-v1');
    }

    // Historical per-modality configuration must not override the one
    // selected Cloud multimodal model.
    await repository.saveModelConfig(
      AiModelConfig(
        modelConfigId: 'legacy-cloud-image',
        displayName: 'Legacy image model',
        taskKind: AiTaskKind.imageUnderstanding,
        runtimeKind: AiRuntimeKind.cloud,
        modelIdentifier: 'legacy-image-id',
        providerId: 'provider-1',
        apiProtocolId: 'openai-responses-v1',
        maxOutputTokens: 2048,
      ),
    );
    await repository.saveTaskSelection(
      AiTaskModelSelection(
        taskKind: AiTaskKind.imageUnderstanding,
        selectionMode: AiTaskModelSelectionMode.explicit,
        modelConfigId: 'legacy-cloud-image',
      ),
    );
    final imageAfterLegacySelection =
        await resolver.resolve(AiTaskKind.imageUnderstanding);
    expect(imageAfterLegacySelection.modelConfig?.modelConfigId, 'cloud-text-1');
    expect(imageAfterLegacySelection.selectionMode,
        AiTaskModelSelectionMode.inheritTextReasoning);
  });

  test('Cloud Embedding and Reranker selections cannot replace App-owned retrieval', () async {
    final credentialRef = await saveCredential();
    await saveProvider(credentialRef: credentialRef);
    await repository.saveModelConfig(
      AiModelConfig(
        modelConfigId: 'legacy-cloud-embedding',
        displayName: 'Legacy Cloud Embedding',
        taskKind: AiTaskKind.embedding,
        runtimeKind: AiRuntimeKind.cloud,
        modelIdentifier: 'legacy-embedding-model',
        providerId: 'provider-1',
        apiProtocolId: 'legacy-embedding-v1',
        maxInputTokens: 512,
        embeddingDimension: 768,
        embeddingNormalization: 'l2',
        maxBatchItems: 1,
      ),
    );
    await repository.saveTaskSelection(
      AiTaskModelSelection(
        taskKind: AiTaskKind.embedding,
        selectionMode: AiTaskModelSelectionMode.explicit,
        modelConfigId: 'legacy-cloud-embedding',
      ),
    );
    await repository.saveModelConfig(
      AiModelConfig(
        modelConfigId: 'legacy-cloud-reranker',
        displayName: 'Legacy Cloud Reranker',
        taskKind: AiTaskKind.reranking,
        runtimeKind: AiRuntimeKind.cloud,
        modelIdentifier: 'legacy-reranker-model',
        providerId: 'provider-1',
        apiProtocolId: 'ordered-candidate-ids-v1',
        maxInputTokens: 512,
        maxCandidates: 8,
        maxCandidateTokens: 256,
        outputProtocolId: 'ordered-candidate-ids-v1',
      ),
    );
    await repository.saveTaskSelection(
      AiTaskModelSelection(
        taskKind: AiTaskKind.reranking,
        selectionMode: AiTaskModelSelectionMode.explicit,
        modelConfigId: 'legacy-cloud-reranker',
      ),
    );

    final embedding = await resolver.resolve(AiTaskKind.embedding);
    final reranking = await resolver.resolve(AiTaskKind.reranking);

    expect(
      embedding.selectionMode,
      AiTaskModelSelectionMode.deterministicUnconfigured,
    );
    expect(embedding.modelConfig, isNull);
    expect(
      reranking.selectionMode,
      AiTaskModelSelectionMode.deterministicUnconfigured,
    );
    expect(reranking.modelConfig, isNull);

    // A historical Embedding inherit marker must not inherit the Cloud LLM.
    await repository.saveTaskSelection(
      AiTaskModelSelection(
        taskKind: AiTaskKind.embedding,
        selectionMode: AiTaskModelSelectionMode.inheritTextReasoning,
      ),
    );
    final inheritedEmbedding = await resolver.resolve(AiTaskKind.embedding);
    expect(
      inheritedEmbedding.selectionMode,
      AiTaskModelSelectionMode.deterministicUnconfigured,
    );
    expect(inheritedEmbedding.modelConfig, isNull);
  });

  test('legacy Audio model selection is ignored without a primary Text model', () async {
    final credentialRef = await saveCredential();
    await saveProvider(
      credentialRef: credentialRef,
      protocolAdapterId: 'openai-responses',
    );
    await repository.saveModelConfig(
      AiModelConfig(
        modelConfigId: 'cloud-audio-1',
        displayName: 'Cloud audio',
        taskKind: AiTaskKind.audioUnderstanding,
        runtimeKind: AiRuntimeKind.cloud,
        modelIdentifier: 'audio-model-id',
        providerId: 'provider-1',
        apiProtocolId: 'openai-responses-v1',
        contextWindowTokens: 32768,
        maxOutputTokens: 4096,
      ),
    );
    await repository.saveTaskSelection(
      AiTaskModelSelection(
        taskKind: AiTaskKind.audioUnderstanding,
        selectionMode: AiTaskModelSelectionMode.explicit,
        modelConfigId: 'cloud-audio-1',
      ),
    );

    final resolved = await resolver.resolve(AiTaskKind.audioUnderstanding);

    expect(resolved.requestedTaskKind, AiTaskKind.audioUnderstanding);
    await expectLater(
      resolver.resolve(AiTaskKind.audioUnderstanding),
      throwsA(
        isA<AiTaskModelResolutionException>().having(
          (error) => error.code,
          'code',
          'AI_MODEL_NOT_CONFIGURED',
        ),
      ),
    );
  });

  test('inheritance without a current text model fails instead of guessing', () async {
    final db = await DatabaseHelper.instance.database;
    await db.insert(
      'ai_task_model_selections',
      {
        'task_key': AiTaskKind.imageUnderstanding.key,
        'model_config_id': null,
        'selection_mode':
            AiTaskModelSelectionMode.inheritTextReasoning.key,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
    );

    await expectLater(
      resolver.resolve(AiTaskKind.imageUnderstanding),
      throwsA(
        isA<AiTaskModelResolutionException>().having(
          (error) => error.code,
          'code',
          'AI_MODEL_NOT_CONFIGURED',
        ),
      ),
    );
  });

  test('disabled Provider is rejected at request resolution', () async {
    final credentialRef = await saveCredential();
    await saveCloudSelection(credentialRef: credentialRef);
    await repository.saveProvider(
      AiProviderConfig(
        providerId: 'provider-1',
        displayName: 'Provider',
        protocolAdapterId: 'provider-chat-v1',
        baseUrl: 'https://api.example.test/v1',
        credentialRef: credentialRef,
        enabled: false,
      ),
    );

    await expectLater(
      resolver.resolve(AiTaskKind.textReasoning),
      throwsA(
        isA<AiTaskModelResolutionException>().having(
          (error) => error.code,
          'code',
          'AI_PROVIDER_DISABLED',
        ),
      ),
    );
  });

  test('missing and unknown cloud credentials fail closed', () async {
    await saveCloudSelection();
    await expectLater(
      resolver.resolve(AiTaskKind.textReasoning),
      throwsA(
        isA<AiTaskModelResolutionException>().having(
          (error) => error.code,
          'code',
          'AI_CREDENTIAL_MISSING',
        ),
      ),
    );

    await saveProvider(
      credentialRef:
          'aicred:v1:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
    );
    await expectLater(
      resolver.resolve(AiTaskKind.textReasoning),
      throwsA(
        isA<AiTaskModelResolutionException>().having(
          (error) => error.code,
          'code',
          'AI_CREDENTIAL_MISSING',
        ),
      ),
    );
  });

  test('Vault storage uncertainty maps to a stable credential-unavailable code', () async {
    final credentialRef = await saveCredential();
    await saveCloudSelection(credentialRef: credentialRef);
    storage.failRead = true;

    await expectLater(
      resolver.resolve(AiTaskKind.textReasoning),
      throwsA(
        isA<AiTaskModelResolutionException>().having(
          (error) => error.code,
          'code',
          'AI_CREDENTIAL_UNAVAILABLE',
        ),
      ),
    );
  });

  test('installed local asset resolves only when its task metadata and fingerprint match', () async {
    final asset = embeddingAsset();
    await repository.saveLocalAsset(asset);
    await repository.saveModelConfig(localEmbedding(asset));
    await repository.saveTaskSelection(
      AiTaskModelSelection(
        taskKind: AiTaskKind.embedding,
        selectionMode: AiTaskModelSelectionMode.explicit,
        modelConfigId: 'local-embedding-model-config',
      ),
    );

    final resolved = await resolver.resolve(AiTaskKind.embedding);
    expect(resolved.localAsset?.localAssetId, asset.localAssetId);
    expect(resolved.adapterId, 'local-embedding-runtime-v1');
    expect(resolved.protocolId, 'tflite');
  });

  test('missing local asset fails closed even if a stale explicit selection remains', () async {
    final asset = embeddingAsset(installStatus: 'missing');
    await repository.saveLocalAsset(asset);
    await repository.saveModelConfig(localEmbedding(asset));
    final db = await DatabaseHelper.instance.database;
    await db.insert(
      'ai_task_model_selections',
      {
        'task_key': AiTaskKind.embedding.key,
        'model_config_id': 'local-embedding-model-config',
        'selection_mode': AiTaskModelSelectionMode.explicit.key,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    await expectLater(
      resolver.resolve(AiTaskKind.embedding),
      throwsA(
        isA<AiTaskModelResolutionException>().having(
          (error) => error.code,
          'code',
          'AI_LOCAL_ASSET_MISSING',
        ),
      ),
    );
  });


  test('disabled persisted ModelConfig fails closed before provider resolution', () async {
    final credentialRef = await saveCredential();
    await saveProvider(credentialRef: credentialRef);
    await repository.saveModelConfig(cloudText(enabled: false));
    final db = await DatabaseHelper.instance.database;
    await db.insert(
      'ai_task_model_selections',
      {
        'task_key': AiTaskKind.textReasoning.key,
        'model_config_id': 'cloud-text-1',
        'selection_mode': AiTaskModelSelectionMode.explicit.key,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
    );

    await expectLater(
      resolver.resolve(AiTaskKind.textReasoning),
      throwsA(
        isA<AiTaskModelResolutionException>().having(
          (error) => error.code,
          'code',
          'AI_MODEL_DISABLED',
        ),
      ),
    );
  });

  test('legacy explicit Image model row cannot become a second primary model', () async {
    final credentialRef = await saveCredential();
    await saveProvider(credentialRef: credentialRef);
    await repository.saveModelConfig(cloudText());
    final db = await DatabaseHelper.instance.database;
    await db.insert(
      'ai_task_model_selections',
      {
        'task_key': AiTaskKind.imageUnderstanding.key,
        'model_config_id': 'cloud-text-1',
        'selection_mode': AiTaskModelSelectionMode.explicit.key,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
    );

    await expectLater(
      resolver.resolve(AiTaskKind.imageUnderstanding),
      throwsA(
        isA<AiTaskModelResolutionException>().having(
          (error) => error.code,
          'code',
          'AI_MODEL_NOT_CONFIGURED',
        ),
      ),
    );
  });

  test('deleted Provider referenced by a persisted cloud ModelConfig fails closed', () async {
    final credentialRef = await saveCredential();
    await saveCloudSelection(credentialRef: credentialRef);
    final db = await DatabaseHelper.instance.database;
    await db.delete(
      'ai_provider_configs',
      where: 'provider_id = ?',
      whereArgs: ['provider-1'],
    );

    await expectLater(
      resolver.resolve(AiTaskKind.textReasoning),
      throwsA(
        isA<AiTaskModelResolutionException>().having(
          (error) => error.code,
          'code',
          'AI_PROVIDER_CONFIG_NOT_FOUND',
        ),
      ),
    );
  });

  test('explicitly invalid local asset fails closed', () async {
    final asset = embeddingAsset(installStatus: 'invalid');
    await repository.saveLocalAsset(asset);
    await repository.saveModelConfig(localEmbedding(asset));
    final db = await DatabaseHelper.instance.database;
    await db.insert(
      'ai_task_model_selections',
      {
        'task_key': AiTaskKind.embedding.key,
        'model_config_id': 'local-embedding-model-config',
        'selection_mode': AiTaskModelSelectionMode.explicit.key,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
    );

    await expectLater(
      resolver.resolve(AiTaskKind.embedding),
      throwsA(
        isA<AiTaskModelResolutionException>().having(
          (error) => error.code,
          'code',
          'AI_LOCAL_ASSET_INVALID',
        ),
      ),
    );
  });

  test('invalid local asset state does not become an available runtime', () async {
    final asset = embeddingAsset(installStatus: 'unknown');
    await repository.saveLocalAsset(asset);
    await repository.saveModelConfig(localEmbedding(asset));
    final db = await DatabaseHelper.instance.database;
    await db.insert(
      'ai_task_model_selections',
      {
        'task_key': AiTaskKind.embedding.key,
        'model_config_id': 'local-embedding-model-config',
        'selection_mode': AiTaskModelSelectionMode.explicit.key,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    await expectLater(
      resolver.resolve(AiTaskKind.embedding),
      throwsA(
        isA<AiTaskModelResolutionException>().having(
          (error) => error.code,
          'code',
          'AI_LOCAL_ASSET_STATUS_UNKNOWN',
        ),
      ),
    );
  });

  test(
    'malformed persisted retrieval selection fails closed instead of using deterministic fallback',
    () async {
      final db = await DatabaseHelper.instance.database;
      // The SQLite CHECK constraints allow each enum value independently;
      // this cross-field combination is rejected by the DTO constructor.
      // Simulate a stale/corrupted persisted row at the repository boundary.
      await db.insert(
        'ai_task_model_selections',
        {
          'task_key': AiTaskKind.embedding.key,
          'model_config_id': null,
          'selection_mode': AiTaskModelSelectionMode.inheritTextReasoning.key,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
      );

      await expectLater(
        resolver.resolve(AiTaskKind.embedding),
        throwsA(
          isA<AiTaskModelResolutionException>().having(
            (error) => error.code,
            'code',
            'AI_TASK_SELECTION_UNAVAILABLE',
          ),
        ),
      );
    },
  );

}
