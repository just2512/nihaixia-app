import 'package:flutter/foundation.dart' show visibleForTesting;

import '../data/ai_cloud_reasoning_consent_repository.dart';
import '../data/ai_model_config_repository.dart';
import '../models/ai_evidence.dart';
import '../models/ai_model_config.dart';
import '../models/ai_task_model_selection.dart';
import 'ai_cl100k_base_tokenizer.dart';
import 'ai_cl100k_reranker_token_counter.dart';
import 'ai_cloud_reranker_adapter.dart';
import 'ai_cloud_reranker_request_builder.dart';
import 'ai_credential_vault.dart';
import 'ai_http_transport.dart';
import 'ai_model_gateway.dart';
import 'ai_runtime_access_coordinator.dart';
import 'ai_task_model_resolver.dart';
import 'ai_token_budget_policy.dart';

typedef AiCloudRerankerAppCall = Future<List<CandidateEvidence>?> Function({
  required String query,
  required List<CandidateEvidence> candidates,
});

/// App composition for the existing Cloud Reranker request builder, consent
/// check, adapter and single Model Gateway boundary.
///
/// The instance is created only for an explicit Cloud Reranker selection.
/// Missing selection or deterministic_unconfigured leaves the existing
/// deterministic ranking path unchanged. Local selection is never routed to
/// Cloud. The returned candidates are the original App objects in a validated
/// order; no Provider response can replace their source or verification fields.
class AiCloudRerankerAppIntegration {
  AiCloudRerankerAppIntegration._({
    required AiCloudRerankerAppCall rerank,
    AiHttpTransport? ownedTransport,
  })  : _rerank = rerank,
        _ownedTransport = ownedTransport;

  /// Narrow test seam. Production callers must use [createIfConfigured].
  @visibleForTesting
  AiCloudRerankerAppIntegration.forTesting({
    required AiCloudRerankerAppCall rerank,
  }) : this._(rerank: rerank);

  final AiCloudRerankerAppCall _rerank;
  final AiHttpTransport? _ownedTransport;

