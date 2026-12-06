import '../models/ai_evidence.dart';
import '../models/ai_model_config.dart';
import '../models/ai_task_model_selection.dart';
import 'ai_tokenizer_model_binding.dart';
import '../services/ai_cloud_reranker_adapter.dart';
import '../services/ai_task_model_resolver.dart';

/// Exact tokenizer bound to the selected Reranker ModelConfig.
///
/// Production implementations must report the tokenizer identity and
/// revision they actually execute. Character-count estimates are not valid.
abstract interface class AiRerankerTokenCounter {
  AiTokenizerModelBinding get modelBinding;
  String get tokenizerId;
  String get tokenizerRevision;

  Future<int> countTokens(String text);
}

class AiCloudRerankerRequestBuildException implements Exception {
  const AiCloudRerankerRequestBuildException(this.code);

  final String code;

  @override
  String toString() => 'AiCloudRerankerRequestBuildException($code)';
}

/// A provider-safe request plus an App-local mapping back to the exact source
/// candidates. The mapping never crosses the Provider boundary.
class AiCloudRerankerPreparedRequest {
  AiCloudRerankerPreparedRequest({
    required this.request,
    required Map<String, CandidateEvidence> evidenceByCandidateId,
  }) : evidenceByCandidateId = Map.unmodifiable(evidenceByCandidateId);

  final AiCloudRerankerRequest request;
  final Map<String, CandidateEvidence> evidenceByCandidateId;

  /// Applies a complete response permutation without rebuilding or copying
  /// CandidateEvidence, so all source identity and verification metadata stays
  /// exactly as supplied by the local retrieval pipelines.
  List<CandidateEvidence> apply(AiCloudRerankerResponse response) {
    final ids = response.orderedCandidateIds;
    final inputIds = evidenceByCandidateId.keys.toSet();
    final outputIds = ids.toSet();
    if (ids.length != inputIds.length ||
        outputIds.length != ids.length ||
        outputIds.length != inputIds.length ||
        !outputIds.containsAll(inputIds) ||
        !inputIds.containsAll(outputIds)) {
      throw const AiCloudRerankerRequestBuildException(
        'AI_CLOUD_RERANKER_RESPONSE_NOT_INPUT_PERMUTATION',
      );
    }
    return List.unmodifiable([
      for (final id in ids) evidenceByCandidateId[id]!,
    ]);
  }
}

/// Builds the exact request projection for the existing Cloud Reranker
/// protocol. It performs no HTTP, consent read, credential access or fallback.
class AiCloudRerankerRequestBuilder {
  const AiCloudRerankerRequestBuilder({required this.tokenCounter});

  final AiRerankerTokenCounter tokenCounter;

