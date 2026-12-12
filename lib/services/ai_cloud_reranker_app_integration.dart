import 'package:flutter/foundation.dart' show visibleForTesting;

import '../data/ai_model_config_repository.dart';
import '../models/ai_evidence.dart';
import 'ai_credential_vault.dart';
import 'ai_http_transport.dart';
import 'ai_model_gateway.dart';
import 'ai_runtime_access_coordinator.dart';
import 'ai_task_model_resolver.dart';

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
  /// Cloud Reranker is retired from the fixed App architecture.
  ///
  /// Knowledge ranking is owned by AiHybridEvidenceRankingPolicy and
  /// SourceAwareLegacyEvidenceRanker. Historical Reranker rows remain readable
  /// for compatibility, but they can never instantiate another Cloud model or
  /// open a credential/HTTP path. This factory intentionally always returns null.
  static Future<AiCloudRerankerAppIntegration?> createIfConfigured({
    required AiRuntimeAccessCoordinator? accessCoordinator,
    AiModelConfigRepository? repository,
    AiCredentialVault? credentialVault,
    AiHttpTransport? httpTransport,
  }) async =>
      null;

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
