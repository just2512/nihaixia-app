import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'package:sqflite/sqflite.dart';

import '../data/database_helper.dart';
import '../models/ai_embedding_index_generation.dart';

/// One embedding row tied to an immutable source chunk identity.
class AiEmbeddingVectorRecord {
  AiEmbeddingVectorRecord({
    required this.sourceId,
    required this.sourceVersion,
    required this.materialKind,
    required this.title,
    required this.sourceKey,
    required this.sourceLabel,
    this.assetId,
    this.chapterPath,
    required this.localBacklink,
    required this.hasLocalBacklink,
    required this.contentCompleteness,
    required this.chunkId,
    required this.contentHash,
    required List<double> values,
  }) : values = List<double>.unmodifiable(values) {
    _requireCanonicalText(sourceId, 'sourceId');
    _requireCanonicalText(sourceVersion, 'sourceVersion');
    _requireCanonicalText(materialKind, 'materialKind');
    _requireCanonicalText(title, 'title');
    _requireCanonicalText(sourceKey, 'sourceKey');
    _requireCanonicalText(sourceLabel, 'sourceLabel');
    _requireCanonicalText(localBacklink, 'localBacklink');
    _requireCanonicalText(chunkId, 'chunkId');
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
    if (!_sha256Pattern.hasMatch(contentHash)) {
      throw ArgumentError.value(
        contentHash,
        'contentHash',
        'Must be a lowercase SHA-256 hex digest',
      );
    }
    if (this.values.isEmpty) {
      throw ArgumentError.value(values, 'values', 'Must not be empty');
    }
  }

  static final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}
  static void _requireCanonicalText(String value, String field) {
    if (value.trim().isEmpty || value != value.trim()) {
      throw ArgumentError.value(value, field, 'Must be non-empty and trimmed');
    }
  }
}

/// A read snapshot always contains vectors from exactly one active generation.
class AiActiveEmbeddingIndexSnapshot {
  AiActiveEmbeddingIndexSnapshot({
    required this.generation,
    required List<AiEmbeddingVectorRecord> vectors,
  }) : vectors = List<AiEmbeddingVectorRecord>.unmodifiable(vectors);

  final AiEmbeddingIndexGeneration generation;
  final List<AiEmbeddingVectorRecord> vectors;
}

/// SQLite persistence for staged Embedding index generations.
///
/// Generation activation is a single database transaction. A failed build or
/// failed activation leaves the previous ACTIVE generation available.
class AiVectorIndexStore {
  AiVectorIndexStore({DatabaseHelper? databaseHelper})
      : _databaseHelper = databaseHelper ?? DatabaseHelper.instance;

  static const String _generationsTable = 'ai_embedding_index_generations';
  static const String _vectorsTable = 'ai_embedding_vectors';
  static const double _l2Tolerance = 0.001;

  final DatabaseHelper _databaseHelper;

  Future<void> createGeneration(
    AiEmbeddingIndexGeneration generation,
  ) async {
    if (generation.status != AiEmbeddingIndexGenerationStatus.building) {
      throw ArgumentError(
        'A new embedding generation must start in BUILDING state',
      );
    }
    final db = await _databaseHelper.database;
    await db.insert(
      _generationsTable,
      _generationToRow(generation),
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
  }

  Future<AiEmbeddingIndexGeneration?> getGeneration(
    String generationId,
  ) async {
    final db = await _databaseHelper.database;
    return _loadGeneration(db, generationId);
  }

  Future<int> countVectors(String generationId) async {
    final db = await _databaseHelper.database;
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS count FROM $_vectorsTable WHERE generation_id = ?',
      [generationId],
    );
    return rows.single['count'] as int;
  }

  /// Writes a complete batch only while its generation is BUILDING.
  ///
  /// Every vector is encoded as Float32 little-endian. Any invalid row or
  /// duplicate chunk ID aborts the transaction, so a partial batch is never
  /// visible.
  Future<void> addVectors({
    required String generationId,
    required List<AiEmbeddingVectorRecord> vectors,
  }) async {
    if (vectors.isEmpty) {
      throw ArgumentError.value(vectors, 'vectors', 'Batch must not be empty');
    }
    final db = await _databaseHelper.database;
    await db.transaction((txn) async {
      final generation = await _requireGeneration(txn, generationId);
      if (generation.status != AiEmbeddingIndexGenerationStatus.building) {
        throw StateError('AI_EMBEDDING_GENERATION_NOT_BUILDING');
      }
      for (final vector in vectors) {
        final bytes = _encodeVector(vector.values, generation);
        await txn.insert(
          _vectorsTable,
          {
            'generation_id': generationId,
            'source_id': vector.sourceId,
            'source_version': vector.sourceVersion,
            'material_kind': vector.materialKind,
            'title': vector.title,
            'source_key': vector.sourceKey,
            'source_label': vector.sourceLabel,
            'asset_id': vector.assetId,
            'chapter_path': vector.chapterPath,
            'local_backlink': vector.localBacklink,
            'has_local_backlink': vector.hasLocalBacklink ? 1 : 0,
            'content_completeness': vector.contentCompleteness,
            'chunk_id': vector.chunkId,
            'content_hash': vector.contentHash,
            'dimension': generation.dimension,
            'vector_f32le': bytes,
          },
          conflictAlgorithm: ConflictAlgorithm.abort,
        );
      }
    });
  }

  /// Seals BUILDING with the expected vector count and manifest checksum.
  ///
  /// The checksum must be calculated from the canonical source/chunk manifest
  /// and the Float32 values intended for this generation. The count and checksum
  /// are stored atomically with VALIDATING, so an interrupted build cannot be
  /// mistaken for a complete generation.
  Future<AiEmbeddingIndexGeneration> markValidating(
    String generationId, {
    required int expectedVectorCount,
    required String expectedManifestChecksum,
  }) async {
    if (expectedVectorCount <= 0 ||
        !_sha256Pattern.hasMatch(expectedManifestChecksum)) {
      throw ArgumentError('AI_EMBEDDING_MANIFEST_CONTRACT_INVALID');
    }
    final db = await _databaseHelper.database;
    return db.transaction((txn) async {
      final current = await _requireGeneration(txn, generationId);
      final next = current.transitionTo(
        AiEmbeddingIndexGenerationStatus.validating,
      );
      await _assertStoredVectorsValid(
        txn,
        current,
        expectedVectorCount: expectedVectorCount,
        expectedManifestChecksum: expectedManifestChecksum,
      );
      await _updateStatus(
        txn,
        generationId,
        current.status,
        next.status,
        additionalValues: {
          'expected_vector_count': expectedVectorCount,
          'expected_manifest_checksum': expectedManifestChecksum,
        },
      );
      return next;
    });
  }

