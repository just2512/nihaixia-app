import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/ai_local_model_asset.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_local_embedding_gateway_adapter.dart';
import 'package:nihaisha_app/services/ai_model_gateway.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';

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

  test('runs one exact-tokenized embedding and releases the Native runtime lease', () async {
    TestDefaultBinaryMessengerBinding.ensureInitialized();
    const channel = MethodChannel('com.nihaisha.app/local_ai');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <String>[];
    final counter = _FakeEmbeddingTokenCounter(count: 12);

    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'loadEmbeddingModel':
          return {
            'loaded': true,
            'model_config_id': 'local-embedding-config',
            'local_asset_id': 'local-embedding-asset',
            'model_fingerprint': modelFingerprint,
          };
        case 'embedLocalBatch':
          final arguments = call.arguments as Map<Object?, Object?>;
          expect(arguments['token_counts'], [12]);
          return response();
        case 'releaseEmbeddingModel':
          return {'released': true};
        default:
          throw StateError('Unexpected Local Embedding method: ${call.method}');
      }
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final adapter = AiLocalEmbeddingGatewayAdapter(
      channel: channel,
      tokenCounter: counter,
    );
    final result = await adapter.invoke(model: resolved, request: request);

    expect(result, isA<AiLocalEmbeddingResponse>());
    expect(
      calls,
      ['loadEmbeddingModel', 'embedLocalBatch', 'releaseEmbeddingModel'],
    );
    expect(counter.inputs, ['task: search result | query: 咳嗽的常见原因']);
  });

  test('releases the Native runtime lease when embedding invocation fails', () async {
    TestDefaultBinaryMessengerBinding.ensureInitialized();
    const channel = MethodChannel('com.nihaisha.app/local_ai');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <String>[];

    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'loadEmbeddingModel':
          return {
            'loaded': true,
            'model_config_id': 'local-embedding-config',
            'local_asset_id': 'local-embedding-asset',
            'model_fingerprint': modelFingerprint,
          };
        case 'embedLocalBatch':
          throw PlatformException(code: 'AI_LOCAL_EMBEDDING_EXECUTION_FAILED');
        case 'releaseEmbeddingModel':
          return {'released': true};
        default:
          throw StateError('Unexpected Local Embedding method: ${call.method}');
      }
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final adapter = AiLocalEmbeddingGatewayAdapter(
      channel: channel,
      tokenCounter: _FakeEmbeddingTokenCounter(count: 12),
    );
    await expectLater(
      adapter.invoke(model: resolved, request: request),
      throwsA(isA<PlatformException>()),
    );

    expect(
      calls,
      ['loadEmbeddingModel', 'embedLocalBatch', 'releaseEmbeddingModel'],
    );
  });
}
