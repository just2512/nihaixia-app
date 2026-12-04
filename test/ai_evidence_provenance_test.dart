import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/ai_evidence.dart';
import 'package:nihaisha_app/services/multi_source_evidence_pipeline.dart';

CandidateEvidence _candidate({
  String? sourceVersion,
  String verificationStatus = 'UNKNOWN',
}) => CandidateEvidence(
  evidenceId: 'candidate-1',
  sourceId: 'classic:source-1',
  origin: CandidateEvidenceOrigin.appData,
  materialKind: 'classic_text',
  title: 'Classic source title',
  excerpt: 'Exact retrieved excerpt.',
  queryId: 'query-1',
  retrievalMethod: 'AI_EMBEDDING_VECTOR',
  matchBasis: 'EMBEDDING_SIMILARITY',
  completeness: CandidateEvidenceCompleteness.complete,
  sourceKey: 'classic',
  sourceLabel: 'Classic index',
  localBacklink: 'assets/classic/source-1.md',
  hasLocalBacklink: true,
  sourceVersion: sourceVersion,
  verificationStatus: verificationStatus,
);

void main() {
  test(
    'legacy candidates default to unknown version and verification state',
    () {
      final candidate = _candidate();

      expect(candidate.sourceVersion, isNull);
      expect(candidate.verificationStatus, 'UNKNOWN');
    },
  );

  test('copyWith preserves source version and verification status', () {
    final candidate = _candidate(
      sourceVersion: 'snapshot-v3',
      verificationStatus: 'UNVERIFIED',
    );

    final copied = candidate.copyWith(
      evidenceId: 'request-2:candidate-1',
      queryId: 'request-2:query-1',
    );

    expect(copied.evidenceId, 'request-2:candidate-1');
    expect(copied.queryId, 'request-2:query-1');
    expect(copied.sourceVersion, 'snapshot-v3');
    expect(copied.verificationStatus, 'UNVERIFIED');
    expect(copied.sourceId, candidate.sourceId);
    expect(copied.localBacklink, candidate.localBacklink);
  });

  test(
    'multi-source combine preserves unverified source state and namespaces IDs',
    () {
      final batch = CandidateEvidenceBatch(
        requestId: 'classic-batch',
        originalQuery: 'test query',
        derivedQueries: [
          DerivedEvidenceQuery(
            queryId: 'query-1',
            query: 'test query',
            reasons: const [],
          ),
        ],
        status: CandidateEvidenceBatchStatus.retrieved,
        candidates: [
          _candidate(
            sourceVersion: 'snapshot-v7',
            verificationStatus: 'UNVERIFIED',
          ),
        ],
        diagnostics: const [],
      );

      final combined = MultiSourceEvidencePipeline.combine(
        requestId: 'combined-request',
        originalQuery: 'test query',
        sourceBatches: [batch],
      );

      final result = combined.candidates.single;
      expect(result.evidenceId, 'combined-request:classic-batch:candidate-1');
      expect(result.queryId, 'classic-batch:query-1');
      expect(result.sourceId, 'classic:source-1');
      expect(result.sourceVersion, 'snapshot-v7');
      expect(result.verificationStatus, 'UNVERIFIED');
      expect(result.localBacklink, 'assets/classic/source-1.md');
    },
  );
}
