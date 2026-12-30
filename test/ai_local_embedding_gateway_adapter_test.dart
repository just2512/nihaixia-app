import 'dart:async';

import 'package:dart_sentencepiece_tokenizer/dart_sentencepiece_tokenizer.dart';
import 'package:crypto/crypto.dart';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/ai_local_model_asset.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_local_embedding_gateway_adapter.dart';
import 'package:nihaisha_app/services/ai_model_gateway.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';
import 'package:nihaisha_app/services/local_ai_service.dart';

class _FakeEmbeddingTokenCounter implements AiLocalEmbeddingTokenCounter {
  _FakeEmbeddingTokenCounter({
    required this.count,
    this.tokenizerId = 'embeddinggemma_sentencepiece',
    this.tokenizerRevision = '8c9f652b5233a80313d5c848f3656e492cf0397f',
  });

  final int count;
  @override
  final String tokenizerId;
  @override
  final String tokenizerRevision;
  final List<String> inputs = [];

  @override
  Future<int> countTokens(String modelInput) async {
    inputs.add(modelInput);
    return count;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Uint8List pinnedTokenizerBytes;
  late SentencePieceTokenizer pinnedTokenizer;

  setUpAll(() {
    final compressed = File(
      'test/fixtures/embeddinggemma2-tokenizer.model.gz',
    ).readAsBytesSync();
    pinnedTokenizerBytes = Uint8List.fromList(gzip.decode(compressed));
    expect(pinnedTokenizerBytes, hasLength(4689013));
    expect(
      sha256.convert(pinnedTokenizerBytes).toString(),
      'e594c8a90eb08d8bda498ff4747977dc827ae0c3c56b5c0d41a605a22d02ef03',
    );
    pinnedTokenizer = SentencePieceTokenizer.fromBytes(
      pinnedTokenizerBytes,
      config: SentencePieceConfig.gemma,
    );
  });
  const modelFingerprint =
      '2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb';
  const modelRevision = '8c9f652b5233a80313d5c848f3656e492cf0397f';

  late AiResolvedTaskModel resolved;
  late AiLocalEmbeddingRequest request;

  setUp(() {
    final asset = AiLocalModelAsset(
      localAssetId: 'local-embedding-asset',
      modelIdentifier:
          'litert-community/embeddinggemma-2-text-270m-litert-lm',
      taskKind: AiTaskKind.embedding,
      assetSource: 'user_import',
      runtimeAdapterId: AiLocalEmbeddingGatewayAdapter.adapterIdentity,
      modelFormat: AiLocalEmbeddingGatewayAdapter.protocolIdentity,
      privateRelativePath: 'ai_models/embeddinggemma-2-text-270m.litertlm',
      byteLength: 164626432,
      sha256: modelFingerprint,
      manifestJson: '{}',
      installStatus: 'installed',
      modelRevision: modelRevision,
      tokenizerId: 'embeddinggemma_sentencepiece',
      tokenizerRevision: modelRevision,
      maxInputTokens: 512,
      embeddingDimension: 768,
      embeddingNormalization: 'l2',
      maxBatchItems: 1,
      licenseId: 'Apache-2.0',
      licenseUrl: 'https://www.apache.org/licenses/LICENSE-2.0',
    );
    final config = AiModelConfig(
      modelConfigId: 'local-embedding-config',
      displayName: 'Local EmbeddingGemma',
      taskKind: AiTaskKind.embedding,
      runtimeKind: AiRuntimeKind.local,
      modelIdentifier:
          'litert-community/embeddinggemma-2-text-270m-litert-lm',
      localAssetId: asset.localAssetId,
      enabled: true,
      modelRevision: modelRevision,
      modelFingerprint: modelFingerprint,
      tokenizerId: 'embeddinggemma_sentencepiece',
      tokenizerRevision: modelRevision,
      maxInputTokens: 512,
      embeddingDimension: 768,
      embeddingNormalization: 'l2',
      maxBatchItems: 1,
    );
    resolved = AiResolvedTaskModel(
      requestedTaskKind: AiTaskKind.embedding,
      selectionMode: AiTaskModelSelectionMode.explicit,
      modelConfig: config,
      localAsset: asset,
    );
    request = AiLocalEmbeddingRequest(
      purpose: AiLocalEmbeddingPurpose.query,
      inputs: [AiLocalEmbeddingInput(text: '咳嗽的常见原因')],
    );
  });

  Map<Object?, Object?> response({
    String? fingerprint,
    int dimension = 768,
    String normalization = 'l2',
    String purpose = 'query',
    List<List<double>>? vectors,
  }) {
    final vector = List<double>.filled(768, 0);
    vector[0] = 0.6;
    vector[1] = 0.8;
    return {
      'model_config_id': 'local-embedding-config',
      'local_asset_id': 'local-embedding-asset',
      'model_fingerprint': fingerprint ?? modelFingerprint,
      'dimension': dimension,
      'normalization': normalization,
      'purpose': purpose,
      'vectors': vectors ?? [vector],
    };
  }

  test('accepts a response bound to the exact model, asset and purpose', () {
    final parsed = AiLocalEmbeddingResponse.fromNativeMap(
      response(),
      resolved: resolved,
      request: request,
    );
    expect(parsed.modelConfigId, 'local-embedding-config');
    expect(parsed.localAssetId, 'local-embedding-asset');
    expect(parsed.modelFingerprint, modelFingerprint);
    expect(parsed.dimension, 768);
    expect(parsed.purpose, AiLocalEmbeddingPurpose.query);
    expect(parsed.vectors, hasLength(1));
    expect(parsed.vectors.single, hasLength(768));
  });

  test('rejects a response from another model fingerprint or asset', () {
    expect(
      () => AiLocalEmbeddingResponse.fromNativeMap(
        response(fingerprint: List<String>.filled(64, 'a').join()),
        resolved: resolved,
        request: request,
      ),
      throwsA(isA<AiModelGatewayException>()),
    );
    final wrongAsset = Map<Object?, Object?>.from(response())
      ..['local_asset_id'] = 'another-asset';
    expect(
      () => AiLocalEmbeddingResponse.fromNativeMap(
        wrongAsset,
        resolved: resolved,
        request: request,
      ),
      throwsA(isA<AiModelGatewayException>()),
    );
  });

  test('rejects mismatched batch count, vector dimensions and purpose', () {
    expect(
      () => AiLocalEmbeddingResponse.fromNativeMap(
        response(vectors: const []),
        resolved: resolved,
        request: request,
      ),
      throwsA(isA<AiModelGatewayException>()),
    );
    expect(
      () => AiLocalEmbeddingResponse.fromNativeMap(
        response(vectors: [const [1.0, 0.0]]),
        resolved: resolved,
        request: request,
      ),
      throwsA(isA<AiModelGatewayException>()),
    );
    expect(
      () => AiLocalEmbeddingResponse.fromNativeMap(
        response(purpose: 'document'),
        resolved: resolved,
        request: request,
      ),
      throwsA(isA<AiModelGatewayException>()),
    );
  });

  test('rejects non-finite and non-normalized output vectors', () {
    final nonFinite = List<double>.filled(768, 0);
    nonFinite[0] = double.nan;
    expect(
      () => AiLocalEmbeddingResponse.fromNativeMap(
        response(vectors: [nonFinite]),
        resolved: resolved,
        request: request,
      ),
      throwsA(isA<AiModelGatewayException>()),
    );
    final notNormalized = List<double>.filled(768, 0)..[0] = 2;
    expect(
      () => AiLocalEmbeddingResponse.fromNativeMap(
        response(vectors: [notNormalized]),
        resolved: resolved,
        request: request,
      ),
      throwsA(isA<AiModelGatewayException>()),
    );
  });

  test('rejects empty and oversized input requests', () {
    expect(
      () => AiLocalEmbeddingRequest(
        purpose: AiLocalEmbeddingPurpose.query,
        inputs: const [],
      ),
      throwsArgumentError,
    );
    expect(
      () => AiLocalEmbeddingInput(text: '  '),
      throwsArgumentError,
    );
    expect(
      () => AiLocalEmbeddingInput(text: 'x', title: 'two\nlines'),
      throwsArgumentError,
    );
  });

  test('normalizes chunk boundary whitespace before Native DTO validation', () {
    final input = AiLocalEmbeddingInput(text: '  \n正文\t ');
    expect(input.text, '正文');
    expect(
      input.modelInput(AiLocalEmbeddingPurpose.document),
      'title: none | text: 正文',
    );
    expect(
      () => AiLocalEmbeddingInput(text: ' \n \t '),
      throwsArgumentError,
    );
  });

  test('formats asymmetric query and document prefixes for token counting', () {
    expect(
      request.inputs.single.modelInput(request.purpose),
      'task: search result | query: 咳嗽的常见原因',
    );
    final document = AiLocalEmbeddingInput(text: '正文', title: '伤寒论');
    expect(
      document.modelInput(AiLocalEmbeddingPurpose.document),
      'title: 伤寒论 | text: 正文',
    );
    expect(
      AiLocalEmbeddingInput(text: '正文')
          .modelInput(AiLocalEmbeddingPurpose.document),
      'title: none | text: 正文',
    );
  });

  test('fails closed before Native dispatch when exact SentencePiece token counting is absent', () async {
    final adapter = AiLocalEmbeddingGatewayAdapter();
    await expectLater(
      adapter.invoke(model: resolved, request: request),
      throwsA(
        isA<AiModelGatewayException>().having(
          (error) => error.code,
          'code',
          'TOKEN_BUDGET_UNKNOWN',
        ),
      ),
    );
  });

  test('rejects model inputs above the selected exact tokenizer budget', () async {
    final counter = _FakeEmbeddingTokenCounter(count: 513);
    final adapter = AiLocalEmbeddingGatewayAdapter(tokenCounter: counter);
    await expectLater(
      adapter.invoke(model: resolved, request: request),
      throwsA(
        isA<AiModelGatewayException>().having(
          (error) => error.code,
          'code',
          'AI_LOCAL_EMBEDDING_INPUT_LIMIT_EXCEEDED',
        ),
      ),
    );
    expect(counter.inputs, ['task: search result | query: 咳嗽的常见原因']);
  });

  test('rejects tokenizer identity mismatch without estimating token usage', () async {
    final counter = _FakeEmbeddingTokenCounter(
      count: 10,
      tokenizerId: 'cl100k_base',
      tokenizerRevision: '2026-01',
    );
    final adapter = AiLocalEmbeddingGatewayAdapter(tokenCounter: counter);
    await expectLater(
      adapter.invoke(model: resolved, request: request),
      throwsA(
        isA<AiModelGatewayException>().having(
          (error) => error.code,
          'code',
          'AI_LOCAL_EMBEDDING_TOKENIZER_IDENTITY_MISMATCH',
        ),
      ),
    );
    expect(counter.inputs, isEmpty);
  });

  test('runs exact-tokenized embedding in one atomic Native runtime lease', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('com.nihaisha.app/local_ai');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <String>[];
    final counter = _FakeEmbeddingTokenCounter(count: 12);

    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      expect(call.method, 'embedLocalBatch');
      final arguments = call.arguments as Map<Object?, Object?>;
      expect(arguments['model_config_id'], 'local-embedding-config');
      expect(arguments['local_asset_id'], 'local-embedding-asset');
      expect(arguments['model_identifier'], 'litert-community/embeddinggemma-2-text-270m-litert-lm');
      expect(arguments['model_fingerprint'], modelFingerprint);
      expect(arguments['private_relative_path'], 'ai_models/embeddinggemma-2-text-270m.litertlm');
      expect(arguments['byte_length'], 164626432);
      expect(arguments['dimension'], 768);
      expect(arguments['normalization'], 'l2');
      expect(arguments['max_input_tokens'], 512);
      expect(arguments['max_batch_items'], 1);
      expect(arguments['token_counts'], [12]);
      return response();
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final adapter = AiLocalEmbeddingGatewayAdapter(
      localAiService: LocalAiService(channel: channel),
      tokenCounter: counter,
    );
    final result = await adapter.invoke(model: resolved, request: request);

    expect(result, isA<AiLocalEmbeddingResponse>());
    expect(calls, ['embedLocalBatch']);
    expect(counter.inputs, ['task: search result | query: 咳嗽的常见原因']);
  });