  /// Atomically retires the previous ACTIVE generation and activates [generationId].
  ///
  /// SQLite rolls back both status updates if either transition fails.
  Future<AiEmbeddingIndexGeneration> activateGeneration(
    String generationId,
  ) async {
    final db = await _databaseHelper.database;
    return db.transaction((txn) async {
      final candidate = await _requireGeneration(txn, generationId);
      if (candidate.status != AiEmbeddingIndexGenerationStatus.validating) {
        throw StateError('AI_EMBEDDING_GENERATION_NOT_VALIDATING');
      }

      final activated = candidate.transitionTo(
        AiEmbeddingIndexGenerationStatus.active,
      );
      final manifestRows = await txn.query(
        _generationsTable,
        columns: ['expected_vector_count', 'expected_manifest_checksum'],
        where: 'generation_id = ?',
        whereArgs: [generationId],
        limit: 1,
      );
      if (manifestRows.isEmpty ||
          manifestRows.single['expected_vector_count'] is! int ||
          manifestRows.single['expected_manifest_checksum'] is! String) {
        throw StateError('AI_EMBEDDING_GENERATION_MANIFEST_NOT_SEALED');
      }
      await _assertStoredVectorsValid(
        txn,
        candidate,
        expectedVectorCount:
            manifestRows.single['expected_vector_count'] as int,
        expectedManifestChecksum:
            manifestRows.single['expected_manifest_checksum'] as String,
      );

      final activeRows = await txn.query(
        _generationsTable,
        where: 'status = ?',
        whereArgs: [AiEmbeddingIndexGenerationStatus.active.name],
        limit: 2,
      );
      if (activeRows.length > 1) {
        throw StateError('AI_EMBEDDING_MULTIPLE_ACTIVE_GENERATIONS');
      }
      if (activeRows.isNotEmpty) {
        final previous = _generationFromRow(activeRows.single);
        final retired = previous.transitionTo(
          AiEmbeddingIndexGenerationStatus.retired,
        );
        await _updateStatus(
          txn,
          previous.generationId,
          previous.status,
          retired.status,
        );
      }

      await _updateStatus(
        txn,
        generationId,
        candidate.status,
        activated.status,
      );
      return activated;
    });
  }

  /// Marks an incomplete staged generation FAILED without touching the active one.
  Future<AiEmbeddingIndexGeneration> markFailed(
    String generationId,
  ) async {
    final db = await _databaseHelper.database;
    return db.transaction((txn) async {
      final current = await _requireGeneration(txn, generationId);
      final next = current.transitionTo(
        AiEmbeddingIndexGenerationStatus.failed,
      );
      await _updateStatus(
        txn,
        generationId,
        current.status,
        next.status,
      );
      return next;
    });
  }

  /// Returns the current active generation and only its own vector rows.
  Future<AiActiveEmbeddingIndexSnapshot?> loadActiveSnapshot() async {
    final db = await _databaseHelper.database;
    return db.transaction((txn) async {
      final activeRows = await txn.query(
        _generationsTable,
        where: 'status = ?',
        whereArgs: [AiEmbeddingIndexGenerationStatus.active.name],
        limit: 2,
      );
      if (activeRows.isEmpty) return null;
      if (activeRows.length > 1) {
        throw StateError('AI_EMBEDDING_MULTIPLE_ACTIVE_GENERATIONS');
      }

      final generation = _generationFromRow(activeRows.single);
      final rows = await txn.query(
        _vectorsTable,
        where: 'generation_id = ?',
        whereArgs: [generation.generationId],
        orderBy: 'source_id, source_version, chunk_id',
      );
      if (rows.isEmpty) {
        throw StateError('AI_EMBEDDING_ACTIVE_GENERATION_EMPTY');
      }
      final vectors = rows
          .map((row) => _vectorFromRow(row, generation))
          .toList(growable: false);
      return AiActiveEmbeddingIndexSnapshot(
        generation: generation,
        vectors: vectors,
      );
    });
  }

  /// Deletes only terminal generations. ACTIVE and in-progress generations
  /// remain available for query or recovery.
  Future<void> deleteTerminalGeneration(String generationId) async {
    final db = await _databaseHelper.database;
    await db.transaction((txn) async {
      final generation = await _requireGeneration(txn, generationId);
      final terminal = generation.status ==
              AiEmbeddingIndexGenerationStatus.failed ||
          generation.status == AiEmbeddingIndexGenerationStatus.retired;
      if (!terminal) {
        throw StateError('AI_EMBEDDING_GENERATION_NOT_TERMINAL');
      }
      await txn.delete(
        _vectorsTable,
        where: 'generation_id = ?',
        whereArgs: [generationId],
      );
      final deleted = await txn.delete(
        _generationsTable,
        where: 'generation_id = ? AND status = ?',
        whereArgs: [generationId, generation.status.name],
      );
      if (deleted != 1) {
        throw StateError('AI_EMBEDDING_GENERATION_DELETE_CONFLICT');
      }
    });
  }

  Future<AiEmbeddingIndexGeneration> _requireGeneration(
    DatabaseExecutor executor,
    String generationId,
  ) async {
    final generation = await _loadGeneration(executor, generationId);
    if (generation == null) {
      throw StateError('AI_EMBEDDING_GENERATION_NOT_FOUND');
    }
    return generation;
  }

  Future<AiEmbeddingIndexGeneration?> _loadGeneration(
    DatabaseExecutor executor,
    String generationId,
  ) async {
    final rows = await executor.query(
      _generationsTable,
      where: 'generation_id = ?',
      whereArgs: [generationId],
      limit: 1,
    );
    return rows.isEmpty ? null : _generationFromRow(rows.single);
  }

