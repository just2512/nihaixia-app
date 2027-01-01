import 'dart:async';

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
    AiEmbeddingQuerySourceSnapshotLoader? loadSourceSnapshot,
    required AiEmbeddingTokenCounter tokenCounter,
    AiEmbeddingTokenCounter? documentTokenCounter,
    AiCloudEmbeddingQueryInvoker? invokeCloudEmbedding,
    AiLocalEmbeddingQueryInvoker? invokeLocalEmbedding,
    AiEmbeddingChunker chunker = const AiEmbeddingChunker(),
    AiVectorSimilaritySearch similaritySearch =
        const AiVectorSimilaritySearch(),
    AiEmbeddingCandidateEvidenceMapper candidateMapper =
        const AiEmbeddingCandidateEvidenceMapper(),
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
        _candidateMapper = candidateMapper;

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

  /// Single-slot cache for the current ACTIVE generation's chunk manifest.
  /// Only one generation identity is ever retained; a different identity
  /// rebuilds and replaces it.
  AiEmbeddingChunkManifest? _cachedManifest;
  Future<AiEmbeddingChunkManifest>? _pendingManifestBuild;

  /// The manifest retained by the query-side cache, for cache tests.
  @visibleForTesting
  AiEmbeddingChunkManifest? get debugCachedChunkManifest => _cachedManifest;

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
    final perfWatch = kDebugMode ? (Stopwatch()..start()) : null;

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
      throw StateError('AI_EMBEDDING_QUERY_GENERATION_NOT_ACTIVE');
    }
    if (!generationMatches(generation)) {
      throw StateError('AI_EMBEDDING_QUERY_MODEL_SPACE_MISMATCH');
    }
    if (generation.chunkingVersion != _chunker.chunkingVersion) {
      throw StateError('AI_EMBEDDING_QUERY_CHUNKING_VERSION_MISMATCH');
    }

    final sourceSnapshot = _loadSourceSnapshot != null
        ? await _loadSourceSnapshot()
        : await _loadSourcesWithSnapshot();
    final sources = sourceSnapshot.sources;
    if (sources.isEmpty) {
      throw StateError('AI_EMBEDDING_QUERY_CURRENT_SOURCES_EMPTY');
    }
    final currentSourceSnapshotHash = sourceSnapshot.snapshotHash;
    if (currentSourceSnapshotHash != generation.sourceSnapshotHash) {
      throw StateError('AI_EMBEDDING_QUERY_SOURCE_SNAPSHOT_STALE');
    }
    final manifestKey = AiEmbeddingChunkManifestKey(
      generationId: generation.generationId,
      sourceSnapshotHash: generation.sourceSnapshotHash,
      modelConfigId: modelConfigId,
      modelFingerprint: modelFingerprint,
      dimension: modelDimension,
      normalization: generation.normalization,
      tokenizerId: localIdentity?.tokenizerId ?? cloudIdentity!.tokenizerId,
      tokenizerRevision:
          localIdentity?.tokenizerRevision ?? cloudIdentity!.tokenizerRevision,
      chunkingVersion: generation.chunkingVersion,
      maxInputTokens: maxInputTokens,
      indexSchemaVersion: generation.indexSchemaVersion,
    );
    final cachedManifest = _cachedManifest;
    final manifestCacheHit =
        cachedManifest != null && cachedManifest.key == manifestKey;
    final manifest = await _resolveChunkManifest(
      key: manifestKey,
      generation: generation,
      sources: sources,
      maxInputTokens: maxInputTokens,
      currentSourceSnapshotHash: currentSourceSnapshotHash,
    );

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
    final matches = _similaritySearch.rank(
      snapshot: snapshot,
      query: vector,
      limit: topK,
    );
    final batch = _candidateMapper.mapFromManifest(
      requestId: requestId,
      originalQuery: originalQuery,
      queryId: queryId,
      embeddingQuery: embeddingQuery,
      snapshot: snapshot,
      matches: matches,
      manifest: manifest,
      currentSources: sources,
      currentSourceSnapshotHash: currentSourceSnapshotHash,
    );
    if (kDebugMode) {
      perfWatch?.stop();
      debugPrint(
        'AI_EMBEDDING_RETRIEVAL_PERF manifest_cache_hit=$manifestCacheHit '
        'snapshot_hash_source=${_loadSourceSnapshot != null ? 'cached' : 'computed'} '
        'total_ms=${perfWatch?.elapsedMilliseconds ?? 0}',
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

  /// Returns the manifest for [key], sharing at most one in-flight build.
  ///
  /// A cache hit never re-chunks sources or recounts document tokens. A build
  /// failure clears the single-slot cache and is delivered to every concurrent
  /// waiter of the same build task.
  Future<AiEmbeddingChunkManifest> _resolveChunkManifest({
    required AiEmbeddingChunkManifestKey key,
    required AiEmbeddingIndexGeneration generation,
    required List<AiEmbeddingSourceDocument> sources,
    required int maxInputTokens,
    required String currentSourceSnapshotHash,
  }) async {
    final cached = _cachedManifest;
    if (cached != null && cached.key == key) {
      return cached;
    }
    final pending = _pendingManifestBuild;
    if (pending != null) {
      final manifest = await pending;
      if (manifest.key == key) {
        return manifest;
      }
      return _resolveChunkManifest(
        key: key,
        generation: generation,
        sources: sources,
        maxInputTokens: maxInputTokens,
        currentSourceSnapshotHash: currentSourceSnapshotHash,
      );
    }

    final completer = Completer<AiEmbeddingChunkManifest>();
    _pendingManifestBuild = completer.future;
    // Every waiter receives a failure through [completer]; this detached
    // listener keeps a failed shared build from surfacing as an unhandled
    // asynchronous error when no other request is waiting.
    unawaited(
      completer.future.then<void>(
        (_) {},
        onError: (Object _, StackTrace _) {},
      ),
    );
    try {
      final manifest = await _buildChunkManifest(
        key: key,
        generation: generation,
        sources: sources,
        maxInputTokens: maxInputTokens,
        currentSourceSnapshotHash: currentSourceSnapshotHash,
      );
      _cachedManifest = manifest;
      _pendingManifestBuild = null;
      completer.complete(manifest);
      return manifest;
    } on Object catch (error, stackTrace) {
      _cachedManifest = null;
      _pendingManifestBuild = null;
      completer.completeError(error, stackTrace);
      rethrow;
    }
  }

  Future<AiEmbeddingChunkManifest> _buildChunkManifest({
    required AiEmbeddingChunkManifestKey key,
    required AiEmbeddingIndexGeneration generation,
    required List<AiEmbeddingSourceDocument> sources,
    required int maxInputTokens,
    required String currentSourceSnapshotHash,
  }) async {
    final boundedChunks = <AiEmbeddingTokenBoundedChunk>[];
    for (final source in sources) {
      final bounded = await _chunker.chunkWithinTokenBudget(
        source: source,
        maxInputTokens: maxInputTokens,
        countTokens: _documentTokenCounter.countTokens,
        tokenCountUnknownErrorCode: 'AI_EMBEDDING_QUERY_TOKEN_COUNT_INVALID',
        inputLimitExceededErrorCode: 'AI_EMBEDDING_QUERY_INPUT_LIMIT_EXCEEDED',
      );
      boundedChunks.addAll(bounded);
    }
    if (boundedChunks.isEmpty) {
      throw StateError('AI_EMBEDDING_QUERY_CURRENT_CHUNKS_EMPTY');
    }
    return AiEmbeddingChunkManifest.build(
      key: key,
      generation: generation,
      currentSourceSnapshotHash: currentSourceSnapshotHash,
      boundedChunks: boundedChunks,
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
