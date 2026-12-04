import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../models/ai_embedding_index_generation.dart';
import '../models/ai_model_config.dart';
import 'ai_task_model_resolver.dart';
import 'ai_cloud_embedding_adapter.dart';
import 'ai_embedding_chunker.dart';
import 'ai_vector_index_store.dart';

/// Counts with the exact tokenizer identity pinned by the selected model.
/// No character-based estimate or implicit fallback is provided.
abstract interface class AiEmbeddingTokenCounter {
  String get tokenizerId;
  String get tokenizerRevision;

  Future<int> countTokens(String text);
}

typedef AiEmbeddingIndexModelResolver = Future<AiResolvedTaskModel> Function();

typedef AiEmbeddingIndexBatchExecutor = Future<AiCloudEmbeddingResponse>
    Function({
  required AiCloudEmbeddingRequest request,
  required AiCloudEmbeddingDataScope dataScope,
});

class AiEmbeddingIndexBuildResult {
  const AiEmbeddingIndexBuildResult({
    required this.generation,
    required this.sourceCount,
    required this.chunkCount,
    required this.batchCount,
  });

  final AiEmbeddingIndexGeneration generation;
  final int sourceCount;
  final int chunkCount;
  final int batchCount;
}

/// Builds one immutable embedding generation from App-owned source snapshots.
///
/// The source reader remains the caller's responsibility. This service only
/// accepts already resolved source documents, chunks them deterministically,
/// obtains exact token counts, calls the explicitly selected Cloud Embedding
/// invocation, and atomically activates the fully sealed generation.
///
/// It never changes the existing retrieval path or falls back to another
/// Provider/runtime. Production Cloud callers should use fromCloudInvocation
/// so Provider consent, Gateway access and exact model-space pinning are kept.
class AiEmbeddingIndexBuildService {
  AiEmbeddingIndexBuildService({
    required AiVectorIndexStore store,
    required AiEmbeddingIndexModelResolver resolveEmbeddingModel,
    required AiEmbeddingIndexBatchExecutor embedBatch,
    required AiEmbeddingTokenCounter tokenCounter,
    AiEmbeddingChunker chunker = const AiEmbeddingChunker(),
    DateTime Function()? clock,
  })  : _store = store,
        _resolveEmbeddingModel = resolveEmbeddingModel,
        _embedBatch = embedBatch,
        _tokenCounter = tokenCounter,
        _chunker = chunker,
        _clock = clock ?? DateTime.now;

  factory AiEmbeddingIndexBuildService.fromCloudInvocation({
    required AiVectorIndexStore store,
    required AiTaskModelResolver taskModelResolver,
    required AiCloudEmbeddingInvocationService invocationService,
    required AiEmbeddingTokenCounter tokenCounter,
    AiEmbeddingChunker chunker = const AiEmbeddingChunker(),
    DateTime Function()? clock,
  }) {
    return AiEmbeddingIndexBuildService(
      store: store,
      resolveEmbeddingModel: () =>
          taskModelResolver.resolve(AiTaskKind.embedding),
      embedBatch: ({
        required AiCloudEmbeddingRequest request,
        required AiCloudEmbeddingDataScope dataScope,
      }) =>
          invocationService.embed(
        request: request,
        dataScope: dataScope,
      ),
      tokenCounter: tokenCounter,
      chunker: chunker,
      clock: clock,
    );
  }

  static const int indexSchemaVersion = 1;

  final AiVectorIndexStore _store;
  final AiEmbeddingIndexModelResolver _resolveEmbeddingModel;
  final AiEmbeddingIndexBatchExecutor _embedBatch;
  final AiEmbeddingTokenCounter _tokenCounter;
  final AiEmbeddingChunker _chunker;
  final DateTime Function() _clock;

