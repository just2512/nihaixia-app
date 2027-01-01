import '../models/ai_embedding_index_generation.dart';
import '../models/ai_evidence.dart';
import 'ai_embedding_chunk_manifest.dart';
import 'ai_embedding_chunker.dart';
import 'ai_vector_index_store.dart';
import 'ai_vector_similarity_search.dart';

/// Maps already-ranked ACTIVE-generation vector hits to existing retrieval DTOs.
///
/// This is an isolated projection seam. It is not registered in the default
/// App retrieval path and does not invoke query embedding, a Provider, or a
/// Reranker. The caller must supply the exact current source chunks used to
/// validate sourceVersion/contentHash and the ranked matches from one snapshot.
/// Candidate order is preserved; cosine similarity is not exposed as confidence.
class AiEmbeddingCandidateEvidenceMapper {
  const AiEmbeddingCandidateEvidenceMapper();

  static const String retrievalMethod = 'AI_EMBEDDING_VECTOR';
  static const String matchBasis = 'EMBEDDING_SIMILARITY';
  static const String _verificationUnknown = 'UNKNOWN';

  CandidateEvidenceBatch map({
    required String requestId,
    required String originalQuery,
    required String queryId,
    required String embeddingQuery,
    required AiActiveEmbeddingIndexSnapshot snapshot,
    required List<AiRankedEmbeddingMatch> matches,
    required List<AiEmbeddingTextChunk> currentChunks,
  }) {
    _requireText(requestId, 'requestId');
    _requireText(originalQuery, 'originalQuery');
    _requireText(queryId, 'queryId');
    _requireText(embeddingQuery, 'embeddingQuery');

    final generation = snapshot.generation;
    if (generation.status != AiEmbeddingIndexGenerationStatus.active) {
      throw StateError('AI_EMBEDDING_EVIDENCE_GENERATION_NOT_ACTIVE');
    }

    final derivedQuery = DerivedEvidenceQuery(
      queryId: queryId,
      query: embeddingQuery,
      reasons: const ['ACTIVE_GENERATION_EMBEDDING_SIMILARITY'],
    );
    if (matches.isEmpty) {
      return CandidateEvidenceBatch(
        requestId: requestId,
        originalQuery: originalQuery,
        derivedQueries: [derivedQuery],
        status: CandidateEvidenceBatchStatus.missing,
        candidates: const [],
        diagnostics: const ['AI_EMBEDDING_VECTOR_NO_MATCHES'],
      );
    }

    final sourcesById = <String, AiEmbeddingSourceDocument>{};
    final chunksById = <String, AiEmbeddingTextChunk>{};
    for (final chunk in currentChunks) {
      validateAiEmbeddingTextChunk(chunk, generation.chunkingVersion);
      final previousSource = sourcesById[chunk.source.sourceId];
      if (previousSource != null &&
          previousSource.sourceSnapshotHash != chunk.source.sourceSnapshotHash) {
        throw StateError('AI_EMBEDDING_EVIDENCE_DUPLICATE_SOURCE_SNAPSHOT');
      }
      sourcesById[chunk.source.sourceId] = chunk.source;
      if (chunksById.containsKey(chunk.chunkId)) {
        throw StateError('AI_EMBEDDING_EVIDENCE_DUPLICATE_CURRENT_CHUNK_ID');
      }
      chunksById[chunk.chunkId] = chunk;
    }
    if (chunksById.isEmpty || sourcesById.isEmpty) {
      throw StateError('AI_EMBEDDING_EVIDENCE_CURRENT_SOURCES_EMPTY');
    }

    final currentSources = sourcesById.values.toList(growable: false);
    final currentSnapshotHash =
        computeAiEmbeddingSourceSnapshotHash(currentSources);
    if (currentSnapshotHash != generation.sourceSnapshotHash) {
      throw StateError('AI_EMBEDDING_EVIDENCE_SOURCE_SNAPSHOT_STALE');
    }

    final snapshotRecords = <String, AiEmbeddingVectorRecord>{};
    for (final record in snapshot.vectors) {
      if (snapshotRecords.containsKey(record.chunkId)) {
        throw StateError('AI_EMBEDDING_EVIDENCE_DUPLICATE_SNAPSHOT_CHUNK_ID');
      }
      snapshotRecords[record.chunkId] = record;
    }

    final seenMatches = <String>{};
    final seenEvidenceIds = <String>{};
    final candidates = <CandidateEvidence>[];
    for (final match in matches) {
      final record = match.record;
      if (!match.cosineSimilarity.isFinite ||
          match.cosineSimilarity < -1.0 ||
          match.cosineSimilarity > 1.0) {
        throw StateError('AI_EMBEDDING_EVIDENCE_SIMILARITY_INVALID');
      }
      if (!seenMatches.add(record.chunkId)) {
        throw StateError('AI_EMBEDDING_EVIDENCE_DUPLICATE_MATCH_CHUNK_ID');
      }
      final snapshotRecord = snapshotRecords[record.chunkId];
      if (snapshotRecord == null || !_sameVectorRecord(snapshotRecord, record)) {
        throw StateError('AI_EMBEDDING_EVIDENCE_MATCH_NOT_IN_ACTIVE_SNAPSHOT');
      }
      final chunk = chunksById[record.chunkId];
      if (chunk == null) {
        throw StateError('AI_EMBEDDING_EVIDENCE_CURRENT_CHUNK_NOT_FOUND');
      }
      _validateRecordAgainstChunk(record, chunk, generation);
      final locator = _resolveLocator(chunk.source);
      final evidenceId = '$requestId:embedding:$queryId:${record.chunkId}';
      if (!seenEvidenceIds.add(evidenceId)) {
        throw StateError('AI_EMBEDDING_EVIDENCE_DUPLICATE_EVIDENCE_ID');
      }

      candidates.add(
        CandidateEvidence(
          evidenceId: evidenceId,
          sourceId: record.sourceId,
          origin: CandidateEvidenceOrigin.appData,
          materialKind: record.materialKind,
          title: record.title,
          excerpt: chunk.content,
          queryId: queryId,
          retrievalMethod: retrievalMethod,
          matchBasis: matchBasis,
          completeness: _completeness(record.contentCompleteness),
          sourceKey: record.sourceKey,
          sourceLabel: record.sourceLabel,
          localBacklink: record.localBacklink,
          hasLocalBacklink: record.hasLocalBacklink,
          assetId: record.assetId,
          bookId: locator.bookId,
          chapterIndex: locator.chapterIndex,
          chunkId: record.chunkId,
          chapterPath: record.chapterPath,
          sourceVersion: record.sourceVersion,
          // The current source catalog has no explicit verification field.
          // Never infer VERIFIED from index membership or content completeness.
          verificationStatus: _verificationUnknown,
        ),
      );
    }

    return CandidateEvidenceBatch(
      requestId: requestId,
      originalQuery: originalQuery,
      derivedQueries: [derivedQuery],
      status: CandidateEvidenceBatchStatus.retrieved,
      candidates: candidates,
      diagnostics: const [
        'AI_EMBEDDING_CANDIDATE_ORDER_PRESERVED',
        'SOURCE_PROVENANCE_REVALIDATED',
      ],
    );
  }

