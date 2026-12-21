// Standalone two-phase, real-device acceptance entrypoint for interrupted
// Local Embedding index builds. It is compiled as the APK Dart entrypoint and
// launched with `adb shell am start`; it does not use the Flutter
// integration_test host driver or the WSL<->Windows VM Service bridge.
// Host protocol is documented in the task evidence/report.
// The model must already be installed by the App at
// <filesDir>/ai_models/embeddinggemma-2-text-270m.litertlm. This test never
// downloads or re-imports it.
// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart' hide expect, fail;
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/licensing/ai_model_access_platform.dart';
import 'package:nihaisha_app/models/ai_embedding_index_generation.dart';
import 'package:nihaisha_app/models/ai_local_model_asset.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_embedding_chunker.dart';
import 'package:nihaisha_app/services/ai_embedding_index_build_service.dart';
import 'package:nihaisha_app/services/ai_local_embedding_gateway_adapter.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';
import 'package:nihaisha_app/services/ai_vector_index_store.dart';
import 'package:nihaisha_app/services/local_ai_service.dart';

/// Standalone process assertions must not use flutter_test's `expect`, which
/// requires the test framework zone (`TestHandle.current`) and throws
/// OutsideTestException when launched directly from MainActivity.
Never fail(String message) => throw StateError('ACCEPTANCE_FAILED: $message');

bool _deepEquals(dynamic left, dynamic right) {
  if (identical(left, right)) return true;
  if (left is Set && right is Set) {
    return left.length == right.length &&
        left.every((item) => right.any((other) => _deepEquals(item, other)));
  }
  if (left is Iterable && right is Iterable) {
    final leftIterator = left.iterator;
    final rightIterator = right.iterator;
    while (true) {
      final hasLeft = leftIterator.moveNext();
      final hasRight = rightIterator.moveNext();
      if (hasLeft != hasRight) return false;
      if (!hasLeft) return true;
      if (!_deepEquals(leftIterator.current, rightIterator.current)) {
        return false;
      }
    }
  }
  if (left is Map && right is Map) {
    if (left.length != right.length) return false;
    for (final entry in left.entries) {
      if (!right.containsKey(entry.key) ||
          !_deepEquals(entry.value, right[entry.key])) {
        return false;
      }
    }
    return true;
  }
  return left == right;
}

void expect(dynamic actual, dynamic matcher, {String? reason}) {
  final bool matched;
  final String description;
  if (matcher is Matcher) {
    final matchState = <dynamic, dynamic>{};
    matched = matcher.matches(actual, matchState);
    description = '$matcher $matchState';
  } else {
    matched = _deepEquals(actual, matcher);
    description = matcher.toString();
  }
  if (!matched) {
    throw StateError(
      'ACCEPTANCE_EXPECT_FAILED: actual=$actual expected=$description'
      '${reason == null ? '' : ' reason=$reason'}',
    );
  }
}

/// Identity of the App-pinned EmbeddingGemma 2 Text 270M asset. These values
/// are the same constants the production import/provisioning path pins; they
/// are not test-invented and Native re-verifies them against the model file.
class _Pinned {
  static const String modelConfigId = 'model_embeddinggemma2_text_270m_8c9f652';
  static const String localAssetId = 'embeddinggemma2_text_270m_8c9f652';
  static const String modelIdentifier =
      'litert-community/embeddinggemma-2-text-270m-litert-lm';
  static const String modelRevision =
      '8c9f652b5233a80313d5c848f3656e492cf0397f';
  static const String modelFingerprint =
      '2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb';
  static const int modelByteLength = 164626432;
  static const int dimension = 768;
  static const int maxInputTokens = 512;
  static const int maxBatchItems = 1;
  static const String normalization = 'l2';
  static const String tokenizerId = 'embeddinggemma_sentencepiece';
  static const String tokenizerRevision = modelRevision;
  static const String privateRelativePath =
      'ai_models/embeddinggemma-2-text-270m.litertlm';
}

const String _dbFileName = 'index_process_restart_acceptance.db';
const String _markerFileName = 'phase1_marker.json';
const String _testDirectoryName = 'index_restart_acceptance';

