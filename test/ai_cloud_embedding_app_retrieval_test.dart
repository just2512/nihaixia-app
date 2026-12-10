import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:nihaisha_app/licensing/ai_model_access_platform.dart';
import 'package:nihaisha_app/data/ai_model_config_repository.dart';
import 'package:nihaisha_app/data/ai_cloud_reasoning_consent_repository.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/models/ai_evidence.dart';
import 'package:nihaisha_app/models/ai_embedding_index_generation.dart';
import 'package:nihaisha_app/models/ai_local_model_asset.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_cloud_embedding_app_retrieval.dart';
import 'package:nihaisha_app/services/ai_embedding_classic_source_catalog.dart';
import 'package:nihaisha_app/services/ai_embedding_chunker.dart';
import 'package:nihaisha_app/services/ai_cloud_embedding_adapter.dart';
import 'package:nihaisha_app/services/ai_local_embedding_gateway_adapter.dart';
import 'package:nihaisha_app/services/ai_cl100k_base_tokenizer.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';
import 'package:nihaisha_app/services/ai_credential_vault.dart';
import 'package:nihaisha_app/services/ai_http_transport.dart';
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
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
  const revision = '8c9f652b5233a80313d5c848f3656e492cf0397f';
  final asset = AiLocalModelAsset(
    localAssetId: 'local-embedding-asset',
    modelIdentifier: 'local-embedding-id',
    taskKind: AiTaskKind.embedding,
    runtimeAdapterId: AiLocalEmbeddingGatewayAdapter.adapterIdentity,
    modelFormat: AiLocalEmbeddingGatewayAdapter.protocolIdentity,
    privateRelativePath: 'ai_models/embedding/model.litertlm',
    byteLength: 1024,
    sha256: fingerprint,
    manifestJson: '{}',
    installStatus: 'installed',
    modelRevision: revision,
    tokenizerId: 'embeddinggemma_sentencepiece',
    tokenizerRevision: revision,
    maxInputTokens: 512,
    embeddingDimension: 3,
    embeddingNormalization: 'l2',
    maxBatchItems: 8,
  );
  final model = AiModelConfig(
    modelConfigId: 'local-embedding-model',
    displayName: 'Local Embedding',
    taskKind: AiTaskKind.embedding,
    runtimeKind: AiRuntimeKind.local,
    modelIdentifier: asset.modelIdentifier,
    localAssetId: asset.localAssetId,
    modelRevision: revision,
    modelFingerprint: fingerprint,
    tokenizerId: asset.tokenizerId,
    tokenizerRevision: revision,
    maxInputTokens: 512,
    embeddingDimension: 3,
    embeddingNormalization: 'l2',
    maxBatchItems: 8,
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

class _ClosableHttpClient extends http.BaseClient {
  bool closed = false;
  int requestCount = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requestCount++;
    throw StateError('NETWORK_NOT_EXPECTED_IN_COMPOSITION_TEST');
  }

  @override
  void close() {
    closed = true;
  }
}

class _ConfiguredCloudEmbeddingRepository extends AiModelConfigRepository {
  _ConfiguredCloudEmbeddingRepository({
    required this.selection,
    required this.model,
    required this.provider,
  });

  final AiTaskModelSelection selection;
  final AiModelConfig model;
  final AiProviderConfig provider;

  @override
  Future<AiTaskModelSelection?> getTaskSelection(AiTaskKind taskKind) async =>
      taskKind == AiTaskKind.embedding ? selection : null;

  @override
  Future<AiModelConfig?> getModelConfig(String modelConfigId) async =>
      modelConfigId == model.modelConfigId ? model : null;

  @override
  Future<AiProviderConfig?> getProvider(String providerId) async =>
      providerId == provider.providerId ? provider : null;
}

