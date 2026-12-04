import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/ai_embedding_index_generation.dart';
import 'package:nihaisha_app/models/ai_evidence.dart';
import 'package:nihaisha_app/services/ai_embedding_candidate_evidence_mapper.dart';
import 'package:nihaisha_app/services/ai_embedding_chunker.dart';
import 'package:nihaisha_app/services/ai_embedding_index_build_service.dart';
import 'package:nihaisha_app/services/ai_vector_index_store.dart';
import 'package:nihaisha_app/services/ai_vector_similarity_search.dart';

const _mapper = AiEmbeddingCandidateEvidenceMapper();

AiEmbeddingSourceDocument _lecture({
  String sourceVersion = 'lecture-version-1',
  String content = 'Solar disease clause.\nFever and chills.',
  String localBacklink = 'assets/shanghan/clause_001.md',
  bool hasLocalBacklink = true,
}) =>
    AiEmbeddingSourceDocument.create(
      sourceId: 'shanghan:assets/shanghan/clause_001.md',
      sourceVersion: sourceVersion,
      materialKind: 'lecture',
      title: 'Solar disease clause 1',
      sourceKey: 'shanghan',
      sourceLabel: 'Shanghan lecture',
      assetId: 'assets/shanghan/clause_001.md',
      localBacklink: localBacklink,
      hasLocalBacklink: hasLocalBacklink,
      contentCompleteness: 'complete',
      content: content,
    );

AiEmbeddingSourceDocument _guji() =>
    AiEmbeddingSourceDocument.create(
      sourceId: 'guji:lingshu:0',
      sourceVersion: 'lingshu-version-1',
      materialKind: 'classic_text',
      title: 'Nine needles and twelve origins',
      sourceKey: 'guji',
      sourceLabel: 'Huangdi Neijing Lingshu',
      chapterPath: 'lingshu#chapter=0',
      localBacklink: 'guji:lingshu#chapter:0',
      hasLocalBacklink: true,
      contentCompleteness: 'complete',
      content: 'Meridian source text.',
    );

AiEmbeddingTextChunk _chunk(
  AiEmbeddingSourceDocument source, {
  AiEmbeddingChunker chunker = const AiEmbeddingChunker(),
}) =>
    chunker.chunk(source).first;

AiEmbeddingIndexGeneration _generation(
  List<AiEmbeddingSourceDocument> sources, {
  AiEmbeddingIndexGenerationStatus status =
      AiEmbeddingIndexGenerationStatus.active,
  String chunkingVersion = AiEmbeddingChunker.defaultChunkingVersion,
}) =>
    AiEmbeddingIndexGeneration(
      generationId: 'generation-1',
      modelConfigId: 'embedding-config-1',
      modelFingerprint: 'model-fingerprint-v1',
      dimension: 2,
      normalization: AiEmbeddingNormalization.none,
      tokenizerId: 'tokenizer-v1',
      tokenizerRevision: 'revision-1',
      chunkingVersion: chunkingVersion,
      sourceSnapshotHash:
          computeAiEmbeddingSourceSnapshotHash(sources),
      indexSchemaVersion: 1,
      status: status,
      createdAt: DateTime.utc(2026, 12, 4),
    );

AiEmbeddingVectorRecord _record(
  AiEmbeddingTextChunk chunk, {
  List<double> values = const [1, 0],
  String? contentHash,
  String? sourceVersion,
  String? localBacklink,
  bool? hasLocalBacklink,
}) =>
    AiEmbeddingVectorRecord(
      sourceId: chunk.source.sourceId,
      sourceVersion: sourceVersion ?? chunk.source.sourceVersion,
      materialKind: chunk.source.materialKind,
      title: chunk.source.title,
      sourceKey: chunk.source.sourceKey,
      sourceLabel: chunk.source.sourceLabel,
      assetId: chunk.source.assetId,
      chapterPath: chunk.source.chapterPath,
      localBacklink: localBacklink ?? chunk.source.localBacklink,
      hasLocalBacklink: hasLocalBacklink ?? chunk.source.hasLocalBacklink,
      contentCompleteness: chunk.source.contentCompleteness,
      chunkId: chunk.chunkId,
      contentHash: contentHash ?? chunk.contentHash,
      values: values,
    );