/// Deterministic synthetic source snapshot. Contents are classical TCM text
/// already shipped in the App, not user data.
List<AiEmbeddingSourceDocument> _sources() => [
  AiEmbeddingSourceDocument.create(
    sourceId: 'acceptance-source-a',
    sourceVersion: 'v1',
    materialKind: 'classic',
    title: '验收样本一',
    sourceKey: 'acceptance/source-a',
    sourceLabel: '验收样本',
    localBacklink: 'MISSING',
    hasLocalBacklink: false,
    contentCompleteness: 'complete',
    content: '太阳之为病，脉浮，头项强痛而恶寒。',
  ),
  AiEmbeddingSourceDocument.create(
    sourceId: 'acceptance-source-b',
    sourceVersion: 'v1',
    materialKind: 'classic',
    title: '验收样本二',
    sourceKey: 'acceptance/source-b',
    sourceLabel: '验收样本',
    localBacklink: 'MISSING',
    hasLocalBacklink: false,
    contentCompleteness: 'complete',
    content: '阳明之为病，胃家实是也。',
  ),
  AiEmbeddingSourceDocument.create(
    sourceId: 'acceptance-source-c',
    sourceVersion: 'v1',
    materialKind: 'classic',
    title: '验收样本三',
    sourceKey: 'acceptance/source-c',
    sourceLabel: '验收样本',
    localBacklink: 'MISSING',
    hasLocalBacklink: false,
    contentCompleteness: 'complete',
    content: '少阳之为病，口苦，咽干，目眩也。',
  ),
];

AiEmbeddingSourceDocument _priorActiveSource() =>
    AiEmbeddingSourceDocument.create(
      sourceId: 'acceptance-prior-active-source',
      sourceVersion: 'v1',
      materialKind: 'classic',
      title: '旧活动代样本',
      sourceKey: 'acceptance/prior-active',
      sourceLabel: '验收样本',
      localBacklink: 'MISSING',
      hasLocalBacklink: false,
      contentCompleteness: 'complete',
      content: '太阴之为病，腹满而吐，食不下。',
    );

AiResolvedTaskModel _resolvedModel() {
  final asset = AiLocalModelAsset(
    localAssetId: _Pinned.localAssetId,
    modelIdentifier: _Pinned.modelIdentifier,
    taskKind: AiTaskKind.embedding,
    runtimeAdapterId: AiLocalEmbeddingGatewayAdapter.adapterIdentity,
    modelFormat: AiLocalEmbeddingGatewayAdapter.protocolIdentity,
    privateRelativePath: _Pinned.privateRelativePath,
    byteLength: _Pinned.modelByteLength,
    sha256: _Pinned.modelFingerprint,
    manifestJson: jsonEncode(<String, Object?>{
      'source': 'app_managed_download',
      'model_identifier': _Pinned.modelIdentifier,
      'revision': _Pinned.modelRevision,
      'file': p.basename(_Pinned.privateRelativePath),
    }),
    installStatus: 'installed',
    modelRevision: _Pinned.modelRevision,
    tokenizerId: _Pinned.tokenizerId,
    tokenizerRevision: _Pinned.tokenizerRevision,
    maxInputTokens: _Pinned.maxInputTokens,
    embeddingDimension: _Pinned.dimension,
    embeddingNormalization: _Pinned.normalization,
    maxBatchItems: _Pinned.maxBatchItems,
  );
  final model = AiModelConfig(
    modelConfigId: _Pinned.modelConfigId,
    displayName: 'EmbeddingGemma 2 Text 270M',
    taskKind: AiTaskKind.embedding,
    runtimeKind: AiRuntimeKind.local,
    modelIdentifier: _Pinned.modelIdentifier,
    localAssetId: _Pinned.localAssetId,
    enabled: true,
    modelRevision: _Pinned.modelRevision,
    modelFingerprint: _Pinned.modelFingerprint,
    tokenizerId: _Pinned.tokenizerId,
    tokenizerRevision: _Pinned.tokenizerRevision,
    maxInputTokens: _Pinned.maxInputTokens,
    embeddingDimension: _Pinned.dimension,
    embeddingNormalization: _Pinned.normalization,
    maxBatchItems: _Pinned.maxBatchItems,
  );
  return AiResolvedTaskModel(
    requestedTaskKind: AiTaskKind.embedding,
    selectionMode: AiTaskModelSelectionMode.explicit,
    modelConfig: model,
    localAsset: asset,
  );
}

class _Harness {
  _Harness({
    required this.directory,
    required this.dbFile,
    required this.markerFile,
    required this.localAiService,
    required this.tokenCounter,
    required this.adapter,
    required this.resolved,
  });

