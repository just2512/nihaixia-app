import 'package:flutter/foundation.dart'
    show debugPrint, kDebugMode, visibleForTesting;

import '../data/ai_cloud_reasoning_consent_repository.dart';
import '../models/ai_embedding_index_generation.dart';
import '../models/ai_model_config.dart';
import '../models/ai_evidence.dart';
import 'ai_cloud_embedding_adapter.dart';
import 'ai_local_embedding_gateway_adapter.dart';
import 'ai_embedding_candidate_evidence_mapper.dart';
import 'ai_embedding_chunker.dart';
import 'ai_embedding_chunk_manifest_cache.dart';
import 'ai_embedding_classic_source_catalog.dart';
import 'ai_embedding_index_build_service.dart';
import 'ai_model_gateway.dart';
import 'ai_task_model_resolver.dart';
import 'ai_vector_index_store.dart';
import 'ai_vector_similarity_search.dart';

typedef AiEmbeddingQueryModelResolver = Future<AiResolvedTaskModel> Function();
typedef AiEmbeddingQuerySnapshotLoader =
    Future<AiActiveEmbeddingIndexSnapshot?> Function();
typedef AiEmbeddingQuerySourceLoader =
    Future<List<AiEmbeddingSourceDocument>> Function();
typedef AiEmbeddingQuerySourceSnapshotLoader =
    Future<AiEmbeddingSourceSnapshot> Function();
typedef AiCloudEmbeddingQueryInvoker = Future<AiCloudEmbeddingResponse> Function({
  required AiCloudEmbeddingRequest request,
  required AiCloudEmbeddingDataScope dataScope,
});
typedef AiLocalEmbeddingQueryInvoker =
    Future<AiLocalEmbeddingResponse> Function({
  required AiLocalEmbeddingRequest request,
});

/// Counts exactly the Local adapter's user-query prefix with its pinned
/// SentencePiece tokenizer. No character/byte approximation is allowed.
class AiLocalEmbeddingDocumentTokenCounter implements AiEmbeddingTokenCounter {
  AiLocalEmbeddingDocumentTokenCounter(this.delegate);

  final AiLocalEmbeddingTokenCounter delegate;

  @override
  String get tokenizerId => delegate.tokenizerId;

  @override
  String get tokenizerRevision => delegate.tokenizerRevision;

  @override
  Future<int> countTokens(String text) => delegate.countTokens(
        AiLocalEmbeddingInput(text: text)
            .modelInput(AiLocalEmbeddingPurpose.document),
      );
}

class AiLocalEmbeddingQueryTokenCounter implements AiEmbeddingTokenCounter {
  AiLocalEmbeddingQueryTokenCounter(this.delegate);

  final AiLocalEmbeddingTokenCounter delegate;

  @override
  String get tokenizerId => delegate.tokenizerId;

  @override
  String get tokenizerRevision => delegate.tokenizerRevision;

  @override
  Future<int> countTokens(String text) => delegate.countTokens(
        AiLocalEmbeddingInput(text: text)
            .modelInput(AiLocalEmbeddingPurpose.query),
      );
}