  /// Maps ranked hits against a fully validated chunk manifest.
  ///
  /// Unlike [map] this method does not iterate or revalidate every current
  /// chunk. The manifest was validated once for one exact cache identity
  /// (generation, source snapshot, model space, tokenizer, chunking version,
  /// token budget and index schema). Only ranked candidates are rebuilt from
  /// the current source text and rechecked against their stored records.
  CandidateEvidenceBatch mapFromManifest({
    required String requestId,
    required String originalQuery,
    required String queryId,
    required String embeddingQuery,
    required AiActiveEmbeddingIndexSnapshot snapshot,
    required List<AiRankedEmbeddingMatch> matches,
    required AiEmbeddingChunkManifest manifest,
    required List<AiEmbeddingSourceDocument> currentSources,
  }) {
    _requireText(requestId, 'requestId');
    _requireText(originalQuery, 'originalQuery');
    _requireText(queryId, 'queryId');
    _requireText(embeddingQuery, 'embeddingQuery');

    final generation = snapshot.generation;
    if (generation.status != AiEmbeddingIndexGenerationStatus.active) {
      throw StateError('AI_EMBEDDING_EVIDENCE_GENERATION_NOT_ACTIVE');
    }
    if (manifest.key.generationId != generation.generationId ||
        manifest.key.sourceSnapshotHash != generation.sourceSnapshotHash ||
        manifest.key.chunkingVersion != generation.chunkingVersion) {
      throw StateError('AI_EMBEDDING_EVIDENCE_CHUNK_MANIFEST_STALE');
    }

    final derivedQuery = DerivedEvidenceQuery(
      queryId: queryId,
      query: embeddingQuery,
      reasons: const ['ACTIVE_GENERATION_EMBEDDING_SIMILARITY'],
    );
    if (matches.isEmpty) {
      return CandidateEvidenceBatch(
        requestId: requestId,
        originalQuery: originalQuery,
        derivedQueries: [derivedQuery],
        status: CandidateEvidenceBatchStatus.missing,
        candidates: const [],
        diagnostics: const ['AI_EMBEDDING_VECTOR_NO_MATCHES'],
      );
    }

    final sourcesById = <String, AiEmbeddingSourceDocument>{};
    for (final source in currentSources) {
      final previousSource = sourcesById[source.sourceId];
      if (previousSource != null &&
          previousSource.sourceSnapshotHash != source.sourceSnapshotHash) {
        throw StateError('AI_EMBEDDING_EVIDENCE_DUPLICATE_SOURCE_SNAPSHOT');
      }
      sourcesById[source.sourceId] = source;
    }
    if (manifest.entries.isEmpty || sourcesById.isEmpty) {
      throw StateError('AI_EMBEDDING_EVIDENCE_CURRENT_SOURCES_EMPTY');
    }
    final currentSnapshotHash = computeAiEmbeddingSourceSnapshotHash(
      sourcesById.values.toList(growable: false),
    );
    if (currentSnapshotHash != generation.sourceSnapshotHash) {
      throw StateError('AI_EMBEDDING_EVIDENCE_SOURCE_SNAPSHOT_STALE');
    }

    final snapshotRecords = <String, AiEmbeddingVectorRecord>{};
    for (final record in snapshot.vectors) {
      if (snapshotRecords.containsKey(record.chunkId)) {
        throw StateError('AI_EMBEDDING_EVIDENCE_DUPLICATE_SNAPSHOT_CHUNK_ID');
      }
      snapshotRecords[record.chunkId] = record;
    }

    final seenMatches = <String>{};
    final seenEvidenceIds = <String>{};
    final candidates = <CandidateEvidence>[];
    for (final match in matches) {
      final record = match.record;
      if (!match.cosineSimilarity.isFinite ||
          match.cosineSimilarity < -1.0 ||
          match.cosineSimilarity > 1.0) {
        throw StateError('AI_EMBEDDING_EVIDENCE_SIMILARITY_INVALID');
      }
      if (!seenMatches.add(record.chunkId)) {
        throw StateError('AI_EMBEDDING_EVIDENCE_DUPLICATE_MATCH_CHUNK_ID');
      }
      final snapshotRecord = snapshotRecords[record.chunkId];
      if (snapshotRecord == null ||
          !_sameVectorRecord(snapshotRecord, record)) {
        throw StateError('AI_EMBEDDING_EVIDENCE_MATCH_NOT_IN_ACTIVE_SNAPSHOT');
      }
      final entry = manifest.entryFor(record.chunkId);
      final source = entry == null ? null : sourcesById[entry.sourceId];
      if (entry == null || source == null) {
        throw StateError('AI_EMBEDDING_EVIDENCE_CURRENT_CHUNK_NOT_FOUND');
      }
      final chunk = manifest.restoreChunk(entry: entry, source: source);
      _validateRecordAgainstChunk(record, chunk, generation);
      final locator = _resolveLocator(chunk.source);
      final evidenceId = '$requestId:embedding:$queryId:${record.chunkId}';
      if (!seenEvidenceIds.add(evidenceId)) {
        throw StateError('AI_EMBEDDING_EVIDENCE_DUPLICATE_EVIDENCE_ID');
      }

      candidates.add(
        CandidateEvidence(
          evidenceId: evidenceId,
          sourceId: record.sourceId,
          origin: CandidateEvidenceOrigin.appData,
          materialKind: record.materialKind,
          title: record.title,
          excerpt: chunk.content,
          queryId: queryId,
          retrievalMethod: retrievalMethod,
          matchBasis: matchBasis,
          completeness: _completeness(record.contentCompleteness),
          sourceKey: record.sourceKey,
          sourceLabel: record.sourceLabel,
          localBacklink: record.localBacklink,
          hasLocalBacklink: record.hasLocalBacklink,
          assetId: record.assetId,
          bookId: locator.bookId,
          chapterIndex: locator.chapterIndex,
          chunkId: record.chunkId,
          chapterPath: record.chapterPath,
          sourceVersion: record.sourceVersion,
          // The current source catalog has no explicit verification field.
          // Never infer VERIFIED from index membership or content completeness.
          verificationStatus: _verificationUnknown,
        ),
      );
    }

    return CandidateEvidenceBatch(
      requestId: requestId,
      originalQuery: originalQuery,
      derivedQueries: [derivedQuery],
      status: CandidateEvidenceBatchStatus.retrieved,
      candidates: candidates,
      diagnostics: const [
        'AI_EMBEDDING_CANDIDATE_ORDER_PRESERVED',
        'SOURCE_PROVENANCE_REVALIDATED',
      ],
    );
  }

