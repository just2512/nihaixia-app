import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/ai_embedding_index_generation.dart';
import 'package:nihaisha_app/models/ai_local_model_asset.dart';
import 'package:nihaisha_app/models/ai_evidence.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_cloud_embedding_adapter.dart';
import 'package:nihaisha_app/services/ai_local_embedding_gateway_adapter.dart';
import 'package:nihaisha_app/services/ai_cloud_embedding_vector_retrieval_service.dart';
import 'package:nihaisha_app/services/ai_embedding_classic_source_catalog.dart';
import 'package:nihaisha_app/services/ai_embedding_candidate_evidence_mapper.dart';
import 'package:nihaisha_app/services/ai_embedding_chunker.dart';
import 'package:nihaisha_app/services/ai_embedding_index_build_service.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';
import 'package:nihaisha_app/services/ai_vector_index_store.dart';
import 'package:nihaisha_app/services/ai_vector_similarity_search.dart';


class _FixedLocalTokenCounter implements AiLocalEmbeddingTokenCounter {
  const _FixedLocalTokenCounter();

  @override
  String get tokenizerId => 'embeddinggemma_sentencepiece';

  @override
  String get tokenizerRevision =>
      '8c9f652b5233a80313d5c848f3656e492cf0397f';

  @override
  Future<int> countTokens(String modelInput) async => 5;
}

class _FixedTokenCounter implements AiEmbeddingTokenCounter {
  const _FixedTokenCounter({
    this.tokenizerRevision = 'revision-1',
    this.count = 5,
  });

  @override
  final String tokenizerId = 'tokenizer-v1';

  @override
  final String tokenizerRevision;

  final int count;

  @override
  Future<int> countTokens(String text) async => count;
}

AiResolvedTaskModel _resolved({
  String modelConfigId = 'embedding-config-1',
  String modelFingerprint = 'embedding-fingerprint-v1',
  String tokenizerId = 'tokenizer-v1',
  String tokenizerRevision = 'revision-1',
  String modelIdentifier = 'embedding-model-v1',
  String normalization = 'l2',
  int dimension = 2,
  int maxInputTokens = 16,
  AiRuntimeKind runtimeKind = AiRuntimeKind.cloud,
}) {
  final provider = AiProviderConfig(
    providerId: 'provider-1',
    displayName: 'Test provider',
    protocolAdapterId: AiOpenAiEmbeddingAdapter.adapterIdentity,
    baseUrl: 'https://api.example.test/v1',
    credentialRef: 'aicred:v1:opaque',
    enabled: true,
  );
  final model = AiModelConfig(
    modelConfigId: modelConfigId,
    displayName: 'Embedding model',
    taskKind: AiTaskKind.embedding,
    runtimeKind: runtimeKind,
    modelIdentifier: modelIdentifier,
    providerId: runtimeKind == AiRuntimeKind.cloud ? provider.providerId : null,
    localAssetId: runtimeKind == AiRuntimeKind.local ? 'asset-1' : null,
    apiProtocolId: runtimeKind == AiRuntimeKind.cloud
        ? AiOpenAiEmbeddingAdapter.protocolIdentity
        : null,
    enabled: true,
    modelFingerprint: modelFingerprint,
    tokenizerId: tokenizerId,
    tokenizerRevision: tokenizerRevision,
    maxInputTokens: maxInputTokens,
    embeddingDimension: dimension,
    embeddingNormalization: normalization,
    maxBatchItems: 4,
  );
  return AiResolvedTaskModel(
    requestedTaskKind: AiTaskKind.embedding,
    selectionMode: AiTaskModelSelectionMode.explicit,
    modelConfig: model,
    provider: runtimeKind == AiRuntimeKind.cloud ? provider : null,
    credentialRef: runtimeKind == AiRuntimeKind.cloud ? provider.credentialRef : null,
  );
}

AiEmbeddingSourceDocument _source({
  String sourceVersion = 'source-version-1',
  String content = 'Solar disease clause. Fever and chills.',
}) =>
    AiEmbeddingSourceDocument.create(
      sourceId: 'shanghan:assets/shanghan/clause_001.md',
      sourceVersion: sourceVersion,
      materialKind: 'lecture',
      title: 'Solar disease clause 1',
      sourceKey: 'shanghan',
      sourceLabel: 'Shanghan lecture',
      assetId: 'assets/shanghan/clause_001.md',
      localBacklink: 'assets/shanghan/clause_001.md',
      hasLocalBacklink: true,
      contentCompleteness: 'complete',
      content: content,
    );

