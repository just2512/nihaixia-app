import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart'
    show debugPrint, kDebugMode, visibleForTesting;



import '../models/ai_embedding_index_generation.dart';
import '../models/ai_model_config.dart';
import 'ai_task_model_resolver.dart';
import 'ai_cloud_embedding_adapter.dart';
import 'ai_local_embedding_gateway_adapter.dart';
import 'ai_model_gateway.dart';
import 'ai_embedding_chunker.dart';
import 'ai_embedding_chunk_manifest_cache.dart';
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

typedef AiLocalEmbeddingIndexBatchExecutor =
    Future<AiLocalEmbeddingResponse> Function({
  required AiLocalEmbeddingRequest request,
});

enum AiEmbeddingIndexBuildPhase {
  preparing,
  chunking,
  embedding,
  sealing,
  completed,
  failed,
}

class AiEmbeddingIndexBuildProgress {
  const AiEmbeddingIndexBuildProgress({
    required this.phase,
    required this.sourceCount,
    required this.completedBatches,
    this.completedSources = 0,
    this.chunkCount,
    this.totalBatches,
  });

  final AiEmbeddingIndexBuildPhase phase;
  final int sourceCount;
  final int completedBatches;
  final int completedSources;
  final int? chunkCount;
  final int? totalBatches;
}

typedef AiEmbeddingIndexBuildProgressCallback =
    void Function(AiEmbeddingIndexBuildProgress progress);

/// Adapts the exact Local SentencePiece counter to the existing index builder.
/// The document prefix is counted exactly as the Native adapter will submit it.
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

/// The Local Embedding asset and task selection are pinned independently from
/// Cloud Provider metadata. Every batch and activation boundary re-resolves
/// this identity so a model/asset switch cannot mix vector spaces.
class AiLocalEmbeddingIndexModelIdentity {
  const AiLocalEmbeddingIndexModelIdentity({
    required this.modelConfigId,
    required this.modelIdentifier,
    required this.localAssetId,
    required this.modelFingerprint,
    required this.dimension,
    required this.normalization,
    required this.tokenizerId,
    required this.tokenizerRevision,
    required this.maxInputTokens,
    required this.maxBatchItems,
  });

  final String modelConfigId;
  final String modelIdentifier;
  final String localAssetId;
  final String modelFingerprint;
  final int dimension;
  final String normalization;
  final String tokenizerId;
  final String tokenizerRevision;
  final int maxInputTokens;
  final int maxBatchItems;

  factory AiLocalEmbeddingIndexModelIdentity.fromResolved(
    AiResolvedTaskModel resolved,
  ) {
    final model = resolved.modelConfig;
    final asset = resolved.localAsset;
    if (resolved.requestedTaskKind != AiTaskKind.embedding ||
        model == null ||
        model.taskKind != AiTaskKind.embedding ||
        model.runtimeKind != AiRuntimeKind.local ||
        !model.enabled ||
        asset == null ||
        asset.installStatus != 'installed' ||
        asset.taskKind != AiTaskKind.embedding ||
        asset.runtimeAdapterId != AiLocalEmbeddingGatewayAdapter.adapterIdentity ||
        asset.modelFormat != AiLocalEmbeddingGatewayAdapter.protocolIdentity ||
        model.localAssetId != asset.localAssetId ||
        model.modelIdentifier != asset.modelIdentifier ||
        model.modelRevision != asset.modelRevision ||
        model.modelFingerprint == null ||
        model.modelFingerprint != asset.sha256 ||
        model.tokenizerId == null ||
        model.tokenizerId != asset.tokenizerId ||
        model.tokenizerRevision == null ||
        model.tokenizerRevision != asset.tokenizerRevision ||
        model.embeddingDimension == null ||
        model.embeddingDimension != asset.embeddingDimension ||
        model.embeddingNormalization == null ||
        model.embeddingNormalization != asset.embeddingNormalization ||
        model.maxInputTokens == null ||
        model.maxInputTokens != asset.maxInputTokens ||
        model.maxBatchItems == null ||
        model.maxBatchItems != asset.maxBatchItems ||
        model.embeddingDimension! <= 0 ||
        model.maxInputTokens! <= 0 ||
        model.maxBatchItems! <= 0 ||
        model.maxBatchItems! > 20 ||
        (model.embeddingNormalization != 'l2' &&
            model.embeddingNormalization != 'none') ||
        model.modelFingerprint!.trim().isEmpty ||
        model.tokenizerId!.trim().isEmpty ||
        model.tokenizerRevision!.trim().isEmpty) {
      throw StateError('AI_LOCAL_EMBEDDING_MODEL_SPACE_IDENTITY_UNKNOWN');
    }

    return AiLocalEmbeddingIndexModelIdentity(
      modelConfigId: model.modelConfigId,
      modelIdentifier: model.modelIdentifier,
      localAssetId: asset.localAssetId,
      modelFingerprint: asset.sha256.toLowerCase(),
      dimension: model.embeddingDimension!,
      normalization: model.embeddingNormalization!,
      tokenizerId: model.tokenizerId!,
      tokenizerRevision: model.tokenizerRevision!,
      maxInputTokens: model.maxInputTokens!,
      maxBatchItems: model.maxBatchItems!,
    );
  }

