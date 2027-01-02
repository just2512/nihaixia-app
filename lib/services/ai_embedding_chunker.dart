import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../models/ai_embedding_chunk_identity.dart';
import 'ai_vector_index_store.dart';

/// A stable local source snapshot supplied by an existing App-owned reader.
/// The snapshot hash covers every identity and source-projection field.
class AiEmbeddingSourceDocument {
  AiEmbeddingSourceDocument._({
    required this.sourceId,
    required this.sourceVersion,
    required this.sourceSnapshotHash,
    required this.materialKind,
    required this.title,
    required this.sourceKey,
    required this.sourceLabel,
    required this.localBacklink,
    required this.hasLocalBacklink,
    required this.contentCompleteness,
    required this.content,
    this.assetId,
    this.chapterPath,
  });

  factory AiEmbeddingSourceDocument.create({
    required String sourceId,
    required String sourceVersion,
    required String materialKind,
    required String title,
    required String sourceKey,
    required String sourceLabel,
    required String localBacklink,
    required bool hasLocalBacklink,
    required String contentCompleteness,
    required String content,
    String? assetId,
    String? chapterPath,
  }) {
    _requireCanonicalText(sourceId, 'sourceId');
    _requireCanonicalText(sourceVersion, 'sourceVersion');
    _requireCanonicalText(materialKind, 'materialKind');
    _requireCanonicalText(title, 'title');
    _requireCanonicalText(sourceKey, 'sourceKey');
    _requireCanonicalText(sourceLabel, 'sourceLabel');
    _requireCanonicalText(localBacklink, 'localBacklink');
    if (assetId != null) _requireCanonicalText(assetId, 'assetId');
    if (chapterPath != null) _requireCanonicalText(chapterPath, 'chapterPath');
    if (hasLocalBacklink && localBacklink == 'MISSING') {
      throw ArgumentError.value(
        localBacklink,
        'localBacklink',
        'A present local backlink must be resolvable',
      );
    }
    if (!const {'complete', 'truncated', 'unknown'}
        .contains(contentCompleteness)) {
      throw ArgumentError.value(
        contentCompleteness,
        'contentCompleteness',
        'Unsupported source completeness state',
      );
    }
    if (content.trim().isEmpty) {
      throw ArgumentError.value(content, 'content', 'Source text must not be blank');
    }

    final snapshotPayload = <Object?>[
      1,
      sourceId,
      sourceVersion,
      materialKind,
      title,
      sourceKey,
      sourceLabel,
      assetId,
      chapterPath,
      localBacklink,
      hasLocalBacklink,
      contentCompleteness,
      content,
    ];
    final snapshotHash =
        sha256.convert(utf8.encode(jsonEncode(snapshotPayload))).toString();

    return AiEmbeddingSourceDocument._(
      sourceId: sourceId,
      sourceVersion: sourceVersion,
      sourceSnapshotHash: snapshotHash,
      materialKind: materialKind,
      title: title,
      sourceKey: sourceKey,
      sourceLabel: sourceLabel,
      localBacklink: localBacklink,
      hasLocalBacklink: hasLocalBacklink,
      contentCompleteness: contentCompleteness,
      content: content,
      assetId: assetId,
      chapterPath: chapterPath,
    );
  }

  final String sourceId;
  final String sourceVersion;
  final String sourceSnapshotHash;
  final String materialKind;
  final String title;
  final String sourceKey;
  final String sourceLabel;
  final String localBacklink;
  final bool hasLocalBacklink;
  final String contentCompleteness;
  final String? assetId;
  final String? chapterPath;

  /// Exact source text. It is not trimmed or normalized before chunking.
  final String content;

  static void _requireCanonicalText(String value, String field) {
    if (value.trim().isEmpty || value != value.trim()) {
      throw ArgumentError.value(
        value,
        field,
        'Must be non-empty and trimmed',
      );
    }
  }
}