  Future<AiEmbeddingIndexBuildResult> build({
    required String generationId,
    required List<AiEmbeddingSourceDocument> sources,
  }) async {
    if (generationId.trim().isEmpty || generationId != generationId.trim()) {
      throw ArgumentError.value(
        generationId,
        'generationId',
        'Must be non-empty and trimmed',
      );
    }
    if (sources.isEmpty) {
      throw StateError('AI_EMBEDDING_BUILD_SOURCES_EMPTY');
    }

    final orderedSources = List<AiEmbeddingSourceDocument>.of(sources)
      ..sort((left, right) => left.sourceId.compareTo(right.sourceId));
    final seenSourceIds = <String>{};
    for (final source in orderedSources) {
      if (!seenSourceIds.add(source.sourceId)) {
        throw StateError('AI_EMBEDDING_BUILD_DUPLICATE_SOURCE_ID');
      }
    }

    final resolved = await _resolveEmbeddingModel();
    final modelIdentity =
        AiCloudEmbeddingModelIdentity.fromResolved(resolved);
    if (_tokenCounter.tokenizerId != modelIdentity.tokenizerId ||
        _tokenCounter.tokenizerRevision != modelIdentity.tokenizerRevision) {
      throw StateError('AI_EMBEDDING_BUILD_TOKENIZER_IDENTITY_MISMATCH');
    }

    final chunks = <AiEmbeddingTextChunk>[];
    for (final source in orderedSources) {
      chunks.addAll(_chunker.chunk(source));
    }
    if (chunks.isEmpty) {
      throw StateError('AI_EMBEDDING_BUILD_CHUNKS_EMPTY');
    }

    // Token counts are resolved before creating a generation. A missing or
    // over-limit tokenizer result therefore cannot leave a partial DB record.
    final tokenCounts = <int>[];
    for (final chunk in chunks) {
      final count = await _tokenCounter.countTokens(chunk.content);
      if (count <= 0) {
        throw StateError('AI_EMBEDDING_BUILD_TOKEN_COUNT_UNKNOWN');
      }
      if (count > modelIdentity.maxInputTokens) {
        throw StateError('AI_EMBEDDING_BUILD_INPUT_LIMIT_EXCEEDED');
      }
      tokenCounts.add(count);
    }

    final latestBeforeCreate = await _resolveEmbeddingModel();
    if (!modelIdentity.matches(latestBeforeCreate)) {
      throw StateError('AI_EMBEDDING_BUILD_MODEL_SELECTION_CHANGED');
    }

    final sourceSnapshotHash = _sourceSnapshotHash(orderedSources);
    final generation = AiEmbeddingIndexGeneration(
      generationId: generationId,
      modelConfigId: modelIdentity.modelConfigId,
      modelFingerprint: modelIdentity.modelFingerprint,
      dimension: modelIdentity.dimension,
      normalization: _normalization(modelIdentity.normalization),
      tokenizerId: modelIdentity.tokenizerId,
      tokenizerRevision: modelIdentity.tokenizerRevision,
      chunkingVersion: _chunker.chunkingVersion,
      sourceSnapshotHash: sourceSnapshotHash,
      indexSchemaVersion: indexSchemaVersion,
      status: AiEmbeddingIndexGenerationStatus.building,
      createdAt: _clock(),
    );

    await _store.createGeneration(generation);
    final records = <AiEmbeddingVectorRecord>[];
    var batchCount = 0;
    try {
      for (var offset = 0; offset < chunks.length;) {
        final proposedEnd = offset + modelIdentity.maxBatchItems;
        final end = proposedEnd > chunks.length ? chunks.length : proposedEnd;
        final batchChunks = chunks.sublist(offset, end);
        final batchTokenCounts = tokenCounts.sublist(offset, end);
        final request = AiCloudEmbeddingRequest(
          inputs: batchChunks.map((chunk) => chunk.content).toList(),
          tokenCounts: batchTokenCounts,
          expectedModelIdentity: modelIdentity,
        );
        final response = await _embedBatch(
          request: request,
          dataScope: AiCloudEmbeddingDataScope.knowledge,
        );
        _validateResponse(response, modelIdentity, batchChunks.length);

        final batchRecords = <AiEmbeddingVectorRecord>[
          for (var index = 0; index < batchChunks.length; index++)
            batchChunks[index].toVectorRecord(response.embeddings[index]),
        ];
        await _store.addVectors(
          generationId: generationId,
          vectors: batchRecords,
        );
        records.addAll(batchRecords);
        batchCount++;
        offset = end;
      }

      final latestBeforeSeal = await _resolveEmbeddingModel();
      if (!modelIdentity.matches(latestBeforeSeal)) {
        throw StateError('AI_EMBEDDING_BUILD_MODEL_SELECTION_CHANGED');
      }

      final manifestChecksum = AiVectorIndexStore.computeManifestChecksum(
        generation: generation,
        vectors: records,
      );
      await _store.markValidating(
        generationId,
        expectedVectorCount: records.length,
        expectedManifestChecksum: manifestChecksum,
      );

      final latestBeforeActivation = await _resolveEmbeddingModel();
      if (!modelIdentity.matches(latestBeforeActivation)) {
        throw StateError('AI_EMBEDDING_BUILD_MODEL_SELECTION_CHANGED');
      }

      final active = await _store.activateGeneration(generationId);
      return AiEmbeddingIndexBuildResult(
        generation: active,
        sourceCount: orderedSources.length,
        chunkCount: chunks.length,
        batchCount: batchCount,
      );
    } on Object {
      // A failed staged generation is isolated from the prior ACTIVE one.
      // Preserve the original failure if cleanup itself cannot complete.
      try {
        await _store.markFailed(generationId);
      } on Object {
        // The generation remains non-ACTIVE; recovery can inspect it later.
      }
      rethrow;
    }
  }