  Future<void> _assertStoredVectorsValid(
    DatabaseExecutor executor,
    AiEmbeddingIndexGeneration generation, {
    required int expectedVectorCount,
    required String expectedManifestChecksum,
  }) async {
    final rows = await executor.query(
      _vectorsTable,
      where: 'generation_id = ?',
      whereArgs: [generation.generationId],
      orderBy: 'chunk_id',
    );
    if (rows.length != expectedVectorCount) {
      throw StateError('AI_EMBEDDING_GENERATION_VECTOR_COUNT_MISMATCH');
    }
    if (rows.isEmpty) {
      throw StateError('AI_EMBEDDING_GENERATION_VECTORS_INVALID');
    }
    final vectors = rows
        .map((row) => _vectorFromRow(row, generation))
        .toList(growable: false);
    final actualChecksum = computeManifestChecksum(
      generation: generation,
      vectors: vectors,
    );
    if (actualChecksum != expectedManifestChecksum) {
      throw StateError('AI_EMBEDDING_GENERATION_MANIFEST_CHECKSUM_MISMATCH');
    }
  }

  /// Stable digest over source identity, locator metadata, chunk/content hashes
  /// and the exact Float32 little-endian bytes stored for each vector.
  ///
  /// The caller must derive [vectors] from the complete expected local-source
  /// snapshot. Comparing this value with the persisted rows detects omitted,
  /// unexpected or re-bound source/chunk records before activation.
  static String computeManifestChecksum({
    required AiEmbeddingIndexGeneration generation,
    required List<AiEmbeddingVectorRecord> vectors,
  }) {
    final ordered = List<AiEmbeddingVectorRecord>.of(vectors)
      ..sort((a, b) => a.chunkId.compareTo(b.chunkId));
    final seenChunkIds = <String>{};
    final manifest = ordered.map((vector) {
      if (!seenChunkIds.add(vector.chunkId)) {
        throw ArgumentError('AI_EMBEDDING_MANIFEST_DUPLICATE_CHUNK_ID');
      }
      final bytes = _encodeVector(vector.values, generation);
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

  static final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}
  Future<void> _updateStatus(
    DatabaseExecutor executor,
    String generationId,
    AiEmbeddingIndexGenerationStatus expected,
    AiEmbeddingIndexGenerationStatus next, {
    Map<String, Object?> additionalValues = const {},
  }) async {
    final changed = await executor.update(
      _generationsTable,
      {...additionalValues, 'status': next.name},
      where: 'generation_id = ? AND status = ?',
      whereArgs: [generationId, expected.name],
    );
    if (changed != 1) {
      throw StateError('AI_EMBEDDING_GENERATION_STATUS_CONFLICT');
    }
  }

  static Uint8List _encodeVector(
    List<double> values,
    AiEmbeddingIndexGeneration generation,
  ) {
    if (values.length != generation.dimension) {
      throw StateError('AI_EMBEDDING_DIMENSION_MISMATCH');
    }
    var squaredNorm = 0.0;
    for (final value in values) {
      if (!value.isFinite) {
        throw StateError('AI_EMBEDDING_VECTOR_NON_FINITE');
      }
      squaredNorm += value * value;
    }
    if (generation.normalization == AiEmbeddingNormalization.l2) {
      final norm = math.sqrt(squaredNorm);
      if (norm == 0 || (norm - 1).abs() > _l2Tolerance) {
        throw StateError('AI_EMBEDDING_VECTOR_NORMALIZATION_MISMATCH');
      }
    }

    final data = ByteData(values.length * 4);
    for (var index = 0; index < values.length; index++) {
      data.setFloat32(index * 4, values[index], Endian.little);
    }
    return data.buffer.asUint8List();
  }

  AiEmbeddingVectorRecord _vectorFromRow(
    Map<String, Object?> row,
    AiEmbeddingIndexGeneration generation,
  ) {
    final raw = row['vector_f32le'];
    if (raw is! List<int> ||
        row['dimension'] != generation.dimension ||
        raw.length != generation.dimension * 4) {
      throw StateError('AI_EMBEDDING_VECTOR_STORAGE_CORRUPT');
    }
    final bytes = Uint8List.fromList(raw);
    final data = ByteData.sublistView(bytes);
    final values = List<double>.generate(
      generation.dimension,
      (index) => data.getFloat32(index * 4, Endian.little),
      growable: false,
    );
    _encodeVector(values, generation);
    final hasLocalBacklink = row['has_local_backlink'] == 1;
    return AiEmbeddingVectorRecord(
      sourceId: row['source_id'] as String,
      sourceVersion: row['source_version'] as String,
      materialKind: row['material_kind'] as String,
      title: row['title'] as String,
      sourceKey: row['source_key'] as String,
      sourceLabel: row['source_label'] as String,
      assetId: row['asset_id'] as String?,
      chapterPath: row['chapter_path'] as String?,
      localBacklink: row['local_backlink'] as String,
      hasLocalBacklink: hasLocalBacklink,
      contentCompleteness: row['content_completeness'] as String,
      chunkId: row['chunk_id'] as String,
      contentHash: row['content_hash'] as String,
      values: values,
    );
  }

  Map<String, Object?> _generationToRow(
    AiEmbeddingIndexGeneration generation,
  ) {
    return {
      'generation_id': generation.generationId,
      'model_config_id': generation.modelConfigId,
      'model_fingerprint': generation.modelFingerprint,
      'dimension': generation.dimension,
      'normalization': generation.normalization.name,
      'tokenizer_id': generation.tokenizerId,
      'tokenizer_revision': generation.tokenizerRevision,
      'chunking_version': generation.chunkingVersion,
      'source_snapshot_hash': generation.sourceSnapshotHash,
      'index_schema_version': generation.indexSchemaVersion,
      'status': generation.status.name,
      'created_at': generation.createdAt.toIso8601String(),
    };
  }

  AiEmbeddingIndexGeneration _generationFromRow(
    Map<String, Object?> row,
  ) {
    return AiEmbeddingIndexGeneration.fromJson({
      'generationId': row['generation_id'],
      'modelConfigId': row['model_config_id'],
      'modelFingerprint': row['model_fingerprint'],
      'dimension': row['dimension'],
      'normalization': row['normalization'],
      'tokenizerId': row['tokenizer_id'],
      'tokenizerRevision': row['tokenizer_revision'],
      'chunkingVersion': row['chunking_version'],
      'sourceSnapshotHash': row['source_snapshot_hash'],
      'indexSchemaVersion': row['index_schema_version'],
      'status': row['status'],
      'createdAt': row['created_at'],
    });
  }
}
);

  final String sourceId;
  final String sourceVersion;
  final String materialKind;
  final String title;
  final String sourceKey;
  final String sourceLabel;
  final String? assetId;
  final String? chapterPath;
  final String localBacklink;
  final bool hasLocalBacklink;
  final String contentCompleteness;
  final String chunkId;
  final String contentHash;
  final List<double> values;

