import '../models/ai_evidence.dart';
import '../models/evidence_ranking_decision.dart';
import 'source_aware_legacy_evidence_ranker.dart';

/// Combines the unchanged deterministic legacy source policy with already-
/// ranked vector candidates without scoring or reordering either input stream.
///
/// This is a pure ranking policy and is not registered in AssistantKnowledge-
/// ContextBuilder. Vector candidates must already be ordered by the ACTIVE-
/// generation cosine search, and their topK is bounded by that query service.
/// No score threshold, fusion weight, confidence, or source-verification
/// promotion is introduced here.
class AiHybridEvidenceRankingPolicy {
  const AiHybridEvidenceRankingPolicy();

  static const String strategyId = 'LEGACY_PLUS_EMBEDDING_ORDER_PRESERVED';
  static const String strategyVersion = '1';
  static const String _embeddingMethod = 'AI_EMBEDDING_VECTOR';
  static const String _embeddingMatchBasis = 'EMBEDDING_SIMILARITY';

  RankedEvidenceSet rank({
    required List<CandidateEvidence> candidates,
    required String requestId,
  }) {
    if (requestId.trim().isEmpty || requestId != requestId.trim()) {
      throw ArgumentError.value(
        requestId,
        'requestId',
        'Must be non-empty and trimmed',
      );
    }

    final seenEvidenceIds = <String>{};
    final legacyCandidates = <CandidateEvidence>[];
    final vectorCandidates = <CandidateEvidence>[];
    for (final candidate in candidates) {
      if (candidate.evidenceId.trim().isEmpty ||
          candidate.evidenceId != candidate.evidenceId.trim()) {
        throw StateError('AI_HYBRID_RANKER_EVIDENCE_ID_INVALID');
      }
      if (!seenEvidenceIds.add(candidate.evidenceId)) {
        throw StateError('AI_HYBRID_RANKER_DUPLICATE_EVIDENCE_ID');
      }
      if (candidate.retrievalMethod == _embeddingMethod) {
        _validateVectorCandidate(candidate);
        vectorCandidates.add(candidate);
      } else {
        legacyCandidates.add(candidate);
      }
    }

    // Preserve the exact old result, strategy ID and diagnostics when there is
    // no Embedding evidence in the request. No legacy code path is rewritten.
    if (vectorCandidates.isEmpty) {
      return SourceAwareLegacyEvidenceRanker.rank(
        candidates,
        requestId: requestId,
      );
    }

    final legacyRanked = SourceAwareLegacyEvidenceRanker.rank(
      legacyCandidates,
      requestId: requestId,
    );
    final legacyDecisionById = {
      for (final decision in legacyRanked.decisions)
        decision.evidenceId: decision,
    };
    final seenVectorChunks = <String, CandidateEvidence>{};
    final decisions = <EvidenceRankingDecision>[];
    final orderedEvidenceIds = <String>[];
    var hasDuplicateVectorChunk = false;

    for (final candidate in candidates) {
      if (candidate.retrievalMethod != _embeddingMethod) {
        final legacyDecision = legacyDecisionById[candidate.evidenceId];
        if (legacyDecision == null) {
          throw StateError('AI_HYBRID_RANKER_LEGACY_DECISION_MISSING');
        }
        final keep =
            legacyDecision.disposition == EvidenceDecisionDisposition.keep;
        if (keep) orderedEvidenceIds.add(candidate.evidenceId);
        decisions.add(
          EvidenceRankingDecision(
            evidenceId: candidate.evidenceId,
            disposition: legacyDecision.disposition,
            reasonCode: legacyDecision.reasonCode,
            reason: legacyDecision.reason,
            orderIndex: keep ? orderedEvidenceIds.length - 1 : null,
          ),
        );
        continue;
      }

      final chunkId = candidate.chunkId!;
      final previous = seenVectorChunks[chunkId];
      if (previous != null) {
        if (!_sameVectorProvenance(previous, candidate)) {
          throw StateError('AI_HYBRID_RANKER_VECTOR_CHUNK_ID_CONFLICT');
        }
        hasDuplicateVectorChunk = true;
        decisions.add(
          EvidenceRankingDecision(
            evidenceId: candidate.evidenceId,
            disposition: EvidenceDecisionDisposition.drop,
            reasonCode: 'DUPLICATE_EMBEDDING_CHUNK_ID',
            reason: 'Excluded because this exact source-version chunk already '
                'appeared earlier in the ranked vector sequence.',
          ),
        );
        continue;
      }

      seenVectorChunks[chunkId] = candidate;
      orderedEvidenceIds.add(candidate.evidenceId);
      decisions.add(
        EvidenceRankingDecision(
          evidenceId: candidate.evidenceId,
          disposition: EvidenceDecisionDisposition.keep,
          reasonCode: 'EMBEDDING_COSINE_ORDER_PRESERVED',
          reason: 'Preserved the already-ranked ACTIVE-generation Embedding '
              'candidate order; cosine similarity is not a confidence score.',
          orderIndex: orderedEvidenceIds.length - 1,
        ),
      );
    }

    return RankedEvidenceSet(
      requestId: requestId,
      strategyId: strategyId,
      strategyVersion: strategyVersion,
      decisions: decisions,
      orderedEvidenceIds: orderedEvidenceIds,
      budget: legacyRanked.budget,
      status: orderedEvidenceIds.isEmpty
          ? RankedEvidenceSetStatus.noUsableEvidence
          : RankedEvidenceSetStatus.ranked,
      diagnostics: [
        ...legacyRanked.diagnostics,
        'AI_EMBEDDING_ORDER_PRESERVED',
        'AI_EMBEDDING_NO_SCORE_FUSION',
        if (hasDuplicateVectorChunk) 'DUPLICATE_EMBEDDING_CHUNK_DROPPED',
      ],
    );
  }

