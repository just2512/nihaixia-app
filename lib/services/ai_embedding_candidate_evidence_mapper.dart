import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../models/ai_embedding_chunk_identity.dart';
import '../models/ai_embedding_index_generation.dart';
import '../models/ai_evidence.dart';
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
    required String currentSourceSnapshotHash,
  }) {
    _requireText(requestId, 'requestId');
    _requireText(originalQuery, 'originalQuery');
    _requireText(queryId, 'queryId');
    _requireText(embeddingQuery, 'embeddingQuery');

    final generation = snapshot.generation;
    if (generation.status != AiEmbeddingIndexGenerationStatus.active) {
      throw StateError('AI_EMBEDDING_EVIDENCE_GENERATION_NOT_ACTIVE');
    }
    if (!_manifestKeyMatchesGeneration(manifest.key, generation)) {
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
    // The caller already hashed the freshly loaded current sources once. Reuse
    // that verified hash instead of re-hashing the whole inventory per hit.
    if (currentSourceSnapshotHash != generation.sourceSnapshotHash) {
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

/// Cache identity for one query-side chunk manifest.
///
/// A manifest is reusable only for the exact generation, source snapshot,
/// model space, tokenizer, chunking version, token budget and index schema
/// that produced it. [maxInputTokens] belongs to the resolved query model and
/// is not part of the persisted [AiEmbeddingIndexGeneration] contract, so it
/// is carried here instead of adding a generation column.
class AiEmbeddingChunkManifestKey {
  const AiEmbeddingChunkManifestKey({
    required this.generationId,
    required this.sourceSnapshotHash,
    required this.modelConfigId,
    required this.modelFingerprint,
    required this.dimension,
    required this.normalization,
    required this.tokenizerId,
    required this.tokenizerRevision,
    required this.chunkingVersion,
    required this.maxInputTokens,
    required this.indexSchemaVersion,
  });

  final String generationId;
  final String sourceSnapshotHash;
  final String modelConfigId;
  final String modelFingerprint;
  final int dimension;
  final AiEmbeddingNormalization normalization;
  final String tokenizerId;
  final String tokenizerRevision;
  final String chunkingVersion;
  final int maxInputTokens;
  final int indexSchemaVersion;

  @override
  bool operator ==(Object other) {
    return other is AiEmbeddingChunkManifestKey &&
        other.generationId == generationId &&
        other.sourceSnapshotHash == sourceSnapshotHash &&
        other.modelConfigId == modelConfigId &&
        other.modelFingerprint == modelFingerprint &&
        other.dimension == dimension &&
        other.normalization == normalization &&
        other.tokenizerId == tokenizerId &&
        other.tokenizerRevision == tokenizerRevision &&
        other.chunkingVersion == chunkingVersion &&
        other.maxInputTokens == maxInputTokens &&
        other.indexSchemaVersion == indexSchemaVersion;
  }

  @override
  int get hashCode => Object.hash(
        generationId,
        sourceSnapshotHash,
        modelConfigId,
        modelFingerprint,
        dimension,
        normalization,
        tokenizerId,
        tokenizerRevision,
        chunkingVersion,
        maxInputTokens,
        indexSchemaVersion,
      );

  @override
  String toString() => 'AiEmbeddingChunkManifestKey('
      'generationId: $generationId, '
      'sourceSnapshotHash: $sourceSnapshotHash, '
      'modelConfigId: $modelConfigId, '
      'modelFingerprint: $modelFingerprint, '
      'dimension: $dimension, '
      'normalization: ${normalization.name}, '
      'tokenizerId: $tokenizerId, '
      'tokenizerRevision: $tokenizerRevision, '
      'chunkingVersion: $chunkingVersion, '
      'maxInputTokens: $maxInputTokens, '
      'indexSchemaVersion: $indexSchemaVersion)';
}

/// Lightweight descriptor for one current chunk.
///
/// It never stores the chunk text. Content is re-sliced from the freshly
/// loaded current source only for ranked candidates.
class AiEmbeddingChunkManifestEntry {
  const AiEmbeddingChunkManifestEntry({
    required this.chunkId,
    required this.sourceId,
    required this.ordinal,
    required this.startCodeUnit,
    required this.endCodeUnit,
    required this.contentHash,
    this.tokenCount,
  });

  final String chunkId;
  final String sourceId;
  final int ordinal;
  final int startCodeUnit;
  final int endCodeUnit;
  final String contentHash;

  /// Exact token count enforced while chunking. Null when the manifest was
  /// reconstructed from a persisted generation: the count was enforced when
  /// the generation was built and is not persisted per chunk.
  final int? tokenCount;

  @override
  String toString() => 'AiEmbeddingChunkManifestEntry('
      'chunkId: $chunkId, '
      'sourceId: $sourceId, '
      'ordinal: $ordinal, '
      'startCodeUnit: $startCodeUnit, '
      'endCodeUnit: $endCodeUnit, '
      'contentHash: $contentHash, '
      'tokenCount: $tokenCount)';
}

/// Fully validated, text-free description of the current source chunks.
///
/// The manifest keeps only per-chunk descriptors (stable identity, source
/// offsets, content hash, token count). Source text is never copied into the
/// cache; ranked candidates are sliced from the freshly loaded current source
/// and revalidated against their stored records.
class AiEmbeddingChunkManifest {
  AiEmbeddingChunkManifest._({
    required this.key,
    required List<AiEmbeddingChunkManifestEntry> entries,
  })  : entries = List.unmodifiable(entries),
        _entriesByChunkId = {
          for (final entry in entries) entry.chunkId: entry,
        };

  /// Process-level single slot shared by the index builder (writer) and the
  /// first query after that build (reader). A reader must match the complete
  /// [AiEmbeddingChunkManifestKey]; a different identity never reuses it.
  static AiEmbeddingChunkManifest? _publishedForQuery;

  /// Publishes the exact manifest computed while building an index generation.
  ///
  /// This is an in-memory optimization only: the manifest was produced from
  /// the same sources, tokenizer, chunker and budget identity as the
  /// generation, so reusing it avoids recounting every document token on the
  /// first query in this process.
  static void publishForQuery(AiEmbeddingChunkManifest manifest) {
    _publishedForQuery = manifest;
  }

  /// Returns the published manifest only for the exact [key].
  static AiEmbeddingChunkManifest? publishedForQuery(
    AiEmbeddingChunkManifestKey key,
  ) {
    final published = _publishedForQuery;
    if (published == null || published.key != key) return null;
    return published;
  }

  @visibleForTesting
  static AiEmbeddingChunkManifest? get debugPublishedForQuery =>
      _publishedForQuery;

  @visibleForTesting
  static void debugResetPublishedForQuery() {
    _publishedForQuery = null;
  }

  /// Builds and fully validates a manifest from token-bounded current chunks.
  ///
  /// Chunk identity, source slice, content hash and duplicate chunk IDs are
  /// validated once here with the same rejection codes the evidence mapper
  /// uses, so cache hits do not rescan every chunk. [currentSourceSnapshotHash]
  /// is the hash the caller already computed for the freshly loaded sources;
  /// it is compared with the generation instead of hashing sources again.
  factory AiEmbeddingChunkManifest.build({
    required AiEmbeddingChunkManifestKey key,
    required AiEmbeddingIndexGeneration generation,
    required String currentSourceSnapshotHash,
    required List<AiEmbeddingTokenBoundedChunk> boundedChunks,
  }) {
    final entries = <AiEmbeddingChunkManifestEntry>[];
    final sourcesById = <String, AiEmbeddingSourceDocument>{};
    final seenChunkIds = <String>{};
    for (final bounded in boundedChunks) {
      final chunk = bounded.chunk;
      validateAiEmbeddingTextChunk(chunk, generation.chunkingVersion);
      final source = chunk.source;
      final previousSource = sourcesById[source.sourceId];
      if (previousSource != null &&
          previousSource.sourceSnapshotHash != source.sourceSnapshotHash) {
        throw StateError('AI_EMBEDDING_EVIDENCE_DUPLICATE_SOURCE_SNAPSHOT');
      }
      sourcesById[source.sourceId] = source;
      if (!seenChunkIds.add(chunk.chunkId)) {
        throw StateError('AI_EMBEDDING_EVIDENCE_DUPLICATE_CURRENT_CHUNK_ID');
      }
      entries.add(
        AiEmbeddingChunkManifestEntry(
          chunkId: chunk.chunkId,
          sourceId: source.sourceId,
          ordinal: chunk.identity.ordinal,
          startCodeUnit: chunk.startCodeUnit,
          endCodeUnit: chunk.endCodeUnit,
          contentHash: chunk.contentHash,
          tokenCount: bounded.tokenCount,
        ),
      );
    }
    if (entries.isEmpty) {
      throw StateError('AI_EMBEDDING_EVIDENCE_CURRENT_SOURCES_EMPTY');
    }
    if (currentSourceSnapshotHash != generation.sourceSnapshotHash) {
      throw StateError('AI_EMBEDDING_EVIDENCE_SOURCE_SNAPSHOT_STALE');
    }
    if (!_manifestKeyMatchesGeneration(key, generation)) {
      throw StateError('AI_EMBEDDING_EVIDENCE_CHUNK_MANIFEST_STALE');
    }
    return AiEmbeddingChunkManifest._(key: key, entries: entries);
  }

  /// Builds a manifest from chunks whose token-bounded segmentation was
  /// reconstructed and verified against the persisted ACTIVE generation.
  ///
  /// Every chunk goes through the same identity, source-slice and content-hash
  /// validation as [build]. The persisted generation does not store per-chunk
  /// token counts, so [AiEmbeddingChunkManifestEntry.tokenCount] stays null.
  factory AiEmbeddingChunkManifest.fromVerifiedChunks({
    required AiEmbeddingChunkManifestKey key,
    required AiEmbeddingIndexGeneration generation,
    required String currentSourceSnapshotHash,
    required List<AiEmbeddingTextChunk> chunks,
  }) {
    final entries = <AiEmbeddingChunkManifestEntry>[];
    final sourcesById = <String, AiEmbeddingSourceDocument>{};
    final seenChunkIds = <String>{};
    for (final chunk in chunks) {
      validateAiEmbeddingTextChunk(chunk, generation.chunkingVersion);
      final source = chunk.source;
      final previousSource = sourcesById[source.sourceId];
      if (previousSource != null &&
          previousSource.sourceSnapshotHash != source.sourceSnapshotHash) {
        throw StateError('AI_EMBEDDING_EVIDENCE_DUPLICATE_SOURCE_SNAPSHOT');
      }
      sourcesById[source.sourceId] = source;
      if (!seenChunkIds.add(chunk.chunkId)) {
        throw StateError('AI_EMBEDDING_EVIDENCE_DUPLICATE_CURRENT_CHUNK_ID');
      }
      entries.add(
        AiEmbeddingChunkManifestEntry(
          chunkId: chunk.chunkId,
          sourceId: source.sourceId,
          ordinal: chunk.identity.ordinal,
          startCodeUnit: chunk.startCodeUnit,
          endCodeUnit: chunk.endCodeUnit,
          contentHash: chunk.contentHash,
        ),
      );
    }
    if (entries.isEmpty) {
      throw StateError('AI_EMBEDDING_EVIDENCE_CURRENT_SOURCES_EMPTY');
    }
    if (currentSourceSnapshotHash != generation.sourceSnapshotHash) {
      throw StateError('AI_EMBEDDING_EVIDENCE_SOURCE_SNAPSHOT_STALE');
    }
    if (!_manifestKeyMatchesGeneration(key, generation)) {
      throw StateError('AI_EMBEDDING_EVIDENCE_CHUNK_MANIFEST_STALE');
    }
    return AiEmbeddingChunkManifest._(key: key, entries: entries);
  }

  final AiEmbeddingChunkManifestKey key;
  final List<AiEmbeddingChunkManifestEntry> entries;
  final Map<String, AiEmbeddingChunkManifestEntry> _entriesByChunkId;

  AiEmbeddingChunkManifestEntry? entryFor(String chunkId) =>
      _entriesByChunkId[chunkId];

  /// Rebuilds one chunk from its manifest descriptor and the current source,
  /// then revalidates slice, content hash and stable chunk identity.
  AiEmbeddingTextChunk restoreChunk({
    required AiEmbeddingChunkManifestEntry entry,
    required AiEmbeddingSourceDocument source,
  }) {
    if (entry.sourceId != source.sourceId) {
      throw StateError('AI_EMBEDDING_EVIDENCE_CHUNK_SOURCE_IDENTITY_MISMATCH');
    }
    if (entry.startCodeUnit < 0 ||
        entry.endCodeUnit <= entry.startCodeUnit ||
        entry.endCodeUnit > source.content.length) {
      throw StateError('AI_EMBEDDING_EVIDENCE_CHUNK_SOURCE_SLICE_MISMATCH');
    }
    final content =
        source.content.substring(entry.startCodeUnit, entry.endCodeUnit);
    if (content.trim().isEmpty) {
      throw StateError('AI_EMBEDDING_EVIDENCE_CHUNK_SOURCE_SLICE_MISMATCH');
    }
    final identity = AiEmbeddingChunkIdentity.create(
      sourceId: source.sourceId,
      sourceSnapshotHash: source.sourceSnapshotHash,
      chunkingVersion: key.chunkingVersion,
      ordinal: entry.ordinal,
      content: content,
    );
    if (identity.contentHash != entry.contentHash) {
      throw StateError('AI_EMBEDDING_EVIDENCE_CHUNK_CONTENT_HASH_MISMATCH');
    }
    if (identity.chunkId != entry.chunkId) {
      throw StateError('AI_EMBEDDING_EVIDENCE_CHUNK_IDENTITY_INVALID');
    }
    return AiEmbeddingTextChunk(
      identity: identity,
      source: source,
      content: content,
      startCodeUnit: entry.startCodeUnit,
      endCodeUnit: entry.endCodeUnit,
    );
  }

  @override
  String toString() => 'AiEmbeddingChunkManifest(key: $key, entries: $entries)';
}

/// True only when the manifest key matches every identity field that the
/// persisted generation carries. `maxInputTokens` is intentionally absent:
/// it belongs to the resolved query model, not the generation contract.
bool _manifestKeyMatchesGeneration(
  AiEmbeddingChunkManifestKey key,
  AiEmbeddingIndexGeneration generation,
) {
  return key.generationId == generation.generationId &&
      key.sourceSnapshotHash == generation.sourceSnapshotHash &&
      key.modelConfigId == generation.modelConfigId &&
      key.modelFingerprint == generation.modelFingerprint &&
      key.dimension == generation.dimension &&
      key.normalization == generation.normalization &&
      key.tokenizerId == generation.tokenizerId &&
      key.tokenizerRevision == generation.tokenizerRevision &&
      key.chunkingVersion == generation.chunkingVersion &&
      key.indexSchemaVersion == generation.indexSchemaVersion;
}

/// Validates one chunk against its source and stable identity contract.
///
/// The manifest builder runs this over every chunk once per cache identity so
/// cache hits do not rescan all chunks. The per-request chunk-list mapper path
/// uses the same validation.
void validateAiEmbeddingTextChunk(
  AiEmbeddingTextChunk chunk,
  String expectedChunkingVersion,
) {
  final source = chunk.source;
  final identity = chunk.identity;
  if (identity.sourceId != source.sourceId ||
      identity.sourceSnapshotHash != source.sourceSnapshotHash) {
    throw StateError('AI_EMBEDDING_EVIDENCE_CHUNK_SOURCE_IDENTITY_MISMATCH');
  }
  if (identity.chunkingVersion != expectedChunkingVersion) {
    throw StateError('AI_EMBEDDING_EVIDENCE_CHUNKING_VERSION_MISMATCH');
  }
  if (chunk.content.trim().isEmpty ||
      chunk.startCodeUnit < 0 ||
      chunk.endCodeUnit <= chunk.startCodeUnit ||
      chunk.endCodeUnit > source.content.length ||
      source.content.substring(chunk.startCodeUnit, chunk.endCodeUnit) !=
          chunk.content) {
    throw StateError('AI_EMBEDDING_EVIDENCE_CHUNK_SOURCE_SLICE_MISMATCH');
  }
  final expectedContentHash =
      sha256.convert(utf8.encode(chunk.content)).toString();
  if (expectedContentHash != identity.contentHash) {
    throw StateError('AI_EMBEDDING_EVIDENCE_CHUNK_CONTENT_HASH_MISMATCH');
  }
  final recomputedIdentity = AiEmbeddingChunkIdentity.create(
    sourceId: source.sourceId,
    sourceSnapshotHash: source.sourceSnapshotHash,
    chunkingVersion: identity.chunkingVersion,
    ordinal: identity.ordinal,
    content: chunk.content,
  );
  if (recomputedIdentity.chunkId != identity.chunkId) {
    throw StateError('AI_EMBEDDING_EVIDENCE_CHUNK_IDENTITY_INVALID');
  }
}