  static void _requireCanonicalText(String value, String field) {
    if (value.trim().isEmpty || value != value.trim()) {
      throw ArgumentError.value(value, field, 'Must be non-empty and trimmed');
    }
  }
}

/// A read snapshot always contains vectors from exactly one active generation.
class AiActiveEmbeddingIndexSnapshot {
  AiActiveEmbeddingIndexSnapshot({
    required this.generation,
    required List<AiEmbeddingVectorRecord> vectors,
  }) : vectors = List<AiEmbeddingVectorRecord>.unmodifiable(vectors);

  final AiEmbeddingIndexGeneration generation;
  final List<AiEmbeddingVectorRecord> vectors;
}

/// SQLite persistence for staged Embedding index generations.
///
/// Generation activation is a single database transaction. A failed build or
/// failed activation leaves the previous ACTIVE generation available.
class AiVectorIndexStore {
  AiVectorIndexStore({DatabaseHelper? databaseHelper})
      : _databaseHelper = databaseHelper ?? DatabaseHelper.instance;

  static const String _generationsTable = 'ai_embedding_index_generations';
  static const String _vectorsTable = 'ai_embedding_vectors';
  static const double _l2Tolerance = 0.001;

  final DatabaseHelper _databaseHelper;

  Future<void> createGeneration(
    AiEmbeddingIndexGeneration generation,
  ) async {
    if (generation.status != AiEmbeddingIndexGenerationStatus.building) {
      throw ArgumentError(
        'A new embedding generation must start in BUILDING state',
      );
    }
    final db = await _databaseHelper.database;
    await db.insert(
      _generationsTable,
      _generationToRow(generation),
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
  }

  Future<AiEmbeddingIndexGeneration?> getGeneration(
    String generationId,
  ) async {
    final db = await _databaseHelper.database;
    return _loadGeneration(db, generationId);
  }

  Future<int> countVectors(String generationId) async {
    final db = await _databaseHelper.database;
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS count FROM $_vectorsTable WHERE generation_id = ?',
      [generationId],
    );
    return rows.single['count'] as int;
  }

  /// Writes a complete batch only while its generation is BUILDING.
  ///
  /// Every vector is encoded as Float32 little-endian. Any invalid row or
  /// duplicate chunk ID aborts the transaction, so a partial batch is never
  /// visible.
  Future<void> addVectors({
    required String generationId,
    required List<AiEmbeddingVectorRecord> vectors,
  }) async {
    if (vectors.isEmpty) {
      throw ArgumentError.value(vectors, 'vectors', 'Batch must not be empty');
    }
    final db = await _databaseHelper.database;
    await db.transaction((txn) async {
      final generation = await _requireGeneration(txn, generationId);
      if (generation.status != AiEmbeddingIndexGenerationStatus.building) {
        throw StateError('AI_EMBEDDING_GENERATION_NOT_BUILDING');
      }
      for (final vector in vectors) {
        final bytes = _encodeVector(vector.values, generation);
        await txn.insert(
          _vectorsTable,
          {
            'generation_id': generationId,
            'source_id': vector.sourceId,
            'source_version': vector.sourceVersion,
            'chunk_id': vector.chunkId,
            'content_hash': vector.contentHash,
            'dimension': generation.dimension,
            'vector_f32le': bytes,
          },
          conflictAlgorithm: ConflictAlgorithm.abort,
        );
      }
    });
  }

  /// Moves BUILDING to VALIDATING after verifying that a non-empty vector
  /// batch is structurally complete for this generation.
  Future<AiEmbeddingIndexGeneration> markValidating(
    String generationId,
  ) async {
    final db = await _databaseHelper.database;
    return db.transaction((txn) async {
      final current = await _requireGeneration(txn, generationId);
      final next = current.transitionTo(
        AiEmbeddingIndexGenerationStatus.validating,
      );
      await _assertStoredVectorsValid(txn, current);
      await _updateStatus(
        txn,
        generationId,
        current.status,
        next.status,
      );
      return next;
    });
  }

  /// Atomically retires the previous ACTIVE generation and activates [generationId].
  ///
  /// SQLite rolls back both status updates if either transition fails.
  Future<AiEmbeddingIndexGeneration> activateGeneration(
    String generationId,
  ) async {
    final db = await _databaseHelper.database;
    return db.transaction((txn) async {
      final candidate = await _requireGeneration(txn, generationId);
      if (candidate.status != AiEmbeddingIndexGenerationStatus.validating) {
        throw StateError('AI_EMBEDDING_GENERATION_NOT_VALIDATING');
      }

      final activated = candidate.transitionTo(
        AiEmbeddingIndexGenerationStatus.active,
      );
      await _assertStoredVectorsValid(txn, candidate);

      final activeRows = await txn.query(
        _generationsTable,
        where: 'status = ?',
        whereArgs: [AiEmbeddingIndexGenerationStatus.active.name],
        limit: 2,
      );
      if (activeRows.length > 1) {
        throw StateError('AI_EMBEDDING_MULTIPLE_ACTIVE_GENERATIONS');
      }
      if (activeRows.isNotEmpty) {
        final previous = _generationFromRow(activeRows.single);
        final retired = previous.transitionTo(
          AiEmbeddingIndexGenerationStatus.retired,
        );
        await _updateStatus(
          txn,
          previous.generationId,
          previous.status,
          retired.status,
        );
      }

      await _updateStatus(
        txn,
        generationId,
        candidate.status,
        activated.status,
      );
      return activated;
    });
  }

  /// Marks an incomplete staged generation FAILED without touching the active one.
  Future<AiEmbeddingIndexGeneration> markFailed(
    String generationId,
  ) async {
    final db = await _databaseHelper.database;
    return db.transaction((txn) async {
      final current = await _requireGeneration(txn, generationId);
      final next = current.transitionTo(
        AiEmbeddingIndexGenerationStatus.failed,
      );
      await _updateStatus(
        txn,
        generationId,
        current.status,
        next.status,
      );
      return next;
    });
  }

