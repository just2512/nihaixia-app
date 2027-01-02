import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:nihaisha_app/licensing/ai_model_access_platform.dart';
import 'package:nihaisha_app/data/ai_model_config_repository.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/models/ai_evidence.dart';
import 'package:nihaisha_app/models/ai_embedding_index_generation.dart';
import 'package:nihaisha_app/models/ai_local_model_asset.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_cloud_embedding_app_retrieval.dart';
import 'package:nihaisha_app/services/ai_embedding_index_build_service.dart';
import 'package:nihaisha_app/services/ai_embedding_classic_source_catalog.dart';
import 'package:nihaisha_app/services/ai_embedding_chunker.dart';
import 'package:nihaisha_app/services/ai_cloud_embedding_adapter.dart';
import 'package:nihaisha_app/services/ai_local_embedding_gateway_adapter.dart';
import 'package:nihaisha_app/services/ai_cl100k_base_tokenizer.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';
import 'package:nihaisha_app/services/ai_credential_vault.dart';
import 'package:nihaisha_app/services/ai_runtime_access_coordinator.dart';
import 'package:nihaisha_app/services/ai_vector_index_store.dart';
import 'package:nihaisha_app/services/entitlement_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

AiResolvedTaskModel _cloudEmbedding({
  String tokenizerId = AiCl100kBaseTokenizer.tokenizerId,
  String tokenizerRevision = AiCl100kBaseTokenizer.tokenizerRevision,
}) {
  final model = AiModelConfig(
    modelConfigId: 'cloud-embedding-model',
    displayName: 'Cloud Embedding',
    taskKind: AiTaskKind.embedding,
    runtimeKind: AiRuntimeKind.cloud,
    modelIdentifier: 'embedding-model-id',
    providerId: 'provider-1',
    apiProtocolId: AiOpenAiEmbeddingAdapter.protocolIdentity,
    modelFingerprint: 'embedding-fingerprint',
    tokenizerId: tokenizerId,
    tokenizerRevision: tokenizerRevision,
    maxInputTokens: 8192,
    embeddingDimension: 3,
    embeddingNormalization: 'l2',
    maxBatchItems: 16,
  );
  final provider = AiProviderConfig(
    providerId: 'provider-1',
    displayName: 'Provider',
    protocolAdapterId: AiOpenAiEmbeddingAdapter.adapterIdentity,
    baseUrl: 'https://api.example.test/v1',
  );
  return AiResolvedTaskModel(
    requestedTaskKind: AiTaskKind.embedding,
    selectionMode: AiTaskModelSelectionMode.explicit,
    modelConfig: model,
    provider: provider,
  );
}

AiResolvedTaskModel _localEmbedding() {
  const fingerprint =
      '2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb';
  const revision = '8c9f652b5233a80313d5c848f3656e492cf0397f';
  final asset = AiLocalModelAsset(
    localAssetId: 'embeddinggemma2_text_270m_8c9f652',
    modelIdentifier: 'litert-community/embeddinggemma-2-text-270m-litert-lm',
    taskKind: AiTaskKind.embedding,
    assetSource: 'user_import',
    runtimeAdapterId: AiLocalEmbeddingGatewayAdapter.adapterIdentity,
    modelFormat: AiLocalEmbeddingGatewayAdapter.protocolIdentity,
    privateRelativePath: 'ai_models/embeddinggemma-2-text-270m.litertlm',
    byteLength: 164626432,
    sha256: fingerprint,
    manifestJson: '{}',
    installStatus: 'installed',
    modelRevision: revision,
    tokenizerId: 'embeddinggemma_sentencepiece',
    tokenizerRevision: revision,
    maxInputTokens: 512,
    embeddingDimension: 768,
    embeddingNormalization: 'l2',
    maxBatchItems: 1,
  );
  final model = AiModelConfig(
    modelConfigId: 'model_embeddinggemma2_text_270m_8c9f652',
    displayName: 'EmbeddingGemma 2 Text 270M',
    taskKind: AiTaskKind.embedding,
    runtimeKind: AiRuntimeKind.local,
    modelIdentifier: asset.modelIdentifier,
    localAssetId: asset.localAssetId,
    modelRevision: revision,
    modelFingerprint: fingerprint,
    tokenizerId: asset.tokenizerId,
    tokenizerRevision: revision,
    maxInputTokens: 512,
    embeddingDimension: 768,
    embeddingNormalization: 'l2',
    maxBatchItems: 1,
  );
  return AiResolvedTaskModel(
    requestedTaskKind: AiTaskKind.embedding,
    selectionMode: AiTaskModelSelectionMode.explicit,
    modelConfig: model,
    localAsset: asset,
  );
}

class _TaskSelectionRepository extends AiModelConfigRepository {
  _TaskSelectionRepository(this.selection);

