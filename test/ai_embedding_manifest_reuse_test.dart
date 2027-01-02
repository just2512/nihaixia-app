import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/ai_embedding_index_generation.dart';
import 'package:nihaisha_app/models/ai_evidence.dart';
import 'package:nihaisha_app/models/ai_local_model_asset.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_cloud_embedding_vector_retrieval_service.dart';
import 'package:nihaisha_app/services/ai_embedding_candidate_evidence_mapper.dart';
import 'package:nihaisha_app/services/ai_embedding_chunker.dart';
import 'package:nihaisha_app/services/ai_embedding_index_build_service.dart'
    hide AiLocalEmbeddingDocumentTokenCounter;
import 'package:nihaisha_app/services/ai_local_embedding_gateway_adapter.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';
import 'package:nihaisha_app/services/ai_vector_index_store.dart';
import 'package:nihaisha_app/services/ai_vector_similarity_search.dart';

const String _fingerprint =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const String _tokenizerId = 'embeddinggemma_sentencepiece';
const String _tokenizerRevision = '8c9f652b5233a80313d5c848f3656e492cf0397f';
const String _localModelConfigId = 'local-embedding-config';
const String _localAssetId = 'local-embedding-asset';
const String _modelIdentifier = 'local-embedding-model';

class _FakeLocalTokenCounter implements AiLocalEmbeddingTokenCounter {
  _FakeLocalTokenCounter({this.count = 5, this.byLength = false});

  int count;
  bool byLength;
  int calls = 0;
  Object? failWith;

  @override
  String get tokenizerId => _tokenizerId;

  @override
  String get tokenizerRevision => _tokenizerRevision;

  @override
  Future<int> countTokens(String modelInput) async {
    calls++;
    final error = failWith;
    if (error != null) throw error;
    if (!byLength) return count;
    const prefix = 'title: none | text: ';
    final text = modelInput.startsWith(prefix)
        ? modelInput.substring(prefix.length)
        : modelInput;
    return text.runes.length;
  }
}

AiResolvedTaskModel _localResolved({int maxInputTokens = 512}) {
  final asset = AiLocalModelAsset(
    localAssetId: _localAssetId,
    modelIdentifier: _modelIdentifier,
    taskKind: AiTaskKind.embedding,
    runtimeAdapterId: AiLocalEmbeddingGatewayAdapter.adapterIdentity,
    modelFormat: AiLocalEmbeddingGatewayAdapter.protocolIdentity,
    privateRelativePath: 'ai_models/embedding/model.litertlm',
    byteLength: 1024,
    sha256: _fingerprint,
    manifestJson: '{}',
    installStatus: 'installed',
    modelRevision: _tokenizerRevision,
    tokenizerId: _tokenizerId,
    tokenizerRevision: _tokenizerRevision,
    maxInputTokens: maxInputTokens,
    embeddingDimension: 2,
    embeddingNormalization: 'l2',
    maxBatchItems: 4,
  );
  final model = AiModelConfig(
    modelConfigId: _localModelConfigId,
    displayName: 'Local Embedding',
    taskKind: AiTaskKind.embedding,
    runtimeKind: AiRuntimeKind.local,
    modelIdentifier: _modelIdentifier,
    localAssetId: _localAssetId,
    modelRevision: _tokenizerRevision,
    modelFingerprint: _fingerprint,
    tokenizerId: _tokenizerId,
    tokenizerRevision: _tokenizerRevision,
    maxInputTokens: maxInputTokens,
    embeddingDimension: 2,
    embeddingNormalization: 'l2',
    maxBatchItems: 4,
  );
  return AiResolvedTaskModel(
    requestedTaskKind: AiTaskKind.embedding,
    selectionMode: AiTaskModelSelectionMode.explicit,
    modelConfig: model,
    localAsset: asset,
  );
}

