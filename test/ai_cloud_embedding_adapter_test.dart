import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_cloud_reasoning_consent.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_cloud_embedding_adapter.dart';
import 'package:nihaisha_app/services/ai_cl100k_base_tokenizer.dart';
import 'package:nihaisha_app/services/ai_http_transport.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';


class _RepositoryTokenizerAssetBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    if (key != AiCl100kBaseTokenizer.vocabularyAssetPath) {
      throw StateError('Unexpected tokenizer asset path: $key');
    }
    return ByteData.sublistView(await File(key).readAsBytes());
  }
}

class _ResponseClient extends http.BaseClient {
  _ResponseClient(this.handler);
  final Future<http.StreamedResponse> Function(http.BaseRequest) handler;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => handler(request);
  @override
  void close() {}
}

AiResolvedTaskModel _resolved({
  String providerProtocol = 'openai-embeddings',
  String apiProtocol = 'openai-embeddings-v1',
  String baseUrl = 'https://api.example.test/v1',
  String normalization = 'l2',
  int dimension = 2,
  int maxBatch = 4,
  int maxInput = 128,
  String modelId = 'embedding-model-v1',
  String? modelFingerprint,
  String? tokenizerId,
  String? tokenizerRevision,
  AiTaskKind task = AiTaskKind.embedding,
  bool providerEnabled = true,
  bool modelEnabled = true,
  String? configProviderId,
}) {
  final provider = AiProviderConfig(
    providerId: 'user-provider',
    displayName: 'User provider',
    protocolAdapterId: providerProtocol,
    baseUrl: baseUrl,
    credentialRef: 'aicred:v1:opaque',
    enabled: providerEnabled,
  );
  final config = AiModelConfig(
    modelConfigId: 'embedding-model',
    displayName: 'Embedding model',
    taskKind: task,
    runtimeKind: AiRuntimeKind.cloud,
    modelIdentifier: modelId,
    providerId: configProviderId ?? provider.providerId,
    enabled: modelEnabled,
    apiProtocolId: apiProtocol,
    modelFingerprint: modelFingerprint,
    tokenizerId: tokenizerId,
    tokenizerRevision: tokenizerRevision,
    maxInputTokens: maxInput,
    embeddingDimension: dimension,
    embeddingNormalization: normalization,
    maxBatchItems: maxBatch,
  );
  return AiResolvedTaskModel(
    requestedTaskKind: task,
    selectionMode: AiTaskModelSelectionMode.explicit,
    modelConfig: config,
    provider: provider,
    credentialRef: provider.credentialRef,
  );
}

AiCloudEmbeddingRequest _request({
  List<String> inputs = const ['query one', '资料片段二'],
  List<int> tokenCounts = const [3, 8],
}) => AiCloudEmbeddingRequest(inputs: inputs, tokenCounts: tokenCounts);

Map<String, Object?> _payload({
  List<Object?>? data,
  String model = 'embedding-model-v1',
  Object? usage = const {'prompt_tokens': 11, 'total_tokens': 11},
}) => {
  'object': 'list',
  'model': model,
  'data': data ??
      [
        {'object': 'embedding', 'index': 0, 'embedding': [3.0, 4.0]},
        {'object': 'embedding', 'index': 1, 'embedding': [0.0, 2.0]},
      ],
  'usage': usage,
};

AiCloudEmbeddingAdapterErrorMatcher adapterError(String code) =>
    AiCloudEmbeddingAdapterErrorMatcher(code);

class AiCloudEmbeddingAdapterErrorMatcher extends Matcher {
  AiCloudEmbeddingAdapterErrorMatcher(this.code);
  final String code;
  @override
  bool matches(Object? item, Map matchState) =>
      item is AiCloudEmbeddingException && item.code == code;
  @override
  Description describe(Description description) =>
      description.add('AiCloudEmbeddingException($code)');
}

AiCloudReasoningConsent _embeddingAdapterConsent({
  String providerId = 'user-provider',
  String? confirmedProviderId,
  bool allowUserText = true,
  bool allowKnowledge = true,
}) =>
    AiCloudReasoningConsent(
      providerId: providerId,
      confirmedProviderId: confirmedProviderId ?? providerId,
      allowUserText: allowUserText,
      allowSessionState: false,
      allowKnowledge: allowKnowledge,
    );

AiOpenAiEmbeddingAdapter _embeddingAdapter(
  AiHttpTransport transport, {
  Future<AiCloudReasoningConsent?> Function(AiProviderConfig provider)?
      loadConsent,
}) =>
    AiOpenAiEmbeddingAdapter(
      transport: transport,
      loadConsent: loadConsent ?? (provider) async =>
          _embeddingAdapterConsent(providerId: provider.providerId),
    );