  final AiTaskModelSelection? selection;
  int taskSelectionReads = 0;
  int modelConfigReads = 0;

  @override
  Future<AiTaskModelSelection?> getTaskSelection(AiTaskKind taskKind) async {
    taskSelectionReads++;
    return taskKind == AiTaskKind.embedding ? selection : null;
  }

  @override
  Future<AiModelConfig?> getModelConfig(String modelConfigId) async {
    modelConfigReads++;
    return null;
  }
}

CandidateEvidenceBatch _emptyBatch({
  required String requestId,
  required String originalQuery,
  String queryId = 'embedding-query',
  String embeddingQuery = 'query',
  CandidateEvidenceBatchStatus status = CandidateEvidenceBatchStatus.missing,
  List<String> diagnostics = const ['AI_EMBEDDING_VECTOR_NO_MATCHES'],
}) =>
    CandidateEvidenceBatch(
      requestId: requestId,
      originalQuery: originalQuery,
      derivedQueries: [
        DerivedEvidenceQuery(
          queryId: queryId,
          query: embeddingQuery,
          reasons: const ['CURRENT_USER_TEXT'],
        ),
      ],
      status: status,
      candidates: const [],
      diagnostics: diagnostics,
    );


// ignore: invalid_use_of_visible_for_testing_member
class _MemoryCredentialStorage implements AiCredentialVaultStorage {
  final Map<String, String> values = <String, String>{};

  @override
  Future<String?> read({required String key}) async => values[key];

  @override
  Future<void> write({required String key, required String value}) async {
    values[key] = value;
  }

  @override
  Future<void> delete({required String key}) async {
    values.remove(key);
  }
}

class _CloudEnabledAccessPlatform implements AiModelAccessPlatform {
  @override
  Future<void> setEnabled(bool enabled) async {}
}

class _MutableSyntheticSourceCatalog extends AiEmbeddingClassicSourceCatalog {
  String sourceVersion = 'synthetic-source-v1';

  @override
  Future<List<AiEmbeddingSourceDocument>> load() async => [
        AiEmbeddingSourceDocument.create(
          sourceId:
              'synthetic-alpha:knowledge://synthetic-app-index/asset-alpha',
          sourceVersion: sourceVersion,
          materialKind: 'synthetic_live_e2e',
          title: 'Synthetic passage alpha',
          sourceKey: 'synthetic-alpha',
          sourceLabel: 'Synthetic App index fixture',
          localBacklink: 'knowledge://synthetic-app-index/asset-alpha',
          hasLocalBacklink: true,
          contentCompleteness: 'complete',
          content:
              'Synthetic alpha passage: a blue ceramic vessel is beside a river stone.',
          assetId: 'knowledge://synthetic-app-index/asset-alpha',
        ),
        AiEmbeddingSourceDocument.create(
          sourceId:
              'synthetic-beta:knowledge://synthetic-app-index/asset-beta',
          sourceVersion: sourceVersion,
          materialKind: 'synthetic_live_e2e',
          title: 'Synthetic passage beta',
          sourceKey: 'synthetic-beta',
          sourceLabel: 'Synthetic App index fixture',
          localBacklink: 'knowledge://synthetic-app-index/asset-beta',
          hasLocalBacklink: true,
          contentCompleteness: 'complete',
          content:
              'Synthetic beta passage: a copper bell hangs beside a garden gate.',
          assetId: 'knowledge://synthetic-app-index/asset-beta',
        ),
      ];
}

