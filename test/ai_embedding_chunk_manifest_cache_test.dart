import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/models/ai_embedding_index_generation.dart';
import 'package:nihaisha_app/models/ai_evidence.dart';
import 'package:nihaisha_app/models/ai_local_model_asset.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_cloud_embedding_adapter.dart';
import 'package:nihaisha_app/services/ai_cloud_embedding_vector_retrieval_service.dart';
import 'package:nihaisha_app/services/ai_embedding_chunker.dart';
import 'package:nihaisha_app/services/ai_embedding_chunk_manifest_cache.dart';
import 'package:nihaisha_app/services/ai_embedding_classic_source_catalog.dart';
import 'package:nihaisha_app/services/ai_embedding_index_build_service.dart';
import 'package:nihaisha_app/services/ai_local_embedding_gateway_adapter.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';
import 'package:nihaisha_app/services/ai_vector_index_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _CountingTokenCounter
    implements AiEmbeddingTokenCounter, AiLocalEmbeddingTokenCounter {
  _CountingTokenCounter({
    this.tokenizerId = 'tokenizer-v1',
    this.tokenizerRevision = 'revision-1',
    this.count = 5,
  });

  @override
  final String tokenizerId;

  @override
  final String tokenizerRevision;

  final int count;
  int totalCalls = 0;

  @override
  Future<int> countTokens(String text) async {
    totalCalls++;
    return count;
  }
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
    credentialRef: runtimeKind == AiRuntimeKind.cloud
        ? provider.credentialRef
        : null,
  );
}

AiResolvedTaskModel _localResolved() {
  const fingerprint =
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
  const tokenizerRevision = '8c9f652b5233a80313d5c848f3656e492cf0397f';
  final asset = AiLocalModelAsset(
    localAssetId: 'local-embedding-asset',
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
    tokenizerId: 'embeddinggemma_sentencepiece',
    tokenizerRevision: tokenizerRevision,
    maxInputTokens: 512,
    embeddingDimension: 768,
    embeddingNormalization: 'l2',
    maxBatchItems: 1,
  );
  final model = AiModelConfig(
    modelConfigId: 'local-embedding-config',
    displayName: 'Local Embedding',
    taskKind: AiTaskKind.embedding,
    runtimeKind: AiRuntimeKind.local,
    modelIdentifier: asset.modelIdentifier,
    localAssetId: asset.localAssetId,
    modelRevision: asset.modelRevision,
    modelFingerprint: fingerprint,
    tokenizerId: asset.tokenizerId,
    tokenizerRevision: asset.tokenizerRevision,
    maxInputTokens: asset.maxInputTokens,
    embeddingDimension: asset.embeddingDimension,
    embeddingNormalization: asset.embeddingNormalization,
    maxBatchItems: asset.maxBatchItems,
  );
  return AiResolvedTaskModel(
    requestedTaskKind: AiTaskKind.embedding,
    selectionMode: AiTaskModelSelectionMode.explicit,
    modelConfig: model,
    localAsset: asset,
  );
}

AiEmbeddingSourceDocument _source({
  String sourceVersion = 'source-version-1',
  String content = 'Solar disease clause. Fever and chills.',
}) => AiEmbeddingSourceDocument.create(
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
  String generationId = 'generation-1',
  String? modelConfigId,
  String? modelFingerprint,
  String? tokenizerId,
  String? tokenizerRevision,
  String? chunkingVersion,
  int dimension = 2,
  AiEmbeddingNormalization normalization = AiEmbeddingNormalization.l2,
  int indexSchemaVersion = 1,
  AiEmbeddingIndexGenerationStatus status =
      AiEmbeddingIndexGenerationStatus.active,
  AiEmbeddingChunker chunker = const AiEmbeddingChunker(),
}) {
  final chunks = chunker.chunk(source);
  final generation = AiEmbeddingIndexGeneration(
    generationId: generationId,
    modelConfigId: modelConfigId ?? 'embedding-config-1',
    modelFingerprint: modelFingerprint ?? 'embedding-fingerprint-v1',
    dimension: dimension,
    normalization: normalization,
    tokenizerId: tokenizerId ?? 'tokenizer-v1',
    tokenizerRevision: tokenizerRevision ?? 'revision-1',
    chunkingVersion: chunkingVersion ?? chunker.chunkingVersion,
    sourceSnapshotHash: computeAiEmbeddingSourceSnapshotHash([source]),
    indexSchemaVersion: indexSchemaVersion,
    status: status,
    createdAt: DateTime.utc(2027, 1, 1),
  );
  return AiActiveEmbeddingIndexSnapshot(
    generation: generation,
    vectors: [
      for (final chunk in chunks) chunk.toVectorRecord(const [0.6, 0.8]),
    ],
  );
}