AiEmbeddingSourceDocument _source({
  required int index,
  required int lines,
  String sourceVersion = 'source-version-1',
}) {
  final assetId =
      'assets/shanghan/clause_${index.toString().padLeft(3, '0')}.md';
  final content = List<String>.generate(
    lines,
    (line) => '第${line + 1}条：太阳之为病，脉浮，头项强痛而恶寒，麻黄汤主之。',
  ).join('\n');
  return AiEmbeddingSourceDocument.create(
    sourceId: 'shanghan:$assetId',
    sourceVersion: sourceVersion,
    materialKind: 'lecture',
    title: 'Clause $index',
    sourceKey: 'shanghan',
    sourceLabel: 'Shanghan lecture',
    assetId: assetId,
    localBacklink: assetId,
    hasLocalBacklink: true,
    contentCompleteness: 'complete',
    content: content,
  );
}

Future<List<AiEmbeddingTextChunk>> _chunksFor({
  required List<AiEmbeddingSourceDocument> sources,
  required int maxInputTokens,
  required AiLocalEmbeddingTokenCounter counter,
  AiEmbeddingChunker chunker = const AiEmbeddingChunker(),
}) async {
  final chunks = <AiEmbeddingTextChunk>[];
  for (final source in sources) {
    final bounded = await chunker.chunkWithinTokenBudget(
      source: source,
      maxInputTokens: maxInputTokens,
      countTokens: (text) => counter.countTokens(
        AiLocalEmbeddingInput(text: text)
            .modelInput(AiLocalEmbeddingPurpose.document),
      ),
    );
    chunks.addAll(bounded.map((item) => item.chunk));
  }
  return chunks;
}

Future<AiActiveEmbeddingIndexSnapshot> _snapshotFromSources({
  required List<AiEmbeddingSourceDocument> sources,
  required int chunkingMaxInputTokens,
  required AiLocalEmbeddingTokenCounter counter,
  String generationId = 'local-embedding-generation-1',
  String? chunkingVersion,
  String? sourceSnapshotHashOverride,
  String modelFingerprint = _fingerprint,
  String tokenizerRevision = _tokenizerRevision,
  List<AiEmbeddingVectorRecord>? overrideVectors,
}) async {
  final chunker = AiEmbeddingChunker(
    chunkingVersion:
        chunkingVersion ?? AiEmbeddingChunker.defaultChunkingVersion,
  );
  final chunks = await _chunksFor(
    sources: sources,
    maxInputTokens: chunkingMaxInputTokens,
    counter: counter,
    chunker: chunker,
  );
  final generation = AiEmbeddingIndexGeneration(
    generationId: generationId,
    modelConfigId: _localModelConfigId,
    modelFingerprint: modelFingerprint,
    dimension: 2,
    normalization: AiEmbeddingNormalization.l2,
    tokenizerId: _tokenizerId,
    tokenizerRevision: tokenizerRevision,
    chunkingVersion: chunker.chunkingVersion,
    sourceSnapshotHash: sourceSnapshotHashOverride ??
        computeAiEmbeddingSourceSnapshotHash(sources),
    indexSchemaVersion: 1,
    status: AiEmbeddingIndexGenerationStatus.active,
    createdAt: DateTime.utc(2027, 1, 2),
  );
  return AiActiveEmbeddingIndexSnapshot(
    generation: generation,
    vectors: overrideVectors ??
        [
          for (final chunk in chunks) chunk.toVectorRecord(const [0.6, 0.8]),
        ],
  );
}

AiEmbeddingVectorRecord _copyRecord(
  AiEmbeddingVectorRecord record, {
  String? contentHash,
}) =>
    AiEmbeddingVectorRecord(
      sourceId: record.sourceId,
      sourceVersion: record.sourceVersion,
      materialKind: record.materialKind,
      title: record.title,
      sourceKey: record.sourceKey,
      sourceLabel: record.sourceLabel,
      assetId: record.assetId,
      chapterPath: record.chapterPath,
      localBacklink: record.localBacklink,
      hasLocalBacklink: record.hasLocalBacklink,
      contentCompleteness: record.contentCompleteness,
      chunkId: record.chunkId,
      contentHash: contentHash ?? record.contentHash,
      values: record.values,
    );

