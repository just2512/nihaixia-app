import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../data/ai_model_config_repository.dart';
import '../models/ai_evidence.dart';
import '../models/ai_embedding_index_generation.dart';
import '../models/ai_model_config.dart';
import '../models/ai_task_model_selection.dart';
import 'ai_embedding_chunker.dart';
import 'ai_embedding_chunk_manifest_cache.dart';
import 'ai_embedding_classic_source_catalog.dart';
import 'ai_embedding_index_build_service.dart';
import 'ai_cloud_embedding_adapter.dart';
import 'ai_cloud_embedding_vector_retrieval_service.dart';
import 'ai_credential_vault.dart';
import 'ai_model_gateway.dart';
import 'ai_local_embedding_gateway_adapter.dart';
import 'local_ai_service.dart';
import 'local_ai_embedding_asset_import_service.dart';
import 'ai_runtime_access_coordinator.dart';
import 'ai_task_model_resolver.dart';
import 'ai_token_budget_policy.dart';
import 'ai_vector_index_store.dart';

typedef AiCloudEmbeddingBatchRetriever = Future<CandidateEvidenceBatch>
    Function({
  required String requestId,
  required String originalQuery,
  required String embeddingQuery,
  required String queryId,
  required int topK,
});

typedef AiCloudEmbeddingSelectionResolver =
    Future<AiResolvedTaskModel?> Function();
typedef AiEmbeddingIndexEnsurer = Future<bool> Function();

/// App-owned composition for the fixed Local EmbeddingGemma knowledge-base path.
///
/// It is created only after Pro ai_access is confirmed. Document indexing and
/// query embedding always use the same App-managed Local model, independent of
/// whether the separate generation runtime is configured for Cloud or E4B.
class AiCloudEmbeddingAppRetrieval {
  AiCloudEmbeddingAppRetrieval._({
    required this._resolveIfConfigured,
    required this._retrieve,
    this._ensureIndex,
  });

  /// A narrow fake seam for App and Widget regression tests. Production must
  /// use [createIfConfigured], which composes the existing Gateway and Vault.
  @visibleForTesting
  AiCloudEmbeddingAppRetrieval.forTesting({
    required AiCloudEmbeddingSelectionResolver resolveIfConfigured,
    required AiCloudEmbeddingBatchRetriever retrieve,
    AiEmbeddingIndexEnsurer? ensureIndex,
  }) : this._(
          resolveIfConfigured: resolveIfConfigured,
          retrieve: retrieve,
          ensureIndex: ensureIndex,
        );

  final AiCloudEmbeddingSelectionResolver _resolveIfConfigured;
  final AiCloudEmbeddingBatchRetriever _retrieve;
  final AiEmbeddingIndexEnsurer? _ensureIndex;
  Future<void>? _backgroundIndexBuild;
  Future<void> Function()? _pendingIndexBuildStarter;
  bool _disposed = false;

  Future<bool> prepareIndexForBackground() async =>
      await _ensureIndex?.call() ?? true;