  /// Returns the current active generation and only its own vector rows.
  Future<AiActiveEmbeddingIndexSnapshot?> loadActiveSnapshot() async {
    final db = await _databaseHelper.database;
    return db.transaction((txn) async {
      final activeRows = await txn.query(
        _generationsTable,
        where: 'status = ?',
        whereArgs: [AiEmbeddingIndexGenerationStatus.active.name],
        limit: 2,
      );
      if (activeRows.isEmpty) return null;
      if (activeRows.length > 1) {
        throw StateError('AI_EMBEDDING_MULTIPLE_ACTIVE_GENERATIONS');
      }

      final generation = _generationFromRow(activeRows.single);
      final rows = await txn.query(
        _vectorsTable,
        where: 'generation_id = ?',
        whereArgs: [generation.generationId],
        orderBy: 'source_id, source_version, chunk_id',
      );
      if (rows.isEmpty) {
        throw StateError('AI_EMBEDDING_ACTIVE_GENERATION_EMPTY');
      }
      final vectors = rows
          .map((row) => _vectorFromRow(row, generation))
          .toList(growable: false);
      return AiActiveEmbeddingIndexSnapshot(
        generation: generation,
        vectors: vectors,
      );
    });
  }

  /// Deletes only terminal generations. ACTIVE and in-progress generations
  /// remain available for query or recovery.
  Future<void> deleteTerminalGeneration(String generationId) async {
    final db = await _databaseHelper.database;
    await db.transaction((txn) async {
      final generation = await _requireGeneration(txn, generationId);
      final terminal = generation.status ==
              AiEmbeddingIndexGenerationStatus.failed ||
          generation.status == AiEmbeddingIndexGenerationStatus.retired;
      if (!terminal) {
        throw StateError('AI_EMBEDDING_GENERATION_NOT_TERMINAL');
      }
      await txn.delete(
        _vectorsTable,
        where: 'generation_id = ?',
        whereArgs: [generationId],
      );
      final deleted = await txn.delete(
        _generationsTable,
        where: 'generation_id = ? AND status = ?',
        whereArgs: [generationId, generation.status.name],
      );
      if (deleted != 1) {
        throw StateError('AI_EMBEDDING_GENERATION_DELETE_CONFLICT');
      }
    });
  }

  Future<AiEmbeddingIndexGeneration> _requireGeneration(
    DatabaseExecutor executor,
    String generationId,
  ) async {
    final generation = await _loadGeneration(executor, generationId);
    if (generation == null) {
      throw StateError('AI_EMBEDDING_GENERATION_NOT_FOUND');
    }
    return generation;
  }

  Future<AiEmbeddingIndexGeneration?> _loadGeneration(
    DatabaseExecutor executor,
    String generationId,
  ) async {
    final rows = await executor.query(
      _generationsTable,
      where: 'generation_id = ?',
      whereArgs: [generationId],
      limit: 1,
    );
    return rows.isEmpty ? null : _generationFromRow(rows.single);
  }

  Future<void> _assertStoredVectorsValid(
    DatabaseExecutor executor,
    AiEmbeddingIndexGeneration generation,
  ) async {
    final rows = await executor.rawQuery(
      '''
      SELECT COUNT(*) AS total,
             SUM(
               CASE
                 WHEN dimension != ? OR length(vector_f32le) != ?
                 THEN 1 ELSE 0
               END
             ) AS invalid
      FROM $_vectorsTable
      WHERE generation_id = ?
      ''',
      [generation.dimension, generation.dimension * 4, generation.generationId],
    );
    final total = rows.single['total'] as int;
    final invalid = (rows.single['invalid'] as int?) ?? 0;
    if (total == 0 || invalid != 0) {
      throw StateError('AI_EMBEDDING_GENERATION_VECTORS_INVALID');
    }
  }

  Future<void> _updateStatus(
    DatabaseExecutor executor,
    String generationId,
    AiEmbeddingIndexGenerationStatus expected,
    AiEmbeddingIndexGenerationStatus next,
  ) async {
    final changed = await executor.update(
      _generationsTable,
      {'status': next.name},
      where: 'generation_id = ? AND status = ?',
      whereArgs: [generationId, expected.name],
    );
    if (changed != 1) {
      throw StateError('AI_EMBEDDING_GENERATION_STATUS_CONFLICT');
    }
  }

  Uint8List _encodeVector(
    List<double> values,
    AiEmbeddingIndexGeneration generation,
  ) {
    if (values.length != generation.dimension) {
      throw StateError('AI_EMBEDDING_DIMENSION_MISMATCH');
    }
    var squaredNorm = 0.0;
    for (final value in values) {
      if (!value.isFinite) {
        throw StateError('AI_EMBEDDING_VECTOR_NON_FINITE');
      }
      squaredNorm += value * value;
    }
    if (generation.normalization == AiEmbeddingNormalization.l2) {
      final norm = math.sqrt(squaredNorm);
      if (norm == 0 || (norm - 1).abs() > _l2Tolerance) {
        throw StateError('AI_EMBEDDING_VECTOR_NORMALIZATION_MISMATCH');
      }
    }

    final data = ByteData(values.length * 4);
    for (var index = 0; index < values.length; index++) {
      data.setFloat32(index * 4, values[index], Endian.little);
    }
    return data.buffer.asUint8List();
  }

  AiEmbeddingVectorRecord _vectorFromRow(
    Map<String, Object?> row,
    AiEmbeddingIndexGeneration generation,
  ) {
    final raw = row['vector_f32le'];
    if (raw is! List<int> ||
        row['dimension'] != generation.dimension ||
        raw.length != generation.dimension * 4) {
      throw StateError('AI_EMBEDDING_VECTOR_STORAGE_CORRUPT');
    }
    final bytes = Uint8List.fromList(raw);
    final data = ByteData.sublistView(bytes);
    final values = List<double>.generate(
      generation.dimension,
      (index) => data.getFloat32(index * 4, Endian.little),
      growable: false,
    );
    _encodeVector(values, generation);
    return AiEmbeddingVectorRecord(
      sourceId: row['source_id'] as String,
      sourceVersion: row['source_version'] as String,
      chunkId: row['chunk_id'] as String,
      contentHash: row['content_hash'] as String,
      values: values,
    );
  }

  Map<String, Object?> _generationToRow(
    AiEmbeddingIndexGeneration generation,
  ) {
    return {
      'generation_id': generation.generationId,
      'model_config_id': generation.modelConfigId,
      'model_fingerprint': generation.modelFingerprint,
      'dimension': generation.dimension,
      'normalization': generation.normalization.name,
      'tokenizer_id': generation.tokenizerId,
      'tokenizer_revision': generation.tokenizerRevision,
      'chunking_version': generation.chunkingVersion,
      'source_snapshot_hash': generation.sourceSnapshotHash,
      'index_schema_version': generation.indexSchemaVersion,
      'status': generation.status.name,
      'created_at': generation.createdAt.toIso8601String(),
    };
  }