  static void _validateRecordAgainstChunk(
    AiEmbeddingVectorRecord record,
    AiEmbeddingTextChunk chunk,
    AiEmbeddingIndexGeneration generation,
  ) {
    final source = chunk.source;
    if (record.sourceVersion != source.sourceVersion) {
      throw StateError('AI_EMBEDDING_EVIDENCE_SOURCE_VERSION_MISMATCH');
    }
    if (record.contentHash != chunk.contentHash) {
      throw StateError('AI_EMBEDDING_EVIDENCE_CONTENT_HASH_MISMATCH');
    }
    if (record.sourceId != source.sourceId ||
        record.materialKind != source.materialKind ||
        record.title != source.title ||
        record.sourceKey != source.sourceKey ||
        record.sourceLabel != source.sourceLabel ||
        record.assetId != source.assetId ||
        record.chapterPath != source.chapterPath ||
        record.localBacklink != source.localBacklink ||
        record.hasLocalBacklink != source.hasLocalBacklink ||
        record.contentCompleteness != source.contentCompleteness) {
      throw StateError('AI_EMBEDDING_EVIDENCE_SOURCE_METADATA_MISMATCH');
    }
    if (!source.hasLocalBacklink ||
        source.localBacklink.isEmpty ||
        source.localBacklink == 'MISSING') {
      throw StateError('AI_EMBEDDING_EVIDENCE_SOURCE_BACKLINK_MISSING');
    }
    if (record.values.length != generation.dimension) {
      throw StateError('AI_EMBEDDING_EVIDENCE_VECTOR_DIMENSION_MISMATCH');
    }
    if (record.values.isEmpty) {
      throw StateError('AI_EMBEDDING_EVIDENCE_VECTOR_MISSING');
    }
    if (record.values.any((value) => !value.isFinite)) {
      throw StateError('AI_EMBEDDING_EVIDENCE_VECTOR_NON_FINITE');
    }
  }