AiActiveEmbeddingIndexSnapshot _snapshot(
  List<AiEmbeddingVectorRecord> records,
  List<AiEmbeddingSourceDocument> sources, {
  AiEmbeddingIndexGenerationStatus status =
      AiEmbeddingIndexGenerationStatus.active,
  String chunkingVersion = AiEmbeddingChunker.defaultChunkingVersion,
}) =>
    AiActiveEmbeddingIndexSnapshot(
      generation: _generation(
        sources,
        status: status,
        chunkingVersion: chunkingVersion,
      ),
      vectors: records,
    );

AiRankedEmbeddingMatch _match(
  AiEmbeddingVectorRecord record, {
  double similarity = 0.8,
}) =>
    AiRankedEmbeddingMatch(
      record: record,
      cosineSimilarity: similarity,
    );

CandidateEvidenceBatch _map({
  required AiActiveEmbeddingIndexSnapshot snapshot,
  required List<AiRankedEmbeddingMatch> matches,
  required List<AiEmbeddingTextChunk> chunks,
}) =>
    _mapper.map(
      requestId: 'request-1',
      originalQuery: 'original query',
      queryId: 'derived-query-1',
      embeddingQuery: 'embedding query',
      snapshot: snapshot,
      matches: matches,
      currentChunks: chunks,
    );