  AiEmbeddingIndexGeneration _generationFromRow(
    Map<String, Object?> row,
  ) {
    return AiEmbeddingIndexGeneration.fromJson({
      'generationId': row['generation_id'],
      'modelConfigId': row['model_config_id'],
      'modelFingerprint': row['model_fingerprint'],
      'dimension': row['dimension'],
      'normalization': row['normalization'],
      'tokenizerId': row['tokenizer_id'],
      'tokenizerRevision': row['tokenizer_revision'],
      'chunkingVersion': row['chunking_version'],
      'sourceSnapshotHash': row['source_snapshot_hash'],
      'indexSchemaVersion': row['index_schema_version'],
      'status': row['status'],
      'createdAt': row['created_at'],
    });
  }
}
);

  Future<void> _updateStatus(
    DatabaseExecutor executor,
    String generationId,
    AiEmbeddingIndexGenerationStatus expected,
    AiEmbeddingIndexGenerationStatus next,
  ) async {
    final changed = await executor.update(
      _generationsTable,
      {'status': next.name},
      where: 'generation_id = ? AND status = ?',
      whereArgs: [generationId, expected.name],
    );
    if (changed != 1) {
      throw StateError('AI_EMBEDDING_GENERATION_STATUS_CONFLICT');
    }
  }

  Uint8List _encodeVector(
    List<double> values,
    AiEmbeddingIndexGeneration generation,
  ) {
    if (values.length != generation.dimension) {
      throw StateError('AI_EMBEDDING_DIMENSION_MISMATCH');
    }
    var squaredNorm = 0.0;
    for (final value in values) {
      if (!value.isFinite) {
        throw StateError('AI_EMBEDDING_VECTOR_NON_FINITE');
      }
      squaredNorm += value * value;
    }
    if (generation.normalization == AiEmbeddingNormalization.l2) {
      final norm = math.sqrt(squaredNorm);
      if (norm == 0 || (norm - 1).abs() > _l2Tolerance) {
        throw StateError('AI_EMBEDDING_VECTOR_NORMALIZATION_MISMATCH');
      }
    }

    final data = ByteData(values.length * 4);
    for (var index = 0; index < values.length; index++) {
      data.setFloat32(index * 4, values[index], Endian.little);
    }
    return data.buffer.asUint8List();
  }

  AiEmbeddingVectorRecord _vectorFromRow(
    Map<String, Object?> row,
    AiEmbeddingIndexGeneration generation,
  ) {
    final raw = row['vector_f32le'];
    if (raw is! List<int> ||
        row['dimension'] != generation.dimension ||
        raw.length != generation.dimension * 4) {
      throw StateError('AI_EMBEDDING_VECTOR_STORAGE_CORRUPT');
    }
    final bytes = Uint8List.fromList(raw);
    final data = ByteData.sublistView(bytes);
    final values = List<double>.generate(
      generation.dimension,
      (index) => data.getFloat32(index * 4, Endian.little),
      growable: false,
    );
    _encodeVector(values, generation);
    final hasLocalBacklink = row['has_local_backlink'] == 1;
    return AiEmbeddingVectorRecord(
      sourceId: row['source_id'] as String,
      sourceVersion: row['source_version'] as String,
      materialKind: row['material_kind'] as String,
      title: row['title'] as String,
      sourceKey: row['source_key'] as String,
      sourceLabel: row['source_label'] as String,
      assetId: row['asset_id'] as String?,
      chapterPath: row['chapter_path'] as String?,
      localBacklink: row['local_backlink'] as String,
      hasLocalBacklink: hasLocalBacklink,
      contentCompleteness: row['content_completeness'] as String,
      chunkId: row['chunk_id'] as String,
      contentHash: row['content_hash'] as String,
      values: values,
    );
  }

  Map<String, Object?> _generationToRow(
    AiEmbeddingIndexGeneration generation,
  ) {
    return {
      'generation_id': generation.generationId,
      'model_config_id': generation.modelConfigId,
      'model_fingerprint': generation.modelFingerprint,
      'dimension': generation.dimension,
      'normalization': generation.normalization.name,
      'tokenizer_id': generation.tokenizerId,
      'tokenizer_revision': generation.tokenizerRevision,
      'chunking_version': generation.chunkingVersion,
      'source_snapshot_hash': generation.sourceSnapshotHash,
      'index_schema_version': generation.indexSchemaVersion,
      'status': generation.status.name,
      'created_at': generation.createdAt.toIso8601String(),
    };
  }

  AiEmbeddingIndexGeneration _generationFromRow(
    Map<String, Object?> row,
  ) {
    return AiEmbeddingIndexGeneration.fromJson({
      'generationId': row['generation_id'],
      'modelConfigId': row['model_config_id'],
      'modelFingerprint': row['model_fingerprint'],
      'dimension': row['dimension'],
      'normalization': row['normalization'],
      'tokenizerId': row['tokenizer_id'],
      'tokenizerRevision': row['tokenizer_revision'],
      'chunkingVersion': row['chunking_version'],
      'sourceSnapshotHash': row['source_snapshot_hash'],
      'indexSchemaVersion': row['index_schema_version'],
      'status': row['status'],
      'createdAt': row['created_at'],
    });
  }
}
);

  final String sourceId;
  final String sourceVersion;
  final String materialKind;
  final String title;
  final String sourceKey;
  final String sourceLabel;
  final String? assetId;
  final String? chapterPath;
  final String localBacklink;
  final bool hasLocalBacklink;
  final String contentCompleteness;
  final String chunkId;
  final String contentHash;
  final List<double> values;

  static void _requireCanonicalText(String value, String field) {
    if (value.trim().isEmpty || value != value.trim()) {
      throw ArgumentError.value(value, field, 'Must be non-empty and trimmed');
    }
  }
}

/// A read snapshot always contains vectors from exactly one active generation.
class AiActiveEmbeddingIndexSnapshot {
  AiActiveEmbeddingIndexSnapshot({
    required this.generation,
    required List<AiEmbeddingVectorRecord> vectors,
  }) : vectors = List<AiEmbeddingVectorRecord>.unmodifiable(vectors);

  final AiEmbeddingIndexGeneration generation;
  final List<AiEmbeddingVectorRecord> vectors;
}

