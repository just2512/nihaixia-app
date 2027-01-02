import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/models/ai_embedding_index_generation.dart';
import 'package:nihaisha_app/models/ai_local_model_asset.dart';
import 'package:nihaisha_app/services/ai_local_embedding_gateway_adapter.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_cloud_embedding_adapter.dart';
import 'package:nihaisha_app/services/ai_embedding_candidate_evidence_mapper.dart';
import 'package:nihaisha_app/services/ai_embedding_chunker.dart';
import 'package:nihaisha_app/services/ai_embedding_index_build_service.dart';
import 'package:nihaisha_app/services/ai_model_gateway.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';
import 'package:nihaisha_app/services/ai_vector_index_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _FixedTokenCounter implements AiEmbeddingTokenCounter {
  _FixedTokenCounter({
    this.tokenizerId = 'tokenizer-a',
    this.tokenizerRevision = 'revision-1',
    this.count = 1,
    this.maxCharactersPerToken,
  });

  @override
  final String tokenizerId;

  @override
  final String tokenizerRevision;

  final int count;
  final int? maxCharactersPerToken;

  @override
  Future<int> countTokens(String text) async =>
      maxCharactersPerToken == null ? count : (text.length / maxCharactersPerToken!).ceil();
}

AiResolvedTaskModel _resolved({
  String providerId = 'provider-a',
  String modelConfigId = 'embedding-config-a',
  String modelIdentifier = 'embedding-model-v1',
  String modelFingerprint = 'fingerprint-a',
  String tokenizerId = 'tokenizer-a',
  String tokenizerRevision = 'revision-1',
  int dimension = 2,
  int maxInputTokens = 8,
  int maxBatchItems = 2,
  String normalization = 'l2',
}) {
  final provider = AiProviderConfig(
    providerId: providerId,
    displayName: 'Provider A',
    protocolAdapterId: AiOpenAiEmbeddingAdapter.adapterIdentity,
    baseUrl: 'https://api.example.test/v1',
    credentialRef: 'aicred:v1:opaque',
    enabled: true,
  );
  final model = AiModelConfig(
    modelConfigId: modelConfigId,
    displayName: 'Embedding A',
    taskKind: AiTaskKind.embedding,
    runtimeKind: AiRuntimeKind.cloud,
    modelIdentifier: modelIdentifier,
    providerId: providerId,
    apiProtocolId: AiOpenAiEmbeddingAdapter.protocolIdentity,
    enabled: true,
    modelFingerprint: modelFingerprint,
    tokenizerId: tokenizerId,
    tokenizerRevision: tokenizerRevision,
    maxInputTokens: maxInputTokens,
    embeddingDimension: dimension,
    embeddingNormalization: normalization,
    maxBatchItems: maxBatchItems,
  );
  return AiResolvedTaskModel(
    requestedTaskKind: AiTaskKind.embedding,
    selectionMode: AiTaskModelSelectionMode.explicit,
    modelConfig: model,
    provider: provider,
    credentialRef: provider.credentialRef,
  );
}

AiEmbeddingSourceDocument _source({
  required String sourceId,
  String content = '甲乙丙丁戊己庚辛',
}) =>
    AiEmbeddingSourceDocument.create(
      sourceId: sourceId,
      sourceVersion: 'source-v1',
      materialKind: 'classic_text',
      title: '条文 $sourceId',
      sourceKey: 'shanghan',
      sourceLabel: '伤寒论讲稿',
      localBacklink: 'shanghan:passage:assets/shanghan/clause_001.md',
      hasLocalBacklink: true,
      contentCompleteness: 'complete',
      content: content,
      assetId: 'assets/shanghan/clause_001.md',
    );

const _localFingerprint =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

AiResolvedTaskModel _localResolved({
  String fingerprint = _localFingerprint,
  String assetId = 'local-embedding-asset',
  String modelConfigId = 'local-embedding-config',
  String tokenizerId = 'embeddinggemma_sentencepiece',
  String tokenizerRevision = '8c9f652b5233a80313d5c848f3656e492cf0397f',
  int dimension = 2,
  int maxBatchItems = 2,
}) {
  final asset = AiLocalModelAsset(
    localAssetId: assetId,
    modelIdentifier: 'local-embedding-model',
    taskKind: AiTaskKind.embedding,
    runtimeAdapterId: AiLocalEmbeddingGatewayAdapter.adapterIdentity,
    modelFormat: AiLocalEmbeddingGatewayAdapter.protocolIdentity,
    privateRelativePath: 'ai_models/embedding/model.litertlm',
    byteLength: 1024,
    sha256: fingerprint,
    manifestJson: '{}',
    installStatus: 'installed',
    modelRevision: tokenizerRevision,
    tokenizerId: tokenizerId,
    tokenizerRevision: tokenizerRevision,
    maxInputTokens: 8,
    embeddingDimension: dimension,
    embeddingNormalization: 'l2',
    maxBatchItems: maxBatchItems,
  );
  final model = AiModelConfig(
    modelConfigId: modelConfigId,
    displayName: 'Local Embedding',
    taskKind: AiTaskKind.embedding,
    runtimeKind: AiRuntimeKind.local,
    modelIdentifier: asset.modelIdentifier,
    localAssetId: assetId,
    modelRevision: tokenizerRevision,
    modelFingerprint: fingerprint,
    tokenizerId: tokenizerId,
    tokenizerRevision: tokenizerRevision,
    maxInputTokens: 8,
    embeddingDimension: dimension,
    embeddingNormalization: 'l2',
    maxBatchItems: maxBatchItems,
  );
  return AiResolvedTaskModel(
    requestedTaskKind: AiTaskKind.embedding,
    selectionMode: AiTaskModelSelectionMode.explicit,
    modelConfig: model,
    localAsset: asset,
  );
}

AiLocalEmbeddingResponse _localResponse(
  AiLocalEmbeddingRequest request, {
  AiResolvedTaskModel? resolved,
}) {
  final model = resolved ?? _localResolved();
  final dimension = model.modelConfig!.embeddingDimension!;
  final vector = List<double>.filled(dimension, 0);
  vector[0] = 0.6;
  vector[1] = 0.8;
  return AiLocalEmbeddingResponse(
    modelConfigId: model.modelConfig!.modelConfigId,
    localAssetId: model.localAsset!.localAssetId,
    modelFingerprint: model.localAsset!.sha256,
    dimension: dimension,
    normalization: model.modelConfig!.embeddingNormalization!,
    purpose: request.purpose,
    vectors: List<List<double>>.generate(
      request.inputs.length,
      (_) => vector,
    ),
  );
}

AiCloudEmbeddingResponse _response(
  AiCloudEmbeddingRequest request, {
  String? reportedModel,
  bool omitReportedModel = false,
  int? dimension,
  String? normalization,
}) =>
    AiCloudEmbeddingResponse(
      embeddings: List<List<double>>.generate(
        request.inputs.length,
        (_) => const [0.6, 0.8],
      ),
      dimension: dimension ?? request.expectedModelIdentity!.dimension,
      normalization:
          normalization ?? request.expectedModelIdentity!.normalization,
      reportedModel: omitReportedModel
          ? null
          : reportedModel ?? request.expectedModelIdentity!.modelIdentifier,
      usage: null,
    );