AiCloudEmbeddingVectorRetrievalService _localService({
  required AiResolvedTaskModel resolved,
  required Future<AiActiveEmbeddingIndexSnapshot?> Function() loadSnapshot,
  required List<AiEmbeddingSourceDocument> Function() loadSources,
  required _FakeLocalTokenCounter queryCounter,
  required _FakeLocalTokenCounter documentCounter,
}) {
  return AiCloudEmbeddingVectorRetrievalService(
    resolveEmbeddingModel: () async => resolved,
    loadActiveSnapshot: loadSnapshot,
    loadCurrentSources: () async => loadSources(),
    tokenCounter: AiLocalEmbeddingQueryTokenCounter(queryCounter),
    documentTokenCounter: AiLocalEmbeddingDocumentTokenCounter(documentCounter),
    invokeLocalEmbedding: ({required request}) async => AiLocalEmbeddingResponse(
      modelConfigId: _localModelConfigId,
      localAssetId: _localAssetId,
      modelFingerprint: _fingerprint,
      dimension: 2,
      normalization: 'l2',
      purpose: request.purpose,
      vectors: List<List<double>>.generate(
        request.inputs.length,
        (_) => const [0.6, 0.8],
      ),
    ),
  );
}

Future<CandidateEvidenceBatch> _retrieve(
  AiCloudEmbeddingVectorRetrievalService service, {
  String requestId = 'request-1',
  int topK = 6,
}) =>
    service.retrieve(
      requestId: requestId,
      originalQuery: '太阳病怎么治',
      embeddingQuery: '太阳病 方剂',
      queryId: 'query-1',
      topK: topK,
    );

Future<CandidateEvidenceBatch> _referenceBatch({
  required AiActiveEmbeddingIndexSnapshot snapshot,
  required List<AiEmbeddingSourceDocument> sources,
  required int chunkingMaxInputTokens,
  required AiLocalEmbeddingTokenCounter freshCounter,
  int topK = 6,
}) async {
  final chunks = await _chunksFor(
    sources: sources,
    maxInputTokens: chunkingMaxInputTokens,
    counter: freshCounter,
  );
  final matches = const AiVectorSimilaritySearch().rank(
    snapshot: snapshot,
    query: AiEmbeddingQueryVector(
      modelFingerprint: _fingerprint,
      dimension: 2,
      normalization: AiEmbeddingNormalization.l2,
      values: const [0.6, 0.8],
    ),
    limit: topK,
  );
  return const AiEmbeddingCandidateEvidenceMapper().map(
    requestId: 'request-1',
    originalQuery: '太阳病怎么治',
    queryId: 'query-1',
    embeddingQuery: '太阳病 方剂',
    snapshot: snapshot,
    matches: matches,
    currentChunks: chunks,
  );
}

void _expectSameBatch(CandidateEvidenceBatch actual, CandidateEvidenceBatch expected) {
  expect(actual.status, expected.status);
  expect(actual.diagnostics, expected.diagnostics);
  expect(
    actual.derivedQueries.single.queryId,
    expected.derivedQueries.single.queryId,
  );
  expect(
    actual.candidates.map((candidate) => candidate.sourceId).toList(),
    expected.candidates.map((candidate) => candidate.sourceId).toList(),
  );
  expect(actual.candidates.length, expected.candidates.length);
  for (var index = 0; index < expected.candidates.length; index++) {
    final actualCandidate = actual.candidates[index];
    final expectedCandidate = expected.candidates[index];
    expect(actualCandidate.evidenceId, expectedCandidate.evidenceId);
    expect(actualCandidate.sourceId, expectedCandidate.sourceId);
    expect(actualCandidate.sourceVersion, expectedCandidate.sourceVersion);
    expect(actualCandidate.materialKind, expectedCandidate.materialKind);
    expect(actualCandidate.title, expectedCandidate.title);
    expect(actualCandidate.excerpt, expectedCandidate.excerpt);
    expect(actualCandidate.queryId, expectedCandidate.queryId);
    expect(actualCandidate.retrievalMethod, expectedCandidate.retrievalMethod);
    expect(actualCandidate.matchBasis, expectedCandidate.matchBasis);
    expect(actualCandidate.completeness, expectedCandidate.completeness);
    expect(actualCandidate.sourceKey, expectedCandidate.sourceKey);
    expect(actualCandidate.sourceLabel, expectedCandidate.sourceLabel);
    expect(actualCandidate.localBacklink, expectedCandidate.localBacklink);
    expect(actualCandidate.hasLocalBacklink, expectedCandidate.hasLocalBacklink);
    expect(actualCandidate.assetId, expectedCandidate.assetId);
    expect(actualCandidate.bookId, expectedCandidate.bookId);
    expect(actualCandidate.chapterIndex, expectedCandidate.chapterIndex);
    expect(actualCandidate.chunkId, expectedCandidate.chunkId);
    expect(actualCandidate.chapterPath, expectedCandidate.chapterPath);
    expect(actualCandidate.verificationStatus, expectedCandidate.verificationStatus);
  }
}