Map<String, Object?> _managedEmbeddingPayload() => <String, Object?>{
      'local_asset_id': 'embeddinggemma2_text_270m_8c9f652',
      'model_identifier': 'litert-community/embeddinggemma-2-text-270m-litert-lm',
      'task_kind': 'embedding',
      'asset_source': 'user_import',
      'provisioning_source': 'app_managed_download',
      'runtime_adapter_id': 'litertlm_embedding_v1',
      'model_format': 'litertlm',
      'private_relative_path': 'ai_models/embeddinggemma-2-text-270m.litertlm',
      'byte_length': 164626432,
      'sha256': '2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb',
      'manifest_json': '{"manifest_version":1,"task_kind":"embedding","max_input_tokens":512}',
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
      'notice': 'App-managed EmbeddingGemma 2 Text 270M.',
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'missing coordinator preserves absent and deterministic-unconfigured Embedding selections',
    () async {
      final selections = <AiTaskModelSelection?>[
        null,
        AiTaskModelSelection(
          taskKind: AiTaskKind.embedding,
          selectionMode: AiTaskModelSelectionMode.deterministicUnconfigured,
        ),
      ];

      for (final selection in selections) {
        final repository = _TaskSelectionRepository(selection);
        final result = await AiCloudEmbeddingAppRetrieval.createIfConfigured(
          accessCoordinator: null,
          repository: repository,
        );

        expect(result, isNull);
        expect(repository.taskSelectionReads, 1);
        expect(repository.modelConfigReads, 0);
      }
    },
  );

  test(
    'missing coordinator fails closed for explicit Embedding selection before ModelConfig access',
    () async {
      for (final modelConfigId in ['cloud-embedding-model', 'local-embedding-model']) {
        final repository = _TaskSelectionRepository(
          AiTaskModelSelection(
            taskKind: AiTaskKind.embedding,
            selectionMode: AiTaskModelSelectionMode.explicit,
            modelConfigId: modelConfigId,
          ),
        );

        await expectLater(
          AiCloudEmbeddingAppRetrieval.createIfConfigured(
            accessCoordinator: null,
            repository: repository,
          ),
          throwsA(
            isA<AiCloudEmbeddingAppRetrievalException>().having(
              (error) => error.code,
              'code',
              'AI_RUNTIME_ACCESS_COORDINATOR_UNAVAILABLE',
            ),
          ),
        );
        expect(repository.taskSelectionReads, 1);
        expect(repository.modelConfigReads, 0);
      }
    },
  );
  test(
    'without ai_access the fixed EmbeddingGemma is not installed and legacy retrieval remains active',
    () async {
      final entitlement = ValueNotifier<EntitlementSnapshot>(
        EntitlementSnapshot(
          status: EntitlementServiceStatus.active,
          aiAccess: false,
        ),
      );
      final aiEnabled = ValueNotifier<bool>(true);
      final coordinator = AiRuntimeAccessCoordinator(
        entitlementListenable: entitlement,
        readEntitlement: () => entitlement.value,
        settingsListenable: aiEnabled,
        readAiEnabled: () => aiEnabled.value,
        nativeAccessPlatform: _CloudEnabledAccessPlatform(),
        refreshEntitlement: () async {},
      );
      final repository = _TaskSelectionRepository(null);
      var nativeProvisionCalls = 0;
      const channel = MethodChannel('com.nihaisha.app/local_ai');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'ensureBundledEmbeddingModel') {
          nativeProvisionCalls++;
        }
        throw MissingPluginException('No Native model work is allowed here.');
      });

      try {
        await coordinator.initialize();
        expect(coordinator.canUseAi, isFalse);
        final app = await AiCloudEmbeddingAppRetrieval.createIfConfigured(
          accessCoordinator: coordinator,
          repository: repository,
        );
        expect(app, isNull);
        expect(nativeProvisionCalls, 0);
        expect(repository.modelConfigReads, 0);
      } finally {
        messenger.setMockMethodCallHandler(channel, null);
        coordinator.dispose();
        entitlement.dispose();
        aiEnabled.dispose();
      }
    },
  );

  test('unconfigured Embedding task selection returns null and never dispatches', () async {
    var dispatchCount = 0;
    final app = AiCloudEmbeddingAppRetrieval.forTesting(
      resolveIfConfigured: () async => null,
      retrieve: ({
        required requestId,
        required originalQuery,
        required embeddingQuery,
        required queryId,
        required topK,
      }) async {
        dispatchCount++;
        return _emptyBatch(
          requestId: requestId,
          originalQuery: originalQuery,
        );
      },
    );

    final result = await app.retrieveIfConfigured(
      requestId: 'request-1',
      originalQuery: 'history plus current turn',
      embeddingQuery: 'current turn only',
      queryId: 'embedding-query',
    );

    expect(result, isNull);
    expect(dispatchCount, 0);
  });

  test('explicit Local Embedding selection runs its Local retrieval path and ensures the index', () async {
    var localIndexEnsures = 0;
    var retrievalCalls = 0;
    final app = AiCloudEmbeddingAppRetrieval.forTesting(
      resolveIfConfigured: () async => _localEmbedding(),
      ensureIndex: () async {
        localIndexEnsures++;
        return true;
      },
      retrieve: ({
        required requestId,
        required originalQuery,
        required embeddingQuery,
        required queryId,
        required topK,
      }) async {
        retrievalCalls++;
        return _emptyBatch(
          requestId: requestId,
          originalQuery: originalQuery,
          queryId: queryId,
          embeddingQuery: embeddingQuery,
        );
      },
    );

    final result = await app.retrieveIfConfigured(
      requestId: 'request-2',
      originalQuery: 'history plus query',
      embeddingQuery: 'current turn only',
      queryId: 'embedding-query',
    );

    expect(localIndexEnsures, 1);
    expect(retrievalCalls, 1);
    expect(result?.status, CandidateEvidenceBatchStatus.missing);
    expect(result?.diagnostics, contains('AI_EMBEDDING_VECTOR_NO_MATCHES'));
  });

  test('Cloud Embedding selections are rejected before retrieval dispatch', () async {
    final app = AiCloudEmbeddingAppRetrieval.forTesting(
      resolveIfConfigured: () async => _cloudEmbedding(
        tokenizerId: 'unknown-provider-tokenizer',
        tokenizerRevision: 'unknown-revision',
      ),
      retrieve: ({
        required requestId,
        required originalQuery,
        required embeddingQuery,
        required queryId,
        required topK,
      }) async => throw StateError('must not dispatch'),
    );

    await expectLater(
      app.retrieveIfConfigured(
        requestId: 'request-3',
        originalQuery: 'query',
        embeddingQuery: 'query',
        queryId: 'embedding-query',
      ),
      throwsA(
        isA<AiCloudEmbeddingAppRetrievalException>().having(
          (error) => error.code,
          'code',
          'AI_EMBEDDING_RUNTIME_UNSUPPORTED',
        ),
      ),
    );
  });

  test('only the explicitly supplied current-turn text is passed to retrieval', () async {
    String? capturedOriginalQuery;
    String? capturedEmbeddingQuery;
    String? capturedQueryId;
    final app = AiCloudEmbeddingAppRetrieval.forTesting(
      resolveIfConfigured: () async => _localEmbedding(),
      retrieve: ({
        required requestId,
        required originalQuery,
        required embeddingQuery,
        required queryId,
        required topK,
      }) async {
        capturedOriginalQuery = originalQuery;
        capturedEmbeddingQuery = embeddingQuery;
        capturedQueryId = queryId;
        return _emptyBatch(
          requestId: requestId,
          originalQuery: originalQuery,
          queryId: queryId,
          embeddingQuery: embeddingQuery,
        );
      },
    );

    final result = await app.retrieveIfConfigured(
      requestId: 'request-4',
      originalQuery: 'earlier conversation history + current turn',
      embeddingQuery: 'current user-authored turn only',
      queryId: 'embedding-query',
    );

    expect(result, isNotNull);
    expect(capturedOriginalQuery, 'earlier conversation history + current turn');
    expect(capturedEmbeddingQuery, 'current user-authored turn only');
    expect(capturedEmbeddingQuery, isNot(contains('earlier conversation history')));
    expect(capturedQueryId, 'embedding-query');
  });

  test('rejects a retrieval result bound to a different query ID or text', () async {
    for (final mismatch in [
      (queryId: 'different-query-id', embeddingQuery: 'query'),
      (queryId: 'embedding-query', embeddingQuery: 'different query'),
    ]) {
      final app = AiCloudEmbeddingAppRetrieval.forTesting(
        resolveIfConfigured: () async => _localEmbedding(),
        retrieve: ({
          required requestId,
          required originalQuery,
          required embeddingQuery,
          required queryId,
          required topK,
        }) async => _emptyBatch(
          requestId: requestId,
          originalQuery: originalQuery,
          queryId: mismatch.queryId,
          embeddingQuery: mismatch.embeddingQuery,
        ),
      );

      await expectLater(
        app.retrieveIfConfigured(
          requestId: 'request-query-binding',
          originalQuery: 'original question',
          embeddingQuery: 'query',
          queryId: 'embedding-query',
        ),
        throwsA(
          isA<AiCloudEmbeddingAppRetrievalException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_EMBEDDING_RESULT_QUERY_MISMATCH',
          ),
        ),
      );
    }
  });

  test('missing active index fails instead of silently falling back', () async {
    final app = AiCloudEmbeddingAppRetrieval.forTesting(
      resolveIfConfigured: () async => _localEmbedding(),
      retrieve: ({
        required requestId,
        required originalQuery,
        required embeddingQuery,
        required queryId,
        required topK,
      }) async => _emptyBatch(
        requestId: requestId,
        originalQuery: originalQuery,
        diagnostics: const ['AI_EMBEDDING_VECTOR_INDEX_NOT_CONFIGURED'],
      ),
    );

    await expectLater(
      app.retrieveIfConfigured(
        requestId: 'request-5',
        originalQuery: 'query',
        embeddingQuery: 'query',
        queryId: 'embedding-query',
      ),
      throwsA(
        isA<AiCloudEmbeddingAppRetrievalException>().having(
          (error) => error.code,
          'code',
          'AI_EMBEDDING_VECTOR_INDEX_NOT_CONFIGURED',
        ),
      ),
    );
  });

  test('valid active index with zero matches is a normal empty batch', () async {
    final app = AiCloudEmbeddingAppRetrieval.forTesting(
      resolveIfConfigured: () async => _localEmbedding(),
      retrieve: ({
        required requestId,
        required originalQuery,
        required embeddingQuery,
        required queryId,
        required topK,
      }) async => _emptyBatch(
        requestId: requestId,
        originalQuery: originalQuery,
      ),
    );

    final result = await app.retrieveIfConfigured(
      requestId: 'request-6',
      originalQuery: 'query',
      embeddingQuery: 'query',
      queryId: 'embedding-query',
    );

    expect(result?.status, CandidateEvidenceBatchStatus.missing);
    expect(result?.diagnostics, contains('AI_EMBEDDING_VECTOR_NO_MATCHES'));
  });

  test('partial or unknown retrieval batches fail closed', () async {
    for (final status in [
      CandidateEvidenceBatchStatus.partial,
      CandidateEvidenceBatchStatus.unknown,
      CandidateEvidenceBatchStatus.failed,
    ]) {
      final app = AiCloudEmbeddingAppRetrieval.forTesting(
        resolveIfConfigured: () async => _localEmbedding(),
        retrieve: ({
          required requestId,
          required originalQuery,
          required embeddingQuery,
          required queryId,
          required topK,
        }) async => _emptyBatch(
          requestId: requestId,
          originalQuery: originalQuery,
          status: status,
          diagnostics: const ['INJECTED_INCOMPLETE_RETRIEVAL'],
        ),
      );

      await expectLater(
        app.retrieveIfConfigured(
          requestId: 'request-7',
          originalQuery: 'query',
          embeddingQuery: 'query',
          queryId: 'embedding-query',
        ),
        throwsA(isA<AiCloudEmbeddingAppRetrievalException>().having(
          (error) => error.code,
          'code',
          'AI_CLOUD_EMBEDDING_RETRIEVAL_INCOMPLETE',
        )),
      );
    }
  });
  test('returns immediately while initial Local index construction is pending', () async {
    var retrieveCalls = 0;
    var ensureCalls = 0;
    final app = AiCloudEmbeddingAppRetrieval.forTesting(
      resolveIfConfigured: () async => _localEmbedding(),
      ensureIndex: () async {
        ensureCalls++;
        return false;
      },
      retrieve: ({
        required requestId,
        required originalQuery,
        required embeddingQuery,
        required queryId,
        required topK,
      }) async {
        retrieveCalls++;
        return _emptyBatch(
          requestId: requestId,
          originalQuery: originalQuery,
          embeddingQuery: embeddingQuery,
          queryId: queryId,
        );
      },
    );

    final result = await app.retrieveIfConfigured(
      requestId: 'request-index-building',
      originalQuery: 'query',
      embeddingQuery: 'query',
      queryId: 'embedding-query',
    );

    expect(result, isNull);
    expect(ensureCalls, 1);
    expect(retrieveCalls, 0);
  });

  test('preserves stable ArgumentError codes from Local Embedding retrieval', () async {
    final app = AiCloudEmbeddingAppRetrieval.forTesting(
      resolveIfConfigured: () async => _localEmbedding(),
      retrieve: ({
        required requestId,
        required originalQuery,
        required embeddingQuery,
        required queryId,
        required topK,
      }) async => throw ArgumentError('AI_LOCAL_EMBEDDING_INPUT_INVALID'),
    );

    await expectLater(
      app.retrieveIfConfigured(
        requestId: 'request-argument-error',
        originalQuery: 'query',
        embeddingQuery: 'query',
        queryId: 'embedding-query',
      ),
      throwsA(
        isA<AiCloudEmbeddingAppRetrievalException>().having(
          (error) => error.code,
          'code',
          'AI_LOCAL_EMBEDDING_INPUT_INVALID',
        ),
      ),
    );
  });

  test(
    'Pro retrieval auto-binds the fixed Local EmbeddingGemma without Cloud embedding dispatch',
    () async {
      sqfliteFfiInit();
      final databaseDirectory = await Directory.systemTemp.createTemp(
        'yanji-local-embedding-app-index-test-',
      );
      // ignore: invalid_use_of_visible_for_testing_member
      DatabaseHelper.configureTestDatabase(
        'yanji-local-embedding-app-index-test.db',
        factory: databaseFactoryFfi,
        directoryPath: databaseDirectory.path,
      );

      final resolved = _localEmbedding();
      final asset = resolved.localAsset!;
      final model = resolved.modelConfig!;
      final repository = AiModelConfigRepository();
      final credentialStorage = _MemoryCredentialStorage();
      // ignore: invalid_use_of_visible_for_testing_member
      final vault = AiCredentialVault.forTesting(
        storage: credentialStorage,
        platform: TargetPlatform.windows,
      );
      final entitlement = ValueNotifier<EntitlementSnapshot>(
        EntitlementSnapshot(
          status: EntitlementServiceStatus.active,
          aiAccess: true,
        ),
      );
      final aiEnabled = ValueNotifier<bool>(true);
      final coordinator = AiRuntimeAccessCoordinator(
        entitlementListenable: entitlement,
        readEntitlement: () => entitlement.value,
        settingsListenable: aiEnabled,
        readAiEnabled: () => aiEnabled.value,
        nativeAccessPlatform: _CloudEnabledAccessPlatform(),
        refreshEntitlement: () async {},
      );
      final sourceCatalog = _MutableSyntheticSourceCatalog();
      const channel = MethodChannel('com.nihaisha.app/local_ai');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final methodCalls = <String>[];
      var embeddingDispatches = 0;
      int? failEmbeddingDispatchAt;
      AiCloudEmbeddingAppRetrieval? app;
      final completedBuilds = StreamController<void>.broadcast();
      final failedBuilds = StreamController<void>.broadcast();

      final tokenizerBytes = Uint8List.fromList(
        gzip.decode(
          File('test/fixtures/embeddinggemma2-tokenizer.model.gz')
              .readAsBytesSync(),
        ),
      );

      messenger.setMockMethodCallHandler(channel, (call) async {
        methodCalls.add(call.method);
        switch (call.method) {
          case 'ensureBundledEmbeddingModel':
            return _managedEmbeddingPayload();
          case 'readEmbeddingTokenizerModel':
            return tokenizerBytes;
          case 'loadEmbeddingModel':
            final identity = call.arguments as Map<Object?, Object?>;
            return <String, Object?>{
              'loaded': true,
              'model_config_id': identity['model_config_id'],
              'local_asset_id': identity['local_asset_id'],
              'model_fingerprint': identity['model_fingerprint'],
            };
          case 'embedLocalBatch':
            embeddingDispatches++;
            if (failEmbeddingDispatchAt != null &&
                embeddingDispatches == failEmbeddingDispatchAt) {
              throw PlatformException(
                code: 'LOCAL_AI_ERROR',
                message:
                    'REASONING_PENDING_TURN_MUST_BE_FINALIZED_OR_REJECTED',
              );
            }
            final request = call.arguments as Map<Object?, Object?>;
            final inputs = request['inputs'] as List<Object?>;
            return <String, Object?>{
              'model_config_id': request['model_config_id'],
              'local_asset_id': request['local_asset_id'],
              'model_fingerprint': request['model_fingerprint'],
              'dimension': 768,
              'normalization': 'l2',
              'purpose': request['purpose'],
              'vectors': List<List<double>>.generate(
                inputs.length,
                (_) {
                  final vector = List<double>.filled(768, 0);
                  vector[0] = 1;
                  return vector;
                },
              ),
            };
          case 'releaseEmbeddingModel':
            return null;
          default:
            throw MissingPluginException(
              'Unexpected Local AI method: ${call.method}',
            );
        }
      });

      try {
        await coordinator.initialize();
        expect(coordinator.canUseAi, isTrue);
        app = await AiCloudEmbeddingAppRetrieval.createIfConfigured(
          accessCoordinator: coordinator,
          repository: repository,
          credentialVault: vault,
          sourceCatalog: sourceCatalog,
          onIndexBuildProgress: (progress) {
            if (progress.phase == AiEmbeddingIndexBuildPhase.completed) {
              completedBuilds.add(null);
            } else if (progress.phase == AiEmbeddingIndexBuildPhase.failed) {
              failedBuilds.add(null);
            }
          },
        );
        expect(app, isNotNull);
        expect(methodCalls, contains('ensureBundledEmbeddingModel'));
        expect(methodCalls, isNot(contains('importEmbeddingModel')));
        final persistedSelection =
            await repository.getTaskSelection(AiTaskKind.embedding);
        expect(persistedSelection, isNull);
        final autoConfig = await repository.getModelConfig(
          'model_embeddinggemma2_text_270m_8c9f652',
        );
        expect(autoConfig?.runtimeKind, AiRuntimeKind.local);
        expect(autoConfig?.maxInputTokens, 512);
        expect(autoConfig?.embeddingDimension, 768);
        expect(autoConfig?.maxBatchItems, 1);

        Future<CandidateEvidenceBatch?> retrieve(String suffix) =>
            app!.retrieveIfConfigured(
              requestId: 'local-app-index-request-$suffix',
              originalQuery: 'Which synthetic passage describes a blue vessel?',
              embeddingQuery: 'blue vessel beside a river stone',
              queryId: 'local-app-index-query-$suffix',
              topK: 2,
            );

        final firstBuildCompleted = completedBuilds.stream.first;
        final first = await retrieve('first');
        expect(first, isNull);
        expect(embeddingDispatches, 0);
        app!.startPendingIndexBuild();
        await firstBuildCompleted.timeout(const Duration(seconds: 30));

        final firstSnapshot = await AiVectorIndexStore().loadActiveSnapshot();
        expect(firstSnapshot, isNotNull);
        expect(
          firstSnapshot!.generation.status,
          AiEmbeddingIndexGenerationStatus.active,
        );
        expect(
          firstSnapshot.generation.modelConfigId,
          model.modelConfigId,
        );
        expect(
          firstSnapshot.generation.modelFingerprint,
          asset.sha256,
        );
        expect(embeddingDispatches, greaterThanOrEqualTo(2));

        final dispatchesAfterBuild = embeddingDispatches;
        final second = await retrieve('second');
        expect(second?.status, CandidateEvidenceBatchStatus.retrieved);
        expect(second?.candidates, hasLength(2));
        expect(
          second!.candidates.map((candidate) => candidate.localBacklink),
          everyElement(startsWith('knowledge://')),
        );
        expect(
          second.candidates.map((candidate) => candidate.hasLocalBacklink),
          everyElement(isTrue),
        );
        expect(
          second.candidates.map((candidate) => candidate.verificationStatus),
          everyElement('UNKNOWN'),
        );
        final secondSnapshot = await AiVectorIndexStore().loadActiveSnapshot();
        expect(secondSnapshot, isNotNull);
        expect(
          secondSnapshot!.generation.generationId,
          firstSnapshot.generation.generationId,
        );
        expect(
          secondSnapshot.generation.sourceSnapshotHash,
          firstSnapshot.generation.sourceSnapshotHash,
        );
        expect(embeddingDispatches, dispatchesAfterBuild + 1);

        sourceCatalog.sourceVersion = 'synthetic-source-v2';
        final refreshCompleted = completedBuilds.stream.first;
        final third = await retrieve('refreshed');
        expect(third, isNull);
        app.startPendingIndexBuild();
        await refreshCompleted.timeout(const Duration(seconds: 30));
        final thirdSnapshot = await AiVectorIndexStore().loadActiveSnapshot();
        expect(thirdSnapshot, isNotNull);
        expect(
          thirdSnapshot!.generation.status,
          AiEmbeddingIndexGenerationStatus.active,
        );
        expect(
          thirdSnapshot.generation.generationId,
          isNot(firstSnapshot.generation.generationId),
        );
        expect(
          thirdSnapshot.generation.sourceSnapshotHash,
          isNot(firstSnapshot.generation.sourceSnapshotHash),
        );
        final fourth = await retrieve('after-refresh');
        expect(fourth?.status, CandidateEvidenceBatchStatus.retrieved);

        // An ACTIVE generation built under another index schema version is not
        // a current index identity. Readiness compares metadata only and
        // queues a rebuild instead of reusing the foreign generation.
        final db = await DatabaseHelper.instance.database;
        const foreignSchemaGenerationId = 'legacy-index-schema-2-generation';
        final currentActiveGenerationId = thirdSnapshot.generation.generationId;
        expect(currentActiveGenerationId, isNot(foreignSchemaGenerationId));
        await db.transaction((txn) async {
          await txn.update(
            'ai_embedding_vectors',
            {'generation_id': foreignSchemaGenerationId},
            where: 'generation_id = ?',
            whereArgs: [currentActiveGenerationId],
          );
          await txn.update(
            'ai_embedding_index_generations',
            {
              'generation_id': foreignSchemaGenerationId,
              'index_schema_version': 2,
            },
            where: 'generation_id = ?',
            whereArgs: [currentActiveGenerationId],
          );
        });
        final schemaRebuildCompleted = completedBuilds.stream.first;
        final afterSchemaDrift = await retrieve('after-schema-drift');
        expect(afterSchemaDrift, isNull);
        app.startPendingIndexBuild();
        await schemaRebuildCompleted.timeout(const Duration(seconds: 30));
        final schemaSnapshot = await AiVectorIndexStore().loadActiveSnapshot();
        expect(schemaSnapshot, isNotNull);
        expect(
          schemaSnapshot!.generation.indexSchemaVersion,
          AiEmbeddingIndexBuildService.indexSchemaVersion,
        );
        expect(
          schemaSnapshot.generation.generationId,
          isNot(foreignSchemaGenerationId),
        );
        expect(
          (await AiVectorIndexStore().getGeneration(foreignSchemaGenerationId))
              ?.status,
          AiEmbeddingIndexGenerationStatus.retired,
        );
        final afterSchemaRebuild = await retrieve('after-schema-rebuild');
        expect(
          afterSchemaRebuild?.status,
          CandidateEvidenceBatchStatus.retrieved,
        );

        expect(methodCalls, contains('readEmbeddingTokenizerModel'));
        expect(embeddingDispatches, greaterThan(dispatchesAfterBuild + 1));
        expect(credentialStorage.values, isEmpty);

        // A user reasoning turn interleaved with the background build makes
        // Native reject the next Embedding batch with the transient
        // pending-turn guard. The verified staged generation must stay
        // resumable (BUILDING) instead of FAILED, the old ACTIVE generation
        // stays active, and the next natural turn resumes the build.
        sourceCatalog.sourceVersion = 'synthetic-source-v3';
        final interruptedBuildFailed = failedBuilds.stream.first;
        final dispatchesBeforeInterruption = embeddingDispatches;
        failEmbeddingDispatchAt = dispatchesBeforeInterruption + 2;
        final interruptedTurn = await retrieve('interrupted-turn');
        expect(interruptedTurn, isNull);
        app.startPendingIndexBuild();
        await interruptedBuildFailed.timeout(const Duration(seconds: 30));
        failEmbeddingDispatchAt = null;
        final interruptedIdentity =
            AiLocalEmbeddingIndexModelIdentity.fromResolved(_localEmbedding());
        const chunkingVersion = AiEmbeddingChunker.defaultChunkingVersion;
        final interruptedSnapshotHash =
            computeAiEmbeddingSourceSnapshotHash(await sourceCatalog.load());
        final interruptedGenerationId =
            AiEmbeddingIndexBuildService.stableLocalGenerationId(
          model: interruptedIdentity,
          sourceSnapshotHash: interruptedSnapshotHash,
          chunkingVersion: chunkingVersion,
        );
        expect(
          (await AiVectorIndexStore().getGeneration(interruptedGenerationId))
              ?.status,
          AiEmbeddingIndexGenerationStatus.building,
        );
        expect(
          (await AiVectorIndexStore().loadActiveSnapshot())
              ?.generation
              .generationId,
          schemaSnapshot.generation.generationId,
        );

        final resumeCompleted = completedBuilds.stream.first;
        final resumeTurn = await retrieve('resume-turn');
        expect(resumeTurn, isNull);
        app.startPendingIndexBuild();
        await resumeCompleted.timeout(const Duration(seconds: 30));
        final resumedSnapshot = await AiVectorIndexStore().loadActiveSnapshot();
        expect(resumedSnapshot, isNotNull);
        expect(
          resumedSnapshot!.generation.generationId,
          interruptedGenerationId,
        );
        expect(
          resumedSnapshot.generation.sourceSnapshotHash,
          interruptedSnapshotHash,
        );
        final afterResume = await retrieve('after-resume');
        expect(afterResume?.status, CandidateEvidenceBatchStatus.retrieved);

        // Revoking the single ai_access entitlement after a successful Local
        // index build must stop the next query before the Native dispatch.
        entitlement.value = EntitlementSnapshot(
          status: EntitlementServiceStatus.active,
          aiAccess: false,
        );
        await coordinator.synchronize();
        final dispatchesBeforeRevocation = embeddingDispatches;
        await expectLater(
          retrieve('revoked'),
          throwsA(
            isA<AiCloudEmbeddingAppRetrievalException>().having(
              (error) => error.code,
              'code',
              'AI_LOCAL_ACCESS_UNAVAILABLE',
            ),
          ),
        );
        expect(embeddingDispatches, dispatchesBeforeRevocation);
          expect(credentialStorage.values, isEmpty);

        // Restore the entitlement, then disable only the user's global AI
        // preference. The same production App path must stop before Native.
        entitlement.value = EntitlementSnapshot(
          status: EntitlementServiceStatus.active,
          aiAccess: true,
        );
        await coordinator.synchronize();
        expect(coordinator.canUseAi, isTrue);

        aiEnabled.value = false;
        await coordinator.synchronize();
        expect(coordinator.canUseAi, isFalse);
        final dispatchesBeforePreferenceOff = embeddingDispatches;
        await expectLater(
          retrieve('ai-disabled'),
          throwsA(
            isA<AiCloudEmbeddingAppRetrievalException>().having(
              (error) => error.code,
              'code',
              'AI_LOCAL_ACCESS_UNAVAILABLE',
            ),
          ),
        );
        expect(embeddingDispatches, dispatchesBeforePreferenceOff);
          expect(credentialStorage.values, isEmpty);
      } finally {
        app?.dispose();
        await completedBuilds.close();
        await failedBuilds.close();
        messenger.setMockMethodCallHandler(channel, null);
        coordinator.dispose();
        entitlement.dispose();
        aiEnabled.dispose();
        // ignore: invalid_use_of_visible_for_testing_member
        await DatabaseHelper.closeTestDatabase();
        if (await databaseDirectory.exists()) {
          await databaseDirectory.delete(recursive: true);
        }
      }
    },
  );

}
