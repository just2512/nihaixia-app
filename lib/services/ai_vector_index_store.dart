import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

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

  static final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');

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
  static const double _float32Max = 3.4028234663852886e38;
  static const int _verificationPageSize = 256;

  /// Test-only observer for how many decoded vector records the store keeps
  /// alive at once. Full materialization reports the accumulated list length;
  /// streaming scans decode one record per row and report `1` then `0`.
  @visibleForTesting
  static void Function(int liveDecodedVectorCount)?
      debugLiveDecodedVectorObserver;

  static void _reportLiveDecodedVectors(int count) {
    debugLiveDecodedVectorObserver?.call(count);
  }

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

  /// Returns the active generation identity without loading vector payloads.
  ///
  /// A builder captures this pointer before asynchronous work and supplies it
  /// to [activateGeneration]. The final activation transaction then performs a
  /// compare-and-swap so an older concurrent build cannot replace a newer one.
  Future<String?> getActiveGenerationId() async {
    final db = await _databaseHelper.database;
    final rows = await db.query(
      _generationsTable,
      columns: ['generation_id'],
      where: 'status = ?',
      whereArgs: [AiEmbeddingIndexGenerationStatus.active.name],
      limit: 2,
    );
    if (rows.length > 1) {
      throw StateError('AI_EMBEDDING_MULTIPLE_ACTIVE_GENERATIONS');
    }
    if (rows.isEmpty) return null;
    final generationId = rows.single['generation_id'];
    if (generationId is! String || generationId.isEmpty) {
      throw StateError('AI_EMBEDDING_ACTIVE_GENERATION_ID_INVALID');
    }
    return generationId;
  }

  Future<AiEmbeddingIndexGeneration?> getGeneration(
    String generationId,
  ) async {
    final db = await _databaseHelper.database;
    return _loadGeneration(db, generationId);
  }

  /// Finds a durable unfinished generation by its complete vector-space identity.
  ///
  /// This also recovers timestamp-based BUILDING rows created by earlier app
  /// versions, before the deterministic generation ID was introduced. When
  /// more than one matching row exists, the one with the most committed vectors
  /// wins; ties prefer the newest generation.
  Future<AiEmbeddingIndexGeneration?> findResumableGeneration({
    required String modelConfigId,
    required String modelFingerprint,
    required int dimension,
    required String normalization,
    required String tokenizerId,
    required String tokenizerRevision,
    required String chunkingVersion,
    required String sourceSnapshotHash,
    required int indexSchemaVersion,
  }) async {
    final db = await _databaseHelper.database;
    final rows = await db.rawQuery(
      '''
      SELECT generation.*, COUNT(vectors.chunk_id) AS committed_vector_count
      FROM $_generationsTable AS generation
      LEFT JOIN $_vectorsTable AS vectors
        ON vectors.generation_id = generation.generation_id
      WHERE generation.model_config_id = ?
        AND generation.model_fingerprint = ?
        AND generation.dimension = ?
        AND generation.normalization = ?
        AND generation.tokenizer_id = ?
        AND generation.tokenizer_revision = ?
        AND generation.chunking_version = ?
        AND generation.source_snapshot_hash = ?
        AND generation.index_schema_version = ?
        AND generation.status IN (?, ?)
      GROUP BY generation.generation_id
      ORDER BY committed_vector_count DESC, generation.created_at DESC
      LIMIT 1
      ''',
      [
        modelConfigId,
        modelFingerprint,
        dimension,
        normalization,
        tokenizerId,
        tokenizerRevision,
        chunkingVersion,
        sourceSnapshotHash,
        indexSchemaVersion,
        AiEmbeddingIndexGenerationStatus.building.name,
        AiEmbeddingIndexGenerationStatus.validating.name,
      ],
    );
    if (rows.isEmpty) return null;
    return _generationFromRow(rows.single);
  }

  Future<int> countVectors(String generationId) async {
    final db = await _databaseHelper.database;
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS count FROM $_vectorsTable WHERE generation_id = ?',
      [generationId],
    );
    return rows.single['count'] as int;
  }

  /// Reads the committed prefix of a BUILDING/VALIDATING generation.
  ///
  /// Every call to [addVectors] commits a complete batch in one transaction.
  /// After process death, those complete batches remain durable and can be
  /// checked against the newly reconstructed chunk manifest before resuming.
  ///
  /// This legacy API materializes every decoded vector at once. Resume
  /// verification must use [scanStoredVectors] so peak memory stays bounded by
  /// one page instead of the whole corpus.
  Future<List<AiEmbeddingVectorRecord>> loadGenerationVectors(
    String generationId,
  ) async {
    final db = await _databaseHelper.database;
    return db.transaction((txn) async {
      final generation = await _requireResumableGeneration(txn, generationId);
      final vectors = <AiEmbeddingVectorRecord>[];
      String? lastChunkId;
      while (true) {
        final rows = await txn.query(
          _vectorsTable,
          where: lastChunkId == null
              ? 'generation_id = ?'
              : 'generation_id = ? AND chunk_id > ?',
          whereArgs: lastChunkId == null
              ? [generationId]
              : [generationId, lastChunkId],
          orderBy: 'chunk_id',
          limit: _verificationPageSize,
        );
        if (rows.isEmpty) break;
        for (final row in rows) {
          vectors.add(_vectorFromRow(row, generation));
          _reportLiveDecodedVectors(vectors.length);
          lastChunkId = row['chunk_id'] as String;
        }
        if (rows.length < _verificationPageSize) break;
      }
      return List<AiEmbeddingVectorRecord>.unmodifiable(vectors);
    });
  }

  /// Streams the committed vectors of a BUILDING/VALIDATING generation in
  /// `chunk_id` order, decoding at most one bounded page at a time.
  ///
  /// [onRecord] receives each decoded record while it is alive for the current
  /// page only; the callback must not retain the record. Once the page is
  /// processed its decoded records are released before the next page is read,
  /// so peak memory stays bounded instead of holding the whole corpus.
  ///
  /// Returns the committed row count and the canonical manifest checksum
  /// computed from the exact stored Float32 bytes. An empty generation yields
  /// count `0` and the digest of the empty manifest; callers decide whether an
  /// empty corpus is valid for their lifecycle step.
  ///
  /// When [computeChecksum] is false the canonical manifest is not hashed and
  /// the returned checksum is the empty string. Resume prefix validation only
  /// needs the count and per-row identity callback, so skipping the manifest
  /// digest avoids hashing the whole corpus twice before sealing.
  Future<({int count, String checksum})> scanStoredVectors(
    String generationId, {
    void Function(AiEmbeddingVectorRecord record)? onRecord,
    bool computeChecksum = true,
  }) async {
    final db = await _databaseHelper.database;
    return db.transaction((txn) async {
      final generation = await _requireResumableGeneration(txn, generationId);
      return _streamStoredVectors(
        txn,
        generation,
        onRecord: onRecord,
        computeChecksum: computeChecksum,
      );
    });
  }

  /// Validates every stored vector while sealing BUILDING as VALIDATING.
  ///
  /// [onRecord] receives each decoded record in `chunk_id` order and must not
  /// retain it; it is the caller's page-at-a-time identity check against the
  /// expected chunk manifest. The manifest checksum is derived in the same
  /// transaction from the exact stored Float32 bytes and is byte-identical to
  /// [computeManifestChecksum]. The count, checksum and status transition are
  /// committed atomically, so an interrupted seal can never look complete.
  Future<AiEmbeddingIndexGeneration> sealStoredGeneration(
    String generationId, {
    required int expectedVectorCount,
    void Function(AiEmbeddingVectorRecord record)? onRecord,
  }) async {
    if (expectedVectorCount <= 0) {
      throw ArgumentError('AI_EMBEDDING_MANIFEST_CONTRACT_INVALID');
    }
    final db = await _databaseHelper.database;
    return db.transaction((txn) async {
      final current = await _requireGeneration(txn, generationId);
      final next = current.transitionTo(
        AiEmbeddingIndexGenerationStatus.validating,
      );
      final checksum = await _requireStoredCountAndChecksum(
        txn,
        current,
        expectedVectorCount: expectedVectorCount,
        onRecord: onRecord,
      );
      await _updateStatus(
        txn,
        generationId,
        current.status,
        next.status,
        additionalValues: {
          'expected_vector_count': expectedVectorCount,
          'expected_manifest_checksum': checksum,
        },
      );
      return next;
    });
  }

  /// Seals a complete BUILDING generation and activates it in one transaction.
  ///
  /// The single streaming pass validates row count, per-record identity through
  /// [onRecord], normal readable shape and the canonical manifest checksum
  /// derived from the stored Float32 bytes, then writes the manifest fields,
  /// retires the previous ACTIVE generation and activates this one atomically.
  /// Any failure rolls back the whole transition: the generation stays
  /// BUILDING with its committed rows intact and the prior ACTIVE row remains
  /// untouched, so an incomplete or corrupt generation can never become ACTIVE.
  Future<AiEmbeddingIndexGeneration> sealAndActivateGeneration(
    String generationId, {
    required int expectedVectorCount,
    required String? expectedActiveGenerationId,
    void Function(AiEmbeddingVectorRecord record)? onRecord,
  }) async {
    if (expectedVectorCount <= 0) {
      throw ArgumentError('AI_EMBEDDING_MANIFEST_CONTRACT_INVALID');
    }
    final db = await _databaseHelper.database;
    return db.transaction((txn) async {
      final current = await _requireGeneration(txn, generationId);
      final validating = current.transitionTo(
        AiEmbeddingIndexGenerationStatus.validating,
      );
      final activated = validating.transitionTo(
        AiEmbeddingIndexGenerationStatus.active,
      );
      final checksum = await _requireStoredCountAndChecksum(
        txn,
        current,
        expectedVectorCount: expectedVectorCount,
        onRecord: onRecord,
      );
      final currentActiveGenerationId = await _requireExpectedActive(
        txn,
        expectedActiveGenerationId,
      );
      if (currentActiveGenerationId != null) {
        final previous = await _requireGeneration(
          txn,
          currentActiveGenerationId,
        );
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
        current.status,
        activated.status,
        additionalValues: {
          'expected_vector_count': expectedVectorCount,
          'expected_manifest_checksum': checksum,
        },
      );
      return activated;
    });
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
      final space = await _requireBuildingVectorSpace(txn, generationId);
      final rows = <Map<String, Object?>>[];
      for (final vector in vectors) {
        final bytes = _encodeVector(
          vector.values,
          dimension: space.dimension,
          normalization: space.normalization,
        );
        rows.add({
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
          'dimension': space.dimension,
          'vector_f32le': bytes,
        });
      }
      if (rows.length == 1) {
        await txn.insert(
          _vectorsTable,
          rows.single,
          conflictAlgorithm: ConflictAlgorithm.abort,
        );
        return;
      }
      final batch = txn.batch();
      for (final row in rows) {
        batch.insert(
          _vectorsTable,
          row,
          conflictAlgorithm: ConflictAlgorithm.abort,
        );
      }
      await batch.commit(noResult: true);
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
  /// SQLite rolls back both status updates if either transition fails. When
  /// [onRecord] is supplied, every stored row is also validated against the
  /// caller's expected chunk manifest during the same checksum scan, so a
  /// VALIDATING resume does not need a separate validation pass.
  Future<AiEmbeddingIndexGeneration> activateGeneration(
    String generationId, {
    required String? expectedActiveGenerationId,
    void Function(AiEmbeddingVectorRecord record)? onRecord,
  }) async {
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
        onRecord: onRecord,
      );

      final currentActiveGenerationId = await _requireExpectedActive(
        txn,
        expectedActiveGenerationId,
      );
      if (currentActiveGenerationId != null) {
        final previous = await _requireGeneration(
          txn,
          currentActiveGenerationId,
        );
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

  Future<String?> _requireExpectedActive(
    DatabaseExecutor executor,
    String? expectedActiveGenerationId,
  ) async {
    final activeRows = await executor.query(
      _generationsTable,
      columns: ['generation_id'],
      where: 'status = ?',
      whereArgs: [AiEmbeddingIndexGenerationStatus.active.name],
      limit: 2,
    );
    if (activeRows.length > 1) {
      throw StateError('AI_EMBEDDING_MULTIPLE_ACTIVE_GENERATIONS');
    }
    final currentActiveGenerationId =
        activeRows.isEmpty ? null : activeRows.single['generation_id'];
    if (currentActiveGenerationId != expectedActiveGenerationId) {
      throw StateError('AI_EMBEDDING_ACTIVE_GENERATION_CHANGED');
    }
    if (activeRows.isNotEmpty) {
      if (currentActiveGenerationId is! String ||
          currentActiveGenerationId.isEmpty) {
        throw StateError('AI_EMBEDDING_ACTIVE_GENERATION_ID_INVALID');
      }
      return currentActiveGenerationId;
    }
    return null;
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

  /// Returns the ACTIVE generation identity without decoding vector payloads.
  ///
  /// Readiness checks that only compare generation metadata must not read the
  /// full vector corpus; [loadActiveSnapshot] stays reserved for similarity
  /// queries. This keeps the same fail-closed rules as [loadActiveSnapshot]:
  /// more than one ACTIVE row, or an ACTIVE row with no vector rows, is an
  /// error.
  Future<AiEmbeddingIndexGeneration?> getActiveGeneration() async {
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
      final present = await txn.query(
        _vectorsTable,
        columns: ['chunk_id'],
        where: 'generation_id = ?',
        whereArgs: [generation.generationId],
        limit: 1,
      );
      if (present.isEmpty) {
        throw StateError('AI_EMBEDDING_ACTIVE_GENERATION_EMPTY');
      }
      return generation;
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

  Future<AiEmbeddingIndexGeneration> _requireResumableGeneration(
    DatabaseExecutor executor,
    String generationId,
  ) async {
    final generation = await _requireGeneration(executor, generationId);
    if (generation.status != AiEmbeddingIndexGenerationStatus.building &&
        generation.status != AiEmbeddingIndexGenerationStatus.validating) {
      throw StateError('AI_EMBEDDING_GENERATION_NOT_RESUMABLE');
    }
    return generation;
  }

  /// Reads only the vector-space columns needed to validate and encode one
  /// batch. This avoids rebuilding and validating the full generation object
  /// for every call while keeping the same fail-closed status check.
  Future<({int dimension, AiEmbeddingNormalization normalization})>
      _requireBuildingVectorSpace(
    DatabaseExecutor executor,
    String generationId,
  ) async {
    final rows = await executor.query(
      _generationsTable,
      columns: const ['status', 'dimension', 'normalization'],
      where: 'generation_id = ?',
      whereArgs: [generationId],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw StateError('AI_EMBEDDING_GENERATION_NOT_FOUND');
    }
    final row = rows.single;
    if (row['status'] != AiEmbeddingIndexGenerationStatus.building.name) {
      throw StateError('AI_EMBEDDING_GENERATION_NOT_BUILDING');
    }
    final dimension = row['dimension'];
    final normalization = row['normalization'];
    if (dimension is! int || dimension <= 0 || normalization is! String) {
      throw StateError('AI_EMBEDDING_GENERATION_IDENTITY_INVALID');
    }
    return (
      dimension: dimension,
      normalization: switch (normalization) {
        'l2' => AiEmbeddingNormalization.l2,
        'none' => AiEmbeddingNormalization.none,
        _ => throw StateError('AI_EMBEDDING_GENERATION_IDENTITY_INVALID'),
      },
    );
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
    void Function(AiEmbeddingVectorRecord record)? onRecord,
  }) async {
    final checksum = await _requireStoredCountAndChecksum(
      executor,
      generation,
      expectedVectorCount: expectedVectorCount,
      onRecord: onRecord,
    );
    if (checksum != expectedManifestChecksum) {
      throw StateError('AI_EMBEDDING_GENERATION_MANIFEST_CHECKSUM_MISMATCH');
    }
  }

  /// Verifies the stored row count and streams every row once, deriving the
  /// canonical manifest checksum from the stored Float32 bytes.
  Future<String> _requireStoredCountAndChecksum(
    DatabaseExecutor executor,
    AiEmbeddingIndexGeneration generation, {
    required int expectedVectorCount,
    void Function(AiEmbeddingVectorRecord record)? onRecord,
  }) async {
    final countRows = await executor.rawQuery(
      'SELECT COUNT(*) AS count FROM $_vectorsTable WHERE generation_id = ?',
      [generation.generationId],
    );
    final storedCount = countRows.single['count'];
    if (storedCount is! int || storedCount != expectedVectorCount) {
      throw StateError('AI_EMBEDDING_GENERATION_VECTOR_COUNT_MISMATCH');
    }
    if (expectedVectorCount == 0) {
      throw StateError('AI_EMBEDDING_GENERATION_VECTORS_INVALID');
    }
    final scan = await _streamStoredVectors(
      executor,
      generation,
      onRecord: onRecord,
    );
    if (scan.count != expectedVectorCount) {
      throw StateError('AI_EMBEDDING_GENERATION_VECTOR_COUNT_MISMATCH');
    }
    return scan.checksum;
  }

  /// Recomputes the canonical manifest checksum in `chunk_id` order directly
  /// from the stored Float32 bytes, one bounded page of rows at a time.
  ///
  /// When [onRecord] is supplied, each row is decoded inside the same page and
  /// delivered for identity validation before the page is released, so only
  /// one decoded record is alive at a time while the raw page is bounded by
  /// [_verificationPageSize]. When [computeChecksum] is false no manifest
  /// digest is derived and the returned checksum is empty.
  Future<({int count, String checksum})> _streamStoredVectors(
    DatabaseExecutor executor,
    AiEmbeddingIndexGeneration generation, {
    void Function(AiEmbeddingVectorRecord record)? onRecord,
    bool computeChecksum = true,
  }) async {
    final builder =
        computeChecksum ? _ManifestChecksumBuilder(generation) : null;
    var count = 0;
    String? lastChunkId;
    while (true) {
      final rows = await executor.query(
        _vectorsTable,
        columns: const [
          'source_id',
          'source_version',
          'material_kind',
          'title',
          'source_key',
          'source_label',
          'asset_id',
          'chapter_path',
          'local_backlink',
          'has_local_backlink',
          'content_completeness',
          'chunk_id',
          'content_hash',
          'dimension',
          'vector_f32le',
        ],
        where: lastChunkId == null
            ? 'generation_id = ?'
            : 'generation_id = ? AND chunk_id > ?',
        whereArgs: lastChunkId == null
            ? [generation.generationId]
            : [generation.generationId, lastChunkId],
        orderBy: 'chunk_id',
        limit: _verificationPageSize,
      );
      if (rows.isEmpty) break;
      for (final row in rows) {
        final chunkId = row['chunk_id'];
        final raw = row['vector_f32le'];
        if (chunkId is! String ||
            raw is! List<int> ||
            row['dimension'] != generation.dimension ||
            raw.length != generation.dimension * 4) {
          throw StateError('AI_EMBEDDING_VECTOR_STORAGE_CORRUPT');
        }
        builder?.addRow(row, raw);
        if (onRecord != null) {
          final record = _vectorFromRow(row, generation);
          _reportLiveDecodedVectors(1);
          try {
            onRecord(record);
          } finally {
            _reportLiveDecodedVectors(0);
          }
        }
        lastChunkId = chunkId;
        count++;
      }
      if (rows.length < _verificationPageSize) break;
    }
    return (count: count, checksum: builder?.close() ?? '');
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
    final builder = _ManifestChecksumBuilder(generation);
    for (final vector in ordered) {
      if (!seenChunkIds.add(vector.chunkId)) {
        throw ArgumentError('AI_EMBEDDING_MANIFEST_DUPLICATE_CHUNK_ID');
      }
      final bytes = _encodeVector(
        vector.values,
        dimension: generation.dimension,
        normalization: generation.normalization,
      );
      builder.addRecord(vector, bytes);
    }
    return builder.close();
  }

  static final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');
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
    List<double> values, {
    required int dimension,
    required AiEmbeddingNormalization normalization,
  }) {
    if (values.length != dimension) {
      throw StateError('AI_EMBEDDING_DIMENSION_MISMATCH');
    }
    var squaredNorm = 0.0;
    for (final value in values) {
      if (!value.isFinite) {
        throw StateError('AI_EMBEDDING_VECTOR_NON_FINITE');
      }
      squaredNorm += value * value;
    }
    if (normalization == AiEmbeddingNormalization.l2) {
      final norm = math.sqrt(squaredNorm);
      if (norm == 0 || (norm - 1).abs() > _l2Tolerance) {
        throw StateError('AI_EMBEDDING_VECTOR_NORMALIZATION_MISMATCH');
      }
    }

    final data = ByteData(values.length * 4);
    for (var index = 0; index < values.length; index++) {
      final value = values[index];
      // A finite Dart double may overflow when rounded to IEEE-754 Float32.
      // Validate the range before any row can be committed.
      if (value.abs() > _float32Max) {
        throw StateError('AI_EMBEDDING_VECTOR_FLOAT32_NON_FINITE');
      }
      data.setFloat32(index * 4, value, Endian.little);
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
    final bytes = raw is Uint8List ? raw : Uint8List.fromList(raw);
    final data = ByteData.sublistView(bytes);
    final values = List<double>.filled(
      generation.dimension,
      0,
      growable: false,
    );
    var squaredNorm = 0.0;
    for (var index = 0; index < generation.dimension; index++) {
      final value = data.getFloat32(index * 4, Endian.little);
      if (!value.isFinite) {
        throw StateError('AI_EMBEDDING_VECTOR_NON_FINITE');
      }
      squaredNorm += value * value;
      values[index] = value;
    }
    if (generation.normalization == AiEmbeddingNormalization.l2) {
      final norm = math.sqrt(squaredNorm);
      if (norm == 0 || (norm - 1).abs() > _l2Tolerance) {
        throw StateError('AI_EMBEDDING_VECTOR_NORMALIZATION_MISMATCH');
      }
    }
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

/// Streams the canonical manifest JSON into one SHA-256 sink so sealing never
/// materializes the whole corpus JSON string, base64 list or decoded vectors.
class _ManifestChecksumBuilder {
  _ManifestChecksumBuilder(this._generation) {
    final metadata = <String, Object?>{
      'generationId': _generation.generationId,
      'modelConfigId': _generation.modelConfigId,
      'modelFingerprint': _generation.modelFingerprint,
      'dimension': _generation.dimension,
      'normalization': _generation.normalization.name,
      'tokenizerId': _generation.tokenizerId,
      'tokenizerRevision': _generation.tokenizerRevision,
      'chunkingVersion': _generation.chunkingVersion,
      'sourceSnapshotHash': _generation.sourceSnapshotHash,
      'indexSchemaVersion': _generation.indexSchemaVersion,
    };
    final prefix = jsonEncode(metadata);
    _input.add(utf8.encode(prefix.substring(0, prefix.length - 1)));
    _input.add(utf8.encode(',"vectors":['));
  }

  static const List<int> _comma = <int>[0x2c];
  static const List<int> _closing = <int>[0x5d, 0x7d];

  final AiEmbeddingIndexGeneration _generation;
  final _DigestSink _output = _DigestSink();
  late final ByteConversionSink _input =
      sha256.startChunkedConversion(_output);
  bool _hasEntry = false;

  void addRecord(AiEmbeddingVectorRecord vector, List<int> vectorBytes) {
    _add(
      sourceId: vector.sourceId,
      sourceVersion: vector.sourceVersion,
      materialKind: vector.materialKind,
      title: vector.title,
      sourceKey: vector.sourceKey,
      sourceLabel: vector.sourceLabel,
      assetId: vector.assetId,
      chapterPath: vector.chapterPath,
      localBacklink: vector.localBacklink,
      hasLocalBacklink: vector.hasLocalBacklink,
      contentCompleteness: vector.contentCompleteness,
      chunkId: vector.chunkId,
      contentHash: vector.contentHash,
      vectorBytes: vectorBytes,
    );
  }

  void addRow(Map<String, Object?> row, List<int> vectorBytes) {
    _add(
      sourceId: row['source_id'] as String,
      sourceVersion: row['source_version'] as String,
      materialKind: row['material_kind'] as String,
      title: row['title'] as String,
      sourceKey: row['source_key'] as String,
      sourceLabel: row['source_label'] as String,
      assetId: row['asset_id'] as String?,
      chapterPath: row['chapter_path'] as String?,
      localBacklink: row['local_backlink'] as String,
      hasLocalBacklink: row['has_local_backlink'] == 1,
      contentCompleteness: row['content_completeness'] as String,
      chunkId: row['chunk_id'] as String,
      contentHash: row['content_hash'] as String,
      vectorBytes: vectorBytes,
    );
  }

  void _add({
    required String sourceId,
    required String sourceVersion,
    required String materialKind,
    required String title,
    required String sourceKey,
    required String sourceLabel,
    required String? assetId,
    required String? chapterPath,
    required String localBacklink,
    required bool hasLocalBacklink,
    required String contentCompleteness,
    required String chunkId,
    required String contentHash,
    required List<int> vectorBytes,
  }) {
    if (_hasEntry) {
      _input.add(_comma);
    }
    _hasEntry = true;
    final manifestEntry = <String, Object?>{
      'sourceId': sourceId,
      'sourceVersion': sourceVersion,
      'materialKind': materialKind,
      'title': title,
      'sourceKey': sourceKey,
      'sourceLabel': sourceLabel,
      'assetId': assetId,
      'chapterPath': chapterPath,
      'localBacklink': localBacklink,
      'hasLocalBacklink': hasLocalBacklink,
      'contentCompleteness': contentCompleteness,
      'chunkId': chunkId,
      'contentHash': contentHash,
      'dimension': _generation.dimension,
      'vectorF32LeBase64': base64Encode(vectorBytes),
    };
    _input.add(utf8.encode(jsonEncode(manifestEntry)));
  }

  String close() {
    _input.add(_closing);
    _input.close();
    return _output.value.toString();
  }
}

class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) {
    value = data;
  }

  @override
  void close() {}
}