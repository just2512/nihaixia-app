import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/models/ai_embedding_index_generation.dart';
import 'package:nihaisha_app/services/ai_vector_index_store.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory directory;
  late AiVectorIndexStore store;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('ai-vector-index-');
    DatabaseHelper.configureTestDatabase(
      'vector-index.db',
      factory: databaseFactoryFfi,
      directoryPath: directory.path,
    );
    store = AiVectorIndexStore();
  });

  tearDown(() async {
    await DatabaseHelper.closeTestDatabase();
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  });

  test('creates schema version 10 and both index tables on a fresh database',
      () async {
    final db = await DatabaseHelper.instance.database;
    final version = await db.getVersion();
    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name IN (?, ?)",
      ['ai_embedding_index_generations', 'ai_embedding_vectors'],
    );

    expect(version, 10);
    expect(
      rows.map((row) => row['name']).toSet(),
      {'ai_embedding_index_generations', 'ai_embedding_vectors'},
    );
    final generationColumns = await db.rawQuery(
      'PRAGMA table_info(ai_embedding_index_generations)',
    );
    expect(
      generationColumns.map((row) => row['name']),
      containsAll(['expected_vector_count', 'expected_manifest_checksum']),
    );
  });

  test('database rejects VALIDATING state without a persisted manifest seal',
      () async {
    final generation = _buildingGeneration();
    await store.createGeneration(generation);
    final db = await DatabaseHelper.instance.database;

    await expectLater(
      db.update(
        'ai_embedding_index_generations',
        {'status': 'validating'},
        where: 'generation_id = ?',
        whereArgs: [generation.generationId],
      ),
      throwsA(isA<DatabaseException>()),
    );

    expect(
      (await store.getGeneration(generation.generationId))?.status,
      AiEmbeddingIndexGenerationStatus.building,
    );
  });

  test('upgrades schema version 9 without deleting existing user data',
      () async {
    final legacyPath = p.join(directory.path, 'legacy-v9.db');
    final legacy = await databaseFactoryFfi.openDatabase(
      legacyPath,
      options: OpenDatabaseOptions(
        version: 9,
        onCreate: (db, version) async {
          await db.execute(
            'CREATE TABLE migration_sentinel(value TEXT NOT NULL)',
          );
          await db.insert('migration_sentinel', {'value': 'keep-user-data'});
        },
      ),
    );
    await legacy.close();

    DatabaseHelper.configureTestDatabase(
      'legacy-v9.db',
      factory: databaseFactoryFfi,
      directoryPath: directory.path,
    );
    final upgraded = await DatabaseHelper.instance.database;
    final preserved = await upgraded.query('migration_sentinel');
    final indexTables = await upgraded.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name IN (?, ?)",
      ['ai_embedding_index_generations', 'ai_embedding_vectors'],
    );

    expect(await upgraded.getVersion(), 10);
    expect(preserved.single['value'], 'keep-user-data');
    expect(indexTables, hasLength(2));
  });

  test('stores vectors as Float32 little-endian and reads their source identity',
      () async {
    final generation = _buildingGeneration(dimension: 2);
    await store.createGeneration(generation);
    await store.addVectors(
      generationId: generation.generationId,
      vectors: [_vector('chunk-a', [0.6, 0.8])],
    );

    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      'ai_embedding_vectors',
      columns: ['vector_f32le'],
      where: 'generation_id = ?',
      whereArgs: [generation.generationId],
    );
    final bytes = rows.single['vector_f32le'] as Uint8List;
    final data = ByteData.sublistView(bytes);

    expect(bytes, hasLength(8));
    expect(data.getFloat32(0, Endian.little), closeTo(0.6, 0.00001));
    expect(data.getFloat32(4, Endian.little), closeTo(0.8, 0.00001));
    expect(await store.countVectors(generation.generationId), 1);
  });

  test('rejects an empty validation generation without changing its status',
      () async {
    final generation = _buildingGeneration();
    await store.createGeneration(generation);

    await expectLater(
      _markValidating(
        generation,
        store,
        expectedVectors: [_vector('missing-chunk', [0.6, 0.8])],
      ),
      throwsStateError,
    );

    expect(
      (await store.getGeneration(generation.generationId))?.status,
      AiEmbeddingIndexGenerationStatus.building,
    );
  });

  test('rolls back an entire vector batch when a later vector is invalid',
      () async {
    final generation = _buildingGeneration(dimension: 2);
    await store.createGeneration(generation);

    await expectLater(
      store.addVectors(
        generationId: generation.generationId,
        vectors: [
          _vector('chunk-valid', [0.6, 0.8]),
          _vector('chunk-bad-dimension', [1.0]),
        ],
      ),
      throwsStateError,
    );

    expect(await store.countVectors(generation.generationId), 0);
    expect(
      (await store.getGeneration(generation.generationId))?.status,
      AiEmbeddingIndexGenerationStatus.building,
    );
  });

  test('rejects NaN, infinity and non-unit vectors for an L2 generation',
      () async {
    final generation = _buildingGeneration(dimension: 2);
    await store.createGeneration(generation);

    for (final values in [
      [double.nan, 1.0],
      [double.infinity, 0.0],
      [0.5, 0.5],
      [0.0, 0.0],
    ]) {
      await expectLater(
        store.addVectors(
          generationId: generation.generationId,
          vectors: [_vector('chunk-${values.hashCode}', values)],
        ),
        throwsStateError,
      );
    }

    expect(await store.countVectors(generation.generationId), 0);
  });

  test('rejects finite doubles that overflow the Float32 persistence format',
      () async {
    final generation = _buildingGeneration(
      id: 'generation-float32-overflow',
      normalization: AiEmbeddingNormalization.none,
    );
    await store.createGeneration(generation);

    await expectLater(
      store.addVectors(
        generationId: generation.generationId,
        vectors: [_vector('overflow-chunk', [double.maxFinite, 0.0])],
      ),
      throwsA(isA<StateError>().having(
        (error) => error.message,
        'message',
        'AI_EMBEDDING_VECTOR_FLOAT32_NON_FINITE',
      )),
    );

    expect(await store.countVectors(generation.generationId), 0);
    expect(
      (await store.getGeneration(generation.generationId))?.status,
      AiEmbeddingIndexGenerationStatus.building,
    );
  });

  test('rejects missing or rebound source/chunk rows against the expected manifest',
      () async {
    final generation = _buildingGeneration(dimension: 2);
    await store.createGeneration(generation);
    await store.addVectors(
      generationId: generation.generationId,
      vectors: [_vector('stored-chunk', [0.6, 0.8])],
    );

    await expectLater(
      _markValidating(
        generation,
        store,
        expectedVectors: [_vector('expected-chunk', [0.6, 0.8])],
      ),
      throwsStateError,
    );

    expect(
      (await store.getGeneration(generation.generationId))?.status,
      AiEmbeddingIndexGenerationStatus.building,
    );
  });

  test('does not allow vector writes after a generation enters VALIDATING',
      () async {
    final generation = _buildingGeneration(dimension: 2);
    await store.createGeneration(generation);
    await store.addVectors(
      generationId: generation.generationId,
      vectors: [_vector('chunk-a', [0.6, 0.8])],
    );
    await _markValidating(
      generation,
      store,
      expectedVectors: [_vector('chunk-a', [0.6, 0.8])],
    );

    await expectLater(
      store.addVectors(
        generationId: generation.generationId,
        vectors: [_vector('chunk-b', [0.6, 0.8])],
      ),
      throwsStateError,
    );

    expect(await store.countVectors(generation.generationId), 1);
  });

  test('atomically switches active generation and never mixes vector rows',
      () async {
    final first = _buildingGeneration(id: 'generation-1', dimension: 2);
    await _stageAndActivate(first, store, 'chunk-first');

    final second = _buildingGeneration(id: 'generation-2', dimension: 2);
    await store.createGeneration(second);
    await store.addVectors(
      generationId: second.generationId,
      vectors: [_vector('chunk-second', [0.8, 0.6])],
    );
    await _markValidating(
      second,
      store,
      expectedVectors: [_vector('chunk-second', [0.8, 0.6])],
    );
    final activated = await store.activateGeneration(
      second.generationId,
      expectedActiveGenerationId: first.generationId,
    );

    final previous = await store.getGeneration(first.generationId);
    final snapshot = await store.loadActiveSnapshot();

    expect(activated.status, AiEmbeddingIndexGenerationStatus.active);
    expect(previous?.status, AiEmbeddingIndexGenerationStatus.retired);
    expect(snapshot?.generation.generationId, 'generation-2');
    expect(snapshot?.vectors, hasLength(1));
    expect(snapshot?.vectors.single.chunkId, 'chunk-second');
    expect(snapshot?.vectors.single.values, [closeTo(0.8, 0.00001), closeTo(0.6, 0.00001)]);
    expect(snapshot?.vectors.single.sourceId, 'source-1');
    expect(snapshot?.vectors.single.sourceVersion, 'version-1');
    expect(snapshot?.vectors.single.materialKind, 'lecture');
    expect(snapshot?.vectors.single.title, '测试条文');
    expect(snapshot?.vectors.single.sourceKey, 'shanghan');
    expect(snapshot?.vectors.single.sourceLabel, '伤寒论讲稿');
    expect(snapshot?.vectors.single.assetId, 'assets/shanghan/test.md');
    expect(snapshot?.vectors.single.chapterPath, 'shanghan#chapter:1');
    expect(snapshot?.vectors.single.localBacklink, 'assets/shanghan/test.md');
    expect(snapshot?.vectors.single.hasLocalBacklink, isTrue);
    expect(snapshot?.vectors.single.contentCompleteness, 'unknown');
  });

  test('a failed staged generation leaves the previous active generation intact',
      () async {
    final active = _buildingGeneration(id: 'generation-active');
    await _stageAndActivate(active, store, 'active-chunk');

    final failed = _buildingGeneration(id: 'generation-failed');
    await store.createGeneration(failed);
    await store.addVectors(
      generationId: failed.generationId,
      vectors: [_vector('failed-chunk', [0.6, 0.8])],
    );
    await store.markFailed(failed.generationId);

    final snapshot = await store.loadActiveSnapshot();
    expect(snapshot?.generation.generationId, active.generationId);
    expect(snapshot?.vectors.single.chunkId, 'active-chunk');
    expect(
      (await store.getGeneration(failed.generationId))?.status,
      AiEmbeddingIndexGenerationStatus.failed,
    );
  });

  test('UNKNOWN model identity cannot activate or retire the current index',
      () async {
    final active = _buildingGeneration(id: 'generation-current');
    await _stageAndActivate(active, store, 'current-chunk');

    final unknown = _buildingGeneration(
      id: 'generation-unknown',
      modelFingerprint: 'UNKNOWN',
      tokenizerId: null,
      tokenizerRevision: null,
    );
    await store.createGeneration(unknown);
    await store.addVectors(
      generationId: unknown.generationId,
      vectors: [_vector('unknown-chunk', [0.6, 0.8])],
    );
    await _markValidating(
      unknown,
      store,
      expectedVectors: [_vector('unknown-chunk', [0.6, 0.8])],
    );

    await expectLater(
      store.activateGeneration(
        unknown.generationId,
        expectedActiveGenerationId: active.generationId,
      ),
      throwsStateError,
    );

    expect(
      (await store.getGeneration(active.generationId))?.status,
      AiEmbeddingIndexGenerationStatus.active,
    );
    expect(
      (await store.getGeneration(unknown.generationId))?.status,
      AiEmbeddingIndexGenerationStatus.validating,
    );
    expect(
      (await store.loadActiveSnapshot())?.generation.generationId,
      active.generationId,
    );
  });

  test(
    'activation compare-and-swap rejects a stale expected ACTIVE pointer',
    () async {
      final first = _buildingGeneration(id: 'generation-current');
      await _stageAndActivate(first, store, 'current-chunk');

      final stale = _buildingGeneration(id: 'generation-stale');
      await store.createGeneration(stale);
      await store.addVectors(
        generationId: stale.generationId,
        vectors: [_vector('stale-chunk', [0.6, 0.8])],
      );
      await _markValidating(
        stale,
        store,
        expectedVectors: [_vector('stale-chunk', [0.6, 0.8])],
      );

      await expectLater(
        store.activateGeneration(
          stale.generationId,
          expectedActiveGenerationId: null,
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'AI_EMBEDDING_ACTIVE_GENERATION_CHANGED',
          ),
        ),
      );

      expect(await store.getActiveGenerationId(), first.generationId);
      expect(
        (await store.getGeneration(first.generationId))?.status,
        AiEmbeddingIndexGenerationStatus.active,
      );
      expect(
        (await store.getGeneration(stale.generationId))?.status,
        AiEmbeddingIndexGenerationStatus.validating,
      );

      await store.activateGeneration(
        stale.generationId,
        expectedActiveGenerationId: first.generationId,
      );
      expect(await store.getActiveGenerationId(), stale.generationId);
    },
  );

  test('a BUILDING generation cannot activate directly', () async {
    final active = _buildingGeneration(id: 'generation-active');
    await _stageAndActivate(active, store, 'active-chunk');

    final building = _buildingGeneration(id: 'generation-building');
    await store.createGeneration(building);
    await store.addVectors(
      generationId: building.generationId,
      vectors: [_vector('building-chunk', [0.6, 0.8])],
    );

    await expectLater(
      store.activateGeneration(
        building.generationId,
        expectedActiveGenerationId: active.generationId,
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_GENERATION_NOT_VALIDATING',
        ),
      ),
    );

    expect(
      (await store.getGeneration(building.generationId))?.status,
      AiEmbeddingIndexGenerationStatus.building,
    );
    expect(
      (await store.getGeneration(active.generationId))?.status,
      AiEmbeddingIndexGenerationStatus.active,
    );
    expect(
      (await store.loadActiveSnapshot())?.generation.generationId,
      active.generationId,
    );
  });

  test(
    'a sealed VALIDATING generation with missing stored vectors cannot activate and keeps the prior ACTIVE',
    () async {
      final active = _buildingGeneration(id: 'generation-active');
      await _stageAndActivate(active, store, 'active-chunk');

      final candidate = _buildingGeneration(id: 'generation-candidate');
      await store.createGeneration(candidate);
      await store.addVectors(
        generationId: candidate.generationId,
        vectors: [_vector('candidate-chunk', [0.6, 0.8])],
      );
      await _markValidating(
        candidate,
        store,
        expectedVectors: [_vector('candidate-chunk', [0.6, 0.8])],
      );

      final db = await DatabaseHelper.instance.database;
      final deleted = await db.delete(
        'ai_embedding_vectors',
        where: 'generation_id = ?',
        whereArgs: [candidate.generationId],
      );
      expect(deleted, 1);

      await expectLater(
        store.activateGeneration(
          candidate.generationId,
          expectedActiveGenerationId: active.generationId,
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'AI_EMBEDDING_GENERATION_VECTOR_COUNT_MISMATCH',
          ),
        ),
      );

      expect(
        (await store.getGeneration(candidate.generationId))?.status,
        AiEmbeddingIndexGenerationStatus.validating,
      );
      expect(
        (await store.getGeneration(active.generationId))?.status,
        AiEmbeddingIndexGenerationStatus.active,
      );
      final snapshot = await store.loadActiveSnapshot();
      expect(snapshot?.generation.generationId, active.generationId);
      expect(snapshot?.vectors.single.chunkId, 'active-chunk');
    },
  );

  test('only failed or retired generations can be deleted', () async {
    final active = _buildingGeneration(id: 'generation-active');
    await _stageAndActivate(active, store, 'active-chunk');

    await expectLater(
      store.deleteTerminalGeneration(active.generationId),
      throwsStateError,
    );

    final failed = _buildingGeneration(id: 'generation-failed');
    await store.createGeneration(failed);
    await store.markFailed(failed.generationId);
    await store.deleteTerminalGeneration(failed.generationId);

    expect(await store.getGeneration(failed.generationId), isNull);
    expect(await store.countVectors(failed.generationId), 0);
    expect(
      (await store.loadActiveSnapshot())?.generation.generationId,
      active.generationId,
    );
  });

  test('resumable discovery requires the exact model fingerprint', () async {
    final generation = _buildingGeneration();
    await store.createGeneration(generation);

    Future<AiEmbeddingIndexGeneration?> find(String fingerprint) =>
        store.findResumableGeneration(
          modelConfigId: 'embedding-model-1',
          modelFingerprint: fingerprint,
          dimension: 2,
          normalization: 'l2',
          tokenizerId: 'sentencepiece',
          tokenizerRevision: 'rev-2026-12',
          chunkingVersion: 'core2-paragraph-v1',
          sourceSnapshotHash: List<String>.filled(64, 'a').join(),
          indexSchemaVersion: 1,
        );

    expect(await find('sha256-model-fingerprint'), isNotNull);
    expect(await find(List<String>.filled(64, 'f').join()), isNull);
  });

  test('resumable discovery requires every vector-space identity field',
      () async {
    final generation = _buildingGeneration();
    await store.createGeneration(generation);

    Future<AiEmbeddingIndexGeneration?> find({
      String modelConfigId = 'embedding-model-1',
      String modelFingerprint = 'sha256-model-fingerprint',
      int dimension = 2,
      String normalization = 'l2',
      String tokenizerId = 'sentencepiece',
      String tokenizerRevision = 'rev-2026-12',
      String chunkingVersion = 'core2-paragraph-v1',
      String? sourceSnapshotHash,
      int indexSchemaVersion = 1,
    }) =>
        store.findResumableGeneration(
          modelConfigId: modelConfigId,
          modelFingerprint: modelFingerprint,
          dimension: dimension,
          normalization: normalization,
          tokenizerId: tokenizerId,
          tokenizerRevision: tokenizerRevision,
          chunkingVersion: chunkingVersion,
          sourceSnapshotHash:
              sourceSnapshotHash ?? List<String>.filled(64, 'a').join(),
          indexSchemaVersion: indexSchemaVersion,
        );

    expect((await find())?.generationId, generation.generationId);
    expect(await find(modelConfigId: 'embedding-model-2'), isNull);
    expect(await find(modelFingerprint: 'sha256-other'), isNull);
    expect(await find(dimension: 3), isNull);
    expect(await find(normalization: 'none'), isNull);
    expect(await find(tokenizerId: 'other-tokenizer'), isNull);
    expect(await find(tokenizerRevision: 'rev-other'), isNull);
    expect(await find(chunkingVersion: 'other-chunker'), isNull);
    expect(
      await find(sourceSnapshotHash: List<String>.filled(64, 'b').join()),
      isNull,
    );
    expect(await find(indexSchemaVersion: 2), isNull);
  });

  test('getActiveGeneration reads ACTIVE metadata and rejects an empty ACTIVE',
      () async {
    expect(await store.getActiveGeneration(), isNull);

    final active = _buildingGeneration(id: 'generation-active');
    await _stageAndActivate(active, store, 'active-chunk');
    final metadata = await store.getActiveGeneration();
    expect(metadata?.generationId, active.generationId);
    expect(metadata?.status, AiEmbeddingIndexGenerationStatus.active);
    expect(metadata?.modelFingerprint, active.modelFingerprint);
    expect(metadata?.sourceSnapshotHash, active.sourceSnapshotHash);
    expect(metadata?.indexSchemaVersion, active.indexSchemaVersion);

    final db = await DatabaseHelper.instance.database;
    await db.delete(
      'ai_embedding_vectors',
      where: 'generation_id = ?',
      whereArgs: [active.generationId],
    );
    await expectLater(
      store.getActiveGeneration(),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_ACTIVE_GENERATION_EMPTY',
        ),
      ),
    );
  });

  test(
      'a failed later vector batch leaves the committed prefix durable across reopen',
      () async {
    final generation = _buildingGeneration();
    await store.createGeneration(generation);
    await store.addVectors(
      generationId: generation.generationId,
      vectors: [_vector('chunk-1', [0.6, 0.8])],
    );

    await expectLater(
      store.addVectors(
        generationId: generation.generationId,
        vectors: [
          _vector('chunk-2', [0.6, 0.8]),
          _vector('chunk-3', [double.nan, 1.0]),
        ],
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_VECTOR_NON_FINITE',
        ),
      ),
    );
    expect(await store.countVectors(generation.generationId), 1);

    await DatabaseHelper.closeTestDatabase();
    DatabaseHelper.configureTestDatabase(
      'vector-index.db',
      factory: databaseFactoryFfi,
      directoryPath: directory.path,
    );
    store = AiVectorIndexStore();

    expect(
      (await store.getGeneration(generation.generationId))?.status,
      AiEmbeddingIndexGenerationStatus.building,
    );
    final prefix = await store.loadGenerationVectors(generation.generationId);
    expect(prefix.map((vector) => vector.chunkId).toList(), ['chunk-1']);
    expect(prefix.single.values[0], closeTo(0.6, 1e-6));
    expect(prefix.single.values[1], closeTo(0.8, 1e-6));
    expect(await store.countVectors(generation.generationId), 1);
  });

  test(
      'a sealed VALIDATING candidate preserves the prior ACTIVE across reopen until atomic activation',
      () async {
    final active = _buildingGeneration(id: 'generation-active');
    await _stageAndActivate(active, store, 'active-chunk');

    final candidate = _buildingGeneration(id: 'generation-candidate');
    await store.createGeneration(candidate);
    final vector = _vector('candidate-chunk', [0.6, 0.8]);
    await store.addVectors(
      generationId: candidate.generationId,
      vectors: [vector],
    );
    await _markValidating(
      candidate,
      store,
      expectedVectors: [vector],
    );

    await DatabaseHelper.closeTestDatabase();
    DatabaseHelper.configureTestDatabase(
      'vector-index.db',
      factory: databaseFactoryFfi,
      directoryPath: directory.path,
    );
    store = AiVectorIndexStore();

    expect(
      (await store.getGeneration(candidate.generationId))?.status,
      AiEmbeddingIndexGenerationStatus.validating,
    );
    final before = await store.loadActiveSnapshot();
    expect(before?.generation.generationId, active.generationId);
    expect(before?.vectors.single.chunkId, 'active-chunk');

    final activated = await store.activateGeneration(
      candidate.generationId,
      expectedActiveGenerationId: active.generationId,
    );
    expect(activated.status, AiEmbeddingIndexGenerationStatus.active);
    expect(await store.getActiveGenerationId(), candidate.generationId);
    expect(
      (await store.getGeneration(active.generationId))?.status,
      AiEmbeddingIndexGenerationStatus.retired,
    );
    expect(await store.countVectors(active.generationId), 1);
    expect(await store.countVectors(candidate.generationId), 1);
    final after = await store.loadActiveSnapshot();
    expect(after?.generation.generationId, candidate.generationId);
    expect(after?.vectors.single.chunkId, 'candidate-chunk');
  });

  test(
      'streaming manifest checksum matches the canonical JSON digest for full metadata',
      () async {
    final generation = _buildingGeneration(dimension: 2);
    final vectors = [
      _vector('chunk-a', [0.6, 0.8]),
      AiEmbeddingVectorRecord(
        sourceId: 'source-2',
        sourceVersion: 'version-2',
        materialKind: 'classic_text',
        title: 'quote " slash \\ newline \n 中文',
        sourceKey: 'shanghan',
        sourceLabel: '伤寒论讲稿',
        assetId: null,
        chapterPath: null,
        localBacklink: 'MISSING',
        hasLocalBacklink: false,
        contentCompleteness: 'complete',
        chunkId: 'chunk-b',
        contentHash: List<String>.filled(64, 'c').join(),
        values: const [0.8, 0.6],
      ),
      AiEmbeddingVectorRecord(
        sourceId: 'source-3',
        sourceVersion: 'version-3',
        materialKind: 'lecture',
        title: 'third',
        sourceKey: 'jingui',
        sourceLabel: '金匮讲稿',
        assetId: 'assets/jingui/test.md',
        chapterPath: 'jingui#chapter:2',
        localBacklink: 'assets/jingui/test.md',
        hasLocalBacklink: true,
        contentCompleteness: 'truncated',
        chunkId: 'chunk-c',
        contentHash: List<String>.filled(64, 'd').join(),
        values: const [0.0, 1.0],
      ),
    ];

    expect(
      AiVectorIndexStore.computeManifestChecksum(
        generation: generation,
        vectors: vectors,
      ),
      _legacyManifestChecksum(generation, vectors),
    );
  });

  test('scanStoredVectors streams records one page at a time', () async {
    final generation = _buildingGeneration();
    await store.createGeneration(generation);
    final vectors = [
      _vector('chunk-c', [0.6, 0.8]),
      _vector('chunk-a', [0.8, 0.6]),
      _vector('chunk-b', [0.0, 1.0]),
    ];
    await store.addVectors(
      generationId: generation.generationId,
      vectors: vectors,
    );

    final seenChunkIds = <String>[];
    var peakLive = 0;
    AiVectorIndexStore.debugLiveDecodedVectorObserver = (live) {
      if (live > peakLive) peakLive = live;
    };
    try {
      final scan = await store.scanStoredVectors(
        generation.generationId,
        onRecord: (record) => seenChunkIds.add(record.chunkId),
      );
      expect(scan.count, 3);
      expect(
        scan.checksum,
        AiVectorIndexStore.computeManifestChecksum(
          generation: generation,
          vectors: vectors,
        ),
      );
      expect(seenChunkIds, ['chunk-a', 'chunk-b', 'chunk-c']);
      expect(peakLive, 1);
    } finally {
      AiVectorIndexStore.debugLiveDecodedVectorObserver = null;
    }

    await expectLater(
      store.scanStoredVectors(
        generation.generationId,
        onRecord: (_) => throw StateError('SCAN_REJECTED'),
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'SCAN_REJECTED',
        ),
      ),
    );

    final empty = _buildingGeneration(id: 'generation-empty');
    await store.createGeneration(empty);
    final emptyScan = await store.scanStoredVectors(empty.generationId);
    expect(emptyScan.count, 0);
    expect(
      emptyScan.checksum,
      AiVectorIndexStore.computeManifestChecksum(
        generation: empty,
        vectors: const [],
      ),
    );
  });

  test('sealStoredGeneration validates rows and seals the canonical checksum',
      () async {
    final generation = _buildingGeneration();
    await store.createGeneration(generation);
    final vectors = [
      _vector('chunk-a', [0.6, 0.8]),
      _vector('chunk-b', [0.8, 0.6]),
    ];
    await store.addVectors(
      generationId: generation.generationId,
      vectors: vectors,
    );

    final seenChunkIds = <String>[];
    final sealed = await store.sealStoredGeneration(
      generation.generationId,
      expectedVectorCount: vectors.length,
      onRecord: (record) => seenChunkIds.add(record.chunkId),
    );
    expect(sealed.status, AiEmbeddingIndexGenerationStatus.validating);
    expect(seenChunkIds, ['chunk-a', 'chunk-b']);

    final db = await DatabaseHelper.instance.database;
    final manifest = await db.query(
      'ai_embedding_index_generations',
      columns: ['expected_vector_count', 'expected_manifest_checksum'],
      where: 'generation_id = ?',
      whereArgs: [generation.generationId],
    );
    expect(manifest.single['expected_vector_count'], vectors.length);
    expect(
      manifest.single['expected_manifest_checksum'],
      AiVectorIndexStore.computeManifestChecksum(
        generation: generation,
        vectors: vectors,
      ),
    );

    final activated = await store.activateGeneration(
      generation.generationId,
      expectedActiveGenerationId: null,
    );
    expect(activated.status, AiEmbeddingIndexGenerationStatus.active);
    await expectLater(
      store.scanStoredVectors(generation.generationId),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_GENERATION_NOT_RESUMABLE',
        ),
      ),
    );
  });

  test('sealStoredGeneration rejects count and identity mismatches', () async {
    final generation = _buildingGeneration();
    await store.createGeneration(generation);
    await store.addVectors(
      generationId: generation.generationId,
      vectors: [_vector('chunk-a', [0.6, 0.8])],
    );

    await expectLater(
      store.sealStoredGeneration(
        generation.generationId,
        expectedVectorCount: 2,
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_GENERATION_VECTOR_COUNT_MISMATCH',
        ),
      ),
    );
    expect(
      (await store.getGeneration(generation.generationId))?.status,
      AiEmbeddingIndexGenerationStatus.building,
    );

    await expectLater(
      store.sealStoredGeneration(
        generation.generationId,
        expectedVectorCount: 1,
        onRecord: (_) => throw StateError('IDENTITY_REJECTED'),
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'IDENTITY_REJECTED',
        ),
      ),
    );
    expect(
      (await store.getGeneration(generation.generationId))?.status,
      AiEmbeddingIndexGenerationStatus.building,
    );

    await expectLater(
      store.sealStoredGeneration(
        generation.generationId,
        expectedVectorCount: 0,
      ),
      throwsArgumentError,
    );
  });

  test('sealAndActivateGeneration seals, verifies identity and activates in one transaction',
      () async {
    final active = _buildingGeneration(id: 'generation-active');
    await _stageAndActivate(active, store, 'active-chunk');

    final candidate = _buildingGeneration(id: 'generation-combined');
    await store.createGeneration(candidate);
    final vectors = [
      _vector('chunk-b', [0.8, 0.6]),
      _vector('chunk-a', [0.6, 0.8]),
    ];
    await store.addVectors(
      generationId: candidate.generationId,
      vectors: vectors,
    );

    final seenChunkIds = <String>[];
    var peakLive = 0;
    AiVectorIndexStore.debugLiveDecodedVectorObserver = (live) {
      if (live > peakLive) peakLive = live;
    };
    try {
      final activated = await store.sealAndActivateGeneration(
        candidate.generationId,
        expectedVectorCount: vectors.length,
        expectedActiveGenerationId: active.generationId,
        onRecord: (record) => seenChunkIds.add(record.chunkId),
      );
      expect(activated.status, AiEmbeddingIndexGenerationStatus.active);
    } finally {
      AiVectorIndexStore.debugLiveDecodedVectorObserver = null;
    }
    expect(seenChunkIds, ['chunk-a', 'chunk-b']);
    expect(peakLive, 1);
    expect(await store.getActiveGenerationId(), candidate.generationId);
    expect(
      (await store.getGeneration(active.generationId))?.status,
      AiEmbeddingIndexGenerationStatus.retired,
    );
    final db = await DatabaseHelper.instance.database;
    final manifest = await db.query(
      'ai_embedding_index_generations',
      columns: ['expected_vector_count', 'expected_manifest_checksum'],
      where: 'generation_id = ?',
      whereArgs: [candidate.generationId],
    );
    expect(manifest.single['expected_vector_count'], vectors.length);
    expect(
      manifest.single['expected_manifest_checksum'],
      AiVectorIndexStore.computeManifestChecksum(
        generation: candidate,
        vectors: vectors,
      ),
    );
    expect(await store.countVectors(active.generationId), 1);
  });

  test('sealAndActivateGeneration rolls back on identity, count or CAS failure',
      () async {
    final active = _buildingGeneration(id: 'generation-active');
    await _stageAndActivate(active, store, 'active-chunk');

    final candidate = _buildingGeneration(id: 'generation-combined');
    await store.createGeneration(candidate);
    final vectors = [_vector('chunk-a', [0.6, 0.8])];
    await store.addVectors(
      generationId: candidate.generationId,
      vectors: vectors,
    );

    Future<void> expectStillBuildingAndActiveUnchanged() async {
      expect(
        (await store.getGeneration(candidate.generationId))?.status,
        AiEmbeddingIndexGenerationStatus.building,
      );
      expect(await store.getActiveGenerationId(), active.generationId);
      final db = await DatabaseHelper.instance.database;
      final manifest = await db.query(
        'ai_embedding_index_generations',
        columns: ['expected_vector_count', 'expected_manifest_checksum'],
        where: 'generation_id = ?',
        whereArgs: [candidate.generationId],
      );
      expect(manifest.single['expected_vector_count'], isNull);
      expect(manifest.single['expected_manifest_checksum'], isNull);
    }

    await expectLater(
      store.sealAndActivateGeneration(
        candidate.generationId,
        expectedVectorCount: vectors.length,
        expectedActiveGenerationId: active.generationId,
        onRecord: (_) => throw StateError('IDENTITY_REJECTED'),
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'IDENTITY_REJECTED',
        ),
      ),
    );
    await expectStillBuildingAndActiveUnchanged();

    await expectLater(
      store.sealAndActivateGeneration(
        candidate.generationId,
        expectedVectorCount: 2,
        expectedActiveGenerationId: active.generationId,
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_GENERATION_VECTOR_COUNT_MISMATCH',
        ),
      ),
    );
    await expectStillBuildingAndActiveUnchanged();

    await expectLater(
      store.sealAndActivateGeneration(
        candidate.generationId,
        expectedVectorCount: vectors.length,
        expectedActiveGenerationId: null,
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'AI_EMBEDDING_ACTIVE_GENERATION_CHANGED',
        ),
      ),
    );
    await expectStillBuildingAndActiveUnchanged();

    await expectLater(
      store.sealAndActivateGeneration(
        candidate.generationId,
        expectedVectorCount: 0,
        expectedActiveGenerationId: active.generationId,
      ),
      throwsArgumentError,
    );

    final activated = await store.sealAndActivateGeneration(
      candidate.generationId,
      expectedVectorCount: vectors.length,
      expectedActiveGenerationId: active.generationId,
    );
    expect(activated.status, AiEmbeddingIndexGenerationStatus.active);
    expect(await store.getActiveGenerationId(), candidate.generationId);
  });

  test('activateGeneration validates stored identity in the activation scan',
      () async {
    final candidate = _buildingGeneration(id: 'generation-validating');
    await store.createGeneration(candidate);
    final vectors = [
      _vector('chunk-a', [0.6, 0.8]),
      _vector('chunk-b', [0.8, 0.6]),
    ];
    await store.addVectors(
      generationId: candidate.generationId,
      vectors: vectors,
    );
    await _markValidating(candidate, store, expectedVectors: vectors);

    await expectLater(
      store.activateGeneration(
        candidate.generationId,
        expectedActiveGenerationId: null,
        onRecord: (_) => throw StateError('ACTIVATION_IDENTITY_REJECTED'),
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'ACTIVATION_IDENTITY_REJECTED',
        ),
      ),
    );
    expect(
      (await store.getGeneration(candidate.generationId))?.status,
      AiEmbeddingIndexGenerationStatus.validating,
    );
    expect(await store.getActiveGeneration(), isNull);

    final seenChunkIds = <String>[];
    final activated = await store.activateGeneration(
      candidate.generationId,
      expectedActiveGenerationId: null,
      onRecord: (record) => seenChunkIds.add(record.chunkId),
    );
    expect(activated.status, AiEmbeddingIndexGenerationStatus.active);
    expect(seenChunkIds, ['chunk-a', 'chunk-b']);
    expect(await store.getActiveGenerationId(), candidate.generationId);
  });

  test('scanStoredVectors can skip the manifest checksum for prefix validation',
      () async {
    final generation = _buildingGeneration();
    await store.createGeneration(generation);
    final vectors = [
      _vector('chunk-c', [0.6, 0.8]),
      _vector('chunk-a', [0.8, 0.6]),
      _vector('chunk-b', [0.0, 1.0]),
    ];
    await store.addVectors(
      generationId: generation.generationId,
      vectors: vectors,
    );

    final seenChunkIds = <String>[];
    final scan = await store.scanStoredVectors(
      generation.generationId,
      onRecord: (record) => seenChunkIds.add(record.chunkId),
      computeChecksum: false,
    );
    expect(scan.count, 3);
    expect(scan.checksum, isEmpty);
    expect(seenChunkIds, ['chunk-a', 'chunk-b', 'chunk-c']);
  });
}

