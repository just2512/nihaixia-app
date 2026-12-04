import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/ai_embedding_index_generation.dart';
import 'package:nihaisha_app/services/ai_vector_index_store.dart';
import 'package:nihaisha_app/services/ai_vector_similarity_search.dart';

const _fingerprint =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const _snapshot =
    'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
const _contentHash =
    'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc';

AiEmbeddingIndexGeneration _generation({
  AiEmbeddingIndexGenerationStatus status =
      AiEmbeddingIndexGenerationStatus.active,
  AiEmbeddingNormalization normalization = AiEmbeddingNormalization.none,
  String fingerprint = _fingerprint,
  int dimension = 2,
}) =>
    AiEmbeddingIndexGeneration(
      generationId: 'generation-1',
      modelConfigId: 'embedding-model-1',
      modelFingerprint: fingerprint,
      dimension: dimension,
      normalization: normalization,
      tokenizerId: 'tokenizer-1',
      tokenizerRevision: 'revision-1',
      chunkingVersion: 'paragraph-boundary-v1',
      sourceSnapshotHash: _snapshot,
      indexSchemaVersion: 1,
      status: status,
      createdAt: DateTime.utc(2026, 12, 4),
    );

AiEmbeddingVectorRecord _record({
  String sourceId = 'source-a',
  String sourceVersion = 'version-1',
  String chunkId = 'chunk-a',
  List<double> values = const [1, 0],
}) =>
    AiEmbeddingVectorRecord(
      sourceId: sourceId,
      sourceVersion: sourceVersion,
      materialKind: 'classic_text',
      title: 'Test chapter',
      sourceKey: 'guji',
      sourceLabel: 'Test source',
      localBacklink: 'guji:book-a#chapter:1',
      hasLocalBacklink: true,
      contentCompleteness: 'complete',
      chunkId: chunkId,
      contentHash: _contentHash,
      values: values,
    );

AiActiveEmbeddingIndexSnapshot _snapshotOf(
  List<AiEmbeddingVectorRecord> vectors, {
  AiEmbeddingIndexGeneration? generation,
}) =>
    AiActiveEmbeddingIndexSnapshot(
      generation: generation ?? _generation(),
      vectors: vectors,
    );

AiEmbeddingQueryVector _query({
  String fingerprint = _fingerprint,
  int dimension = 2,
  AiEmbeddingNormalization normalization = AiEmbeddingNormalization.none,
  List<double> values = const [1, 0],
}) =>
    AiEmbeddingQueryVector(
      modelFingerprint: fingerprint,
      dimension: dimension,
      normalization: normalization,
      values: values,
    );