/// Canonical versioned hash for the complete App-owned source inventory.
///
/// This identity contract is shared by generation construction and current-
/// source freshness validation. Enumeration order is canonicalized and
/// duplicate source IDs fail closed.
String computeAiEmbeddingSourceSnapshotHash(
  List<AiEmbeddingSourceDocument> sources,
) {
  final orderedSources = List<AiEmbeddingSourceDocument>.of(sources)
    ..sort((left, right) => left.sourceId.compareTo(right.sourceId));
  final seenSourceIds = <String>{};
  for (final source in orderedSources) {
    if (!seenSourceIds.add(source.sourceId)) {
      throw StateError('AI_EMBEDDING_SOURCE_SNAPSHOT_DUPLICATE_SOURCE_ID');
    }
  }
  final manifest = <Object?>[
    1,
    for (final source in orderedSources)
      [
        source.sourceId,
        source.sourceVersion,
        source.sourceSnapshotHash,
      ],
  ];
  return sha256.convert(utf8.encode(jsonEncode(manifest))).toString();
}

/// One exact contiguous slice. Offsets are Dart UTF-16 code-unit offsets.
class AiEmbeddingTextChunk {
  const AiEmbeddingTextChunk({
    required this.identity,
    required this.source,
    required this.content,
    required this.startCodeUnit,
    required this.endCodeUnit,
  });

  final AiEmbeddingChunkIdentity identity;
  final AiEmbeddingSourceDocument source;
  final String content;
  final int startCodeUnit;
  final int endCodeUnit;

  String get chunkId => identity.chunkId;
  String get contentHash => identity.contentHash;

  /// Maps the source projection and stable chunk identity to the existing
  /// VectorIndexStore contract. The caller supplies the already computed vector.
  AiEmbeddingVectorRecord toVectorRecord(List<double> values) =>
      AiEmbeddingVectorRecord(
        sourceId: source.sourceId,
        sourceVersion: source.sourceVersion,
        materialKind: source.materialKind,
        title: source.title,
        sourceKey: source.sourceKey,
        sourceLabel: source.sourceLabel,
        assetId: source.assetId,
        chapterPath: source.chapterPath,
        localBacklink: source.localBacklink,
        hasLocalBacklink: source.hasLocalBacklink,
        contentCompleteness: source.contentCompleteness,
        chunkId: chunkId,
        contentHash: contentHash,
        values: values,
      );
}

class AiEmbeddingTokenBoundedChunk {
  const AiEmbeddingTokenBoundedChunk({
    required this.chunk,
    required this.tokenCount,
  });

  final AiEmbeddingTextChunk chunk;
  final int tokenCount;
}

/// Deterministic, tokenizer-independent segmentation for Stage 7.
///
/// The size unit is UTF-16 code units, not tokens or Unicode graphemes.
/// Newline and sentence punctuation boundaries are preferred in the latter
/// half of a chunk; otherwise a hard boundary is used without splitting a
/// surrogate pair or CRLF sequence. No overlap or normalization is applied.
class AiEmbeddingChunker {
  const AiEmbeddingChunker({
    this.maxCodeUnits = 1200,
    this.chunkingVersion = defaultChunkingVersion,
  });

  static const String defaultChunkingVersion = 'token-budget-v2';

  final int maxCodeUnits;
  final String chunkingVersion;

  List<AiEmbeddingTextChunk> chunk(AiEmbeddingSourceDocument source) {
    if (maxCodeUnits < 2) {
      throw ArgumentError.value(
        maxCodeUnits,
        'maxCodeUnits',
        'Must be at least 2 to preserve UTF-16 surrogate pairs',
      );
    }
    if (chunkingVersion.trim().isEmpty ||
        chunkingVersion != chunkingVersion.trim()) {
      throw ArgumentError.value(
        chunkingVersion,
        'chunkingVersion',
        'Must be non-empty and trimmed',
      );
    }

    final result = <AiEmbeddingTextChunk>[];
    var start = 0;
    while (start < source.content.length) {
      final end = _nextBoundary(source.content, start);
      if (end <= start) {
        throw StateError('AI_EMBEDDING_CHUNK_BOUNDARY_INVALID');
      }
      final text = source.content.substring(start, end);
      if (text.trim().isEmpty) {
        throw StateError('AI_EMBEDDING_CHUNK_WHITESPACE_ONLY_SEGMENT');
      }
      final identity = AiEmbeddingChunkIdentity.create(
        sourceId: source.sourceId,
        sourceSnapshotHash: source.sourceSnapshotHash,
        chunkingVersion: chunkingVersion,
        ordinal: result.length,
        content: text,
      );
      result.add(
        AiEmbeddingTextChunk(
          identity: identity,
          source: source,
          content: text,
          startCodeUnit: start,
          endCodeUnit: end,
        ),
      );
      start = end;
    }
    return List.unmodifiable(result);
  }