String _legacyManifestChecksum(
  AiEmbeddingIndexGeneration generation,
  List<AiEmbeddingVectorRecord> vectors,
) {
  final ordered = List<AiEmbeddingVectorRecord>.of(vectors)
    ..sort((a, b) => a.chunkId.compareTo(b.chunkId));
  final seenChunkIds = <String>{};
  final manifest = ordered.map((vector) {
    if (!seenChunkIds.add(vector.chunkId)) {
      throw ArgumentError('AI_EMBEDDING_MANIFEST_DUPLICATE_CHUNK_ID');
    }
    final data = ByteData(vector.values.length * 4);
    for (var index = 0; index < vector.values.length; index++) {
      data.setFloat32(index * 4, vector.values[index], Endian.little);
    }
    final bytes = data.buffer.asUint8List();
    return <String, Object?>{
      'sourceId': vector.sourceId,
      'sourceVersion': vector.sourceVersion,
      'materialKind': vector.materialKind,
      'title': vector.title,
      'sourceKey': vector.sourceKey,
      'sourceLabel': vector.sourceLabel,
      'assetId': vector.assetId,
      'chapterPath': vector.chapterPath,
      'localBacklink': vector.localBacklink,
      'hasLocalBacklink': vector.hasLocalBacklink,
      'contentCompleteness': vector.contentCompleteness,
      'chunkId': vector.chunkId,
      'contentHash': vector.contentHash,
      'dimension': generation.dimension,
      'vectorF32LeBase64': base64Encode(bytes),
    };
  }).toList(growable: false);
  final generationManifest = <String, Object?>{
    'generationId': generation.generationId,
    'modelConfigId': generation.modelConfigId,
    'modelFingerprint': generation.modelFingerprint,
    'dimension': generation.dimension,
    'normalization': generation.normalization.name,
    'tokenizerId': generation.tokenizerId,
    'tokenizerRevision': generation.tokenizerRevision,
    'chunkingVersion': generation.chunkingVersion,
    'sourceSnapshotHash': generation.sourceSnapshotHash,
    'indexSchemaVersion': generation.indexSchemaVersion,
    'vectors': manifest,
  };
  return sha256
      .convert(utf8.encode(jsonEncode(generationManifest)))
      .toString();
}