AiActiveEmbeddingIndexSnapshot _snapshot(
  AiEmbeddingSourceDocument source, {
  String? modelConfigId,
  String? modelFingerprint,
  int dimension = 2,
  AiEmbeddingNormalization normalization = AiEmbeddingNormalization.l2,
  String? tokenizerId,
  String? tokenizerRevision,
  String? chunkingVersion,
  AiEmbeddingIndexGenerationStatus status = AiEmbeddingIndexGenerationStatus.active,
}) {
  final chunker = AiEmbeddingChunker();
  final chunks = chunker.chunk(source);
  final generation = AiEmbeddingIndexGeneration(
    generationId: 'generation-1',
    modelConfigId: modelConfigId ?? 'embedding-config-1',
    modelFingerprint: modelFingerprint ?? 'embedding-fingerprint-v1',
    dimension: dimension,
    normalization: normalization,
    tokenizerId: tokenizerId ?? 'tokenizer-v1',
    tokenizerRevision: tokenizerRevision ?? 'revision-1',
    chunkingVersion: chunkingVersion ?? chunker.chunkingVersion,
    sourceSnapshotHash: computeAiEmbeddingSourceSnapshotHash([source]),
    indexSchemaVersion: 1,
    status: status,
    createdAt: DateTime.utc(2026, 12, 4),
  );
  return AiActiveEmbeddingIndexSnapshot(
    generation: generation,
    vectors: [
      for (final chunk in chunks) chunk.toVectorRecord([0.6, 0.8]),
    ],
  );
}

AiCloudEmbeddingResponse _response({
  String? reportedModel = 'embedding-model-v1',
  int dimension = 2,
  String normalization = 'l2',
  List<double> values = const [0.6, 0.8],
  int count = 1,
}) =>
    AiCloudEmbeddingResponse(
      embeddings: List<List<double>>.generate(count, (_) => values),
      dimension: dimension,
      normalization: normalization,
      reportedModel: reportedModel,
      usage: null,
    );

AiCloudEmbeddingVectorRetrievalService _service({
  AiResolvedTaskModel? resolved,
  AiActiveEmbeddingIndexSnapshot? snapshot,
  bool noSnapshot = false,
  List<AiEmbeddingSourceDocument>? sources,
  AiEmbeddingTokenCounter tokenCounter = const _FixedTokenCounter(),
  Future<AiCloudEmbeddingResponse> Function(AiCloudEmbeddingRequest request)?
      response,
  void Function(AiCloudEmbeddingRequest request, AiCloudEmbeddingDataScope scope)?
      onInvoke,
}) {
  final source = _source();
  return AiCloudEmbeddingVectorRetrievalService(
    resolveEmbeddingModel: () async => resolved ?? _resolved(),
    loadActiveSnapshot: () async => noSnapshot ? null : snapshot ?? _snapshot(source),
    loadCurrentSources: () async => sources ?? [source],
    tokenCounter: tokenCounter,
    invokeCloudEmbedding: ({
      required AiCloudEmbeddingRequest request,
      required AiCloudEmbeddingDataScope dataScope,
    }) async {
      onInvoke?.call(request, dataScope);
      return response == null ? _response() : response(request);
    },
  );
}

class _ChunkManifestTokenCounter implements AiEmbeddingTokenCounter {
  @override
  String tokenizerId = 'tokenizer-v1';

  @override
  String tokenizerRevision = 'revision-1';

  final int count = 5;
  int calls = 0;
  Object? failWith;
  Completer<void>? gate;

  @override
  Future<int> countTokens(String text) async {
    calls++;
    final pending = gate;
    if (pending != null) {
      await pending.future;
    }
    final error = failWith;
    if (error != null) {
      throw error;
    }
    return count;
  }
}

List<double> _cacheVector(int dimension) => dimension == 1
    ? const [1.0]
    : [0.6, 0.8, for (var index = 2; index < dimension; index++) 0.0];

class _ChunkManifestFixture {
  _ChunkManifestFixture({
    this.sourceContent = 'Solar disease clause. Fever and chills.',
  });

  String generationId = 'generation-1';
  int indexSchemaVersion = 1;
  String modelConfigId = 'embedding-config-1';
  String modelFingerprint = 'embedding-fingerprint-v1';
  int dimension = 2;
  String normalization = 'l2';
  String tokenizerId = 'tokenizer-v1';
  String tokenizerRevision = 'revision-1';
  int maxInputTokens = 16;
  String sourceVersion = 'source-version-1';
  String sourceContent;
  String? sourceSnapshotHashOverride;

  final _ChunkManifestTokenCounter documentCounter =
      _ChunkManifestTokenCounter();
  final _ChunkManifestTokenCounter queryCounter = _ChunkManifestTokenCounter();

  AiEmbeddingSourceDocument get source =>
      _source(sourceVersion: sourceVersion, content: sourceContent);