  /// Returns null only for an absent or explicitly deterministic Reranker
  /// selection. A malformed, disabled, Local, unlicensed or unavailable
  /// configured selection fails closed instead of reverting to legacy order.
  static Future<AiCloudRerankerAppIntegration?> createIfConfigured({
    required AiRuntimeAccessCoordinator? accessCoordinator,
    AiModelConfigRepository? repository,
    AiCredentialVault? credentialVault,
    AiHttpTransport? httpTransport,
  }) async {
    AiHttpTransport? transport;
    try {
      final configRepository = repository ?? AiModelConfigRepository();
      final AiTaskModelSelection? selection;
      try {
        selection =
            await configRepository.getTaskSelection(AiTaskKind.reranking);
      } on Object {
        throw const AiCloudRerankerAppIntegrationException(
          'AI_CLOUD_RERANKER_TASK_SELECTION_UNAVAILABLE',
        );
      }

      if (selection == null ||
          selection.selectionMode ==
              AiTaskModelSelectionMode.deterministicUnconfigured) {
        return null;
      }
      if (selection.taskKind != AiTaskKind.reranking ||
          selection.selectionMode != AiTaskModelSelectionMode.explicit ||
          selection.modelConfigId == null ||
          selection.modelConfigId!.trim().isEmpty) {
        throw const AiCloudRerankerAppIntegrationException(
          'AI_CLOUD_RERANKER_TASK_SELECTION_INVALID',
        );
      }

      final AiModelConfig? selectedConfig;
      try {
        selectedConfig =
            await configRepository.getModelConfig(selection.modelConfigId!);
      } on Object {
        throw const AiCloudRerankerAppIntegrationException(
          'AI_CLOUD_RERANKER_MODEL_CONFIG_UNAVAILABLE',
        );
      }
      if (selectedConfig == null ||
          selectedConfig.taskKind != AiTaskKind.reranking ||
          !selectedConfig.enabled) {
        throw const AiCloudRerankerAppIntegrationException(
          'AI_CLOUD_RERANKER_MODEL_CONFIG_INVALID',
        );
      }
      if (selectedConfig.runtimeKind != AiRuntimeKind.cloud) {
        throw const AiCloudRerankerAppIntegrationException(
          'AI_CLOUD_RERANKER_SELECTED_MODEL_NOT_CLOUD',
        );
      }
      if (selectedConfig.tokenizerId != AiCl100kBaseTokenizer.tokenizerId ||
          selectedConfig.tokenizerRevision !=
              AiCl100kBaseTokenizer.tokenizerRevision) {
        throw const AiCloudRerankerAppIntegrationException(
          'AI_CLOUD_RERANKER_TOKENIZER_IDENTITY_UNSUPPORTED',
        );
      }

      final coordinator = accessCoordinator;
      if (coordinator == null) {
        throw const AiCloudRerankerAppIntegrationException(
          'AI_RUNTIME_ACCESS_COORDINATOR_UNAVAILABLE',
        );
      }
      await coordinator.synchronize();
      if (!coordinator.canUseCloudAi) {
        throw const AiCloudRerankerAppIntegrationException(
          'AI_CLOUD_ACCESS_UNAVAILABLE',
        );
      }

      // The existing coordinator verifies the one ai_access entitlement and
      // user AI switch before any Vault, tokenizer or HTTP resource is opened.
      final AiCredentialVault vault;
      try {
        vault = credentialVault ?? AiCredentialVault();
      } on AiCredentialVaultException catch (error) {
        throw AiCloudRerankerAppIntegrationException(error.code);
      }
      final resolver = AiTaskModelResolver(
        repository: configRepository,
        credentialVault: vault,
      );

      final AiResolvedTaskModel? initialResolved;
      try {
        initialResolved =
            await resolver.resolveIfConfigured(AiTaskKind.reranking);
      } on AiTaskModelResolutionException catch (error) {
        throw AiCloudRerankerAppIntegrationException(error.code);
      }
      if (initialResolved == null ||
          initialResolved.selectionMode ==
              AiTaskModelSelectionMode.deterministicUnconfigured) {
        return null;
      }
      if (initialResolved.requestedTaskKind != AiTaskKind.reranking ||
          initialResolved.modelConfig?.taskKind != AiTaskKind.reranking) {
        throw const AiCloudRerankerAppIntegrationException(
          'AI_CLOUD_RERANKER_TASK_KIND_MISMATCH',
        );
      }
      if (initialResolved.modelConfig?.runtimeKind != AiRuntimeKind.cloud) {
        throw const AiCloudRerankerAppIntegrationException(
          'AI_CLOUD_RERANKER_SELECTED_MODEL_NOT_CLOUD',
        );
      }

      final AiCl100kBaseTokenizer tokenizer;
      try {
        tokenizer = await AiCl100kBaseTokenizer.load();
      } on AiExactTokenizerException catch (error) {
        throw AiCloudRerankerAppIntegrationException(error.code);
      }
      final AiCl100kRerankerTokenCounter counter;
      try {
        counter = AiCl100kRerankerTokenCounter.bind(
          resolvedModel: initialResolved,
          tokenizer: tokenizer,
        );
      } on AiCl100kRerankerTokenCounterException catch (error) {
        throw AiCloudRerankerAppIntegrationException(error.code);
      }

      // Tests and the opt-in live App E2E can inject the existing
      // bounded transport while exercising this exact production composition.
      transport = httpTransport ?? AiHttpTransport();
      final consentRepository = AiCloudReasoningConsentRepository();
      final gateway = AiModelGateway(
        accessCoordinator: coordinator,
        taskModelResolver: resolver,
        credentialVault: vault,
        adapterRegistry: AiModelTaskAdapterRegistry([
          AiOrderedCandidateIdsRerankerAdapter(
            transport: transport,
            loadConsent: consentRepository.loadForProvider,
          ),
        ]),
        tokenBudgetPolicy: const AiTokenBudgetPolicy(),
      );
      final invocation = AiCloudRerankerInvocationService.fromDependencies(
        taskModelResolver: resolver,
        consentRepository: consentRepository,
        gateway: gateway,
      );
      final requestBuilder =
          AiCloudRerankerRequestBuilder(tokenCounter: counter);

      return AiCloudRerankerAppIntegration._(
        ownedTransport: transport,
        rerank: ({
          required String query,
          required List<CandidateEvidence> candidates,
        }) async {
          final AiResolvedTaskModel? current;
          try {
            current =
                await resolver.resolveIfConfigured(AiTaskKind.reranking);
          } on AiTaskModelResolutionException catch (error) {
            throw AiCloudRerankerAppIntegrationException(error.code);
          }
          if (current == null ||
              current.selectionMode ==
                  AiTaskModelSelectionMode.deterministicUnconfigured) {
            // The user explicitly cancelled this task selection while the
            // cached App integration was alive. The existing Builder keeps
            // its deterministic ranking for this turn; request failures
            // after an explicit Cloud selection still fail closed.
            return null;
          }

          final prepared = await requestBuilder.build(
            query: query,
            model: current,
            candidates: candidates,
          );
          final response = await invocation.rerank(request: prepared.request);
          return prepared.apply(response);
        },
      );
    } on AiCloudRerankerAppIntegrationException {
      transport?.close();
      rethrow;
    } on AiModelGatewayException catch (error) {
      transport?.close();
      throw AiCloudRerankerAppIntegrationException(error.code);
    } on AiCloudRerankerRequestBuildException catch (error) {
      transport?.close();
      throw AiCloudRerankerAppIntegrationException(error.code);
    } on AiCloudRerankerInvocationException catch (error) {
      transport?.close();
      throw AiCloudRerankerAppIntegrationException(error.code);
    } on AiCloudRerankerException catch (error) {
      transport?.close();
      throw AiCloudRerankerAppIntegrationException(error.code);
    } on Object {
      transport?.close();
      throw const AiCloudRerankerAppIntegrationException(
        'AI_CLOUD_RERANKER_APP_SETUP_FAILED',
      );
    }
  }