void main() {
  group('AiEmbeddingCandidateEvidenceMapper', () {
    test('maps lecture hits with exact source version and conservative status', () {
      final source = _lecture();
      final chunk = _chunk(source);
      final record = _record(chunk);
      final result = _map(
        snapshot: _snapshot([record], [source]),
        matches: [_match(record)],
        chunks: [chunk],
      );

      expect(result.status, CandidateEvidenceBatchStatus.retrieved);
      expect(result.requestId, 'request-1');
      expect(result.originalQuery, 'original query');
      expect(result.derivedQueries.single.queryId, 'derived-query-1');
      expect(result.derivedQueries.single.query, 'embedding query');
      expect(result.candidates, hasLength(1));
      final candidate = result.candidates.single;
      expect(candidate.evidenceId, 'request-1:embedding:derived-query-1:${chunk.chunkId}');
      expect(candidate.sourceId, source.sourceId);
      expect(candidate.sourceVersion, source.sourceVersion);
      expect(candidate.verificationStatus, 'UNKNOWN');
      expect(candidate.origin, CandidateEvidenceOrigin.appData);
      expect(candidate.materialKind, 'lecture');
      expect(candidate.title, source.title);
      expect(candidate.excerpt, chunk.content);
      expect(candidate.retrievalMethod, 'AI_EMBEDDING_VECTOR');
      expect(candidate.matchBasis, 'EMBEDDING_SIMILARITY');
      expect(candidate.completeness, CandidateEvidenceCompleteness.complete);
      expect(candidate.assetId, source.assetId);
      expect(candidate.bookId, isNull);
      expect(candidate.chapterIndex, isNull);
      expect(candidate.chunkId, chunk.chunkId);
      expect(candidate.chapterPath, isNull);
      expect(candidate.localBacklink, source.localBacklink);
      expect(candidate.hasLocalBacklink, isTrue);
      expect(result.diagnostics, contains('SOURCE_PROVENANCE_REVALIDATED'));
    });

    test('preserves the exact cosine result order and does not expose scores as confidence', () {
      final firstSource = _lecture();
      final secondSource = _guji();
      final firstChunk = _chunk(firstSource);
      final secondChunk = _chunk(secondSource);
      final firstRecord = _record(firstChunk, values: [1, 0]);
      final secondRecord = _record(secondChunk, values: [0, 1]);
      final result = _map(
        snapshot: _snapshot([firstRecord, secondRecord], [firstSource, secondSource]),
        matches: [
          _match(secondRecord, similarity: 0.96),
          _match(firstRecord, similarity: 0.73),
        ],
        chunks: [firstChunk, secondChunk],
      );

      expect(
        result.candidates.map((candidate) => candidate.sourceId).toList(),
        [secondSource.sourceId, firstSource.sourceId],
      );
      expect(
        result.diagnostics,
        contains('AI_EMBEDDING_CANDIDATE_ORDER_PRESERVED'),
      );
    });

    test('maps Guji book and chapter locators without deriving edition data', () {
      final source = _guji();
      final chunk = _chunk(source);
      final record = _record(chunk);
      final candidate = _map(
        snapshot: _snapshot([record], [source]),
        matches: [_match(record)],
        chunks: [chunk],
      ).candidates.single;

      expect(candidate.sourceId, 'guji:lingshu:0');
      expect(candidate.bookId, 'lingshu');
      expect(candidate.chapterIndex, 0);
      expect(candidate.chapterPath, 'lingshu#chapter=0');
      expect(candidate.localBacklink, 'guji:lingshu#chapter:0');
      expect(candidate.assetId, isNull);
      expect(candidate.verificationStatus, 'UNKNOWN');
    });

    test('returns MISSING with a diagnostic when cosine search has no matches', () {
      final source = _lecture();
      final chunk = _chunk(source);
      final record = _record(chunk);
      final result = _map(
        snapshot: _snapshot([record], [source]),
        matches: const [],
        chunks: [chunk],
      );

      expect(result.status, CandidateEvidenceBatchStatus.missing);
      expect(result.candidates, isEmpty);
      expect(result.diagnostics, ['AI_EMBEDDING_VECTOR_NO_MATCHES']);
      expect(result.derivedQueries, hasLength(1));
    });

    test('rejects current source snapshots that differ from the active generation', () {
      final indexedSource = _lecture();
      final changedSource = _lecture(sourceVersion: 'lecture-version-2');
      final oldChunk = _chunk(indexedSource);
      final currentChunk = _chunk(changedSource);
      final oldRecord = _record(oldChunk);
      final snapshot = _snapshot([oldRecord], [indexedSource]);

      expect(
        () => _map(
          snapshot: snapshot,
          matches: [_match(oldRecord)],
          chunks: [currentChunk],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_SOURCE_SNAPSHOT_STALE',
        )),
      );
    });

    test('rejects a stored sourceVersion that does not match the current chunk', () {
      final currentSource = _lecture(sourceVersion: 'lecture-version-2');
      final chunk = _chunk(currentSource);
      final staleRecord = _record(chunk, sourceVersion: 'lecture-version-1');
      final snapshot = _snapshot([staleRecord], [currentSource]);

      expect(
        () => _map(
          snapshot: snapshot,
          matches: [_match(staleRecord)],
          chunks: [chunk],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_SOURCE_VERSION_MISMATCH',
        )),
      );
    });

    test('rejects content hashes that differ from the exact source chunk', () {
      final source = _lecture();
      final chunk = _chunk(source);
      final record = _record(chunk, contentHash: List.filled(64, 'f').join());

      expect(
        () => _map(
          snapshot: _snapshot([record], [source]),
          matches: [_match(record)],
          chunks: [chunk],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_CONTENT_HASH_MISMATCH',
        )),
      );
    });

    test('rejects a current chunk whose content no longer matches its identity', () {
      final source = _lecture();
      final chunk = _chunk(source);
      final tampered = AiEmbeddingTextChunk(
        identity: chunk.identity,
        source: source,
        content: 'tampered content',
        startCodeUnit: 0,
        endCodeUnit: 'tampered content'.length,
      );
      final record = _record(chunk);

      expect(
        () => _map(
          snapshot: _snapshot([record], [source]),
          matches: [_match(record)],
          chunks: [tampered],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_CHUNK_SOURCE_SLICE_MISMATCH',
        )),
      );
    });

    test('rejects a candidate with no resolvable local backlink', () {
      final source = _lecture(
        localBacklink: 'MISSING',
        hasLocalBacklink: false,
      );
      final chunk = _chunk(source);
      final record = _record(chunk);

      expect(
        () => _map(
          snapshot: _snapshot([record], [source]),
          matches: [_match(record)],
          chunks: [chunk],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_SOURCE_BACKLINK_MISSING',
        )),
      );
    });

    test('rejects an asset locator that does not point back to the source asset', () {
      final source = _lecture(localBacklink: 'assets/shanghan/other.md');
      final chunk = _chunk(source);
      final record = _record(chunk);

      expect(
        () => _map(
          snapshot: _snapshot([record], [source]),
          matches: [_match(record)],
          chunks: [chunk],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_ASSET_BACKLINK_INVALID',
        )),
      );
    });

    test('rejects matches that are not exact records in the active snapshot', () {
      final source = _lecture();
      final chunk = _chunk(source);
      final stored = _record(chunk, values: [1, 0]);
      final foreign = _record(chunk, values: [0, 1]);

      expect(
        () => _map(
          snapshot: _snapshot([stored], [source]),
          matches: [_match(foreign)],
          chunks: [chunk],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_MATCH_NOT_IN_ACTIVE_SNAPSHOT',
        )),
      );
    });

    test('rejects non-ACTIVE generations and mismatched chunking versions', () {
      final source = _lecture();
      final chunk = _chunk(source);
      final record = _record(chunk);
      expect(
        () => _map(
          snapshot: _snapshot(
            [record],
            [source],
            status: AiEmbeddingIndexGenerationStatus.building,
          ),
          matches: [_match(record)],
          chunks: [chunk],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_GENERATION_NOT_ACTIVE',
        )),
      );

      final incompatibleChunk = _chunk(
        source,
        chunker: const AiEmbeddingChunker(chunkingVersion: 'different-v2'),
      );
      final incompatibleRecord = _record(incompatibleChunk);
      expect(
        () => _map(
          snapshot: _snapshot([incompatibleRecord], [source]),
          matches: [_match(incompatibleRecord)],
          chunks: [incompatibleChunk],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_CHUNKING_VERSION_MISMATCH',
        )),
      );
    });

    test('rejects a stored vector whose shape differs from its active generation', () {
      final source = _lecture();
      final chunk = _chunk(source);
      final invalidRecord = _record(chunk, values: [1, 0, 0]);

      expect(
        () => _map(
          snapshot: _snapshot([invalidRecord], [source]),
          matches: [_match(invalidRecord)],
          chunks: [chunk],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_VECTOR_DIMENSION_MISMATCH',
        )),
      );
    });

    test('rejects invalid similarity values and duplicate current chunk IDs', () {
      final source = _lecture();
      final chunk = _chunk(source);
      final record = _record(chunk);
      expect(
        () => _map(
          snapshot: _snapshot([record], [source]),
          matches: [_match(record, similarity: double.nan)],
          chunks: [chunk],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_SIMILARITY_INVALID',
        )),
      );
      expect(
        () => _map(
          snapshot: _snapshot([record], [source]),
          matches: [_match(record)],
          chunks: [chunk, chunk],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_DUPLICATE_CURRENT_CHUNK_ID',
        )),
      );
    });

    test('validates request/query identity before projecting evidence', () {
      final source = _lecture();
      final chunk = _chunk(source);
      final record = _record(chunk);
      expect(
        () => _mapper.map(
          requestId: 'request-1',
          originalQuery: 'original query',
          queryId: ' ',
          embeddingQuery: 'embedding query',
          snapshot: _snapshot([record], [source]),
          matches: [_match(record)],
          currentChunks: [chunk],
        ),
        throwsA(isA<ArgumentError>()),
      );
    });
  });

  test('source snapshot hash is deterministic and rejects duplicate source IDs', () {
    final first = _lecture();
    final second = _guji();
    final forward = computeAiEmbeddingSourceSnapshotHash([
      first,
      second,
    ]);
    final reversed = computeAiEmbeddingSourceSnapshotHash([
      second,
      first,
    ]);
    expect(forward, reversed);
    expect(forward, matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(
      () => computeAiEmbeddingSourceSnapshotHash([
        first,
        first,
      ]),
      throwsA(isA<StateError>().having(
        (error) => error.message,
        'message',
        'AI_EMBEDDING_SOURCE_SNAPSHOT_DUPLICATE_SOURCE_ID',
      )),
    );
  });
}