  static String _sourceSnapshotHash(
    List<AiEmbeddingSourceDocument> orderedSources,
  ) {
    final manifest = <Object?>[
      1,
      for (final source in orderedSources)
        [
          source.sourceId,
          source.sourceVersion,
          source.sourceSnapshotHash,
        ],
    ];
    return sha256.convert(utf8.encode(jsonEncode(manifest))).toString();
  }

  static AiEmbeddingNormalization _normalization(String value) {
    return switch (value) {
      'none' => AiEmbeddingNormalization.none,
      'l2' => AiEmbeddingNormalization.l2,
      _ => throw StateError('AI_EMBEDDING_BUILD_NORMALIZATION_UNKNOWN'),
    };
  }

  static void _validateResponse(
    AiCloudEmbeddingResponse response,
    AiCloudEmbeddingModelIdentity model,
    int expectedCount,
  ) {
    if (response.reportedModel == null) {
      throw StateError('AI_EMBEDDING_BUILD_PROVIDER_MODEL_IDENTITY_UNKNOWN');
    }
    if (response.reportedModel != model.modelIdentifier) {
      throw StateError('AI_EMBEDDING_BUILD_PROVIDER_MODEL_IDENTITY_MISMATCH');
    }
    if (response.dimension != model.dimension) {
      throw StateError('AI_EMBEDDING_BUILD_RESPONSE_DIMENSION_MISMATCH');
    }
    if (response.normalization != model.normalization) {
      throw StateError('AI_EMBEDDING_BUILD_RESPONSE_NORMALIZATION_MISMATCH');
    }
    if (response.embeddings.length != expectedCount) {
      throw StateError('AI_EMBEDDING_BUILD_RESPONSE_COUNT_MISMATCH');
    }
    for (final vector in response.embeddings) {
      if (vector.length != model.dimension ||
          vector.any((value) => !value.isFinite)) {
        throw StateError('AI_EMBEDDING_BUILD_RESPONSE_VECTOR_INVALID');
      }
    }
  }
}
