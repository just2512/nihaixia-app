import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../models/ai_embedding_chunk_identity.dart';
import '../models/ai_embedding_index_generation.dart';
import 'ai_embedding_chunker.dart';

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
    required this.tokenCount,
  });

  final String chunkId;
  final String sourceId;
  final int ordinal;
  final int startCodeUnit;
  final int endCodeUnit;
  final String contentHash;
  final int tokenCount;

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

  /// Builds and fully validates a manifest from token-bounded current chunks.
  ///
  /// Chunk identity, source slice, content hash, duplicate chunk IDs and the
  /// source snapshot hash are validated once here with the same rejection
  /// codes the evidence mapper uses, so cache hits do not rescan every chunk.
  factory AiEmbeddingChunkManifest.build({
    required AiEmbeddingChunkManifestKey key,
    required AiEmbeddingIndexGeneration generation,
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
    final currentSnapshotHash = computeAiEmbeddingSourceSnapshotHash(
      sourcesById.values.toList(growable: false),
    );
    if (currentSnapshotHash != generation.sourceSnapshotHash) {
      throw StateError('AI_EMBEDDING_EVIDENCE_SOURCE_SNAPSHOT_STALE');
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
