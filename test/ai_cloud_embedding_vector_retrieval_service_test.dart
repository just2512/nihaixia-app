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
import 'package:nihaisha_app/services/ai_embedding_chunker.dart';
import 'package:nihaisha_app/services/ai_embedding_index_build_service.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';
import 'package:nihaisha_app/services/ai_vector_index_store.dart';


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
}
