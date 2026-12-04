import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'ai_embedding_chunker.dart';
import 'classic_search_service.dart';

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

  Future<List<AiEmbeddingSourceDocument>> load() async {
    final entries = await ClassicSearchService.loadSourceCatalog();
    return fromEntries(entries);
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
      documents.add(
        AiEmbeddingSourceDocument.create(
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
        ),
      );
    }

    return List.unmodifiable(documents);
  }
}