  final Directory directory;
  final File dbFile;
  final File markerFile;
  final LocalAiService localAiService;
  final AiLocalEmbeddingTokenCounter tokenCounter;
  final AiLocalEmbeddingGatewayAdapter adapter;
  final AiResolvedTaskModel resolved;

  static Future<_Harness> prepare() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory(p.join(support.path, _testDirectoryName));
    if (!await directory.exists()) await directory.create(recursive: true);
    final dbFile = File(p.join(directory.path, _dbFileName));
    final markerFile = File(p.join(directory.path, _markerFileName));
    DatabaseHelper.configureTestDatabase(
      _dbFileName,
      directoryPath: directory.path,
    );

    final localAiService = LocalAiService();
    final counter = AiLocalEmbeddingGemmaSentencePieceTokenCounter(
      localAiService: localAiService,
    );
    final resolved = _resolvedModel();
    final adapter = AiLocalEmbeddingGatewayAdapter(
      localAiService: localAiService,
      tokenCounter: counter,
    );
    return _Harness(
      directory: directory,
      dbFile: dbFile,
      markerFile: markerFile,
      localAiService: localAiService,
      tokenCounter: counter,
      adapter: adapter,
      resolved: resolved,
    );
  }

  /// Fails closed with the exact operator action when the App-pinned model is
  /// not already installed. The test must never download it.
  Future<void> requireModelInstalled() async {
    final modelFile = File(
      p.join(directory.parent.path, _Pinned.privateRelativePath),
    );
    if (!modelFile.existsSync()) {
      final status = await localAiService.getEmbeddingModelStatus();
      fail(
        'MODEL_ASSET_NOT_INSTALLED: expected ${modelFile.path} '
        '(status=$status). Push the pinned model first: '
        'adb push embeddinggemma-2-text-270m.litertlm /data/local/tmp/ && '
        'adb shell run-as com.nihaisha.nihaisha_app mkdir -p files/ai_models && '
        'adb shell run-as com.nihaisha.nihaisha_app cp '
        '/data/local/tmp/embeddinggemma-2-text-270m.litertlm '
        'files/${_Pinned.privateRelativePath}',
      );
    }
    await MethodChannelAiModelAccessPlatform().setEnabled(true);
  }

  Future<List<AiEmbeddingTokenBoundedChunk>> chunk(
    List<AiEmbeddingSourceDocument> sources,
    int maxInputTokens,
  ) async {
    final ordered = List<AiEmbeddingSourceDocument>.of(sources)
      ..sort((left, right) => left.sourceId.compareTo(right.sourceId));
    final docCounter = AiLocalEmbeddingDocumentTokenCounter(tokenCounter);
    final bounded = <AiEmbeddingTokenBoundedChunk>[];
    for (final source in ordered) {
      bounded.addAll(
        await const AiEmbeddingChunker().chunkWithinTokenBudget(
          source: source,
          maxInputTokens: maxInputTokens,
          countTokens: docCounter.countTokens,
        ),
      );
    }
    return bounded;
  }

  Future<List<double>> embedOne(String text) async {
    final response = await adapter.invoke(
      model: resolved,
      request: AiLocalEmbeddingRequest(
        purpose: AiLocalEmbeddingPurpose.document,
        inputs: [AiLocalEmbeddingInput(text: text)],
      ),
    );
    if (response is! AiLocalEmbeddingResponse) {
      throw StateError('LOCAL_EMBEDDING_RESPONSE_TYPE_INVALID');
    }
    return response.vectors.single;
  }

  Future<void> releaseRuntime() async {
    await localAiService.releaseEmbeddingModel();
    await MethodChannelAiModelAccessPlatform().setEnabled(false);
  }
}