  AiResolvedTaskModel get resolved => _resolved(
        modelConfigId: modelConfigId,
        modelFingerprint: modelFingerprint,
        tokenizerId: tokenizerId,
        tokenizerRevision: tokenizerRevision,
        normalization: normalization,
        dimension: dimension,
        maxInputTokens: maxInputTokens,
      );

  AiActiveEmbeddingIndexSnapshot get snapshot {
    final currentSource = source;
    final chunker = const AiEmbeddingChunker();
    final chunks = chunker.chunk(currentSource);
    final values = _cacheVector(dimension);
    return AiActiveEmbeddingIndexSnapshot(
      generation: AiEmbeddingIndexGeneration(
        generationId: generationId,
        modelConfigId: modelConfigId,
        modelFingerprint: modelFingerprint,
        dimension: dimension,
        normalization: normalization == 'l2'
            ? AiEmbeddingNormalization.l2
            : AiEmbeddingNormalization.none,
        tokenizerId: tokenizerId,
        tokenizerRevision: tokenizerRevision,
        chunkingVersion: chunker.chunkingVersion,
        sourceSnapshotHash: sourceSnapshotHashOverride ??
            computeAiEmbeddingSourceSnapshotHash([
              currentSource,
            ]),
        indexSchemaVersion: indexSchemaVersion,
        status: AiEmbeddingIndexGenerationStatus.active,
        createdAt: DateTime.utc(2026, 12, 4),
      ),
      vectors: [
        for (final chunk in chunks) chunk.toVectorRecord(values),
      ],
    );
  }

  late final AiCloudEmbeddingVectorRetrievalService service =
      AiCloudEmbeddingVectorRetrievalService(
    resolveEmbeddingModel: () async => resolved,
    loadActiveSnapshot: () async => snapshot,
    loadCurrentSources: () async => [source],
    tokenCounter: queryCounter,
    documentTokenCounter: documentCounter,
    invokeCloudEmbedding: ({
      required AiCloudEmbeddingRequest request,
      required AiCloudEmbeddingDataScope dataScope,
    }) async =>
        AiCloudEmbeddingResponse(
      embeddings: [_cacheVector(dimension)],
      dimension: dimension,
      normalization: normalization,
      reportedModel: 'embedding-model-v1',
      usage: null,
    ),
  );

  Future<CandidateEvidenceBatch> retrieve({String requestId = 'request-1'}) {
    queryCounter.tokenizerId = tokenizerId;
    queryCounter.tokenizerRevision = tokenizerRevision;
    return service.retrieve(
      requestId: requestId,
      originalQuery: 'original question',
      embeddingQuery: 'embedding query',
      queryId: 'query-1',
      topK: 3,
    );
  }
}