/// Explicit Cloud-only query path over one proven ACTIVE vector generation.
///
/// This service is not registered in the default App retrieval path. It does
/// not fall back to Local, another Provider, keyword retrieval or an older
/// generation. Only the user query is sent to Cloud, under userText consent;
/// source text remains local and is supplied to the provenance mapper.
class AiCloudEmbeddingVectorRetrievalService {
  AiCloudEmbeddingVectorRetrievalService({
    required AiEmbeddingQueryModelResolver resolveEmbeddingModel,
    required AiEmbeddingQuerySnapshotLoader loadActiveSnapshot,
    required AiEmbeddingQuerySourceLoader loadCurrentSources,
    required AiEmbeddingTokenCounter tokenCounter,
    AiEmbeddingTokenCounter? documentTokenCounter,
    AiCloudEmbeddingQueryInvoker? invokeCloudEmbedding,
    AiLocalEmbeddingQueryInvoker? invokeLocalEmbedding,
    AiEmbeddingChunker chunker = const AiEmbeddingChunker(),
    AiVectorSimilaritySearch similaritySearch =
        const AiVectorSimilaritySearch(),
    AiEmbeddingCandidateEvidenceMapper candidateMapper =
        const AiEmbeddingCandidateEvidenceMapper(),
    AiEmbeddingQuerySourceSnapshotLoader? loadSourceSnapshot,
    AiEmbeddingChunkManifestCache? manifestCache,
  })  : _resolveEmbeddingModel = resolveEmbeddingModel,
        _loadActiveSnapshot = loadActiveSnapshot,
        _loadCurrentSources = loadCurrentSources,
        _loadSourceSnapshot = loadSourceSnapshot,
        _tokenCounter = tokenCounter,
        _documentTokenCounter = documentTokenCounter ?? tokenCounter,
        _invokeCloudEmbedding = invokeCloudEmbedding,
        _invokeLocalEmbedding = invokeLocalEmbedding,
        _chunker = chunker,
        _similaritySearch = similaritySearch,
        _candidateMapper = candidateMapper,
        _manifestCache = manifestCache ?? AiEmbeddingChunkManifestCache();

  /// Production dependency composition. Gateway remains the only dispatch
  /// boundary and re-checks ai_access, entitlement, AI switch, credentials,
  /// task selection and the exact selected model at call time.
  factory AiCloudEmbeddingVectorRetrievalService.fromDependencies({
    required AiTaskModelResolver taskModelResolver,
    required AiCloudEmbeddingInvocationService invocationService,
    required AiVectorIndexStore vectorIndexStore,
    required AiEmbeddingTokenCounter tokenCounter,
    AiEmbeddingClassicSourceCatalog sourceCatalog =
        const AiEmbeddingClassicSourceCatalog(),
    AiEmbeddingChunker chunker = const AiEmbeddingChunker(),
    AiVectorSimilaritySearch similaritySearch =
        const AiVectorSimilaritySearch(),
    AiEmbeddingCandidateEvidenceMapper candidateMapper =
        const AiEmbeddingCandidateEvidenceMapper(),
    AiEmbeddingChunkManifestCache? manifestCache,
  }) {
    return AiCloudEmbeddingVectorRetrievalService(
      resolveEmbeddingModel: () =>
          taskModelResolver.resolve(AiTaskKind.embedding),
      loadActiveSnapshot: vectorIndexStore.loadActiveSnapshot,
      loadCurrentSources: sourceCatalog.load,
      loadSourceSnapshot: sourceCatalog.loadSnapshot,
      tokenCounter: tokenCounter,
      invokeCloudEmbedding: invocationService.embed,
      chunker: chunker,
      similaritySearch: similaritySearch,
      candidateMapper: candidateMapper,
      manifestCache:
          manifestCache ?? AiEmbeddingChunkManifestCache.shared,
    );
  }