  static _SourceLocator _resolveLocator(AiEmbeddingSourceDocument source) {
    final assetId = source.assetId;
    if (assetId != null && assetId.isNotEmpty) {
      if (source.sourceKey == 'guji' ||
          source.chapterPath != null ||
          source.localBacklink != assetId ||
          source.sourceId != '${source.sourceKey}:$assetId') {
        throw StateError('AI_EMBEDDING_EVIDENCE_ASSET_BACKLINK_INVALID');
      }
      return const _SourceLocator();
    }

    if (source.sourceKey != 'guji') {
      throw StateError('AI_EMBEDDING_EVIDENCE_SOURCE_LOCATOR_UNSUPPORTED');
    }
    final chapter = source.chapterPath;
    final match = chapter == null
        ? null
        : RegExp(r'^([a-z0-9_-]+)#chapter=([0-9]+)$').firstMatch(chapter);
    if (match == null) {
      throw StateError('AI_EMBEDDING_EVIDENCE_GUIJI_CHAPTER_PATH_INVALID');
    }
    final bookId = match.group(1)!;
    final chapterIndex = int.tryParse(match.group(2)!);
    if (chapterIndex == null ||
        source.sourceId != 'guji:$bookId:$chapterIndex' ||
        source.localBacklink != 'guji:$bookId#chapter:$chapterIndex') {
      throw StateError('AI_EMBEDDING_EVIDENCE_GUIJI_BACKLINK_INVALID');
    }
    return _SourceLocator(bookId: bookId, chapterIndex: chapterIndex);
  }

  static bool _sameVectorRecord(
    AiEmbeddingVectorRecord left,
    AiEmbeddingVectorRecord right,
  ) {
    if (left.sourceId != right.sourceId ||
        left.sourceVersion != right.sourceVersion ||
        left.materialKind != right.materialKind ||
        left.title != right.title ||
        left.sourceKey != right.sourceKey ||
        left.sourceLabel != right.sourceLabel ||
        left.assetId != right.assetId ||
        left.chapterPath != right.chapterPath ||
        left.localBacklink != right.localBacklink ||
        left.hasLocalBacklink != right.hasLocalBacklink ||
        left.contentCompleteness != right.contentCompleteness ||
        left.chunkId != right.chunkId ||
        left.contentHash != right.contentHash ||
        left.values.length != right.values.length) {
      return false;
    }
    for (var index = 0; index < left.values.length; index++) {
      if (left.values[index] != right.values[index]) return false;
    }
    return true;
  }

  static CandidateEvidenceCompleteness _completeness(String value) {
    return switch (value) {
      'complete' => CandidateEvidenceCompleteness.complete,
      'truncated' => CandidateEvidenceCompleteness.truncated,
      _ => CandidateEvidenceCompleteness.unknown,
    };
  }

  static void _requireText(String value, String field) {
    if (value.trim().isEmpty || value != value.trim()) {
      throw ArgumentError.value(value, field, 'Must be non-empty and trimmed');
    }
  }
}

class _SourceLocator {
  const _SourceLocator({this.bookId, this.chapterIndex});

  final String? bookId;
  final int? chapterIndex;
}