Future<void> _markValidating(
  AiEmbeddingIndexGeneration generation,
  AiVectorIndexStore store, {
  required List<AiEmbeddingVectorRecord> expectedVectors,
}) async {
  await store.markValidating(
    generation.generationId,
    expectedVectorCount: expectedVectors.length,
    expectedManifestChecksum: AiVectorIndexStore.computeManifestChecksum(
      generation: generation,
      vectors: expectedVectors,
    ),
  );
}

Future<void> _stageAndActivate(
  AiEmbeddingIndexGeneration generation,
  AiVectorIndexStore store,
  String chunkId,
) async {
  await store.createGeneration(generation);
  await store.addVectors(
    generationId: generation.generationId,
    vectors: [_vector(chunkId, [0.6, 0.8])],
  );
  await _markValidating(
    generation,
    store,
    expectedVectors: [_vector(chunkId, [0.6, 0.8])],
  );
  await store.activateGeneration(
    generation.generationId,
    expectedActiveGenerationId: await store.getActiveGenerationId(),
  );
}

AiEmbeddingIndexGeneration _buildingGeneration({
  String id = 'generation-1',
  String modelFingerprint = 'sha256-model-fingerprint',
  String? tokenizerId = 'sentencepiece',
  String? tokenizerRevision = 'rev-2026-12',
  int dimension = 2,
  AiEmbeddingNormalization normalization = AiEmbeddingNormalization.l2,
}) {
  return AiEmbeddingIndexGeneration(
    generationId: id,
    modelConfigId: 'embedding-model-1',
    modelFingerprint: modelFingerprint,
    dimension: dimension,
    normalization: normalization,
    tokenizerId: tokenizerId,
    tokenizerRevision: tokenizerRevision,
    chunkingVersion: 'core2-paragraph-v1',
    sourceSnapshotHash: List<String>.filled(64, 'a').join(),
    indexSchemaVersion: 1,
    status: AiEmbeddingIndexGenerationStatus.building,
    createdAt: DateTime.utc(2026, 12, 4, 12),
  );
}

AiEmbeddingVectorRecord _vector(String chunkId, List<double> values) {
  return AiEmbeddingVectorRecord(
    sourceId: 'source-1',
    sourceVersion: 'version-1',
    materialKind: 'lecture',
    title: '测试条文',
    sourceKey: 'shanghan',
    sourceLabel: '伤寒论讲稿',
    assetId: 'assets/shanghan/test.md',
    chapterPath: 'shanghan#chapter:1',
    localBacklink: 'assets/shanghan/test.md',
    hasLocalBacklink: true,
    contentCompleteness: 'unknown',
    chunkId: chunkId,
    contentHash: List<String>.filled(64, 'b').join(),
    values: values,
  );
}
