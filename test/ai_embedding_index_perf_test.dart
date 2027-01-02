import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/models/ai_embedding_index_generation.dart';
import 'package:nihaisha_app/models/ai_local_model_asset.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_embedding_chunker.dart';
import 'package:nihaisha_app/services/ai_embedding_index_build_service.dart';
import 'package:nihaisha_app/services/ai_local_embedding_gateway_adapter.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';
import 'package:nihaisha_app/services/ai_vector_index_store.dart';
// ignore: depend_on_referenced_packages
import 'package:sqflite_common/sqflite_logger.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const String _fingerprint =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

class _CheapTokenCounter implements AiEmbeddingTokenCounter {
  @override
  String get tokenizerId => 'embeddinggemma_sentencepiece';

  @override
  String get tokenizerRevision => '8c9f652b5233a80313d5c848f3656e492cf0397f';

  @override
  Future<int> countTokens(String text) async => 1;
}

/// Deterministic unit vector that mirrors the production 768-dim L2 contract
/// without paying for real native inference.
List<double> _unitVector(int dimension) {
  final vector = List<double>.filled(dimension, 0);
  vector[0] = 0.6;
  vector[1] = 0.8;
  return vector;
}

AiResolvedTaskModel _localResolved({int dimension = 768}) {
  final asset = AiLocalModelAsset(
    localAssetId: 'local-embedding-asset',
    modelIdentifier: 'local-embedding-model',
    taskKind: AiTaskKind.embedding,
    runtimeAdapterId: AiLocalEmbeddingGatewayAdapter.adapterIdentity,
    modelFormat: AiLocalEmbeddingGatewayAdapter.protocolIdentity,
    privateRelativePath: 'ai_models/embedding/model.litertlm',
    byteLength: 1024,
    sha256: _fingerprint,
    manifestJson: '{}',
    installStatus: 'installed',
    modelRevision: '8c9f652b5233a80313d5c848f3656e492cf0397f',
    tokenizerId: 'embeddinggemma_sentencepiece',
    tokenizerRevision: '8c9f652b5233a80313d5c848f3656e492cf0397f',
    maxInputTokens: 1500,
    embeddingDimension: dimension,
    embeddingNormalization: 'l2',
    maxBatchItems: 1,
  );
  final model = AiModelConfig(
    modelConfigId: 'local-embedding-config',
    displayName: 'Local Embedding',
    taskKind: AiTaskKind.embedding,
    runtimeKind: AiRuntimeKind.local,
    modelIdentifier: asset.modelIdentifier,
    localAssetId: asset.localAssetId,
    modelRevision: asset.modelRevision,
    modelFingerprint: _fingerprint,
    tokenizerId: asset.tokenizerId,
    tokenizerRevision: asset.tokenizerRevision,
    maxInputTokens: asset.maxInputTokens,
    embeddingDimension: asset.embeddingDimension,
    embeddingNormalization: asset.embeddingNormalization,
    maxBatchItems: asset.maxBatchItems,
  );
  return AiResolvedTaskModel(
    requestedTaskKind: AiTaskKind.embedding,
    selectionMode: AiTaskModelSelectionMode.explicit,
    modelConfig: model,
    localAsset: asset,
  );
}

AiLocalEmbeddingResponse _localResponse(
  AiLocalEmbeddingRequest request,
  AiResolvedTaskModel resolved,
) {
  final model = resolved.modelConfig!;
  final dimension = model.embeddingDimension!;
  final vector = _unitVector(dimension);
  return AiLocalEmbeddingResponse(
    modelConfigId: model.modelConfigId,
    localAssetId: resolved.localAsset!.localAssetId,
    modelFingerprint: resolved.localAsset!.sha256,
    dimension: dimension,
    normalization: model.embeddingNormalization!,
    purpose: request.purpose,
    vectors: List<List<double>>.generate(request.inputs.length, (_) => vector),
  );
}

/// One source whose deterministic chunker output is exactly [chunkCount]
/// 1200-code-unit chunks (each chunk ends on a newline break).
AiEmbeddingSourceDocument _manyChunkSource(int chunkCount) {
  const segment = '甲';
  final content = List<String>.generate(
    chunkCount,
    (_) => '${segment * 1199}\n',
  ).join();
  return AiEmbeddingSourceDocument.create(
    sourceId: 'source-many',
    sourceVersion: 'source-v1',
    materialKind: 'classic_text',
    title: 'Perf source',
    sourceKey: 'shanghan',
    sourceLabel: '伤寒论讲稿',
    localBacklink: 'shanghan:passage:assets/shanghan/clause_001.md',
    hasLocalBacklink: true,
    contentCompleteness: 'complete',
    content: content,
    assetId: 'assets/shanghan/clause_001.md',
  );
}