double _l2Norm(List<double> values) {
  var sum = 0.0;
  for (final value in values) {
    sum += value * value;
  }
  return sum.isFinite ? math.sqrt(sum) : double.nan;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final support = await getApplicationSupportDirectory();
  final directory = Directory(p.join(support.path, _testDirectoryName));
  if (!await directory.exists()) await directory.create(recursive: true);
  final phaseFile = File(p.join(directory.path, 'phase.txt'));
  final resultFile = File(
    p.join(support.path, 'index_restart_acceptance_result_phase.txt'),
  );
  var phase = '';
  try {
    if (!phaseFile.existsSync()) {
      throw StateError('INDEX_RESTART_PHASE_FILE_MISSING: ${phaseFile.path}');
    }
    phase = phaseFile.readAsStringSync().trim();
    if (phase != '1' && phase != '2') {
      throw StateError(
        'INDEX_RESTART_PHASE_UNSUPPORTED: $phase (expected 1 or 2)',
      );
    }
    final harness = await _Harness.prepare();
    await harness.requireModelInstalled();
    try {
      switch (phase) {
        case '1':
          await _runPhase1(harness);
        case '2':
          await _runPhase2(harness);
      }
    } finally {
      if (phase == '2') {
        await _cleanup(harness);
      }
    }
    await resultFile.writeAsString('OK phase=$phase\n', flush: true);
  } on Object catch (error, stackTrace) {
    try {
      await resultFile.writeAsString(
        'ERROR phase=$phase\n$error\n$stackTrace\n',
        flush: true,
      );
    } on Object {
      // Result write failure must not hide the original failure.
    }
    rethrow;
  }
}

/// Phase 1 seeds a real previous ACTIVE generation, then creates the new
/// BUILDING generation and commits exactly one real Native batch. It leaves the
/// SQLite connection and Native runtime open; the operator kills the process.
Future<void> _runPhase1(_Harness harness) async {
  final store = AiVectorIndexStore();
  final resolved = harness.resolved;
  final identity = AiLocalEmbeddingIndexModelIdentity.fromResolved(resolved);
  const chunker = AiEmbeddingChunker();

  // 1. A real previous ACTIVE generation, so activation after restart can be
  // checked for atomic retirement without harming unrelated rows.
  final priorSources = [_priorActiveSource()];
  final priorBounded = await harness.chunk(
    priorSources,
    resolved.modelConfig!.maxInputTokens!,
  );
  expect(priorBounded, hasLength(1));
  final priorSnapshotHash = computeAiEmbeddingSourceSnapshotHash(priorSources);
  final priorGeneration = AiEmbeddingIndexGeneration(
    generationId: 'acceptance-prior-active-generation',
    modelConfigId: identity.modelConfigId,
    modelFingerprint: identity.modelFingerprint,
    dimension: identity.dimension,
    normalization: AiEmbeddingNormalization.l2,
    tokenizerId: identity.tokenizerId,
    tokenizerRevision: identity.tokenizerRevision,
    chunkingVersion: chunker.chunkingVersion,
    sourceSnapshotHash: priorSnapshotHash,
    indexSchemaVersion: AiEmbeddingIndexBuildService.indexSchemaVersion,
    status: AiEmbeddingIndexGenerationStatus.building,
    createdAt: DateTime.now().toUtc(),
  );
  await store.createGeneration(priorGeneration);
  final priorVector = priorBounded.single.chunk.toVectorRecord(
    await harness.embedOne(priorBounded.single.chunk.content),
  );
  await store.addVectors(
    generationId: priorGeneration.generationId,
    vectors: [priorVector],
  );
  final priorChecksum = AiVectorIndexStore.computeManifestChecksum(
    generation: priorGeneration,
    vectors: [priorVector],
  );
  await store.markValidating(
    priorGeneration.generationId,
    expectedVectorCount: 1,
    expectedManifestChecksum: priorChecksum,
  );
  await store.activateGeneration(
    priorGeneration.generationId,
    expectedActiveGenerationId: null,
  );
  expect(await store.getActiveGenerationId(), priorGeneration.generationId);

  // 2. New BUILDING generation for the restart acceptance snapshot.
  final sources = _sources();
  final ordered = List<AiEmbeddingSourceDocument>.of(sources)
    ..sort((left, right) => left.sourceId.compareTo(right.sourceId));
  final bounded = await harness.chunk(
    sources,
    resolved.modelConfig!.maxInputTokens!,
  );
  expect(
    bounded.length,
    greaterThanOrEqualTo(2),
    reason: 'acceptance snapshot must produce more than one Native batch',
  );
  final sourceSnapshotHash = computeAiEmbeddingSourceSnapshotHash(sources);
  final generationId = AiEmbeddingIndexBuildService.stableLocalGenerationId(
    model: identity,
    sourceSnapshotHash: sourceSnapshotHash,
    chunkingVersion: chunker.chunkingVersion,
  );
  final generation = AiEmbeddingIndexGeneration(
    generationId: generationId,
    modelConfigId: identity.modelConfigId,
    modelFingerprint: identity.modelFingerprint,
    dimension: identity.dimension,
    normalization: AiEmbeddingNormalization.l2,
    tokenizerId: identity.tokenizerId,
    tokenizerRevision: identity.tokenizerRevision,
    chunkingVersion: chunker.chunkingVersion,
    sourceSnapshotHash: sourceSnapshotHash,
    indexSchemaVersion: AiEmbeddingIndexBuildService.indexSchemaVersion,
    status: AiEmbeddingIndexGenerationStatus.building,
    createdAt: DateTime.now().toUtc(),
  );
  await store.createGeneration(generation);

  // 3. Exactly one real Native batch. This is the durable prefix phase 2 must
  // reuse instead of recomputing.
  final prefixChunk = bounded.first.chunk;
  final prefixValues = await harness.embedOne(prefixChunk.content);
  expect(prefixValues, hasLength(_Pinned.dimension));
  final prefixNorm = _l2Norm(prefixValues);
  expect(prefixNorm.isFinite && prefixNorm > 0, isTrue);
  final prefixRecord = prefixChunk.toVectorRecord(prefixValues);
  await store.addVectors(generationId: generationId, vectors: [prefixRecord]);
  expect(await store.countVectors(generationId), 1);

  final marker = <String, Object?>{
    'schemaVersion': 1,
    'createdAt': DateTime.now().toUtc().toIso8601String(),
    'dbPath': harness.dbFile.path,
    'generationId': generationId,
    'priorActiveGenerationId': priorGeneration.generationId,
    'chunkingVersion': chunker.chunkingVersion,
    'sourceSnapshotHash': sourceSnapshotHash,
    'orderedSourceIds': ordered.map((source) => source.sourceId).toList(),
    'totalChunkIds': bounded.map((item) => item.chunk.chunkId).toList(),
    'totalChunkContents': bounded.map((item) => item.chunk.content).toList(),
    'committedChunkIds': [prefixChunk.chunkId],
    'committedNorms': [prefixNorm],
    'expectedVectorCount': bounded.length,
    'modelConfigId': identity.modelConfigId,
    'modelFingerprint': identity.modelFingerprint,
    'dimension': identity.dimension,
    'normalization': identity.normalization,
    'tokenizerId': identity.tokenizerId,
    'tokenizerRevision': identity.tokenizerRevision,
  };
  await harness.markerFile.writeAsString(jsonEncode(marker), flush: true);

  // Intentionally no closeTestDatabase() and no runtime release: the operator
  // force-stops the package so phase 2 starts from an abruptly ended process.
  print('INDEX_RESTART_DB_PATH=${harness.dbFile.path}');
  print('INDEX_RESTART_MARKER_PATH=${harness.markerFile.path}');
  print('INDEX_RESTART_GENERATION_ID=$generationId');
  print('INDEX_RESTART_COMMITTED_CHUNKS=1 TOTAL_CHUNKS=${bounded.length}');
  print('INDEX_RESTART_PHASE1_COMMITTED');
}

