import 'package:flutter/foundation.dart' show visibleForTesting;

import '../data/ai_cloud_reasoning_consent_repository.dart';
import '../data/ai_model_config_repository.dart';
import '../models/ai_evidence.dart';
import '../models/ai_model_config.dart';
import '../models/ai_task_model_selection.dart';
import 'ai_cl100k_base_tokenizer.dart';
import 'ai_cl100k_embedding_token_counter.dart';
import 'ai_cloud_embedding_adapter.dart';
import 'ai_cloud_embedding_vector_retrieval_service.dart';
import 'ai_credential_vault.dart';
import 'ai_http_transport.dart';
import 'ai_model_gateway.dart';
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
  });

  /// A narrow fake seam for App and Widget regression tests. Production must
  /// use [createIfConfigured], which composes the existing Gateway and Vault.
  @visibleForTesting
  AiCloudEmbeddingAppRetrieval.forTesting({
    required AiCloudEmbeddingSelectionResolver resolveIfConfigured,
    required AiCloudEmbeddingBatchRetriever retrieve,
  }) : this._(
          resolveIfConfigured: resolveIfConfigured,
          retrieve: retrieve,
        );

  final AiCloudEmbeddingSelectionResolver _resolveIfConfigured;
  final AiCloudEmbeddingBatchRetriever _retrieve;
  final AiHttpTransport? _ownedTransport;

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
  }) async {
    final coordinator = accessCoordinator;
    // Without the existing app-level authorization coordinator there is no
    // permitted Cloud runtime scope. Keep legacy deterministic retrieval
    // untouched and do not open the model-config database or platform Vault.
    if (coordinator == null) return null;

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
    if (selectedConfig.runtimeKind != AiRuntimeKind.cloud) {
      throw const AiCloudEmbeddingAppRetrievalException(
        'AI_EMBEDDING_LOCAL_RUNTIME_NOT_REGISTERED',
      );
    }
    if (selectedConfig.tokenizerId != AiCl100kBaseTokenizer.tokenizerId ||
        selectedConfig.tokenizerRevision !=
            AiCl100kBaseTokenizer.tokenizerRevision) {
      throw const AiCloudEmbeddingAppRetrievalException(
        'AI_EMBEDDING_TOKENIZER_IDENTITY_UNSUPPORTED',
      );
    }
    await coordinator.synchronize();
    if (!coordinator.canUseCloudAi) {
      throw const AiCloudEmbeddingAppRetrievalException(
        'AI_CLOUD_ACCESS_UNAVAILABLE',
      );
    }

    // No Vault, HTTP client or tokenizer is created before the explicit
    // Cloud selection and current ai_access/AI-switch gate have been checked.
    final consentRepository = AiCloudReasoningConsentRepository();
    final AiCredentialVault vault;
    try {
      vault = AiCredentialVault();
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
    if (initialResolved.modelConfig?.runtimeKind != AiRuntimeKind.cloud) {
      throw const AiCloudEmbeddingAppRetrievalException(
        'AI_EMBEDDING_LOCAL_RUNTIME_NOT_REGISTERED',
      );
    }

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
    final transport = AiHttpTransport();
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
      final retrieval =
          AiCloudEmbeddingVectorRetrievalService.fromGateway(
        taskModelResolver: resolver,
        consentRepository: consentRepository,
        gateway: gateway,
        vectorIndexStore: AiVectorIndexStore(),
        tokenCounter: counter,
      );
      return AiCloudEmbeddingAppRetrieval._(
        resolveIfConfigured: () =>
            resolver.resolveIfConfigured(AiTaskKind.embedding),
        retrieve: retrieval.retrieve,
        ownedTransport: transport,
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
    if (resolved.modelConfig?.runtimeKind != AiRuntimeKind.cloud) {
      throw const AiCloudEmbeddingAppRetrievalException(
        'AI_EMBEDDING_LOCAL_RUNTIME_NOT_REGISTERED',
      );
    }
    if (resolved.modelConfig?.tokenizerId !=
            AiCl100kBaseTokenizer.tokenizerId ||
        resolved.modelConfig?.tokenizerRevision !=
            AiCl100kBaseTokenizer.tokenizerRevision) {
      throw const AiCloudEmbeddingAppRetrievalException(
        'AI_EMBEDDING_TOKENIZER_IDENTITY_UNSUPPORTED',
      );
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
    return 'AI_CLOUD_EMBEDDING_RETRIEVAL_FAILED';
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
