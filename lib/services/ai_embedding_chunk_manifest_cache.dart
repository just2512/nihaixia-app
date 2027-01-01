import 'package:flutter/foundation.dart' show visibleForTesting;

import '../models/ai_embedding_index_generation.dart';
import 'ai_embedding_chunker.dart';

/// Complete identity of one verified query-side chunk manifest.
///
/// It mirrors every field of the ACTIVE generation that can change the chunk
/// boundaries, chunk identities or exact tokenizer counts, plus the current
/// model input budget. Any mismatch must discard the cached manifest instead
/// of reusing it.
class AiEmbeddingChunkManifestIdentity {
  const AiEmbeddingChunkManifestIdentity({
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

  factory AiEmbeddingChunkManifestIdentity.fromGeneration({
    required AiEmbeddingIndexGeneration generation,
    required int maxInputTokens,
  }) {
    final tokenizerId = generation.tokenizerId;
    final tokenizerRevision = generation.tokenizerRevision;
    if (tokenizerId == null ||
        tokenizerRevision == null ||
        maxInputTokens <= 0) {
      throw StateError('AI_EMBEDDING_CHUNK_MANIFEST_IDENTITY_INCOMPLETE');
    }
    return AiEmbeddingChunkManifestIdentity(
      generationId: generation.generationId,
      sourceSnapshotHash: generation.sourceSnapshotHash,
      modelConfigId: generation.modelConfigId,
      modelFingerprint: generation.modelFingerprint,
      dimension: generation.dimension,
      normalization: generation.normalization,
      tokenizerId: tokenizerId,
      tokenizerRevision: tokenizerRevision,
      chunkingVersion: generation.chunkingVersion,
      maxInputTokens: maxInputTokens,
      indexSchemaVersion: generation.indexSchemaVersion,
    );
  }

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

  bool matches(AiEmbeddingChunkManifestIdentity other) =>
      generationId == other.generationId &&
      sourceSnapshotHash == other.sourceSnapshotHash &&
      modelConfigId == other.modelConfigId &&
      modelFingerprint == other.modelFingerprint &&
      dimension == other.dimension &&
      normalization == other.normalization &&
      tokenizerId == other.tokenizerId &&
      tokenizerRevision == other.tokenizerRevision &&
      chunkingVersion == other.chunkingVersion &&
      maxInputTokens == other.maxInputTokens &&
      indexSchemaVersion == other.indexSchemaVersion;
}

/// Immutable chunking result tied to one ACTIVE generation identity.
///
/// The manifest holds references to the exact [AiEmbeddingSourceDocument] and
/// [AiEmbeddingTextChunk] instances produced for the generation; it never
/// copies source text or duplicates chunks. [tokenCounts] are the exact
/// document-prefixed tokenizer counts computed while chunking, aligned with
/// [chunks].
class AiEmbeddingChunkManifest {
  AiEmbeddingChunkManifest({
    required this.identity,
    required List<AiEmbeddingSourceDocument> sources,
    required List<AiEmbeddingTextChunk> chunks,
    required List<int> tokenCounts,
  }) : sources = List<AiEmbeddingSourceDocument>.unmodifiable(sources),
       chunks = List<AiEmbeddingTextChunk>.unmodifiable(chunks),
       tokenCounts = List<int>.unmodifiable(tokenCounts) {
    if (this.sources.isEmpty || this.chunks.isEmpty) {
      throw StateError('AI_EMBEDDING_CHUNK_MANIFEST_EMPTY');
    }
    if (this.chunks.length != this.tokenCounts.length) {
      throw ArgumentError(
        'AI_EMBEDDING_CHUNK_MANIFEST_TOKEN_COUNT_LENGTH_MISMATCH',
      );
    }
    final sourceSnapshotHashes = <String>{
      for (final source in this.sources) source.sourceSnapshotHash,
    };
    for (final chunk in this.chunks) {
      if (chunk.identity.sourceId != chunk.source.sourceId ||
          !sourceSnapshotHashes.contains(chunk.identity.sourceSnapshotHash) ||
          chunk.identity.chunkingVersion != identity.chunkingVersion) {
        throw StateError('AI_EMBEDDING_CHUNK_MANIFEST_IDENTITY_MISMATCH');
      }
    }
    for (final count in this.tokenCounts) {
      if (count <= 0) {
        throw StateError('AI_EMBEDDING_CHUNK_MANIFEST_TOKEN_COUNT_INVALID');
      }
    }
  }

  final AiEmbeddingChunkManifestIdentity identity;
  final List<AiEmbeddingSourceDocument> sources;
  final List<AiEmbeddingTextChunk> chunks;
  final List<int> tokenCounts;
}

/// Process-bounded single-slot cache for verified chunk manifests.
///
/// Production composition shares [shared] so the process retains at most one
/// valid generation manifest (the newest stored one replaces the previous).
/// A mismatched lookup immediately drops the stale entry: callers must
/// recompute or fail closed, never reuse an obsolete manifest.
class AiEmbeddingChunkManifestCache {
  AiEmbeddingChunkManifestCache();

  static final AiEmbeddingChunkManifestCache shared =
      AiEmbeddingChunkManifestCache();

  AiEmbeddingChunkManifest? _manifest;
  int _buildCount = 0;
  int _hitCount = 0;
  int _missCount = 0;
  int _evictionCount = 0;
  int _invalidationCount = 0;

  AiEmbeddingChunkManifest? get manifest => _manifest;

  /// Number of manifests stored (built and published by the index builder or
  /// reconstructed once by the query path).
  int get buildCount => _buildCount;

  int get hitCount => _hitCount;

  int get missCount => _missCount;

  /// Number of cached entries replaced because a lookup identity differed.
  int get evictionCount => _evictionCount;

  /// Number of cached entries explicitly dropped by a fail-closed check.
  int get invalidationCount => _invalidationCount;

  /// Returns the cached manifest only when its complete identity matches
  /// [identity]; otherwise the stale entry is evicted immediately.
  AiEmbeddingChunkManifest? matching(
    AiEmbeddingChunkManifestIdentity identity,
  ) {
    final current = _manifest;
    if (current == null) {
      _missCount++;
      return null;
    }
    if (current.identity.matches(identity)) {
      _hitCount++;
      return current;
    }
    _manifest = null;
    _evictionCount++;
    _missCount++;
    return null;
  }

  void store(AiEmbeddingChunkManifest manifest) {
    if (_manifest != null) _evictionCount++;
    _manifest = manifest;
    _buildCount++;
  }

  void invalidate() {
    if (_manifest == null) return;
    _manifest = null;
    _invalidationCount++;
  }

  @visibleForTesting
  void debugResetForTest() {
    _manifest = null;
    _buildCount = 0;
    _hitCount = 0;
    _missCount = 0;
    _evictionCount = 0;
    _invalidationCount = 0;
  }
}
