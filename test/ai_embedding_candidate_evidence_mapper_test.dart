import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/ai_embedding_index_generation.dart';
import 'package:nihaisha_app/models/ai_evidence.dart';
import 'package:nihaisha_app/services/ai_embedding_candidate_evidence_mapper.dart';
import 'package:nihaisha_app/services/ai_embedding_chunker.dart';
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
  String generationId = 'generation-1',
  String modelConfigId = 'embedding-config-1',
  String modelFingerprint = 'model-fingerprint-v1',
  int dimension = 2,
  AiEmbeddingNormalization normalization = AiEmbeddingNormalization.none,
  String tokenizerId = 'tokenizer-v1',
  String tokenizerRevision = 'revision-1',
  int indexSchemaVersion = 1,
}) =>
    AiEmbeddingIndexGeneration(
      generationId: generationId,
      modelConfigId: modelConfigId,
      modelFingerprint: modelFingerprint,
      dimension: dimension,
      normalization: normalization,
      tokenizerId: tokenizerId,
      tokenizerRevision: tokenizerRevision,
      chunkingVersion: chunkingVersion,
      sourceSnapshotHash:
          computeAiEmbeddingSourceSnapshotHash(sources),
      indexSchemaVersion: indexSchemaVersion,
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

AiEmbeddingChunkManifestKey _manifestKey(
  AiEmbeddingIndexGeneration generation, {
  int maxInputTokens = 16,
}) =>
    AiEmbeddingChunkManifestKey(
      generationId: generation.generationId,
      sourceSnapshotHash: generation.sourceSnapshotHash,
      modelConfigId: generation.modelConfigId,
      modelFingerprint: generation.modelFingerprint,
      dimension: generation.dimension,
      normalization: generation.normalization,
      tokenizerId: generation.tokenizerId!,
      tokenizerRevision: generation.tokenizerRevision!,
      chunkingVersion: generation.chunkingVersion,
      maxInputTokens: maxInputTokens,
      indexSchemaVersion: generation.indexSchemaVersion,
    );

AiEmbeddingChunkManifest _manifestForGeneration(
  List<AiEmbeddingSourceDocument> sources,
  AiEmbeddingIndexGeneration generation, {
  int maxInputTokens = 16,
}) {
  final chunker =
      AiEmbeddingChunker(chunkingVersion: generation.chunkingVersion);
  final boundedChunks = <AiEmbeddingTokenBoundedChunk>[
    for (final source in sources)
      for (final chunk in chunker.chunk(source))
        AiEmbeddingTokenBoundedChunk(chunk: chunk, tokenCount: 5),
  ];
  return AiEmbeddingChunkManifest.build(
    key: _manifestKey(generation, maxInputTokens: maxInputTokens),
    generation: generation,
    currentSourceSnapshotHash: computeAiEmbeddingSourceSnapshotHash(sources),
    boundedChunks: boundedChunks,
  );
}

AiEmbeddingChunkManifest _manifestFrom(
  List<AiEmbeddingSourceDocument> sources, {
  AiEmbeddingIndexGenerationStatus status =
      AiEmbeddingIndexGenerationStatus.active,
  String chunkingVersion = AiEmbeddingChunker.defaultChunkingVersion,
  int maxInputTokens = 16,
}) =>
    _manifestForGeneration(
      sources,
      _generation(
        sources,
        status: status,
        chunkingVersion: chunkingVersion,
      ),
      maxInputTokens: maxInputTokens,
    );

CandidateEvidenceBatch _mapFromManifest({
  required AiActiveEmbeddingIndexSnapshot snapshot,
  required List<AiRankedEmbeddingMatch> matches,
  required AiEmbeddingChunkManifest manifest,
  required List<AiEmbeddingSourceDocument> sources,
  String? sourceSnapshotHash,
}) =>
    _mapper.mapFromManifest(
      requestId: 'request-1',
      originalQuery: 'original query',
      queryId: 'derived-query-1',
      embeddingQuery: 'embedding query',
      snapshot: snapshot,
      matches: matches,
      manifest: manifest,
      currentSources: sources,
      currentSourceSnapshotHash: sourceSnapshotHash ??
          computeAiEmbeddingSourceSnapshotHash(sources),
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

  group('AiEmbeddingCandidateEvidenceMapper.mapFromManifest', () {
    test('maps the same evidence as the chunk-scan path', () {
      final source = _lecture();
      final chunk = _chunk(source);
      final record = _record(chunk);
      final snapshot = _snapshot([record], [source]);
      final manifest = _manifestFrom([source]);

      final fromManifest = _mapFromManifest(
        snapshot: snapshot,
        matches: [_match(record)],
        manifest: manifest,
        sources: [source],
      );
      final fromChunks = _map(
        snapshot: snapshot,
        matches: [_match(record)],
        chunks: [chunk],
      );

      expect(fromManifest.status, fromChunks.status);
      expect(fromManifest.diagnostics, fromChunks.diagnostics);
      expect(fromManifest.derivedQueries.single.queryId, 'derived-query-1');
      expect(fromManifest.candidates, hasLength(1));
      final actual = fromManifest.candidates.single;
      final expected = fromChunks.candidates.single;
      expect(actual.evidenceId, expected.evidenceId);
      expect(actual.sourceId, expected.sourceId);
      expect(actual.origin, expected.origin);
      expect(actual.materialKind, expected.materialKind);
      expect(actual.title, expected.title);
      expect(actual.excerpt, expected.excerpt);
      expect(actual.excerpt, chunk.content);
      expect(actual.queryId, expected.queryId);
      expect(actual.retrievalMethod, expected.retrievalMethod);
      expect(actual.matchBasis, expected.matchBasis);
      expect(actual.completeness, expected.completeness);
      expect(actual.sourceKey, expected.sourceKey);
      expect(actual.sourceLabel, expected.sourceLabel);
      expect(actual.localBacklink, expected.localBacklink);
      expect(actual.hasLocalBacklink, expected.hasLocalBacklink);
      expect(actual.assetId, expected.assetId);
      expect(actual.bookId, expected.bookId);
      expect(actual.chapterIndex, expected.chapterIndex);
      expect(actual.chunkId, expected.chunkId);
      expect(actual.chapterPath, expected.chapterPath);
      expect(actual.sourceVersion, expected.sourceVersion);
      expect(actual.verificationStatus, expected.verificationStatus);
    });

    test('preserves ranked order and source locators across sources', () {
      final firstSource = _lecture();
      final secondSource = _guji();
      final firstChunk = _chunk(firstSource);
      final secondChunk = _chunk(secondSource);
      final firstRecord = _record(firstChunk, values: [1, 0]);
      final secondRecord = _record(secondChunk, values: [0, 1]);
      final snapshot = _snapshot(
        [firstRecord, secondRecord],
        [firstSource, secondSource],
      );
      final manifest = _manifestFrom([firstSource, secondSource]);

      final result = _mapFromManifest(
        snapshot: snapshot,
        matches: [
          _match(secondRecord, similarity: 0.96),
          _match(firstRecord, similarity: 0.73),
        ],
        manifest: manifest,
        sources: [firstSource, secondSource],
      );

      expect(
        result.candidates.map((candidate) => candidate.sourceId).toList(),
        [secondSource.sourceId, firstSource.sourceId],
      );
      expect(result.candidates.first.bookId, 'lingshu');
      expect(result.candidates.first.chapterIndex, 0);
      expect(result.candidates.first.localBacklink, 'guji:lingshu#chapter:0');
      expect(result.candidates.last.assetId, firstSource.assetId);
      expect(
        result.diagnostics,
        contains('AI_EMBEDDING_CANDIDATE_ORDER_PRESERVED'),
      );
    });

    test('returns MISSING with a diagnostic when there are no matches', () {
      final source = _lecture();
      final result = _mapFromManifest(
        snapshot: _snapshot([_record(_chunk(source))], [source]),
        matches: const [],
        manifest: _manifestFrom([source]),
        sources: [source],
      );

      expect(result.status, CandidateEvidenceBatchStatus.missing);
      expect(result.candidates, isEmpty);
      expect(result.diagnostics, ['AI_EMBEDDING_VECTOR_NO_MATCHES']);
    });

    test('rejects a current source snapshot that differs from the active generation', () {
      final indexedSource = _lecture();
      final changedSource = _lecture(sourceVersion: 'lecture-version-2');
      final oldRecord = _record(_chunk(indexedSource));
      final snapshot = _snapshot([oldRecord], [indexedSource]);
      final manifest = _manifestFrom([indexedSource]);

      expect(
        () => _mapFromManifest(
          snapshot: snapshot,
          matches: [_match(oldRecord)],
          manifest: manifest,
          sources: [changedSource],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_SOURCE_SNAPSHOT_STALE',
        )),
      );
    });

    test('rejects a stored sourceVersion that does not match the current source', () {
      final currentSource = _lecture(sourceVersion: 'lecture-version-2');
      final chunk = _chunk(currentSource);
      final staleRecord = _record(chunk, sourceVersion: 'lecture-version-1');
      final snapshot = _snapshot([staleRecord], [currentSource]);

      expect(
        () => _mapFromManifest(
          snapshot: snapshot,
          matches: [_match(staleRecord)],
          manifest: _manifestFrom([currentSource]),
          sources: [currentSource],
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
        () => _mapFromManifest(
          snapshot: _snapshot([record], [source]),
          matches: [_match(record)],
          manifest: _manifestFrom([source]),
          sources: [source],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_CONTENT_HASH_MISMATCH',
        )),
      );
    });

    test('rejects a candidate with no resolvable local backlink or asset locator', () {
      final noBacklink = _lecture(
        localBacklink: 'MISSING',
        hasLocalBacklink: false,
      );
      final noBacklinkRecord = _record(_chunk(noBacklink));
      expect(
        () => _mapFromManifest(
          snapshot: _snapshot([noBacklinkRecord], [noBacklink]),
          matches: [_match(noBacklinkRecord)],
          manifest: _manifestFrom([noBacklink]),
          sources: [noBacklink],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_SOURCE_BACKLINK_MISSING',
        )),
      );

      final invalidAsset = _lecture(localBacklink: 'assets/shanghan/other.md');
      final invalidAssetRecord = _record(_chunk(invalidAsset));
      expect(
        () => _mapFromManifest(
          snapshot: _snapshot([invalidAssetRecord], [invalidAsset]),
          matches: [_match(invalidAssetRecord)],
          manifest: _manifestFrom([invalidAsset]),
          sources: [invalidAsset],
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
        () => _mapFromManifest(
          snapshot: _snapshot([stored], [source]),
          matches: [_match(foreign)],
          manifest: _manifestFrom([source]),
          sources: [source],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_MATCH_NOT_IN_ACTIVE_SNAPSHOT',
        )),
      );
    });

    test('rejects non-ACTIVE generations and stale manifests', () {
      final source = _lecture();
      final chunk = _chunk(source);
      final record = _record(chunk);
      expect(
        () => _mapFromManifest(
          snapshot: _snapshot(
            [record],
            [source],
            status: AiEmbeddingIndexGenerationStatus.building,
          ),
          matches: [_match(record)],
          manifest: _manifestFrom(
            [source],
            status: AiEmbeddingIndexGenerationStatus.building,
          ),
          sources: [source],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_GENERATION_NOT_ACTIVE',
        )),
      );

      expect(
        () => _mapFromManifest(
          snapshot: _snapshot([record], [source]),
          matches: [_match(record)],
          manifest: _manifestFrom([source], chunkingVersion: 'different-v2'),
          sources: [source],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_CHUNK_MANIFEST_STALE',
        )),
      );
    });

    test('rejects a stored vector whose shape differs from its active generation', () {
      final source = _lecture();
      final invalidRecord = _record(_chunk(source), values: [1, 0, 0]);

      expect(
        () => _mapFromManifest(
          snapshot: _snapshot([invalidRecord], [source]),
          matches: [_match(invalidRecord)],
          manifest: _manifestFrom([source]),
          sources: [source],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_VECTOR_DIMENSION_MISMATCH',
        )),
      );
    });

    test('rejects invalid similarity values and duplicate match IDs', () {
      final source = _lecture();
      final chunk = _chunk(source);
      final record = _record(chunk);
      final snapshot = _snapshot([record], [source]);
      final manifest = _manifestFrom([source]);

      expect(
        () => _mapFromManifest(
          snapshot: snapshot,
          matches: [_match(record, similarity: double.nan)],
          manifest: manifest,
          sources: [source],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_SIMILARITY_INVALID',
        )),
      );
      expect(
        () => _mapFromManifest(
          snapshot: snapshot,
          matches: [_match(record), _match(record)],
          manifest: manifest,
          sources: [source],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_DUPLICATE_MATCH_CHUNK_ID',
        )),
      );
    });

    test('rejects missing manifest entries, duplicate source snapshots and empty sources', () {
      final lecture = _lecture();
      final guji = _guji();
      final lectureChunk = _chunk(lecture);
      final lectureRecord = _record(lectureChunk);
      final gujiRecord = _record(_chunk(guji));
      final manifestForLecture = _manifestFrom([lecture]);
      final snapshotWithBoth = _snapshot(
        [lectureRecord, gujiRecord],
        [lecture],
      );

      expect(
        () => _mapFromManifest(
          snapshot: snapshotWithBoth,
          matches: [_match(gujiRecord)],
          manifest: manifestForLecture,
          sources: [lecture],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_CURRENT_CHUNK_NOT_FOUND',
        )),
      );

      final changedLecture = _lecture(sourceVersion: 'lecture-version-2');
      final snapshot = _snapshot([lectureRecord], [lecture]);
      expect(
        () => _mapFromManifest(
          snapshot: snapshot,
          matches: [_match(lectureRecord)],
          manifest: manifestForLecture,
          sources: [lecture, changedLecture],
          sourceSnapshotHash: computeAiEmbeddingSourceSnapshotHash([lecture]),
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_DUPLICATE_SOURCE_SNAPSHOT',
        )),
      );
      expect(
        () => _mapFromManifest(
          snapshot: snapshot,
          matches: [_match(lectureRecord)],
          manifest: manifestForLecture,
          sources: const [],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_CURRENT_SOURCES_EMPTY',
        )),
      );
    });

    test('validates request/query identity before projecting evidence', () {
      final source = _lecture();
      final record = _record(_chunk(source));
      expect(
        () => _mapper.mapFromManifest(
          requestId: 'request-1',
          originalQuery: 'original query',
          queryId: ' ',
          embeddingQuery: 'embedding query',
          snapshot: _snapshot([record], [source]),
          matches: [_match(record)],
          manifest: _manifestFrom([source]),
          currentSources: [source],
          currentSourceSnapshotHash:
              computeAiEmbeddingSourceSnapshotHash([source]),
        ),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('rejects a passed source snapshot hash that differs from the generation', () {
      final source = _lecture();
      final chunk = _chunk(source);
      final record = _record(chunk);
      expect(
        () => _mapFromManifest(
          snapshot: _snapshot([record], [source]),
          matches: [_match(record)],
          manifest: _manifestFrom([source]),
          sources: [source],
          sourceSnapshotHash: 'c' * 64,
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_SOURCE_SNAPSHOT_STALE',
        )),
      );
    });

    test('rejects manifests whose key does not match every generation identity field', () {
      final source = _lecture();
      final chunk = _chunk(source);
      final record = _record(chunk);
      final baseSnapshot = _snapshot([record], [source]);
      final variants = <String, AiEmbeddingIndexGeneration>{
        'generationId': _generation([source], generationId: 'generation-2'),
        'modelConfigId':
            _generation([source], modelConfigId: 'embedding-config-2'),
        'modelFingerprint':
            _generation([source], modelFingerprint: 'model-fingerprint-v2'),
        'dimension': _generation([source], dimension: 3),
        'normalization':
            _generation([source], normalization: AiEmbeddingNormalization.l2),
        'tokenizerId': _generation([source], tokenizerId: 'tokenizer-v2'),
        'tokenizerRevision':
            _generation([source], tokenizerRevision: 'revision-2'),
        'chunkingVersion':
            _generation([source], chunkingVersion: 'different-v2'),
        'indexSchemaVersion': _generation([source], indexSchemaVersion: 2),
      };
      expect(variants, hasLength(9));
      for (final entry in variants.entries) {
        final manifest = _manifestForGeneration([source], entry.value);
        expect(
          () => _mapFromManifest(
            snapshot: baseSnapshot,
            matches: [_match(record)],
            manifest: manifest,
            sources: [source],
          ),
          throwsA(isA<StateError>().having(
            (error) => error.message,
            'message',
            'AI_EMBEDDING_EVIDENCE_CHUNK_MANIFEST_STALE',
          )),
          reason: entry.key,
        );
      }
    });
  });

  group('AiEmbeddingChunkManifest', () {
    test('build rejects duplicate chunk IDs, tampered chunks and stale snapshots', () {
      final source = _lecture();
      final generation = _generation([source]);
      final key = _manifestKey(generation);
      final chunk = _chunk(source);
      final bounded = AiEmbeddingTokenBoundedChunk(
        chunk: chunk,
        tokenCount: 5,
      );

      expect(
        () => AiEmbeddingChunkManifest.build(
          key: key,
          generation: generation,
          currentSourceSnapshotHash:
              computeAiEmbeddingSourceSnapshotHash([source]),
          boundedChunks: [bounded, bounded],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_DUPLICATE_CURRENT_CHUNK_ID',
        )),
      );

      final tampered = AiEmbeddingTextChunk(
        identity: chunk.identity,
        source: source,
        content: 'tampered content',
        startCodeUnit: 0,
        endCodeUnit: 'tampered content'.length,
      );
      expect(
        () => AiEmbeddingChunkManifest.build(
          key: key,
          generation: generation,
          currentSourceSnapshotHash:
              computeAiEmbeddingSourceSnapshotHash([source]),
          boundedChunks: [
            AiEmbeddingTokenBoundedChunk(chunk: tampered, tokenCount: 5),
          ],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_CHUNK_SOURCE_SLICE_MISMATCH',
        )),
      );

      final changedSource = _lecture(sourceVersion: 'lecture-version-2');
      final changedChunk = _chunk(changedSource);
      expect(
        () => AiEmbeddingChunkManifest.build(
          key: key,
          generation: generation,
          currentSourceSnapshotHash:
              computeAiEmbeddingSourceSnapshotHash([changedSource]),
          boundedChunks: [
            AiEmbeddingTokenBoundedChunk(chunk: changedChunk, tokenCount: 5),
          ],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_SOURCE_SNAPSHOT_STALE',
        )),
      );

      expect(
        () => AiEmbeddingChunkManifest.build(
          key: key,
          generation: generation,
          currentSourceSnapshotHash:
              computeAiEmbeddingSourceSnapshotHash([source]),
          boundedChunks: const [],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_CURRENT_SOURCES_EMPTY',
        )),
      );
    });

    test('build rejects a stale passed snapshot hash and a mismatched key identity', () {
      final source = _lecture();
      final generation = _generation([source]);
      final chunk = _chunk(source);
      final bounded = AiEmbeddingTokenBoundedChunk(
        chunk: chunk,
        tokenCount: 5,
      );
      final sourceHash = computeAiEmbeddingSourceSnapshotHash([source]);

      expect(
        () => AiEmbeddingChunkManifest.build(
          key: _manifestKey(generation),
          generation: generation,
          currentSourceSnapshotHash: 'c' * 64,
          boundedChunks: [bounded],
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_SOURCE_SNAPSHOT_STALE',
        )),
      );

      final mismatchedKeys = <String, AiEmbeddingChunkManifestKey>{
        'generationId': _manifestKey(
          _generation([source], generationId: 'generation-2'),
        ),
        'modelConfigId': _manifestKey(
          _generation([source], modelConfigId: 'embedding-config-2'),
        ),
        'modelFingerprint': _manifestKey(
          _generation([source], modelFingerprint: 'model-fingerprint-v2'),
        ),
        'dimension': _manifestKey(_generation([source], dimension: 3)),
        'normalization': _manifestKey(
          _generation([source], normalization: AiEmbeddingNormalization.l2),
        ),
        'tokenizerId': _manifestKey(
          _generation([source], tokenizerId: 'tokenizer-v2'),
        ),
        'tokenizerRevision': _manifestKey(
          _generation([source], tokenizerRevision: 'revision-2'),
        ),
        'chunkingVersion': _manifestKey(
          _generation([source], chunkingVersion: 'different-v2'),
        ),
        'indexSchemaVersion': _manifestKey(
          _generation([source], indexSchemaVersion: 2),
        ),
      };
      expect(mismatchedKeys, hasLength(9));
      for (final entry in mismatchedKeys.entries) {
        expect(
          () => AiEmbeddingChunkManifest.build(
            key: entry.value,
            generation: generation,
            currentSourceSnapshotHash: sourceHash,
            boundedChunks: [bounded],
          ),
          throwsA(isA<StateError>().having(
            (error) => error.message,
            'message',
            'AI_EMBEDDING_EVIDENCE_CHUNK_MANIFEST_STALE',
          )),
          reason: entry.key,
        );
      }
    });

    test('keeps only lightweight descriptors and restores text from the source', () {
      final source = _lecture();
      final chunk = _chunk(source);
      final manifest = _manifestFrom([source]);
      final entry = manifest.entryFor(chunk.chunkId)!;

      expect(manifest.entries, hasLength(1));
      expect(entry.sourceId, source.sourceId);
      expect(entry.ordinal, 0);
      expect(entry.startCodeUnit, chunk.startCodeUnit);
      expect(entry.endCodeUnit, chunk.endCodeUnit);
      expect(entry.contentHash, chunk.contentHash);
      expect(entry.tokenCount, 5);
      expect(manifest.entryFor('missing-chunk'), isNull);

      final restored = manifest.restoreChunk(entry: entry, source: source);
      expect(restored.content, chunk.content);
      expect(restored.chunkId, chunk.chunkId);
      expect(restored.identity.ordinal, 0);

      final changedSource = _lecture(sourceVersion: 'lecture-version-2');
      expect(
        () => manifest.restoreChunk(entry: entry, source: changedSource),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_EVIDENCE_CHUNK_IDENTITY_INVALID',
        )),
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
