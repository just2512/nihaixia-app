import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Stable identity for one already-segmented source chunk.
///
/// Chunk identity is independent of any embedding model. Model fingerprint,
/// vector dimension, normalization and active-generation state belong to the
/// IndexGeneration that stores the vector, not to this source-content key.
class AiEmbeddingChunkIdentity {
  const AiEmbeddingChunkIdentity._({
    required this.chunkId,
    required this.contentHash,
    required this.sourceId,
    required this.sourceSnapshotHash,
    required this.chunkingVersion,
    required this.ordinal,
  });

  static const int schemaVersion = 1;
  static const String idPrefix = 'aichunk:v1:';
  static final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');

  final String chunkId;
  final String contentHash;
  final String sourceId;
  final String sourceSnapshotHash;
  final String chunkingVersion;
  final int ordinal;

  /// Creates a deterministic key from the exact UTF-8 chunk content and its
  /// source snapshot contract. This method does not split, trim or normalize
  /// [content]; callers own segmentation and chunkingVersion semantics.
  factory AiEmbeddingChunkIdentity.create({
    required String sourceId,
    required String sourceSnapshotHash,
    required String chunkingVersion,
    required int ordinal,
    required String content,
  }) {
    _requireOpaqueValue(sourceId, 'AI_EMBEDDING_CHUNK_SOURCE_ID_INVALID');
    _requireOpaqueValue(
      chunkingVersion,
      'AI_EMBEDDING_CHUNKING_VERSION_INVALID',
    );
    if (!_sha256Pattern.hasMatch(sourceSnapshotHash)) {
      throw ArgumentError('AI_EMBEDDING_SOURCE_SNAPSHOT_HASH_INVALID');
    }
    if (ordinal < 0) {
      throw ArgumentError('AI_EMBEDDING_CHUNK_ORDINAL_INVALID');
    }
    if (content.trim().isEmpty) {
      throw ArgumentError('AI_EMBEDDING_CHUNK_CONTENT_EMPTY');
    }

    final contentHash = sha256.convert(utf8.encode(content)).toString();
    final identityPayload = jsonEncode([
      schemaVersion,
      sourceId,
      sourceSnapshotHash,
      chunkingVersion,
      ordinal,
      contentHash,
    ]);
    final identityHash =
        sha256.convert(utf8.encode(identityPayload)).toString();

    return AiEmbeddingChunkIdentity._(
      chunkId: '$idPrefix$identityHash',
      contentHash: contentHash,
      sourceId: sourceId,
      sourceSnapshotHash: sourceSnapshotHash,
      chunkingVersion: chunkingVersion,
      ordinal: ordinal,
    );
  }

  static void _requireOpaqueValue(String value, String errorCode) {
    if (value.isEmpty || value.trim().isEmpty || value != value.trim()) {
      throw ArgumentError(errorCode);
    }
  }
}