  Future<AiCloudRerankerPreparedRequest> build({
    required String query,
    required AiResolvedTaskModel model,
    required List<CandidateEvidence> candidates,
  }) async {
    if (query.trim().isEmpty || candidates.isEmpty) {
      throw const AiCloudRerankerRequestBuildException(
        'AI_CLOUD_RERANKER_REQUEST_EMPTY',
      );
    }
    if (model.requestedTaskKind != AiTaskKind.reranking) {
      throw const AiCloudRerankerRequestBuildException(
        'AI_CLOUD_RERANKER_TASK_KIND_MISMATCH',
      );
    }
    if (model.selectionMode != AiTaskModelSelectionMode.explicit) {
      throw const AiCloudRerankerRequestBuildException(
        'AI_CLOUD_RERANKER_EXPLICIT_SELECTION_REQUIRED',
      );
    }

    final config = model.modelConfig;
    if (config == null || config.taskKind != AiTaskKind.reranking) {
      throw const AiCloudRerankerRequestBuildException(
        'AI_CLOUD_RERANKER_MODEL_NOT_CONFIGURED',
      );
    }
    if (!config.enabled) {
      throw const AiCloudRerankerRequestBuildException(
        'AI_CLOUD_RERANKER_MODEL_DISABLED',
      );
    }
    if (config.runtimeKind != AiRuntimeKind.cloud) {
      throw const AiCloudRerankerRequestBuildException(
        'AI_CLOUD_RERANKER_SELECTED_MODEL_NOT_CLOUD',
      );
    }

    final tokenizerId = config.tokenizerId?.trim();
    final tokenizerRevision = config.tokenizerRevision?.trim();
    if (tokenizerId == null ||
        tokenizerId.isEmpty ||
        tokenizerRevision == null ||
        tokenizerRevision.isEmpty ||
        tokenizerId.toLowerCase() == 'unknown' ||
        tokenizerRevision.toLowerCase() == 'unknown') {
      throw const AiCloudRerankerRequestBuildException(
        'AI_CLOUD_RERANKER_TOKENIZER_IDENTITY_UNKNOWN',
      );
    }
    final AiTokenizerModelBinding expectedBinding;
    try {
      expectedBinding = AiTokenizerModelBinding.fromResolved(model);
    } on Object {
      throw const AiCloudRerankerRequestBuildException(
        'AI_CLOUD_RERANKER_TOKENIZER_MODEL_BINDING_UNKNOWN',
      );
    }
    if (!tokenCounter.modelBinding.matchesBinding(expectedBinding) ||
        tokenCounter.tokenizerId != tokenizerId ||
        tokenCounter.tokenizerRevision != tokenizerRevision) {
      throw const AiCloudRerankerRequestBuildException(
        'AI_CLOUD_RERANKER_TOKENIZER_IDENTITY_MISMATCH',
      );
    }

    final maxInputTokens = config.maxInputTokens;
    final maxCandidates = config.maxCandidates;
    final maxCandidateTokens = config.maxCandidateTokens;
    if (maxInputTokens == null ||
        maxInputTokens <= 0 ||
        maxCandidates == null ||
        maxCandidates <= 0 ||
        maxCandidateTokens == null ||
        maxCandidateTokens <= 0) {
      throw const AiCloudRerankerRequestBuildException(
        'AI_CLOUD_RERANKER_MODEL_LIMITS_INVALID',
      );
    }
    if (candidates.length > maxCandidates) {
      throw const AiCloudRerankerRequestBuildException(
        'AI_CLOUD_RERANKER_CANDIDATE_COUNT_EXCEEDED',
      );
    }

    final evidenceIds = <String>{};
    for (final candidate in candidates) {
      if (candidate.evidenceId.trim().isEmpty ||
          !evidenceIds.add(candidate.evidenceId)) {
        throw const AiCloudRerankerRequestBuildException(
          'AI_CLOUD_RERANKER_EVIDENCE_ID_INVALID',
        );
      }
      if (candidate.title.trim().isEmpty ||
          candidate.excerpt.trim().isEmpty ||
          !candidate.hasLocalBacklink ||
          candidate.localBacklink.trim().isEmpty) {
        throw const AiCloudRerankerRequestBuildException(
          'AI_CLOUD_RERANKER_CANDIDATE_SOURCE_INVALID',
        );
      }
    }

    final int queryTokenCount;
    try {
      queryTokenCount = await tokenCounter.countTokens(query);
    } on Object {
      throw const AiCloudRerankerRequestBuildException(
        'AI_CLOUD_RERANKER_TOKEN_COUNT_FAILED',
      );
    }
    if (queryTokenCount <= 0) {
      throw const AiCloudRerankerRequestBuildException(
        'AI_CLOUD_RERANKER_TOKEN_COUNT_INVALID',
      );
    }
    if (queryTokenCount > maxInputTokens) {
      throw const AiCloudRerankerRequestBuildException(
        'AI_CLOUD_RERANKER_QUERY_LIMIT_EXCEEDED',
      );
    }

    var totalInputTokens = queryTokenCount;
    final projectedCandidates = <AiCloudRerankerCandidate>[];
    final evidenceByCandidateId = <String, CandidateEvidence>{};
    for (var index = 0; index < candidates.length; index++) {
      final evidence = candidates[index];
      // The tokenizer counts the exact title + newline + excerpt projection
      // that the protocol sends as separate title/text fields.
      final projectionForCount = '${evidence.title}\n${evidence.excerpt}';
      final int tokenCount;
      try {
        tokenCount = await tokenCounter.countTokens(projectionForCount);
      } on Object {
        throw const AiCloudRerankerRequestBuildException(
          'AI_CLOUD_RERANKER_TOKEN_COUNT_FAILED',
        );
      }
      if (tokenCount <= 0) {
        throw const AiCloudRerankerRequestBuildException(
          'AI_CLOUD_RERANKER_TOKEN_COUNT_INVALID',
        );
      }
      if (tokenCount > maxCandidateTokens) {
        throw const AiCloudRerankerRequestBuildException(
          'AI_CLOUD_RERANKER_CANDIDATE_LIMIT_EXCEEDED',
        );
      }
      if (tokenCount > maxInputTokens - totalInputTokens) {
        throw const AiCloudRerankerRequestBuildException(
          'AI_CLOUD_RERANKER_INPUT_BUDGET_EXCEEDED',
        );
      }
      totalInputTokens += tokenCount;

      // Temporary ordinal IDs intentionally reveal no sourceId, evidenceId,
      // path, book/chapter identity or session identifier to the Provider.
      final requestCandidateId = 'candidate-${index + 1}';
      projectedCandidates.add(
        AiCloudRerankerCandidate(
          id: requestCandidateId,
          title: evidence.title,
          text: evidence.excerpt,
          tokenCount: tokenCount,
        ),
      );
      evidenceByCandidateId[requestCandidateId] = evidence;
    }

    return AiCloudRerankerPreparedRequest(
      request: AiCloudRerankerRequest(
        query: query,
        queryTokenCount: queryTokenCount,
        modelBinding: expectedBinding,
        candidates: projectedCandidates,
      ),
      evidenceByCandidateId: evidenceByCandidateId,
    );
  }
}