void main() {
  setUp(AiEmbeddingChunkManifest.debugResetPublishedForQuery);
  tearDown(AiEmbeddingChunkManifest.debugResetPublishedForQuery);

  group('persisted-generation chunk manifest reconstruction', () {
    test('cold and hot retrieval skip document tokenization and match reference',
        () async {
      final sources = [
        _source(index: 1, lines: 60),
        _source(index: 2, lines: 42),
        _source(index: 3, lines: 12),
      ];
      final resolved = _localResolved();
      final snapshot = await _snapshotFromSources(
        sources: sources,
        chunkingMaxInputTokens: 512,
        counter: _FakeLocalTokenCounter(byLength: true),
      );
      expect(snapshot.vectors.length, greaterThan(sources.length));

      final queryCounter = _FakeLocalTokenCounter(count: 5);
      final documentCounter = _FakeLocalTokenCounter(count: 99);
      final service = _localService(
        resolved: resolved,
        loadSnapshot: () async => snapshot,
        loadSources: () => sources,
        queryCounter: queryCounter,
        documentCounter: documentCounter,
      );

      final coldWatch = Stopwatch()..start();
      final cold = await _retrieve(service, topK: 8);
      coldWatch.stop();
      expect(documentCounter.calls, 0);
      expect(queryCounter.calls, 1);
      final cached = service.debugCachedChunkManifest;
      expect(cached, isNotNull);
      expect(cached!.entries, hasLength(snapshot.vectors.length));
      expect(cached.entries.every((entry) => entry.tokenCount == null), isTrue);

      final hotWatch = Stopwatch()..start();
      final hot = await _retrieve(service, requestId: 'request-2', topK: 8);
      hotWatch.stop();
      expect(documentCounter.calls, 0);
      expect(identical(service.debugCachedChunkManifest, cached), isTrue);
      expect(
        hot.candidates.map((candidate) => candidate.chunkId).toList(),
        cold.candidates.map((candidate) => candidate.chunkId).toList(),
      );
      expect(
        hot.candidates.map((candidate) => candidate.excerpt).toList(),
        cold.candidates.map((candidate) => candidate.excerpt).toList(),
      );

      final reference = await _referenceBatch(
        snapshot: snapshot,
        sources: sources,
        chunkingMaxInputTokens: 512,
        freshCounter: _FakeLocalTokenCounter(byLength: true),
        topK: 8,
      );
      _expectSameBatch(cold, reference);
      // ignore: avoid_print
      print('PERF_REUSE reconstruction cold_ms=${coldWatch.elapsedMilliseconds} '
          'hot_ms=${hotWatch.elapsedMilliseconds} '
          'doc_tokenizer_calls=${documentCounter.calls} '
          'chunks=${cached.entries.length}');
    });

    test('rebuilds the manifest when the generation identity changes',
        () async {
      final resolved = _localResolved();
      final firstSources = [_source(index: 1, lines: 42)];
      final secondSources = [_source(index: 2, lines: 42)];
      final firstSnapshot = await _snapshotFromSources(
        sources: firstSources,
        chunkingMaxInputTokens: 512,
        counter: _FakeLocalTokenCounter(byLength: true),
        generationId: 'local-embedding-generation-a',
      );
      final secondSnapshot = await _snapshotFromSources(
        sources: secondSources,
        chunkingMaxInputTokens: 512,
        counter: _FakeLocalTokenCounter(byLength: true),
        generationId: 'local-embedding-generation-b',
      );

      var snapshot = firstSnapshot;
      var sources = firstSources;
      final documentCounter = _FakeLocalTokenCounter(count: 99);
      final service = _localService(
        resolved: resolved,
        loadSnapshot: () async => snapshot,
        loadSources: () => sources,
        queryCounter: _FakeLocalTokenCounter(count: 5),
        documentCounter: documentCounter,
      );

      final first = await _retrieve(service);
      final firstManifest = service.debugCachedChunkManifest!;
      expect(documentCounter.calls, 0);

      snapshot = secondSnapshot;
      sources = secondSources;
      final second = await _retrieve(service, requestId: 'request-2');
      final secondManifest = service.debugCachedChunkManifest!;

      expect(identical(firstManifest, secondManifest), isFalse);
      expect(
        secondManifest.entries.map((entry) => entry.chunkId).toList(),
        isNot(firstManifest.entries.map((entry) => entry.chunkId).toList()),
      );
      expect(
        second.candidates.map((candidate) => candidate.sourceId).toSet(),
        secondSources.map((source) => source.sourceId).toSet(),
      );
      expect(first.candidates.map((candidate) => candidate.sourceId).toSet(),
          firstSources.map((source) => source.sourceId).toSet());
    });

    test('falls back to exact tokenization when the budget is not the pinned one',
        () async {
      final sources = [_source(index: 1, lines: 42)];
      final resolved = _localResolved(maxInputTokens: 256);
      final snapshot = await _snapshotFromSources(
        sources: sources,
        chunkingMaxInputTokens: 256,
        counter: _FakeLocalTokenCounter(byLength: true),
      );
      final documentCounter = _FakeLocalTokenCounter(byLength: true);
      final service = _localService(
        resolved: resolved,
        loadSnapshot: () async => snapshot,
        loadSources: () => sources,
        queryCounter: _FakeLocalTokenCounter(count: 5),
        documentCounter: documentCounter,
      );

      final batch = await _retrieve(service, topK: 8);
      expect(documentCounter.calls, greaterThan(0));
      final reference = await _referenceBatch(
        snapshot: snapshot,
        sources: sources,
        chunkingMaxInputTokens: 256,
        freshCounter: _FakeLocalTokenCounter(byLength: true),
        topK: 8,
      );
      _expectSameBatch(batch, reference);
    });

    test('rejects stale or mismatched identity instead of reusing a manifest',
        () async {
      final sources = [_source(index: 1, lines: 12)];
      final resolved = _localResolved();
      final snapshot = await _snapshotFromSources(
        sources: sources,
        chunkingMaxInputTokens: 512,
        counter: _FakeLocalTokenCounter(byLength: true),
      );
      final documentCounter = _FakeLocalTokenCounter(byLength: true);
      final service = _localService(
        resolved: resolved,
        loadSnapshot: () async => snapshot,
        loadSources: () => sources,
        queryCounter: _FakeLocalTokenCounter(count: 5),
        documentCounter: documentCounter,
      );
      await _retrieve(service);
      expect(documentCounter.calls, 0);

      // Source snapshot drift is rejected before any chunk manifest work.
      final staleService = _localService(
        resolved: resolved,
        loadSnapshot: () async => snapshot,
        loadSources: () => [_source(
              index: 1,
              lines: 12,
              sourceVersion: 'source-version-2',
            )],
        queryCounter: _FakeLocalTokenCounter(count: 5),
        documentCounter: documentCounter,
      );
      await expectLater(
        _retrieve(staleService),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_QUERY_SOURCE_SNAPSHOT_STALE',
        )),
      );

      // Model-space drift (fingerprint or tokenizer) is rejected before reuse.
      final modelDriftSnapshot = await _snapshotFromSources(
        sources: sources,
        chunkingMaxInputTokens: 512,
        counter: _FakeLocalTokenCounter(byLength: true),
        modelFingerprint: 'b' * 64,
      );
      await expectLater(
        _retrieve(_localService(
          resolved: resolved,
          loadSnapshot: () async => modelDriftSnapshot,
          loadSources: () => sources,
          queryCounter: _FakeLocalTokenCounter(count: 5),
          documentCounter: documentCounter,
        )),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_QUERY_MODEL_SPACE_MISMATCH',
        )),
      );

      final tokenizerDriftSnapshot = await _snapshotFromSources(
        sources: sources,
        chunkingMaxInputTokens: 512,
        counter: _FakeLocalTokenCounter(byLength: true),
        tokenizerRevision: 'f' * 40,
      );
      await expectLater(
        _retrieve(_localService(
          resolved: resolved,
          loadSnapshot: () async => tokenizerDriftSnapshot,
          loadSources: () => sources,
          queryCounter: _FakeLocalTokenCounter(count: 5),
          documentCounter: documentCounter,
        )),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_QUERY_MODEL_SPACE_MISMATCH',
        )),
      );

      final chunkingDriftSnapshot = await _snapshotFromSources(
        sources: sources,
        chunkingMaxInputTokens: 512,
        counter: _FakeLocalTokenCounter(byLength: true),
        chunkingVersion: 'token-budget-v3',
      );
      await expectLater(
        _retrieve(_localService(
          resolved: resolved,
          loadSnapshot: () async => chunkingDriftSnapshot,
          loadSources: () => sources,
          queryCounter: _FakeLocalTokenCounter(count: 5),
          documentCounter: documentCounter,
        )),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_QUERY_CHUNKING_VERSION_MISMATCH',
        )),
      );
      expect(documentCounter.calls, 0);
    });

    test('corrupted persisted records fall back to tokenization and fail closed',
        () async {
      final sources = [
        _source(index: 1, lines: 42),
        _source(index: 2, lines: 12),
      ];
      final resolved = _localResolved();
      final cleanSnapshot = await _snapshotFromSources(
        sources: sources,
        chunkingMaxInputTokens: 512,
        counter: _FakeLocalTokenCounter(byLength: true),
      );
      final corruptedSnapshot = AiActiveEmbeddingIndexSnapshot(
        generation: cleanSnapshot.generation,
        vectors: [
          for (final record in cleanSnapshot.vectors)
            record == cleanSnapshot.vectors.first
                ? _copyRecord(record, contentHash: 'f' * 64)
                : record,
        ],
      );
      final allChunks = cleanSnapshot.vectors.length;

      final documentCounter = _FakeLocalTokenCounter(byLength: true);
      final service = _localService(
        resolved: resolved,
        loadSnapshot: () async => corruptedSnapshot,
        loadSources: () => sources,
        queryCounter: _FakeLocalTokenCounter(count: 5),
        documentCounter: documentCounter,
      );
      await expectLater(
        _retrieve(service, topK: allChunks),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_CONTENT_HASH_MISMATCH',
        )),
      );
      expect(documentCounter.calls, greaterThan(0));

      final failingCounter = _FakeLocalTokenCounter(byLength: true)
        ..failWith = StateError('AI_EMBEDDING_QUERY_TOKEN_COUNT_INVALID');
      final failingService = _localService(
        resolved: resolved,
        loadSnapshot: () async => corruptedSnapshot,
        loadSources: () => sources,
        queryCounter: _FakeLocalTokenCounter(count: 5),
        documentCounter: failingCounter,
      );
      await expectLater(
        _retrieve(failingService, topK: allChunks),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_QUERY_TOKEN_COUNT_INVALID',
        )),
      );
      expect(failingService.debugCachedChunkManifest, isNull);
    });
  });

  group('build-time chunk manifest publication', () {
    test('first query reuses the published manifest for the exact identity',
        () async {
      final sources = [
        _source(index: 1, lines: 6),
        _source(index: 2, lines: 5),
      ];
      final resolved = _localResolved();
      final buildSnapshot = await _snapshotFromSources(
        sources: sources,
        chunkingMaxInputTokens: 512,
        counter: _FakeLocalTokenCounter(byLength: true),
      );
      final chunks = await _chunksFor(
        sources: sources,
        maxInputTokens: 512,
        counter: _FakeLocalTokenCounter(byLength: true),
      );
      final bounded = <AiEmbeddingTokenBoundedChunk>[
        for (final chunk in chunks)
          AiEmbeddingTokenBoundedChunk(chunk: chunk, tokenCount: 7),
      ];
      final identity = AiLocalEmbeddingIndexModelIdentity.fromResolved(resolved);
      final key = AiEmbeddingChunkManifestKey(
        generationId: buildSnapshot.generation.generationId,
        sourceSnapshotHash: buildSnapshot.generation.sourceSnapshotHash,
        modelConfigId: identity.modelConfigId,
        modelFingerprint: identity.modelFingerprint,
        dimension: identity.dimension,
        normalization: AiEmbeddingNormalization.l2,
        tokenizerId: identity.tokenizerId,
        tokenizerRevision: identity.tokenizerRevision,
        chunkingVersion: buildSnapshot.generation.chunkingVersion,
        maxInputTokens: resolved.modelConfig!.maxInputTokens!,
        indexSchemaVersion: buildSnapshot.generation.indexSchemaVersion,
      );
      final built = AiEmbeddingChunkManifest.build(
        key: key,
        generation: buildSnapshot.generation,
        currentSourceSnapshotHash: buildSnapshot.generation.sourceSnapshotHash,
        boundedChunks: bounded,
      );
      AiEmbeddingChunkManifest.publishForQuery(built);

      final documentCounter = _FakeLocalTokenCounter(count: 99);
      final service = _localService(
        resolved: resolved,
        loadSnapshot: () async => buildSnapshot,
        loadSources: () => sources,
        queryCounter: _FakeLocalTokenCounter(count: 5),
        documentCounter: documentCounter,
      );
      final batch = await _retrieve(service, topK: 8);

      expect(documentCounter.calls, 0);
      expect(identical(service.debugCachedChunkManifest, built), isTrue);
      expect(
        service.debugCachedChunkManifest!.entries
            .every((entry) => entry.tokenCount == 7),
        isTrue,
      );
      final reference = await _referenceBatch(
        snapshot: buildSnapshot,
        sources: sources,
        chunkingMaxInputTokens: 512,
        freshCounter: _FakeLocalTokenCounter(byLength: true),
        topK: 8,
      );
      _expectSameBatch(batch, reference);
    });

    test('ignores a published manifest with a different cache key', () async {
      final sources = [_source(index: 1, lines: 5)];
      final resolved = _localResolved();
      final buildSnapshot = await _snapshotFromSources(
        sources: sources,
        chunkingMaxInputTokens: 512,
        counter: _FakeLocalTokenCounter(byLength: true),
      );
      final otherSnapshot = await _snapshotFromSources(
        sources: sources,
        chunkingMaxInputTokens: 512,
        counter: _FakeLocalTokenCounter(byLength: true),
        generationId: 'local-embedding-generation-other',
      );
      final chunks = await _chunksFor(
        sources: sources,
        maxInputTokens: 512,
        counter: _FakeLocalTokenCounter(byLength: true),
      );
      final identity = AiLocalEmbeddingIndexModelIdentity.fromResolved(resolved);
      final otherManifest = AiEmbeddingChunkManifest.build(
        key: AiEmbeddingChunkManifestKey(
          generationId: otherSnapshot.generation.generationId,
          sourceSnapshotHash: otherSnapshot.generation.sourceSnapshotHash,
          modelConfigId: identity.modelConfigId,
          modelFingerprint: identity.modelFingerprint,
          dimension: identity.dimension,
          normalization: AiEmbeddingNormalization.l2,
          tokenizerId: identity.tokenizerId,
          tokenizerRevision: identity.tokenizerRevision,
          chunkingVersion: buildSnapshot.generation.chunkingVersion,
          maxInputTokens: resolved.modelConfig!.maxInputTokens!,
          indexSchemaVersion: buildSnapshot.generation.indexSchemaVersion,
        ),
        generation: otherSnapshot.generation,
        currentSourceSnapshotHash: otherSnapshot.generation.sourceSnapshotHash,
        boundedChunks: [
          for (final chunk in chunks)
            AiEmbeddingTokenBoundedChunk(chunk: chunk, tokenCount: 7),
        ],
      );
      AiEmbeddingChunkManifest.publishForQuery(otherManifest);

      final service = _localService(
        resolved: resolved,
        loadSnapshot: () async => buildSnapshot,
        loadSources: () => sources,
        queryCounter: _FakeLocalTokenCounter(count: 5),
        documentCounter: _FakeLocalTokenCounter(count: 99),
      );
      await _retrieve(service);
      expect(identical(service.debugCachedChunkManifest, otherManifest), isFalse);
      expect(service.debugCachedChunkManifest!.key.generationId,
          buildSnapshot.generation.generationId);
    });
  });
}