AiCloudEmbeddingResponse _responseForCount(int count) =>
    AiCloudEmbeddingResponse(
      embeddings: List<List<double>>.generate(count, (_) => const [0.6, 0.8]),
      dimension: 2,
      normalization: 'l2',
      reportedModel: 'embedding-model-v1',
      usage: null,
    );

AiCloudEmbeddingVectorRetrievalService _service({
  required _CountingTokenCounter tokenCounter,
  required AiEmbeddingChunkManifestCache manifestCache,
  Future<AiResolvedTaskModel> Function()? resolveModel,
  Future<AiActiveEmbeddingIndexSnapshot?> Function()? loadSnapshot,
  Future<List<AiEmbeddingSourceDocument>> Function()? loadSources,
  AiEmbeddingChunker chunker = const AiEmbeddingChunker(),
  void Function()? onQueryInvoke,
}) {
  final source = _source();
  return AiCloudEmbeddingVectorRetrievalService(
    resolveEmbeddingModel: resolveModel ?? () async => _resolved(),
    loadActiveSnapshot:
        loadSnapshot ?? () async => _snapshot(source, chunker: chunker),
    loadCurrentSources: loadSources ?? () async => [source],
    tokenCounter: tokenCounter,
    chunker: chunker,
    manifestCache: manifestCache,
    invokeCloudEmbedding:
        ({
          required AiCloudEmbeddingRequest request,
          required AiCloudEmbeddingDataScope dataScope,
        }) async {
          onQueryInvoke?.call();
          return _responseForCount(request.inputs.length);
        },
  );
}