void main() {
  group('AiCloudEmbeddingVectorRetrievalService', () {
    test('maps one query through userText consent and preserves local source provenance', () async {
      AiCloudEmbeddingRequest? capturedRequest;
      AiCloudEmbeddingDataScope? capturedScope;
      final source = _source();
      final service = _service(
        onInvoke: (request, scope) {
          capturedRequest = request;
          capturedScope = scope;
        },
      );

      final batch = await service.retrieve(
        requestId: 'request-1',
        originalQuery: 'original question',
        embeddingQuery: 'embedding query only',
        queryId: 'query-1',
        topK: 5,
      );

      expect(capturedScope, AiCloudEmbeddingDataScope.userText);
      expect(capturedRequest?.inputs, ['embedding query only']);
      expect(capturedRequest?.tokenCounts, [5]);
      expect(capturedRequest?.expectedModelIdentity?.modelConfigId, 'embedding-config-1');
      expect(batch.status, CandidateEvidenceBatchStatus.retrieved);
      expect(batch.originalQuery, 'original question');
      expect(batch.derivedQueries.single.query, 'embedding query only');
      expect(batch.candidates, hasLength(1));
      final candidate = batch.candidates.single;
      expect(candidate.sourceId, source.sourceId);
      expect(candidate.sourceVersion, source.sourceVersion);
      expect(candidate.localBacklink, source.localBacklink);
      expect(candidate.retrievalMethod, 'AI_EMBEDDING_VECTOR');
      expect(candidate.matchBasis, 'EMBEDDING_SIMILARITY');
      expect(candidate.verificationStatus, 'UNKNOWN');
    });

    test('returns MISSING without dispatch when there is no active generation', () async {
      var invoked = false;
      final service = _service(
        noSnapshot: true,
        onInvoke: (_, __) => invoked = true,
      );

      final batch = await service.retrieve(
        requestId: 'request-1',
        originalQuery: 'query',
        embeddingQuery: 'query',
        queryId: 'query-1',
        topK: 3,
      );

      expect(batch.status, CandidateEvidenceBatchStatus.missing);
      expect(batch.candidates, isEmpty);
      expect(batch.diagnostics, ['AI_EMBEDDING_VECTOR_INDEX_NOT_CONFIGURED']);
      expect(invoked, isFalse);
    });

    test('rejects model-space mismatch before Cloud dispatch', () async {
      var invoked = false;
      final source = _source();
      final service = _service(
        resolved: _resolved(modelConfigId: 'different-config'),
        snapshot: _snapshot(source),
        onInvoke: (_, __) => invoked = true,
      );

      await expectLater(
        service.retrieve(
          requestId: 'request-1',
          originalQuery: 'query',
          embeddingQuery: 'query',
          queryId: 'query-1',
          topK: 3,
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_QUERY_MODEL_SPACE_MISMATCH',
        )),
      );
      expect(invoked, isFalse);
    });

    test('rejects a stale current source inventory before Cloud dispatch', () async {
      var invoked = false;
      final indexed = _source();
      final changed = _source(sourceVersion: 'source-version-2');
      final service = _service(
        snapshot: _snapshot(indexed),
        sources: [changed],
        onInvoke: (_, __) => invoked = true,
      );

      await expectLater(
        service.retrieve(
          requestId: 'request-1',
          originalQuery: 'query',
          embeddingQuery: 'query',
          queryId: 'query-1',
          topK: 3,
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_QUERY_SOURCE_SNAPSHOT_STALE',
        )),
      );
      expect(invoked, isFalse);
    });

    test('rejects tokenizer identity mismatch and over-budget query before dispatch', () async {
      var invoked = false;
      final source = _source();
      final mismatch = _service(
        snapshot: _snapshot(source),
        tokenCounter: const _FixedTokenCounter(tokenizerRevision: 'different-revision'),
        onInvoke: (_, __) => invoked = true,
      );
      await expectLater(
        mismatch.retrieve(
          requestId: 'request-1',
          originalQuery: 'query',
          embeddingQuery: 'query',
          queryId: 'query-1',
          topK: 3,
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_QUERY_TOKENIZER_IDENTITY_MISMATCH',
        )),
      );
      expect(invoked, isFalse);

      final overBudget = _service(
        resolved: _resolved(maxInputTokens: 4),
        snapshot: _snapshot(source),
        tokenCounter: const _FixedTokenCounter(count: 5),
        onInvoke: (_, __) => invoked = true,
      );
      await expectLater(
        overBudget.retrieve(
          requestId: 'request-1',
          originalQuery: 'query',
          embeddingQuery: 'query',
          queryId: 'query-1',
          topK: 3,
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_QUERY_INPUT_LIMIT_EXCEEDED',
        )),
      );
      expect(invoked, isFalse);
    });

    test('uses the explicitly selected Local model and exact query input without Cloud fallback', () async {
      const localFingerprint =
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
      const tokenizerRevision = '8c9f652b5233a80313d5c848f3656e492cf0397f';
      const localModelId = 'local-embedding-config';
      const localAssetId = 'local-embedding-asset';
      final asset = AiLocalModelAsset(
        localAssetId: localAssetId,
        modelIdentifier: 'local-embedding-model',
        taskKind: AiTaskKind.embedding,
        runtimeAdapterId: AiLocalEmbeddingGatewayAdapter.adapterIdentity,
        modelFormat: AiLocalEmbeddingGatewayAdapter.protocolIdentity,
        privateRelativePath: 'ai_models/embedding/model.litertlm',
        byteLength: 1024,
        sha256: localFingerprint,
        manifestJson: '{}',
        installStatus: 'installed',
        modelRevision: tokenizerRevision,
        tokenizerId: 'embeddinggemma_sentencepiece',
        tokenizerRevision: tokenizerRevision,
        maxInputTokens: 16,
        embeddingDimension: 2,
        embeddingNormalization: 'l2',
        maxBatchItems: 4,
      );
      final localModel = AiModelConfig(
        modelConfigId: localModelId,
        displayName: 'Local Embedding',
        taskKind: AiTaskKind.embedding,
        runtimeKind: AiRuntimeKind.local,
        modelIdentifier: asset.modelIdentifier,
        localAssetId: localAssetId,
        modelRevision: tokenizerRevision,
        modelFingerprint: localFingerprint,
        tokenizerId: 'embeddinggemma_sentencepiece',
        tokenizerRevision: tokenizerRevision,
        maxInputTokens: 16,
        embeddingDimension: 2,
        embeddingNormalization: 'l2',
        maxBatchItems: 4,
      );
      final resolved = AiResolvedTaskModel(
        requestedTaskKind: AiTaskKind.embedding,
        selectionMode: AiTaskModelSelectionMode.explicit,
        modelConfig: localModel,
        localAsset: asset,
      );
      final source = _source();
      final snapshot = _snapshot(
        source,
        modelConfigId: localModelId,
        modelFingerprint: localFingerprint,
        tokenizerId: 'embeddinggemma_sentencepiece',
        tokenizerRevision: tokenizerRevision,
      );
      final localTokenCounter = AiLocalEmbeddingQueryTokenCounter(
        _FixedLocalTokenCounter(),
      );
      AiLocalEmbeddingRequest? capturedRequest;
      var cloudInvoked = false;
      final service = AiCloudEmbeddingVectorRetrievalService(
        resolveEmbeddingModel: () async => resolved,
        loadActiveSnapshot: () async => snapshot,
        loadCurrentSources: () async => [source],
        tokenCounter: localTokenCounter,
        invokeLocalEmbedding: ({required request}) async {
          capturedRequest = request;
          return AiLocalEmbeddingResponse(
            modelConfigId: localModelId,
            localAssetId: localAssetId,
            modelFingerprint: localFingerprint,
            dimension: 2,
            normalization: 'l2',
            purpose: request.purpose,
            vectors: [const [0.6, 0.8]],
          );
        },
        invokeCloudEmbedding: ({required request, required dataScope}) async {
          cloudInvoked = true;
          throw StateError('Cloud must not be invoked for Local selection');
        },
      );

      final batch = await service.retrieve(
        requestId: 'local-request',
        originalQuery: 'history plus current turn',
        embeddingQuery: '柴胡与黄芩的配伍',
        queryId: 'local-query',
        topK: 3,
      );

      expect(cloudInvoked, isFalse);
      expect(capturedRequest?.purpose, AiLocalEmbeddingPurpose.query);
      expect(
        capturedRequest?.inputs.single.modelInput(AiLocalEmbeddingPurpose.query),
        'task: search result | query: 柴胡与黄芩的配伍',
      );
      expect(batch.status, CandidateEvidenceBatchStatus.retrieved);
      expect(batch.candidates, isNotEmpty);
      expect(batch.candidates.first.verificationStatus, 'UNKNOWN');
      expect(batch.candidates.first.localBacklink, source.localBacklink);
    });

    test('rejects provider response without a reported model identity', () async {
      final source = _source();
      final service = _service(
        snapshot: _snapshot(source),
        response: (_) async => _response(reportedModel: null),
      );

      await expectLater(
        service.retrieve(
          requestId: 'request-1',
          originalQuery: 'query',
          embeddingQuery: 'query',
          queryId: 'query-1',
          topK: 3,
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_QUERY_PROVIDER_MODEL_IDENTITY_UNKNOWN',
        )),
      );
    });

    test('rejects L2 query vectors that contradict the declared normalization', () async {
      final source = _source();
      for (final values in [
        [0.6, 0.7],
        [0.0, 0.0],
      ]) {
        final service = _service(
          snapshot: _snapshot(source),
          response: (_) async => _response(values: values),
        );
        await expectLater(
          service.retrieve(
            requestId: 'request-1',
            originalQuery: 'query',
            embeddingQuery: 'query',
            queryId: 'query-1',
            topK: 3,
          ),
          throwsA(isA<StateError>().having(
            (error) => error.message,
            'message',
            'AI_EMBEDDING_QUERY_VECTOR_NORMALIZATION_INVALID',
          )),
        );
      }
    });

    test('rejects response dimension, normalization, count and non-finite values', () async {
      final source = _source();
      Future<void> expectResponseFailure(
        AiCloudEmbeddingResponse response,
        String code,
      ) async {
        final service = _service(
          snapshot: _snapshot(source),
          response: (_) async => response,
        );
        await expectLater(
          service.retrieve(
            requestId: 'request-1',
            originalQuery: 'query',
            embeddingQuery: 'query',
            queryId: 'query-1',
            topK: 3,
          ),
          throwsA(isA<StateError>().having(
            (error) => error.message,
            'message',
            code,
          )),
        );
      }

      await expectResponseFailure(
        _response(dimension: 3),
        'AI_EMBEDDING_QUERY_DIMENSION_MISMATCH',
      );
      await expectResponseFailure(
        _response(normalization: 'none'),
        'AI_EMBEDDING_QUERY_NORMALIZATION_MISMATCH',
      );
      await expectResponseFailure(
        _response(count: 2),
        'AI_EMBEDDING_QUERY_RESPONSE_COUNT_MISMATCH',
      );
      await expectResponseFailure(
        _response(values: [double.nan, 0.8]),
        'AI_EMBEDDING_QUERY_VECTOR_INVALID',
      );
    });

    test('propagates consent/Gateway failures without fallback', () async {
      var invocationCount = 0;
      final source = _source();
      final service = AiCloudEmbeddingVectorRetrievalService(
        resolveEmbeddingModel: () async => _resolved(),
        loadActiveSnapshot: () async => _snapshot(source),
        loadCurrentSources: () async => [source],
        tokenCounter: const _FixedTokenCounter(),
        invokeCloudEmbedding: ({
          required AiCloudEmbeddingRequest request,
          required AiCloudEmbeddingDataScope dataScope,
        }) async {
          invocationCount++;
          throw const AiCloudEmbeddingInvocationException(
            'AI_CLOUD_EMBEDDING_USER_TEXT_SCOPE_NOT_AUTHORIZED',
          );
        },
      );

      await expectLater(
        service.retrieve(
          requestId: 'request-1',
          originalQuery: 'query',
          embeddingQuery: 'query',
          queryId: 'query-1',
          topK: 3,
        ),
        throwsA(isA<AiCloudEmbeddingInvocationException>().having(
          (error) => error.code,
          'code',
          'AI_CLOUD_EMBEDDING_USER_TEXT_SCOPE_NOT_AUTHORIZED',
        )),
      );
      expect(invocationCount, 1);
    });
  });

  group('chunk manifest query cache', () {
    test('reuses the validated manifest for the same identity', () async {
      final fixture = _ChunkManifestFixture();

      final first = await fixture.retrieve();
      expect(first.status, CandidateEvidenceBatchStatus.retrieved);
      expect(fixture.documentCounter.calls, 1);
      final cached = fixture.service.debugCachedChunkManifest;
      expect(cached, isNotNull);
      expect(cached!.entries, hasLength(1));

      final second = await fixture.retrieve();
      expect(fixture.documentCounter.calls, 1);
      expect(
        identical(fixture.service.debugCachedChunkManifest, cached),
        isTrue,
      );
      expect(second.status, CandidateEvidenceBatchStatus.retrieved);
      expect(second.candidates.single.excerpt, first.candidates.single.excerpt);
    });

    test('reuses the verified snapshot hash from the source snapshot loader',
        () async {
      const trustedHash =
          'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
      final fixture = _ChunkManifestFixture()
        ..sourceSnapshotHashOverride = trustedHash;
      var snapshotLoads = 0;
      var sourceLoads = 0;
      final service = AiCloudEmbeddingVectorRetrievalService(
        resolveEmbeddingModel: () async => fixture.resolved,
        loadActiveSnapshot: () async => fixture.snapshot,
        loadCurrentSources: () async {
          sourceLoads++;
          return [fixture.source];
        },
        loadSourceSnapshot: () async {
          snapshotLoads++;
          return AiEmbeddingSourceSnapshot(
            sources: [fixture.source],
            snapshotHash: trustedHash,
          );
        },
        tokenCounter: fixture.queryCounter,
        documentTokenCounter: fixture.documentCounter,
        invokeCloudEmbedding: ({
          required AiCloudEmbeddingRequest request,
          required AiCloudEmbeddingDataScope dataScope,
        }) async =>
            AiCloudEmbeddingResponse(
          embeddings: [_cacheVector(fixture.dimension)],
          dimension: fixture.dimension,
          normalization: fixture.normalization,
          reportedModel: 'embedding-model-v1',
          usage: null,
        ),
      );
      fixture.queryCounter.tokenizerId = fixture.tokenizerId;
      fixture.queryCounter.tokenizerRevision = fixture.tokenizerRevision;

      final batch = await service.retrieve(
        requestId: 'request-snapshot',
        originalQuery: 'original question',
        embeddingQuery: 'embedding query',
        queryId: 'query-1',
        topK: 3,
      );

      expect(batch.status, CandidateEvidenceBatchStatus.retrieved);
      expect(snapshotLoads, 1);
      expect(sourceLoads, 0);
    });

    test('cache key covers every manifest identity field', () {
      const hash =
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
      AiEmbeddingChunkManifestKey key({
        String generationId = 'generation-1',
        String sourceSnapshotHash = hash,
        String modelConfigId = 'embedding-config-1',
        String modelFingerprint = 'embedding-fingerprint-v1',
        int dimension = 2,
        AiEmbeddingNormalization normalization = AiEmbeddingNormalization.l2,
        String tokenizerId = 'tokenizer-v1',
        String tokenizerRevision = 'revision-1',
        String chunkingVersion = AiEmbeddingChunker.defaultChunkingVersion,
        int maxInputTokens = 16,
        int indexSchemaVersion = 1,
      }) =>
          AiEmbeddingChunkManifestKey(
            generationId: generationId,
            sourceSnapshotHash: sourceSnapshotHash,
            modelConfigId: modelConfigId,
            modelFingerprint: modelFingerprint,
            dimension: dimension,
            normalization: normalization,
            tokenizerId: tokenizerId,
            tokenizerRevision: tokenizerRevision,
            chunkingVersion: chunkingVersion,
            maxInputTokens: maxInputTokens,
            indexSchemaVersion: indexSchemaVersion,
          );

      final base = key();
      expect(key(), base);
      final variants = <String, AiEmbeddingChunkManifestKey>{
        'generationId': key(generationId: 'generation-2'),
        'sourceSnapshotHash': key(sourceSnapshotHash: 'b' * 64),
        'modelConfigId': key(modelConfigId: 'embedding-config-2'),
        'modelFingerprint': key(modelFingerprint: 'embedding-fingerprint-v2'),
        'dimension': key(dimension: 3),
        'normalization': key(normalization: AiEmbeddingNormalization.none),
        'tokenizerId': key(tokenizerId: 'tokenizer-v2'),
        'tokenizerRevision': key(tokenizerRevision: 'revision-2'),
        'chunkingVersion': key(chunkingVersion: 'token-budget-v3'),
        'maxInputTokens': key(maxInputTokens: 32),
        'indexSchemaVersion': key(indexSchemaVersion: 2),
      };
      expect(variants, hasLength(11));
      for (final entry in variants.entries) {
        expect(entry.value == base, isFalse, reason: entry.key);
      }
    });

    final invalidations = <String, void Function(_ChunkManifestFixture)>{
      'generationId': (fixture) => fixture.generationId = 'generation-2',
      'indexSchemaVersion': (fixture) => fixture.indexSchemaVersion = 2,
      'maxInputTokens': (fixture) => fixture.maxInputTokens = 32,
      'sourceSnapshot': (fixture) => fixture.sourceVersion = 'source-version-2',
      'modelConfigId': (fixture) =>
          fixture.modelConfigId = 'embedding-config-2',
      'modelFingerprint': (fixture) =>
          fixture.modelFingerprint = 'embedding-fingerprint-v2',
      'tokenizerId': (fixture) => fixture.tokenizerId = 'tokenizer-v2',
      'tokenizerRevision': (fixture) =>
          fixture.tokenizerRevision = 'revision-2',
      'dimension': (fixture) => fixture.dimension = 3,
      'normalization': (fixture) => fixture.normalization = 'none',
    };
    for (final entry in invalidations.entries) {
      test('rebuilds the manifest when ${entry.key} changes', () async {
        final fixture = _ChunkManifestFixture();
        final first = await fixture.retrieve();
        expect(first.status, CandidateEvidenceBatchStatus.retrieved);
        expect(fixture.documentCounter.calls, 1);
        await fixture.retrieve();
        expect(fixture.documentCounter.calls, 1);

        entry.value(fixture);
        final rebuilt = await fixture.retrieve();
        expect(rebuilt.status, CandidateEvidenceBatchStatus.retrieved);
        expect(fixture.documentCounter.calls, 2);

        final manifest = fixture.service.debugCachedChunkManifest;
        await fixture.retrieve();
        expect(fixture.documentCounter.calls, 2);
        expect(
          identical(fixture.service.debugCachedChunkManifest, manifest),
          isTrue,
        );
      });
    }

    test('builds the manifest once for concurrent first requests', () async {
      final fixture = _ChunkManifestFixture();
      final gate = Completer<void>();
      fixture.documentCounter.gate = gate;

      final first = fixture.retrieve(requestId: 'request-1');
      final second = fixture.retrieve(requestId: 'request-2');
      await Future<void>.delayed(Duration.zero);
      expect(fixture.documentCounter.calls, 1);

      gate.complete();
      final batches = await Future.wait([first, second]);
      expect(fixture.documentCounter.calls, 1);
      expect(batches[0].status, CandidateEvidenceBatchStatus.retrieved);
      expect(batches[1].status, CandidateEvidenceBatchStatus.retrieved);
      expect(fixture.service.debugCachedChunkManifest, isNotNull);
    });

    test('does not reuse a previous manifest after a failed rebuild', () async {
      final fixture = _ChunkManifestFixture();
      await fixture.retrieve();
      expect(fixture.documentCounter.calls, 1);
      expect(fixture.service.debugCachedChunkManifest, isNotNull);

      fixture.maxInputTokens = 32;
      fixture.documentCounter.failWith =
          StateError('AI_EMBEDDING_QUERY_TOKEN_COUNT_INVALID');
      await expectLater(
        fixture.retrieve(),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_QUERY_TOKEN_COUNT_INVALID',
        )),
      );
      expect(fixture.documentCounter.calls, 2);
      expect(fixture.service.debugCachedChunkManifest, isNull);

      fixture.documentCounter.failWith = null;
      fixture.maxInputTokens = 16;
      final recovered = await fixture.retrieve();
      expect(recovered.status, CandidateEvidenceBatchStatus.retrieved);
      expect(fixture.documentCounter.calls, 3);
      expect(fixture.service.debugCachedChunkManifest, isNotNull);
    });

    test('keeps candidate order and evidence content identical to the chunk-scan path', () async {
      final longContent = List<String>.generate(
        80,
        (index) => '第${index + 1}条：太阳之为病，脉浮，头项强痛而恶寒。',
      ).join('\n');
      final fixture = _ChunkManifestFixture(sourceContent: longContent);
      final batch = await fixture.retrieve();
      expect(batch.candidates.length, greaterThan(1));

      final source = fixture.source;
      final chunks = (await const AiEmbeddingChunker().chunkWithinTokenBudget(
        source: source,
        maxInputTokens: 16,
        countTokens: (_) async => 5,
      ))
          .map((item) => item.chunk)
          .toList(growable: false);
      expect(chunks.length, greaterThan(1));
      final snapshot = fixture.snapshot;
      final matches = const AiVectorSimilaritySearch().rank(
        snapshot: snapshot,
        query: AiEmbeddingQueryVector(
          modelFingerprint: 'embedding-fingerprint-v1',
          dimension: 2,
          normalization: AiEmbeddingNormalization.l2,
          values: const [0.6, 0.8],
        ),
        limit: 3,
      );
      final reference = const AiEmbeddingCandidateEvidenceMapper().map(
        requestId: 'request-1',
        originalQuery: 'original question',
        queryId: 'query-1',
        embeddingQuery: 'embedding query',
        snapshot: snapshot,
        matches: matches,
        currentChunks: chunks,
      );

      expect(batch.status, reference.status);
      expect(batch.diagnostics, reference.diagnostics);
      expect(
        batch.derivedQueries.single.queryId,
        reference.derivedQueries.single.queryId,
      );
      expect(batch.candidates.length, reference.candidates.length);
      for (var index = 0; index < batch.candidates.length; index++) {
        final actual = batch.candidates[index];
        final expected = reference.candidates[index];
        expect(actual.evidenceId, expected.evidenceId);
        expect(actual.sourceId, expected.sourceId);
        expect(actual.sourceVersion, expected.sourceVersion);
        expect(actual.materialKind, expected.materialKind);
        expect(actual.title, expected.title);
        expect(actual.excerpt, expected.excerpt);
        expect(actual.queryId, expected.queryId);
        expect(actual.retrievalMethod, expected.retrievalMethod);
        expect(actual.matchBasis, expected.matchBasis);
        expect(actual.completeness, expected.completeness);
        expect(actual.sourceKey, expected.sourceKey);
        expect(actual.sourceLabel, expected.sourceLabel);
        expect(actual.localBacklink, expected.localBacklink);
        expect(actual.hasLocalBacklink, expected.hasLocalBacklink);
        expect(actual.assetId, expected.assetId);
        expect(actual.bookId, expected.bookId);
        expect(actual.chapterIndex, expected.chapterIndex);
        expect(actual.chunkId, expected.chunkId);
        expect(actual.chapterPath, expected.chapterPath);
        expect(actual.verificationStatus, expected.verificationStatus);
      }
    });

    test('cached manifest keeps lightweight descriptors without source text', () async {
      const sentinel = 'MANIFEST-RETENTION-SENTINEL';
      final content = List<String>.generate(
        3,
        (index) => '$sentinel-$index：太阳之为病，脉浮，头项强痛而恶寒。',
      ).join('\n');
      final fixture = _ChunkManifestFixture(sourceContent: content);
      final batch = await fixture.retrieve();

      final manifest = fixture.service.debugCachedChunkManifest!;
      final descriptor = manifest.toString();
      expect(descriptor, contains('startCodeUnit'));
      expect(descriptor, isNot(contains(sentinel)));

      final expectedChunks = const AiEmbeddingChunker().chunk(fixture.source);
      expect(manifest.entries, hasLength(expectedChunks.length));
      for (var index = 0; index < expectedChunks.length; index++) {
        final entry = manifest.entries[index];
        final chunk = expectedChunks[index];
        expect(entry.chunkId, chunk.chunkId);
        expect(entry.sourceId, chunk.source.sourceId);
        expect(entry.ordinal, chunk.identity.ordinal);
        expect(entry.startCodeUnit, chunk.startCodeUnit);
        expect(entry.endCodeUnit, chunk.endCodeUnit);
        expect(entry.contentHash, chunk.contentHash);
        expect(entry.tokenCount, 5);
      }

      final entry = manifest.entries.first;
      expect(
        batch.candidates.first.excerpt,
        content.substring(entry.startCodeUnit, entry.endCodeUnit),
      );
    });
  });
}