  void startPendingIndexBuild() {
    if (_disposed || _backgroundIndexBuild != null) return;
    final starter = _pendingIndexBuildStarter;
    if (starter == null) return;
    _pendingIndexBuildStarter = null;
    final buildFuture = starter();
    _backgroundIndexBuild = buildFuture;
    unawaited(buildFuture.then<void>(
      (_) {
        if (identical(_backgroundIndexBuild, buildFuture)) {
          _backgroundIndexBuild = null;
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        if (identical(_backgroundIndexBuild, buildFuture)) {
          _backgroundIndexBuild = null;
        }
      },
    ));
  }

  static const int defaultTopK = 6;
  static const String _indexNotConfigured =
      'AI_EMBEDDING_VECTOR_INDEX_NOT_CONFIGURED';
  static const String _noMatches = 'AI_EMBEDDING_VECTOR_NO_MATCHES';

  /// Returns null when no Embedding path is configured, or while the first or
  /// stale full-corpus generation is being built in the background. In the
  /// latter case the caller continues with its established classic context.
  /// Invalid authorization and query-time inference failures remain errors.
  static Future<AiCloudEmbeddingAppRetrieval?> createIfConfigured({
    required AiRuntimeAccessCoordinator? accessCoordinator,
    AiModelConfigRepository? repository,
    AiCredentialVault? credentialVault,
    AiEmbeddingClassicSourceCatalog? sourceCatalog,
    AiEmbeddingIndexBuildProgressCallback? onIndexBuildProgress,
    AiEmbeddingChunkManifestCache? manifestCache,
  }) async {
    final configRepository = repository ?? AiModelConfigRepository();
    final AiTaskModelSelection? priorSelection;
    try {
      priorSelection =
          await configRepository.getTaskSelection(AiTaskKind.embedding);
    } on Object {
      throw const AiCloudEmbeddingAppRetrievalException(
        'AI_EMBEDDING_TASK_SELECTION_UNAVAILABLE',
      );
    }
    final coordinator = accessCoordinator;
    if (coordinator == null) {
      if (priorSelection == null ||
          priorSelection.selectionMode ==
              AiTaskModelSelectionMode.deterministicUnconfigured) {
        return null;
      }
      throw const AiCloudEmbeddingAppRetrievalException(
        'AI_RUNTIME_ACCESS_COORDINATOR_UNAVAILABLE',
      );
    }
    await coordinator.synchronize();
    if (!coordinator.canUseAi) return null;

    try {
      await LocalAiEmbeddingAssetImportService(
        repository: configRepository,
      ).ensureConfigured();
    } on Object catch (error) {
      throw AiCloudEmbeddingAppRetrievalException(_errorCode(error));
    }

    final selectedConfig = await configRepository
        .getModelConfig(LocalAiEmbeddingAssetImportService.modelConfigId);
    if (selectedConfig == null ||
        selectedConfig.runtimeKind != AiRuntimeKind.local ||
        selectedConfig.taskKind != AiTaskKind.embedding ||
        !selectedConfig.enabled ||
        selectedConfig.maxInputTokens !=
            LocalAiEmbeddingAssetImportService.embeddingGemmaMaxInputTokens) {
      throw const AiCloudEmbeddingAppRetrievalException(
        'AI_LOCAL_EMBEDDING_APP_BINDING_INVALID',
      );
    }

    final sourceReader =
        sourceCatalog ?? const AiEmbeddingClassicSourceCatalog();
    final AiCredentialVault vault;
    try {
      vault = credentialVault ?? AiCredentialVault();
    } on AiCredentialVaultException catch (error) {
      throw AiCloudEmbeddingAppRetrievalException(error.code);
    }
    final resolver = AiTaskModelResolver(
      repository: configRepository,
      credentialVault: vault,
      taskSelectionOverride: AiTaskModelSelection(
        taskKind: AiTaskKind.embedding,
        selectionMode: AiTaskModelSelectionMode.explicit,
        modelConfigId: LocalAiEmbeddingAssetImportService.modelConfigId,
      ),
    );
    final AiResolvedTaskModel initialResolved;
    try {
      final resolved =
          await resolver.resolveIfConfigured(AiTaskKind.embedding);
      if (resolved == null ||
          resolved.selectionMode ==
              AiTaskModelSelectionMode.deterministicUnconfigured ||
          resolved.modelConfig?.runtimeKind != AiRuntimeKind.local) {
        throw const AiCloudEmbeddingAppRetrievalException(
          'AI_LOCAL_EMBEDDING_APP_BINDING_MISSING',
        );
      }
      initialResolved = resolved;
    } on AiCloudEmbeddingAppRetrievalException {
      rethrow;
    } on AiTaskModelResolutionException catch (error) {
      throw AiCloudEmbeddingAppRetrievalException(error.code);
    } on Object {
      throw const AiCloudEmbeddingAppRetrievalException(
        'AI_EMBEDDING_TASK_SELECTION_UNAVAILABLE',
      );
    }

    final AiLocalEmbeddingIndexModelIdentity localIdentity;
    try {
      localIdentity =
          AiLocalEmbeddingIndexModelIdentity.fromResolved(initialResolved);
    } on Object catch (error) {
      throw AiCloudEmbeddingAppRetrievalException(_errorCode(error));
    }
    final localAiService = LocalAiService();
    final localCounter = AiLocalEmbeddingGemmaSentencePieceTokenCounter(
      localAiService: localAiService,
    );
    if (localCounter.tokenizerId != localIdentity.tokenizerId ||
        localCounter.tokenizerRevision != localIdentity.tokenizerRevision) {
      throw const AiCloudEmbeddingAppRetrievalException(
        'AI_LOCAL_EMBEDDING_TOKENIZER_IDENTITY_UNSUPPORTED',
      );
    }

    final vectorIndexStore = AiVectorIndexStore();
    const chunker = AiEmbeddingChunker();
    final gateway = AiModelGateway(
      accessCoordinator: coordinator,
      taskModelResolver: resolver,
      credentialVault: vault,
      adapterRegistry: AiModelTaskAdapterRegistry([
        AiLocalEmbeddingGatewayAdapter(
          localAiService: localAiService,
          tokenCounter: localCounter,
        ),
      ]),
      tokenBudgetPolicy: const AiTokenBudgetPolicy(),
    );
    // One process-wide single-slot manifest cache: the index builder publishes
    // the verified generation manifest and query retrieval reuses it instead
    // of re-chunking the full source catalog on every turn.
    final chunkManifestCache =
        manifestCache ?? AiEmbeddingChunkManifestCache.shared;
    final retrieval = AiCloudEmbeddingVectorRetrievalService.fromLocalGateway(
      taskModelResolver: resolver,
      gateway: gateway,
      vectorIndexStore: vectorIndexStore,
      tokenCounter: localCounter,
      sourceCatalog: sourceReader,
      chunker: chunker,
      manifestCache: chunkManifestCache,
    );
    final indexBuilder = AiEmbeddingIndexBuildService.fromLocalGateway(
      store: vectorIndexStore,
      taskModelResolver: resolver,
      gateway: gateway,
      tokenCounter: localCounter,
      releaseLocalRuntime: localAiService.releaseEmbeddingModel,
      chunker: chunker,
      manifestCache: chunkManifestCache,
    );

    void reportIndexProgress(AiEmbeddingIndexBuildProgress progress) {
      try {
        onIndexBuildProgress?.call(progress);
      } on Object {
        // A view observer must never affect index integrity or activation.
      }
    }

    late final AiCloudEmbeddingAppRetrieval app;
    Future<bool> ensureLocalIndex() async {
      await coordinator.synchronize();
      if (!coordinator.canUseAi) {
        throw const AiModelGatewayException('AI_LOCAL_ACCESS_UNAVAILABLE');
      }
      if (app._backgroundIndexBuild != null ||
          app._pendingIndexBuildStarter != null) {
        return false;
      }

      List<AiEmbeddingSourceDocument> sources = const [];
      String? resumableGenerationId;
      try {
        final latestResolved = await resolver.resolve(AiTaskKind.embedding);
        final latestIdentity =
            AiLocalEmbeddingIndexModelIdentity.fromResolved(latestResolved);
        // Ready checks reuse the immutable projected catalog and its cached
        // snapshot hash; the bundled source inventory is only projected and
        // hashed once per process instead of on every assistant turn.
        final sourceSnapshot = await sourceReader.loadSnapshot();
        sources = sourceSnapshot.sources;
        if (sources.isEmpty) {
          chunkManifestCache.invalidate();
          throw StateError('AI_EMBEDDING_INDEX_SOURCE_CATALOG_EMPTY');
        }
        final sourceSnapshotHash = sourceSnapshot.snapshotHash;
        final expectedNormalization = latestIdentity.normalization == 'l2'
            ? AiEmbeddingNormalization.l2
            : AiEmbeddingNormalization.none;
        final resumable = await vectorIndexStore.findResumableGeneration(
          modelConfigId: latestIdentity.modelConfigId,
          modelFingerprint: latestIdentity.modelFingerprint,
          dimension: latestIdentity.dimension,
          normalization: expectedNormalization.name,
          tokenizerId: latestIdentity.tokenizerId,
          tokenizerRevision: latestIdentity.tokenizerRevision,
          chunkingVersion: chunker.chunkingVersion,
          sourceSnapshotHash: sourceSnapshotHash,
          indexSchemaVersion: AiEmbeddingIndexBuildService.indexSchemaVersion,
        );
        resumableGenerationId = resumable?.generationId ??
            AiEmbeddingIndexBuildService.stableLocalGenerationId(
              model: latestIdentity,
              sourceSnapshotHash: sourceSnapshotHash,
              chunkingVersion: chunker.chunkingVersion,
            );
        // Readiness only compares generation identity: never load every
        // vector payload of the active index on each assistant turn.
        final generation = await vectorIndexStore.getActiveGeneration();
        final existingMatches = generation != null &&
            generation.status == AiEmbeddingIndexGenerationStatus.active &&
            generation.modelConfigId == latestIdentity.modelConfigId &&
            generation.modelFingerprint == latestIdentity.modelFingerprint &&
            generation.dimension == latestIdentity.dimension &&
            generation.normalization == expectedNormalization &&
            generation.tokenizerId == latestIdentity.tokenizerId &&
            generation.tokenizerRevision == latestIdentity.tokenizerRevision &&
            generation.chunkingVersion == chunker.chunkingVersion &&
            generation.sourceSnapshotHash == sourceSnapshotHash &&
            generation.indexSchemaVersion ==
                AiEmbeddingIndexBuildService.indexSchemaVersion;
        if (existingMatches) return true;
        // The ACTIVE generation is missing or no longer matches the current
        // source snapshot / model identity: drop any cached manifest so a
        // rebuild starts from freshly verified sources.
        chunkManifestCache.invalidate();
      } on Object {
        reportIndexProgress(AiEmbeddingIndexBuildProgress(
          phase: AiEmbeddingIndexBuildPhase.failed,
          sourceCount: sources.length,
          completedBatches: 0,
        ));
        // Initial full-index preparation must not block this answer. A later
        // user turn can re-evaluate the fixed Local model/index prerequisites.
        return false;
      }

      reportIndexProgress(AiEmbeddingIndexBuildProgress(
        phase: AiEmbeddingIndexBuildPhase.preparing,
        sourceCount: sources.length,
        completedBatches: 0,
      ));
      // Queue the full-corpus build but do not start it until the current
      // Assistant turn has completed its E4B inference and final render.
      app._pendingIndexBuildStarter = () async {
        try {
          await indexBuilder.build(
            generationId: resumableGenerationId!,
            sources: sources,
            onProgress: reportIndexProgress,
          );
        } on Object {
          reportIndexProgress(AiEmbeddingIndexBuildProgress(
            phase: AiEmbeddingIndexBuildPhase.failed,
            sourceCount: sources.length,
            completedBatches: 0,
          ));
          rethrow;
        }
      };
      return false;
    }

    app = AiCloudEmbeddingAppRetrieval._(
      resolveIfConfigured: () =>
          resolver.resolveIfConfigured(AiTaskKind.embedding),
      retrieve: retrieval.retrieve,
      ensureIndex: ensureLocalIndex,
    );
    return app;
  }

  Future<CandidateEvidenceBatch?> retrieveIfConfigured({
    required String requestId,
    required String originalQuery,
    required String embeddingQuery,
    required String queryId,
    int topK = defaultTopK,
  }) async {
    final AiResolvedTaskModel? resolved;
    try {
      resolved = await _resolveIfConfigured();
    } on AiTaskModelResolutionException catch (error) {
      throw AiCloudEmbeddingAppRetrievalException(error.code);
    } on Object {
      throw const AiCloudEmbeddingAppRetrievalException(
        'AI_EMBEDDING_TASK_SELECTION_UNAVAILABLE',
      );
    }
    if (resolved == null ||
        resolved.selectionMode ==
            AiTaskModelSelectionMode.deterministicUnconfigured) {
      return null;
    }
    if (resolved.requestedTaskKind != AiTaskKind.embedding ||
        resolved.modelConfig?.taskKind != AiTaskKind.embedding) {
      throw const AiCloudEmbeddingAppRetrievalException(
        'AI_EMBEDDING_TASK_KIND_MISMATCH',
      );
    }

    if (resolved.modelConfig?.runtimeKind != AiRuntimeKind.local) {
      throw const AiCloudEmbeddingAppRetrievalException(
        'AI_EMBEDDING_RUNTIME_UNSUPPORTED',
      );
    }
    try {
      AiLocalEmbeddingIndexModelIdentity.fromResolved(resolved);
    } on Object catch (error) {
      throw AiCloudEmbeddingAppRetrievalException(_errorCode(error));
    }

    try {
      final indexReady = await _ensureIndex?.call() ?? true;
      if (!indexReady) {
        // Initial or stale full-corpus indexing is a background warm-up. The
        // caller continues with the established classic retrieval context.
        return null;
      }
    } on AiCloudEmbeddingAppRetrievalException {
      rethrow;
    } on Object catch (error) {
      throw AiCloudEmbeddingAppRetrievalException(_errorCode(error));
    }

    final CandidateEvidenceBatch batch;
    try {
      batch = await _retrieve(
        requestId: requestId,
        originalQuery: originalQuery,
        embeddingQuery: embeddingQuery,
        queryId: queryId,
        topK: topK,
      );
    } on AiCloudEmbeddingAppRetrievalException {
      rethrow;
    } on Object catch (error) {
      throw AiCloudEmbeddingAppRetrievalException(_errorCode(error));
    }
    if (batch.originalQuery != originalQuery ||
        batch.requestId != requestId) {
      throw const AiCloudEmbeddingAppRetrievalException(
        'AI_CLOUD_EMBEDDING_RESULT_REQUEST_MISMATCH',
      );
    }
    if (batch.derivedQueries.length != 1 ||
        batch.derivedQueries.single.queryId != queryId ||
        batch.derivedQueries.single.query != embeddingQuery) {
      throw const AiCloudEmbeddingAppRetrievalException(
        'AI_CLOUD_EMBEDDING_RESULT_QUERY_MISMATCH',
      );
    }
    if (batch.diagnostics.contains(_indexNotConfigured)) {
      throw const AiCloudEmbeddingAppRetrievalException(
        _indexNotConfigured,
      );
    }
    if (batch.status == CandidateEvidenceBatchStatus.retrieved) {
      return batch;
    }
    if (batch.status == CandidateEvidenceBatchStatus.missing &&
        batch.diagnostics.contains(_noMatches) &&
        batch.candidates.isEmpty) {
      return batch;
    }
    throw const AiCloudEmbeddingAppRetrievalException(
      'AI_CLOUD_EMBEDDING_RETRIEVAL_INCOMPLETE',
    );
  }

  static String _errorCode(Object error) {
    if (error is AiCloudEmbeddingException) return error.code;
    if (error is AiCloudEmbeddingInvocationException) return error.code;
    if (error is AiModelGatewayException) return error.code;
    if (error is AiCredentialVaultException) return error.code;
    if (error is AiTaskModelResolutionException) return error.code;
    if (error is StateError) {
      final message = error.message;
      if (RegExp(r'^[A-Z][A-Z0-9_]+$').hasMatch(message)) {
        return message;
      }
    }
    if (error is ArgumentError) {
      final message = error.message;
      if (message is String &&
          RegExp(r'^[A-Z][A-Z0-9_]+$').hasMatch(message)) {
        return message;
      }
    }
    return 'AI_EMBEDDING_RETRIEVAL_FAILED';
  }

  // Retained for callers that own the retrieval composition. The App-managed
  // Local path owns no Cloud HTTP transport or external connection.
  void dispose() {
    _disposed = true;
    _pendingIndexBuildStarter = null;
  }
}

class AiCloudEmbeddingAppRetrievalException implements Exception {
  const AiCloudEmbeddingAppRetrievalException(this.code);

  final String code;

  @override
  String toString() => 'AiCloudEmbeddingAppRetrievalException($code)';
}