Future<CandidateEvidenceBatch> _retrieve(
  AiCloudEmbeddingVectorRetrievalService service, {
  String requestId = 'request-1',
  String queryId = 'query-1',
  int topK = 3,
}) {
  return service.retrieve(
    requestId: requestId,
    originalQuery: 'original query',
    embeddingQuery: 'embedding query',
    queryId: queryId,
    topK: topK,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AiEmbeddingChunkManifestIdentity', () {
    AiEmbeddingChunkManifestIdentity baseIdentity() =>
        AiEmbeddingChunkManifestIdentity(
          generationId: 'generation-1',
          sourceSnapshotHash: 'a' * 64,
          modelConfigId: 'embedding-config-1',
          modelFingerprint: 'embedding-fingerprint-v1',
          dimension: 2,
          normalization: AiEmbeddingNormalization.l2,
          tokenizerId: 'tokenizer-v1',
          tokenizerRevision: 'revision-1',
          chunkingVersion: AiEmbeddingChunker.defaultChunkingVersion,
          maxInputTokens: 16,
          indexSchemaVersion: 1,
        );

    AiEmbeddingChunkManifestIdentity mutated(
      AiEmbeddingChunkManifestIdentity value, {
      String? generationId,
      String? sourceSnapshotHash,
      String? modelConfigId,
      String? modelFingerprint,
      int? dimension,
      AiEmbeddingNormalization? normalization,
      String? tokenizerId,
      String? tokenizerRevision,
      String? chunkingVersion,
      int? maxInputTokens,
      int? indexSchemaVersion,
    }) => AiEmbeddingChunkManifestIdentity(
      generationId: generationId ?? value.generationId,
      sourceSnapshotHash: sourceSnapshotHash ?? value.sourceSnapshotHash,
      modelConfigId: modelConfigId ?? value.modelConfigId,
      modelFingerprint: modelFingerprint ?? value.modelFingerprint,
      dimension: dimension ?? value.dimension,
      normalization: normalization ?? value.normalization,
      tokenizerId: tokenizerId ?? value.tokenizerId,
      tokenizerRevision: tokenizerRevision ?? value.tokenizerRevision,
      chunkingVersion: chunkingVersion ?? value.chunkingVersion,
      maxInputTokens: maxInputTokens ?? value.maxInputTokens,
      indexSchemaVersion: indexSchemaVersion ?? value.indexSchemaVersion,
    );

    test('matches only when every identity field is identical', () {
      final base = baseIdentity();
      expect(base.matches(mutated(base)), isTrue);

      final variants = <AiEmbeddingChunkManifestIdentity>[
        mutated(base, generationId: 'generation-2'),
        mutated(base, sourceSnapshotHash: 'b' * 64),
        mutated(base, modelConfigId: 'embedding-config-2'),
        mutated(base, modelFingerprint: 'embedding-fingerprint-v2'),
        mutated(base, dimension: 4),
        mutated(base, normalization: AiEmbeddingNormalization.none),
        mutated(base, tokenizerId: 'tokenizer-v2'),
        mutated(base, tokenizerRevision: 'revision-2'),
        mutated(base, chunkingVersion: 'token-budget-v3'),
        mutated(base, maxInputTokens: 32),
        mutated(base, indexSchemaVersion: 2),
      ];
      for (final variant in variants) {
        expect(base.matches(variant), isFalse);
      }
    });

    test('derives the complete identity from the ACTIVE generation', () {
      final source = _source();
      final snapshot = _snapshot(source);
      final identity = AiEmbeddingChunkManifestIdentity.fromGeneration(
        generation: snapshot.generation,
        maxInputTokens: 16,
      );

      expect(identity.generationId, snapshot.generation.generationId);
      expect(
        identity.sourceSnapshotHash,
        snapshot.generation.sourceSnapshotHash,
      );
      expect(identity.modelConfigId, snapshot.generation.modelConfigId);
      expect(identity.modelFingerprint, snapshot.generation.modelFingerprint);
      expect(identity.dimension, snapshot.generation.dimension);
      expect(identity.normalization, snapshot.generation.normalization);
      expect(identity.tokenizerId, snapshot.generation.tokenizerId);
      expect(identity.tokenizerRevision, snapshot.generation.tokenizerRevision);
      expect(identity.chunkingVersion, snapshot.generation.chunkingVersion);
      expect(identity.maxInputTokens, 16);
      expect(
        identity.indexSchemaVersion,
        snapshot.generation.indexSchemaVersion,
      );
    });
  });

  group('AiCloudEmbeddingVectorRetrievalService manifest cache', () {
    test(
      'reuses one manifest across queries without document tokenizer calls',
      () async {
        final source = _source();
        final counter = _CountingTokenCounter();
        final cache = AiEmbeddingChunkManifestCache();
        final service = _service(
          tokenCounter: counter,
          manifestCache: cache,
          loadSnapshot: () async => _snapshot(source),
          loadSources: () async => [source],
        );

        final missBatch = await _retrieve(service, requestId: 'req-miss');
        expect(missBatch.status, CandidateEvidenceBatchStatus.retrieved);
        expect(service.debugDocumentTokenizerCallCount, 1);
        expect(counter.totalCalls, 2);
        expect(cache.buildCount, 1);
        expect(cache.hitCount, 0);
        final firstManifest = cache.manifest;
        expect(firstManifest, isNotNull);
        final firstChunk = firstManifest!.chunks.single;

        final secondBatch = await _retrieve(service, requestId: 'req-miss');
        final thirdBatch = await _retrieve(service, requestId: 'req-miss');

        expect(identical(cache.manifest, firstManifest), isTrue);
        expect(identical(cache.manifest!.chunks.single, firstChunk), isTrue);
        expect(service.debugDocumentTokenizerCallCount, 1);
        expect(counter.totalCalls, 4);
        expect(cache.buildCount, 1);
        expect(cache.hitCount, 2);

        final baselineChunk = const AiEmbeddingChunker().chunk(source).single;
        expect(firstChunk.chunkId, baselineChunk.chunkId);
        expect(firstChunk.contentHash, baselineChunk.contentHash);
        expect(firstChunk.content, baselineChunk.content);

        for (final batch in [secondBatch, thirdBatch]) {
          expect(batch.status, CandidateEvidenceBatchStatus.retrieved);
          final candidate = batch.candidates.single;
          final missCandidate = missBatch.candidates.single;
          expect(candidate.evidenceId, missCandidate.evidenceId);
          expect(candidate.sourceId, source.sourceId);
          expect(candidate.sourceId, missCandidate.sourceId);
          expect(candidate.chunkId, baselineChunk.chunkId);
          expect(candidate.chunkId, missCandidate.chunkId);
          expect(candidate.localBacklink, source.localBacklink);
          expect(candidate.localBacklink, missCandidate.localBacklink);
          expect(candidate.hasLocalBacklink, isTrue);
          expect(candidate.excerpt, baselineChunk.content);
          expect(candidate.excerpt, missCandidate.excerpt);
          expect(candidate.sourceVersion, source.sourceVersion);
          expect(candidate.verificationStatus, 'UNKNOWN');
        }
      },
    );

    test(
      'invalidates and fails closed when the source snapshot changes',
      () async {
        final indexed = _source();
        final changed = _source(sourceVersion: 'source-version-2');
        final counter = _CountingTokenCounter();
        final cache = AiEmbeddingChunkManifestCache();
        var sources = [indexed];
        var queryInvokes = 0;
        final service = _service(
          tokenCounter: counter,
          manifestCache: cache,
          loadSnapshot: () async => _snapshot(indexed),
          loadSources: () async => sources,
          onQueryInvoke: () => queryInvokes++,
        );

        await _retrieve(service);
        expect(cache.manifest, isNotNull);
        expect(queryInvokes, 1);

        sources = [changed];
        await expectLater(
          _retrieve(service),
          throwsA(
            isA<StateError>().having(
              (error) => error.message,
              'message',
              'AI_EMBEDDING_QUERY_SOURCE_SNAPSHOT_STALE',
            ),
          ),
        );
        expect(cache.manifest, isNull);
        expect(cache.invalidationCount, 1);
        expect(queryInvokes, 1);
      },
    );

    test('invalidates and fails closed for a non-ACTIVE generation', () async {
      final source = _source();
      final cache = AiEmbeddingChunkManifestCache();
      await _retrieve(
        _service(
          tokenCounter: _CountingTokenCounter(),
          manifestCache: cache,
          loadSnapshot: () async => _snapshot(source),
          loadSources: () async => [source],
        ),
      );
      expect(cache.manifest, isNotNull);

      final buildingService = _service(
        tokenCounter: _CountingTokenCounter(),
        manifestCache: cache,
        loadSnapshot: () async => _snapshot(
          source,
          status: AiEmbeddingIndexGenerationStatus.building,
        ),
        loadSources: () async => [source],
      );
      await expectLater(
        _retrieve(buildingService),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'AI_EMBEDDING_QUERY_GENERATION_NOT_ACTIVE',
          ),
        ),
      );
      expect(cache.manifest, isNull);
      expect(cache.invalidationCount, 1);
    });

    test('invalidates on model fingerprint change and fails closed', () async {
      final source = _source();
      final cache = AiEmbeddingChunkManifestCache();
      await _retrieve(
        _service(
          tokenCounter: _CountingTokenCounter(),
          manifestCache: cache,
          loadSnapshot: () async => _snapshot(source),
          loadSources: () async => [source],
        ),
      );

      final changed = _service(
        tokenCounter: _CountingTokenCounter(),
        manifestCache: cache,
        resolveModel: () async =>
            _resolved(modelFingerprint: 'embedding-fingerprint-v2'),
        loadSnapshot: () async => _snapshot(source),
        loadSources: () async => [source],
      );
      await expectLater(
        _retrieve(changed),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'AI_EMBEDDING_QUERY_MODEL_SPACE_MISMATCH',
          ),
        ),
      );
      expect(cache.manifest, isNull);
      expect(cache.invalidationCount, 1);
    });

    test('invalidates on tokenizer identity and revision changes', () async {
      final source = _source();
      final cache = AiEmbeddingChunkManifestCache();
      final counter = _CountingTokenCounter();
      await _retrieve(
        _service(
          tokenCounter: counter,
          manifestCache: cache,
          loadSnapshot: () async => _snapshot(source),
          loadSources: () async => [source],
        ),
      );

      // Counter identity mismatch with the resolved model fails closed first.
      final counterMismatch = _service(
        tokenCounter: _CountingTokenCounter(tokenizerRevision: 'revision-x'),
        manifestCache: cache,
        loadSnapshot: () async => _snapshot(source),
        loadSources: () async => [source],
      );
      await expectLater(
        _retrieve(counterMismatch),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'AI_EMBEDDING_QUERY_TOKENIZER_IDENTITY_MISMATCH',
          ),
        ),
      );
      expect(cache.manifest, isNull);
      expect(cache.invalidationCount, 1);

      // Repopulate for revision-1, then move to revision-2 with a matching
      // counter and a revision-2 ACTIVE generation. The old manifest must not
      // be reused.
      await _retrieve(
        _service(
          tokenCounter: _CountingTokenCounter(),
          manifestCache: cache,
          loadSnapshot: () async => _snapshot(source),
          loadSources: () async => [source],
        ),
      );
      final revisionTwoCounter = _CountingTokenCounter(
        tokenizerRevision: 'revision-2',
      );
      final revisionTwo = _service(
        tokenCounter: revisionTwoCounter,
        manifestCache: cache,
        resolveModel: () async => _resolved(tokenizerRevision: 'revision-2'),
        loadSnapshot: () async =>
            _snapshot(source, tokenizerRevision: 'revision-2'),
        loadSources: () async => [source],
      );
      final batch = await _retrieve(revisionTwo);
      expect(batch.status, CandidateEvidenceBatchStatus.retrieved);
      expect(revisionTwo.debugDocumentTokenizerCallCount, 1);
      expect(revisionTwoCounter.totalCalls, 2);
      expect(cache.evictionCount, 1);
      expect(cache.buildCount, 3);
      expect(cache.manifest!.identity.tokenizerRevision, 'revision-2');
    });

    test('invalidates on chunking version change and fails closed', () async {
      final source = _source();
      final cache = AiEmbeddingChunkManifestCache();
      await _retrieve(
        _service(
          tokenCounter: _CountingTokenCounter(),
          manifestCache: cache,
          loadSnapshot: () async => _snapshot(source),
          loadSources: () async => [source],
        ),
      );

      final v3Chunker = const AiEmbeddingChunker(chunkingVersion: 'v3');
      final changed = _service(
        tokenCounter: _CountingTokenCounter(),
        manifestCache: cache,
        chunker: v3Chunker,
        loadSnapshot: () async => _snapshot(source),
        loadSources: () async => [source],
      );
      await expectLater(
        _retrieve(changed),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'AI_EMBEDDING_QUERY_CHUNKING_VERSION_MISMATCH',
          ),
        ),
      );
      expect(cache.manifest, isNull);
      expect(cache.invalidationCount, 1);
    });

    test('evicts and re-chunks when maxInputTokens changes', () async {
      final source = _source();
      final cache = AiEmbeddingChunkManifestCache();
      final firstCounter = _CountingTokenCounter();
      final first = _service(
        tokenCounter: firstCounter,
        manifestCache: cache,
        loadSnapshot: () async => _snapshot(source),
        loadSources: () async => [source],
      );
      await _retrieve(first);
      expect(cache.manifest!.identity.maxInputTokens, 16);
      expect(first.debugDocumentTokenizerCallCount, 1);

      final secondCounter = _CountingTokenCounter();
      final second = _service(
        tokenCounter: secondCounter,
        manifestCache: cache,
        resolveModel: () async => _resolved(maxInputTokens: 32),
        loadSnapshot: () async => _snapshot(source),
        loadSources: () async => [source],
      );
      final batch = await _retrieve(second);
      expect(batch.status, CandidateEvidenceBatchStatus.retrieved);
      expect(second.debugDocumentTokenizerCallCount, 1);
      expect(cache.evictionCount, 1);
      expect(cache.buildCount, 2);
      expect(cache.manifest!.identity.maxInputTokens, 32);
    });

    test('evicts and rebuilds when the ACTIVE generationId changes', () async {
      final source = _source();
      final cache = AiEmbeddingChunkManifestCache();
      var snapshot = _snapshot(source, generationId: 'generation-1');
      final service = _service(
        tokenCounter: _CountingTokenCounter(),
        manifestCache: cache,
        loadSnapshot: () async => snapshot,
        loadSources: () async => [source],
      );
      await _retrieve(service);
      expect(cache.manifest!.identity.generationId, 'generation-1');

      snapshot = _snapshot(source, generationId: 'generation-2');
      final batch = await _retrieve(service);
      expect(batch.status, CandidateEvidenceBatchStatus.retrieved);
      expect(service.debugDocumentTokenizerCallCount, 2);
      expect(cache.evictionCount, 1);
      expect(cache.buildCount, 2);
      expect(cache.manifest!.identity.generationId, 'generation-2');
    });

    test('invalidates on normalization and dimension changes', () async {
      final source = _source();
      for (final changedResolved in [
        _resolved(normalization: 'none'),
        _resolved(dimension: 4),
      ]) {
        final cache = AiEmbeddingChunkManifestCache();
        await _retrieve(
          _service(
            tokenCounter: _CountingTokenCounter(),
            manifestCache: cache,
            loadSnapshot: () async => _snapshot(source),
            loadSources: () async => [source],
          ),
        );
        final changed = _service(
          tokenCounter: _CountingTokenCounter(),
          manifestCache: cache,
          resolveModel: () async => changedResolved,
          loadSnapshot: () async => _snapshot(source),
          loadSources: () async => [source],
        );
        await expectLater(
          _retrieve(changed),
          throwsA(
            isA<StateError>().having(
              (error) => error.message,
              'message',
              'AI_EMBEDDING_QUERY_MODEL_SPACE_MISMATCH',
            ),
          ),
        );
        expect(cache.manifest, isNull);
        expect(cache.invalidationCount, 1);
      }
    });

    test(
      'invalidates on index schema version change and fails closed',
      () async {
        final source = _source();
        final cache = AiEmbeddingChunkManifestCache();
        await _retrieve(
          _service(
            tokenCounter: _CountingTokenCounter(),
            manifestCache: cache,
            loadSnapshot: () async => _snapshot(source),
            loadSources: () async => [source],
          ),
        );

        final changed = _service(
          tokenCounter: _CountingTokenCounter(),
          manifestCache: cache,
          loadSnapshot: () async => _snapshot(source, indexSchemaVersion: 2),
          loadSources: () async => [source],
        );
        await expectLater(
          _retrieve(changed),
          throwsA(
            isA<StateError>().having(
              (error) => error.message,
              'message',
              'AI_EMBEDDING_QUERY_INDEX_SCHEMA_VERSION_MISMATCH',
            ),
          ),
        );
        expect(cache.manifest, isNull);
        expect(cache.invalidationCount, 1);
      },
    );

    test('cache hit makes no document embedding or runtime calls', () async {
      final source = _source();
      final counter = _CountingTokenCounter();
      final cache = AiEmbeddingChunkManifestCache();
      var queryInvokes = 0;
      final service = _service(
        tokenCounter: counter,
        manifestCache: cache,
        loadSnapshot: () async => _snapshot(source),
        loadSources: () async => [source],
        onQueryInvoke: () => queryInvokes++,
      );

      await _retrieve(service);
      expect(queryInvokes, 1);
      final queryCallsAfterFirst = counter.totalCalls;

      await _retrieve(service);
      expect(queryInvokes, 2);
      // Exactly one tokenizer call for the user query; no document chunk
      // tokenization and no additional model/runtime operation per cache hit.
      expect(counter.totalCalls - queryCallsAfterFirst, 1);
      expect(service.debugDocumentTokenizerCallCount, 1);
      expect(cache.buildCount, 1);
    });

    test('fails closed when there is no ACTIVE generation', () async {
      final cache = AiEmbeddingChunkManifestCache();
      final service = _service(
        tokenCounter: _CountingTokenCounter(),
        manifestCache: cache,
        loadSnapshot: () async => null,
        loadSources: () async => [_source()],
      );
      final batch = await _retrieve(service);
      expect(batch.status, CandidateEvidenceBatchStatus.missing);
      expect(batch.candidates, isEmpty);
      expect(cache.manifest, isNull);
    });
  });

  group('AiEmbeddingClassicSourceCatalog cached snapshot', () {
    test('projects and hashes the bundled catalog once per process', () async {
      AiEmbeddingClassicSourceCatalog.debugResetForTest();
      try {
        final catalog = const AiEmbeddingClassicSourceCatalog();
        final first = await catalog.loadSnapshot();
        expect(first.sources, isNotEmpty);
        expect(AiEmbeddingClassicSourceCatalog.projectionCount, 1);
        expect(
          AiEmbeddingClassicSourceCatalog.debugSnapshotHashComputeCount,
          1,
        );

        final second = await catalog.loadSnapshot();
        expect(identical(second.sources, first.sources), isTrue);
        expect(second.snapshotHash, first.snapshotHash);
        expect(AiEmbeddingClassicSourceCatalog.projectionCount, 1);
        expect(
          AiEmbeddingClassicSourceCatalog.debugSnapshotHashComputeCount,
          1,
        );

        final loadedAgain = await catalog.load();
        expect(identical(loadedAgain, first.sources), isTrue);
        expect(AiEmbeddingClassicSourceCatalog.projectionCount, 1);
      } finally {
        AiEmbeddingClassicSourceCatalog.debugResetForTest();
      }
    });
  });

  group('index build publishes the verified manifest', () {
    late Directory directory;
    late AiVectorIndexStore store;

    setUpAll(() {
      sqfliteFfiInit();
    });

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('ai-manifest-cache-');
      DatabaseHelper.configureTestDatabase(
        'manifest-cache.db',
        factory: databaseFactoryFfi,
        directoryPath: directory.path,
      );
      store = AiVectorIndexStore();
    });

    tearDown(() async {
      await DatabaseHelper.closeTestDatabase();
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    });

    test('query path reuses builder chunks with zero document tokenization', () async {
      final source = _source();
      final resolved = _resolved();
      final counter = _CountingTokenCounter();
      final cache = AiEmbeddingChunkManifestCache();
      final builder = AiEmbeddingIndexBuildService(
        store: store,
        resolveEmbeddingModel: () async => resolved,
        embedBatch: ({
          required AiCloudEmbeddingRequest request,
          required AiCloudEmbeddingDataScope dataScope,
        }) async => _responseForCount(request.inputs.length),
        tokenCounter: counter,
        manifestCache: cache,
      );

      final result = await builder.build(
        generationId: 'generation-cloud-1',
        sources: [source],
      );
      expect(cache.buildCount, 1);
      expect(cache.manifest, isNotNull);
      expect(cache.manifest!.identity.generationId, 'generation-cloud-1');
      expect(cache.manifest!.chunks, hasLength(result.chunkCount));
      final builtChunk = cache.manifest!.chunks.single;

      final retrievalCounter = _CountingTokenCounter();
      final retrieval = AiCloudEmbeddingVectorRetrievalService(
        resolveEmbeddingModel: () async => resolved,
        loadActiveSnapshot: store.loadActiveSnapshot,
        loadCurrentSources: () async => [source],
        tokenCounter: retrievalCounter,
        manifestCache: cache,
        invokeCloudEmbedding: ({
          required AiCloudEmbeddingRequest request,
          required AiCloudEmbeddingDataScope dataScope,
        }) async =>
            _responseForCount(request.inputs.length),
      );
      final batch = await _retrieve(retrieval);
      expect(batch.status, CandidateEvidenceBatchStatus.retrieved);
      expect(retrieval.debugDocumentTokenizerCallCount, 0);
      // Only the user query itself is tokenized; builder counts are not rerun.
      expect(retrievalCounter.totalCalls, 1);
      expect(cache.buildCount, 1);
      expect(cache.hitCount, 1);
      expect(identical(cache.manifest!.chunks.single, builtChunk), isTrue);

      final candidate = batch.candidates.single;
      final snapshot = await store.loadActiveSnapshot();
      final record = snapshot!.vectors.single;
      expect(candidate.sourceId, source.sourceId);
      expect(candidate.chunkId, builtChunk.chunkId);
      expect(candidate.chunkId, record.chunkId);
      expect(builtChunk.contentHash, record.contentHash);
      expect(candidate.localBacklink, source.localBacklink);
      expect(candidate.excerpt, builtChunk.content);
      expect(candidate.excerpt, source.content);
      expect(candidate.verificationStatus, 'UNKNOWN');
    });

    test('failed build never publishes a manifest', () async {
      final source = _source();
      final cache = AiEmbeddingChunkManifestCache();
      final builder = AiEmbeddingIndexBuildService(
        store: store,
        resolveEmbeddingModel: () async => _resolved(),
        embedBatch: ({
          required AiCloudEmbeddingRequest request,
          required AiCloudEmbeddingDataScope dataScope,
        }) async => throw StateError('AI_TEST_EMBED_FAILURE'),
        tokenCounter: _CountingTokenCounter(),
        manifestCache: cache,
      );

      await expectLater(
        builder.build(
          generationId: 'generation-cloud-failed',
          sources: [source],
        ),
        throwsA(isA<StateError>()),
      );
      expect(cache.manifest, isNull);
      expect(cache.buildCount, 0);
    });

    test('local identity builder publishes a query-usable manifest', () async {
      final source = _source();
      final resolved = _localResolved();
      final model = resolved.modelConfig!;
      final asset = resolved.localAsset!;
      final tokenizerRevision = model.tokenizerRevision!;
      final counter = _CountingTokenCounter(
        tokenizerId: model.tokenizerId!,
        tokenizerRevision: tokenizerRevision,
      );
      final cache = AiEmbeddingChunkManifestCache();
      AiLocalEmbeddingResponse localResponse(AiLocalEmbeddingRequest request) {
        final vector = List<double>.filled(model.embeddingDimension!, 0)
          ..[0] = 1;
        return AiLocalEmbeddingResponse(
          modelConfigId: model.modelConfigId,
          localAssetId: asset.localAssetId,
          modelFingerprint: asset.sha256,
          dimension: model.embeddingDimension!,
          normalization: model.embeddingNormalization!,
          purpose: request.purpose,
          vectors: List<List<double>>.generate(
            request.inputs.length,
            (_) => vector,
          ),
        );
      }

      final builder = AiEmbeddingIndexBuildService(
        store: store,
        resolveEmbeddingModel: () async => resolved,
        embedLocalBatch: ({required request}) async {
          return localResponse(request);
        },
        tokenCounter: counter,
        manifestCache: cache,
      );
      final result = await builder.build(
        generationId: 'generation-local-1',
        sources: [source],
      );
      expect(cache.buildCount, 1);
      expect(cache.manifest, isNotNull);
      expect(cache.manifest!.identity.generationId, 'generation-local-1');
      expect(cache.manifest!.identity.maxInputTokens, 512);
      expect(cache.manifest!.chunks, hasLength(result.chunkCount));

      final retrievalCounter = _CountingTokenCounter(
        tokenizerId: model.tokenizerId!,
        tokenizerRevision: tokenizerRevision,
      );
      final retrieval = AiCloudEmbeddingVectorRetrievalService(
        resolveEmbeddingModel: () async => resolved,
        loadActiveSnapshot: store.loadActiveSnapshot,
        loadCurrentSources: () async => [source],
        tokenCounter: AiLocalEmbeddingQueryTokenCounter(retrievalCounter),
        documentTokenCounter: retrievalCounter,
        invokeLocalEmbedding: ({required request}) async {
          return localResponse(request);
        },
        manifestCache: cache,
      );
      final batch = await _retrieve(retrieval);
      expect(batch.status, CandidateEvidenceBatchStatus.retrieved);
      expect(retrieval.debugDocumentTokenizerCallCount, 0);
      expect(retrievalCounter.totalCalls, 1);
      expect(cache.buildCount, 1);
      expect(cache.hitCount, 1);
      final candidate = batch.candidates.single;
      expect(candidate.sourceId, source.sourceId);
      expect(candidate.chunkId, cache.manifest!.chunks.single.chunkId);
      expect(candidate.localBacklink, source.localBacklink);
      expect(candidate.excerpt, source.content);
    });
  });

  test(
    'measures query-side manifest cache reuse on a synthetic corpus',
    () async {
      const chunkCount = 120;
      final content = List<String>.generate(
        chunkCount,
        (_) => '${'甲' * 1199}\n',
      ).join();
      final source = AiEmbeddingSourceDocument.create(
        sourceId: 'shanghan:assets/shanghan/perf.md',
        sourceVersion: 'source-v1',
        materialKind: 'lecture',
        title: 'Perf source',
        sourceKey: 'shanghan',
        sourceLabel: 'Shanghan lecture',
        assetId: 'assets/shanghan/perf.md',
        localBacklink: 'assets/shanghan/perf.md',
        hasLocalBacklink: true,
        contentCompleteness: 'complete',
        content: content,
      );
      final counter = _CountingTokenCounter(count: 1);
      final cache = AiEmbeddingChunkManifestCache();
      final snapshot = _snapshot(source, generationId: 'perf-generation');
      expect(snapshot.vectors, hasLength(chunkCount));
      final service = _service(
        tokenCounter: counter,
        manifestCache: cache,
        loadSnapshot: () async => snapshot,
        loadSources: () async => [source],
      );

      final missWatch = Stopwatch()..start();
      final miss = await _retrieve(service);
      missWatch.stop();
      final missDocCalls = service.debugDocumentTokenizerCallCount;
      final missBuilds = cache.buildCount;

      final hitWatch = Stopwatch()..start();
      final hit = await _retrieve(service);
      hitWatch.stop();
      final hitDocCalls =
          service.debugDocumentTokenizerCallCount - missDocCalls;
      final hitBuilds = cache.buildCount - missBuilds;

      expect(miss.status, CandidateEvidenceBatchStatus.retrieved);
      expect(hit.status, CandidateEvidenceBatchStatus.retrieved);
      expect(missDocCalls, chunkCount);
      expect(hitDocCalls, 0);
      expect(missBuilds, 1);
      expect(hitBuilds, 0);
      expect(cache.hitCount, 1);

      // ignore: avoid_print
      print(
        'PERF query_manifest_cache chunks=$chunkCount '
        'miss_ms=${missWatch.elapsedMilliseconds} '
        'hit_ms=${hitWatch.elapsedMilliseconds} '
        'miss_document_tokenizer_calls=$missDocCalls '
        'hit_document_tokenizer_calls=$hitDocCalls '
        'miss_manifest_builds=$missBuilds '
        'hit_manifest_builds=$hitBuilds '
        'query_embedding_ms=${service.debugLastQueryEmbeddingMs} '
        'similarity_rank_ms=${service.debugLastSimilarityRankMs} '
        'total_ms=${service.debugLastTotalMs}',
      );
    },
  );
}