  static bool _sameVectorProvenance(
    CandidateEvidence left,
    CandidateEvidence right,
  ) =>
      left.sourceId == right.sourceId &&
      left.sourceVersion == right.sourceVersion &&
      left.chunkId == right.chunkId &&
      left.sourceKey == right.sourceKey &&
      left.sourceLabel == right.sourceLabel &&
      left.materialKind == right.materialKind &&
      left.title == right.title &&
      left.excerpt == right.excerpt &&
      left.assetId == right.assetId &&
      left.chapterPath == right.chapterPath &&
      left.localBacklink == right.localBacklink &&
      left.hasLocalBacklink == right.hasLocalBacklink &&
      left.completeness == right.completeness &&
      left.verificationStatus == right.verificationStatus;

  static void _validateVectorCandidate(CandidateEvidence candidate) {
    final sourceVersion = candidate.sourceVersion;
    final chunkId = candidate.chunkId;
    if (candidate.matchBasis != _embeddingMatchBasis) {
      throw StateError('AI_HYBRID_RANKER_VECTOR_MATCH_BASIS_INVALID');
    }
    if (candidate.origin != CandidateEvidenceOrigin.appData ||
        candidate.sourceId.trim().isEmpty ||
        candidate.sourceKey.trim().isEmpty ||
        candidate.sourceLabel.trim().isEmpty) {
      throw StateError('AI_HYBRID_RANKER_VECTOR_SOURCE_IDENTITY_INVALID');
    }
    if (sourceVersion == null ||
        sourceVersion.trim().isEmpty ||
        sourceVersion != sourceVersion.trim() ||
        chunkId == null ||
        chunkId.trim().isEmpty ||
        chunkId != chunkId.trim()) {
      throw StateError('AI_HYBRID_RANKER_VECTOR_VERSION_OR_CHUNK_ID_MISSING');
    }
    if (!candidate.hasLocalBacklink ||
        candidate.localBacklink.trim().isEmpty ||
        candidate.localBacklink == 'MISSING') {
      throw StateError('AI_HYBRID_RANKER_VECTOR_BACKLINK_MISSING');
    }
    // verificationStatus is deliberately preserved as supplied. It is not
    // required to be VERIFIED and is never promoted by ranking.
    if (candidate.verificationStatus.trim().isEmpty) {
      throw StateError('AI_HYBRID_RANKER_VECTOR_VERIFICATION_STATE_INVALID');
    }
  }
}