  /// Production Local composition over the same vector store, source catalog,
  /// similarity search and provenance mapper. All inference still crosses the
  /// existing AiModelGateway; this factory does not access Native directly.
  factory AiCloudEmbeddingVectorRetrievalService.fromLocalGateway({
    required AiTaskModelResolver taskModelResolver,
    required AiModelGateway gateway,
    required AiVectorIndexStore vectorIndexStore,
    required AiLocalEmbeddingTokenCounter tokenCounter,
    AiEmbeddingClassicSourceCatalog sourceCatalog =
        const AiEmbeddingClassicSourceCatalog(),
    AiEmbeddingChunker chunker = const AiEmbeddingChunker(),
    AiVectorSimilaritySearch similaritySearch =
        const AiVectorSimilaritySearch(),
    AiEmbeddingCandidateEvidenceMapper candidateMapper =
        const AiEmbeddingCandidateEvidenceMapper(),
    AiEmbeddingChunkManifestCache? manifestCache,
  }) {
    return AiCloudEmbeddingVectorRetrievalService(
      resolveEmbeddingModel: () =>
          taskModelResolver.resolve(AiTaskKind.embedding),
      loadActiveSnapshot: vectorIndexStore.loadActiveSnapshot,
      loadCurrentSources: sourceCatalog.load,
      loadSourceSnapshot: sourceCatalog.loadSnapshot,
      tokenCounter: AiLocalEmbeddingQueryTokenCounter(tokenCounter),
      documentTokenCounter: AiLocalEmbeddingDocumentTokenCounter(tokenCounter),
      invokeLocalEmbedding: ({required request}) async {
        final response = await gateway.invoke(
          taskKind: AiTaskKind.embedding,
          request: request,
        );
        if (response is! AiLocalEmbeddingResponse) {
          throw const AiModelGatewayException(
            'AI_LOCAL_EMBEDDING_QUERY_RESPONSE_TYPE_INVALID',
          );
        }
        return response;
      },
      chunker: chunker,
      similaritySearch: similaritySearch,
      candidateMapper: candidateMapper,
      manifestCache:
          manifestCache ?? AiEmbeddingChunkManifestCache.shared,
    );
  }

  /// Convenience composition that constructs the existing consent/Gateway
  /// invocation boundary. It never accesses credentials or HTTP directly.
  factory AiCloudEmbeddingVectorRetrievalService.fromGateway({
    required AiTaskModelResolver taskModelResolver,
    required AiCloudReasoningConsentRepository consentRepository,
    required AiModelGateway gateway,
    required AiVectorIndexStore vectorIndexStore,
    required AiEmbeddingTokenCounter tokenCounter,
    AiEmbeddingClassicSourceCatalog sourceCatalog =
        const AiEmbeddingClassicSourceCatalog(),
    AiEmbeddingChunker chunker = const AiEmbeddingChunker(),
    AiEmbeddingChunkManifestCache? manifestCache,
  }) {
    final invocationService = AiCloudEmbeddingInvocationService.fromDependencies(
      taskModelResolver: taskModelResolver,
      consentRepository: consentRepository,
      gateway: gateway,
    );
    return AiCloudEmbeddingVectorRetrievalService.fromDependencies(
      taskModelResolver: taskModelResolver,
      invocationService: invocationService,
      vectorIndexStore: vectorIndexStore,
      tokenCounter: tokenCounter,
      sourceCatalog: sourceCatalog,
      chunker: chunker,
      manifestCache: manifestCache,
    );
  }

  final AiEmbeddingQueryModelResolver _resolveEmbeddingModel;
  final AiEmbeddingQuerySnapshotLoader _loadActiveSnapshot;
  final AiEmbeddingQuerySourceLoader _loadCurrentSources;
  final AiEmbeddingQuerySourceSnapshotLoader? _loadSourceSnapshot;
  final AiEmbeddingTokenCounter _tokenCounter;
  final AiEmbeddingTokenCounter _documentTokenCounter;
  final AiCloudEmbeddingQueryInvoker? _invokeCloudEmbedding;
  final AiLocalEmbeddingQueryInvoker? _invokeLocalEmbedding;
  final AiEmbeddingChunker _chunker;
  final AiVectorSimilaritySearch _similaritySearch;
  final AiEmbeddingCandidateEvidenceMapper _candidateMapper;
  final AiEmbeddingChunkManifestCache _manifestCache;
  int _documentTokenizerCallCount = 0;
  int _lastQueryEmbeddingMs = 0;
  int _lastSimilarityRankMs = 0;
  int _lastTotalMs = 0;

  @visibleForTesting
  AiEmbeddingChunkManifestCache get manifestCache => _manifestCache;

  @visibleForTesting
  int get debugDocumentTokenizerCallCount => _documentTokenizerCallCount;

  @visibleForTesting
  int get debugLastQueryEmbeddingMs => _lastQueryEmbeddingMs;

  @visibleForTesting
  int get debugLastSimilarityRankMs => _lastSimilarityRankMs;

  @visibleForTesting
  int get debugLastTotalMs => _lastTotalMs;

