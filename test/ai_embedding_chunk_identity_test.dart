import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/ai_embedding_chunk_identity.dart';

const _snapshotA = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const _snapshotB = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

AiEmbeddingChunkIdentity _identity({
  String sourceId = 'source:book-a:chapter-1',
  String sourceSnapshotHash = _snapshotA,
  String chunkingVersion = 'paragraph-v1',
  int ordinal = 0,
  String content = '阴阳互根，动静相召。',
}) =>
    AiEmbeddingChunkIdentity.create(
      sourceId: sourceId,
      sourceSnapshotHash: sourceSnapshotHash,
      chunkingVersion: chunkingVersion,
      ordinal: ordinal,
      content: content,
    );

void main() {
  group('AiEmbeddingChunkIdentity', () {
    test('uses the SHA-256 of exact UTF-8 content', () {
      final value = _identity(content: 'abc');

      expect(
        value.contentHash,
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
      expect(value.chunkId, startsWith(AiEmbeddingChunkIdentity.idPrefix));
      expect(value.chunkId, hasLength(AiEmbeddingChunkIdentity.idPrefix.length + 64));
    });

    test('is deterministic for the same source snapshot and chunk contract', () {
      final first = _identity();
      final second = _identity();

      expect(second.chunkId, first.chunkId);
      expect(second.contentHash, first.contentHash);
    });

    test('changes chunk identity when source identity changes', () {
      final first = _identity();
      final second = _identity(sourceId: 'source:book-b:chapter-1');

      expect(second.contentHash, first.contentHash);
      expect(second.chunkId, isNot(first.chunkId));
    });

    test('changes chunk identity when source snapshot changes', () {
      final first = _identity();
      final second = _identity(sourceSnapshotHash: _snapshotB);

      expect(second.contentHash, first.contentHash);
      expect(second.chunkId, isNot(first.chunkId));
    });

    test('changes chunk identity when chunking version changes', () {
      final first = _identity();
      final second = _identity(chunkingVersion: 'paragraph-v2');

      expect(second.contentHash, first.contentHash);
      expect(second.chunkId, isNot(first.chunkId));
    });

    test('changes chunk identity when ordinal changes', () {
      final first = _identity(ordinal: 0);
      final second = _identity(ordinal: 1);

      expect(second.contentHash, first.contentHash);
      expect(second.chunkId, isNot(first.chunkId));
    });

    test('hashes exact content without trimming or Unicode normalization', () {
      const content = '  甲。\r\n乙。 ';
      final value = _identity(content: content);

      expect(value.contentHash, sha256.convert(utf8.encode(content)).toString());
      expect(value.contentHash, isNot(_identity(content: content.trim()).contentHash));
    });

    test('rejects an empty or non-canonical source identity', () {
      expect(
        () => _identity(sourceId: ''),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => _identity(sourceId: ' source-1'),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('requires a canonical lowercase SHA-256 source snapshot hash', () {
      expect(
        () => _identity(sourceSnapshotHash: 'not-a-hash'),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => _identity(sourceSnapshotHash: _snapshotA.toUpperCase()),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('rejects a missing chunking version and negative ordinal', () {
      expect(
        () => _identity(chunkingVersion: ' '),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => _identity(ordinal: -1),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('rejects empty chunk text instead of creating an empty vector key', () {
      expect(
        () => _identity(content: ''),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => _identity(content: ' \n\t'),
        throwsA(isA<ArgumentError>()),
      );
    });
  });
}