/// SQLite persistence for staged Embedding index generations.
///
/// Generation activation is a single database transaction. A failed build or
/// failed activation leaves the previous ACTIVE generation available.
class AiVectorIndexStore {
  AiVectorIndexStore({DatabaseHelper? databaseHelper})
      : _databaseHelper = databaseHelper ?? DatabaseHelper.instance;

  static const String _generationsTable = 'ai_embedding_index_generations';
  static const String _vectorsTable = 'ai_embedding_vectors';
  static const double _l2Tolerance = 0.001;

  final DatabaseHelper _databaseHelper;

  Future<void> createGeneration(
    AiEmbeddingIndexGeneration generation,
  ) async {
    if (generation.status != AiEmbeddingIndexGenerationStatus.building) {
      throw ArgumentError(
        'A new embedding generation must start in BUILDING state',
      );
    }
    final db = await _databaseHelper.database;
    await db.insert(
      _generationsTable,
      _generationToRow(generation),
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
  }

  Future<AiEmbeddingIndexGeneration?> getGeneration(
    String generationId,
  ) async {
    final db = await _databaseHelper.database;
    return _loadGeneration(db, generationId);
  }

  Future<int> countVectors(String generationId) async {
    final db = await _databaseHelper.database;
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS count FROM $_vectorsTable WHERE generation_id = ?',
      [generationId],
    );
    return rows.single['count'] as int;
  }

  /// Writes a complete batch only while its generation is BUILDING.
  ///
  /// Every vector is encoded as Float32 little-endian. Any invalid row or
  /// duplicate chunk ID aborts the transaction, so a partial batch is never
  /// visible.
  Future<void> addVectors({
    required String generationId,
    required List<AiEmbeddingVectorRecord> vectors,
  }) async {
    if (vectors.isEmpty) {
      throw ArgumentError.value(vectors, 'vectors', 'Batch must not be empty');
    }
    final db = await _databaseHelper.database;
    await db.transaction((txn) async {
      final generation = await _requireGeneration(txn, generationId);
      if (generation.status != AiEmbeddingIndexGenerationStatus.building) {
        throw StateError('AI_EMBEDDING_GENERATION_NOT_BUILDING');
      }
      for (final vector in vectors) {
        final bytes = _encodeVector(vector.values, generation);
        await txn.insert(
          _vectorsTable,
          {
            'generation_id': generationId,
            'source_id': vector.sourceId,
            'source_version': vector.sourceVersion,
            'chunk_id': vector.chunkId,
            'content_hash': vector.contentHash,
            'dimension': generation.dimension,
            'vector_f32le': bytes,
          },
          conflictAlgorithm: ConflictAlgorithm.abort,
        );
      }
    });
  }

  /// Moves BUILDING to VALIDATING after verifying that a non-empty vector
  /// batch is structurally complete for this generation.
  Future<AiEmbeddingIndexGeneration> markValidating(
    String generationId,
  ) async {
    final db = await _databaseHelper.database;
    return db.transaction((txn) async {
      final current = await _requireGeneration(txn, generationId);
      final next = current.transitionTo(
        AiEmbeddingIndexGenerationStatus.validating,
      );
      await _assertStoredVectorsValid(txn, current);
      await _updateStatus(
        txn,
        generationId,
        current.status,
        next.status,
      );
      return next;
    });
  }

  /// Atomically retires the previous ACTIVE generation and activates [generationId].
  ///
  /// SQLite rolls back both status updates if either transition fails.
  Future<AiEmbeddingIndexGeneration> activateGeneration(
    String generationId,
  ) async {
    final db = await _databaseHelper.database;
    return db.transaction((txn) async {
      final candidate = await _requireGeneration(txn, generationId);
      if (candidate.status != AiEmbeddingIndexGenerationStatus.validating) {
        throw StateError('AI_EMBEDDING_GENERATION_NOT_VALIDATING');
      }

      final activated = candidate.transitionTo(
        AiEmbeddingIndexGenerationStatus.active,
      );
      await _assertStoredVectorsValid(txn, candidate);

      final activeRows = await txn.query(
        _generationsTable,
        where: 'status = ?',
        whereArgs: [AiEmbeddingIndexGenerationStatus.active.name],
        limit: 2,
      );
      if (activeRows.length > 1) {
        throw StateError('AI_EMBEDDING_MULTIPLE_ACTIVE_GENERATIONS');
      }
      if (activeRows.isNotEmpty) {
        final previous = _generationFromRow(activeRows.single);
        final retired = previous.transitionTo(
          AiEmbeddingIndexGenerationStatus.retired,
        );
        await _updateStatus(
          txn,
          previous.generationId,
          previous.status,
          retired.status,
        );
      }

      await _updateStatus(
        txn,
        generationId,
        candidate.status,
        activated.status,
      );
      return activated;
    });
  }

  /// Marks an incomplete staged generation FAILED without touching the active one.
  Future<AiEmbeddingIndexGeneration> markFailed(
    String generationId,
  ) async {
    final db = await _databaseHelper.database;
    return db.transaction((txn) async {
      final current = await _requireGeneration(txn, generationId);
      final next = current.transitionTo(
        AiEmbeddingIndexGenerationStatus.failed,
      );
      await _updateStatus(
        txn,
        generationId,
        current.status,
        next.status,
      );
      return next;
    });
  }

  /// Returns the current active generation and only its own vector rows.
  Future<AiActiveEmbeddingIndexSnapshot?> loadActiveSnapshot() async {
    final db = await _databaseHelper.database;
    return db.transaction((txn) async {
      final activeRows = await txn.query(
        _generationsTable,
        where: 'status = ?',
        whereArgs: [AiEmbeddingIndexGenerationStatus.active.name],
        limit: 2,
      );
      if (activeRows.isEmpty) return null;
      if (activeRows.length > 1) {
        throw StateError('AI_EMBEDDING_MULTIPLE_ACTIVE_GENERATIONS');
      }

      final generation = _generationFromRow(activeRows.single);
      final rows = await txn.query(
        _vectorsTable,
        where: 'generation_id = ?',
        whereArgs: [generation.generationId],
        orderBy: 'source_id, source_version, chunk_id',
      );
      if (rows.isEmpty) {
        throw StateError('AI_EMBEDDING_ACTIVE_GENERATION_EMPTY');
      }
      final vectors = rows
          .map((row) => _vectorFromRow(row, generation))
          .toList(growable: false);
      return AiActiveEmbeddingIndexSnapshot(
        generation: generation,
        vectors: vectors,
      );
    });
  }

