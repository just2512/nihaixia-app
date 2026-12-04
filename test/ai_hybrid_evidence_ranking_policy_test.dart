import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/ai_evidence.dart';
import 'package:nihaisha_app/models/evidence_ranking_decision.dart';
import 'package:nihaisha_app/services/ai_hybrid_evidence_ranking_policy.dart';
import 'package:nihaisha_app/services/source_aware_legacy_evidence_ranker.dart';

const _policy = AiHybridEvidenceRankingPolicy();

CandidateEvidence _legacy({
  required String id,
  String method = 'LOCAL_FORMULA_LEGACY_MATCH',
}) =>
    CandidateEvidence(
      evidenceId: id,
      sourceId: 'formula:$id',
      origin: CandidateEvidenceOrigin.appData,
      materialKind: 'formula',
      title: id,
      excerpt: 'Legacy excerpt $id',
      queryId: 'legacy-query',
      retrievalMethod: method,
      matchBasis: 'EXACT_NAME',
      completeness: CandidateEvidenceCompleteness.complete,
      sourceKey: 'formula',
      sourceLabel: 'Formula repository',
      localBacklink: 'MISSING',
      hasLocalBacklink: false,
    );

CandidateEvidence _vector({
  required String id,
  String sourceId = 'shanghan:assets/shanghan/clause_001.md',
  String sourceVersion = 'source-version-1',
  String chunkId = 'chunk-id-1',
  String sourceKey = 'shanghan',
  String localBacklink = 'assets/shanghan/clause_001.md',
  bool hasLocalBacklink = true,
  String matchBasis = 'EMBEDDING_SIMILARITY',
  String verificationStatus = 'UNKNOWN',
  CandidateEvidenceOrigin origin = CandidateEvidenceOrigin.appData,
}) =>
    CandidateEvidence(
      evidenceId: id,
      sourceId: sourceId,
      origin: origin,
      materialKind: sourceKey == 'guji' ? 'classic_text' : 'lecture',
      title: 'Source $sourceId',
      excerpt: 'Vector chunk $chunkId',
      queryId: 'embedding-query',
      retrievalMethod: 'AI_EMBEDDING_VECTOR',
      matchBasis: matchBasis,
      completeness: CandidateEvidenceCompleteness.complete,
      sourceKey: sourceKey,
      sourceLabel: 'Source $sourceKey',
      localBacklink: localBacklink,
      hasLocalBacklink: hasLocalBacklink,
      bookId: sourceKey == 'guji' ? 'lingshu' : null,
      chapterIndex: sourceKey == 'guji' ? 0 : null,
      chunkId: chunkId,
      chapterPath: sourceKey == 'guji' ? 'lingshu#chapter=0' : null,
      sourceVersion: sourceVersion,
      verificationStatus: verificationStatus,
    );