void main() {
  late Directory directory;
  late AiVectorIndexStore store;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    AiEmbeddingChunkManifest.debugResetPublishedForQuery();
    directory = await Directory.systemTemp.createTemp('ai-index-build-');
    DatabaseHelper.configureTestDatabase(
      'index-build.db',
      factory: databaseFactoryFfi,
      directoryPath: directory.path,
    );
    store = AiVectorIndexStore();
  });

  tearDown(() async {
    AiEmbeddingChunkManifest.debugResetPublishedForQuery();
    await DatabaseHelper.closeTestDatabase();
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  });

  AiEmbeddingIndexBuildService service({
    AiResolvedTaskModel Function()? model,
    AiEmbeddingIndexBatchExecutor? executor,
    AiEmbeddingTokenCounter? tokenCounter,
    int maxCodeUnits = 4,
    int? commitGroupSize,
  }) {
    return AiEmbeddingIndexBuildService(
      store: store,
      resolveEmbeddingModel: () async => (model ?? _resolved)(),
      embedBatch: executor ??
          ({
            required AiCloudEmbeddingRequest request,
            required AiCloudEmbeddingDataScope dataScope,
          }) async {
            expect(dataScope, AiCloudEmbeddingDataScope.knowledge);
            return _response(request);
          },
      tokenCounter: tokenCounter ?? _FixedTokenCounter(),
      chunker: AiEmbeddingChunker(maxCodeUnits: maxCodeUnits),
      clock: () => DateTime.utc(2026, 12, 4),
      commitGroupSize:
          commitGroupSize ?? AiEmbeddingIndexBuildService.defaultCommitGroupSize,
    );
  }

  test('chunks, embeds in bounded batches and atomically activates one generation',
      () async {
    final requests = <AiCloudEmbeddingRequest>[];
    final scopes = <AiCloudEmbeddingDataScope>[];
    final builder = service(
      executor: ({
        required AiCloudEmbeddingRequest request,
        required AiCloudEmbeddingDataScope dataScope,
      }) async {
        requests.add(request);
        scopes.add(dataScope);
        return _response(request);
      },
    );

    final result = await builder.build(
      generationId: 'generation-a',
      sources: [
        _source(sourceId: 'source-b'),
        _source(sourceId: 'source-a'),
      ],
    );

    expect(result.sourceCount, 2);
    expect(result.chunkCount, 4);
    expect(result.batchCount, 2);
    expect(result.generation.status, AiEmbeddingIndexGenerationStatus.active);
    expect(requests, hasLength(2));
    expect(requests.every((request) => request.inputs.length == 2), isTrue);
    expect(
      scopes,
      everyElement(AiCloudEmbeddingDataScope.knowledge),
    );
    expect(
      requests.every((request) => request.expectedModelIdentity != null),
      isTrue,
    );

    final snapshot = await store.loadActiveSnapshot();
    expect(snapshot, isNotNull);
    final activeSnapshot = snapshot!;
    expect(activeSnapshot.generation.generationId, 'generation-a');
    expect(activeSnapshot.vectors, hasLength(4));
    expect(
      activeSnapshot.vectors.map((record) => record.sourceId).toSet(),
      {'source-a', 'source-b'},
    );
  });

  test('publishes the exact build-time chunk manifest for the first query',
      () async {
    final builder = service(
      tokenCounter: _FixedTokenCounter(count: 3),
    );
    final result = await builder.build(
      generationId: 'generation-publish',
      sources: [
        _source(sourceId: 'source-b'),
        _source(sourceId: 'source-a'),
      ],
    );

    final published = AiEmbeddingChunkManifest.debugPublishedForQuery;
    expect(published, isNotNull);
    expect(published!.key.generationId, result.generation.generationId);
    expect(
      published.key.sourceSnapshotHash,
      result.generation.sourceSnapshotHash,
    );
    expect(published.key.modelConfigId, 'embedding-config-a');
    expect(published.key.modelFingerprint, 'fingerprint-a');
    expect(published.key.dimension, 2);
    expect(published.key.normalization, AiEmbeddingNormalization.l2);
    expect(published.key.tokenizerId, 'tokenizer-a');
    expect(published.key.tokenizerRevision, 'revision-1');
    expect(
      published.key.chunkingVersion,
      AiEmbeddingChunker.defaultChunkingVersion,
    );
    expect(published.key.maxInputTokens, 8);
    expect(
      published.key.indexSchemaVersion,
      AiEmbeddingIndexBuildService.indexSchemaVersion,
    );
    expect(published.entries, hasLength(result.chunkCount));
    expect(published.entries.every((entry) => entry.tokenCount == 3), isTrue);
    expect(
      AiEmbeddingChunkManifest.publishedForQuery(published.key),
      same(published),
    );
    expect(
      AiEmbeddingChunkManifest.publishedForQuery(
        AiEmbeddingChunkManifestKey(
          generationId: 'generation-other',
          sourceSnapshotHash: published.key.sourceSnapshotHash,
          modelConfigId: published.key.modelConfigId,
          modelFingerprint: published.key.modelFingerprint,
          dimension: published.key.dimension,
          normalization: published.key.normalization,
          tokenizerId: published.key.tokenizerId,
          tokenizerRevision: published.key.tokenizerRevision,
          chunkingVersion: published.key.chunkingVersion,
          maxInputTokens: published.key.maxInputTokens,
          indexSchemaVersion: published.key.indexSchemaVersion,
        ),
      ),
      isNull,
    );
  });

  test(
    'an older overlapping build cannot replace a newer ACTIVE generation',
    () async {
      await service().build(
        generationId: 'generation-initial',
        sources: [_source(sourceId: 'source-initial')],
      );
      final embedStarted = Completer<void>();
      final releaseOlderBuild = Completer<void>();

      final olderBuilder = service(
        executor: ({
          required AiCloudEmbeddingRequest request,
          required AiCloudEmbeddingDataScope dataScope,
        }) async {
          if (!embedStarted.isCompleted) embedStarted.complete();
          await releaseOlderBuild.future;
          return _response(request);
        },
      );
      final olderBuild = olderBuilder.build(
        generationId: 'generation-older',
        sources: [_source(sourceId: 'source-older')],
      );

      await embedStarted.future;
      final newer = await service().build(
        generationId: 'generation-newer',
        sources: [_source(sourceId: 'source-newer')],
      );
      releaseOlderBuild.complete();

      await expectLater(
        olderBuild,
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'AI_EMBEDDING_ACTIVE_GENERATION_CHANGED',
          ),
        ),
      );

      expect(newer.generation.status, AiEmbeddingIndexGenerationStatus.active);
      expect(await store.getActiveGenerationId(), 'generation-newer');
      expect(
        (await store.getGeneration('generation-older'))?.status,
        AiEmbeddingIndexGenerationStatus.failed,
      );
      expect(
        (await store.getGeneration('generation-initial'))?.status,
        AiEmbeddingIndexGenerationStatus.retired,
      );
    },
  );

  test('source snapshot hash is independent of caller source order', () async {
    final builder = service();
    final first = await builder.build(
      generationId: 'generation-order-a',
      sources: [
        _source(sourceId: 'source-b'),
        _source(sourceId: 'source-a'),
      ],
    );
    final second = await builder.build(
      generationId: 'generation-order-b',
      sources: [
        _source(sourceId: 'source-a'),
        _source(sourceId: 'source-b'),
      ],
    );

    expect(
      second.generation.sourceSnapshotHash,
      first.generation.sourceSnapshotHash,
    );
    expect(
      await store.getGeneration('generation-order-a'),
      isNotNull,
    );
    expect(
      (await store.getGeneration('generation-order-a'))!.status,
      AiEmbeddingIndexGenerationStatus.retired,
    );
    expect(
      (await store.loadActiveSnapshot())!.generation.generationId,
      'generation-order-b',
    );
  });

  test('UNKNOWN model fingerprint fails before creating a generation',
      () async {
    final builder = service(
      model: () => _resolved(modelFingerprint: 'UNKNOWN'),
    );

    await expectLater(
      builder.build(
        generationId: 'generation-unknown-model',
        sources: [_source(sourceId: 'source-a')],
      ),
      throwsA(
        isA<AiCloudEmbeddingException>().having(
          (error) => error.code,
          'code',
          'AI_CLOUD_EMBEDDING_MODEL_IDENTITY_UNKNOWN',
        ),
      ),
    );
    expect(await store.getGeneration('generation-unknown-model'), isNull);
  });

  test('selection drift before generation creation fails closed', () async {
    var resolverCalls = 0;
    var embedCalls = 0;
    final builder = AiEmbeddingIndexBuildService(
      store: store,
      resolveEmbeddingModel: () async {
        resolverCalls++;
        return resolverCalls == 1
            ? _resolved()
            : _resolved(providerId: 'provider-b');
      },
      embedBatch: ({
        required AiCloudEmbeddingRequest request,
        required AiCloudEmbeddingDataScope dataScope,
      }) async {
        embedCalls++;
        return _response(request);
      },
      tokenCounter: _FixedTokenCounter(),
      chunker: const AiEmbeddingChunker(maxCodeUnits: 4),
    );

    await expectLater(
      builder.build(
        generationId: 'generation-selection-drift',
        sources: [_source(sourceId: 'source-a')],
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_BUILD_MODEL_SELECTION_CHANGED',
        ),
      ),
    );
    expect(resolverCalls, 2);
    expect(embedCalls, 0);
    expect(await store.getGeneration('generation-selection-drift'), isNull);
  });

  test('tokenizer identity mismatch fails before creating a generation',
      () async {
    final builder = service(
      tokenCounter: _FixedTokenCounter(
        tokenizerId: 'different-tokenizer',
      ),
    );

    await expectLater(
      builder.build(
        generationId: 'generation-tokenizer-mismatch',
        sources: [_source(sourceId: 'source-a')],
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_BUILD_TOKENIZER_IDENTITY_MISMATCH',
        ),
      ),
    );
    expect(await store.getGeneration('generation-tokenizer-mismatch'), isNull);
  });

  test('tokenizer revision mismatch fails before creating a generation',
      () async {
    final builder = service(
      tokenCounter: _FixedTokenCounter(tokenizerRevision: 'revision-2'),
    );

    await expectLater(
      builder.build(
        generationId: 'generation-tokenizer-revision-mismatch',
        sources: [_source(sourceId: 'source-a')],
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_BUILD_TOKENIZER_IDENTITY_MISMATCH',
        ),
      ),
    );
    expect(
      await store.getGeneration('generation-tokenizer-revision-mismatch'),
      isNull,
    );
  });

  test('indivisible over-limit input fails before creating a generation',
      () async {
    var embedCalls = 0;
    final builder = service(
      tokenCounter: _FixedTokenCounter(count: 9),
      executor: ({
        required AiCloudEmbeddingRequest request,
        required AiCloudEmbeddingDataScope dataScope,
      }) async {
        embedCalls++;
        return _response(request);
      },
    );

    await expectLater(
      builder.build(
        generationId: 'generation-token-limit',
        sources: [_source(sourceId: 'source-a')],
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_BUILD_INPUT_LIMIT_EXCEEDED',
        ),
      ),
    );
    expect(embedCalls, 0);
    expect(await store.getGeneration('generation-token-limit'), isNull);
  });

  test('splits long Chinese source by exact tokenizer budget', () async {
    final builder = service(
      model: () => _resolved(maxInputTokens: 2),
      tokenCounter: _FixedTokenCounter(maxCharactersPerToken: 1),
    );
    final result = await builder.build(
      generationId: 'generation-token-budget-split',
      sources: [
        _source(
          sourceId: 'source-token-budget',
          content: '桂枝汤主之。太阳病，头痛发热，汗出恶风。',
        ),
      ],
    );
    expect(result.chunkCount, greaterThan(1));
    expect(await store.getActiveGenerationId(), result.generation.generationId);
  });

  test('missing Provider-reported model identity fails and preserves old ACTIVE',
      () async {
    await _seedActiveGeneration(store, 'generation-old');
    final builder = service(
      executor: ({
        required AiCloudEmbeddingRequest request,
        required AiCloudEmbeddingDataScope dataScope,
      }) async =>
          _response(request, omitReportedModel: true),
    );

    await expectLater(
      builder.build(
        generationId: 'generation-new',
        sources: [_source(sourceId: 'source-a')],
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_BUILD_PROVIDER_MODEL_IDENTITY_UNKNOWN',
        ),
      ),
    );

    expect(
      (await store.getGeneration('generation-new'))!.status,
      AiEmbeddingIndexGenerationStatus.failed,
    );
    expect(
      (await store.loadActiveSnapshot())!.generation.generationId,
      'generation-old',
    );
  });

  test('failure in a later batch marks staged generation FAILED and keeps old ACTIVE',
      () async {
    await _seedActiveGeneration(store, 'generation-old');
    var calls = 0;
    final builder = service(
      model: () => _resolved(maxBatchItems: 1),
      commitGroupSize: 1,
      executor: ({
        required AiCloudEmbeddingRequest request,
        required AiCloudEmbeddingDataScope dataScope,
      }) async {
        calls++;
        if (calls == 2) {
          throw StateError('TEST_SECOND_BATCH_FAILURE');
        }
        return _response(request);
      },
    );

    await expectLater(
      builder.build(
        generationId: 'generation-failed',
        sources: [
          _source(sourceId: 'source-a', content: '甲乙丙丁戊己庚辛'),
        ],
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'TEST_SECOND_BATCH_FAILURE',
        ),
      ),
    );

    expect(calls, 2);
    expect(
      (await store.getGeneration('generation-failed'))!.status,
      AiEmbeddingIndexGenerationStatus.failed,
    );
    expect(
      await store.countVectors('generation-failed'),
      1,
    );
    expect(
      (await store.loadActiveSnapshot())!.generation.generationId,
      'generation-old',
    );
  });

  test('rejects duplicate source IDs before model resolution or persistence',
      () async {
    var resolverCalls = 0;
    final builder = AiEmbeddingIndexBuildService(
      store: store,
      resolveEmbeddingModel: () async {
        resolverCalls++;
        return _resolved();
      },
      embedBatch: ({
        required AiCloudEmbeddingRequest request,
        required AiCloudEmbeddingDataScope dataScope,
      }) async =>
          _response(request),
      tokenCounter: _FixedTokenCounter(),
      chunker: const AiEmbeddingChunker(maxCodeUnits: 4),
    );

    await expectLater(
      builder.build(
        generationId: 'generation-duplicate-source',
        sources: [
          _source(sourceId: 'same-source'),
          _source(sourceId: 'same-source'),
        ],
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_BUILD_DUPLICATE_SOURCE_ID',
        ),
      ),
    );
    expect(resolverCalls, 0);
    expect(await store.getGeneration('generation-duplicate-source'), isNull);
  });

  test('releases the Local Embedding runtime after a failed batch', () async {
    final localModel = _localResolved();
    var batchCalls = 0;
    var localRuntimeReleaseCalls = 0;
    final builder = AiEmbeddingIndexBuildService(
      store: store,
      resolveEmbeddingModel: () async => localModel,
      releaseLocalRuntime: () async {
        localRuntimeReleaseCalls++;
      },
      embedLocalBatch: ({required request}) async {
        batchCalls++;
        if (batchCalls == 2) {
          throw StateError('LOCAL_EMBEDDING_SECOND_BATCH_FAILED');
        }
        return _localResponse(request, resolved: localModel);
      },
      tokenCounter: _FixedTokenCounter(
        tokenizerId: 'embeddinggemma_sentencepiece',
        tokenizerRevision: '8c9f652b5233a80313d5c848f3656e492cf0397f',
      ),
      chunker: AiEmbeddingChunker(maxCodeUnits: 4),
    );

    await expectLater(
      builder.build(
        generationId: 'generation-local-failed',
        sources: [
          _source(sourceId: 'source-b'),
          _source(sourceId: 'source-a'),
        ],
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'LOCAL_EMBEDDING_SECOND_BATCH_FAILED',
        ),
      ),
    );

    expect(batchCalls, 2);
    expect(localRuntimeReleaseCalls, 1);
    expect(
      (await store.getGeneration('generation-local-failed'))!.status,
      AiEmbeddingIndexGenerationStatus.failed,
    );
    expect(await store.loadActiveSnapshot(), isNull);
  });

  test(
      'keeps the committed prefix resumable when a reasoning turn interrupts a Local build',
      () async {
    final localModel = _localResolved(maxBatchItems: 1);
    final tokenCounter = _FixedTokenCounter(
      tokenizerId: localModel.modelConfig!.tokenizerId!,
      tokenizerRevision: localModel.modelConfig!.tokenizerRevision!,
    );
    final sources = [_source(sourceId: 'source-a')];
    var interruptedCalls = 0;
    var releaseCalls = 0;
    final interruptedBuilder = AiEmbeddingIndexBuildService(
      store: store,
      resolveEmbeddingModel: () async => localModel,
      releaseLocalRuntime: () async {
        releaseCalls++;
      },
      embedLocalBatch: ({required request}) async {
        interruptedCalls++;
        if (interruptedCalls == 2) {
          throw const AiModelGatewayException(
            AiLocalEmbeddingGatewayAdapter.reasoningTurnPendingCode,
          );
        }
        return _localResponse(request, resolved: localModel);
      },
      tokenCounter: tokenCounter,
      chunker: AiEmbeddingChunker(maxCodeUnits: 4),
      commitGroupSize: 1,
    );

    await expectLater(
      interruptedBuilder.build(
        generationId: 'generation-interrupted',
        sources: sources,
      ),
      throwsA(
        isA<AiModelGatewayException>().having(
          (error) => error.code,
          'code',
          AiLocalEmbeddingGatewayAdapter.reasoningTurnPendingCode,
        ),
      ),
    );
    expect(interruptedCalls, 2);
    expect(releaseCalls, 1);
    expect(
      (await store.getGeneration('generation-interrupted'))!.status,
      AiEmbeddingIndexGenerationStatus.building,
    );
    expect(await store.countVectors('generation-interrupted'), 1);
    expect(await store.loadActiveSnapshot(), isNull);

    final resumedInputs = <String>[];
    final resumedBuilder = AiEmbeddingIndexBuildService(
      store: store,
      resolveEmbeddingModel: () async => localModel,
      releaseLocalRuntime: () async {
        releaseCalls++;
      },
      embedLocalBatch: ({required request}) async {
        resumedInputs.addAll(request.inputs.map((input) => input.text));
        return _localResponse(request, resolved: localModel);
      },
      tokenCounter: tokenCounter,
      chunker: AiEmbeddingChunker(maxCodeUnits: 4),
      commitGroupSize: 1,
    );

    final result = await resumedBuilder.build(
      generationId: 'generation-interrupted',
      sources: sources,
    );

    expect(resumedInputs, hasLength(1));
    expect(result.batchCount, 2);
    expect(result.generation.generationId, 'generation-interrupted');
    expect(result.generation.status, AiEmbeddingIndexGenerationStatus.active);
    expect(await store.countVectors('generation-interrupted'), 2);
    final snapshot = await store.loadActiveSnapshot();
    expect(snapshot?.vectors, hasLength(2));
    expect(releaseCalls, 2);
  });

  test('builds and activates Local Embedding generations through the existing index store', () async {
    final localModel = _localResolved();
    final localRequests = <AiLocalEmbeddingRequest>[];
    final progress = <AiEmbeddingIndexBuildProgress>[];
    var localRuntimeReleaseCalls = 0;
    final builder = AiEmbeddingIndexBuildService(
      store: store,
      resolveEmbeddingModel: () async => localModel,
      releaseLocalRuntime: () async {
        localRuntimeReleaseCalls++;
      },
      embedLocalBatch: ({required request}) async {
        localRequests.add(request);
        return _localResponse(request, resolved: localModel);
      },
      tokenCounter: _FixedTokenCounter(
        tokenizerId: 'embeddinggemma_sentencepiece',
        tokenizerRevision: '8c9f652b5233a80313d5c848f3656e492cf0397f',
      ),
      chunker: AiEmbeddingChunker(maxCodeUnits: 4),
      clock: () => DateTime.utc(2026, 12, 4),
    );

    final result = await builder.build(
      generationId: 'generation-local',
      sources: [
        _source(sourceId: 'source-b'),
        _source(sourceId: 'source-a'),
      ],
      onProgress: progress.add,
    );

    expect(result.generation.status, AiEmbeddingIndexGenerationStatus.active);
    expect(result.generation.modelConfigId, 'local-embedding-config');
    expect(result.generation.modelFingerprint, _localFingerprint);
    expect(result.generation.dimension, 2);
    expect(result.batchCount, 2);
    // maxBatchItems remains one, but Native initialization/release occurs once
    // for the complete generation rather than once for each chunk.
    expect(localRuntimeReleaseCalls, 1);
    expect(
      progress.map((item) => item.phase),
      [
        AiEmbeddingIndexBuildPhase.preparing,
        AiEmbeddingIndexBuildPhase.chunking,
        AiEmbeddingIndexBuildPhase.chunking,
        AiEmbeddingIndexBuildPhase.chunking,
        AiEmbeddingIndexBuildPhase.embedding,
        AiEmbeddingIndexBuildPhase.embedding,
        AiEmbeddingIndexBuildPhase.embedding,
        AiEmbeddingIndexBuildPhase.sealing,
        AiEmbeddingIndexBuildPhase.completed,
      ],
    );
    expect(progress[1].completedSources, 0);
    expect(progress[2].completedSources, 1);
    expect(progress[3].completedSources, 2);
    expect(progress.last.completedBatches, 2);
    expect(progress.last.totalBatches, 2);
    expect(progress.last.chunkCount, 4);
    expect(localRequests, hasLength(2));
    expect(
      localRequests.every(
        (request) => request.purpose == AiLocalEmbeddingPurpose.document,
      ),
      isTrue,
    );
    expect(
      localRequests.map((request) => request.inputs.length),
      everyElement(2),
    );
    final snapshot = await store.loadActiveSnapshot();
    expect(snapshot?.generation.generationId, 'generation-local');
    expect(snapshot?.vectors, hasLength(4));
  });


  test('resumes a committed Local Embedding prefix after database reopen', () async {
    final localModel = _localResolved(maxBatchItems: 1);
    final tokenCounter = _FixedTokenCounter(
      tokenizerId: localModel.modelConfig!.tokenizerId!,
      tokenizerRevision: localModel.modelConfig!.tokenizerRevision!,
    );
    const chunker = AiEmbeddingChunker(maxCodeUnits: 4);
    final sources = [
      _source(sourceId: 'source-b'),
      _source(sourceId: 'source-a'),
    ];
    final orderedSources = List<AiEmbeddingSourceDocument>.of(sources)
      ..sort((left, right) => left.sourceId.compareTo(right.sourceId));
    final bounded = <AiEmbeddingTokenBoundedChunk>[];
    for (final source in orderedSources) {
      bounded.addAll(await chunker.chunkWithinTokenBudget(
        source: source,
        maxInputTokens: localModel.modelConfig!.maxInputTokens!,
        countTokens: tokenCounter.countTokens,
      ));
    }
    expect(bounded, hasLength(4));

    final identity = AiLocalEmbeddingIndexModelIdentity.fromResolved(localModel);
    final sourceSnapshotHash =
        computeAiEmbeddingSourceSnapshotHash(orderedSources);
    final stableGenerationId =
        AiEmbeddingIndexBuildService.stableLocalGenerationId(
      model: identity,
      sourceSnapshotHash: sourceSnapshotHash,
      chunkingVersion: chunker.chunkingVersion,
    );
    // A user may upgrade with a timestamp-based BUILDING row created by the
    // previous app version. Its vector-space identity is still reusable.
    const generationId = 'local-embedding-legacy-timestamp-1700000000000';
    final generation = AiEmbeddingIndexGeneration(
      generationId: generationId,
      modelConfigId: identity.modelConfigId,
      modelFingerprint: identity.modelFingerprint,
      dimension: identity.dimension,
      normalization: AiEmbeddingNormalization.l2,
      tokenizerId: identity.tokenizerId,
      tokenizerRevision: identity.tokenizerRevision,
      chunkingVersion: chunker.chunkingVersion,
      sourceSnapshotHash: sourceSnapshotHash,
      indexSchemaVersion: AiEmbeddingIndexBuildService.indexSchemaVersion,
      status: AiEmbeddingIndexGenerationStatus.building,
      createdAt: DateTime.utc(2026, 12, 12),
    );

    // Simulate a process exit after exactly one complete native batch has
    // committed. The unfinished generation and vector must survive reopening.
    await store.createGeneration(generation);
    final committedRecord =
        bounded.first.chunk.toVectorRecord(const [0.6, 0.8]);
    await store.addVectors(
      generationId: generationId,
      vectors: [committedRecord],
    );
    expect(await store.countVectors(generationId), 1);
    await DatabaseHelper.closeTestDatabase();
    DatabaseHelper.configureTestDatabase(
      'index-build.db',
      factory: databaseFactoryFfi,
      directoryPath: directory.path,
    );
    store = AiVectorIndexStore();
    expect(
      (await store.getGeneration(generationId))?.status,
      AiEmbeddingIndexGenerationStatus.building,
    );
    expect(await store.countVectors(generationId), 1);
    // Discovery is performed after the simulated restart, exactly as the
    // retrieval bootstrap does on the next app session.
    final discovered = await store.findResumableGeneration(
      modelConfigId: identity.modelConfigId,
      modelFingerprint: identity.modelFingerprint,
      dimension: identity.dimension,
      normalization: identity.normalization,
      tokenizerId: identity.tokenizerId,
      tokenizerRevision: identity.tokenizerRevision,
      chunkingVersion: chunker.chunkingVersion,
      sourceSnapshotHash: sourceSnapshotHash,
      indexSchemaVersion: AiEmbeddingIndexBuildService.indexSchemaVersion,
    );
    expect(discovered?.generationId, generationId);
    expect(discovered?.generationId, isNot(stableGenerationId));

    final requests = <AiLocalEmbeddingRequest>[];
    var releaseCalls = 0;
    final builder = AiEmbeddingIndexBuildService(
      store: store,
      resolveEmbeddingModel: () async => localModel,
      releaseLocalRuntime: () async {
        releaseCalls++;
      },
      embedLocalBatch: ({required request}) async {
        requests.add(request);
        return _localResponse(request, resolved: localModel);
      },
      tokenCounter: tokenCounter,
      chunker: chunker,
    );
    final result = await builder.build(
      generationId: discovered!.generationId,
      sources: sources,
    );

    expect(result.generation.status, AiEmbeddingIndexGenerationStatus.active);
    expect(result.generation.generationId, generationId);
    expect(result.chunkCount, 4);
    expect(result.batchCount, 4);
    expect(requests, hasLength(3));
    expect(requests.every((request) => request.inputs.length == 1), isTrue);
    expect(releaseCalls, 1);
    final snapshot = await store.loadActiveSnapshot();
    expect(snapshot?.vectors, hasLength(4));
    expect(snapshot?.vectors.map((vector) => vector.chunkId).toSet(),
        bounded.map((item) => item.chunk.chunkId).toSet());
  });

  test('activates a fully sealed VALIDATING generation without re-embedding',
      () async {
    final localModel = _localResolved(maxBatchItems: 1);
    final tokenCounter = _FixedTokenCounter(
      tokenizerId: localModel.modelConfig!.tokenizerId!,
      tokenizerRevision: localModel.modelConfig!.tokenizerRevision!,
    );
    const chunker = AiEmbeddingChunker(maxCodeUnits: 4);
    final sources = [
      _source(sourceId: 'source-b'),
      _source(sourceId: 'source-a'),
    ];
    final orderedSources = List<AiEmbeddingSourceDocument>.of(sources)
      ..sort((left, right) => left.sourceId.compareTo(right.sourceId));
    final bounded = <AiEmbeddingTokenBoundedChunk>[];
    for (final source in orderedSources) {
      bounded.addAll(await chunker.chunkWithinTokenBudget(
        source: source,
        maxInputTokens: localModel.modelConfig!.maxInputTokens!,
        countTokens: tokenCounter.countTokens,
      ));
    }
    final identity = AiLocalEmbeddingIndexModelIdentity.fromResolved(localModel);
    final sourceSnapshotHash =
        computeAiEmbeddingSourceSnapshotHash(orderedSources);
    final generationId = AiEmbeddingIndexBuildService.stableLocalGenerationId(
      model: identity,
      sourceSnapshotHash: sourceSnapshotHash,
      chunkingVersion: chunker.chunkingVersion,
    );
    final generation = AiEmbeddingIndexGeneration(
      generationId: generationId,
      modelConfigId: identity.modelConfigId,
      modelFingerprint: identity.modelFingerprint,
      dimension: identity.dimension,
      normalization: AiEmbeddingNormalization.l2,
      tokenizerId: identity.tokenizerId,
      tokenizerRevision: identity.tokenizerRevision,
      chunkingVersion: chunker.chunkingVersion,
      sourceSnapshotHash: sourceSnapshotHash,
      indexSchemaVersion: AiEmbeddingIndexBuildService.indexSchemaVersion,
      status: AiEmbeddingIndexGenerationStatus.building,
      createdAt: DateTime.utc(2026, 12, 12),
    );
    final vectors = [
      for (final item in bounded)
        item.chunk.toVectorRecord(const [0.6, 0.8]),
    ];
    await store.createGeneration(generation);
    await store.addVectors(generationId: generationId, vectors: vectors);
    final checksum = AiVectorIndexStore.computeManifestChecksum(
      generation: generation,
      vectors: vectors,
    );
    await store.markValidating(
      generationId,
      expectedVectorCount: vectors.length,
      expectedManifestChecksum: checksum,
    );

    await DatabaseHelper.closeTestDatabase();
    DatabaseHelper.configureTestDatabase(
      'index-build.db',
      factory: databaseFactoryFfi,
      directoryPath: directory.path,
    );
    store = AiVectorIndexStore();

    var embeddingCalls = 0;
    final builder = AiEmbeddingIndexBuildService(
      store: store,
      resolveEmbeddingModel: () async => localModel,
      embedLocalBatch: ({required request}) async {
        embeddingCalls++;
        return _localResponse(request, resolved: localModel);
      },
      tokenCounter: tokenCounter,
      chunker: chunker,
    );
    final result = await builder.build(
      generationId: generationId,
      sources: sources,
    );

    expect(result.generation.status, AiEmbeddingIndexGenerationStatus.active);
    expect(result.chunkCount, 4);
    expect(result.batchCount, 4);
    expect(embeddingCalls, 0);
    expect((await store.loadActiveSnapshot())?.vectors, hasLength(4));
  });

  test('a repeated start on an ACTIVE generation fails closed without re-embedding',
      () async {
    var embedCalls = 0;
    Future<AiCloudEmbeddingResponse> executor({
      required AiCloudEmbeddingRequest request,
      required AiCloudEmbeddingDataScope dataScope,
    }) async {
      embedCalls++;
      return _response(request);
    }

    final first = await service(executor: executor).build(
      generationId: 'generation-repeated-start',
      sources: [_source(sourceId: 'source-a')],
    );
    expect(first.generation.status, AiEmbeddingIndexGenerationStatus.active);
    final callsAfterFirstBuild = embedCalls;

    await expectLater(
      service(executor: executor).build(
        generationId: 'generation-repeated-start',
        sources: [_source(sourceId: 'source-a')],
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_GENERATION_ALREADY_ACTIVE',
        ),
      ),
    );
    expect(embedCalls, callsAfterFirstBuild);
    expect(await store.getActiveGenerationId(), 'generation-repeated-start');
    expect(
      (await store.getGeneration('generation-repeated-start'))?.status,
      AiEmbeddingIndexGenerationStatus.active,
    );
  });

  test('resume fails closed when committed vectors are not the manifest prefix',
      () async {
    final localModel = _localResolved(maxBatchItems: 1);
    final tokenCounter = _FixedTokenCounter(
      tokenizerId: localModel.modelConfig!.tokenizerId!,
      tokenizerRevision: localModel.modelConfig!.tokenizerRevision!,
    );
    const chunker = AiEmbeddingChunker(maxCodeUnits: 4);
    final source = _source(sourceId: 'source-a');
    final staged = await _stageResumableLocalGeneration(
      store: store,
      localModel: localModel,
      tokenCounter: tokenCounter,
      chunker: chunker,
      source: source,
    );
    expect(staged.chunks, hasLength(2));
    // Only the second chunk committed: the durable rows are not a prefix.
    await store.addVectors(
      generationId: staged.generation.generationId,
      vectors: [staged.chunks.last.chunk.toVectorRecord(const [0.6, 0.8])],
    );

    var embeddingCalls = 0;
    final builder = AiEmbeddingIndexBuildService(
      store: store,
      resolveEmbeddingModel: () async => localModel,
      embedLocalBatch: ({required request}) async {
        embeddingCalls++;
        return _localResponse(request, resolved: localModel);
      },
      tokenCounter: tokenCounter,
      chunker: chunker,
    );

    await expectLater(
      builder.build(
        generationId: staged.generation.generationId,
        sources: [source],
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_RESUME_PREFIX_MISMATCH',
        ),
      ),
    );

    expect(embeddingCalls, 0);
    expect(
      (await store.getGeneration(staged.generation.generationId))?.status,
      AiEmbeddingIndexGenerationStatus.failed,
    );
    expect(await store.loadActiveSnapshot(), isNull);
  });

  test('resume fails closed when a committed chunk was rebound to another source',
      () async {
    final localModel = _localResolved(maxBatchItems: 1);
    final tokenCounter = _FixedTokenCounter(
      tokenizerId: localModel.modelConfig!.tokenizerId!,
      tokenizerRevision: localModel.modelConfig!.tokenizerRevision!,
    );
    const chunker = AiEmbeddingChunker(maxCodeUnits: 4);
    final source = _source(sourceId: 'source-a');
    final staged = await _stageResumableLocalGeneration(
      store: store,
      localModel: localModel,
      tokenCounter: tokenCounter,
      chunker: chunker,
      source: source,
    );
    final stored = staged.chunks.first.chunk.toVectorRecord(const [0.6, 0.8]);
    final rebound = AiEmbeddingVectorRecord(
      sourceId: stored.sourceId,
      sourceVersion: stored.sourceVersion,
      materialKind: stored.materialKind,
      title: 'rebound title',
      sourceKey: stored.sourceKey,
      sourceLabel: stored.sourceLabel,
      assetId: stored.assetId,
      chapterPath: stored.chapterPath,
      localBacklink: stored.localBacklink,
      hasLocalBacklink: stored.hasLocalBacklink,
      contentCompleteness: stored.contentCompleteness,
      chunkId: stored.chunkId,
      contentHash: stored.contentHash,
      values: stored.values,
    );
    await store.addVectors(
      generationId: staged.generation.generationId,
      vectors: [rebound],
    );

    var embeddingCalls = 0;
    final builder = AiEmbeddingIndexBuildService(
      store: store,
      resolveEmbeddingModel: () async => localModel,
      embedLocalBatch: ({required request}) async {
        embeddingCalls++;
        return _localResponse(request, resolved: localModel);
      },
      tokenCounter: tokenCounter,
      chunker: chunker,
    );

    await expectLater(
      builder.build(
        generationId: staged.generation.generationId,
        sources: [source],
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_RESUME_CHUNK_IDENTITY_MISMATCH',
        ),
      ),
    );

    expect(embeddingCalls, 0);
    expect(
      (await store.getGeneration(staged.generation.generationId))?.status,
      AiEmbeddingIndexGenerationStatus.failed,
    );
    expect(await store.loadActiveSnapshot(), isNull);
  });

  test(
    'a concurrent build for the same generation is rejected without disturbing the running build',
    () async {
      await _seedActiveGeneration(store, 'generation-old');
      final embedStarted = Completer<void>();
      final releaseBuild = Completer<void>();
      var firstCalls = 0;
      final firstBuilder = service(
        executor: ({
          required AiCloudEmbeddingRequest request,
          required AiCloudEmbeddingDataScope dataScope,
        }) async {
          firstCalls++;
          if (!embedStarted.isCompleted) embedStarted.complete();
          await releaseBuild.future;
          return _response(request);
        },
      );
      final firstBuild = firstBuilder.build(
        generationId: 'generation-shared',
        sources: [_source(sourceId: 'source-a')],
      );
      await embedStarted.future;

      var secondCalls = 0;
      final secondBuilder = service(
        executor: ({
          required AiCloudEmbeddingRequest request,
          required AiCloudEmbeddingDataScope dataScope,
        }) async {
          secondCalls++;
          return _response(request);
        },
      );
      await expectLater(
        secondBuilder.build(
          generationId: 'generation-shared',
          sources: [_source(sourceId: 'source-a')],
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'AI_EMBEDDING_GENERATION_BUILD_IN_PROGRESS',
          ),
        ),
      );

      expect(secondCalls, 0);
      expect(
        (await store.getGeneration('generation-shared'))?.status,
        AiEmbeddingIndexGenerationStatus.building,
      );
      expect(
        (await store.loadActiveSnapshot())?.generation.generationId,
        'generation-old',
      );

      releaseBuild.complete();
      final result = await firstBuild;
      expect(result.generation.status, AiEmbeddingIndexGenerationStatus.active);
      expect(result.generation.generationId, 'generation-shared');
      expect(firstCalls, 1);
      expect(secondCalls, 0);
      expect(await store.getActiveGenerationId(), 'generation-shared');
      expect(
        (await store.getGeneration('generation-old'))?.status,
        AiEmbeddingIndexGenerationStatus.retired,
      );
    },
  );

  test(
    'an incomplete VALIDATING generation fails closed, keeps the prior ACTIVE generation and never activates',
    () async {
      await _seedActiveGeneration(store, 'generation-old');
      final localModel = _localResolved(maxBatchItems: 1);
      final tokenCounter = _FixedTokenCounter(
        tokenizerId: localModel.modelConfig!.tokenizerId!,
        tokenizerRevision: localModel.modelConfig!.tokenizerRevision!,
      );
      const chunker = AiEmbeddingChunker(maxCodeUnits: 4);
      final source = _source(sourceId: 'source-a');
      final staged = await _stageResumableLocalGeneration(
        store: store,
        localModel: localModel,
        tokenCounter: tokenCounter,
        chunker: chunker,
        source: source,
      );
      expect(staged.chunks, hasLength(2));
      // A VALIDATING row sealed over a strict subset of the source chunks.
      final firstVector =
          staged.chunks.first.chunk.toVectorRecord(const [0.6, 0.8]);
      await store.addVectors(
        generationId: staged.generation.generationId,
        vectors: [firstVector],
      );
      await store.markValidating(
        staged.generation.generationId,
        expectedVectorCount: 1,
        expectedManifestChecksum: AiVectorIndexStore.computeManifestChecksum(
          generation: staged.generation,
          vectors: [firstVector],
        ),
      );

      var embeddingCalls = 0;
      final builder = AiEmbeddingIndexBuildService(
        store: store,
        resolveEmbeddingModel: () async => localModel,
        embedLocalBatch: ({required request}) async {
          embeddingCalls++;
          return _localResponse(request, resolved: localModel);
        },
        tokenCounter: tokenCounter,
        chunker: chunker,
      );

      await expectLater(
        builder.build(
          generationId: staged.generation.generationId,
          sources: [source],
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'AI_EMBEDDING_VALIDATING_GENERATION_INCOMPLETE',
          ),
        ),
      );

      expect(embeddingCalls, 0);
      expect(
        (await store.getGeneration(staged.generation.generationId))?.status,
        AiEmbeddingIndexGenerationStatus.failed,
      );
      final active = await store.loadActiveSnapshot();
      expect(active?.generation.generationId, 'generation-old');
      expect(active?.vectors, hasLength(1));
    },
  );

  test(
    'a BUILDING generation with every batch committed before exit resumes, seals and activates without re-embedding',
    () async {
      final localModel = _localResolved(maxBatchItems: 1);
      final tokenCounter = _FixedTokenCounter(
        tokenizerId: localModel.modelConfig!.tokenizerId!,
        tokenizerRevision: localModel.modelConfig!.tokenizerRevision!,
      );
      const chunker = AiEmbeddingChunker(maxCodeUnits: 4);
      final source = _source(sourceId: 'source-a');
      final staged = await _stageResumableLocalGeneration(
        store: store,
        localModel: localModel,
        tokenCounter: tokenCounter,
        chunker: chunker,
        source: source,
      );
      expect(staged.chunks, hasLength(2));
      await store.addVectors(
        generationId: staged.generation.generationId,
        vectors: [
          for (final item in staged.chunks)
            item.chunk.toVectorRecord(const [0.6, 0.8]),
        ],
      );
      // Abrupt process exit after the final batch commit but before seal.
      await DatabaseHelper.closeTestDatabase();
      DatabaseHelper.configureTestDatabase(
        'index-build.db',
        factory: databaseFactoryFfi,
        directoryPath: directory.path,
      );
      store = AiVectorIndexStore();
      expect(
        (await store.getGeneration(staged.generation.generationId))?.status,
        AiEmbeddingIndexGenerationStatus.building,
      );

      var embeddingCalls = 0;
      var releaseCalls = 0;
      final builder = AiEmbeddingIndexBuildService(
        store: store,
        resolveEmbeddingModel: () async => localModel,
        releaseLocalRuntime: () async {
          releaseCalls++;
        },
        embedLocalBatch: ({required request}) async {
          embeddingCalls++;
          return _localResponse(request, resolved: localModel);
        },
        tokenCounter: tokenCounter,
        chunker: chunker,
      );
      final result = await builder.build(
        generationId: staged.generation.generationId,
        sources: [source],
      );

      expect(result.generation.status, AiEmbeddingIndexGenerationStatus.active);
      expect(result.batchCount, 2);
      expect(embeddingCalls, 0);
      expect(releaseCalls, 0);
      final snapshot = await store.loadActiveSnapshot();
      expect(snapshot?.vectors, hasLength(2));
      final db = await DatabaseHelper.instance.database;
      final manifest = await db.query(
        'ai_embedding_index_generations',
        columns: ['expected_vector_count', 'expected_manifest_checksum'],
        where: 'generation_id = ?',
        whereArgs: [staged.generation.generationId],
      );
      expect(manifest.single['expected_vector_count'], 2);
      expect(
        manifest.single['expected_manifest_checksum'],
        AiVectorIndexStore.computeManifestChecksum(
          generation: snapshot!.generation,
          vectors: snapshot.vectors,
        ),
      );
    },
  );

  test(
    'resumes a partial BUILDING generation after database reopen and keeps the prior ACTIVE until activation',
    () async {
      await _seedActiveGeneration(store, 'generation-old');
      final localModel = _localResolved(maxBatchItems: 1);
      final tokenCounter = _FixedTokenCounter(
        tokenizerId: localModel.modelConfig!.tokenizerId!,
        tokenizerRevision: localModel.modelConfig!.tokenizerRevision!,
      );
      const chunker = AiEmbeddingChunker(maxCodeUnits: 4);
      final source = _source(sourceId: 'source-a');
      final staged = await _stageResumableLocalGeneration(
        store: store,
        localModel: localModel,
        tokenCounter: tokenCounter,
        chunker: chunker,
        source: source,
      );
      expect(staged.chunks, hasLength(2));
      final prefix =
          staged.chunks.first.chunk.toVectorRecord(const [0.6, 0.8]);
      await store.addVectors(
        generationId: staged.generation.generationId,
        vectors: [prefix],
      );

      // Abrupt process exit: only committed SQLite batches survive.
      await DatabaseHelper.closeTestDatabase();
      DatabaseHelper.configureTestDatabase(
        'index-build.db',
        factory: databaseFactoryFfi,
        directoryPath: directory.path,
      );
      store = AiVectorIndexStore();
      expect(
        (await store.getGeneration(staged.generation.generationId))?.status,
        AiEmbeddingIndexGenerationStatus.building,
      );
      expect(await store.countVectors(staged.generation.generationId), 1);
      expect(
        (await store.loadActiveSnapshot())?.generation.generationId,
        'generation-old',
      );

      final requests = <AiLocalEmbeddingRequest>[];
      final builder = AiEmbeddingIndexBuildService(
        store: store,
        resolveEmbeddingModel: () async => localModel,
        embedLocalBatch: ({required request}) async {
          requests.add(request);
          return _localResponse(request, resolved: localModel);
        },
        tokenCounter: tokenCounter,
        chunker: chunker,
      );
      final result = await builder.build(
        generationId: staged.generation.generationId,
        sources: [source],
      );

      expect(result.generation.status, AiEmbeddingIndexGenerationStatus.active);
      expect(result.generation.generationId, staged.generation.generationId);
      expect(requests, hasLength(1));
      expect(
        requests.single.inputs.single.text,
        staged.chunks.last.chunk.content,
      );
      final snapshot = await store.loadActiveSnapshot();
      expect(snapshot?.generation.generationId,
          staged.generation.generationId);
      expect(snapshot?.vectors, hasLength(2));
      expect(
        (await store.getGeneration('generation-old'))?.status,
        AiEmbeddingIndexGenerationStatus.retired,
      );
      expect(await store.countVectors('generation-old'), 1);
    },
  );

  test(
    'resumes a sealed VALIDATING generation after database reopen and retires the prior ACTIVE only on activation',
    () async {
      await _seedActiveGeneration(store, 'generation-old');
      final localModel = _localResolved(maxBatchItems: 1);
      final tokenCounter = _FixedTokenCounter(
        tokenizerId: localModel.modelConfig!.tokenizerId!,
        tokenizerRevision: localModel.modelConfig!.tokenizerRevision!,
      );
      const chunker = AiEmbeddingChunker(maxCodeUnits: 4);
      final source = _source(sourceId: 'source-a');
      final staged = await _stageResumableLocalGeneration(
        store: store,
        localModel: localModel,
        tokenCounter: tokenCounter,
        chunker: chunker,
        source: source,
      );
      final vectors = [
        for (final item in staged.chunks)
          item.chunk.toVectorRecord(const [0.6, 0.8]),
      ];
      await store.addVectors(
        generationId: staged.generation.generationId,
        vectors: vectors,
      );
      await store.markValidating(
        staged.generation.generationId,
        expectedVectorCount: vectors.length,
        expectedManifestChecksum: AiVectorIndexStore.computeManifestChecksum(
          generation: staged.generation,
          vectors: vectors,
        ),
      );

      await DatabaseHelper.closeTestDatabase();
      DatabaseHelper.configureTestDatabase(
        'index-build.db',
        factory: databaseFactoryFfi,
        directoryPath: directory.path,
      );
      store = AiVectorIndexStore();
      expect(
        (await store.getGeneration(staged.generation.generationId))?.status,
        AiEmbeddingIndexGenerationStatus.validating,
      );
      expect(
        (await store.loadActiveSnapshot())?.generation.generationId,
        'generation-old',
      );

      var embeddingCalls = 0;
      final builder = AiEmbeddingIndexBuildService(
        store: store,
        resolveEmbeddingModel: () async => localModel,
        embedLocalBatch: ({required request}) async {
          embeddingCalls++;
          return _localResponse(request, resolved: localModel);
        },
        tokenCounter: tokenCounter,
        chunker: chunker,
      );
      final result = await builder.build(
        generationId: staged.generation.generationId,
        sources: [source],
      );

      expect(result.generation.status, AiEmbeddingIndexGenerationStatus.active);
      expect(embeddingCalls, 0);
      expect(
        await store.getActiveGenerationId(),
        staged.generation.generationId,
      );
      expect(
        (await store.getGeneration('generation-old'))?.status,
        AiEmbeddingIndexGenerationStatus.retired,
      );
      expect(await store.countVectors('generation-old'), 1);
      final snapshot = await store.loadActiveSnapshot();
      expect(snapshot?.vectors, hasLength(2));
    },
  );

  test(
    'resumable discovery prefers a complete legacy VALIDATING row over a newer partial deterministic BUILDING row',
    () async {
      final localModel = _localResolved(maxBatchItems: 1);
      final tokenCounter = _FixedTokenCounter(
        tokenizerId: localModel.modelConfig!.tokenizerId!,
        tokenizerRevision: localModel.modelConfig!.tokenizerRevision!,
      );
      const chunker = AiEmbeddingChunker(maxCodeUnits: 4);
      final source = _source(sourceId: 'source-a');
      final identity =
          AiLocalEmbeddingIndexModelIdentity.fromResolved(localModel);
      final sourceSnapshotHash = computeAiEmbeddingSourceSnapshotHash([source]);
      final chunks = await chunker.chunkWithinTokenBudget(
        source: source,
        maxInputTokens: localModel.modelConfig!.maxInputTokens!,
        countTokens: tokenCounter.countTokens,
      );
      expect(chunks, hasLength(2));

      final legacy = _localGeneration(
        generationId: 'local-embedding-legacy-validating',
        identity: identity,
        sourceSnapshotHash: sourceSnapshotHash,
        chunker: chunker,
        createdAt: DateTime.utc(2026, 12, 1),
      );
      final fullVectors = [
        for (final item in chunks)
          item.chunk.toVectorRecord(const [0.6, 0.8]),
      ];
      await store.createGeneration(legacy);
      await store.addVectors(
        generationId: legacy.generationId,
        vectors: fullVectors,
      );
      await store.markValidating(
        legacy.generationId,
        expectedVectorCount: fullVectors.length,
        expectedManifestChecksum: AiVectorIndexStore.computeManifestChecksum(
          generation: legacy,
          vectors: fullVectors,
        ),
      );

      final deterministic = _localGeneration(
        generationId: AiEmbeddingIndexBuildService.stableLocalGenerationId(
          model: identity,
          sourceSnapshotHash: sourceSnapshotHash,
          chunkingVersion: chunker.chunkingVersion,
        ),
        identity: identity,
        sourceSnapshotHash: sourceSnapshotHash,
        chunker: chunker,
        createdAt: DateTime.utc(2026, 12, 2),
      );
      expect(deterministic.generationId, isNot(legacy.generationId));
      await store.createGeneration(deterministic);
      await store.addVectors(
        generationId: deterministic.generationId,
        vectors: [fullVectors.first],
      );

      final discovered = await store.findResumableGeneration(
        modelConfigId: identity.modelConfigId,
        modelFingerprint: identity.modelFingerprint,
        dimension: identity.dimension,
        normalization: identity.normalization,
        tokenizerId: identity.tokenizerId,
        tokenizerRevision: identity.tokenizerRevision,
        chunkingVersion: chunker.chunkingVersion,
        sourceSnapshotHash: sourceSnapshotHash,
        indexSchemaVersion: AiEmbeddingIndexBuildService.indexSchemaVersion,
      );
      expect(discovered?.generationId, legacy.generationId);

      var embeddingCalls = 0;
      final builder = AiEmbeddingIndexBuildService(
        store: store,
        resolveEmbeddingModel: () async => localModel,
        embedLocalBatch: ({required request}) async {
          embeddingCalls++;
          return _localResponse(request, resolved: localModel);
        },
        tokenCounter: tokenCounter,
        chunker: chunker,
      );
      final result = await builder.build(
        generationId: discovered!.generationId,
        sources: [source],
      );

      expect(result.generation.status, AiEmbeddingIndexGenerationStatus.active);
      expect(result.generation.generationId, legacy.generationId);
      expect(embeddingCalls, 0);
      expect(
        (await store.getGeneration(deterministic.generationId))?.status,
        AiEmbeddingIndexGenerationStatus.building,
      );
      expect(await store.countVectors(deterministic.generationId), 1);
    },
  );

  test(
    'a failed batch rebuilds cleanly after database reopen and never replaces the prior ACTIVE',
    () async {
      await _seedActiveGeneration(store, 'generation-old');
      var calls = 0;
      await expectLater(
        service(
          model: () => _resolved(maxBatchItems: 1),
          commitGroupSize: 1,
          executor: ({
            required AiCloudEmbeddingRequest request,
            required AiCloudEmbeddingDataScope dataScope,
          }) async {
            calls++;
            if (calls == 2) {
              throw StateError('TEST_TRANSIENT_BATCH_FAILURE');
            }
            return _response(request);
          },
        ).build(
          generationId: 'generation-failed-recovery',
          sources: [_source(sourceId: 'source-a')],
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'TEST_TRANSIENT_BATCH_FAILURE',
          ),
        ),
      );
      expect(calls, 2);
      expect(
        (await store.getGeneration('generation-failed-recovery'))?.status,
        AiEmbeddingIndexGenerationStatus.failed,
      );
      expect(await store.countVectors('generation-failed-recovery'), 1);
      expect(
        (await store.loadActiveSnapshot())?.generation.generationId,
        'generation-old',
      );

      await DatabaseHelper.closeTestDatabase();
      DatabaseHelper.configureTestDatabase(
        'index-build.db',
        factory: databaseFactoryFfi,
        directoryPath: directory.path,
      );
      store = AiVectorIndexStore();
      expect(
        (await store.getGeneration('generation-failed-recovery'))?.status,
        AiEmbeddingIndexGenerationStatus.failed,
      );
      expect(
        (await store.loadActiveSnapshot())?.generation.generationId,
        'generation-old',
      );

      final retriedRequests = <String>[];
      final result = await service(
        executor: ({
          required AiCloudEmbeddingRequest request,
          required AiCloudEmbeddingDataScope dataScope,
        }) async {
          retriedRequests.addAll(request.inputs);
          return _response(request);
        },
      ).build(
        generationId: 'generation-failed-recovery',
        sources: [_source(sourceId: 'source-a')],
      );

      expect(result.generation.status, AiEmbeddingIndexGenerationStatus.active);
      expect(retriedRequests, hasLength(2));
      expect(await store.countVectors('generation-failed-recovery'), 2);
      expect(
        (await store.getGeneration('generation-old'))?.status,
        AiEmbeddingIndexGenerationStatus.retired,
      );
      expect(await store.countVectors('generation-old'), 1);
    },
  );

  test(
    'resume fails closed when a committed chunk content hash no longer matches',
    () async {
      final localModel = _localResolved(maxBatchItems: 1);
      final tokenCounter = _FixedTokenCounter(
        tokenizerId: localModel.modelConfig!.tokenizerId!,
        tokenizerRevision: localModel.modelConfig!.tokenizerRevision!,
      );
      const chunker = AiEmbeddingChunker(maxCodeUnits: 4);
      final source = _source(sourceId: 'source-a');
      final staged = await _stageResumableLocalGeneration(
        store: store,
        localModel: localModel,
        tokenCounter: tokenCounter,
        chunker: chunker,
        source: source,
      );
      final stored =
          staged.chunks.first.chunk.toVectorRecord(const [0.6, 0.8]);
      final tamperedContentHash = List<String>.filled(64, 'c').join();
      expect(tamperedContentHash, isNot(stored.contentHash));
      final tampered = AiEmbeddingVectorRecord(
        sourceId: stored.sourceId,
        sourceVersion: stored.sourceVersion,
        materialKind: stored.materialKind,
        title: stored.title,
        sourceKey: stored.sourceKey,
        sourceLabel: stored.sourceLabel,
        assetId: stored.assetId,
        chapterPath: stored.chapterPath,
        localBacklink: stored.localBacklink,
        hasLocalBacklink: stored.hasLocalBacklink,
        contentCompleteness: stored.contentCompleteness,
        chunkId: stored.chunkId,
        contentHash: tamperedContentHash,
        values: stored.values,
      );
      await store.addVectors(
        generationId: staged.generation.generationId,
        vectors: [tampered],
      );

      var embeddingCalls = 0;
      final builder = AiEmbeddingIndexBuildService(
        store: store,
        resolveEmbeddingModel: () async => localModel,
        embedLocalBatch: ({required request}) async {
          embeddingCalls++;
          return _localResponse(request, resolved: localModel);
        },
        tokenCounter: tokenCounter,
        chunker: chunker,
      );

      await expectLater(
        builder.build(
          generationId: staged.generation.generationId,
          sources: [source],
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'AI_EMBEDDING_RESUME_CHUNK_IDENTITY_MISMATCH',
          ),
        ),
      );

      expect(embeddingCalls, 0);
      expect(
        (await store.getGeneration(staged.generation.generationId))?.status,
        AiEmbeddingIndexGenerationStatus.failed,
      );
      expect(await store.loadActiveSnapshot(), isNull);
    },
  );

  test(
    'a build abandoned at process death leaves its committed prefix resumable for the next process',
    () async {
      await _seedActiveGeneration(store, 'generation-old');
      final localModel = _localResolved(maxBatchItems: 1);
      final tokenCounter = _FixedTokenCounter(
        tokenizerId: localModel.modelConfig!.tokenizerId!,
        tokenizerRevision: localModel.modelConfig!.tokenizerRevision!,
      );
      const chunker = AiEmbeddingChunker(maxCodeUnits: 4);
      final source = _source(sourceId: 'source-a');
      final identity =
          AiLocalEmbeddingIndexModelIdentity.fromResolved(localModel);
      final sourceSnapshotHash = computeAiEmbeddingSourceSnapshotHash([source]);
      final generationId =
          AiEmbeddingIndexBuildService.stableLocalGenerationId(
        model: identity,
        sourceSnapshotHash: sourceSnapshotHash,
        chunkingVersion: chunker.chunkingVersion,
      );

      final secondBatchStarted = Completer<void>();
      final neverCompletes = Completer<AiLocalEmbeddingResponse>();
      var deadProcessCalls = 0;
      final deadProcessBuilder = AiEmbeddingIndexBuildService(
        store: store,
        resolveEmbeddingModel: () async => localModel,
        commitGroupSize: 1,
        embedLocalBatch: ({required request}) {
          deadProcessCalls++;
          if (deadProcessCalls == 1) {
            return Future<AiLocalEmbeddingResponse>.value(
              _localResponse(request, resolved: localModel),
            );
          }
          secondBatchStarted.complete();
          return neverCompletes.future;
        },
        tokenCounter: tokenCounter,
        chunker: chunker,
      );
      final abandoned = deadProcessBuilder.build(
        generationId: generationId,
        sources: [source],
      );
      await secondBatchStarted.future;
      expect(await store.countVectors(generationId), 1);
      expect(
        (await store.getGeneration(generationId))?.status,
        AiEmbeddingIndexGenerationStatus.building,
      );

      // Process killed: in-memory single-flight state disappears with the
      // process and the SQLite connection is reopened.
      AiEmbeddingIndexBuildService.debugResetInFlightBuildsForTest();
      await DatabaseHelper.closeTestDatabase();
      DatabaseHelper.configureTestDatabase(
        'index-build.db',
        factory: databaseFactoryFfi,
        directoryPath: directory.path,
      );
      store = AiVectorIndexStore();

      final discovered = await store.findResumableGeneration(
        modelConfigId: identity.modelConfigId,
        modelFingerprint: identity.modelFingerprint,
        dimension: identity.dimension,
        normalization: identity.normalization,
        tokenizerId: identity.tokenizerId,
        tokenizerRevision: identity.tokenizerRevision,
        chunkingVersion: chunker.chunkingVersion,
        sourceSnapshotHash: sourceSnapshotHash,
        indexSchemaVersion: AiEmbeddingIndexBuildService.indexSchemaVersion,
      );
      expect(discovered?.generationId, generationId);

      final chunks = await chunker.chunkWithinTokenBudget(
        source: source,
        maxInputTokens: localModel.modelConfig!.maxInputTokens!,
        countTokens: tokenCounter.countTokens,
      );
      final resumedRequests = <AiLocalEmbeddingRequest>[];
      final nextProcessBuilder = AiEmbeddingIndexBuildService(
        store: store,
        resolveEmbeddingModel: () async => localModel,
        embedLocalBatch: ({required request}) async {
          resumedRequests.add(request);
          return _localResponse(request, resolved: localModel);
        },
        tokenCounter: tokenCounter,
        chunker: chunker,
      );
      final result = await nextProcessBuilder.build(
        generationId: discovered!.generationId,
        sources: [source],
      );

      expect(result.generation.status, AiEmbeddingIndexGenerationStatus.active);
      expect(resumedRequests, hasLength(1));
      expect(resumedRequests.single.inputs.single.text, chunks.last.chunk.content);
      expect(await store.countVectors(generationId), 2);
      expect(
        (await store.getGeneration('generation-old'))?.status,
        AiEmbeddingIndexGenerationStatus.retired,
      );

      final abandonedExpectation = expectLater(
        abandoned,
        throwsA(isA<StateError>()),
      );
      neverCompletes.completeError(StateError('PROCESS_DIED'));
      await abandonedExpectation;
      expect(
        (await store.getGeneration(generationId))?.status,
        AiEmbeddingIndexGenerationStatus.active,
      );
      expect(await store.countVectors(generationId), 2);
    },
  );

  test(
    'commits embedded vectors in atomic groups and resumes from the last committed group after process death',
    () async {
      final localModel = _localResolved(maxBatchItems: 1);
      final tokenCounter = _FixedTokenCounter(
        tokenizerId: localModel.modelConfig!.tokenizerId!,
        tokenizerRevision: localModel.modelConfig!.tokenizerRevision!,
      );
      const chunker = AiEmbeddingChunker(maxCodeUnits: 4);
      const groupSize = 4;
      final source = _source(sourceId: 'source-a', content: '甲' * 40);
      final identity =
          AiLocalEmbeddingIndexModelIdentity.fromResolved(localModel);
      final sourceSnapshotHash = computeAiEmbeddingSourceSnapshotHash([source]);
      final generationId =
          AiEmbeddingIndexBuildService.stableLocalGenerationId(
        model: identity,
        sourceSnapshotHash: sourceSnapshotHash,
        chunkingVersion: chunker.chunkingVersion,
      );
      final chunks = await chunker.chunkWithinTokenBudget(
        source: source,
        maxInputTokens: localModel.modelConfig!.maxInputTokens!,
        countTokens: tokenCounter.countTokens,
      );
      expect(chunks, hasLength(10));

      final sixthBatchStarted = Completer<void>();
      final neverCompletes = Completer<AiLocalEmbeddingResponse>();
      var deadProcessCalls = 0;
      final deadProcessBuilder = AiEmbeddingIndexBuildService(
        store: store,
        resolveEmbeddingModel: () async => localModel,
        commitGroupSize: groupSize,
        embedLocalBatch: ({required request}) {
          deadProcessCalls++;
          if (deadProcessCalls < 6) {
            return Future<AiLocalEmbeddingResponse>.value(
              _localResponse(request, resolved: localModel),
            );
          }
          sixthBatchStarted.complete();
          return neverCompletes.future;
        },
        tokenCounter: tokenCounter,
        chunker: chunker,
      );
      final abandoned = deadProcessBuilder.build(
        generationId: generationId,
        sources: [source],
      );
      await sixthBatchStarted.future;
      // Chunks 0..3 were committed as one atomic group; chunks 4..5 are not
      // durable yet, so recovery must resume exactly from ordinal 4.
      expect(await store.countVectors(generationId), groupSize);
      expect(
        (await store.getGeneration(generationId))?.status,
        AiEmbeddingIndexGenerationStatus.building,
      );

      AiEmbeddingIndexBuildService.debugResetInFlightBuildsForTest();
      await DatabaseHelper.closeTestDatabase();
      DatabaseHelper.configureTestDatabase(
        'index-build.db',
        factory: databaseFactoryFfi,
        directoryPath: directory.path,
      );
      store = AiVectorIndexStore();

      final resumedRequests = <AiLocalEmbeddingRequest>[];
      final nextProcessBuilder = AiEmbeddingIndexBuildService(
        store: store,
        resolveEmbeddingModel: () async => localModel,
        commitGroupSize: groupSize,
        embedLocalBatch: ({required request}) async {
          resumedRequests.add(request);
          return _localResponse(request, resolved: localModel);
        },
        tokenCounter: tokenCounter,
        chunker: chunker,
      );
      final result = await nextProcessBuilder.build(
        generationId: generationId,
        sources: [source],
      );

      expect(result.generation.status, AiEmbeddingIndexGenerationStatus.active);
      expect(result.chunkCount, 10);
      expect(result.batchCount, 10);
      expect(
        resumedRequests.map((request) => request.inputs.single.text).toList(),
        chunks.skip(groupSize).map((item) => item.chunk.content).toList(),
      );
      expect(await store.countVectors(generationId), 10);

      final abandonedExpectation = expectLater(
        abandoned,
        throwsA(isA<StateError>()),
      );
      neverCompletes.completeError(StateError('PROCESS_DIED'));
      await abandonedExpectation;
      expect(
        (await store.getGeneration(generationId))?.status,
        AiEmbeddingIndexGenerationStatus.active,
      );
      expect(await store.countVectors(generationId), 10);
    },
  );
}