  bool matches(AiResolvedTaskModel resolved) {
    try {
      final other = AiLocalEmbeddingIndexModelIdentity.fromResolved(resolved);
      return other.modelConfigId == modelConfigId &&
          other.modelIdentifier == modelIdentifier &&
          other.localAssetId == localAssetId &&
          other.modelFingerprint == modelFingerprint &&
          other.dimension == dimension &&
          other.normalization == normalization &&
          other.tokenizerId == tokenizerId &&
          other.tokenizerRevision == tokenizerRevision &&
          other.maxInputTokens == maxInputTokens &&
          other.maxBatchItems == maxBatchItems;
    } on Object {
      return false;
    }
  }
}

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
    AiEmbeddingIndexBatchExecutor? embedBatch,
    AiLocalEmbeddingIndexBatchExecutor? embedLocalBatch,
    required AiEmbeddingTokenCounter tokenCounter,
    Future<void> Function()? releaseLocalRuntime,
    AiEmbeddingChunker chunker = const AiEmbeddingChunker(),
    DateTime Function()? clock,
    int commitGroupSize = defaultCommitGroupSize,
    AiEmbeddingChunkManifestCache? manifestCache,
  })  : assert(commitGroupSize > 0),
        _store = store,
        _resolveEmbeddingModel = resolveEmbeddingModel,
        _embedBatch = embedBatch,
        _embedLocalBatch = embedLocalBatch,
        _tokenCounter = tokenCounter,
        _releaseLocalRuntime = releaseLocalRuntime,
        _chunker = chunker,
        _clock = clock ?? DateTime.now,
        _commitGroupSize = commitGroupSize,
        _manifestCache = manifestCache;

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

  /// Production Local composition. The supplied Gateway must register the
  /// existing [AiLocalEmbeddingGatewayAdapter]; this factory does not create a
  /// second Gateway, access the Native channel directly, or read credentials.
  factory AiEmbeddingIndexBuildService.fromLocalGateway({
    required AiVectorIndexStore store,
    required AiTaskModelResolver taskModelResolver,
    required AiModelGateway gateway,
    required AiLocalEmbeddingTokenCounter tokenCounter,
    Future<void> Function()? releaseLocalRuntime,
    AiEmbeddingChunker chunker = const AiEmbeddingChunker(),
    DateTime Function()? clock,
    AiEmbeddingChunkManifestCache? manifestCache,
  }) {
    return AiEmbeddingIndexBuildService(
      store: store,
      resolveEmbeddingModel: () =>
          taskModelResolver.resolve(AiTaskKind.embedding),
      embedLocalBatch: ({required request}) async {
        final response = await gateway.invoke(
          taskKind: AiTaskKind.embedding,
          request: request,
        );
        if (response is! AiLocalEmbeddingResponse) {
          throw const AiModelGatewayException(
            'AI_LOCAL_EMBEDDING_RESPONSE_TYPE_INVALID',
          );
        }
        return response;
      },
      tokenCounter: AiLocalEmbeddingDocumentTokenCounter(tokenCounter),
      releaseLocalRuntime: releaseLocalRuntime,
      chunker: chunker,
      clock: clock,
      manifestCache: manifestCache,
    );
  }

  static const int indexSchemaVersion = 1;

  /// Number of staged vectors committed in one SQLite transaction.
  ///
  /// Native inference still runs one bounded `maxBatchItems` request at a time,
  /// but committing each single-vector batch separately costs one durable
  /// SQLite transaction per chunk (6,838 fsync-class commits for a full index).
  /// Groups keep each commit atomic and resumable while bounding the loss on
  /// abrupt process exit to at most `defaultCommitGroupSize - 1` vectors that
  /// were computed but not yet committed; those chunks are simply re-embedded
  /// from the verified prefix on the next session.
  static const int defaultCommitGroupSize = 32;

  /// Stable identity for one fixed Local model + source snapshot + chunker.
  /// Reopening the app with the same inputs resolves to the same staged
  /// generation, so previously committed batches can be reused.
  static String stableLocalGenerationId({
    required AiLocalEmbeddingIndexModelIdentity model,
    required String sourceSnapshotHash,
    required String chunkingVersion,
  }) {
    final identity = jsonEncode(<Object?>[
      'local-embedding-generation-v1',
      model.modelConfigId,
      model.modelFingerprint,
      model.dimension,
      model.normalization,
      model.tokenizerId,
      model.tokenizerRevision,
      sourceSnapshotHash,
      chunkingVersion,
      indexSchemaVersion,
    ]);
    return 'local-embedding-${sha256.convert(utf8.encode(identity))}';
  }

  final AiVectorIndexStore _store;
  final AiEmbeddingIndexModelResolver _resolveEmbeddingModel;
  final AiEmbeddingIndexBatchExecutor? _embedBatch;
  final AiLocalEmbeddingIndexBatchExecutor? _embedLocalBatch;
  final AiEmbeddingTokenCounter _tokenCounter;
  final Future<void> Function()? _releaseLocalRuntime;
  final AiEmbeddingChunker _chunker;
  final DateTime Function() _clock;
  final int _commitGroupSize;
  final AiEmbeddingChunkManifestCache? _manifestCache;

  /// Process-wide single-flight guard for one deterministic generation ID.
  ///
  /// More than one App entry point can own an independent retrieval
  /// composition (for example the root assistant screen and a contextual
  /// sheet). Two concurrent builders for the same staged generation would
  /// race on the same rows and mark the shared generation FAILED. Reject the
  /// second builder before it reads or writes any generation row.
  static final Set<String> _inFlightGenerationIds = <String>{};

  /// Test-only hook: process death discards the in-memory in-flight set, so
  /// lifecycle tests rebuild the process boundary by clearing it.
  @visibleForTesting
  static void debugResetInFlightBuildsForTest() {
    _inFlightGenerationIds.clear();
  }

  Future<AiEmbeddingIndexBuildResult> build({
    required String generationId,
    required List<AiEmbeddingSourceDocument> sources,
    AiEmbeddingIndexBuildProgressCallback? onProgress,
  }) async {
    if (!_inFlightGenerationIds.add(generationId)) {
      throw StateError('AI_EMBEDDING_GENERATION_BUILD_IN_PROGRESS');
    }
    try {
      return await _buildLocked(
        generationId: generationId,
        sources: sources,
        onProgress: onProgress,
      );
    } finally {
      _inFlightGenerationIds.remove(generationId);
    }
  }

  Future<AiEmbeddingIndexBuildResult> _buildLocked({
    required String generationId,
    required List<AiEmbeddingSourceDocument> sources,
    AiEmbeddingIndexBuildProgressCallback? onProgress,
  }) async {
    void report(
      AiEmbeddingIndexBuildPhase phase, {
      int completedBatches = 0,
      int? chunkCount,
      int? totalBatches,
      int completedSources = 0,
    }) {
      try {
        onProgress?.call(AiEmbeddingIndexBuildProgress(
          phase: phase,
          sourceCount: sources.length,
          completedBatches: completedBatches,
          completedSources: completedSources,
          chunkCount: chunkCount,
          totalBatches: totalBatches,
        ));
      } on Object {
        // Progress observers must never change index correctness or lifecycle.
      }
    }

    report(AiEmbeddingIndexBuildPhase.preparing);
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

    // Pin the active pointer before tokenizer/provider work. A second build
    // may activate while this one is awaiting I/O; this build must not later
    // replace that newer generation with its older source snapshot.
    final expectedActiveGenerationId = await _store.getActiveGenerationId();

    final orderedSources = List<AiEmbeddingSourceDocument>.of(sources)
      ..sort((left, right) => left.sourceId.compareTo(right.sourceId));
    final seenSourceIds = <String>{};
    for (final source in orderedSources) {
      if (!seenSourceIds.add(source.sourceId)) {
        throw StateError('AI_EMBEDDING_BUILD_DUPLICATE_SOURCE_ID');
      }
    }

    final resolved = await _resolveEmbeddingModel();
    final isLocal = resolved.modelConfig?.runtimeKind == AiRuntimeKind.local;
    final AiCloudEmbeddingModelIdentity? cloudIdentity;
    final AiLocalEmbeddingIndexModelIdentity? localIdentity;
    if (isLocal) {
      if (_embedLocalBatch == null) {
        throw StateError('AI_LOCAL_EMBEDDING_INDEX_EXECUTOR_NOT_REGISTERED');
      }
      localIdentity = AiLocalEmbeddingIndexModelIdentity.fromResolved(resolved);
      cloudIdentity = null;
      if (_tokenCounter.tokenizerId != localIdentity.tokenizerId ||
          _tokenCounter.tokenizerRevision != localIdentity.tokenizerRevision) {
        throw StateError('AI_EMBEDDING_BUILD_TOKENIZER_IDENTITY_MISMATCH');
      }
    } else {
      if (_embedBatch == null) {
        throw StateError('AI_CLOUD_EMBEDDING_INDEX_EXECUTOR_NOT_REGISTERED');
      }
      cloudIdentity = AiCloudEmbeddingModelIdentity.fromResolved(resolved);
      localIdentity = null;
      if (_tokenCounter.tokenizerId != cloudIdentity.tokenizerId ||
          _tokenCounter.tokenizerRevision != cloudIdentity.tokenizerRevision) {
        throw StateError('AI_EMBEDDING_BUILD_TOKENIZER_IDENTITY_MISMATCH');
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
    final maxBatchItems =
        localIdentity?.maxBatchItems ?? cloudIdentity!.maxBatchItems;
    final tokenizerId =
        localIdentity?.tokenizerId ?? cloudIdentity!.tokenizerId;
    final tokenizerRevision =
        localIdentity?.tokenizerRevision ?? cloudIdentity!.tokenizerRevision;

    bool selectionMatches(AiResolvedTaskModel latest) => isLocal
        ? localIdentity!.matches(latest)
        : cloudIdentity!.matches(latest);

    // Native Embedding is build-session-scoped, not batch-scoped. Keep the
    // pinned Engine resident across sequential batch=1 calls, then release it
    // once before sealing/activation. A failed build also attempts cleanup.
    var localRuntimeUsed = false;
    var localRuntimeReleaseAttempted = false;
    Future<void> releaseLocalRuntimeForBuild() async {
      if (!isLocal || !localRuntimeUsed || localRuntimeReleaseAttempted) return;
      localRuntimeReleaseAttempted = true;
      await _releaseLocalRuntime?.call();
    }

    // Index construction and retrieval provenance mapping share the exact
    // tokenizer-aware chunker, so their source chunk identities stay aligned.
    final bounded = <AiEmbeddingTokenBoundedChunk>[];
    report(AiEmbeddingIndexBuildPhase.chunking);
    var completedSources = 0;
    for (final source in orderedSources) {
      bounded.addAll(await _chunker.chunkWithinTokenBudget(
        source: source,
        maxInputTokens: maxInputTokens,
        countTokens: _tokenCounter.countTokens,
      ));
      completedSources++;
      report(
        AiEmbeddingIndexBuildPhase.chunking,
        completedSources: completedSources,
      );
    }
    if (bounded.isEmpty) {
      throw StateError('AI_EMBEDDING_BUILD_CHUNKS_EMPTY');
    }
    final chunks = bounded.map((item) => item.chunk).toList(growable: false);
    final tokenCounts = bounded.map((item) => item.tokenCount).toList();
    final totalBatches = (chunks.length + maxBatchItems - 1) ~/ maxBatchItems;
    report(
      AiEmbeddingIndexBuildPhase.embedding,
      chunkCount: chunks.length,
      totalBatches: totalBatches,
    );

    final latestBeforeCreate = await _resolveEmbeddingModel();
    if (!selectionMatches(latestBeforeCreate)) {
      throw StateError('AI_EMBEDDING_BUILD_MODEL_SELECTION_CHANGED');
    }

    final sourceSnapshotHash =
        computeAiEmbeddingSourceSnapshotHash(orderedSources);
    final generation = AiEmbeddingIndexGeneration(
      generationId: generationId,
      modelConfigId: modelConfigId,
      modelFingerprint: modelFingerprint,
      dimension: modelDimension,
      normalization: _normalization(modelNormalization),
      tokenizerId: tokenizerId,
      tokenizerRevision: tokenizerRevision,
      chunkingVersion: _chunker.chunkingVersion,
      sourceSnapshotHash: sourceSnapshotHash,
      indexSchemaVersion: indexSchemaVersion,
      status: AiEmbeddingIndexGenerationStatus.building,
      createdAt: _clock(),
    );

    _ChunkManifestIndex? chunkManifest;
    _ChunkManifestIndex chunkManifestIndex() =>
        chunkManifest ??= _ChunkManifestIndex(chunks);
    var committedVectorCount = 0;
    var batchCount = 0;
    var resumeFromValidating = false;
    var resumeFullPrefixUnverified = false;
    try {
      final existingGeneration = await _store.getGeneration(generationId);
      if (existingGeneration == null) {
        await _store.createGeneration(generation);
      } else if (existingGeneration.status ==
              AiEmbeddingIndexGenerationStatus.active) {
        throw StateError('AI_EMBEDDING_GENERATION_ALREADY_ACTIVE');
      } else if (existingGeneration.status ==
              AiEmbeddingIndexGenerationStatus.failed ||
          existingGeneration.status ==
              AiEmbeddingIndexGenerationStatus.retired) {
        await _store.deleteTerminalGeneration(generationId);
        await _store.createGeneration(generation);
      } else if (!_sameGenerationIdentity(existingGeneration, generation)) {
        // The stable ID should make this impossible. Do not mix vector spaces:
        // retire the stale staged rows and create a fresh generation identity.
        await _store.markFailed(generationId);
        await _store.deleteTerminalGeneration(generationId);
        await _store.createGeneration(generation);
      } else {
        final stagedCount = await _store.countVectors(generationId);
        if (existingGeneration.status ==
            AiEmbeddingIndexGenerationStatus.validating) {
          resumeFromValidating = true;
          if (stagedCount > chunks.length) {
            throw StateError('AI_EMBEDDING_RESUME_VECTOR_COUNT_EXCEEDS_CHUNKS');
          }
          if (stagedCount != chunks.length) {
            throw StateError('AI_EMBEDDING_VALIDATING_GENERATION_INCOMPLETE');
          }
          committedVectorCount = stagedCount;
        } else if (stagedCount > chunks.length) {
          throw StateError('AI_EMBEDDING_RESUME_VECTOR_COUNT_EXCEEDS_CHUNKS');
        } else if (stagedCount == chunks.length) {
          // Every expected chunk is already committed. The combined
          // seal-and-activate scan validates order, identity, readable vector
          // shape and checksum in one transaction, so a separate prefix scan
          // would read the same corpus twice for no additional guarantee.
          committedVectorCount = stagedCount;
          resumeFullPrefixUnverified = true;
        } else {
          committedVectorCount = await _validateResumedPrefixStreaming(
            generationId: generationId,
            chunks: chunks,
            expectedDimension: modelDimension,
            chunkManifest: chunkManifestIndex(),
            committedCount: stagedCount,
          );
        }
        batchCount =
            (committedVectorCount + maxBatchItems - 1) ~/ maxBatchItems;
      }

      if (committedVectorCount > 0) {
        report(
          AiEmbeddingIndexBuildPhase.embedding,
          completedBatches: batchCount,
          chunkCount: chunks.length,
          totalBatches: totalBatches,
        );
      }

      // BUILDING resumes from the exact verified committed prefix. Each
      // addVectors call commits one atomic group of embedded vectors, so a
      // crash never exposes a partial group and the committed ordinal prefix
      // can always be re-validated. VALIDATING already has a sealed manifest
      // and goes straight to activation.
      if (!resumeFromValidating && committedVectorCount < chunks.length) {
        var offset = committedVectorCount;
        final pendingRecords = <AiEmbeddingVectorRecord>[];
        Future<void> commitPending() async {
          if (pendingRecords.isEmpty) return;
          final vectors = List<AiEmbeddingVectorRecord>.of(pendingRecords);
          pendingRecords.clear();
          await _store.addVectors(
            generationId: generationId,
            vectors: vectors,
          );
        }

        while (offset < chunks.length) {
          final proposedEnd = offset + maxBatchItems;
          final end =
              proposedEnd > chunks.length ? chunks.length : proposedEnd;
          final batchChunks = chunks.sublist(offset, end);
          final batchTokenCounts = tokenCounts.sublist(offset, end);
          final List<List<double>> batchVectors;
          if (isLocal) {
            localRuntimeUsed = true;
            final response = await _embedLocalBatch!(
              request: AiLocalEmbeddingRequest(
                purpose: AiLocalEmbeddingPurpose.document,
                inputs: batchChunks
                    .map((chunk) => AiLocalEmbeddingInput(text: chunk.content))
                    .toList(growable: false),
              ),
            );
            _validateLocalResponse(
              response,
              localIdentity!,
              batchChunks.length,
            );
            batchVectors = response.vectors;
          } else {
            final response = await _embedBatch!(
              request: AiCloudEmbeddingRequest(
                inputs: batchChunks.map((chunk) => chunk.content).toList(),
                tokenCounts: batchTokenCounts,
                expectedModelIdentity: cloudIdentity,
              ),
              dataScope: AiCloudEmbeddingDataScope.knowledge,
            );
            _validateResponse(response, cloudIdentity!, batchChunks.length);
            batchVectors = response.embeddings;
          }

          pendingRecords.addAll(<AiEmbeddingVectorRecord>[
            for (var index = 0; index < batchChunks.length; index++)
              batchChunks[index].toVectorRecord(batchVectors[index]),
          ]);
          if (pendingRecords.length >= _commitGroupSize) {
            await commitPending();
          }
          // Only the current commit group stays in memory; resume artifacts
          // and the sealed manifest are streamed from SQLite instead of
          // retaining the full vector corpus.
          batchCount++;
          report(
            AiEmbeddingIndexBuildPhase.embedding,
            completedBatches: batchCount,
            chunkCount: chunks.length,
            totalBatches: totalBatches,
          );
          offset = end;
        }
        await commitPending();
      }

      // All document vectors now exist in the staged generation. Release the
      // Local Embedding Engine once, before manifest sealing and activation.
      await releaseLocalRuntimeForBuild();

      report(
        AiEmbeddingIndexBuildPhase.sealing,
        completedBatches: batchCount,
        chunkCount: chunks.length,
        totalBatches: totalBatches,
      );
      // Seal and activation are one atomic transaction, so a single model
      // selection check immediately before it guards the activation boundary.
      final latestBeforeActivation = await _resolveEmbeddingModel();
      if (!selectionMatches(latestBeforeActivation)) {
        throw StateError('AI_EMBEDDING_BUILD_MODEL_SELECTION_CHANGED');
      }

      final AiEmbeddingIndexGeneration active;
      if (resumeFromValidating) {
        final validator = _ResumedPrefixValidator(
          chunks,
          chunkManifestIndex(),
          modelDimension,
          chunks.length,
        );
        active = await _store.activateGeneration(
          generationId,
          expectedActiveGenerationId: expectedActiveGenerationId,
          onRecord: validator.call,
        );
        if (validator.seen != chunks.length) {
          throw StateError('AI_EMBEDDING_VALIDATING_GENERATION_INCOMPLETE');
        }
      } else if (resumeFullPrefixUnverified) {
        final validator = _ResumedPrefixValidator(
          chunks,
          chunkManifestIndex(),
          modelDimension,
          chunks.length,
        );
        active = await _store.sealAndActivateGeneration(
          generationId,
          expectedVectorCount: chunks.length,
          expectedActiveGenerationId: expectedActiveGenerationId,
          onRecord: validator.call,
        );
        if (validator.seen != chunks.length) {
          throw StateError('AI_EMBEDDING_RESUME_PREFIX_MISMATCH');
        }
      } else {
        final validator = _SealRecordValidator(
          chunks,
          chunkManifestIndex(),
        );
        active = await _store.sealAndActivateGeneration(
          generationId,
          expectedVectorCount: chunks.length,
          expectedActiveGenerationId: expectedActiveGenerationId,
          onRecord: validator.call,
        );
        if (validator.seen != chunks.length) {
          throw StateError('AI_EMBEDDING_GENERATION_VECTOR_COUNT_MISMATCH');
        }
      }
      // Publish the verified manifest for the generation that is now ACTIVE
      // before notifying observers, so the next query reuses the exact source
      // documents, chunks, identities and tokenizer counts from this build.
      _publishChunkManifest(
        generation: active,
        sources: orderedSources,
        chunks: chunks,
        tokenCounts: tokenCounts,
        maxInputTokens: maxInputTokens,
      );
      report(
        AiEmbeddingIndexBuildPhase.completed,
        completedBatches: batchCount,
        chunkCount: chunks.length,
        totalBatches: totalBatches,
      );
      return AiEmbeddingIndexBuildResult(
        generation: active,
        sourceCount: orderedSources.length,
        chunkCount: chunks.length,
        batchCount: batchCount,
      );
    } on Object catch (error) {
      report(
        AiEmbeddingIndexBuildPhase.failed,
        completedBatches: batchCount,
        chunkCount: chunks.length,
        totalBatches: totalBatches,
      );
      // The fixed Local Embedding runtime is exclusive with E4B. A user's
      // answer turn that starts while this background build is between batches
      // makes Native reject the next batch until that reasoning turn is
      // finalized; the shared serial queue then fails this batch with the
      // transient pending-turn guard. Leave the staged generation BUILDING so
      // its durable prefix stays resumable on the next natural user turn
      // instead of being discarded and re-embedded from zero.
      final interruptedByPendingTurn =
          AiLocalEmbeddingGatewayAdapter.isReasoningTurnPendingError(error);
      // A failed staged generation is isolated from the prior ACTIVE one.
      // Preserve the original failure if cleanup itself cannot complete.
      if (!interruptedByPendingTurn) {
        try {
          final staged = await _store.getGeneration(generationId);
          if (staged != null &&
              (staged.status == AiEmbeddingIndexGenerationStatus.building ||
                  staged.status == AiEmbeddingIndexGenerationStatus.validating)) {
            await _store.markFailed(generationId);
          }
        } on Object {
          // The generation remains non-ACTIVE; recovery can inspect it later.
        }
      }
      rethrow;
    } finally {
      if (isLocal && localRuntimeUsed && !localRuntimeReleaseAttempted) {
        try {
          await releaseLocalRuntimeForBuild();
        } on Object {
          // Preserve the primary build failure. Native marks a failed release
          // as process-unavailable and rejects subsequent AI operations.
        }
      }
    }
  }

  /// Publishes the exact verified chunks of the newly ACTIVE generation to the
  /// process-bounded query manifest cache.
  ///
  /// Only an ACTIVE generation may populate the cache; a staged, failed or
  /// interrupted build never publishes partial data. Publication happens after
  /// atomic activation, so a cache failure can never invalidate or fail an
  /// already durable generation.
  void _publishChunkManifest({
    required AiEmbeddingIndexGeneration generation,
    required List<AiEmbeddingSourceDocument> sources,
    required List<AiEmbeddingTextChunk> chunks,
    required List<int> tokenCounts,
    required int maxInputTokens,
  }) {
    final cache = _manifestCache;
    if (cache == null ||
        generation.status != AiEmbeddingIndexGenerationStatus.active) {
      return;
    }
    try {
      cache.store(AiEmbeddingChunkManifest(
        identity: AiEmbeddingChunkManifestIdentity.fromGeneration(
          generation: generation,
          maxInputTokens: maxInputTokens,
        ),
        sources: sources,
        chunks: chunks,
        tokenCounts: tokenCounts,
      ));
    } on Object catch (error) {
      if (kDebugMode) {
        debugPrint(
          'AI_EMBEDDING_CHUNK_MANIFEST_PUBLISH_SKIPPED '
          'error_type=${error.runtimeType}',
        );
      }
    }
  }

  static bool _sameGenerationIdentity(
    AiEmbeddingIndexGeneration existing,
    AiEmbeddingIndexGeneration expected,
  ) {
    return existing.generationId == expected.generationId &&
        existing.modelConfigId == expected.modelConfigId &&
        existing.modelFingerprint == expected.modelFingerprint &&
        existing.dimension == expected.dimension &&
        existing.normalization == expected.normalization &&
        existing.tokenizerId == expected.tokenizerId &&
        existing.tokenizerRevision == expected.tokenizerRevision &&
        existing.chunkingVersion == expected.chunkingVersion &&
        existing.sourceSnapshotHash == expected.sourceSnapshotHash &&
        existing.indexSchemaVersion == expected.indexSchemaVersion;
  }

  /// Verifies the durable committed prefix one page at a time.
  ///
  /// Every stored record is decoded, checked against the expected chunk at its
  /// ordinal (source identity, chunk identity and content hash) and released
  /// before the next row/page is read. Only chunk metadata is indexed; no
  /// vector Map or re-ordered vector List is materialized. The canonical
  /// manifest digest is intentionally not computed here: sealing recomputes it
  /// once in the transaction that writes it.
  Future<int> _validateResumedPrefixStreaming({
    required String generationId,
    required List<AiEmbeddingTextChunk> chunks,
    required int expectedDimension,
    required _ChunkManifestIndex chunkManifest,
    required int committedCount,
  }) async {
    if (committedCount > chunks.length) {
      throw StateError('AI_EMBEDDING_RESUME_VECTOR_COUNT_EXCEEDS_CHUNKS');
    }
    if (committedCount == 0) return 0;
    final validator = _ResumedPrefixValidator(
      chunks,
      chunkManifest,
      expectedDimension,
      committedCount,
    );
    final scan = await _store.scanStoredVectors(
      generationId,
      onRecord: validator.call,
      computeChecksum: false,
    );
    if (scan.count != committedCount || validator.seen != committedCount) {
      throw StateError('AI_EMBEDDING_RESUME_PREFIX_MISMATCH');
    }
    return scan.count;
  }

  static bool _recordMatchesChunk(
    AiEmbeddingVectorRecord stored,
    AiEmbeddingTextChunk chunk,
  ) {
    final source = chunk.source;
    return stored.sourceId == source.sourceId &&
        stored.sourceVersion == source.sourceVersion &&
        stored.materialKind == source.materialKind &&
        stored.title == source.title &&
        stored.sourceKey == source.sourceKey &&
        stored.sourceLabel == source.sourceLabel &&
        stored.assetId == source.assetId &&
        stored.chapterPath == source.chapterPath &&
        stored.localBacklink == source.localBacklink &&
        stored.hasLocalBacklink == source.hasLocalBacklink &&
        stored.contentCompleteness == source.contentCompleteness &&
        stored.chunkId == chunk.chunkId &&
        stored.contentHash == chunk.contentHash;
  }

  static void _validateLocalResponse(
    AiLocalEmbeddingResponse response,
    AiLocalEmbeddingIndexModelIdentity model,
    int expectedCount,
  ) {
    if (response.modelConfigId != model.modelConfigId ||
        response.localAssetId != model.localAssetId ||
        response.modelFingerprint != model.modelFingerprint ||
        response.dimension != model.dimension ||
        response.normalization != model.normalization ||
        response.purpose != AiLocalEmbeddingPurpose.document ||
        response.vectors.length != expectedCount) {
      throw StateError('AI_LOCAL_EMBEDDING_BUILD_RESPONSE_IDENTITY_MISMATCH');
    }
    for (final vector in response.vectors) {
      if (vector.length != model.dimension ||
          vector.isEmpty ||
          vector.any((value) => !value.isFinite)) {
        throw StateError('AI_LOCAL_EMBEDDING_BUILD_RESPONSE_VECTOR_INVALID');
      }
      if (model.normalization == 'l2') {
        var squaredNorm = 0.0;
        for (final value in vector) {
          squaredNorm += value * value;
        }
        if (!squaredNorm.isFinite || (squaredNorm - 1).abs() > 0.002) {
          throw StateError(
            'AI_LOCAL_EMBEDDING_BUILD_RESPONSE_NORMALIZATION_INVALID',
          );
        }
      }
    }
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

/// Validates stored rows of a resumed generation against the expected manifest.
///
/// Only metadata is compared; the decoded record is released by the store
/// after each callback. [committedCount] is the length of the ordinal prefix
/// that was durably committed before the build resumed.
class _ResumedPrefixValidator {
  _ResumedPrefixValidator(
    this._chunks,
    this._chunkManifest,
    this._expectedDimension,
    this.committedCount,
  );

  final List<AiEmbeddingTextChunk> _chunks;
  final _ChunkManifestIndex _chunkManifest;
  final int _expectedDimension;
  final int committedCount;

  String? _lastChunkId;
  int seen = 0;

  void call(AiEmbeddingVectorRecord record) {
    if (_lastChunkId != null &&
        record.chunkId.compareTo(_lastChunkId!) <= 0) {
      throw StateError('AI_EMBEDDING_RESUME_STORED_VECTOR_INVALID');
    }
    _lastChunkId = record.chunkId;
    if (record.values.length != _expectedDimension) {
      throw StateError('AI_EMBEDDING_RESUME_STORED_VECTOR_INVALID');
    }
    final expectedIndex = _chunkManifest.indexOf(record.chunkId);
    if (expectedIndex == null || expectedIndex >= committedCount) {
      throw StateError('AI_EMBEDDING_RESUME_PREFIX_MISMATCH');
    }
    if (!AiEmbeddingIndexBuildService._recordMatchesChunk(
      record,
      _chunks[expectedIndex],
    )) {
      throw StateError('AI_EMBEDDING_RESUME_CHUNK_IDENTITY_MISMATCH');
    }
    seen++;
  }
}

/// Validates every stored row of a BUILDING generation during seal.
class _SealRecordValidator {
  _SealRecordValidator(this._chunks, this._chunkManifest);

  final List<AiEmbeddingTextChunk> _chunks;
  final _ChunkManifestIndex _chunkManifest;

  String? _lastChunkId;
  int seen = 0;

  void call(AiEmbeddingVectorRecord record) {
    if (_lastChunkId != null &&
        record.chunkId.compareTo(_lastChunkId!) <= 0) {
      throw StateError('AI_EMBEDDING_VECTOR_STORAGE_CORRUPT');
    }
    _lastChunkId = record.chunkId;
    final expectedIndex = _chunkManifest.indexOf(record.chunkId);
    if (expectedIndex == null) {
      throw StateError('AI_EMBEDDING_BUILD_STORED_CHUNK_UNEXPECTED');
    }
    if (!AiEmbeddingIndexBuildService._recordMatchesChunk(
      record,
      _chunks[expectedIndex],
    )) {
      throw StateError('AI_EMBEDDING_BUILD_STORED_CHUNK_IDENTITY_MISMATCH');
    }
    seen++;
  }
}

/// Sorted ordinal index over the expected chunk identities.
///
/// Stored rows arrive in `chunk_id` (hash) order while the resume prefix and
/// chunk identity are pinned by ordinal order. Keeping only sorted integer
/// ordinals lets validation look up the expected chunk by binary search
/// without building a full map or retaining any vector record.
class _ChunkManifestIndex {
  _ChunkManifestIndex(List<AiEmbeddingTextChunk> chunks)
      : _chunks = chunks,
        _sortedOrdinals = List<int>.generate(chunks.length, (index) => index)
          ..sort(
            (left, right) =>
                chunks[left].chunkId.compareTo(chunks[right].chunkId),
          );

  final List<AiEmbeddingTextChunk> _chunks;
  final List<int> _sortedOrdinals;

  int? indexOf(String chunkId) {
    var low = 0;
    var high = _sortedOrdinals.length - 1;
    while (low <= high) {
      final middle = (low + high) >> 1;
      final ordinal = _sortedOrdinals[middle];
      final comparison = _chunks[ordinal].chunkId.compareTo(chunkId);
      if (comparison == 0) return ordinal;
      if (comparison < 0) {
        low = middle + 1;
      } else {
        high = middle - 1;
      }
    }
    return null;
  }

  AiEmbeddingTextChunk? chunkAt(String chunkId) {
    final ordinal = indexOf(chunkId);
    return ordinal == null ? null : _chunks[ordinal];
  }
}
