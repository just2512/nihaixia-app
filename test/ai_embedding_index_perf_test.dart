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

class _SqlCounters {
  _SqlCounters(List<SqfliteLoggerEvent> logged)
      : events = List<SqfliteLoggerEvent>.of(logged);

  final List<SqfliteLoggerEvent> events;

  Iterable<SqfliteLoggerSqlEvent<dynamic>> get _sql sync* {
    for (final event in events) {
      if (event is SqfliteLoggerSqlEvent) yield event;
    }
  }

  int get vectorRowsRead {
    var total = 0;
    for (final event in _sql) {
      if (event.type == SqliteSqlCommandType.query &&
          event.sql.contains('ai_embedding_vectors')) {
        final result = event.result;
        if (result is List) total += result.length;
      }
    }
    return total;
  }

  int get maxVectorQueryRows {
    var maxRows = 0;
    for (final event in _sql) {
      if (event.type == SqliteSqlCommandType.query &&
          event.sql.contains('ai_embedding_vectors')) {
        final result = event.result;
        if (result is List && result.length > maxRows) {
          maxRows = result.length;
        }
      }
    }
    return maxRows;
  }

  int get vectorSelectCount {
    var total = 0;
    for (final event in _sql) {
      if (event.type == SqliteSqlCommandType.query &&
          event.sql.contains('ai_embedding_vectors')) {
        total++;
      }
    }
    return total;
  }

  int get vectorInsertCount {
    var total = 0;
    for (final event in events) {
      if (event is SqfliteLoggerBatchEvent) {
        for (final operation in event.operations) {
          if (operation.type == SqliteSqlCommandType.insert &&
              operation.sql.contains('ai_embedding_vectors')) {
            total++;
          }
        }
      } else if (event is SqfliteLoggerSqlEvent &&
          event.type == SqliteSqlCommandType.insert &&
          event.sql.contains('ai_embedding_vectors')) {
        total++;
      }
    }
    return total;
  }

  int get transactionCount {
    var total = 0;
    for (final event in _sql) {
      if (event.type == SqliteSqlCommandType.execute &&
          event.sql.trimLeft().toUpperCase().startsWith('BEGIN')) {
        total++;
      }
    }
    return total;
  }
}

void main() {
  late Directory directory;
  late List<SqfliteLoggerEvent> events;
  late AiVectorIndexStore store;

  const chunkCount = 300;
  const dimension = 768;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('ai-index-perf-');
    events = <SqfliteLoggerEvent>[];
    // ignore: experimental_member_use
    final loggingFactory = SqfliteDatabaseFactoryLogger(
      databaseFactoryFfi,
      options: SqfliteLoggerOptions(log: events.add),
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
    final counters = _SqlCounters(events);

    expect(result.chunkCount, chunkCount);
    expect(result.batchCount, chunkCount);
    expect(embedCalls, chunkCount);
    // Sealing must stream the stored corpus in bounded pages instead of loading
    // every row (and decoding every vector) at once.
    expect(counters.maxVectorQueryRows, lessThanOrEqualTo(256));
    expect(counters.vectorInsertCount, chunkCount);
    expect(counters.transactionCount, chunkCount + 3);
    expect(counters.vectorRowsRead, lessThanOrEqualTo(2 * chunkCount + 4));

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

    events.clear();
    final addOneWatch = Stopwatch()..start();
    for (final record in records) {
      await store.addVectors(
        generationId: probeGeneration.generationId,
        vectors: [record],
      );
    }
    addOneWatch.stop();
    final addOneCounters = _SqlCounters(events);

    events.clear();
    final readWatch = Stopwatch()..start();
    final loaded = await store.loadGenerationVectors(
      probeGeneration.generationId,
    );
    readWatch.stop();
    final readCounters = _SqlCounters(events);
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

    events.clear();
    final markWatch = Stopwatch()..start();
    await store.markValidating(
      probeGeneration.generationId,
      expectedVectorCount: records.length,
      expectedManifestChecksum: checksum,
    );
    markWatch.stop();
    final markCounters = _SqlCounters(events);
    expect(markCounters.maxVectorQueryRows, lessThanOrEqualTo(256));

    events.clear();
    final activateWatch = Stopwatch()..start();
    await store.activateGeneration(
      probeGeneration.generationId,
      expectedActiveGenerationId: generationId,
    );
    activateWatch.stop();
    final activateCounters = _SqlCounters(events);
    expect(activateCounters.maxVectorQueryRows, lessThanOrEqualTo(256));

    events.clear();
    final snapshotWatch = Stopwatch()..start();
    final snapshot = await store.loadActiveSnapshot();
    snapshotWatch.stop();
    final snapshotCounters = _SqlCounters(events);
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
    events.clear();
    final bulkWatch = Stopwatch()..start();
    await store.addVectors(
      generationId: bulkGeneration.generationId,
      vectors: records,
    );
    bulkWatch.stop();
    final bulkCounters = _SqlCounters(events);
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

    events.clear();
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
    final resumeCounters = _SqlCounters(events);
    expect(resumeResult.generation.status, AiEmbeddingIndexGenerationStatus.active);
    expect(resumeEmbedCalls, 1);
    expect(resumeCounters.maxVectorQueryRows, lessThanOrEqualTo(256));
    expect(resumeCounters.vectorRowsRead, lessThanOrEqualTo(3 * chunkCount + 10));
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
}
