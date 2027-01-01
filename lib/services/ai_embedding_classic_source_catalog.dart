import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import 'ai_embedding_chunker.dart';
import 'classic_search_service.dart';

/// Immutable projected source catalog plus its canonical snapshot hash.
///
/// The hash is computed once for the bundled classic index and reused by
/// readiness and query checks instead of being recomputed on every turn.
class AiEmbeddingSourceSnapshot {
  const AiEmbeddingSourceSnapshot({
    required this.sources,
    required this.snapshotHash,
  });

  final List<AiEmbeddingSourceDocument> sources;
  final String snapshotHash;
}

/// Converts the complete generated classic index into immutable source
/// snapshots accepted by the Stage 7 generation builder.
///
/// This adapter deliberately consumes the existing classic index instead of
/// re-reading Markdown/TXT assets with a second parser. It covers only the
/// index's five lecture collections and two bundled Guji books. Structured
/// Formula/Herb/MedicalCase repositories and user-owned Markdown are separate
/// source families and are not implied by this catalog.
class AiEmbeddingClassicSourceCatalog {
  const AiEmbeddingClassicSourceCatalog();

  static Future<List<AiEmbeddingSourceDocument>>? _cachedLoad;
  static List<AiEmbeddingSourceDocument>? _cachedDocuments;
  static String? _cachedSnapshotHash;
  static int _projectionCount = 0;
  static int _snapshotHashComputeCount = 0;

  /// Number of full classic-index projections actually performed. Cached
  /// lookups do not increment this counter.
  static int get projectionCount => _projectionCount;

  /// Number of canonical snapshot hash computations actually performed.
  @visibleForTesting
  static int get debugSnapshotHashComputeCount => _snapshotHashComputeCount;

  /// Test-only reset for the process-level catalog cache and counters.
  @visibleForTesting
  static void debugResetForTest() {
    _cachedLoad = null;
    _cachedDocuments = null;
    _cachedSnapshotHash = null;
    _projectionCount = 0;
    _snapshotHashComputeCount = 0;
  }

  Future<List<AiEmbeddingSourceDocument>> load() {
    final cached = _cachedDocuments;
    if (cached != null) {
      return Future<List<AiEmbeddingSourceDocument>>.value(cached);
    }
    final inFlight = _cachedLoad;
    if (inFlight != null) return inFlight;
    final future = _loadAndCache();
    _cachedLoad = future;
    return future;
  }

  /// Returns the projected documents together with the canonical snapshot
  /// hash. The bundled catalog is immutable for the process lifetime, so both
  /// values are computed once. Subclasses that override [load] with a live
  /// source reader keep recomputing the hash from their fresh documents.
  Future<AiEmbeddingSourceSnapshot> loadSnapshot() async {
    final sources = await load();
    if (identical(sources, _cachedDocuments)) {
      final cachedHash = _cachedSnapshotHash;
      if (cachedHash != null) {
        return AiEmbeddingSourceSnapshot(
          sources: sources,
          snapshotHash: cachedHash,
        );
      }
      _snapshotHashComputeCount++;
      final hash = computeAiEmbeddingSourceSnapshotHash(sources);
      _cachedSnapshotHash = hash;
      return AiEmbeddingSourceSnapshot(sources: sources, snapshotHash: hash);
    }
    _snapshotHashComputeCount++;
    return AiEmbeddingSourceSnapshot(
      sources: sources,
      snapshotHash: computeAiEmbeddingSourceSnapshotHash(sources),
    );
  }

  Future<List<AiEmbeddingSourceDocument>> _loadAndCache() async {
    try {
      final entries = await ClassicSearchService.loadSourceCatalog();
      if (entries.isEmpty) {
        throw StateError('AI_EMBEDDING_CLASSIC_SOURCE_CATALOG_EMPTY');
      }
      _projectionCount++;

      final ordered = List<ClassicSourceCatalogEntry>.of(entries)
        ..sort((left, right) => left.sourceId.compareTo(right.sourceId));
      final seenSourceIds = <String>{};
      final documents = <AiEmbeddingSourceDocument>[];

      for (var sourceIndex = 0; sourceIndex < ordered.length; sourceIndex++) {
        final entry = ordered[sourceIndex];
        if (!seenSourceIds.add(entry.sourceId)) {
          throw StateError('AI_EMBEDDING_CLASSIC_SOURCE_CATALOG_DUPLICATE_ID');
        }
        documents.add(_projectEntry(entry));

        // Hashing and snapshot serialization operate on complete source text.
        // Keep exact identity and text, but yield between bounded groups so
        // post-answer index preparation does not monopolize the UI event loop.
        if ((sourceIndex + 1) % 8 == 0) {
          await Future<void>.delayed(Duration.zero);
        }
      }

      final result = List<AiEmbeddingSourceDocument>.unmodifiable(documents);
      _cachedDocuments = result;
      return result;
    } finally {
      _cachedLoad = null;
    }
  }

  static AiEmbeddingSourceDocument _projectEntry(
    ClassicSourceCatalogEntry entry,
  ) {
    if (!entry.hasLocalBacklink || entry.localBacklink == 'MISSING') {
      throw StateError('AI_EMBEDDING_CLASSIC_SOURCE_CATALOG_BACKLINK_MISSING');
    }
    if (entry.content.trim().isEmpty) {
      throw StateError('AI_EMBEDDING_CLASSIC_SOURCE_CATALOG_CONTENT_MISSING');
    }

    // The generated index stores the complete normalized body separately
    // from its title. Prefixing the title makes each chunk self-describing.
    // It does not claim byte-for-byte equivalence with the original asset.
    final content = '${entry.title}\n${entry.content}';
    final sourceVersion = sha256.convert(utf8.encode(content)).toString();
    return AiEmbeddingSourceDocument.create(
      sourceId: entry.sourceId,
      sourceVersion: sourceVersion,
      materialKind: entry.materialKind,
      title: entry.title,
      sourceKey: entry.sourceKey,
      sourceLabel: entry.sourceLabel,
      assetId: entry.assetId,
      chapterPath: entry.chapterPath,
      localBacklink: entry.localBacklink,
      hasLocalBacklink: true,
      contentCompleteness: 'complete',
      content: content,
    );
  }

  /// Pure projection seam for deterministic tests and future source readers.
  static List<AiEmbeddingSourceDocument> fromEntries(
    List<ClassicSourceCatalogEntry> entries,
  ) {
    if (entries.isEmpty) {
      throw StateError('AI_EMBEDDING_CLASSIC_SOURCE_CATALOG_EMPTY');
    }

    final ordered = List<ClassicSourceCatalogEntry>.of(entries)
      ..sort((left, right) => left.sourceId.compareTo(right.sourceId));
    final seenSourceIds = <String>{};
    final documents = <AiEmbeddingSourceDocument>[];

    for (final entry in ordered) {
      if (!seenSourceIds.add(entry.sourceId)) {
        throw StateError('AI_EMBEDDING_CLASSIC_SOURCE_CATALOG_DUPLICATE_ID');
      }
      documents.add(_projectEntry(entry));
    }

    return List.unmodifiable(documents);
  }
}