  /// Applies only a current-turn query and the already-bounded App candidates.
  /// Null means the user explicitly removed/disabled the selection while the
  /// request was being prepared; a changed Local selection is an error.
  Future<List<CandidateEvidence>?> rerankIfConfigured({
    required String query,
    required List<CandidateEvidence> candidates,
  }) async {
    if (query.trim().isEmpty || candidates.isEmpty) {
      return List<CandidateEvidence>.unmodifiable(candidates);
    }
    try {
      final result = await _rerank(
        query: query.trim(),
        candidates: List<CandidateEvidence>.unmodifiable(candidates),
      );
      return result == null
          ? null
          : List<CandidateEvidence>.unmodifiable(result);
    } on AiCloudRerankerAppIntegrationException {
      rethrow;
    } on AiCloudRerankerRequestBuildException catch (error) {
      throw AiCloudRerankerAppIntegrationException(error.code);
    } on AiCloudRerankerInvocationException catch (error) {
      throw AiCloudRerankerAppIntegrationException(error.code);
    } on AiModelGatewayException catch (error) {
      throw AiCloudRerankerAppIntegrationException(error.code);
    } on AiCloudRerankerException catch (error) {
      throw AiCloudRerankerAppIntegrationException(error.code);
    } on Object {
      throw const AiCloudRerankerAppIntegrationException(
        'AI_CLOUD_RERANKER_INVOCATION_FAILED',
      );
    }
  }

  void dispose() {
    _ownedTransport?.close();
  }
}

class AiCloudRerankerAppIntegrationException implements Exception {
  const AiCloudRerankerAppIntegrationException(this.code);

  final String code;

  @override
  String toString() => 'AiCloudRerankerAppIntegrationException($code)';
}
