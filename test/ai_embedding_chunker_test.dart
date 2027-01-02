import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/services/ai_embedding_chunker.dart';
import 'package:nihaisha_app/services/ai_local_embedding_gateway_adapter.dart';

AiEmbeddingSourceDocument _source({
  String sourceId = 'source:book-a:chapter-1',
  String sourceVersion = 'revision-1',
  String content = 'alpha beta gamma delta epsilon',
  String title = 'Test chapter',
  String localBacklink = 'guji:book-a#chapter:1',
  bool hasLocalBacklink = true,
  String contentCompleteness = 'complete',
}) =>
    AiEmbeddingSourceDocument.create(
      sourceId: sourceId,
      sourceVersion: sourceVersion,
      materialKind: 'classic_text',
      title: title,
      sourceKey: 'guji',
      sourceLabel: 'Test corpus',
      localBacklink: localBacklink,
      hasLocalBacklink: hasLocalBacklink,
      contentCompleteness: contentCompleteness,
      content: content,
    );

void main() {
  group('AiEmbeddingChunker', () {
    test('preserves exact source text and contiguous UTF-16 offsets', () {
      const sourceText =
          'alpha beta gamma.\n\nsecond paragraph with more words.\ntrailing ';
      final chunks = const AiEmbeddingChunker(maxCodeUnits: 12).chunk(
        _source(content: sourceText),
      );

      expect(chunks, isNotEmpty);
      expect(chunks.map((chunk) => chunk.content).join(), sourceText);
      expect(chunks.first.startCodeUnit, 0);
      for (var index = 0; index < chunks.length; index++) {
        final chunk = chunks[index];
        expect(
          chunk.startCodeUnit,
          index == 0 ? 0 : chunks[index - 1].endCodeUnit,
        );
        expect(
          chunk.content,
          sourceText.substring(chunk.startCodeUnit, chunk.endCodeUnit),
        );
        expect(chunk.endCodeUnit, greaterThan(chunk.startCodeUnit));
        expect(chunk.content.length, lessThanOrEqualTo(12));
        expect(chunk.content.trim().isNotEmpty, isTrue);
      }
      expect(chunks.last.endCodeUnit, sourceText.length);
    });

    test(
      'keeps original chunk text and identity when Native DTO trims boundaries',
      () {
      const sourceText = 'alpha beta.\n\nsecond paragraph with trailing spaces  ';
      final chunks = const AiEmbeddingChunker(maxCodeUnits: 12).chunk(
        _source(content: sourceText),
      );
      final originalContents = chunks.map((chunk) => chunk.content).toList();
      final originalHashes = chunks.map((chunk) => chunk.contentHash).toList();

      expect(originalContents.join(), sourceText);
      expect(originalContents.any((content) => content != content.trim()), isTrue);

      final nativeInputs = chunks
          .map((chunk) => AiLocalEmbeddingInput(text: chunk.content))
          .toList();

      expect(
        nativeInputs.map((input) => input.text).toList(),
        originalContents.map((content) => content.trim()).toList(),
      );
      expect(chunks.map((chunk) => chunk.content).toList(), originalContents);
      expect(
        chunks.map((chunk) => chunk.contentHash).toList(),
        originalHashes,
      );
      expect(chunks.map((chunk) => chunk.content).join(), sourceText);
    });

    test('prefers a newline boundary in the latter half of a chunk', () {
      const sourceText = 'abcdef\nqrstuvwxyz12345';
      final chunks = const AiEmbeddingChunker(maxCodeUnits: 12).chunk(
        _source(content: sourceText),
      );

      expect(chunks.first.content, 'abcdef\n');
      expect(chunks.first.endCodeUnit, 7);
    });

    test('hard boundaries never split UTF-16 surrogate pairs', () {
      const sourceText = 'a\u{1F600}bc';
      final chunks = const AiEmbeddingChunker(maxCodeUnits: 2).chunk(
        _source(content: sourceText),
      );

      expect(chunks.map((chunk) => chunk.content).join(), sourceText);
      expect(chunks.map((chunk) => chunk.content).toList(), ['a', '\u{1F600}', 'bc']);
      expect(chunks.every((chunk) => chunk.content.length <= 2), isTrue);
    });

    test('hard boundaries never split CRLF line endings', () {
      const sourceText = 'abcde\r\nfghijklmnop';
      final chunks = const AiEmbeddingChunker(maxCodeUnits: 6).chunk(
        _source(content: sourceText),
      );

      expect(chunks.map((chunk) => chunk.content).join(), sourceText);
      for (final chunk in chunks) {
        expect(chunk.content.endsWith('\r'), isFalse);
        expect(chunk.content.startsWith('\n'), isFalse);
      }
    });

    test('chunk IDs and content hashes are deterministic', () {
      final first = const AiEmbeddingChunker(maxCodeUnits: 8).chunk(
        _source(content: 'alpha beta gamma delta'),
      );
      final second = const AiEmbeddingChunker(maxCodeUnits: 8).chunk(
        _source(content: 'alpha beta gamma delta'),
      );

      expect(
        second.map((chunk) => chunk.chunkId).toList(),
        first.map((chunk) => chunk.chunkId).toList(),
      );
      expect(
        second.map((chunk) => chunk.contentHash).toList(),
        first.map((chunk) => chunk.contentHash).toList(),
      );
      expect(
        first.map((chunk) => chunk.identity.ordinal).toList(),
        List.generate(first.length, (index) => index),
      );
    });

    test('source changes invalidate chunk IDs without changing content hashes', () {
      final first = const AiEmbeddingChunker(maxCodeUnits: 8).chunk(
        _source(content: 'alpha beta gamma', sourceVersion: 'revision-1'),
      );
      final second = const AiEmbeddingChunker(maxCodeUnits: 8).chunk(
        _source(content: 'alpha beta gamma', sourceVersion: 'revision-2'),
      );

      expect(second.map((chunk) => chunk.contentHash).toList(),
          first.map((chunk) => chunk.contentHash).toList());
      expect(second.map((chunk) => chunk.chunkId).toList(),
          isNot(first.map((chunk) => chunk.chunkId).toList()));
      expect(second.first.source.sourceSnapshotHash,
          isNot(first.first.source.sourceSnapshotHash));
    });

    test('maps source version and locator metadata to VectorIndexStore records', () {
      final chunk = const AiEmbeddingChunker().chunk(_source()).first;
      final record = chunk.toVectorRecord(const [0.6, 0.8]);

      expect(record.sourceId, chunk.source.sourceId);
      expect(record.sourceVersion, 'revision-1');
      expect(record.materialKind, 'classic_text');
      expect(record.title, 'Test chapter');
      expect(record.sourceKey, 'guji');
      expect(record.sourceLabel, 'Test corpus');
      expect(record.localBacklink, 'guji:book-a#chapter:1');
      expect(record.hasLocalBacklink, isTrue);
      expect(record.contentCompleteness, 'complete');
      expect(record.chunkId, chunk.chunkId);
      expect(record.contentHash, chunk.contentHash);
      expect(record.values, [0.6, 0.8]);
    });

    test('source locator and completeness contribute to snapshot identity', () {
      const sourceText = 'alpha beta gamma delta';
      final original = const AiEmbeddingChunker().chunk(
        _source(content: sourceText),
      );
      final rebound = const AiEmbeddingChunker().chunk(
        _source(
          content: sourceText,
          localBacklink: 'guji:book-a#chapter:2',
        ),
      );
      final truncated = const AiEmbeddingChunker().chunk(
        _source(
          content: sourceText,
          contentCompleteness: 'truncated',
        ),
      );

      expect(rebound.single.contentHash, original.single.contentHash);
      expect(truncated.single.contentHash, original.single.contentHash);
      expect(rebound.single.chunkId, isNot(original.single.chunkId));
      expect(truncated.single.chunkId, isNot(original.single.chunkId));
      expect(rebound.single.source.sourceSnapshotHash,
          isNot(original.single.source.sourceSnapshotHash));
      expect(truncated.single.source.sourceSnapshotHash,
          isNot(original.single.source.sourceSnapshotHash));
    });

    test('changes identity when chunking version changes', () {
      final first = const AiEmbeddingChunker(
        maxCodeUnits: 8,
        chunkingVersion: 'paragraph-v1',
      ).chunk(_source(content: 'alpha beta gamma'));
      final second = const AiEmbeddingChunker(
        maxCodeUnits: 8,
        chunkingVersion: 'paragraph-v2',
      ).chunk(_source(content: 'alpha beta gamma'));

      expect(second.first.contentHash, first.first.contentHash);
      expect(second.first.chunkId, isNot(first.first.chunkId));
    });

    test('rejects blank content and inconsistent source metadata', () {
      expect(
        () => _source(content: ' \n  '),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => _source(localBacklink: 'MISSING', hasLocalBacklink: true),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => _source(sourceVersion: ' revision-1'),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('splits ordinary whitespace without emitting a blank chunk', () {
      const sourceText = 'abc    def';
      final chunks = const AiEmbeddingChunker(maxCodeUnits: 4).chunk(
        _source(content: sourceText),
      );

      expect(chunks.map((chunk) => chunk.content).join(), sourceText);
      expect(chunks.every((chunk) => chunk.content.trim().isNotEmpty), isTrue);
      expect(chunks.every((chunk) => chunk.content.length <= 4), isTrue);
    });

    test('rejects a whitespace-only run longer than the configured limit', () {
      expect(
        () => const AiEmbeddingChunker(maxCodeUnits: 4).chunk(
          _source(content: '    alpha beta'),
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('rejects a chunk limit too small for a UTF-16 surrogate pair', () {
      expect(
        () => const AiEmbeddingChunker(maxCodeUnits: 1).chunk(_source()),
        throwsA(isA<ArgumentError>()),
      );
    });

    group('persisted chunk reconstruction', () {
      final source = _source(
        content: List<String>.generate(
          12,
          (index) => '第${index + 1}条：太阳之为病，脉浮，头项强痛而恶寒。',
        ).join('\n'),
      );
      const chunker = AiEmbeddingChunker(maxCodeUnits: 40);
      Future<int> tokenCounter(String text) async => text.runes.length;

      Future<List<AiEmbeddingTokenBoundedChunk>> bounded() =>
          chunker.chunkWithinTokenBudget(
            source: source,
            maxInputTokens: 12,
            countTokens: tokenCounter,
          );

      test('reproduces the exact token-bounded leaves without a tokenizer',
          () async {
        final expected = await bounded();
        expect(expected.length, greaterThan(1));
        final persisted = <String, String>{
          for (final item in expected)
            item.chunk.chunkId: item.chunk.contentHash,
        };

        final reconstructed = chunker.reconstructPersistedChunks(
          source: source,
          persistedChunkHashes: persisted,
        );

        expect(reconstructed, isNotNull);
        expect(reconstructed!.length, expected.length);
        for (var index = 0; index < expected.length; index++) {
          expect(reconstructed[index].chunkId, expected[index].chunk.chunkId);
          expect(
            reconstructed[index].contentHash,
            expected[index].chunk.contentHash,
          );
          expect(reconstructed[index].content, expected[index].chunk.content);
          expect(
            reconstructed[index].startCodeUnit,
            expected[index].chunk.startCodeUnit,
          );
          expect(
            reconstructed[index].endCodeUnit,
            expected[index].chunk.endCodeUnit,
          );
          expect(
            reconstructed[index].identity.ordinal,
            expected[index].chunk.identity.ordinal,
          );
        }
      });

      test('fails closed on a missing, extra, reordered or altered record',
          () async {
        final expected = await bounded();
        final persisted = <String, String>{
          for (final item in expected)
            item.chunk.chunkId: item.chunk.contentHash,
        };

        final missing = Map<String, String>.of(persisted)
          ..remove(expected.first.chunk.chunkId);
        expect(
          chunker.reconstructPersistedChunks(
            source: source,
            persistedChunkHashes: missing,
          ),
          isNull,
        );

        final extra = Map<String, String>.of(persisted)
          ..['aichunk:v1:${'0' * 64}'] = '0' * 64;
        expect(
          chunker.reconstructPersistedChunks(
            source: source,
            persistedChunkHashes: extra,
          ),
          isNull,
        );

        final altered = Map<String, String>.of(persisted)
          ..[expected[1].chunk.chunkId] = 'f' * 64;
        expect(
          chunker.reconstructPersistedChunks(
            source: source,
            persistedChunkHashes: altered,
          ),
          isNull,
        );

        final renamed = <String, String>{
          for (final item in expected)
            '${item.chunk.chunkId}-other': item.chunk.contentHash,
        };
        expect(
          chunker.reconstructPersistedChunks(
            source: source,
            persistedChunkHashes: renamed,
          ),
          isNull,
        );
      });

      test('rejects a persisted chunk set from another chunking version',
          () async {
        final expected = await bounded();
        final persisted = <String, String>{
          for (final item in expected)
            item.chunk.chunkId: item.chunk.contentHash,
        };

        expect(
          const AiEmbeddingChunker(
            maxCodeUnits: 40,
            chunkingVersion: 'token-budget-v3',
          ).reconstructPersistedChunks(
            source: source,
            persistedChunkHashes: persisted,
          ),
          isNull,
        );
      });

      test('rejects an empty persisted chunk set', () {
        expect(
          chunker.reconstructPersistedChunks(
            source: source,
            persistedChunkHashes: const {},
          ),
          isNull,
        );
      });
    });
  });
}