/// Phase 2 restarts cold, reloads the same generation, must embed only the
/// remaining chunks, seals and activates atomically, and checks the previous
/// ACTIVE generation's rows are intact.
Future<void> _runPhase2(_Harness harness) async {
  if (!harness.markerFile.existsSync()) {
    fail('PHASE1_MARKER_MISSING: ${harness.markerFile.path}');
  }
  if (!harness.dbFile.existsSync()) {
    fail('PHASE1_DB_MISSING: ${harness.dbFile.path}');
  }
  final marker = jsonDecode(
    await harness.markerFile.readAsString(),
  ) as Map<String, dynamic>;
  expect(marker['schemaVersion'], 1);
  expect(marker['dbPath'], harness.dbFile.path);
  expect(
    harness.dbFile.path.contains('/databases/'),
    isFalse,
    reason: 'acceptance must use its isolated database, not the production DB',
  );

  final store = AiVectorIndexStore();
  final generationId = marker['generationId'] as String;
  final priorActiveGenerationId = marker['priorActiveGenerationId'] as String;
  final totalChunkIds = (marker['totalChunkIds'] as List).cast<String>();
  final committedChunkIds = (marker['committedChunkIds'] as List)
      .cast<String>();
  final committedNorms = (marker['committedNorms'] as List).cast<num>();
  final expectedVectorCount = marker['expectedVectorCount'] as int;
  expect(expectedVectorCount, totalChunkIds.length);

  // The restart must not have lost the committed batch or the BUILDING state.
  final staged = await store.getGeneration(generationId);
  expect(staged, isNotNull);
  final stagedGeneration = staged!;
  expect(stagedGeneration.status, AiEmbeddingIndexGenerationStatus.building);
  expect(stagedGeneration.modelConfigId, marker['modelConfigId']);
  expect(stagedGeneration.modelFingerprint, marker['modelFingerprint']);
  expect(stagedGeneration.dimension, marker['dimension']);
  expect(stagedGeneration.normalization.name, marker['normalization']);
  expect(stagedGeneration.tokenizerId, marker['tokenizerId']);
  expect(stagedGeneration.tokenizerRevision, marker['tokenizerRevision']);
  expect(stagedGeneration.chunkingVersion, marker['chunkingVersion']);
  expect(stagedGeneration.sourceSnapshotHash, marker['sourceSnapshotHash']);
  expect(
    stagedGeneration.indexSchemaVersion,
    AiEmbeddingIndexBuildService.indexSchemaVersion,
  );
  expect(await store.countVectors(generationId), committedChunkIds.length);

  // BUILDING must not carry a sealed manifest before the resume completes.
  final db = await DatabaseHelper.instance.database;
  final stagedManifest = await db.query(
    'ai_embedding_index_generations',
    columns: ['expected_vector_count', 'expected_manifest_checksum'],
    where: 'generation_id = ?',
    whereArgs: [generationId],
    limit: 1,
  );
  expect(stagedManifest, hasLength(1));
  expect(stagedManifest.single['expected_vector_count'], isNull);
  expect(stagedManifest.single['expected_manifest_checksum'], isNull);
  final prefixBefore = await store.loadGenerationVectors(generationId);
  expect(
    prefixBefore.map((vector) => vector.chunkId).toSet(),
    committedChunkIds.toSet(),
  );
  for (var index = 0; index < prefixBefore.length; index++) {
    final norm = _l2Norm(prefixBefore[index].values);
    expect(norm, closeTo(committedNorms[index].toDouble(), 1e-4));
  }

  // The production discovery path must find the same resumable generation.
  final discovered = await store.findResumableGeneration(
    modelConfigId: marker['modelConfigId'] as String,
    modelFingerprint: marker['modelFingerprint'] as String,
    dimension: marker['dimension'] as int,
    normalization: marker['normalization'] as String,
    tokenizerId: marker['tokenizerId'] as String,
    tokenizerRevision: marker['tokenizerRevision'] as String,
    chunkingVersion: marker['chunkingVersion'] as String,
    sourceSnapshotHash: marker['sourceSnapshotHash'] as String,
    indexSchemaVersion: AiEmbeddingIndexBuildService.indexSchemaVersion,
  );
  expect(discovered?.generationId, generationId);

  // Re-derive the deterministic chunk manifest. Any drift would be a real
  // failure, not something to paper over.
  final sources = _sources();
  final bounded = await harness.chunk(
    sources,
    harness.resolved.modelConfig!.maxInputTokens!,
  );
  expect(bounded.map((item) => item.chunk.chunkId).toList(), totalChunkIds);

  final embeddedTexts = <String>[];
  var localBatchCalls = 0;
  var releaseCalls = 0;
  final builder = AiEmbeddingIndexBuildService(
    store: store,
    resolveEmbeddingModel: () async => harness.resolved,
    releaseLocalRuntime: () async {
      releaseCalls++;
      await harness.localAiService.releaseEmbeddingModel();
    },
    embedLocalBatch: ({required request}) async {
      localBatchCalls++;
      embeddedTexts.addAll(request.inputs.map((input) => input.text));
      final response = await harness.adapter.invoke(
        model: harness.resolved,
        request: request,
      );
      if (response is! AiLocalEmbeddingResponse) {
        throw StateError('LOCAL_EMBEDDING_RESPONSE_TYPE_INVALID');
      }
      return response;
    },
    tokenCounter: AiLocalEmbeddingDocumentTokenCounter(harness.tokenCounter),
    chunker: const AiEmbeddingChunker(),
  );

  final result = await builder.build(
    generationId: generationId,
    sources: sources,
  );

  // Only the not-yet-committed suffix may be sent to the real runtime.
  final remainingChunks = bounded
      .where((item) => !committedChunkIds.contains(item.chunk.chunkId))
      .toList();
  expect(embeddedTexts, hasLength(remainingChunks.length));
  expect(localBatchCalls, remainingChunks.length);
  for (final committedChunkId in committedChunkIds) {
    final committedText = bounded
        .firstWhere((item) => item.chunk.chunkId == committedChunkId)
        .chunk
        .content;
    expect(embeddedTexts, isNot(contains(committedText)));
  }
  expect(localBatchCalls, expectedVectorCount - committedChunkIds.length);

  // Sealed and atomically activated with the expected manifest.
  expect(result.generation.status, AiEmbeddingIndexGenerationStatus.active);
  expect(result.generation.generationId, generationId);
  expect(result.chunkCount, expectedVectorCount);
  expect(result.batchCount, expectedVectorCount);
  expect(releaseCalls, 1);

  // New generation ACTIVE, previous ACTIVE retired, and its rows untouched.
  expect(await store.getActiveGenerationId(), generationId);
  final priorAfter = await store.getGeneration(priorActiveGenerationId);
  expect(priorAfter?.status, AiEmbeddingIndexGenerationStatus.retired);
  expect(await store.countVectors(priorActiveGenerationId), 1);

  final snapshot = await store.loadActiveSnapshot();
  expect(snapshot, isNotNull);
  final activeSnapshot = snapshot!;
  expect(activeSnapshot.generation.generationId, generationId);
  expect(
    activeSnapshot.generation.modelFingerprint,
    marker['modelFingerprint'],
  );
  expect(activeSnapshot.generation.dimension, marker['dimension']);
  expect(activeSnapshot.generation.normalization.name, marker['normalization']);
  expect(
    activeSnapshot.generation.sourceSnapshotHash,
    marker['sourceSnapshotHash'],
  );
  expect(activeSnapshot.vectors, hasLength(expectedVectorCount));
  expect(
    activeSnapshot.vectors.map((vector) => vector.chunkId).toSet(),
    totalChunkIds.toSet(),
  );
  // Sealed manifest checksum and vector count must match the persisted ACTIVE
  // rows after atomic activation.
  final sealedManifest = await db.query(
    'ai_embedding_index_generations',
    columns: ['expected_vector_count', 'expected_manifest_checksum'],
    where: 'generation_id = ?',
    whereArgs: [generationId],
    limit: 1,
  );
  expect(sealedManifest, hasLength(1));
  expect(sealedManifest.single['expected_vector_count'], expectedVectorCount);
  final sealedChecksum = sealedManifest.single['expected_manifest_checksum'];
  expect(
    sealedChecksum is String &&
        RegExp(r'^[0-9a-f]{64}$').hasMatch(sealedChecksum),
    isTrue,
    reason: 'sealed manifest checksum must be a lowercase SHA-256 digest',
  );
  final computedChecksum = AiVectorIndexStore.computeManifestChecksum(
    generation: activeSnapshot.generation,
    vectors: activeSnapshot.vectors,
  );
  expect(sealedChecksum, computedChecksum);
  // Prefix vectors were reused byte-for-byte, not re-embedded.
  for (final prefix in prefixBefore) {
    final active = activeSnapshot.vectors.firstWhere(
      (vector) => vector.chunkId == prefix.chunkId,
    );
    expect(active.values, prefix.values);
  }
  for (final vector in activeSnapshot.vectors) {
    expect(vector.values, hasLength(_Pinned.dimension));
    expect(_l2Norm(vector.values), closeTo(1.0, 1e-3));
  }

  print('INDEX_RESTART_PHASE2_ACTIVE=$generationId');
  print('INDEX_RESTART_PHASE2_EMBEDDED=${embeddedTexts.length}');
  print('INDEX_RESTART_PHASE2_VECTORS=${activeSnapshot.vectors.length}');
  print('INDEX_RESTART_PHASE2_CHECKSUM=$sealedChecksum');
}

Future<void> _cleanup(_Harness harness) async {
  try {
    await harness.releaseRuntime();
  } on Object catch (error) {
    print('INDEX_RESTART_RELEASE_WARNING=$error');
  } finally {
    await DatabaseHelper.closeTestDatabase();
    for (final suffix in const ['', '-wal', '-shm']) {
      final file = File('${harness.dbFile.path}$suffix');
      if (file.existsSync()) await file.delete();
    }
    if (harness.markerFile.existsSync()) await harness.markerFile.delete();
    if (harness.directory.existsSync()) {
      await harness.directory.delete(recursive: true);
    }
  }
  print('INDEX_RESTART_CLEANED=${harness.directory.path}');
}