AiEmbeddingIndexGeneration _localGeneration({
  required String generationId,
  required AiLocalEmbeddingIndexModelIdentity identity,
  required String sourceSnapshotHash,
  required AiEmbeddingChunker chunker,
  required DateTime createdAt,
}) {
  return AiEmbeddingIndexGeneration(
    generationId: generationId,
    modelConfigId: identity.modelConfigId,
    modelFingerprint: identity.modelFingerprint,
    dimension: identity.dimension,
    normalization: AiEmbeddingNormalization.l2,
    tokenizerId: identity.tokenizerId,
    tokenizerRevision: identity.tokenizerRevision,
    chunkingVersion: chunker.chunkingVersion,
    sourceSnapshotHash: sourceSnapshotHash,
    indexSchemaVersion: AiEmbeddingIndexBuildService.indexSchemaVersion,
    status: AiEmbeddingIndexGenerationStatus.building,
    createdAt: createdAt,
  );
}

Future<
    ({
      AiEmbeddingIndexGeneration generation,
      List<AiEmbeddingTokenBoundedChunk> chunks,
    })> _stageResumableLocalGeneration({
  required AiVectorIndexStore store,
  required AiResolvedTaskModel localModel,
  required AiEmbeddingTokenCounter tokenCounter,
  required AiEmbeddingChunker chunker,
  required AiEmbeddingSourceDocument source,
}) async {
  final identity = AiLocalEmbeddingIndexModelIdentity.fromResolved(localModel);
  final sourceSnapshotHash = computeAiEmbeddingSourceSnapshotHash([source]);
  final generation = AiEmbeddingIndexGeneration(
    generationId: AiEmbeddingIndexBuildService.stableLocalGenerationId(
      model: identity,
      sourceSnapshotHash: sourceSnapshotHash,
      chunkingVersion: chunker.chunkingVersion,
    ),
    modelConfigId: identity.modelConfigId,
    modelFingerprint: identity.modelFingerprint,
    dimension: identity.dimension,
    normalization: AiEmbeddingNormalization.l2,
    tokenizerId: identity.tokenizerId,
    tokenizerRevision: identity.tokenizerRevision,
    chunkingVersion: chunker.chunkingVersion,
    sourceSnapshotHash: sourceSnapshotHash,
    indexSchemaVersion: AiEmbeddingIndexBuildService.indexSchemaVersion,
    status: AiEmbeddingIndexGenerationStatus.building,
    createdAt: DateTime.utc(2026, 12, 12),
  );
  await store.createGeneration(generation);
  final chunks = await chunker.chunkWithinTokenBudget(
    source: source,
    maxInputTokens: localModel.modelConfig!.maxInputTokens!,
    countTokens: tokenCounter.countTokens,
  );
  return (generation: generation, chunks: chunks);
}