  Future<List<AiEmbeddingTokenBoundedChunk>> chunkWithinTokenBudget({
    required AiEmbeddingSourceDocument source,
    required int maxInputTokens,
    required Future<int> Function(String text) countTokens,
    String tokenCountUnknownErrorCode = 'AI_EMBEDDING_BUILD_TOKEN_COUNT_UNKNOWN',
    String inputLimitExceededErrorCode = 'AI_EMBEDDING_BUILD_INPUT_LIMIT_EXCEEDED',
  }) async {
    if (maxInputTokens <= 0) {
      throw ArgumentError.value(maxInputTokens, 'maxInputTokens');
    }
    final result = <AiEmbeddingTokenBoundedChunk>[];

    Future<void> append(String content, int start, int end) async {
      final count = await countTokens(content);
      if (count <= 0) throw StateError(tokenCountUnknownErrorCode);
      if (count <= maxInputTokens) {
        final identity = AiEmbeddingChunkIdentity.create(
          sourceId: source.sourceId,
          sourceSnapshotHash: source.sourceSnapshotHash,
          chunkingVersion: chunkingVersion,
          ordinal: result.length,
          content: content,
        );
        result.add(AiEmbeddingTokenBoundedChunk(
          chunk: AiEmbeddingTextChunk(
            identity: identity,
            source: source,
            content: content,
            startCodeUnit: start,
            endCodeUnit: end,
          ),
          tokenCount: count,
        ));
        return;
      }
      final boundary = _tokenSafeSplitBoundary(content);
      if (boundary == null) throw StateError(inputLimitExceededErrorCode);
      await append(content.substring(0, boundary), start, start + boundary);
      await append(content.substring(boundary), start + boundary, end);
    }

    for (final coarseChunk in chunk(source)) {
      await append(
        coarseChunk.content,
        coarseChunk.startCodeUnit,
        coarseChunk.endCodeUnit,
      );
    }
    return List.unmodifiable(result);
  }

  /// Reconstructs the exact token-bounded chunk segmentation that produced
  /// [persistedChunkHashes] (persisted `chunkId` -> `contentHash`) for
  /// [source] without calling a tokenizer again.
  ///
  /// The deterministic coarse chunker and its deterministic split boundary
  /// form a binary split tree. A slice is accepted as a leaf only when its
  /// recomputed stable identity matches the persisted record for the running
  /// ordinal and its content hash. Any missing, extra, reordered or mismatched
  /// persisted record makes this return null so callers fail closed and
  /// rebuild the manifest by token counting.
  List<AiEmbeddingTextChunk>? reconstructPersistedChunks({
    required AiEmbeddingSourceDocument source,
    required Map<String, String> persistedChunkHashes,
  }) {
    if (persistedChunkHashes.isEmpty) return null;
    final result = <AiEmbeddingTextChunk>[];
    final usedChunkIds = <String>{};
    var ordinal = 0;

    bool walk(String content, int start, int end) {
      if (start < 0 || end <= start || end > content.length) return false;
      final text = content.substring(start, end);
      if (text.trim().isEmpty) return false;
      final identity = AiEmbeddingChunkIdentity.create(
        sourceId: source.sourceId,
        sourceSnapshotHash: source.sourceSnapshotHash,
        chunkingVersion: chunkingVersion,
        ordinal: ordinal,
        content: text,
      );
      final persistedContentHash = persistedChunkHashes[identity.chunkId];
      if (persistedContentHash != null &&
          persistedContentHash == identity.contentHash &&
          usedChunkIds.add(identity.chunkId)) {
        result.add(AiEmbeddingTextChunk(
          identity: identity,
          source: source,
          content: text,
          startCodeUnit: start,
          endCodeUnit: end,
        ));
        ordinal++;
        return true;
      }
      final boundary = _tokenSafeSplitBoundary(text);
      if (boundary == null) return false;
      return walk(content, start, start + boundary) &&
          walk(content, start + boundary, end);
    }

    for (final coarseChunk in chunk(source)) {
      if (!walk(
        source.content,
        coarseChunk.startCodeUnit,
        coarseChunk.endCodeUnit,
      )) {
        return null;
      }
    }
    if (ordinal == 0 || ordinal != persistedChunkHashes.length) return null;
    return List.unmodifiable(result);
  }

