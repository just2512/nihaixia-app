import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/ai_embedding_index_generation.dart';

void main() {
  group('AiEmbeddingIndexGeneration', () {
    test('keeps the complete model and source identity immutable', () {
      final generation = _buildingGeneration();

      expect(generation.generationId, 'generation-001');
      expect(generation.modelConfigId, 'embedding-model-001');
      expect(generation.modelFingerprint, 'sha256:model-fingerprint');
      expect(generation.dimension, 768);
      expect(generation.normalization, AiEmbeddingNormalization.l2);
      expect(generation.tokenizerId, 'sentencepiece');
      expect(generation.tokenizerRevision, 'rev-2026-11');
      expect(generation.chunkingVersion, 'core2-paragraph-v3');
      expect(generation.sourceSnapshotHash, 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa');
      expect(generation.indexSchemaVersion, 2);
      expect(generation.status, AiEmbeddingIndexGenerationStatus.building);
      expect(generation.createdAt.isUtc, isTrue);
    });

    test('round trips its persisted JSON contract', () {
      final original = _buildingGeneration().transitionTo(
        AiEmbeddingIndexGenerationStatus.validating,
      );

      final restored = AiEmbeddingIndexGeneration.fromJson(
        Map<String, Object?>.from(original.toJson()),
      );

      expect(restored.toJson(), original.toJson());
      expect(restored.createdAt, original.createdAt);
      expect(restored.status, AiEmbeddingIndexGenerationStatus.validating);
    });

    test('normalizes createdAt to UTC before serialization', () {
      final generation = _buildingGeneration(
        createdAt: DateTime.parse('2026-12-03T12:30:00+08:00'),
      );

      expect(generation.createdAt, DateTime.utc(2026, 12, 3, 4, 30));
      expect(generation.toJson()['createdAt'], '2026-12-03T04:30:00.000Z');
    });

    test('rejects a non-positive vector dimension', () {
      expect(
        () => _buildingGeneration(dimension: 0),
        throwsArgumentError,
      );
      expect(
        () => _buildingGeneration(dimension: -1),
        throwsArgumentError,
      );
    });

    test('rejects a non-positive index schema version', () {
      expect(
        () => _buildingGeneration(indexSchemaVersion: 0),
        throwsArgumentError,
      );
    });

    test('requires a canonical lowercase SHA-256 source snapshot', () {
      expect(
        () => _buildingGeneration(sourceSnapshotHash: 'A' * 64),
        throwsArgumentError,
      );
      expect(
        () => _buildingGeneration(sourceSnapshotHash: 'not-a-hash'),
        throwsArgumentError,
      );
    });

    test('requires tokenizer id and revision to be paired', () {
      expect(
        () => _buildingGeneration(tokenizerRevision: null),
        throwsArgumentError,
      );
      expect(
        () => _buildingGeneration(tokenizerId: null, tokenizerRevision: null),
        returnsNormally,
      );
    });

    test('moves BUILDING to VALIDATING without changing generation identity',
        () {
      final generation = _buildingGeneration();
      final validating = generation.transitionTo(
        AiEmbeddingIndexGenerationStatus.validating,
      );

      expect(validating.status, AiEmbeddingIndexGenerationStatus.validating);
      expect(validating.toJson()..remove('status'),
          generation.toJson()..remove('status'));
      expect(generation.status, AiEmbeddingIndexGenerationStatus.building);
    });

    test('cannot become ACTIVE without a pinned tokenizer identity', () {
      final validating = _buildingGeneration(
        tokenizerId: null,
        tokenizerRevision: null,
      ).transitionTo(AiEmbeddingIndexGenerationStatus.validating);

      expect(
        () => validating.transitionTo(AiEmbeddingIndexGenerationStatus.active),
        throwsStateError,
      );
    });

    test('cannot become ACTIVE with an unknown model fingerprint', () {
      final validating = _buildingGeneration(
        modelFingerprint: 'UNKNOWN',
      ).transitionTo(AiEmbeddingIndexGenerationStatus.validating);

      expect(
        () => validating.transitionTo(AiEmbeddingIndexGenerationStatus.active),
        throwsStateError,
      );
    });

    test('moves VALIDATING to ACTIVE with complete identity', () {
      final validating = _buildingGeneration().transitionTo(
        AiEmbeddingIndexGenerationStatus.validating,
      );
      final active = validating.transitionTo(
        AiEmbeddingIndexGenerationStatus.active,
      );

      expect(active.isActive, isTrue);
      expect(active.status, AiEmbeddingIndexGenerationStatus.active);
      expect(validating.isActive, isFalse);
    });

    test('allows BUILDING or VALIDATING to fail', () {
      final buildingFailed = _buildingGeneration().transitionTo(
        AiEmbeddingIndexGenerationStatus.failed,
      );
      final validatingFailed = _buildingGeneration()
          .transitionTo(AiEmbeddingIndexGenerationStatus.validating)
          .transitionTo(AiEmbeddingIndexGenerationStatus.failed);

      expect(buildingFailed.status, AiEmbeddingIndexGenerationStatus.failed);
      expect(validatingFailed.status, AiEmbeddingIndexGenerationStatus.failed);
    });

    test('allows ACTIVE to retire and keeps terminal states terminal', () {
      final active = _buildingGeneration()
          .transitionTo(AiEmbeddingIndexGenerationStatus.validating)
          .transitionTo(AiEmbeddingIndexGenerationStatus.active);
      final retired = active.transitionTo(
        AiEmbeddingIndexGenerationStatus.retired,
      );

      expect(retired.status, AiEmbeddingIndexGenerationStatus.retired);
      expect(
        () => retired.transitionTo(AiEmbeddingIndexGenerationStatus.active),
        throwsStateError,
      );
      expect(
        () => active.transitionTo(AiEmbeddingIndexGenerationStatus.failed),
        throwsStateError,
      );
    });

    test('rejects RETIRED rows that never had a valid active identity', () {
      final json = _buildingGeneration().toJson()
        ..['status'] = 'retired'
        ..['modelFingerprint'] = 'UNKNOWN'
        ..['tokenizerId'] = null
        ..['tokenizerRevision'] = null;

      expect(
        () => AiEmbeddingIndexGeneration.fromJson(json),
        throwsStateError,
      );
    });
    test('rejects ACTIVE as an initial persisted state without identity', () {
      expect(
        () => AiEmbeddingIndexGeneration(
          generationId: 'generation-001',
          modelConfigId: 'embedding-model-001',
          modelFingerprint: 'UNKNOWN',
          dimension: 768,
          normalization: AiEmbeddingNormalization.l2,
          tokenizerId: null,
          tokenizerRevision: null,
          chunkingVersion: 'core2-paragraph-v3',
          sourceSnapshotHash: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
          indexSchemaVersion: 2,
          status: AiEmbeddingIndexGenerationStatus.active,
          createdAt: DateTime.utc(2026, 12, 3),
        ),
        throwsStateError,
      );
    });

    test('rejects unsupported enum names and invalid serialized fields', () {
      final json = _buildingGeneration().toJson();

      expect(
        () => AiEmbeddingIndexGeneration.fromJson({
          ...json,
          'status': 'unknown-status',
        }),
        throwsFormatException,
      );
      expect(
        () => AiEmbeddingIndexGeneration.fromJson({
          ...json,
          'normalization': 'cosine-magically',
        }),
        throwsFormatException,
      );
      expect(
        () => AiEmbeddingIndexGeneration.fromJson({
          ...json,
          'dimension': '768',
        }),
        throwsFormatException,
      );
      expect(
        () => AiEmbeddingIndexGeneration.fromJson({
          ...json,
          'sourceSnapshotHash': 'invalid',
        }),
        throwsArgumentError,
      );
    });
  });
}

AiEmbeddingIndexGeneration _buildingGeneration({
  String modelFingerprint = 'sha256:model-fingerprint',
  int dimension = 768,
  String? tokenizerId = 'sentencepiece',
  String? tokenizerRevision = 'rev-2026-11',
  String sourceSnapshotHash = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  int indexSchemaVersion = 2,
  DateTime? createdAt,
}) {
  return AiEmbeddingIndexGeneration(
    generationId: 'generation-001',
    modelConfigId: 'embedding-model-001',
    modelFingerprint: modelFingerprint,
    dimension: dimension,
    normalization: AiEmbeddingNormalization.l2,
    tokenizerId: tokenizerId,
    tokenizerRevision: tokenizerRevision,
    chunkingVersion: 'core2-paragraph-v3',
    sourceSnapshotHash: sourceSnapshotHash,
    indexSchemaVersion: indexSchemaVersion,
    status: AiEmbeddingIndexGenerationStatus.building,
    createdAt: createdAt ?? DateTime.utc(2026, 12, 3, 4, 30),
  );
}
