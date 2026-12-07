import '../data/ai_cloud_reasoning_consent_repository.dart';
import '../models/ai_embedding_index_generation.dart';
import '../models/ai_model_config.dart';
import '../models/ai_evidence.dart';
import 'ai_cloud_embedding_adapter.dart';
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
typedef AiCloudEmbeddingQueryInvoker = Future<AiCloudEmbeddingResponse> Function({
  required AiCloudEmbeddingRequest request,
  required AiCloudEmbeddingDataScope dataScope,
});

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
    required AiCloudEmbeddingQueryInvoker invokeCloudEmbedding,
    AiEmbeddingChunker chunker = const AiEmbeddingChunker(),
    AiVectorSimilaritySearch similaritySearch =
        const AiVectorSimilaritySearch(),
    AiEmbeddingCandidateEvidenceMapper candidateMapper =
        const AiEmbeddingCandidateEvidenceMapper(),
  })  : _resolveEmbeddingModel = resolveEmbeddingModel,
        _loadActiveSnapshot = loadActiveSnapshot,
        _loadCurrentSources = loadCurrentSources,
        _tokenCounter = tokenCounter,
        _invokeCloudEmbedding = invokeCloudEmbedding,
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
      tokenCounter: tokenCounter,
      invokeCloudEmbedding: invocationService.embed,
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
  final AiEmbeddingTokenCounter _tokenCounter;
  final AiCloudEmbeddingQueryInvoker _invokeCloudEmbedding;
  final AiEmbeddingChunker _chunker;
  final AiVectorSimilaritySearch _similaritySearch;
  final AiEmbeddingCandidateEvidenceMapper _candidateMapper;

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

    // This entry point is explicitly Cloud-only. A Local selection or an
    // unconfigured task is an error; no runtime/provider fallback is attempted.
    final resolved = await _resolveEmbeddingModel();
    final identity = AiCloudEmbeddingModelIdentity.fromResolved(resolved);
    if (_tokenCounter.tokenizerId != identity.tokenizerId ||
        _tokenCounter.tokenizerRevision != identity.tokenizerRevision) {
      throw StateError('AI_EMBEDDING_QUERY_TOKENIZER_IDENTITY_MISMATCH');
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
    _validateGenerationModelSpace(generation, identity);
    if (generation.chunkingVersion != _chunker.chunkingVersion) {
      throw StateError('AI_EMBEDDING_QUERY_CHUNKING_VERSION_MISMATCH');
    }

    final sources = await _loadCurrentSources();
    if (sources.isEmpty) {
      throw StateError('AI_EMBEDDING_QUERY_CURRENT_SOURCES_EMPTY');
    }
    final currentSourceSnapshotHash =
        computeAiEmbeddingSourceSnapshotHash(sources);
    if (currentSourceSnapshotHash != generation.sourceSnapshotHash) {
      throw StateError('AI_EMBEDDING_QUERY_SOURCE_SNAPSHOT_STALE');
    }
    final chunks = <AiEmbeddingTextChunk>[];
    for (final source in sources) {
      chunks.addAll(_chunker.chunk(source));
    }
    if (chunks.isEmpty) {
      throw StateError('AI_EMBEDDING_QUERY_CURRENT_CHUNKS_EMPTY');
    }

    final tokenCount = await _tokenCounter.countTokens(embeddingQuery);
    if (tokenCount <= 0) {
      throw StateError('AI_EMBEDDING_QUERY_TOKEN_COUNT_INVALID');
    }
    if (tokenCount > identity.maxInputTokens) {
      throw StateError('AI_EMBEDDING_QUERY_INPUT_LIMIT_EXCEEDED');
    }

    final request = AiCloudEmbeddingRequest(
      inputs: [embeddingQuery],
      tokenCounts: [tokenCount],
      expectedModelIdentity: identity,
    );
    // Only the user query crosses the network. Indexed source text and
    // candidate excerpts remain local throughout this query path.
    final response = await _invokeCloudEmbedding(
      request: request,
      dataScope: AiCloudEmbeddingDataScope.userText,
    );
    final vector = _validateQueryResponse(response, identity);
    final matches = _similaritySearch.rank(
      snapshot: snapshot,
      query: vector,
      limit: topK,
    );
    return _candidateMapper.map(
      requestId: requestId,
      originalQuery: originalQuery,
      queryId: queryId,
      embeddingQuery: embeddingQuery,
      snapshot: snapshot,
      matches: matches,
      currentChunks: chunks,
    );
  }

  static void _validateGenerationModelSpace(
    AiEmbeddingIndexGeneration generation,
    AiCloudEmbeddingModelIdentity identity,
  ) {
    final expectedNormalization = identity.normalization == 'l2'
        ? AiEmbeddingNormalization.l2
        : AiEmbeddingNormalization.none;
    if (generation.modelConfigId != identity.modelConfigId ||
        generation.modelFingerprint != identity.modelFingerprint ||
        generation.dimension != identity.dimension ||
        generation.normalization != expectedNormalization ||
        generation.tokenizerId != identity.tokenizerId ||
        generation.tokenizerRevision != identity.tokenizerRevision) {
      throw StateError('AI_EMBEDDING_QUERY_MODEL_SPACE_MISMATCH');
    }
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