/// Aggregates SQLite logger events on the fly so production-scale measurements
/// never retain query result pages (and their vector BLOBs) in the test itself.
class _SqlLog {
  int vectorRowsRead = 0;
  int vectorBytesRead = 0;
  int maxVectorQueryRows = 0;
  int vectorSelectCount = 0;
  int vectorInsertCount = 0;
  int transactionCount = 0;

  void reset() {
    vectorRowsRead = 0;
    vectorBytesRead = 0;
    maxVectorQueryRows = 0;
    vectorSelectCount = 0;
    vectorInsertCount = 0;
    transactionCount = 0;
  }

  void add(SqfliteLoggerEvent event) {
    if (event is SqfliteLoggerBatchEvent) {
      for (final operation in event.operations) {
        if (operation.type == SqliteSqlCommandType.insert &&
            operation.sql.contains('ai_embedding_vectors')) {
          vectorInsertCount++;
        }
      }
      return;
    }
    if (event is! SqfliteLoggerSqlEvent) return;
    final sql = event.sql;
    if (event.type == SqliteSqlCommandType.execute &&
        sql.trimLeft().toUpperCase().startsWith('BEGIN')) {
      transactionCount++;
    }
    if (!sql.contains('ai_embedding_vectors')) return;
    if (event.type == SqliteSqlCommandType.query) {
      vectorSelectCount++;
      final result = event.result;
      if (result is List) {
        vectorRowsRead += result.length;
        if (result.length > maxVectorQueryRows) {
          maxVectorQueryRows = result.length;
        }
        for (final row in result) {
          if (row is Map) {
            final raw = row['vector_f32le'];
            if (raw is List<int>) vectorBytesRead += raw.length;
          }
        }
      }
    } else if (event.type == SqliteSqlCommandType.insert) {
      vectorInsertCount++;
    }
  }
}

class _SqlCounters {
  _SqlCounters.of(_SqlLog log)
      : vectorRowsRead = log.vectorRowsRead,
        vectorBytesRead = log.vectorBytesRead,
        maxVectorQueryRows = log.maxVectorQueryRows,
        vectorSelectCount = log.vectorSelectCount,
        vectorInsertCount = log.vectorInsertCount,
        transactionCount = log.transactionCount;

  final int vectorRowsRead;
  final int vectorBytesRead;
  final int maxVectorQueryRows;
  final int vectorSelectCount;
  final int vectorInsertCount;
  final int transactionCount;
}