class _MutableSyntheticCloudSourceCatalog extends AiEmbeddingClassicSourceCatalog {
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

class _EmbeddingAppHttpClient extends http.BaseClient {
  int requestCount = 0;
  int? failOnRequestNumber;
  bool closed = false;
  final List<Uri> requestedUris = <Uri>[];
  final List<String> requestedMethods = <String>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requestCount++;
    requestedUris.add(request.url);
    requestedMethods.add(request.method);
    if (requestCount == failOnRequestNumber) {
      throw StateError('SYNTHETIC_EMBEDDING_PROVIDER_FAILURE');
    }
    final vectors = requestCount == 1 || requestCount == 4
        ? <List<double>>[
            <double>[1, 0, 0],
            <double>[0.8, 0.6, 0],
          ]
        : <List<double>>[
            <double>[1, 0, 0],
          ];
    final body = jsonEncode({
      'model': 'embedding-model-id',
      'data': [
        for (var index = 0; index < vectors.length; index++)
          {'index': index, 'embedding': vectors[index]},
      ],
    });
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode(body)),
      200,
      headers: const {'content-type': 'application/json'},
    );
  }

  @override
  void close() {
    closed = true;
  }
}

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
      ensureIndex: () async => localIndexEnsures++,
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

  test('unknown tokenizer identity fails before any Cloud retrieval', () async {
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
          'AI_EMBEDDING_TOKENIZER_IDENTITY_UNSUPPORTED',
        ),
      ),
    );
  });

  test('only the explicitly supplied current-turn text is passed to retrieval', () async {
    String? capturedOriginalQuery;
    String? capturedEmbeddingQuery;
    String? capturedQueryId;
    final app = AiCloudEmbeddingAppRetrieval.forTesting(
      resolveIfConfigured: () async => _cloudEmbedding(),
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
        resolveIfConfigured: () async => _cloudEmbedding(),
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
      resolveIfConfigured: () async => _cloudEmbedding(),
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
      resolveIfConfigured: () async => _cloudEmbedding(),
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
        resolveIfConfigured: () async => _cloudEmbedding(),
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
  test(
    'Cloud App retrieval builds, reuses and refreshes its active index',
    () async {
      sqfliteFfiInit();
      final databaseDirectory = await Directory.systemTemp.createTemp(
        'yanji-cloud-embedding-app-index-test-',
      );
      // ignore: invalid_use_of_visible_for_testing_member
      DatabaseHelper.configureTestDatabase(
        'yanji-cloud-embedding-app-index-test.db',
        factory: databaseFactoryFfi,
        directoryPath: databaseDirectory.path,
      );

      // ignore: invalid_use_of_visible_for_testing_member
      final vault = AiCredentialVault.forTesting(
        storage: _MemoryCredentialStorage(),
        platform: TargetPlatform.windows,
      );
      final credentialReference =
          await vault.createCredential('synthetic-test-credential');
      final provider = AiProviderConfig(
        providerId: 'cloud-app-index-provider',
        displayName: 'Cloud App index Provider',
        protocolAdapterId: AiOpenAiEmbeddingAdapter.adapterIdentity,
        baseUrl: 'https://api.example.test/v1',
        credentialRef: credentialReference,
      );
      final model = AiModelConfig(
        modelConfigId: 'cloud-app-index-model',
        displayName: 'Cloud App index model',
        taskKind: AiTaskKind.embedding,
        runtimeKind: AiRuntimeKind.cloud,
        modelIdentifier: 'embedding-model-id',
        providerId: provider.providerId,
        apiProtocolId: AiOpenAiEmbeddingAdapter.protocolIdentity,
        modelFingerprint: 'cloud-app-index-fingerprint',
        tokenizerId: AiCl100kBaseTokenizer.tokenizerId,
        tokenizerRevision: AiCl100kBaseTokenizer.tokenizerRevision,
        maxInputTokens: 8192,
        embeddingDimension: 3,
        embeddingNormalization: 'l2',
        maxBatchItems: 16,
      );
      final repository = AiModelConfigRepository();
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
      final consentRepository = AiCloudReasoningConsentRepository();
      final httpClient = _EmbeddingAppHttpClient();
      final transport = AiHttpTransport(client: httpClient);
      final sourceCatalog = _MutableSyntheticCloudSourceCatalog();
      AiCloudEmbeddingAppRetrieval? app;

      try {
        await repository.saveProvider(provider);
        await repository.saveModelConfig(model);
        await repository.saveTaskSelection(
          AiTaskModelSelection(
            taskKind: AiTaskKind.embedding,
            selectionMode: AiTaskModelSelectionMode.explicit,
            modelConfigId: model.modelConfigId,
          ),
        );
        await consentRepository.saveForProvider(
          provider,
          allowUserText: true,
          allowSessionState: false,
          allowKnowledge: true,
        );
        await coordinator.initialize();
        app = await AiCloudEmbeddingAppRetrieval.createIfConfigured(
          accessCoordinator: coordinator,
          repository: repository,
          credentialVault: vault,
          httpTransport: transport,
          sourceCatalog: sourceCatalog,
        );
        expect(app, isNotNull);

        Future<CandidateEvidenceBatch?> retrieve(String suffix) =>
            app!.retrieveIfConfigured(
              requestId: 'cloud-app-index-request-$suffix',
              originalQuery: 'Which synthetic passage describes a blue vessel?',
              embeddingQuery: 'blue vessel beside a river stone',
              queryId: 'cloud-app-index-query-$suffix',
              topK: 2,
            );

        final first = await retrieve('first');
        expect(first?.status, CandidateEvidenceBatchStatus.retrieved);
        expect(first?.candidates, hasLength(2));
        final firstSnapshot = await AiVectorIndexStore().loadActiveSnapshot();
        expect(firstSnapshot, isNotNull);
        expect(
          firstSnapshot!.generation.status,
          AiEmbeddingIndexGenerationStatus.active,
        );
        expect(httpClient.requestCount, 2);

        final second = await retrieve('second');
        expect(second?.status, CandidateEvidenceBatchStatus.retrieved);
        expect(second?.candidates, hasLength(2));
        final secondSnapshot = await AiVectorIndexStore().loadActiveSnapshot();
        expect(secondSnapshot, isNotNull);
        expect(
          secondSnapshot!.generation.sourceSnapshotHash,
          firstSnapshot.generation.sourceSnapshotHash,
        );
        expect(httpClient.requestCount, 3);

        sourceCatalog.sourceVersion = 'synthetic-source-v2';
        final third = await retrieve('third');
        expect(third?.status, CandidateEvidenceBatchStatus.retrieved);
        expect(third?.candidates, hasLength(2));
        final thirdSnapshot = await AiVectorIndexStore().loadActiveSnapshot();
        expect(thirdSnapshot, isNotNull);
        expect(
          thirdSnapshot!.generation.status,
          AiEmbeddingIndexGenerationStatus.active,
        );
        expect(
          thirdSnapshot.generation.sourceSnapshotHash,
          isNot(firstSnapshot.generation.sourceSnapshotHash),
        );
        expect(httpClient.requestCount, 5);

        // A stale source snapshot must never replace the previous ACTIVE
        // generation when the rebuild fails. The current query must stop
        // before dispatching its query-embedding request.
        sourceCatalog.sourceVersion = 'synthetic-source-v3';
        httpClient.failOnRequestNumber = 6;
        await expectLater(
          retrieve('failed-refresh'),
          throwsA(isA<AiCloudEmbeddingAppRetrievalException>()),
        );
        final afterFailedRefresh =
            await AiVectorIndexStore().loadActiveSnapshot();
        expect(afterFailedRefresh, isNotNull);
        expect(
          afterFailedRefresh!.generation.status,
          AiEmbeddingIndexGenerationStatus.active,
        );
        expect(
          afterFailedRefresh.generation.generationId,
          thirdSnapshot.generation.generationId,
        );
        expect(
          afterFailedRefresh.generation.sourceSnapshotHash,
          thirdSnapshot.generation.sourceSnapshotHash,
        );
        expect(
          afterFailedRefresh.generation.sourceSnapshotHash,
          isNot(computeAiEmbeddingSourceSnapshotHash(
            await sourceCatalog.load(),
          )),
        );
        expect(
          httpClient.requestCount,
          6,
          reason: 'A failed index build must stop before query embedding.',
        );
        expect(httpClient.requestedMethods, everyElement('POST'));
        expect(
          httpClient.requestedUris.every((uri) => uri.path == '/v1/embeddings'),
          isTrue,
        );
      } finally {
        app?.dispose();
        if (app == null) transport.close();
        coordinator.dispose();
        entitlement.dispose();
        aiEnabled.dispose();
        // ignore: invalid_use_of_visible_for_testing_member
        await DatabaseHelper.closeTestDatabase();
        if (await databaseDirectory.exists()) {
          await databaseDirectory.delete(recursive: true);
        }
      }
      expect(httpClient.closed, isTrue);
    },
  );

  test(
    'Cloud factory uses injected Vault and owns the supplied transport',
    () async {
      // ignore: invalid_use_of_visible_for_testing_member
      final vault = AiCredentialVault.forTesting(
        storage: _MemoryCredentialStorage(),
        platform: TargetPlatform.windows,
      );
      final credentialReference =
          await vault.createCredential('synthetic-test-credential');
      final provider = AiProviderConfig(
        providerId: 'cloud-app-composition-provider',
        displayName: 'Cloud App composition Provider',
        protocolAdapterId: AiOpenAiEmbeddingAdapter.adapterIdentity,
        baseUrl: 'https://api.example.test/v1',
        credentialRef: credentialReference,
      );
      final model = AiModelConfig(
        modelConfigId: 'cloud-app-composition-model',
        displayName: 'Cloud App composition model',
        taskKind: AiTaskKind.embedding,
        runtimeKind: AiRuntimeKind.cloud,
        modelIdentifier: 'embedding-model-id',
        providerId: provider.providerId,
        apiProtocolId: AiOpenAiEmbeddingAdapter.protocolIdentity,
        modelFingerprint: 'composition-model-fingerprint',
        tokenizerId: AiCl100kBaseTokenizer.tokenizerId,
        tokenizerRevision: AiCl100kBaseTokenizer.tokenizerRevision,
        maxInputTokens: 8192,
        embeddingDimension: 3,
        embeddingNormalization: 'l2',
        maxBatchItems: 16,
      );
      final repository = _ConfiguredCloudEmbeddingRepository(
        selection: AiTaskModelSelection(
          taskKind: AiTaskKind.embedding,
          selectionMode: AiTaskModelSelectionMode.explicit,
          modelConfigId: model.modelConfigId,
        ),
        model: model,
        provider: provider,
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
      final client = _ClosableHttpClient();
      final transport = AiHttpTransport(client: client);
      AiCloudEmbeddingAppRetrieval? app;

      try {
        await coordinator.initialize();
        app = await AiCloudEmbeddingAppRetrieval.createIfConfigured(
          accessCoordinator: coordinator,
          repository: repository,
          credentialVault: vault,
          httpTransport: transport,
          sourceCatalog: const AiEmbeddingClassicSourceCatalog(),
        );
        expect(app, isNotNull);
        expect(client.closed, isFalse);
      } finally {
        app?.dispose();
        if (app == null) transport.close();
        coordinator.dispose();
        entitlement.dispose();
        aiEnabled.dispose();
      }

      expect(client.closed, isTrue);
    },
  );


  test(
    'production Local App composition builds and reuses its ACTIVE index without Cloud dispatch',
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
      final sourceCatalog = _MutableSyntheticCloudSourceCatalog();
      final httpClient = _ClosableHttpClient();
      final transport = AiHttpTransport(client: httpClient);
      const channel = MethodChannel('com.nihaisha.app/local_ai');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final methodCalls = <String>[];
      var embeddingDispatches = 0;
      AiCloudEmbeddingAppRetrieval? app;

      final tokenizerBytes = Uint8List.fromList(
        gzip.decode(
          File('test/fixtures/embeddinggemma2-tokenizer.model.gz')
              .readAsBytesSync(),
        ),
      );

      messenger.setMockMethodCallHandler(channel, (call) async {
        methodCalls.add(call.method);
        switch (call.method) {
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
            final request = call.arguments as Map<Object?, Object?>;
            final inputs = request['inputs'] as List<Object?>;
            return <String, Object?>{
              'model_config_id': request['model_config_id'],
              'local_asset_id': request['local_asset_id'],
              'model_fingerprint': request['model_fingerprint'],
              'dimension': 3,
              'normalization': 'l2',
              'purpose': request['purpose'],
              'vectors': List<List<double>>.generate(
                inputs.length,
                (_) => <double>[1, 0, 0],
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
        await repository.saveLocalAsset(asset);
        await repository.saveModelConfig(model);
        await repository.saveTaskSelection(
          AiTaskModelSelection(
            taskKind: AiTaskKind.embedding,
            selectionMode: AiTaskModelSelectionMode.explicit,
            modelConfigId: model.modelConfigId,
          ),
        );
        await coordinator.initialize();
        expect(coordinator.canUseAi, isTrue);
        app = await AiCloudEmbeddingAppRetrieval.createIfConfigured(
          accessCoordinator: coordinator,
          repository: repository,
          credentialVault: vault,
          httpTransport: transport,
          sourceCatalog: sourceCatalog,
        );
        expect(app, isNotNull);

        Future<CandidateEvidenceBatch?> retrieve(String suffix) =>
            app!.retrieveIfConfigured(
              requestId: 'local-app-index-request-$suffix',
              originalQuery: 'Which synthetic passage describes a blue vessel?',
              embeddingQuery: 'blue vessel beside a river stone',
              queryId: 'local-app-index-query-$suffix',
              topK: 2,
            );

        final first = await retrieve('first');
        expect(first?.status, CandidateEvidenceBatchStatus.retrieved);
        expect(first?.candidates, hasLength(2));
        expect(
          first!.candidates.map((candidate) => candidate.localBacklink),
          everyElement(startsWith('knowledge://')),
        );
        expect(
          first.candidates.map((candidate) => candidate.hasLocalBacklink),
          everyElement(isTrue),
        );
        expect(
          first.candidates.map((candidate) => candidate.verificationStatus),
          everyElement('UNKNOWN'),
        );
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

        final dispatchesAfterFirst = embeddingDispatches;
        final second = await retrieve('second');
        expect(second?.status, CandidateEvidenceBatchStatus.retrieved);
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
        expect(embeddingDispatches, dispatchesAfterFirst + 1);

        sourceCatalog.sourceVersion = 'synthetic-source-v2';
        final third = await retrieve('refreshed');
        expect(third?.status, CandidateEvidenceBatchStatus.retrieved);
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

        expect(methodCalls, contains('readEmbeddingTokenizerModel'));
        expect(embeddingDispatches, greaterThan(dispatchesAfterFirst + 1));
        expect(httpClient.requestCount, 0);
        expect(credentialStorage.values, isEmpty);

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
        expect(httpClient.requestCount, 0);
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
        expect(httpClient.requestCount, 0);
        expect(credentialStorage.values, isEmpty);
      } finally {
        app?.dispose();
        transport.close();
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
      expect(httpClient.closed, isTrue);
    },
  );

}
