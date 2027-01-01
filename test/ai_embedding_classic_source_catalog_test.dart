import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/services/ai_embedding_chunker.dart';
import 'package:nihaisha_app/services/ai_embedding_classic_source_catalog.dart';
import 'package:nihaisha_app/services/classic_search_service.dart';

ClassicSourceCatalogEntry _lecture({
  String sourceId = 'shanghan:assets/shanghan/clause_001.md',
  String content = 'solar disease: fever and chills.',
  String localBacklink = 'assets/shanghan/clause_001.md',
}) =>
    ClassicSourceCatalogEntry(
      sourceId: sourceId,
      sourceKey: 'shanghan',
      sourceLabel: 'Shanghan lecture',
      materialKind: 'lecture',
      title: 'Solar disease clause 1',
      content: content,
      localBacklink: localBacklink,
      assetId: 'assets/shanghan/clause_001.md',
    );

ClassicSourceCatalogEntry _guji({String content = 'Meridian text for a classic chapter.'}) =>
    ClassicSourceCatalogEntry(
      sourceId: 'guji:lingshu:0',
      sourceKey: 'guji',
      sourceLabel: 'Huangdi Neijing Lingshu',
      materialKind: 'classic_text',
      title: 'Nine needles and twelve origins',
      content: content,
      localBacklink: 'guji:lingshu#chapter:0',
      chapterPath: 'lingshu#chapter=0',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AiEmbeddingClassicSourceCatalog projection', () {
    test('preserves lecture identity, asset backlink and complete indexed text', () {
      final document = AiEmbeddingClassicSourceCatalog.fromEntries([
        _lecture(content: 'first paragraph.\nsecond paragraph.'),
      ]).single;

      expect(document.sourceId, 'shanghan:assets/shanghan/clause_001.md');
      expect(document.sourceVersion, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(document.sourceSnapshotHash, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(document.materialKind, 'lecture');
      expect(document.sourceKey, 'shanghan');
      expect(document.sourceLabel, 'Shanghan lecture');
      expect(document.title, 'Solar disease clause 1');
      expect(document.assetId, 'assets/shanghan/clause_001.md');
      expect(document.chapterPath, isNull);
      expect(document.localBacklink, 'assets/shanghan/clause_001.md');
      expect(document.hasLocalBacklink, isTrue);
      expect(document.contentCompleteness, 'complete');
      expect(
        document.content,
        'Solar disease clause 1\nfirst paragraph.\nsecond paragraph.',
      );
    });

    test('preserves Guji book/chapter identity without inventing edition data', () {
      final document = AiEmbeddingClassicSourceCatalog.fromEntries([
        _guji(),
      ]).single;

      expect(document.sourceId, 'guji:lingshu:0');
      expect(document.materialKind, 'classic_text');
      expect(document.sourceLabel, 'Huangdi Neijing Lingshu');
      expect(document.assetId, isNull);
      expect(document.chapterPath, 'lingshu#chapter=0');
      expect(document.localBacklink, 'guji:lingshu#chapter:0');
      expect(
        document.content,
        'Nine needles and twelve origins\nMeridian text for a classic chapter.',
      );
      expect(document.contentCompleteness, 'complete');
    });

    test('sorts by canonical sourceId and is independent of input order', () {
      final entries = [_guji(), _lecture()];
      final forward = AiEmbeddingClassicSourceCatalog.fromEntries(entries);
      final reversed = AiEmbeddingClassicSourceCatalog.fromEntries(
        entries.reversed.toList(),
      );

      expect(
        forward.map((item) => item.sourceId).toList(),
        reversed.map((item) => item.sourceId).toList(),
      );
      expect(
        forward.map((item) => item.sourceSnapshotHash).toList(),
        reversed.map((item) => item.sourceSnapshotHash).toList(),
      );
      expect(
        forward.map((item) => item.sourceId).toList(),
        ['guji:lingshu:0', 'shanghan:assets/shanghan/clause_001.md'],
      );
    });

    test('content changes produce a different source version and snapshot', () {
      final original = AiEmbeddingClassicSourceCatalog.fromEntries([
        _lecture(content: 'original source text'),
      ]).single;
      final updated = AiEmbeddingClassicSourceCatalog.fromEntries([
        _lecture(content: 'revised source text'),
      ]).single;

      expect(updated.sourceVersion, isNot(original.sourceVersion));
      expect(updated.sourceSnapshotHash, isNot(original.sourceSnapshotHash));
    });

    test('rejects an empty source catalog', () {
      expect(
        () => AiEmbeddingClassicSourceCatalog.fromEntries(const []),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_CLASSIC_SOURCE_CATALOG_EMPTY',
        )),
      );
    });

    test('rejects duplicate source identities rather than collapsing records', () {
      expect(
        () => AiEmbeddingClassicSourceCatalog.fromEntries([
          _lecture(),
          _lecture(content: 'second record with the same ID'),
        ]),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_CLASSIC_SOURCE_CATALOG_DUPLICATE_ID',
        )),
      );
    });

    test('rejects missing backlinks and empty source text', () {
      expect(
        () => AiEmbeddingClassicSourceCatalog.fromEntries([
          _lecture(localBacklink: 'MISSING'),
        ]),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_CLASSIC_SOURCE_CATALOG_BACKLINK_MISSING',
        )),
      );
      expect(
        () => AiEmbeddingClassicSourceCatalog.fromEntries([
          _lecture(content: '  '),
        ]),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_CLASSIC_SOURCE_CATALOG_CONTENT_MISSING',
        )),
      );
    });
  });

  test('yields to the event loop while projecting the bundled source catalog',
      () async {
    await ClassicSearchService.ensureLoaded();
    var eventLoopAdvanced = false;
    Timer.run(() => eventLoopAdvanced = true);

    final documents = await const AiEmbeddingClassicSourceCatalog().load();

    expect(documents.length, greaterThan(40));
    expect(eventLoopAdvanced, isTrue);
  });

  test('loads the full bundled classic index beyond the UI search hit cap', () async {
    final documents = await const AiEmbeddingClassicSourceCatalog().load();
    final sourceKeys = documents.map((item) => item.sourceKey).toSet();
    final sourceIds = documents.map((item) => item.sourceId).toSet();

    expect(documents, isNotEmpty);
    expect(sourceKeys, containsAll({
      'shanghan',
      'jingui',
      'neijing',
      'zhenjiu',
      'bencao',
      'guji',
    }));
    expect(sourceIds.length, documents.length);
    expect(documents.length, greaterThan(40));
    expect(documents.every((item) => item.hasLocalBacklink), isTrue);
    expect(
      documents.every((item) => item.contentCompleteness == 'complete'),
      isTrue,
    );

    final lecture = documents.firstWhere((item) => item.sourceKey == 'shanghan');
    expect(lecture.sourceId, startsWith('shanghan:assets/shanghan/'));
    expect(lecture.localBacklink, lecture.assetId);
    expect(lecture.content, startsWith('${lecture.title}\n'));

    final guji = documents.firstWhere((item) => item.sourceKey == 'guji');
    expect(guji.sourceId, matches(RegExp(r'^guji:[^:]+:[0-9]+$')));
    expect(guji.localBacklink, startsWith('guji:'));
    expect(guji.chapterPath, contains('#chapter='));
  });

  group('AiEmbeddingClassicSourceCatalog process cache', () {
    setUp(AiEmbeddingClassicSourceCatalog.debugResetForTest);
    tearDown(AiEmbeddingClassicSourceCatalog.debugResetForTest);

    test('projects the bundled catalog once and shares one in-flight load',
        () async {
      const catalog = AiEmbeddingClassicSourceCatalog();
      final first = catalog.load();
      final second = catalog.load();
      final results = await Future.wait([first, second]);

      expect(identical(results[0], results[1]), isTrue);
      expect(AiEmbeddingClassicSourceCatalog.projectionCount, 1);

      final third = await catalog.load();
      expect(identical(third, results[0]), isTrue);
      expect(AiEmbeddingClassicSourceCatalog.projectionCount, 1);
    });

    test('computes the canonical snapshot hash once and reuses it', () async {
      const catalog = AiEmbeddingClassicSourceCatalog();
      final first = await catalog.loadSnapshot();
      final second = await catalog.loadSnapshot();

      expect(AiEmbeddingClassicSourceCatalog.projectionCount, 1);
      expect(AiEmbeddingClassicSourceCatalog.debugSnapshotHashComputeCount, 1);
      expect(
        first.snapshotHash,
        computeAiEmbeddingSourceSnapshotHash(first.sources),
      );
      expect(second.snapshotHash, first.snapshotHash);
      expect(identical(second.sources, first.sources), isTrue);
    });

    test('subclasses with live sources keep hashing their fresh documents',
        () async {
      final catalog = _LiveSourceCatalog();
      final first = await catalog.loadSnapshot();
      catalog.sourceVersion = 'live-v2';
      final second = await catalog.loadSnapshot();

      expect(first.snapshotHash, isNot(second.snapshotHash));
      expect(AiEmbeddingClassicSourceCatalog.projectionCount, 0);
      expect(AiEmbeddingClassicSourceCatalog.debugSnapshotHashComputeCount, 2);
    });
  });
}

class _LiveSourceCatalog extends AiEmbeddingClassicSourceCatalog {
  String sourceVersion = 'live-v1';

  @override
  Future<List<AiEmbeddingSourceDocument>> load() async => [
        AiEmbeddingSourceDocument.create(
          sourceId: 'synthetic:assets/live/source_1.md',
          sourceVersion: sourceVersion,
          materialKind: 'lecture',
          title: 'Live source',
          sourceKey: 'synthetic',
          sourceLabel: 'Synthetic live source',
          localBacklink: 'assets/live/source_1.md',
          hasLocalBacklink: true,
          contentCompleteness: 'complete',
          content: 'Live source body.',
          assetId: 'assets/live/source_1.md',
        ),
      ];
}