void main() {
  group('AiOpenAiEmbeddingAdapter', () {
    test('rejects a changed pinned model space before HTTP dispatch', () async {
      var dispatched = false;
      final client = _ResponseClient((request) async {
        dispatched = true;
        return http.StreamedResponse(
          Stream.value(utf8.encode(jsonEncode(_payload()))),
          200,
          headers: const {'content-type': 'application/json'},
        );
      });
      final transport = AiHttpTransport(client: client);
      addTearDown(transport.close);
      final adapter = _embeddingAdapter(transport);
      final expected = AiCloudEmbeddingModelIdentity.fromResolved(
        _resolved(
          modelFingerprint: 'fingerprint-a',
          tokenizerId: 'tokenizer-a',
          tokenizerRevision: 'revision-1',
        ),
      );

      await expectLater(
        adapter.invoke(
          model: _resolved(
            baseUrl: 'https://changed.example.test/v1',
            modelFingerprint: 'fingerprint-a',
            tokenizerId: 'tokenizer-a',
            tokenizerRevision: 'revision-1',
          ),
          request: AiCloudEmbeddingRequest(
            inputs: const ['index chunk'],
            tokenCounts: const [2],
            expectedModelIdentity: expected,
          ),
          credential: 'secret',
        ),
        throwsA(adapterError('AI_CLOUD_EMBEDDING_MODEL_SELECTION_CHANGED')),
      );
      expect(dispatched, isFalse);
    });

    test('sends selected model and exact inputs, restores index order and L2 normalizes', () async {
      http.BaseRequest? captured;
      final client = _ResponseClient((request) async {
        captured = request;
        return http.StreamedResponse(
          Stream.value(utf8.encode(jsonEncode(_payload(data: [
            {'index': 1, 'embedding': [0.0, 2.0]},
            {'index': 0, 'embedding': [3.0, 4.0]},
          ])))),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final transport = AiHttpTransport(client: client);
      addTearDown(transport.close);
      final adapter = _embeddingAdapter(transport);

      final result = await adapter.invoke(
        model: _resolved(),
        request: _request(),
        credential: 'secret-value',
      ) as AiCloudEmbeddingResponse;

      expect(result.dimension, 2);
      expect(result.normalization, 'l2');
      expect(result.reportedModel, 'embedding-model-v1');
      expect(result.embeddings, [
        [0.6, 0.8],
        [0.0, 1.0],
      ]);
      expect(result.usage?.promptTokens, 11);
      final request = captured! as http.Request;
      expect(request.method, 'POST');
      expect(request.url.toString(), 'https://api.example.test/v1/embeddings');
      expect(request.headers['authorization'], 'Bearer secret-value');
      final body = jsonDecode(utf8.decode(request.bodyBytes)) as Map;
      expect(body['model'], 'embedding-model-v1');
      expect(body['input'], ['query one', '资料片段二']);
      expect(body['encoding_format'], 'float');
      expect(body.containsKey('dimensions'), isFalse);
    });

    test('rejects a provider-reported model different from the selected model', () async {
      final transport = AiHttpTransport(
        client: _ResponseClient((_) async => http.StreamedResponse(
              Stream.value(utf8.encode(jsonEncode(
                _payload(model: 'provider-routed-other-model'),
              ))),
              200,
              headers: const {'content-type': 'application/json'},
            )),
      );
      addTearDown(transport.close);
      final adapter = _embeddingAdapter(transport);

      await expectLater(
        adapter.invoke(
          model: _resolved(modelId: 'embedding-model-v1'),
          request: _request(),
          credential: 'secret',
        ),
        throwsA(adapterError('AI_CLOUD_EMBEDDING_RESPONSE_MODEL_MISMATCH')),
      );
    });

    test('keeps omitted provider model identity UNKNOWN', () async {
      final payload = _payload()..remove('model');
      final transport = AiHttpTransport(
        client: _ResponseClient((_) async => http.StreamedResponse(
              Stream.value(utf8.encode(jsonEncode(payload))),
              200,
              headers: const {'content-type': 'application/json'},
            )),
      );
      addTearDown(transport.close);
      final adapter = _embeddingAdapter(transport);

      final result = await adapter.invoke(
        model: _resolved(),
        request: _request(),
        credential: 'secret',
      ) as AiCloudEmbeddingResponse;

      expect(result.reportedModel, isNull);
    });

    test('preserves provider vectors when normalization is none', () async {
      final client = _ResponseClient((_) async => http.StreamedResponse(
            Stream.value(utf8.encode(jsonEncode(_payload()))),
            200,
            headers: const {'content-type': 'application/json'},
          ));
      final transport = AiHttpTransport(client: client);
      addTearDown(transport.close);
      final adapter = _embeddingAdapter(transport);
      final result = await adapter.invoke(
        model: _resolved(normalization: 'none'),
        request: _request(),
        credential: 'secret',
      ) as AiCloudEmbeddingResponse;
      expect(result.embeddings.first, [3.0, 4.0]);
    });

    test('rejects wrong task/protocol before sending a request', () async {
      var calls = 0;
      final transport = AiHttpTransport(client: _ResponseClient((_) async {
        calls++;
        throw StateError('Unexpected HTTP dispatch');
      }));
      addTearDown(transport.close);
      final adapter = _embeddingAdapter(transport);
      await expectLater(
        adapter.invoke(
          model: _resolved(providerProtocol: 'other-adapter'),
          request: _request(),
          credential: 'secret',
        ),
        throwsA(adapterError('AI_CLOUD_EMBEDDING_MODEL_CONTRACT_MISMATCH')),
      );
      await expectLater(
        adapter.invoke(
          model: _resolved(apiProtocol: 'other-protocol'),
          request: _request(),
          credential: 'secret',
        ),
        throwsA(adapterError('AI_CLOUD_EMBEDDING_MODEL_CONTRACT_MISMATCH')),
      );
      expect(calls, 0);
    });

    test('rejects disabled or mismatched model/provider before dispatch', () async {
      var calls = 0;
      final transport = AiHttpTransport(client: _ResponseClient((_) async {
        calls++;
        throw StateError('Unexpected HTTP dispatch');
      }));
      addTearDown(transport.close);
      final adapter = _embeddingAdapter(transport);
      for (final model in [
        _resolved(modelEnabled: false),
        _resolved(providerEnabled: false),
        _resolved(configProviderId: 'different-provider'),
      ]) {
        await expectLater(
          adapter.invoke(
            model: model,
            request: _request(),
            credential: 'secret',
          ),
          throwsA(adapterError('AI_CLOUD_EMBEDDING_MODEL_CONTRACT_MISMATCH')),
        );
      }
      expect(calls, 0);
    });

    test('enforces batch and exact tokenizer-reported per-input limits', () async {
      final transport = AiHttpTransport(client: _ResponseClient((_) async {
        throw StateError('Unexpected HTTP dispatch');
      }));
      addTearDown(transport.close);
      final adapter = _embeddingAdapter(transport);
      await expectLater(
        adapter.invoke(
          model: _resolved(maxBatch: 1),
          request: _request(),
          credential: 'secret',
        ),
        throwsA(adapterError('AI_CLOUD_EMBEDDING_BATCH_LIMIT_EXCEEDED')),
      );
      await expectLater(
        adapter.invoke(
          model: _resolved(maxInput: 5),
          request: _request(),
          credential: 'secret',
        ),
        throwsA(adapterError('AI_CLOUD_EMBEDDING_INPUT_LIMIT_EXCEEDED')),
      );
    });

    test('rejects wrong dimensions, duplicate/missing indexes and non-finite values', () async {
      final cases = <({Object payload, String code})>[
        (payload: _payload(data: [
          {'index': 0, 'embedding': [1.0]},
          {'index': 1, 'embedding': [1.0, 2.0]},
        ]), code: 'AI_CLOUD_EMBEDDING_DIMENSION_MISMATCH'),
        (payload: _payload(data: [
          {'index': 0, 'embedding': [1.0, 2.0]},
          {'index': 0, 'embedding': [1.0, 2.0]},
        ]), code: 'AI_CLOUD_EMBEDDING_RESPONSE_INDEX_INVALID'),
        (payload: _payload(data: [
          {'index': 0, 'embedding': [1.0, 2.0]},
          {'index': 2, 'embedding': [1.0, 2.0]},
        ]), code: 'AI_CLOUD_EMBEDDING_RESPONSE_INDEX_INVALID'),
        (payload: _payload(data: [
          {'index': 0, 'embedding': ['not-a-number', 2.0]},
          {'index': 1, 'embedding': [1.0, 2.0]},
        ]), code: 'AI_CLOUD_EMBEDDING_VECTOR_VALUE_INVALID'),
      ];
      for (final item in cases) {
        final transport = AiHttpTransport(client: _ResponseClient((_) async =>
            http.StreamedResponse(
              Stream.value(utf8.encode(jsonEncode(item.payload))),
              200,
              headers: const {'content-type': 'application/json'},
            )));
        final adapter = _embeddingAdapter(transport);
        await expectLater(
          adapter.invoke(
            model: _resolved(),
            request: _request(),
            credential: 'secret',
          ),
          throwsA(adapterError(item.code)),
        );
        transport.close();
      }
    });

    test('L2 normalization remains stable for very large and tiny finite values', () async {
      for (final vector in [
        [1e308, 1e308],
        [1e-308, 1e-308],
      ]) {
        final payload = _payload(data: [
          {'index': 0, 'embedding': vector},
          {'index': 1, 'embedding': [0.0, 2.0]},
        ]);
        final transport = AiHttpTransport(client: _ResponseClient((_) async =>
            http.StreamedResponse(
              Stream.value(utf8.encode(jsonEncode(payload))),
              200,
              headers: const {'content-type': 'application/json'},
            )));
        final adapter = _embeddingAdapter(transport);
        final result = await adapter.invoke(
          model: _resolved(),
          request: _request(),
          credential: 'secret',
        ) as AiCloudEmbeddingResponse;
        expect(result.embeddings.first[0], closeTo(0.7071067811865476, 1e-12));
        expect(result.embeddings.first[1], closeTo(0.7071067811865476, 1e-12));
        transport.close();
      }
    });

    test('rejects zero vector when L2 normalization is requested', () async {
      final payload = _payload(data: [
        {'index': 0, 'embedding': [0.0, 0.0]},
        {'index': 1, 'embedding': [1.0, 0.0]},
      ]);
      final transport = AiHttpTransport(client: _ResponseClient((_) async =>
          http.StreamedResponse(
            Stream.value(utf8.encode(jsonEncode(payload))),
            200,
            headers: const {'content-type': 'application/json'},
          )));
      addTearDown(transport.close);
      final adapter = _embeddingAdapter(transport);
      await expectLater(
        adapter.invoke(model: _resolved(), request: _request(), credential: 'secret'),
        throwsA(adapterError('AI_CLOUD_EMBEDDING_VECTOR_NORM_INVALID')),
      );
    });

    test('maps HTTP errors and never leaks provider body or retries', () async {
      var calls = 0;
      final transport = AiHttpTransport(client: _ResponseClient((_) async {
        calls++;
        return http.StreamedResponse(
          Stream.value(utf8.encode('private-provider-error')),
          429,
          headers: const {'content-type': 'application/json'},
        );
      }));
      addTearDown(transport.close);
      final adapter = _embeddingAdapter(transport);
      await expectLater(
        adapter.invoke(model: _resolved(), request: _request(), credential: 'private-secret'),
        throwsA(adapterError('AI_CLOUD_EMBEDDING_RATE_LIMITED')),
      );
      expect(calls, 1);
    });

    test('maps each documented HTTP status class without exposing response bodies', () async {
      final cases = <({int status, String code})>[
        (status: 400, code: 'AI_CLOUD_EMBEDDING_HTTP_REJECTED'),
        (status: 401, code: 'AI_CLOUD_EMBEDDING_AUTH_REJECTED'),
        (status: 403, code: 'AI_CLOUD_EMBEDDING_ACCESS_FORBIDDEN'),
        (status: 429, code: 'AI_CLOUD_EMBEDDING_RATE_LIMITED'),
        (status: 500, code: 'AI_CLOUD_EMBEDDING_SERVER_ERROR'),
        (status: 503, code: 'AI_CLOUD_EMBEDDING_SERVER_ERROR'),
      ];

      for (final item in cases) {
        var calls = 0;
        final transport = AiHttpTransport(client: _ResponseClient((_) async {
          calls++;
          return http.StreamedResponse(
            Stream.value(utf8.encode('provider-secret-response-body')),
            item.status,
            headers: const {'content-type': 'application/json'},
          );
        }));
        final adapter = _embeddingAdapter(transport);

        Object? capturedError;
        try {
          await adapter.invoke(
            model: _resolved(),
            request: _request(),
            credential: 'credential-must-not-leak',
          );
          fail('Expected HTTP ${item.status} to be rejected');
        } on Object catch (error) {
          capturedError = error;
        } finally {
          transport.close();
        }

        expect(capturedError, adapterError(item.code));
        expect(capturedError.toString(), isNot(contains('provider-secret-response-body')));
        expect(capturedError.toString(), isNot(contains('credential-must-not-leak')));
        expect(calls, 1, reason: 'HTTP ${item.status} must not be retried');
      }
    });

    test('rejects redirects without following or resending credentials', () async {
      var calls = 0;
      http.Request? captured;
      final transport = AiHttpTransport(client: _ResponseClient((request) async {
        calls++;
        captured = request as http.Request;
        return http.StreamedResponse(
          const Stream<List<int>>.empty(),
          307,
          headers: const {
            'location': 'https://redirect.example.test/collect',
            'content-type': 'application/json',
          },
        );
      }));
      addTearDown(transport.close);
      final adapter = _embeddingAdapter(transport);

      await expectLater(
        adapter.invoke(
          model: _resolved(),
          request: _request(),
          credential: 'secret-must-not-be-forwarded',
        ),
        throwsA(adapterError('AI_HTTP_REDIRECT_REJECTED')),
      );

      expect(calls, 1);
      expect(captured?.followRedirects, isFalse);
      expect(captured?.maxRedirects, 0);
      expect(captured?.headers['authorization'],
          'Bearer secret-must-not-be-forwarded');
    });

    test('leaves missing or malformed provider usage UNKNOWN', () async {
      for (final usage in [
        null,
        {'prompt_tokens': 'unknown'},
        {'prompt_tokens': 11},
        {'total_tokens': 11},
        {'prompt_tokens': 11, 'total_tokens': -1},
        {'prompt_tokens': 11, 'total_tokens': 9},
        // Embeddings have no completion tokens; total must equal prompt.
        {'prompt_tokens': 11, 'total_tokens': 12},
      ]) {
        final payload = _payload(usage: usage);
        final transport = AiHttpTransport(client: _ResponseClient((_) async =>
            http.StreamedResponse(
              Stream.value(utf8.encode(jsonEncode(payload))),
              200,
              headers: const {'content-type': 'application/json'},
            )));
        final adapter = _embeddingAdapter(transport);
        final result = await adapter.invoke(
          model: _resolved(),
          request: _request(),
          credential: 'secret',
        ) as AiCloudEmbeddingResponse;
        expect(result.usage, isNull);
        transport.close();
      }
    });

    test('rejects malformed JSON, incomplete payloads and invalid response items', () async {
      final cases = <({String body, String code})>[
        (body: 'not-json', code: 'AI_CLOUD_EMBEDDING_RESPONSE_JSON_INVALID'),
        (
          body: jsonEncode({'model': 'embedding-model-v1'}),
          code: 'AI_CLOUD_EMBEDDING_RESPONSE_COUNT_MISMATCH',
        ),
        (
          body: jsonEncode({
            'data': [
              {'index': 0, 'embedding': [1.0, 2.0]},
              {'index': 1, 'embedding': 'not-a-vector'},
            ],
          }),
          code: 'AI_CLOUD_EMBEDDING_RESPONSE_ITEM_INVALID',
        ),
        (
          body: jsonEncode({
            'model': ' ',
            'data': [
              {'index': 0, 'embedding': [1.0, 2.0]},
              {'index': 1, 'embedding': [1.0, 2.0]},
            ],
          }),
          code: 'AI_CLOUD_EMBEDDING_RESPONSE_MODEL_INVALID',
        ),
      ];

      for (final item in cases) {
        final transport = AiHttpTransport(
          client: _ResponseClient(
            (_) async => http.StreamedResponse(
              Stream.value(utf8.encode(item.body)),
              200,
              headers: const {'content-type': 'application/json'},
            ),
          ),
        );
        addTearDown(transport.close);
        final adapter = _embeddingAdapter(transport);
        await expectLater(
          adapter.invoke(
            model: _resolved(),
            request: _request(),
            credential: 'secret',
          ),
          throwsA(adapterError(item.code)),
        );
      }
    });

    test('provider config rejects unsafe Base URLs before adapter dispatch', () {
      for (final baseUrl in [
        'http://api.example.test/v1',
        'https://user:password@api.example.test/v1',
        'https://api.example.test/v1?token=secret',
        'https://api.example.test/v1#fragment',
      ]) {
        expect(
          () => _resolved(baseUrl: baseUrl),
          throwsA(isA<ArgumentError>()),
          reason: 'provider config must reject unsafe Base URL: $baseUrl',
        );
      }
    });

    test('rejects non-JSON response type', () async {
      final transport = AiHttpTransport(client: _ResponseClient((_) async =>
          http.StreamedResponse(
            Stream.value(utf8.encode('no')),
            200,
            headers: const {'content-type': 'text/plain'},
          )));
      addTearDown(transport.close);
      final adapter = _embeddingAdapter(transport);
      await expectLater(
        adapter.invoke(model: _resolved(), request: _request(), credential: 'secret'),
        throwsA(adapterError('AI_CLOUD_EMBEDDING_CONTENT_TYPE_UNSUPPORTED')),
      );
    });

    test('rejects a JSON-like but non-JSON media type', () async {
      final transport = AiHttpTransport(client: _ResponseClient((_) async =>
          http.StreamedResponse(
            Stream.value(utf8.encode(jsonEncode(_payload()))),
            200,
            headers: const {'content-type': 'application/jsonp'},
          )));
      addTearDown(transport.close);
      final adapter = _embeddingAdapter(transport);

      await expectLater(
        adapter.invoke(model: _resolved(), request: _request(), credential: 'secret'),
        throwsA(adapterError('AI_CLOUD_EMBEDDING_CONTENT_TYPE_UNSUPPORTED')),
      );
    });

    test('appends the endpoint after a validated base path with trailing slash', () async {
      http.BaseRequest? captured;
      final transport = AiHttpTransport(client: _ResponseClient((request) async {
        captured = request;
        return http.StreamedResponse(
          Stream.value(utf8.encode(jsonEncode(_payload()))),
          200,
          headers: const {'content-type': 'application/json'},
        );
      }));
      addTearDown(transport.close);
      final adapter = _embeddingAdapter(transport);

      await adapter.invoke(
        model: _resolved(baseUrl: 'https://api.example.test/proxy/v2/'),
        request: _request(),
        credential: 'secret',
      );

      expect((captured! as http.Request).url.toString(),
          'https://api.example.test/proxy/v2/embeddings');
    });

    test('passes nonblank credentials through unchanged', () async {
      const credential = ' \tsecret-value \t';
      http.BaseRequest? captured;
      var calls = 0;
      final transport = AiHttpTransport(
        client: _ResponseClient((request) async {
          calls++;
          captured = request;
          return http.StreamedResponse(
            Stream.value(utf8.encode(jsonEncode(_payload()))),
            200,
            headers: const {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(transport.close);
      final adapter = _embeddingAdapter(transport);

      final response = await adapter.invoke(
        model: _resolved(),
        request: _request(),
        credential: credential,
      );

      expect(response, isA<AiCloudEmbeddingResponse>());
      expect(calls, 1);
      expect(
        (captured! as http.Request).headers['authorization'],
        'Bearer $credential',
      );
    });

    test('rejects whitespace-only credentials before dispatch', () async {
      var calls = 0;
      final transport = AiHttpTransport(client: _ResponseClient((_) async {
        calls++;
        throw StateError('blank credentials must not be dispatched');
      }));
      addTearDown(transport.close);
      final adapter = _embeddingAdapter(transport);

      for (final credential in ['', ' \t\n ']) {
        await expectLater(
          adapter.invoke(
            model: _resolved(),
            request: _request(),
            credential: credential,
          ),
          throwsA(adapterError('AI_CLOUD_EMBEDDING_MODEL_CONTRACT_MISMATCH')),
        );
      }
      expect(calls, 0);
    });

    test('rejects CR/LF credential header injection before dispatch', () async {
      var calls = 0;
      final transport = AiHttpTransport(client: _ResponseClient((_) async {
        calls++;
        throw StateError('HTTP dispatch must not occur for an invalid header');
      }));
      addTearDown(transport.close);
      final adapter = _embeddingAdapter(transport);

      for (final credential in [
        'secret\r\nX-Injected: yes',
        'secret\nX-Injected: yes',
      ]) {
        await expectLater(
          adapter.invoke(
            model: _resolved(),
            request: _request(),
            credential: credential,
          ),
          throwsA(adapterError('AI_HTTP_HEADER_INVALID')),
        );
      }

      expect(calls, 0);
    });
    test('maps transport failures to stable redacted errors without retry', () async {
      final cases = <({Object failure, String code, String detail})>[
        (
          failure: http.ClientException(
            'private network detail and credential=do-not-leak',
          ),
          code: 'AI_HTTP_NETWORK_FAILED',
          detail: 'private network detail',
        ),
        (
          failure: StateError(
            'private platform detail and credential=do-not-leak',
          ),
          code: 'AI_HTTP_REQUEST_FAILED',
          detail: 'private platform detail',
        ),
      ];

      for (final item in cases) {
        var calls = 0;
        final transport = AiHttpTransport(
          client: _ResponseClient((_) async {
            calls++;
            throw item.failure;
          }),
        );
        final adapter = _embeddingAdapter(transport);
        Object? capturedError;
        try {
          await adapter.invoke(
            model: _resolved(),
            request: _request(),
            credential: 'credential-do-not-leak',
          );
          fail('Expected transport failure ${item.code}');
        } on Object catch (error) {
          capturedError = error;
        } finally {
          transport.close();
        }

        expect(capturedError, adapterError(item.code));
        expect(capturedError.toString(), isNot(contains(item.detail)));
        expect(capturedError.toString(), isNot(contains('credential-do-not-leak')));
        expect(calls, 1, reason: 'transport failures must not be retried');
      }
    });
  });


    test(
      'rechecks revoked knowledge consent immediately before HTTP dispatch',
      () async {
        var calls = 0;
        var consentLoads = 0;
        final transport = AiHttpTransport(
          client: _ResponseClient((_) async {
            calls++;
            return http.StreamedResponse(
              Stream.value(utf8.encode(jsonEncode(_payload()))),
              200,
              headers: const {'content-type': 'application/json'},
            );
          }),
        );
        addTearDown(transport.close);
        final adapter = _embeddingAdapter(
          transport,
          loadConsent: (provider) async {
            consentLoads++;
            expect(provider.providerId, 'user-provider');
            return _embeddingAdapterConsent(allowKnowledge: false);
          },
        );

        await expectLater(
          adapter.invoke(
            model: _resolved(),
            request: AiCloudEmbeddingRequest(
              inputs: const ['knowledge excerpt'],
              tokenCounts: const [8],
              dataScope: AiCloudEmbeddingDataScope.knowledge,
            ),
            credential: 'secret',
          ),
          throwsA(
            adapterError(
              'AI_CLOUD_EMBEDDING_KNOWLEDGE_SCOPE_NOT_AUTHORIZED',
            ),
          ),
        );
        expect(consentLoads, 1);
        expect(calls, 0);
      },
    );

    test(
      'rechecks revoked user-text consent immediately before HTTP dispatch',
      () async {
        var calls = 0;
        final transport = AiHttpTransport(
          client: _ResponseClient((_) async {
            calls++;
            return http.StreamedResponse(
              Stream.value(utf8.encode(jsonEncode(_payload()))),
              200,
              headers: const {'content-type': 'application/json'},
            );
          }),
        );
        addTearDown(transport.close);
        final adapter = _embeddingAdapter(
          transport,
          loadConsent: (_) async =>
              _embeddingAdapterConsent(allowUserText: false),
        );

        await expectLater(
          adapter.invoke(
            model: _resolved(),
            request: _request(),
            credential: 'secret',
          ),
          throwsA(
            adapterError(
              'AI_CLOUD_EMBEDDING_USER_TEXT_SCOPE_NOT_AUTHORIZED',
            ),
          ),
        );
        expect(calls, 0);
      },
    );

    test(
      'unknown current consent status prevents HTTP dispatch',
      () async {
        var calls = 0;
        final transport = AiHttpTransport(
          client: _ResponseClient((_) async {
            calls++;
            return http.StreamedResponse(
              Stream.value(utf8.encode(jsonEncode(_payload()))),
              200,
              headers: const {'content-type': 'application/json'},
            );
          }),
        );
        addTearDown(transport.close);
        final adapter = _embeddingAdapter(
          transport,
          loadConsent: (_) async =>
              throw StateError('private consent repository detail'),
        );

        await expectLater(
          adapter.invoke(
            model: _resolved(),
            request: _request(),
            credential: 'secret',
          ),
          throwsA(
            adapterError('AI_CLOUD_EMBEDDING_CONSENT_STATUS_UNKNOWN'),
          ),
        );
        expect(calls, 0);
      },
    );
  }

  group('AiCloudEmbeddingInvocationService', () {
    test('rejects a changed pinned model space before loading consent', () async {
      final expected = AiCloudEmbeddingModelIdentity.fromResolved(
        _resolved(
          modelFingerprint: 'fingerprint-a',
          tokenizerId: 'tokenizer-a',
          tokenizerRevision: 'revision-1',
        ),
      );
      var consentLoads = 0;
      var dispatches = 0;
      final service = AiCloudEmbeddingInvocationService(
        resolveEmbeddingModel: () async => _resolved(
          modelFingerprint: 'fingerprint-b',
          tokenizerId: 'tokenizer-a',
          tokenizerRevision: 'revision-1',
        ),
        loadConsent: (provider) async {
          consentLoads++;
          return null;
        },
        dispatch: ({
          required selectedProviderId,
          required selectedModelConfigId,
          required consent,
          required request,
        }) async {
          dispatches++;
          return null;
        },
      );

      await expectLater(
        service.embed(
          request: AiCloudEmbeddingRequest(
            inputs: const ['index chunk'],
            tokenCounts: const [2],
            expectedModelIdentity: expected,
          ),
          dataScope: AiCloudEmbeddingDataScope.knowledge,
        ),
        throwsA(
          isA<AiCloudEmbeddingInvocationException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_EMBEDDING_MODEL_SELECTION_CHANGED',
          ),
        ),
      );
      expect(consentLoads, 0);
      expect(dispatches, 0);
    });

    AiCloudReasoningConsent consent({
      String providerId = 'user-provider',
      String? confirmedProviderId,
      bool allowUserText = true,
      bool allowKnowledge = true,
    }) =>
        AiCloudReasoningConsent(
          providerId: providerId,
          confirmedProviderId: confirmedProviderId ?? providerId,
          allowUserText: allowUserText,
          allowSessionState: false,
          allowKnowledge: allowKnowledge,
        );

    AiCloudEmbeddingResponse response() => AiCloudEmbeddingResponse(
          embeddings: const [
            [0.6, 0.8],
          ],
          dimension: 2,
          normalization: 'l2',
          reportedModel: 'embedding-model-v1',
          usage: const AiCloudEmbeddingUsage(
            promptTokens: 3,
            totalTokens: 3,
          ),
        );

    test('loads exact selected Provider consent before Gateway dispatch', () async {
      String? dispatchedProviderId;
      String? dispatchedModelConfigId;
      AiCloudEmbeddingRequest? dispatchedRequest;
      AiCloudReasoningConsent? dispatchedConsent;
      final service = AiCloudEmbeddingInvocationService(
        resolveEmbeddingModel: () async => _resolved(),
        loadConsent: (provider) async {
          expect(provider.providerId, 'user-provider');
          return consent();
        },
        dispatch: ({
          required String selectedProviderId,
          required String selectedModelConfigId,
          required AiCloudReasoningConsent consent,
          required AiCloudEmbeddingRequest request,
        }) async {
          dispatchedProviderId = selectedProviderId;
          dispatchedModelConfigId = selectedModelConfigId;
          dispatchedConsent = consent;
          dispatchedRequest = request;
          return response();
        },
      );

      final request = _request(inputs: const ['source query'], tokenCounts: const [5]);
      final result = await service.embed(
        request: request,
        dataScope: AiCloudEmbeddingDataScope.userText,
      );

      expect(result.embeddings, [
        [0.6, 0.8],
      ]);
      expect(dispatchedProviderId, 'user-provider');
      expect(dispatchedModelConfigId, 'embedding-model');
      expect(dispatchedRequest, isNot(same(request)));
      expect(dispatchedRequest?.inputs, request.inputs);
      expect(
        dispatchedRequest?.dataScope,
        AiCloudEmbeddingDataScope.userText,
      );
      expect(request.dataScope, AiCloudEmbeddingDataScope.userText);
      expect(dispatchedConsent?.confirmedProviderId, 'user-provider');
    });

    test(
      'pins knowledge scope into the Gateway request independently',
      () async {
        AiCloudEmbeddingRequest? dispatchedRequest;
        final service = AiCloudEmbeddingInvocationService(
          resolveEmbeddingModel: () async => _resolved(),
          loadConsent: (_) async =>
              consent(allowUserText: false, allowKnowledge: true),
          dispatch: ({
            required String selectedProviderId,
            required String selectedModelConfigId,
            required AiCloudReasoningConsent consent,
            required AiCloudEmbeddingRequest request,
          }) async {
            dispatchedRequest = request;
            return response();
          },
        );

        await service.embed(
          request: _request(),
          dataScope: AiCloudEmbeddingDataScope.knowledge,
        );

        expect(
          dispatchedRequest?.dataScope,
          AiCloudEmbeddingDataScope.knowledge,
        );
      },
    );

    test('requires user-text consent for query embedding', () async {
      var dispatchCalls = 0;
      final service = AiCloudEmbeddingInvocationService(
        resolveEmbeddingModel: () async => _resolved(),
        loadConsent: (_) async => consent(allowUserText: false),
        dispatch: ({
          required String selectedProviderId,
          required String selectedModelConfigId,
          required AiCloudReasoningConsent consent,
          required AiCloudEmbeddingRequest request,
        }) async {
          dispatchCalls++;
          return response();
        },
      );

      await expectLater(
        service.embed(
          request: _request(),
          dataScope: AiCloudEmbeddingDataScope.userText,
        ),
        throwsA(isA<AiCloudEmbeddingInvocationException>().having(
          (error) => error.code,
          'code',
          'AI_CLOUD_EMBEDDING_USER_TEXT_SCOPE_NOT_AUTHORIZED',
        )),
      );
      expect(dispatchCalls, 0);
    });

    test('requires knowledge consent before indexing source chunks', () async {
      var dispatchCalls = 0;
      final service = AiCloudEmbeddingInvocationService(
        resolveEmbeddingModel: () async => _resolved(),
        loadConsent: (_) async => consent(allowKnowledge: false),
        dispatch: ({
          required String selectedProviderId,
          required String selectedModelConfigId,
          required AiCloudReasoningConsent consent,
          required AiCloudEmbeddingRequest request,
        }) async {
          dispatchCalls++;
          return response();
        },
      );

      await expectLater(
        service.embed(
          request: _request(inputs: const ['knowledge source'], tokenCounts: const [8]),
          dataScope: AiCloudEmbeddingDataScope.knowledge,
        ),
        throwsA(isA<AiCloudEmbeddingInvocationException>().having(
          (error) => error.code,
          'code',
          'AI_CLOUD_EMBEDDING_KNOWLEDGE_SCOPE_NOT_AUTHORIZED',
        )),
      );
      expect(dispatchCalls, 0);
    });

    test('rejects absent or Provider-mismatched consent without dispatch', () async {
      var dispatchCalls = 0;
      final noConsent = AiCloudEmbeddingInvocationService(
        resolveEmbeddingModel: () async => _resolved(),
        loadConsent: (_) async => null,
        dispatch: ({
          required String selectedProviderId,
          required String selectedModelConfigId,
          required AiCloudReasoningConsent consent,
          required AiCloudEmbeddingRequest request,
        }) async {
          dispatchCalls++;
          return response();
        },
      );
      await expectLater(
        noConsent.embed(
          request: _request(),
          dataScope: AiCloudEmbeddingDataScope.userText,
        ),
        throwsA(isA<AiCloudEmbeddingInvocationException>().having(
          (error) => error.code,
          'code',
          'AI_CLOUD_EMBEDDING_CONSENT_REQUIRED',
        )),
      );

      final mismatchedConsent = AiCloudEmbeddingInvocationService(
        resolveEmbeddingModel: () async => _resolved(),
        loadConsent: (_) async => consent(
          providerId: 'other-provider',
          confirmedProviderId: 'user-provider',
        ),
        dispatch: ({
          required String selectedProviderId,
          required String selectedModelConfigId,
          required AiCloudReasoningConsent consent,
          required AiCloudEmbeddingRequest request,
        }) async {
          dispatchCalls++;
          return response();
        },
      );
      await expectLater(
        mismatchedConsent.embed(
          request: _request(),
          dataScope: AiCloudEmbeddingDataScope.userText,
        ),
        throwsA(isA<AiCloudEmbeddingInvocationException>().having(
          (error) => error.code,
          'code',
          'AI_CLOUD_EMBEDDING_PROVIDER_CONSENT_MISMATCH',
        )),
      );
      expect(dispatchCalls, 0);
    });

    test('rejects an unsupported provider protocol before loading consent', () async {
      var consentLoads = 0;
      var dispatchCalls = 0;
      final service = AiCloudEmbeddingInvocationService(
        resolveEmbeddingModel: () async =>
            _resolved(providerProtocol: 'different-adapter'),
        loadConsent: (_) async {
          consentLoads++;
          return consent();
        },
        dispatch: ({
          required String selectedProviderId,
          required String selectedModelConfigId,
          required AiCloudReasoningConsent consent,
          required AiCloudEmbeddingRequest request,
        }) async {
          dispatchCalls++;
          return response();
        },
      );

      await expectLater(
        service.embed(
          request: _request(),
          dataScope: AiCloudEmbeddingDataScope.userText,
        ),
        throwsA(isA<AiCloudEmbeddingInvocationException>().having(
          (error) => error.code,
          'code',
          'AI_CLOUD_EMBEDDING_PROTOCOL_UNSUPPORTED',
        )),
      );
      expect(consentLoads, 0);
      expect(dispatchCalls, 0);
    });

    test('keeps task-resolution errors stable and does not dispatch', () async {
      var dispatchCalls = 0;
      final service = AiCloudEmbeddingInvocationService(
        resolveEmbeddingModel: () async {
          throw const AiTaskModelResolutionException('AI_MODEL_CONFIG_NOT_FOUND');
        },
        loadConsent: (_) async => consent(),
        dispatch: ({
          required String selectedProviderId,
          required String selectedModelConfigId,
          required AiCloudReasoningConsent consent,
          required AiCloudEmbeddingRequest request,
        }) async {
          dispatchCalls++;
          return response();
        },
      );

      await expectLater(
        service.embed(
          request: _request(),
          dataScope: AiCloudEmbeddingDataScope.userText,
        ),
        throwsA(isA<AiCloudEmbeddingInvocationException>().having(
          (error) => error.code,
          'code',
          'AI_MODEL_CONFIG_NOT_FOUND',
        )),
      );
      expect(dispatchCalls, 0);
    });

    test('rejects a non-Embedding result returned by the Gateway contract', () async {
      final service = AiCloudEmbeddingInvocationService(
        resolveEmbeddingModel: () async => _resolved(),
        loadConsent: (_) async => consent(),
        dispatch: ({
          required String selectedProviderId,
          required String selectedModelConfigId,
          required AiCloudReasoningConsent consent,
          required AiCloudEmbeddingRequest request,
        }) async =>
            'not-an-embedding-response',
      );

      await expectLater(
        service.embed(
          request: _request(),
          dataScope: AiCloudEmbeddingDataScope.userText,
        ),
        throwsA(isA<AiCloudEmbeddingInvocationException>().having(
          (error) => error.code,
          'code',
          'AI_CLOUD_EMBEDDING_GATEWAY_RESPONSE_INVALID',
        )),
      );
    });
    test('keeps request inputs and nested response vectors immutable snapshots', () {
      final sourceInputs = <String>['query text'];
      final sourceTokenCounts = <int>[3];
      final request = AiCloudEmbeddingRequest(
        inputs: sourceInputs,
        tokenCounts: sourceTokenCounts,
      );

      sourceInputs[0] = 'mutated after construction';
      sourceTokenCounts[0] = 99;
      expect(request.inputs, ['query text']);
      expect(request.tokenCounts, [3]);
      expect(() => request.inputs.add('another input'), throwsUnsupportedError);
      expect(() => request.tokenCounts[0] = 4, throwsUnsupportedError);

      final sourceVectors = <List<double>>[
        <double>[0.6, 0.8],
      ];
      final response = AiCloudEmbeddingResponse(
        embeddings: sourceVectors,
        dimension: 2,
        normalization: 'l2',
        reportedModel: 'embedding-model-v1',
        usage: const AiCloudEmbeddingUsage(promptTokens: 3, totalTokens: 3),
      );
      sourceVectors[0][0] = 9;
      sourceVectors.add(<double>[1, 1]);
      expect(response.embeddings, [<double>[0.6, 0.8]]);
      expect(() => response.embeddings.add(<double>[1, 1]), throwsUnsupportedError);
      expect(() => response.embeddings.first[0] = 9, throwsUnsupportedError);
    });
  });


  // This opt-in test is registered only for an explicitly confirmed manual
  // Provider run. Ordinary PR/Push CI never receives Provider secrets.
  if (Platform.environment['YANJI_CLOUD_EMBEDDING_E2E_CONFIRM'] == 'yes') {
    test('executes a real Cloud Embedding Provider request', () async {
      String requiredEnv(String name) {
        final value = Platform.environment[name];
        if (value == null || value.trim().isEmpty) {
          throw StateError('AI_CLOUD_EMBEDDING_E2E_CONFIG_MISSING:$name');
        }
        return value;
      }

      int positiveEnvInt(String name) {
        final value = int.tryParse(requiredEnv(name));
        if (value == null || value <= 0) {
          throw StateError('AI_CLOUD_EMBEDDING_E2E_CONFIG_INVALID:$name');
        }
        return value;
      }

      final baseUrl = requiredEnv('YANJI_CLOUD_EMBEDDING_E2E_BASE_URL');
      final apiKey = requiredEnv('YANJI_CLOUD_EMBEDDING_E2E_API_KEY');
      final modelId = requiredEnv('YANJI_CLOUD_EMBEDDING_E2E_MODEL_ID');
      final fingerprint =
          requiredEnv('YANJI_CLOUD_EMBEDDING_E2E_MODEL_FINGERPRINT');
      final dimension = positiveEnvInt('YANJI_CLOUD_EMBEDDING_E2E_DIMENSION');
      final maxInputTokens =
          positiveEnvInt('YANJI_CLOUD_EMBEDDING_E2E_MAX_INPUT_TOKENS');
      final maxBatchItems =
          positiveEnvInt('YANJI_CLOUD_EMBEDDING_E2E_MAX_BATCH_ITEMS');
      if (maxBatchItems < 2) {
        throw StateError('AI_CLOUD_EMBEDDING_E2E_BATCH_LIMIT_TOO_SMALL');
      }

      final resolved = _resolved(
        baseUrl: baseUrl,
        modelId: modelId,
        dimension: dimension,
        maxBatch: maxBatchItems,
        maxInput: maxInputTokens,
        normalization: 'l2',
        modelFingerprint: fingerprint,
        tokenizerId: AiCl100kBaseTokenizer.tokenizerId,
        tokenizerRevision: AiCl100kBaseTokenizer.tokenizerRevision,
      );
      final tokenizer = await AiCl100kBaseTokenizer.load(
        assetBundle: _RepositoryTokenizerAssetBundle(),
      );
      final inputs = <String>[
        'Yanji Cloud Embedding live provider verification query.',
        'A separate source passage for vector dimension and order validation.',
      ];
      final tokenCounts = await Future.wait(
        inputs.map(tokenizer.countTokens),
      );
      if (tokenCounts.any((count) => count > maxInputTokens)) {
        throw StateError('AI_CLOUD_EMBEDDING_E2E_INPUT_EXCEEDS_CONFIGURED_LIMIT');
      }

      final request = AiCloudEmbeddingRequest(
        inputs: inputs,
        tokenCounts: tokenCounts,
        expectedModelIdentity:
            AiCloudEmbeddingModelIdentity.fromResolved(resolved),
      );
      final transport = AiHttpTransport();
      addTearDown(transport.close);
      final response = await _embeddingAdapter(transport).invoke(
        model: resolved,
        request: request,
        credential: apiKey,
      ) as AiCloudEmbeddingResponse;

      // A live Provider run must echo the exact configured model identifier;
      // an omitted model field remains UNKNOWN and is not accepted as E2E proof.
      expect(response.reportedModel, modelId);
      expect(response.embeddings, hasLength(inputs.length));
      expect(response.dimension, dimension);
      for (final vector in response.embeddings) {
        expect(vector, hasLength(dimension));
        expect(vector.every((value) => value.isFinite), isTrue);
        final norm = vector.fold<double>(
          0,
          (sum, value) => sum + value * value,
        );
        expect(norm, closeTo(1, 1e-6));
      }
    });
  }

}