void main() {
  const search = AiVectorSimilaritySearch();

  group('AiVectorSimilaritySearch', () {
    test('ranks by cosine similarity using the active snapshot only', () {
      final snapshot = _snapshotOf([
        _record(sourceId: 'orthogonal', chunkId: 'orthogonal', values: [0, 2]),
        _record(sourceId: 'opposite', chunkId: 'opposite', values: [-3, 0]),
        _record(sourceId: 'best', chunkId: 'best', values: [2, 0]),
      ]);

      final matches = search.rank(
        snapshot: snapshot,
        query: _query(),
        limit: 3,
      );

      expect(matches.map((match) => match.record.sourceId),
          ['best', 'orthogonal', 'opposite']);
      expect(matches[0].cosineSimilarity, closeTo(1, 1e-12));
      expect(matches[1].cosineSimilarity, closeTo(0, 1e-12));
      expect(matches[2].cosineSimilarity, closeTo(-1, 1e-12));
      expect(matches[0].record.localBacklink, 'guji:book-a#chapter:1');
    });

    test('uses deterministic source metadata order for equal scores', () {
      final matches = search.rank(
        snapshot: _snapshotOf([
          _record(sourceId: 'source-z', chunkId: 'chunk-z', values: [0, 1]),
          _record(sourceId: 'source-a', chunkId: 'chunk-a', values: [0, -1]),
        ]),
        query: _query(),
        limit: 10,
      );

      expect(
        matches.map((match) => match.record.sourceId),
        ['source-a', 'source-z'],
      );
      expect(matches.map((match) => match.cosineSimilarity), [0, 0]);
    });

    test('applies topK after deterministic ranking', () {
      final matches = search.rank(
        snapshot: _snapshotOf([
          _record(sourceId: 'third', chunkId: 'third', values: [0, 1]),
          _record(sourceId: 'first', chunkId: 'first', values: [1, 0]),
          _record(sourceId: 'second', chunkId: 'second', values: [0.8, 0.6]),
        ]),
        query: _query(),
        limit: 2,
      );

      expect(matches.map((match) => match.record.sourceId),
          ['first', 'second']);
      expect(matches, hasLength(2));
    });

    test('rejects a non-ACTIVE generation snapshot', () {
      expect(
        () => search.rank(
          snapshot: _snapshotOf(
            [_record()],
            generation: _generation(
              status: AiEmbeddingIndexGenerationStatus.building,
            ),
          ),
          query: _query(),
          limit: 1,
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_QUERY_GENERATION_NOT_ACTIVE',
        )),
      );
    });

    test('rejects model fingerprint mismatch and unknown identity', () {
      for (final fingerprint in [
        'different-model-fingerprint',
        'UNKNOWN',
      ]) {
        expect(
          () => search.rank(
            snapshot: _snapshotOf([_record()]),
            query: _query(fingerprint: fingerprint),
            limit: 1,
          ),
          throwsA(isA<StateError>()),
        );
      }
    });

    test('rejects query dimension mismatch', () {
      expect(
        () => search.rank(
          snapshot: _snapshotOf([_record()]),
          query: _query(dimension: 3, values: [1, 0, 0]),
          limit: 1,
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_QUERY_DIMENSION_MISMATCH',
        )),
      );
    });

    test('rejects normalization mismatch', () {
      expect(
        () => search.rank(
          snapshot: _snapshotOf([_record()]),
          query: _query(normalization: AiEmbeddingNormalization.l2),
          limit: 1,
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_QUERY_NORMALIZATION_MISMATCH',
        )),
      );
    });

    test('rejects an L2 query vector outside the declared tolerance', () {
      expect(
        () => search.rank(
          snapshot: _snapshotOf(
            [_record(values: [1, 0])],
            generation: _generation(normalization: AiEmbeddingNormalization.l2),
          ),
          query: _query(
            normalization: AiEmbeddingNormalization.l2,
            values: [0.8, 0.8],
          ),
          limit: 1,
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_QUERY_VECTOR_NORMALIZATION_MISMATCH',
        )),
      );
    });

    test('rejects an ACTIVE stored L2 vector outside the declared tolerance', () {
      expect(
        () => search.rank(
          snapshot: _snapshotOf(
            [_record(values: [0.8, 0.8])],
            generation: _generation(normalization: AiEmbeddingNormalization.l2),
          ),
          query: _query(
            normalization: AiEmbeddingNormalization.l2,
            values: [1, 0],
          ),
          limit: 1,
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_QUERY_VECTOR_NORMALIZATION_MISMATCH',
        )),
      );
    });

    test('rejects NaN and infinity in query vectors', () {
      for (final values in [
        <double>[double.nan, 0.0],
        <double>[double.infinity, 0.0],
      ]) {
        expect(
          () => search.rank(
            snapshot: _snapshotOf([_record()]),
            query: _query(values: values),
            limit: 1,
          ),
          throwsA(isA<StateError>().having(
            (error) => error.message,
            'message',
            'AI_EMBEDDING_QUERY_VECTOR_NON_FINITE',
          )),
        );
      }
    });

    test('rejects zero-norm query and stored vectors', () {
      expect(
        () => search.rank(
          snapshot: _snapshotOf([_record()]),
          query: _query(values: [0, 0]),
          limit: 1,
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_QUERY_VECTOR_ZERO_NORM',
        )),
      );
      expect(
        () => search.rank(
          snapshot: _snapshotOf([_record(values: [0, 0])]),
          query: _query(),
          limit: 1,
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_QUERY_VECTOR_ZERO_NORM',
        )),
      );
    });

    test('rejects finite doubles that overflow Float32 in the query', () {
      expect(
        () => search.rank(
          snapshot: _snapshotOf([_record()]),
          query: _query(values: [double.maxFinite, 0]),
          limit: 1,
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_QUERY_VECTOR_FLOAT32_NON_FINITE',
        )),
      );
    });

    test('rejects stored vector dimension mismatch and duplicate IDs', () {
      expect(
        () => search.rank(
          snapshot: _snapshotOf([_record(values: [1, 0, 0])]),
          query: _query(),
          limit: 1,
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_QUERY_STORED_DIMENSION_MISMATCH',
        )),
      );
      expect(
        () => search.rank(
          snapshot: _snapshotOf([
            _record(chunkId: 'duplicate'),
            _record(sourceId: 'source-b', chunkId: 'duplicate'),
          ]),
          query: _query(),
          limit: 2,
        ),
        throwsA(isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_QUERY_DUPLICATE_CHUNK_ID',
        )),
      );
    });

    test('rejects zero topK', () {
      expect(
        () => search.rank(
          snapshot: _snapshotOf([_record()]),
          query: _query(),
          limit: 0,
        ),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('returns an immutable result list and preserves source identity', () {
      final matches = search.rank(
        snapshot: _snapshotOf([_record()]),
        query: _query(),
        limit: 1,
      );

      expect(matches.single.record.sourceId, 'source-a');
      expect(matches.single.record.chunkId, 'chunk-a');
      expect(matches.single.record.hasLocalBacklink, isTrue);
      expect(() => matches.add(matches.single), throwsUnsupportedError);
    });
  });
}