Future<void> _seedActiveGeneration(
  AiVectorIndexStore store,
  String generationId,
) async {
  final generation = AiEmbeddingIndexGeneration(
    generationId: generationId,
    modelConfigId: 'embedding-config-a',
    modelFingerprint: 'fingerprint-a',
    dimension: 2,
    normalization: AiEmbeddingNormalization.l2,
    tokenizerId: 'tokenizer-a',
    tokenizerRevision: 'revision-1',
    chunkingVersion: AiEmbeddingChunker.defaultChunkingVersion,
    sourceSnapshotHash: List<String>.filled(64, 'a').join(),
    indexSchemaVersion: AiEmbeddingIndexBuildService.indexSchemaVersion,
    status: AiEmbeddingIndexGenerationStatus.building,
    createdAt: DateTime.utc(2026, 12, 4),
  );
  final vector = AiEmbeddingVectorRecord(
    sourceId: 'old-source',
    sourceVersion: 'source-v1',
    materialKind: 'classic_text',
    title: 'Old source',
    sourceKey: 'shanghan',
    sourceLabel: '伤寒论讲稿',
    localBacklink: 'shanghan:passage:assets/shanghan/clause_001.md',
    hasLocalBacklink: true,
    contentCompleteness: 'complete',
    chunkId: 'old-chunk-id',
    contentHash: List<String>.filled(64, 'b').join(),
    values: const [0.6, 0.8],
  );
  await store.createGeneration(generation);
  await store.addVectors(
    generationId: generationId,
    vectors: [vector],
  );
  final checksum = AiVectorIndexStore.computeManifestChecksum(
    generation: generation,
    vectors: [vector],
  );
  await store.markValidating(
    generationId,
    expectedVectorCount: 1,
    expectedManifestChecksum: checksum,
  );
  await store.activateGeneration(
    generationId,
    expectedActiveGenerationId: await store.getActiveGenerationId(),
  );

}