  Future<CandidateEvidenceBatch> retrieve({
    required String requestId,
    required String originalQuery,
    required String embeddingQuery,
    required String queryId,
    required int topK,
  }) async {
    _requireText(requestId, 'requestId');
    _requireText(originalQuery, 'originalQuery');
    _requireText(embeddingQuery, 'embeddingQuery');
    _requireText(queryId, 'queryId');
    if (topK <= 0) {
      throw ArgumentError.value(topK, 'topK', 'Must be positive');
    }

    final totalWatch = Stopwatch()..start();
    final manifestBuildsBefore = _manifestCache.buildCount;
    final manifestHitsBefore = _manifestCache.hitCount;
    final catalogLoadsBefore =
        AiEmbeddingClassicSourceCatalog.projectionCount;
    var documentTokenizerCalls = 0;
    Future<int> countDocumentTokens(String text) async {
      documentTokenizerCalls++;
      _documentTokenizerCallCount++;
      return _documentTokenCounter.countTokens(text);
    }

    // A persisted explicit task selection chooses exactly one runtime.
    // Missing adapters fail closed; there is no Cloud/Local fallback.
    final resolved = await _resolveEmbeddingModel();
    final isLocal = resolved.modelConfig?.runtimeKind == AiRuntimeKind.local;
    final AiCloudEmbeddingModelIdentity? cloudIdentity;
    final AiLocalEmbeddingIndexModelIdentity? localIdentity;
    if (isLocal) {
      if (_invokeLocalEmbedding == null) {
        throw const AiModelGatewayException(
          'AI_LOCAL_EMBEDDING_QUERY_INVOKER_NOT_REGISTERED',
        );
      }
      localIdentity = AiLocalEmbeddingIndexModelIdentity.fromResolved(resolved);
      cloudIdentity = null;
      if (_tokenCounter.tokenizerId != localIdentity.tokenizerId ||
          _tokenCounter.tokenizerRevision != localIdentity.tokenizerRevision) {
        _manifestCache.invalidate();
        throw StateError('AI_EMBEDDING_QUERY_TOKENIZER_IDENTITY_MISMATCH');
      }
    } else {
      if (_invokeCloudEmbedding == null) {
        throw const AiCloudEmbeddingException(
          'AI_CLOUD_EMBEDDING_QUERY_INVOKER_NOT_REGISTERED',
        );
      }
      cloudIdentity = AiCloudEmbeddingModelIdentity.fromResolved(resolved);
      localIdentity = null;
      if (_tokenCounter.tokenizerId != cloudIdentity.tokenizerId ||
          _tokenCounter.tokenizerRevision != cloudIdentity.tokenizerRevision) {
        _manifestCache.invalidate();
        throw StateError('AI_EMBEDDING_QUERY_TOKENIZER_IDENTITY_MISMATCH');
      }
    }
    final modelConfigId =
        localIdentity?.modelConfigId ?? cloudIdentity!.modelConfigId;
    final modelFingerprint =
        localIdentity?.modelFingerprint ?? cloudIdentity!.modelFingerprint;
    final modelDimension =
        localIdentity?.dimension ?? cloudIdentity!.dimension;
    final modelNormalization =
        localIdentity?.normalization ?? cloudIdentity!.normalization;
    final maxInputTokens =
        localIdentity?.maxInputTokens ?? cloudIdentity!.maxInputTokens;
    bool generationMatches(AiEmbeddingIndexGeneration generation) {
      final expectedNormalization = modelNormalization == 'l2'
          ? AiEmbeddingNormalization.l2
          : AiEmbeddingNormalization.none;
      return generation.modelConfigId == modelConfigId &&
          generation.modelFingerprint == modelFingerprint &&
          generation.dimension == modelDimension &&
          generation.normalization == expectedNormalization &&
          generation.tokenizerId ==
              (localIdentity?.tokenizerId ?? cloudIdentity!.tokenizerId) &&
          generation.tokenizerRevision ==
              (localIdentity?.tokenizerRevision ??
                  cloudIdentity!.tokenizerRevision);
    }

    final snapshot = await _loadActiveSnapshot();
    if (snapshot == null) {
      // No ACTIVE generation means no cached manifest may stay reusable.
      _manifestCache.invalidate();
      return _missingBatch(
        requestId: requestId,
        originalQuery: originalQuery,
        embeddingQuery: embeddingQuery,
        queryId: queryId,
        diagnostic: 'AI_EMBEDDING_VECTOR_INDEX_NOT_CONFIGURED',
      );
    }

    final generation = snapshot.generation;
    if (generation.status != AiEmbeddingIndexGenerationStatus.active) {
      _manifestCache.invalidate();
      throw StateError('AI_EMBEDDING_QUERY_GENERATION_NOT_ACTIVE');
    }
    if (!generationMatches(generation)) {
      _manifestCache.invalidate();
      throw StateError('AI_EMBEDDING_QUERY_MODEL_SPACE_MISMATCH');
    }
    if (generation.chunkingVersion != _chunker.chunkingVersion) {
      _manifestCache.invalidate();
      throw StateError('AI_EMBEDDING_QUERY_CHUNKING_VERSION_MISMATCH');
    }
    if (generation.indexSchemaVersion !=
        AiEmbeddingIndexBuildService.indexSchemaVersion) {
      _manifestCache.invalidate();
      throw StateError('AI_EMBEDDING_QUERY_INDEX_SCHEMA_VERSION_MISMATCH');
    }

    final sourceSnapshot = _loadSourceSnapshot != null
        ? await _loadSourceSnapshot()
        : await _loadSourcesWithSnapshot();
    final sources = sourceSnapshot.sources;
    if (sources.isEmpty) {
      _manifestCache.invalidate();
      throw StateError('AI_EMBEDDING_QUERY_CURRENT_SOURCES_EMPTY');
    }
    if (sourceSnapshot.snapshotHash != generation.sourceSnapshotHash) {
      _manifestCache.invalidate();
      throw StateError('AI_EMBEDDING_QUERY_SOURCE_SNAPSHOT_STALE');
    }

    // Reuse the verified manifest of this exact ACTIVE generation. The
    // identity check covers generation ID, source snapshot, model space,
    // tokenizer, chunking version, input budget and index schema version; any
    // mismatch evicts the old manifest and forces a verified rebuild below.
    final manifestIdentity = AiEmbeddingChunkManifestIdentity.fromGeneration(
      generation: generation,
      maxInputTokens: maxInputTokens,
    );
    var manifest = _manifestCache.matching(manifestIdentity);
    if (manifest == null) {
      final orderedSources = List<AiEmbeddingSourceDocument>.of(sources)
        ..sort((left, right) => left.sourceId.compareTo(right.sourceId));
      final chunks = <AiEmbeddingTextChunk>[];
      final tokenCounts = <int>[];
      for (final source in orderedSources) {
        final bounded = await _chunker.chunkWithinTokenBudget(
          source: source,
          maxInputTokens: maxInputTokens,
          countTokens: countDocumentTokens,
          tokenCountUnknownErrorCode: 'AI_EMBEDDING_QUERY_TOKEN_COUNT_INVALID',
          inputLimitExceededErrorCode:
              'AI_EMBEDDING_QUERY_INPUT_LIMIT_EXCEEDED',
        );
        for (final item in bounded) {
          chunks.add(item.chunk);
          tokenCounts.add(item.tokenCount);
        }
      }
      if (chunks.isEmpty) {
        throw StateError('AI_EMBEDDING_QUERY_CURRENT_CHUNKS_EMPTY');
      }
      manifest = AiEmbeddingChunkManifest(
        identity: manifestIdentity,
        sources: orderedSources,
        chunks: chunks,
        tokenCounts: tokenCounts,
      );
      _manifestCache.store(manifest);
    }
    final chunks = manifest.chunks;

    final queryEmbeddingWatch = Stopwatch()..start();
    final tokenCount = await _tokenCounter.countTokens(embeddingQuery);
    if (tokenCount <= 0) {
      throw StateError('AI_EMBEDDING_QUERY_TOKEN_COUNT_INVALID');
    }
    if (tokenCount > maxInputTokens) {
      throw StateError('AI_EMBEDDING_QUERY_INPUT_LIMIT_EXCEEDED');
    }

    final AiEmbeddingQueryVector vector;
    if (isLocal) {
      final response = await _invokeLocalEmbedding!(
        request: AiLocalEmbeddingRequest(
          purpose: AiLocalEmbeddingPurpose.query,
          inputs: [AiLocalEmbeddingInput(text: embeddingQuery)],
        ),
      );
      vector = _validateLocalQueryResponse(
        response,
        localIdentity!,
      );
    } else {
      // Only the user query crosses the network. Indexed source text and
      // candidate excerpts remain local throughout this query path.
      final response = await _invokeCloudEmbedding!(
        request: AiCloudEmbeddingRequest(
          inputs: [embeddingQuery],
          tokenCounts: [tokenCount],
          expectedModelIdentity: cloudIdentity,
        ),
        dataScope: AiCloudEmbeddingDataScope.userText,
      );
      vector = _validateQueryResponse(response, cloudIdentity!);
    }
    queryEmbeddingWatch.stop();
    final similarityRankWatch = Stopwatch()..start();
    final matches = _similaritySearch.rank(
      snapshot: snapshot,
      query: vector,
      limit: topK,
    );
    similarityRankWatch.stop();
    final batch = _candidateMapper.map(
      requestId: requestId,
      originalQuery: originalQuery,
      queryId: queryId,
      embeddingQuery: embeddingQuery,
      snapshot: snapshot,
      matches: matches,
      currentChunks: chunks,
    );
    totalWatch.stop();
    _lastQueryEmbeddingMs = queryEmbeddingWatch.elapsedMilliseconds;
    _lastSimilarityRankMs = similarityRankWatch.elapsedMilliseconds;
    _lastTotalMs = totalWatch.elapsedMilliseconds;
    if (kDebugMode) {
      final manifestBuilds = _manifestCache.buildCount - manifestBuildsBefore;
      final manifestHit = _manifestCache.hitCount > manifestHitsBefore;
      final catalogLoads = AiEmbeddingClassicSourceCatalog.projectionCount -
          catalogLoadsBefore;
      debugPrint(
        'AI_EMBEDDING_RETRIEVAL_PERF manifest_cache_hit=$manifestHit '
        'source_catalog_loads=$catalogLoads '
        'chunk_manifest_builds=$manifestBuilds '
        'document_tokenizer_calls=$documentTokenizerCalls '
        'query_embedding_ms=$_lastQueryEmbeddingMs '
        'similarity_rank_ms=$_lastSimilarityRankMs '
        'total_ms=$_lastTotalMs '
        'source_catalog_loads_total='
        '${AiEmbeddingClassicSourceCatalog.projectionCount} '
        'chunk_manifest_builds_total=${_manifestCache.buildCount}',
      );
    }
    return batch;
  }