void main() {
  group('AiHybridEvidenceRankingPolicy', () {
    test('legacy-only result is byte-for-byte equivalent in strategy and decisions', () {
      final candidates = [
        _legacy(id: 'formula-1'),
        _legacy(id: 'unsupported', method: 'UNKNOWN_METHOD'),
        _legacy(id: 'formula-2'),
      ];
      final legacy = SourceAwareLegacyEvidenceRanker.rank(
        candidates,
        requestId: 'request-1',
      );
      final combined = _policy.rank(
        candidates: candidates,
        requestId: 'request-1',
      );

      expect(combined.strategyId, legacy.strategyId);
      expect(combined.strategyVersion, legacy.strategyVersion);
      expect(combined.orderedEvidenceIds, legacy.orderedEvidenceIds);
      expect(combined.decisions.length, legacy.decisions.length);
      for (var index = 0; index < legacy.decisions.length; index++) {
        final expected = legacy.decisions[index];
        final actual = combined.decisions[index];
        expect(actual.evidenceId, expected.evidenceId);
        expect(actual.disposition, expected.disposition);
        expect(actual.reasonCode, expected.reasonCode);
        expect(actual.reason, expected.reason);
        expect(actual.orderIndex, expected.orderIndex);
      }
      expect(combined.diagnostics, legacy.diagnostics);
    });

    test('mixed stream preserves legacy decisions and pre-ranked vector order', () {
      final candidates = [
        _legacy(id: 'formula-1'),
        _vector(id: 'vector-1', chunkId: 'chunk-1'),
        _legacy(id: 'unknown', method: 'UNREGISTERED_METHOD'),
        _vector(
          id: 'vector-2',
          chunkId: 'chunk-2',
          sourceId: 'guji:lingshu:0',
          sourceKey: 'guji',
          localBacklink: 'guji:lingshu#chapter:0',
        ),
        _legacy(id: 'formula-2'),
      ];

      final ranked = _policy.rank(candidates: candidates, requestId: 'request-1');

      expect(
        ranked.strategyId,
        AiHybridEvidenceRankingPolicy.strategyId,
      );
      expect(ranked.orderedEvidenceIds, [
        'formula-1',
        'vector-1',
        'vector-2',
        'formula-2',
      ]);
      expect(
        ranked.decisions.map((decision) => decision.disposition).toList(),
        [
          EvidenceDecisionDisposition.keep,
          EvidenceDecisionDisposition.keep,
          EvidenceDecisionDisposition.drop,
          EvidenceDecisionDisposition.keep,
          EvidenceDecisionDisposition.keep,
        ],
      );
      expect(ranked.decisions[0].reasonCode, 'LEGACY_FORMULA_ORDER_WITHIN_LIMIT');
      expect(ranked.decisions[1].reasonCode, 'EMBEDDING_COSINE_ORDER_PRESERVED');
      expect(ranked.decisions[2].reasonCode, 'UNSUPPORTED_RETRIEVAL_METHOD');
      expect(ranked.decisions[3].reasonCode, 'EMBEDDING_COSINE_ORDER_PRESERVED');
      expect(ranked.decisions[4].reasonCode, 'LEGACY_FORMULA_ORDER_WITHIN_LIMIT');
      expect(ranked.budget.unit, EvidenceBudgetUnit.unknown);
      expect(ranked.budget.applied, isFalse);
      expect(ranked.budget.limit, isNull);
      expect(ranked.diagnostics, contains('AI_EMBEDDING_NO_SCORE_FUSION'));
    });

    test('preserves supplied verification status without promoting it', () {
      final ranked = _policy.rank(
        candidates: [
          _vector(
            id: 'vector-unverified',
            chunkId: 'chunk-unverified',
            verificationStatus: 'UNVERIFIED',
          ),
          _vector(
            id: 'vector-unknown',
            chunkId: 'chunk-unknown',
            sourceVersion: 'source-version-2',
            verificationStatus: 'UNKNOWN',
          ),
        ],
        requestId: 'request-1',
      );

      expect(ranked.orderedEvidenceIds, ['vector-unverified', 'vector-unknown']);
      expect(ranked.decisions.every(
        (decision) => decision.disposition == EvidenceDecisionDisposition.keep,
      ), isTrue);
    });

    test('deduplicates only an exact source-version chunk identity', () {
      final ranked = _policy.rank(
        candidates: [
          _vector(id: 'first', chunkId: 'same-chunk'),
          _vector(id: 'duplicate', chunkId: 'same-chunk'),
          _vector(
            id: 'new-version',
            chunkId: 'same-chunk-new-version',
            sourceVersion: 'source-version-2',
          ),
        ],
        requestId: 'request-1',
      );

      expect(ranked.orderedEvidenceIds, ['first', 'new-version']);
      expect(ranked.decisions[1].disposition, EvidenceDecisionDisposition.drop);
      expect(ranked.decisions[1].reasonCode, 'DUPLICATE_EMBEDDING_CHUNK_ID');
      expect(ranked.diagnostics, contains('DUPLICATE_EMBEDDING_CHUNK_DROPPED'));
    });

    test('rejects duplicate chunk IDs when the local backlink or verification state conflicts', () {
      expect(
        () => _policy.rank(
          candidates: [
            _vector(id: 'first', chunkId: 'same-chunk'),
            _vector(
              id: 'different-backlink',
              chunkId: 'same-chunk',
              localBacklink: 'assets/shanghan/other.md',
            ),
          ],
          requestId: 'request-1',
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_HYBRID_RANKER_VECTOR_CHUNK_ID_CONFLICT',
        )),
      );
      expect(
        () => _policy.rank(
          candidates: [
            _vector(id: 'first', chunkId: 'same-chunk'),
            _vector(
              id: 'different-verification',
              chunkId: 'same-chunk',
              verificationStatus: 'UNVERIFIED',
            ),
          ],
          requestId: 'request-1',
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_HYBRID_RANKER_VECTOR_CHUNK_ID_CONFLICT',
        )),
      );
    });

    test('rejects conflicting provenance for the same chunkId', () {
      expect(
        () => _policy.rank(
          candidates: [
            _vector(id: 'first', chunkId: 'same-chunk'),
            _vector(
              id: 'conflict',
              chunkId: 'same-chunk',
              sourceId: 'shanghan:assets/shanghan/other.md',
              sourceVersion: 'other-version',
              localBacklink: 'assets/shanghan/other.md',
            ),
          ],
          requestId: 'request-1',
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_HYBRID_RANKER_VECTOR_CHUNK_ID_CONFLICT',
        )),
      );
    });

    test('rejects vector evidence without exact sourceVersion or chunkId', () {
      expect(
        () => _policy.rank(
          candidates: [
            _vector(id: 'missing-version', sourceVersion: ' '),
          ],
          requestId: 'request-1',
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_HYBRID_RANKER_VECTOR_VERSION_OR_CHUNK_ID_MISSING',
        )),
      );
      expect(
        () => _policy.rank(
          candidates: [
            _vector(id: 'missing-chunk', chunkId: ' '),
          ],
          requestId: 'request-1',
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_HYBRID_RANKER_VECTOR_VERSION_OR_CHUNK_ID_MISSING',
        )),
      );
    });

    test('rejects vector candidate with unsupported matching or missing backlink', () {
      expect(
        () => _policy.rank(
          candidates: [
            _vector(id: 'wrong-basis', matchBasis: 'EXACT_NAME'),
          ],
          requestId: 'request-1',
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_HYBRID_RANKER_VECTOR_MATCH_BASIS_INVALID',
        )),
      );
      expect(
        () => _policy.rank(
          candidates: [
            _vector(
              id: 'missing-backlink',
              localBacklink: 'MISSING',
              hasLocalBacklink: false,
            ),
          ],
          requestId: 'request-1',
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_HYBRID_RANKER_VECTOR_BACKLINK_MISSING',
        )),
      );
    });

    test('rejects duplicate evidence IDs across legacy and vector candidates', () {
      expect(
        () => _policy.rank(
          candidates: [
            _legacy(id: 'same-id'),
            _vector(id: 'same-id'),
          ],
          requestId: 'request-1',
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_HYBRID_RANKER_DUPLICATE_EVIDENCE_ID',
        )),
      );
    });
  });
}