void main() {
  late Directory directory;
  late _SqlLog log;
  late AiVectorIndexStore store;

  const chunkCount = 300;
  const dimension = 768;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('ai-index-perf-');
    log = _SqlLog();
    // ignore: experimental_member_use
    final loggingFactory = SqfliteDatabaseFactoryLogger(
      databaseFactoryFfi,
      options: SqfliteLoggerOptions(log: log.add),
    );
    DatabaseHelper.configureTestDatabase(
      'index-perf.db',
      factory: loggingFactory,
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

  test('measures index build and seal phases on a production-shaped corpus',
      () async {
    final resolved = _localResolved(dimension: dimension);
    final counter = _CheapTokenCounter();
    final source = _manyChunkSource(chunkCount);
    final identity = AiLocalEmbeddingIndexModelIdentity.fromResolved(resolved);
    final sourceSnapshotHash = computeAiEmbeddingSourceSnapshotHash([source]);
    final generationId = AiEmbeddingIndexBuildService.stableLocalGenerationId(
      model: identity,
      sourceSnapshotHash: sourceSnapshotHash,
      chunkingVersion: AiEmbeddingChunker.defaultChunkingVersion,
    );

    var embedCalls = 0;
    final buildWatch = Stopwatch()..start();
    final phaseMarks = <String, List<int>>{};
    void mark(String phase) {
      phaseMarks.putIfAbsent(phase, () => <int>[]).add(
            buildWatch.elapsedMicroseconds,
          );
    }

    final builder = AiEmbeddingIndexBuildService(
      store: store,
      resolveEmbeddingModel: () async => resolved,
      releaseLocalRuntime: () async {},
      embedLocalBatch: ({required request}) async {
        embedCalls++;
        return _localResponse(request, resolved);
      },
      tokenCounter: counter,
      chunker: const AiEmbeddingChunker(),
    );

    final rssBefore = ProcessInfo.currentRss;
    final result = await builder.build(
      generationId: generationId,
      sources: [source],
      onProgress: (progress) {
        mark(progress.phase.name);
      },
    );
    buildWatch.stop();
    final rssAfter = ProcessInfo.currentRss;
    final counters = _SqlCounters.of(log);

    expect(result.chunkCount, chunkCount);
    expect(result.batchCount, chunkCount);
    expect(embedCalls, chunkCount);
    // Sealing and activation share one bounded streaming pass instead of
    // loading every row (and decoding every vector) at once or scanning twice.
    expect(counters.maxVectorQueryRows, lessThanOrEqualTo(256));
    expect(counters.vectorInsertCount, chunkCount);
    // Vectors are committed in atomic groups rather than one SQLite
    // transaction per single-item embedding batch.
    expect(
      counters.transactionCount,
      lessThanOrEqualTo(
        (chunkCount / AiEmbeddingIndexBuildService.defaultCommitGroupSize)
                .ceil() +
            4,
      ),
    );
    expect(counters.transactionCount, lessThan(chunkCount));
    expect(counters.vectorRowsRead, lessThanOrEqualTo(chunkCount + 8));

    final chunkingEnd = phaseMarks['embedding']!.first;
    final chunkingStart = phaseMarks['chunking']!.first;
    final sealingStart = phaseMarks['sealing']!.first;
    final completed = phaseMarks['completed']!.last;

    // ignore: avoid_print
    print('PERF fresh_total_ms=${buildWatch.elapsedMilliseconds} '
        'chunking_ms=${(chunkingEnd - chunkingStart) / 1000} '
        'embed_and_write_ms=${(sealingStart - chunkingEnd) / 1000} '
        'seal_and_activate_ms=${(completed - sealingStart) / 1000} '
        'vector_rounds=${(counters.vectorInsertCount / chunkCount).toStringAsFixed(1)} '
        'vector_rows_read=${counters.vectorRowsRead} '
        'max_query_rows=${counters.maxVectorQueryRows} '
        'vector_selects=${counters.vectorSelectCount} '
        'transactions=${counters.transactionCount} '
        'rss_delta_mb=${((rssAfter - rssBefore) / (1024 * 1024)).toStringAsFixed(1)}');

    // Store-level probes on separate generations.
    final chunker = const AiEmbeddingChunker();
    final bounded = await chunker.chunkWithinTokenBudget(
      source: source,
      maxInputTokens: resolved.modelConfig!.maxInputTokens!,
      countTokens: counter.countTokens,
    );
    final records = [
      for (final item in bounded)
        item.chunk.toVectorRecord(_unitVector(dimension)),
    ];
    final probeGeneration = AiEmbeddingIndexGeneration(
      generationId: 'perf-probe-generation',
      modelConfigId: identity.modelConfigId,
      modelFingerprint: identity.modelFingerprint,
      dimension: dimension,
      normalization: AiEmbeddingNormalization.l2,
      tokenizerId: identity.tokenizerId,
      tokenizerRevision: identity.tokenizerRevision,
      chunkingVersion: chunker.chunkingVersion,
      sourceSnapshotHash: sourceSnapshotHash,
      indexSchemaVersion: AiEmbeddingIndexBuildService.indexSchemaVersion,
      status: AiEmbeddingIndexGenerationStatus.building,
      createdAt: DateTime.utc(2026, 12, 30),
    );
    await store.createGeneration(probeGeneration);

    log.reset();
    final addOneWatch = Stopwatch()..start();
    for (final record in records) {
      await store.addVectors(
        generationId: probeGeneration.generationId,
        vectors: [record],
      );
    }
    addOneWatch.stop();
    final addOneCounters = _SqlCounters.of(log);

    log.reset();
    final readWatch = Stopwatch()..start();
    final loaded = await store.loadGenerationVectors(
      probeGeneration.generationId,
    );
    readWatch.stop();
    final readCounters = _SqlCounters.of(log);
    expect(loaded, hasLength(chunkCount));
    expect(readCounters.maxVectorQueryRows, lessThanOrEqualTo(256));

    final checksumWatch = Stopwatch()..start();
    final checksum = AiVectorIndexStore.computeManifestChecksum(
      generation: probeGeneration,
      vectors: records,
    );
    checksumWatch.stop();
    // ignore: avoid_print
    print('PERF store compute_checksum_ms=${checksumWatch.elapsedMilliseconds}');

    log.reset();
    final markWatch = Stopwatch()..start();
    await store.markValidating(
      probeGeneration.generationId,
      expectedVectorCount: records.length,
      expectedManifestChecksum: checksum,
    );
    markWatch.stop();
    final markCounters = _SqlCounters.of(log);
    expect(markCounters.maxVectorQueryRows, lessThanOrEqualTo(256));

    log.reset();
    final activateWatch = Stopwatch()..start();
    await store.activateGeneration(
      probeGeneration.generationId,
      expectedActiveGenerationId: generationId,
    );
    activateWatch.stop();
    final activateCounters = _SqlCounters.of(log);
    expect(activateCounters.maxVectorQueryRows, lessThanOrEqualTo(256));

    log.reset();
    final snapshotWatch = Stopwatch()..start();
    final snapshot = await store.loadActiveSnapshot();
    snapshotWatch.stop();
    final snapshotCounters = _SqlCounters.of(log);
    expect(snapshot?.vectors, hasLength(chunkCount));

    // ignore: avoid_print
    print('PERF store add_one_by_one_ms=${addOneWatch.elapsedMilliseconds} '
        'transactions=${addOneCounters.transactionCount} '
        'inserts=${addOneCounters.vectorInsertCount}');
    // ignore: avoid_print
    print('PERF store load_generation_vectors_ms=${readWatch.elapsedMilliseconds} '
        'rows_read=${readCounters.vectorRowsRead}');
    // ignore: avoid_print
    print('PERF store mark_validating_ms=${markWatch.elapsedMilliseconds} '
        'rows_read=${markCounters.vectorRowsRead}');
    // ignore: avoid_print
    print('PERF store activate_ms=${activateWatch.elapsedMilliseconds} '
        'rows_read=${activateCounters.vectorRowsRead}');
    // ignore: avoid_print
    print('PERF store load_active_snapshot_ms=${snapshotWatch.elapsedMilliseconds} '
        'rows_read=${snapshotCounters.vectorRowsRead}');

    // Compare writing the same corpus in one transaction vs one per vector.
    final bulkGeneration = AiEmbeddingIndexGeneration(
      generationId: 'perf-bulk-generation',
      modelConfigId: identity.modelConfigId,
      modelFingerprint: identity.modelFingerprint,
      dimension: dimension,
      normalization: AiEmbeddingNormalization.l2,
      tokenizerId: identity.tokenizerId,
      tokenizerRevision: identity.tokenizerRevision,
      chunkingVersion: chunker.chunkingVersion,
      sourceSnapshotHash: sourceSnapshotHash,
      indexSchemaVersion: AiEmbeddingIndexBuildService.indexSchemaVersion,
      status: AiEmbeddingIndexGenerationStatus.building,
      createdAt: DateTime.utc(2026, 12, 30),
    );
    await store.createGeneration(bulkGeneration);
    log.reset();
    final bulkWatch = Stopwatch()..start();
    await store.addVectors(
      generationId: bulkGeneration.generationId,
      vectors: records,
    );
    bulkWatch.stop();
    final bulkCounters = _SqlCounters.of(log);
    expect(bulkCounters.vectorInsertCount, chunkCount);
    // ignore: avoid_print
    print('PERF store add_bulk_ms=${bulkWatch.elapsedMilliseconds} '
        'transactions=${bulkCounters.transactionCount} '
        'inserts=${bulkCounters.vectorInsertCount}');

    // Resume from a committed 299/300 prefix, mirroring a killed background
    // build. The only missing chunk must be embedded; committed work must be
    // reused without re-embedding.
    final resumeGenerationId = 'perf-resume-generation';
    final resumeGeneration = AiEmbeddingIndexGeneration(
      generationId: resumeGenerationId,
      modelConfigId: identity.modelConfigId,
      modelFingerprint: identity.modelFingerprint,
      dimension: dimension,
      normalization: AiEmbeddingNormalization.l2,
      tokenizerId: identity.tokenizerId,
      tokenizerRevision: identity.tokenizerRevision,
      chunkingVersion: chunker.chunkingVersion,
      sourceSnapshotHash: sourceSnapshotHash,
      indexSchemaVersion: AiEmbeddingIndexBuildService.indexSchemaVersion,
      status: AiEmbeddingIndexGenerationStatus.building,
      createdAt: DateTime.utc(2026, 12, 30),
    );
    await store.createGeneration(resumeGeneration);
    for (final record in records.take(chunkCount - 1)) {
      await store.addVectors(
        generationId: resumeGenerationId,
        vectors: [record],
      );
    }
    var resumeEmbedCalls = 0;
    final resumeWatch = Stopwatch()..start();
    final resumePhaseMarks = <String, List<int>>{};
    void markResume(String phase) {
      resumePhaseMarks.putIfAbsent(phase, () => <int>[]).add(
            resumeWatch.elapsedMicroseconds,
          );
    }

    log.reset();
    final resumeBuilder = AiEmbeddingIndexBuildService(
      store: store,
      resolveEmbeddingModel: () async => resolved,
      releaseLocalRuntime: () async {},
      embedLocalBatch: ({required request}) async {
        resumeEmbedCalls++;
        return _localResponse(request, resolved);
      },
      tokenCounter: counter,
      chunker: const AiEmbeddingChunker(),
    );
    final resumeResult = await resumeBuilder.build(
      generationId: resumeGenerationId,
      sources: [source],
      onProgress: (progress) => markResume(progress.phase.name),
    );
    resumeWatch.stop();
    final resumeCounters = _SqlCounters.of(log);
    expect(resumeResult.generation.status, AiEmbeddingIndexGenerationStatus.active);
    expect(resumeEmbedCalls, 1);
    expect(resumeCounters.maxVectorQueryRows, lessThanOrEqualTo(256));
    expect(
      resumeCounters.vectorRowsRead,
      lessThanOrEqualTo(2 * chunkCount + 20),
    );
    expect(resumeCounters.transactionCount, lessThanOrEqualTo(6));
    final resumeSealStart = resumePhaseMarks['sealing']!.first;
    final resumeCompleted = resumePhaseMarks['completed']!.last;
    // ignore: avoid_print
    print('PERF resume_total_ms=${resumeWatch.elapsedMilliseconds} '
        'embed_calls=$resumeEmbedCalls '
        'seal_and_activate_ms=${(resumeCompleted - resumeSealStart) / 1000} '
        'vector_rows_read=${resumeCounters.vectorRowsRead} '
        'max_query_rows=${resumeCounters.maxVectorQueryRows} '
        'vector_selects=${resumeCounters.vectorSelectCount} '
        'transactions=${resumeCounters.transactionCount}');
  });

  test(
    'streams 6838 production-scale resume validation without retaining the corpus',
    () async {
      const productionChunkCount = 6838;
      const prefixCount = productionChunkCount - 1;
      final resolved = _localResolved(dimension: dimension);
      final identity = AiLocalEmbeddingIndexModelIdentity.fromResolved(resolved);
      final counter = _CheapTokenCounter();
      final chunker = const AiEmbeddingChunker();
      final source = _manyChunkSource(productionChunkCount);
      final bounded = await chunker.chunkWithinTokenBudget(
        source: source,
        maxInputTokens: resolved.modelConfig!.maxInputTokens!,
        countTokens: counter.countTokens,
      );
      expect(bounded, hasLength(productionChunkCount));
      final chunks = [for (final item in bounded) item.chunk];
      final chunkIndexById = <String, int>{
        for (var index = 0; index < chunks.length; index++)
          chunks[index].chunkId: index,
      };
      final sourceSnapshotHash = computeAiEmbeddingSourceSnapshotHash([source]);
      final generationId = AiEmbeddingIndexBuildService.stableLocalGenerationId(
        model: identity,
        sourceSnapshotHash: sourceSnapshotHash,
        chunkingVersion: chunker.chunkingVersion,
      );
      final generation = AiEmbeddingIndexGeneration(
        generationId: generationId,
        modelConfigId: identity.modelConfigId,
        modelFingerprint: identity.modelFingerprint,
        dimension: dimension,
        normalization: AiEmbeddingNormalization.l2,
        tokenizerId: identity.tokenizerId,
        tokenizerRevision: identity.tokenizerRevision,
        chunkingVersion: chunker.chunkingVersion,
        sourceSnapshotHash: sourceSnapshotHash,
        indexSchemaVersion: AiEmbeddingIndexBuildService.indexSchemaVersion,
        status: AiEmbeddingIndexGenerationStatus.building,
        createdAt: DateTime.utc(2026, 12, 30),
      );
      await store.createGeneration(generation);
      final seedWatch = Stopwatch()..start();
      final unitVector = _unitVector(dimension);
      for (var offset = 0; offset < prefixCount; offset += 256) {
        final end = offset + 256 > prefixCount ? prefixCount : offset + 256;
        final batch = <AiEmbeddingVectorRecord>[
          for (var index = offset; index < end; index++)
            chunks[index].toVectorRecord(unitVector),
        ];
        await store.addVectors(
          generationId: generationId,
          vectors: batch,
        );
      }
      seedWatch.stop();
      expect(await store.countVectors(generationId), prefixCount);
      // ignore: avoid_print
      print('PERF6838 seed_ms=${seedWatch.elapsedMilliseconds} '
          'vectors=$prefixCount '
          'transactions=${log.transactionCount} '
          'inserts=${log.vectorInsertCount}');

      // AFTER: page-at-a-time resume validation. Each record is decoded for
      // identity validation and released before the next row; the canonical
      // manifest checksum is streamed in the same pass.
      log.reset();
      var streamPeakLive = 0;
      AiVectorIndexStore.debugLiveDecodedVectorObserver = (live) {
        if (live > streamPeakLive) streamPeakLive = live;
      };
      final rssBeforeStream = ProcessInfo.currentRss;
      final streamWatch = Stopwatch()..start();
      String? lastChunkId;
      var streamSeen = 0;
      final streamScan = await store.scanStoredVectors(
        generationId,
        onRecord: (record) {
          if (lastChunkId != null &&
              record.chunkId.compareTo(lastChunkId!) <= 0) {
            throw StateError('PERF_STREAM_ORDER_INVALID');
          }
          lastChunkId = record.chunkId;
          if (record.values.length != dimension) {
            throw StateError('PERF_STREAM_DIMENSION_INVALID');
          }
          final expectedIndex = chunkIndexById[record.chunkId];
          if (expectedIndex == null || expectedIndex >= prefixCount) {
            throw StateError('PERF_STREAM_PREFIX_INVALID');
          }
          if (record.sourceId != chunks[expectedIndex].source.sourceId ||
              record.contentHash != chunks[expectedIndex].contentHash) {
            throw StateError('PERF_STREAM_IDENTITY_INVALID');
          }
          streamSeen++;
        },
      );
      streamWatch.stop();
      final rssAfterStream = ProcessInfo.currentRss;
      AiVectorIndexStore.debugLiveDecodedVectorObserver = null;
      final streamCounters = _SqlCounters.of(log);
      expect(streamScan.count, prefixCount);
      expect(streamSeen, prefixCount);
      expect(streamPeakLive, lessThanOrEqualTo(256));
      expect(streamPeakLive, lessThan(prefixCount));
      expect(streamCounters.maxVectorQueryRows, lessThanOrEqualTo(256));
      expect(streamCounters.vectorRowsRead, prefixCount);

      // BEFORE: the r17 full-materialization path that the resume check
      // replaced — load every vector, then build the chunkId Map and an ordered
      // List, then hash the canonical manifest from memory.
      log.reset();
      var legacyPeakLive = 0;
      AiVectorIndexStore.debugLiveDecodedVectorObserver = (live) {
        if (live > legacyPeakLive) legacyPeakLive = live;
      };
      final rssBeforeLegacy = ProcessInfo.currentRss;
      final legacyWatch = Stopwatch()..start();
      var legacyLoaded = await store.loadGenerationVectors(generationId);
      final legacyByChunkId = <String, AiEmbeddingVectorRecord>{};
      for (final record in legacyLoaded) {
        legacyByChunkId[record.chunkId] = record;
      }
      final legacyOrdered = <AiEmbeddingVectorRecord>[];
      for (var index = 0; index < legacyLoaded.length; index++) {
        legacyOrdered.add(legacyByChunkId.remove(chunks[index].chunkId)!);
      }
      final legacyChecksum = AiVectorIndexStore.computeManifestChecksum(
        generation: generation,
        vectors: legacyOrdered,
      );
      legacyWatch.stop();
      final rssAfterLegacy = ProcessInfo.currentRss;
      AiVectorIndexStore.debugLiveDecodedVectorObserver = null;
      final legacyCounters = _SqlCounters.of(log);
      expect(legacyOrdered, hasLength(prefixCount));
      expect(legacyPeakLive, prefixCount);
      expect(streamScan.checksum, legacyChecksum);
      // Drop the legacy corpus before measuring the end-to-end resume build.
      legacyLoaded = <AiEmbeddingVectorRecord>[];
      legacyOrdered.clear();
      legacyByChunkId.clear();

      // End-to-end resume: one committed prefix + one missing chunk, full
      // streaming verification, seal and activation.
      log.reset();
      var resumePeakLive = 0;
      AiVectorIndexStore.debugLiveDecodedVectorObserver = (live) {
        if (live > resumePeakLive) resumePeakLive = live;
      };
      final resumeMarks = <String, List<int>>{};
      final resumeWatch = Stopwatch()..start();
      void markResume(String phase) {
        resumeMarks.putIfAbsent(phase, () => <int>[]).add(
              resumeWatch.elapsedMicroseconds,
            );
      }

      var resumeEmbedCalls = 0;
      final rssBeforeResume = ProcessInfo.currentRss;
      final resumeBuilder = AiEmbeddingIndexBuildService(
        store: store,
        resolveEmbeddingModel: () async => resolved,
        releaseLocalRuntime: () async {},
        embedLocalBatch: ({required request}) async {
          resumeEmbedCalls++;
          return _localResponse(request, resolved);
        },
        tokenCounter: counter,
        chunker: chunker,
      );
      final resumeResult = await resumeBuilder.build(
        generationId: generationId,
        sources: [source],
        onProgress: (progress) => markResume(progress.phase.name),
      );
      resumeWatch.stop();
      final rssAfterResume = ProcessInfo.currentRss;
      AiVectorIndexStore.debugLiveDecodedVectorObserver = null;
      final resumeCounters = _SqlCounters.of(log);
      expect(
        resumeResult.generation.status,
        AiEmbeddingIndexGenerationStatus.active,
      );
      expect(resumeResult.chunkCount, productionChunkCount);
      expect(resumeEmbedCalls, 1);
      expect(resumeCounters.maxVectorQueryRows, lessThanOrEqualTo(256));
      // Prefix validation streams the committed prefix without hashing the
      // manifest, then the combined seal-and-activate transaction streams the
      // corpus once more: 2 full reads instead of 3.
      expect(
        resumeCounters.vectorRowsRead,
        lessThanOrEqualTo(2 * productionChunkCount + 20),
      );
      expect(resumeCounters.vectorInsertCount, 1);
      expect(resumeCounters.transactionCount, lessThanOrEqualTo(6));
      expect(resumePeakLive, lessThanOrEqualTo(256));
      expect(resumePeakLive, lessThan(prefixCount));
      expect(await store.countVectors(generationId), productionChunkCount);

      final resumeChunkingStart = resumeMarks['chunking']!.first;
      final resumeEmbeddingStart = resumeMarks['embedding']!.first;
      final resumeSealStart = resumeMarks['sealing']!.first;
      final resumeCompleted = resumeMarks['completed']!.last;

      // ignore: avoid_print
      print('PERF6838 legacy_load_validate_ms='
          '${legacyWatch.elapsedMilliseconds} '
          'rows_read=${legacyCounters.vectorRowsRead} '
          'bytes_read_mb=${(legacyCounters.vectorBytesRead / (1024 * 1024)).toStringAsFixed(1)} '
          'peak_live_vectors=$legacyPeakLive '
          'rss_delta_mb=${((rssAfterLegacy - rssBeforeLegacy) / (1024 * 1024)).toStringAsFixed(1)}');
      // ignore: avoid_print
      print('PERF6838 stream_scan_validate_ms='
          '${streamWatch.elapsedMilliseconds} '
          'rows_read=${streamCounters.vectorRowsRead} '
          'bytes_read_mb=${(streamCounters.vectorBytesRead / (1024 * 1024)).toStringAsFixed(1)} '
          'peak_live_vectors=$streamPeakLive '
          'rss_delta_mb=${((rssAfterStream - rssBeforeStream) / (1024 * 1024)).toStringAsFixed(1)}');
      // ignore: avoid_print
      print('PERF6838 resume_total_ms=${resumeWatch.elapsedMilliseconds} '
          'embed_calls=$resumeEmbedCalls '
          'chunking_ms=${(resumeEmbeddingStart - resumeChunkingStart) / 1000} '
          'verify_and_embed_ms=${(resumeSealStart - resumeEmbeddingStart) / 1000} '
          'seal_and_activate_ms=${(resumeCompleted - resumeSealStart) / 1000} '
          'rows_read=${resumeCounters.vectorRowsRead} '
          'bytes_read_mb=${(resumeCounters.vectorBytesRead / (1024 * 1024)).toStringAsFixed(1)} '
          'max_query_rows=${resumeCounters.maxVectorQueryRows} '
          'vector_selects=${resumeCounters.vectorSelectCount} '
          'transactions=${resumeCounters.transactionCount} '
          'peak_live_vectors=$resumePeakLive '
          'rss_delta_mb=${((rssAfterResume - rssBeforeResume) / (1024 * 1024)).toStringAsFixed(1)}');
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );

  test(
    'builds the 6838 production-scale corpus with grouped commits and one seal-and-activate scan',
    () async {
      const productionChunkCount = 6838;
      final resolved = _localResolved(dimension: dimension);
      final identity = AiLocalEmbeddingIndexModelIdentity.fromResolved(resolved);
      final counter = _CheapTokenCounter();
      const chunker = AiEmbeddingChunker();
      final source = _manyChunkSource(productionChunkCount);
      final sourceSnapshotHash = computeAiEmbeddingSourceSnapshotHash([source]);
      final generationId = AiEmbeddingIndexBuildService.stableLocalGenerationId(
        model: identity,
        sourceSnapshotHash: sourceSnapshotHash,
        chunkingVersion: chunker.chunkingVersion,
      );

      var embedCalls = 0;
      final marks = <String, List<int>>{};
      final watch = Stopwatch()..start();
      void mark(String phase) {
        marks.putIfAbsent(phase, () => <int>[]).add(watch.elapsedMicroseconds);
      }

      var peakLive = 0;
      AiVectorIndexStore.debugLiveDecodedVectorObserver = (live) {
        if (live > peakLive) peakLive = live;
      };
      final rssBefore = ProcessInfo.currentRss;
      final builder = AiEmbeddingIndexBuildService(
        store: store,
        resolveEmbeddingModel: () async => resolved,
        releaseLocalRuntime: () async {},
        embedLocalBatch: ({required request}) async {
          embedCalls++;
          return _localResponse(request, resolved);
        },
        tokenCounter: counter,
        chunker: chunker,
      );
      final result = await builder.build(
        generationId: generationId,
        sources: [source],
        onProgress: (progress) => mark(progress.phase.name),
      );
      watch.stop();
      final rssAfter = ProcessInfo.currentRss;
      AiVectorIndexStore.debugLiveDecodedVectorObserver = null;
      final counters = _SqlCounters.of(log);

      expect(result.generation.status, AiEmbeddingIndexGenerationStatus.active);
      expect(result.chunkCount, productionChunkCount);
      expect(result.batchCount, productionChunkCount);
      expect(embedCalls, productionChunkCount);
      expect(counters.maxVectorQueryRows, lessThanOrEqualTo(256));
      expect(counters.vectorInsertCount, productionChunkCount);
      // Grouped atomic commits: one durable SQLite transaction per group,
      // not one per single-item embedding batch.
      expect(
        counters.transactionCount,
        lessThanOrEqualTo(
          (productionChunkCount /
                      AiEmbeddingIndexBuildService.defaultCommitGroupSize)
                  .ceil() +
              4,
        ),
      );
      expect(counters.transactionCount, lessThan(productionChunkCount ~/ 16));
      // A fresh build validates, seals and activates in a single streaming
      // scan: no full re-read for activation.
      expect(
        counters.vectorRowsRead,
        lessThanOrEqualTo(productionChunkCount + 8),
      );
      expect(peakLive, lessThanOrEqualTo(256));
      expect(peakLive, lessThan(productionChunkCount));
      expect(await store.countVectors(generationId), productionChunkCount);
      expect(await store.getActiveGenerationId(), generationId);

      final db = await DatabaseHelper.instance.database;
      final manifest = await db.query(
        'ai_embedding_index_generations',
        columns: ['expected_vector_count', 'expected_manifest_checksum'],
        where: 'generation_id = ?',
        whereArgs: [generationId],
      );
      expect(manifest.single['expected_vector_count'], productionChunkCount);
      final checksum = manifest.single['expected_manifest_checksum'];
      expect(checksum, isA<String>());
      expect((checksum as String).length, 64);

      final chunkingStart = marks['chunking']!.first;
      final embeddingStart = marks['embedding']!.first;
      final sealingStart = marks['sealing']!.first;
      final completed = marks['completed']!.last;

      // ignore: avoid_print
      print('PERF6838_FRESH fresh_total_ms=${watch.elapsedMilliseconds} '
          'chunking_ms=${(embeddingStart - chunkingStart) / 1000} '
          'embed_and_write_ms=${(sealingStart - embeddingStart) / 1000} '
          'seal_and_activate_ms=${(completed - sealingStart) / 1000} '
          'embed_calls=$embedCalls '
          'rows_read=${counters.vectorRowsRead} '
          'bytes_read_mb=${(counters.vectorBytesRead / (1024 * 1024)).toStringAsFixed(1)} '
          'max_query_rows=${counters.maxVectorQueryRows} '
          'vector_selects=${counters.vectorSelectCount} '
          'transactions=${counters.transactionCount} '
          'inserts=${counters.vectorInsertCount} '
          'peak_live_vectors=$peakLive '
          'rss_delta_mb=${((rssAfter - rssBefore) / (1024 * 1024)).toStringAsFixed(1)}');
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