  Future<AiEmbeddingSourceSnapshot> _loadSourcesWithSnapshot() async {
    final sources = await _loadCurrentSources();
    return AiEmbeddingSourceSnapshot(
      sources: sources,
      snapshotHash: computeAiEmbeddingSourceSnapshotHash(sources),
    );
  }

  static AiEmbeddingQueryVector _validateLocalQueryResponse(
    AiLocalEmbeddingResponse response,
    AiLocalEmbeddingIndexModelIdentity identity,
  ) {
    if (response.modelConfigId != identity.modelConfigId ||
        response.localAssetId != identity.localAssetId ||
        response.modelFingerprint != identity.modelFingerprint ||
        response.dimension != identity.dimension ||
        response.normalization != identity.normalization ||
        response.purpose != AiLocalEmbeddingPurpose.query ||
        response.vectors.length != 1) {
      throw StateError('AI_LOCAL_EMBEDDING_QUERY_RESPONSE_IDENTITY_MISMATCH');
    }
    final values = response.vectors.single;
    if (values.length != identity.dimension ||
        values.isEmpty ||
        values.any((value) => !value.isFinite)) {
      throw StateError('AI_LOCAL_EMBEDDING_QUERY_VECTOR_INVALID');
    }
    if (identity.normalization == 'l2') {
      var squaredNorm = 0.0;
      for (final value in values) {
        squaredNorm += value * value;
      }
      if (!squaredNorm.isFinite || (squaredNorm - 1).abs() > 0.002) {
        throw StateError('AI_LOCAL_EMBEDDING_QUERY_VECTOR_NORMALIZATION_INVALID');
      }
    }
    return AiEmbeddingQueryVector(
      modelFingerprint: identity.modelFingerprint,
      dimension: identity.dimension,
      normalization: identity.normalization == 'l2'
          ? AiEmbeddingNormalization.l2
          : AiEmbeddingNormalization.none,
      values: values,
    );
  }

