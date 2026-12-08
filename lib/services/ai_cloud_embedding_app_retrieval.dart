import 'package:flutter/foundation.dart' show visibleForTesting;

import '../data/ai_cloud_reasoning_consent_repository.dart';
import '../data/ai_model_config_repository.dart';
import '../models/ai_evidence.dart';
import '../models/ai_embedding_index_generation.dart';
import '../models/ai_model_config.dart';
import '../models/ai_task_model_selection.dart';
import 'ai_cl100k_base_tokenizer.dart';
import 'ai_cl100k_embedding_token_counter.dart';
import 'ai_embedding_chunker.dart';
import 'ai_embedding_classic_source_catalog.dart';
import 'ai_embedding_index_build_service.dart';
import 'ai_cloud_embedding_adapter.dart';
import 'ai_cloud_embedding_vector_retrieval_service.dart';
import 'ai_credential_vault.dart';
import 'ai_http_transport.dart';
import 'ai_model_gateway.dart';
import 'ai_local_embedding_gateway_adapter.dart';
import 'local_ai_service.dart';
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
typedef AiEmbeddingIndexEnsurer = Future<void> Function();

/// App-owned composition for the existing Cloud Embedding retrieval pipeline.
///
/// It only exists when the user has an explicit Cloud Embedding task
/// selection. No selection or an explicitly deterministic-unconfigured row
/// leaves the existing deterministic retrieval path unchanged. An explicit
/// Local selection is not treated as permission to route to Cloud.
class AiCloudEmbeddingAppRetrieval {
  AiCloudEmbeddingAppRetrieval._({
    required this._resolveIfConfigured,
    required this._retrieve,
    this._ownedTransport,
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
  final AiHttpTransport? _ownedTransport;
  final AiEmbeddingIndexEnsurer? _ensureIndex;

  static const int defaultTopK = 6;
  static const String _indexNotConfigured =
      'AI_EMBEDDING_VECTOR_INDEX_NOT_CONFIGURED';
  static const String _noMatches = 'AI_EMBEDDING_VECTOR_NO_MATCHES';

  /// Returns null only when no Embedding TaskSelection exists or the user has
  /// explicitly kept deterministic retrieval. Invalid configured selections
  /// are errors and never get mistaken for an unconfigured legacy path.
  static Future<AiCloudEmbeddingAppRetrieval?> createIfConfigured({
    required AiRuntimeAccessCoordinator? accessCoordinator,
    AiModelConfigRepository? repository,
    AiCredentialVault? credentialVault,
    AiHttpTransport? httpTransport,
    AiEmbeddingClassicSourceCatalog? sourceCatalog,
  }) async {
    final configRepository = repository ?? AiModelConfigRepository();
    final AiTaskModelSelection? selection;
    try {
      selection = await configRepository.getTaskSelection(AiTaskKind.embedding);
    } on Object {
      throw const AiCloudEmbeddingAppRetrievalException(
        'AI_EMBEDDING_TASK_SELECTION_UNAVAILABLE',
      );
    }
    if (selection == null ||
        selection.selectionMode ==
            AiTaskModelSelectionMode.deterministicUnconfigured) {
      return null;
    }
    if (selection.taskKind != AiTaskKind.embedding ||
        selection.selectionMode != AiTaskModelSelectionMode.explicit ||
        selection.modelConfigId == null) {
      throw const AiCloudEmbeddingAppRetrievalException(
        'AI_EMBEDDING_TASK_SELECTION_INVALID',
      );
    }

    // The persisted task choice is non-secret configuration. Read it before
    // deciding whether the shared coordinator is absent so an explicit Local
    // or Cloud selection cannot be mistaken for the legacy unconfigured path.
    final coordinator = accessCoordinator;
    if (coordinator == null) {
      throw const AiCloudEmbeddingAppRetrievalException(
        'AI_RUNTIME_ACCESS_COORDINATOR_UNAVAILABLE',
      );
    }

    final AiModelConfig? selectedConfig;
    try {
      selectedConfig =
          await configRepository.getModelConfig(selection.modelConfigId!);
    } on Object {
      throw const AiCloudEmbeddingAppRetrievalException(
        'AI_EMBEDDING_MODEL_CONFIG_UNAVAILABLE',
      );
    }
    if (selectedConfig == null ||
        selectedConfig.taskKind != AiTaskKind.embedding ||
        !selectedConfig.enabled) {
      throw const AiCloudEmbeddingAppRetrievalException(
        'AI_EMBEDDING_MODEL_CONFIG_INVALID',
      );
    }
    final isLocal = selectedConfig.runtimeKind == AiRuntimeKind.local;
    final sourceReader =
        sourceCatalog ?? const AiEmbeddingClassicSourceCatalog();

    await coordinator.synchronize();
    if (isLocal ? !coordinator.canUseAi : !coordinator.canUseCloudAi) {
      throw AiCloudEmbeddingAppRetrievalException(
        isLocal ? 'AI_LOCAL_ACCESS_UNAVAILABLE' : 'AI_CLOUD_ACCESS_UNAVAILABLE',
      );
    }

    // The existing task resolver is still the sole source of persisted model
    // and asset identity. Local resolution never reads a Provider credential.
    final AiCredentialVault vault;
    try {
      vault = credentialVault ?? AiCredentialVault();
    } on AiCredentialVaultException catch (error) {
      throw AiCloudEmbeddingAppRetrievalException(error.code);
    }
    final resolver = AiTaskModelResolver(
      repository: configRepository,
      credentialVault: vault,
    );
    final AiResolvedTaskModel? initialResolved;
    try {
      initialResolved =
          await resolver.resolveIfConfigured(AiTaskKind.embedding);
    } on AiTaskModelResolutionException catch (error) {
      throw AiCloudEmbeddingAppRetrievalException(error.code);
    } on Object {
      throw const AiCloudEmbeddingAppRetrievalException(
        'AI_EMBEDDING_TASK_SELECTION_UNAVAILABLE',
      );
    }
    if (initialResolved == null ||
        initialResolved.selectionMode ==
            AiTaskModelSelectionMode.deterministicUnconfigured) {
      return null;
    }

    if (isLocal) {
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

      // Both index generation and query embedding use this same Gateway and
      // exact Local adapter. The active index store/schema/source mapper are
      // the existing Stage 7 components; no second retrieval path is created.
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
      final retrieval = AiCloudEmbeddingVectorRetrievalService.fromLocalGateway(
        taskModelResolver: resolver,
        gateway: gateway,
        vectorIndexStore: vectorIndexStore,
        tokenCounter: localCounter,
        sourceCatalog: sourceReader,
        chunker: chunker,
      );
      final indexBuilder = AiEmbeddingIndexBuildService.fromLocalGateway(
        store: vectorIndexStore,
        taskModelResolver: resolver,
        gateway: gateway,
        tokenCounter: localCounter,
        chunker: chunker,
      );

      Future<void> ensureLocalIndex() async {
        await coordinator.synchronize();
        if (!coordinator.canUseAi) {
          throw const AiModelGatewayException('AI_LOCAL_ACCESS_UNAVAILABLE');
        }
        final latestResolved = await resolver.resolve(AiTaskKind.embedding);
        final latestIdentity =
            AiLocalEmbeddingIndexModelIdentity.fromResolved(latestResolved);
        final sources = await sourceReader.load();
        if (sources.isEmpty) {
          throw StateError('AI_EMBEDDING_INDEX_SOURCE_CATALOG_EMPTY');
        }
        final sourceSnapshotHash =
            computeAiEmbeddingSourceSnapshotHash(sources);
        final active = await vectorIndexStore.loadActiveSnapshot();
        final generation = active?.generation;
        final expectedNormalization =
            latestIdentity.normalization == 'l2'
                ? AiEmbeddingNormalization.l2
                : AiEmbeddingNormalization.none;
        final existingMatches = generation != null &&
            generation.status == AiEmbeddingIndexGenerationStatus.active &&
            generation.modelConfigId == latestIdentity.modelConfigId &&
            generation.modelFingerprint == latestIdentity.modelFingerprint &&
            generation.dimension == latestIdentity.dimension &&
            generation.normalization == expectedNormalization &&
            generation.tokenizerId == latestIdentity.tokenizerId &&
            generation.tokenizerRevision == latestIdentity.tokenizerRevision &&
            generation.chunkingVersion == chunker.chunkingVersion &&
            generation.sourceSnapshotHash == sourceSnapshotHash;
        if (existingMatches) return;

        await indexBuilder.build(
          generationId:
              'local-embedding-${DateTime.now().toUtc().microsecondsSinceEpoch}',
          sources: sources,
        );
      }

      return AiCloudEmbeddingAppRetrieval._(
        resolveIfConfigured: () =>
            resolver.resolveIfConfigured(AiTaskKind.embedding),
        retrieve: retrieval.retrieve,
        ensureIndex: ensureLocalIndex,
      );
    }

    if (initialResolved.modelConfig?.runtimeKind != AiRuntimeKind.cloud) {
      throw const AiCloudEmbeddingAppRetrievalException(
        'AI_EMBEDDING_RUNTIME_SELECTION_CHANGED',
      );
    }
    if (selectedConfig.tokenizerId != AiCl100kBaseTokenizer.tokenizerId ||
        selectedConfig.tokenizerRevision !=
            AiCl100kBaseTokenizer.tokenizerRevision) {
      throw const AiCloudEmbeddingAppRetrievalException(
        'AI_EMBEDDING_TOKENIZER_IDENTITY_UNSUPPORTED',
      );
    }

    final consentRepository = AiCloudReasoningConsentRepository();
    final AiCloudEmbeddingModelIdentity identity;
    try {
      identity = AiCloudEmbeddingModelIdentity.fromResolved(initialResolved);
    } on Object {
      throw const AiCloudEmbeddingAppRetrievalException(
        'AI_CLOUD_EMBEDDING_MODEL_IDENTITY_UNKNOWN',
      );
    }
    if (identity.tokenizerId != AiCl100kBaseTokenizer.tokenizerId ||
        identity.tokenizerRevision !=
            AiCl100kBaseTokenizer.tokenizerRevision) {
      throw const AiCloudEmbeddingAppRetrievalException(
        'AI_EMBEDDING_TOKENIZER_IDENTITY_UNSUPPORTED',
      );
    }

    final AiCl100kBaseTokenizer tokenizer;
    try {
      tokenizer = await AiCl100kBaseTokenizer.load();
    } on AiExactTokenizerException catch (error) {
      throw AiCloudEmbeddingAppRetrievalException(error.code);
    }
    final counter = AiCl100kEmbeddingTokenCounter(tokenizer);
    final transport = httpTransport ?? AiHttpTransport();
    try {
      final gateway = AiModelGateway(
        accessCoordinator: coordinator,
        taskModelResolver: resolver,
        credentialVault: vault,
        adapterRegistry: AiModelTaskAdapterRegistry([
          AiOpenAiEmbeddingAdapter(
            transport: transport,
            loadConsent: consentRepository.loadForProvider,
          ),
        ]),
        tokenBudgetPolicy: const AiTokenBudgetPolicy(),
      );
      final vectorIndexStore = AiVectorIndexStore();
      const chunker = AiEmbeddingChunker();
      final invocationService =
          AiCloudEmbeddingInvocationService.fromDependencies(
        taskModelResolver: resolver,
        consentRepository: consentRepository,
        gateway: gateway,
      );
      final retrieval =
          AiCloudEmbeddingVectorRetrievalService.fromDependencies(
        taskModelResolver: resolver,
        invocationService: invocationService,
        vectorIndexStore: vectorIndexStore,
        tokenCounter: counter,
        sourceCatalog: sourceReader,
        chunker: chunker,
      );
      final indexBuilder = AiEmbeddingIndexBuildService.fromCloudInvocation(
        store: vectorIndexStore,
        taskModelResolver: resolver,
        invocationService: invocationService,
        tokenCounter: counter,
        chunker: chunker,
      );

      Future<void> ensureCloudIndex() async {
        await coordinator.synchronize();
        if (!coordinator.canUseCloudAi) {
          throw const AiModelGatewayException('AI_CLOUD_ACCESS_UNAVAILABLE');
        }
        final latestResolved = await resolver.resolve(AiTaskKind.embedding);
        final latestIdentity =
            AiCloudEmbeddingModelIdentity.fromResolved(latestResolved);
        final sources = await sourceReader.load();
        if (sources.isEmpty) {
          throw StateError('AI_EMBEDDING_INDEX_SOURCE_CATALOG_EMPTY');
        }
        final sourceSnapshotHash =
            computeAiEmbeddingSourceSnapshotHash(sources);
        final active = await vectorIndexStore.loadActiveSnapshot();
        final generation = active?.generation;
        final expectedNormalization = latestIdentity.normalization == 'l2'
            ? AiEmbeddingNormalization.l2
            : AiEmbeddingNormalization.none;
        final existingMatches = generation != null &&
            generation.status == AiEmbeddingIndexGenerationStatus.active &&
            generation.modelConfigId == latestIdentity.modelConfigId &&
            generation.modelFingerprint == latestIdentity.modelFingerprint &&
            generation.dimension == latestIdentity.dimension &&
            generation.normalization == expectedNormalization &&
            generation.tokenizerId == latestIdentity.tokenizerId &&
            generation.tokenizerRevision == latestIdentity.tokenizerRevision &&
            generation.chunkingVersion == chunker.chunkingVersion &&
            generation.sourceSnapshotHash == sourceSnapshotHash;
        if (existingMatches) return;

        await indexBuilder.build(
          generationId:
              'cloud-embedding-${DateTime.now().toUtc().microsecondsSinceEpoch}',
          sources: sources,
        );
      }

      return AiCloudEmbeddingAppRetrieval._(
        resolveIfConfigured: () =>
            resolver.resolveIfConfigured(AiTaskKind.embedding),
        retrieve: retrieval.retrieve,
        ownedTransport: transport,
        ensureIndex: ensureCloudIndex,
      );
    } on Object {
      transport.close();
      rethrow;
    }
  }

  /// Returns null only when the user has since removed the task selection or
  /// explicitly restored deterministic-unconfigured mode. Other selection
  /// changes, Local selections, stale generations, missing consent and
  /// provider/tokenizer mismatches fail closed.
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

    if (resolved.modelConfig?.runtimeKind == AiRuntimeKind.local) {
      try {
        AiLocalEmbeddingIndexModelIdentity.fromResolved(resolved);
      } on Object catch (error) {
        throw AiCloudEmbeddingAppRetrievalException(_errorCode(error));
      }
    } else if (resolved.modelConfig?.runtimeKind == AiRuntimeKind.cloud) {
      if (resolved.modelConfig?.tokenizerId !=
              AiCl100kBaseTokenizer.tokenizerId ||
          resolved.modelConfig?.tokenizerRevision !=
              AiCl100kBaseTokenizer.tokenizerRevision) {
        throw const AiCloudEmbeddingAppRetrievalException(
          'AI_EMBEDDING_TOKENIZER_IDENTITY_UNSUPPORTED',
        );
      }
    } else {
      throw const AiCloudEmbeddingAppRetrievalException(
        'AI_EMBEDDING_RUNTIME_UNSUPPORTED',
      );
    }

    try {
      await _ensureIndex?.call();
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
    if (error is AiExactTokenizerException) return error.code;
    if (error is AiTaskModelResolutionException) return error.code;
    if (error is StateError) {
      final message = error.message;
      if (RegExp(r'^[A-Z][A-Z0-9_]+$').hasMatch(message)) {
        return message;
      }
    }
    return 'AI_EMBEDDING_RETRIEVAL_FAILED';
  }

  void dispose() {
    _ownedTransport?.close();
  }
}

class AiCloudEmbeddingAppRetrievalException implements Exception {
  const AiCloudEmbeddingAppRetrievalException(this.code);

  final String code;

  @override
  String toString() => 'AiCloudEmbeddingAppRetrievalException($code)';
}