  /// Deletes only terminal generations. ACTIVE and in-progress generations
  /// remain available for query or recovery.
  Future<void> deleteTerminalGeneration(String generationId) async {
    final db = await _databaseHelper.database;
    await db.transaction((txn) async {
      final generation = await _requireGeneration(txn, generationId);
      final terminal = generation.status ==
              AiEmbeddingIndexGenerationStatus.failed ||
          generation.status == AiEmbeddingIndexGenerationStatus.retired;
      if (!terminal) {
        throw StateError('AI_EMBEDDING_GENERATION_NOT_TERMINAL');
      }
      await txn.delete(
        _vectorsTable,
        where: 'generation_id = ?',
        whereArgs: [generationId],
      );
      final deleted = await txn.delete(
        _generationsTable,
        where: 'generation_id = ? AND status = ?',
        whereArgs: [generationId, generation.status.name],
      );
      if (deleted != 1) {
        throw StateError('AI_EMBEDDING_GENERATION_DELETE_CONFLICT');
      }
    });
  }

  Future<AiEmbeddingIndexGeneration> _requireGeneration(
    DatabaseExecutor executor,
    String generationId,
  ) async {
    final generation = await _loadGeneration(executor, generationId);
    if (generation == null) {
      throw StateError('AI_EMBEDDING_GENERATION_NOT_FOUND');
    }
    return generation;
  }

  Future<AiEmbeddingIndexGeneration?> _loadGeneration(
    DatabaseExecutor executor,
    String generationId,
  ) async {
    final rows = await executor.query(
      _generationsTable,
      where: 'generation_id = ?',
      whereArgs: [generationId],
      limit: 1,
    );
    return rows.isEmpty ? null : _generationFromRow(rows.single);
  }

  Future<void> _assertStoredVectorsValid(
    DatabaseExecutor executor,
    AiEmbeddingIndexGeneration generation,
  ) async {
    final rows = await executor.rawQuery(
      '''
      SELECT COUNT(*) AS total,
             SUM(
               CASE
                 WHEN dimension != ? OR length(vector_f32le) != ?
                 THEN 1 ELSE 0
               END
             ) AS invalid
      FROM $_vectorsTable
      WHERE generation_id = ?
      ''',
      [generation.dimension, generation.dimension * 4, generation.generationId],
    );
    final total = rows.single['total'] as int;
    final invalid = (rows.single['invalid'] as int?) ?? 0;
    if (total == 0 || invalid != 0) {
      throw StateError('AI_EMBEDDING_GENERATION_VECTORS_INVALID');
    }
  }

  Future<void> _updateStatus(
    DatabaseExecutor executor,
    String generationId,
    AiEmbeddingIndexGenerationStatus expected,
    AiEmbeddingIndexGenerationStatus next,
  ) async {
    final changed = await executor.update(
      _generationsTable,
      {'status': next.name},
      where: 'generation_id = ? AND status = ?',
      whereArgs: [generationId, expected.name],
    );
    if (changed != 1) {
      throw StateError('AI_EMBEDDING_GENERATION_STATUS_CONFLICT');
    }
  }

  Uint8List _encodeVector(
    List<double> values,
    AiEmbeddingIndexGeneration generation,
  ) {
    if (values.length != generation.dimension) {
      throw StateError('AI_EMBEDDING_DIMENSION_MISMATCH');
    }
    var squaredNorm = 0.0;
    for (final value in values) {
      if (!value.isFinite) {
        throw StateError('AI_EMBEDDING_VECTOR_NON_FINITE');
      }
      squaredNorm += value * value;
    }
    if (generation.normalization == AiEmbeddingNormalization.l2) {
      final norm = math.sqrt(squaredNorm);
      if (norm == 0 || (norm - 1).abs() > _l2Tolerance) {
        throw StateError('AI_EMBEDDING_VECTOR_NORMALIZATION_MISMATCH');
      }
    }

    final data = ByteData(values.length * 4);
    for (var index = 0; index < values.length; index++) {
      data.setFloat32(index * 4, values[index], Endian.little);
    }
    return data.buffer.asUint8List();
  }

  AiEmbeddingVectorRecord _vectorFromRow(
    Map<String, Object?> row,
    AiEmbeddingIndexGeneration generation,
  ) {
    final raw = row['vector_f32le'];
    if (raw is! List<int> ||
        row['dimension'] != generation.dimension ||
        raw.length != generation.dimension * 4) {
      throw StateError('AI_EMBEDDING_VECTOR_STORAGE_CORRUPT');
    }
    final bytes = Uint8List.fromList(raw);
    final data = ByteData.sublistView(bytes);
    final values = List<double>.generate(
      generation.dimension,
      (index) => data.getFloat32(index * 4, Endian.little),
      growable: false,
    );
    _encodeVector(values, generation);
    return AiEmbeddingVectorRecord(
      sourceId: row['source_id'] as String,
      sourceVersion: row['source_version'] as String,
      chunkId: row['chunk_id'] as String,
      contentHash: row['content_hash'] as String,
      values: values,
    );
  }

  Map<String, Object?> _generationToRow(
    AiEmbeddingIndexGeneration generation,
  ) {
    return {
      'generation_id': generation.generationId,
      'model_config_id': generation.modelConfigId,
      'model_fingerprint': generation.modelFingerprint,
      'dimension': generation.dimension,
      'normalization': generation.normalization.name,
      'tokenizer_id': generation.tokenizerId,
      'tokenizer_revision': generation.tokenizerRevision,
      'chunking_version': generation.chunkingVersion,
      'source_snapshot_hash': generation.sourceSnapshotHash,
      'index_schema_version': generation.indexSchemaVersion,
      'status': generation.status.name,
      'created_at': generation.createdAt.toIso8601String(),
    };
  }

  AiEmbeddingIndexGeneration _generationFromRow(
    Map<String, Object?> row,
  ) {
    return AiEmbeddingIndexGeneration.fromJson({
      'generationId': row['generation_id'],
      'modelConfigId': row['model_config_id'],
      'modelFingerprint': row['model_fingerprint'],
      'dimension': row['dimension'],
      'normalization': row['normalization'],
      'tokenizerId': row['tokenizer_id'],
      'tokenizerRevision': row['tokenizer_revision'],
      'chunkingVersion': row['chunking_version'],
      'sourceSnapshotHash': row['source_snapshot_hash'],
      'indexSchemaVersion': row['index_schema_version'],
      'status': row['status'],
      'createdAt': row['created_at'],
    });
  }
}