  static AiEmbeddingQueryVector _validateQueryResponse(
    AiCloudEmbeddingResponse response,
    AiCloudEmbeddingModelIdentity identity,
  ) {
    if (response.reportedModel == null || response.reportedModel!.trim().isEmpty) {
      throw StateError('AI_EMBEDDING_QUERY_PROVIDER_MODEL_IDENTITY_UNKNOWN');
    }
    if (response.reportedModel != identity.modelIdentifier) {
      throw StateError('AI_EMBEDDING_QUERY_PROVIDER_MODEL_MISMATCH');
    }
    if (response.dimension != identity.dimension) {
      throw StateError('AI_EMBEDDING_QUERY_DIMENSION_MISMATCH');
    }
    if (response.normalization != identity.normalization) {
      throw StateError('AI_EMBEDDING_QUERY_NORMALIZATION_MISMATCH');
    }
    if (response.embeddings.length != 1) {
      throw StateError('AI_EMBEDDING_QUERY_RESPONSE_COUNT_MISMATCH');
    }
    final values = response.embeddings.single;
    if (values.length != identity.dimension ||
        values.isEmpty ||
        values.any((value) => !value.isFinite)) {
      throw StateError('AI_EMBEDDING_QUERY_VECTOR_INVALID');
    }
    if (identity.normalization == 'l2') {
      var squaredNorm = 0.0;
      for (final value in values) {
        squaredNorm += value * value;
      }
      // Allow small floating-point serialization drift, but do not trust the
      // Provider's normalization label as proof that the returned values are
      // actually unit length.
      if (!squaredNorm.isFinite || (squaredNorm - 1).abs() > 0.002) {
        throw StateError('AI_EMBEDDING_QUERY_VECTOR_NORMALIZATION_INVALID');
      }
    }
    return AiEmbeddingQueryVector(
      modelFingerprint: identity.modelFingerprint,
      dimension: identity.dimension,
      normalization: identity.normalization == 'l2'
          ? AiEmbeddingNormalization.l2
          : AiEmbeddingNormalization.none,
      values: values,
    );
  }

  static CandidateEvidenceBatch _missingBatch({
    required String requestId,
    required String originalQuery,
    required String embeddingQuery,
    required String queryId,
    required String diagnostic,
  }) {
    return CandidateEvidenceBatch(
      requestId: requestId,
      originalQuery: originalQuery,
      derivedQueries: [
        DerivedEvidenceQuery(
          queryId: queryId,
          query: embeddingQuery,
          reasons: const ['ACTIVE_GENERATION_EMBEDDING_SIMILARITY'],
        ),
      ],
      status: CandidateEvidenceBatchStatus.missing,
      candidates: const [],
      diagnostics: [diagnostic],
    );
  }

  static void _requireText(String value, String field) {
    if (value.trim().isEmpty || value != value.trim()) {
      throw ArgumentError.value(value, field, 'Must be non-empty and trimmed');
    }
  }
}