  static int? _tokenSafeSplitBoundary(String text) {
    if (text.length < 2) return null;
    final middle = text.length ~/ 2;
    bool valid(int candidate) =>
        candidate > 0 &&
        candidate < text.length &&
        !_splitsSurrogatePair(text, candidate) &&
        !_splitsCrLf(text, candidate) &&
        text.substring(0, candidate).trim().isNotEmpty &&
        text.substring(candidate).trim().isNotEmpty;
    bool preferred(int candidate) {
      if (!valid(candidate)) return false;
      final previous = text.codeUnitAt(candidate - 1);
      return previous == 0x000A ||
          previous == 0x3002 ||
          previous == 0xFF01 ||
          previous == 0xFF1F ||
          previous == 0xFF1B ||
          previous == 0x002E ||
          previous == 0x0021 ||
          previous == 0x003F ||
          previous == 0x003B ||
          previous == 0x0020 ||
          previous == 0x0009;
    }
    int? best;
    var bestDistance = text.length;
    for (var candidate = 1; candidate < text.length; candidate++) {
      if (!preferred(candidate)) continue;
      final distance = (candidate - middle).abs();
      if (distance < bestDistance) {
        best = candidate;
        bestDistance = distance;
      }
    }
    if (best != null) return best;
    if (valid(middle)) return middle;
    for (var candidate = 1; candidate < text.length; candidate++) {
      if (valid(candidate)) {
        final distance = (candidate - middle).abs();
        if (distance < bestDistance) {
          best = candidate;
          bestDistance = distance;
        }
      }
    }
    return best;
  }

  int _nextBoundary(String text, int start) {
    final remaining = text.length - start;
    if (remaining <= maxCodeUnits) return text.length;

    var hardEnd = start + maxCodeUnits;
    if (_splitsSurrogatePair(text, hardEnd)) hardEnd--;
    if (_splitsCrLf(text, hardEnd)) hardEnd--;
    if (hardEnd <= start) {
      throw StateError('AI_EMBEDDING_CHUNK_BOUNDARY_INVALID');
    }

    final preferredStart = start + maxCodeUnits ~/ 2;
    var end = hardEnd;
    for (var boundary = hardEnd; boundary > preferredStart; boundary--) {
      if (_isPreferredBreak(text.codeUnitAt(boundary - 1))) {
        end = boundary;
        break;
      }
    }

    if (_splitsSurrogatePair(text, end)) end--;
    if (_splitsCrLf(text, end)) end--;
    if (end <= start) {
      throw StateError('AI_EMBEDDING_CHUNK_BOUNDARY_INVALID');
    }
    return end;
  }

  static bool _splitsSurrogatePair(String text, int boundary) {
    if (boundary <= 0 || boundary >= text.length) return false;
    final before = text.codeUnitAt(boundary - 1);
    final after = text.codeUnitAt(boundary);
    return before >= 0xD800 &&
        before <= 0xDBFF &&
        after >= 0xDC00 &&
        after <= 0xDFFF;
  }

  static bool _splitsCrLf(String text, int boundary) =>
      boundary > 0 &&
      boundary < text.length &&
      text.codeUnitAt(boundary - 1) == 0x000D &&
      text.codeUnitAt(boundary) == 0x000A;

  static bool _isPreferredBreak(int codeUnit) =>
      codeUnit == 0x000A ||
      codeUnit == 0x3002 ||
      codeUnit == 0xFF01 ||
      codeUnit == 0xFF1F ||
      codeUnit == 0xFF1B ||
      codeUnit == 0x002E ||
      codeUnit == 0x0021 ||
      codeUnit == 0x003F ||
      codeUnit == 0x003B;
}