  test('propagates an atomic Native embedding failure without a second dispatch', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('com.nihaisha.app/local_ai');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <String>[];

    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      expect(call.method, 'embedLocalBatch');
      throw PlatformException(code: 'AI_LOCAL_EMBEDDING_EXECUTION_FAILED');
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final adapter = AiLocalEmbeddingGatewayAdapter(
      localAiService: LocalAiService(channel: channel),
      tokenCounter: _FakeEmbeddingTokenCounter(count: 12),
    );
    await expectLater(
      adapter.invoke(model: resolved, request: request),
      throwsA(isA<PlatformException>()),
    );
    expect(calls, ['embedLocalBatch']);
  });

  test('maps the transient Native pending-reasoning guard to a stable gateway code', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('com.nihaisha.app/local_ai');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <String>[];

    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      expect(call.method, 'embedLocalBatch');
      throw PlatformException(
        code: 'LOCAL_AI_ERROR',
        message: 'REASONING_PENDING_TURN_MUST_BE_FINALIZED_OR_REJECTED',
      );
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final adapter = AiLocalEmbeddingGatewayAdapter(
      localAiService: LocalAiService(channel: channel),
      tokenCounter: _FakeEmbeddingTokenCounter(count: 12),
    );
    await expectLater(
      adapter.invoke(model: resolved, request: request),
      throwsA(
        isA<AiModelGatewayException>().having(
          (error) => error.code,
          'code',
          AiLocalEmbeddingGatewayAdapter.reasoningTurnPendingCode,
        ),
      ),
    );
    expect(calls, ['embedLocalBatch']);
    expect(
      AiLocalEmbeddingGatewayAdapter.isReasoningTurnPendingError(
        const AiModelGatewayException(
          AiLocalEmbeddingGatewayAdapter.reasoningTurnPendingCode,
        ),
      ),
      isTrue,
    );
  });

  test('matches pinned EmbeddingGemma query and document token IDs', () {
    final queryText = String.fromCharCodes([
      0x6842, 0x679d, 0x6c64, 0x7ec4, 0x6210,
    ]);
    final queryInput = 'task: search result | query: $queryText';
    expect(
      pinnedTokenizer.encode(queryInput, addSpecialTokens: true).ids,
      [
        2, 8071, 236787, 3927, 1354, 1109, 7609, 236787,
        236743, 242140, 240986, 241319, 57762, 1,
      ],
    );

    final title = String.fromCharCodes([0x65b9, 0x5242]);
    final documentInput = 'title: $title | text: $queryText';
    expect(
      pinnedTokenizer.encode(documentInput, addSpecialTokens: true).ids,
      [
        2, 3250, 236787, 52534, 240397, 1109, 1816, 236787,
        236743, 242140, 240986, 241319, 57762, 1,
      ],
    );
    expect(pinnedTokenizer.encode(queryInput).ids, hasLength(14));
    expect(pinnedTokenizer.encode(documentInput).ids, hasLength(14));
  });

  test('preserves the pinned model Unicode identity normalizer behavior', () {
    expect(
      pinnedTokenizer.encode('ABC', addSpecialTokens: false).ids,
      [31348],
    );
    expect(
      pinnedTokenizer.encode('\uFF21\uFF22\uFF23', addSpecialTokens: false).ids,
      [239549, 241577, 240847],
    );
    expect(
      pinnedTokenizer.encode('\u00E9', addSpecialTokens: false).ids,
      [236859],
    );
    expect(
      pinnedTokenizer.encode('e\u0301', addSpecialTokens: false).ids,
      [236744, 238288],
    );
    expect(
      pinnedTokenizer.encode(
        ' hello  world ',
        addSpecialTokens: false,
      ).ids,
      [29104, 138, 12392, 236743],
    );
    expect(
      pinnedTokenizer.encode('hello world', addSpecialTokens: false).ids,
      [23391, 1902],
    );

    final astralText = String.fromCharCodes([0x1F9EA, 0x1F680]);
    expect(
      pinnedTokenizer
          .encode(
            'task: search result | query: $astralText',
            addSpecialTokens: true,
          )
          .ids,
      [
        2, 8071, 236787, 3927, 1354, 1109, 7609, 236787,
        236743, 251646, 242015, 1,
      ],
    );
  });

  test('uses the model special-token IDs and only adds configured BOS/EOS', () {
    expect(pinnedTokenizer.modelType, ModelType.bpe);
    expect(pinnedTokenizer.vocabSize, 262144);
    expect(pinnedTokenizer.vocab.padId, 0);
    expect(pinnedTokenizer.vocab.eosId, 1);
    expect(pinnedTokenizer.vocab.bosId, 2);
    expect(pinnedTokenizer.vocab.unkId, 3);

    expect(
      pinnedTokenizer.encode('<pad>', addSpecialTokens: false).ids,
      [236820, 13039, 236813],
    );
    expect(
      pinnedTokenizer.encode('<bos>', addSpecialTokens: false).ids,
      [236820, 46757, 236813],
    );
    expect(
      pinnedTokenizer.encode('<eos>', addSpecialTokens: false).ids,
      [236820, 211827, 236813],
    );
    expect(
      pinnedTokenizer.encode('<unk>', addSpecialTokens: false).ids,
      [236820, 4984, 236813],
    );
    expect(
      pinnedTokenizer.encode('Hello world', addSpecialTokens: true).ids,
      [2, 9259, 1902, 1],
    );
  });

  test('counts the exact prefixed inputs through the default Gateway tokenizer', () async {
    const channel = MethodChannel('com.nihaisha.app/local_ai');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <String>[];
    final tokenCounts = <List<int>>[];

    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'readEmbeddingTokenizerModel':
          return pinnedTokenizerBytes;
        case 'embedLocalBatch':
          final arguments = call.arguments as Map<Object?, Object?>;
          final rawCounts = arguments['token_counts'] as List<Object?>;
          tokenCounts.add(rawCounts.cast<int>());
          return response(purpose: arguments['purpose'] as String);
        case 'releaseEmbeddingModel':
          return {'released': true};
        default:
          throw StateError('Unexpected Local Embedding method: ' + call.method);
      }
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final adapter = AiLocalEmbeddingGatewayAdapter(
      localAiService: LocalAiService(channel: channel),
    );
    final queryText = String.fromCharCodes([
      0x6842, 0x679d, 0x6c64, 0x7ec4, 0x6210,
    ]);
    final queryRequest = AiLocalEmbeddingRequest(
      purpose: AiLocalEmbeddingPurpose.query,
      inputs: [AiLocalEmbeddingInput(text: queryText)],
    );
    await adapter.invoke(model: resolved, request: queryRequest);

    final documentTitle = String.fromCharCodes([0x65b9, 0x5242]);
    final documentRequest = AiLocalEmbeddingRequest(
      purpose: AiLocalEmbeddingPurpose.document,
      inputs: [
        AiLocalEmbeddingInput(text: queryText, title: documentTitle),
      ],
    );
    await adapter.invoke(model: resolved, request: documentRequest);

    expect(tokenCounts, [
      [14],
      [14],
    ]);
    expect(calls, [
      'readEmbeddingTokenizerModel',
      'embedLocalBatch',
      'embedLocalBatch',
    ]);
  });

  test('shares one tokenizer load across concurrent exact token counts', () async {
    const channel = MethodChannel('com.nihaisha.app/local_ai');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final tokenizerBytes = Completer<dynamic>();
    var readCount = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method != 'readEmbeddingTokenizerModel') {
        throw StateError('Unexpected method: ${call.method}');
      }
      readCount++;
      return tokenizerBytes.future;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final counter = AiLocalEmbeddingGemmaSentencePieceTokenCounter(
      localAiService: LocalAiService(channel: channel),
    );
    final first = counter.countTokens(
      'task: search result | query: Hello world',
    );
    final second = counter.countTokens(
      'title: none | text: Hello world',
    );

    await Future<void>.delayed(Duration.zero);
    expect(readCount, 1);
    tokenizerBytes.complete(pinnedTokenizerBytes);

    final counts = await Future.wait([first, second]);
    expect(counts, hasLength(2));
    expect(counts.every((count) => count > 0), isTrue);
    expect(readCount, 1);

    await counter.countTokens('task: search result | query: Reuse cache');
    expect(readCount, 1);
  });

  test('retries tokenizer loading after a fail-closed asset read', () async {
    const channel = MethodChannel('com.nihaisha.app/local_ai');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method != 'readEmbeddingTokenizerModel') {
        throw StateError('Unexpected method: ${call.method}');
      }
      if (calls.length == 1) {
        return pinnedTokenizerBytes.sublist(0, 3);
      }
      return pinnedTokenizerBytes;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final counter = AiLocalEmbeddingGemmaSentencePieceTokenCounter(
      localAiService: LocalAiService(channel: channel),
    );

    await expectLater(
      counter.countTokens('Hello world'),
      throwsA(
        isA<AiModelGatewayException>().having(
          (error) => error.code,
          'code',
          'TOKEN_BUDGET_UNKNOWN',
        ),
      ),
    );
    expect(calls, ['readEmbeddingTokenizerModel']);

    // A failed load must not leave a rejected Future cached indefinitely.
    // Once the underlying Native asset read succeeds, the next request may
    // load the exact tokenizer and return its reference count.
    expect(await counter.countTokens('Hello world'), 4);
    expect(calls, [
      'readEmbeddingTokenizerModel',
      'readEmbeddingTokenizerModel',
    ]);
  });

  test('fails closed when the Native tokenizer byte identity does not match', () async {
    const channel = MethodChannel('com.nihaisha.app/local_ai');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'readEmbeddingTokenizerModel') {
        return Uint8List.fromList([1, 2, 3]);
      }
      throw StateError('Tokenizer mismatch must stop before Native inference');
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final counter = AiLocalEmbeddingGemmaSentencePieceTokenCounter(
      localAiService: LocalAiService(channel: channel),
    );
    await expectLater(
      counter.countTokens('task: search result | query: Hello'),
      throwsA(
        isA<AiModelGatewayException>().having(
          (error) => error.code,
          'code',
          'TOKEN_BUDGET_UNKNOWN',
        ),
      ),
    );
    expect(calls, ['readEmbeddingTokenizerModel']);
  });

}
