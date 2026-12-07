import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:nihaisha_app/models/ai_cloud_reasoning_consent.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_cloud_reranker_adapter.dart';
import 'package:nihaisha_app/services/ai_cl100k_base_tokenizer.dart';
import 'package:nihaisha_app/services/ai_http_transport.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';
import 'package:nihaisha_app/services/ai_tokenizer_model_binding.dart';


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
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      handler(request);

  @override
  void close() {}
}

AiResolvedTaskModel _resolved({
  String providerProtocol = 'ordered-candidate-ids',
  String apiProtocol = 'ordered-candidate-ids-v1',
  String outputProtocol = 'ordered-candidate-ids-v1',
  String baseUrl = 'https://api.example.test/v1',
  int maxInput = 32,
  int maxCandidates = 4,
  int maxCandidateTokens = 64,
  bool providerEnabled = true,
  bool modelEnabled = true,
  String? configProviderId,
  String providerId = 'user-provider',
  String modelConfigId = 'reranker-model',
  String modelIdentifier = 'reranker-model-v1',
  String modelFingerprint = 'reranker-fingerprint-v1',
  String tokenizerId = 'cl100k_base',
  String tokenizerRevision = 'cl100k_base-2024-10-15',
  AiTaskKind requestedTask = AiTaskKind.reranking,
}) {
  final provider = AiProviderConfig(
    providerId: providerId,
    displayName: 'User provider',
    protocolAdapterId: providerProtocol,
    baseUrl: baseUrl,
    credentialRef: 'aicred:v1:opaque',
    enabled: providerEnabled,
  );
  final config = AiModelConfig(
    modelConfigId: modelConfigId,
    displayName: 'Reranker model',
    taskKind: AiTaskKind.reranking,
    runtimeKind: AiRuntimeKind.cloud,
    modelIdentifier: modelIdentifier,
    providerId: configProviderId ?? provider.providerId,
    enabled: modelEnabled,
    modelFingerprint: modelFingerprint,
    tokenizerId: tokenizerId,
    tokenizerRevision: tokenizerRevision,
    apiProtocolId: apiProtocol,
    maxInputTokens: maxInput,
    maxCandidates: maxCandidates,
    maxCandidateTokens: maxCandidateTokens,
    outputProtocolId: outputProtocol,
  );
  return AiResolvedTaskModel(
    requestedTaskKind: requestedTask,
    selectionMode: AiTaskModelSelectionMode.explicit,
    modelConfig: config,
    provider: provider,
    credentialRef: provider.credentialRef,
  );
}

AiCloudRerankerCandidate _candidate({
  String id = 'candidate-a',
  String title = '资料标题',
  String text = '资料片段正文',
  int tokenCount = 8,
}) => AiCloudRerankerCandidate(
  id: id,
  title: title,
  text: text,
  tokenCount: tokenCount,
);

AiCloudRerankerRequest _request({
  String query = '用户当前问题',
  int queryTokenCount = 5,
  AiResolvedTaskModel? boundModel,
  List<AiCloudRerankerCandidate>? candidates,
}) => AiCloudRerankerRequest(
  query: query,
  queryTokenCount: queryTokenCount,
  modelBinding: AiTokenizerModelBinding.fromResolved(boundModel ?? _resolved()),
  candidates:
      candidates ??
      [
        _candidate(),
        _candidate(id: 'candidate-b', title: '第二条资料', text: '第二段正文'),
      ],
);


AiCloudReasoningConsent _adapterConsent({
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

AiOrderedCandidateIdsRerankerAdapter _adapter(
  AiHttpTransport transport, {
  Future<AiCloudReasoningConsent?> Function(AiProviderConfig provider)?
      loadConsent,
}) =>
    AiOrderedCandidateIdsRerankerAdapter(
      transport: transport,
      loadConsent: loadConsent ?? (provider) async =>
          _adapterConsent(providerId: provider.providerId),
    );

Map<String, Object?> _payload({
  Object? ids = const ['candidate-b', 'candidate-a'],
}) => {'ordered_candidate_ids': ids};

Matcher _adapterError(String code) => _AdapterErrorMatcher(code);

class _AdapterErrorMatcher extends Matcher {
  _AdapterErrorMatcher(this.code);

  final String code;

  @override
  bool matches(Object? item, Map matchState) =>
      item is AiCloudRerankerException && item.code == code;

  @override
  Description describe(Description description) =>
      description.add('AiCloudRerankerException($code)');
}

http.StreamedResponse _jsonResponse(
  Object? payload, {
  int status = 200,
  String contentType = 'application/json',
}) => http.StreamedResponse(
  Stream.value(utf8.encode(payload is String ? payload : jsonEncode(payload))),
  status,
  headers: {'content-type': contentType},
);

void main() {
  group('AiOrderedCandidateIdsRerankerAdapter', () {
    test(
      'sends only bounded candidate projections and returns exact permutation',
      () async {
        http.BaseRequest? captured;
        final transport = AiHttpTransport(
          client: _ResponseClient((request) async {
            captured = request;
            return _jsonResponse(_payload());
          }),
        );
        addTearDown(transport.close);
        final adapter = _adapter(transport);

        final selectedModel =
            _resolved(baseUrl: 'https://custom.example.test/proxy/v2/');
        final result = await adapter.invoke(
          model: selectedModel,
          request: _request(boundModel: selectedModel),
          credential: 'secret-value',
        ) as AiCloudRerankerResponse;

        expect(result.orderedCandidateIds, ['candidate-b', 'candidate-a']);
        final sent = captured! as http.Request;
        expect(sent.method, 'POST');
        expect(
          sent.url.toString(),
          'https://custom.example.test/proxy/v2/rerank',
        );
        expect(sent.headers['authorization'], 'Bearer secret-value');
        final body = jsonDecode(utf8.decode(sent.bodyBytes)) as Map;
        expect(body.keys.toSet(), {'model', 'query', 'candidates'});
        expect(body['model'], 'reranker-model-v1');
        expect(body['query'], '用户当前问题');
        expect(body['candidates'], [
          {'id': 'candidate-a', 'title': '资料标题', 'text': '资料片段正文'},
          {'id': 'candidate-b', 'title': '第二条资料', 'text': '第二段正文'},
        ]);
        expect(utf8.decode(sent.bodyBytes), isNot(contains('sourceId')));
        expect(
          utf8.decode(sent.bodyBytes),
          isNot(contains('verificationStatus')),
        );
        expect(utf8.decode(sent.bodyBytes), isNot(contains('sessionId')));
      },
    );

    test(
      'rejects request binding drift before sending to the newly resolved Provider or Model',
      () async {
        var calls = 0;
        final transport = AiHttpTransport(
          client: _ResponseClient((_) async {
            calls++;
            return _jsonResponse(_payload());
          }),
        );
        addTearDown(transport.close);
        final adapter = _adapter(transport);
        final preparedModel = _resolved();
        final request = _request(boundModel: preparedModel);
        final changedModels = [
          _resolved(providerId: 'different-provider'),
          _resolved(modelConfigId: 'different-model-config'),
          _resolved(baseUrl: 'https://changed.example.test/v1'),
          _resolved(modelIdentifier: 'different-reranker-model'),
          _resolved(modelFingerprint: 'different-model-fingerprint'),
          _resolved(tokenizerId: 'another-tokenizer'),
          _resolved(tokenizerRevision: 'cl100k_base-2025-01-01'),
        ];

        for (final currentModel in changedModels) {
          await expectLater(
            adapter.invoke(
              model: currentModel,
              request: request,
              credential: 'secret',
            ),
            throwsA(
              _adapterError('AI_CLOUD_RERANKER_MODEL_BINDING_CHANGED'),
            ),
          );
        }

        expect(calls, 0);
      },
    );

    test('provider base URL rejects insecure and ambiguous URL components', () {
      for (final baseUrl in [
        'http://api.example.test/v1',
        'https://user:password@api.example.test/v1',
        'https://api.example.test/v1?tenant=private',
        'https://api.example.test/v1#fragment',
      ]) {
        expect(
          () => _resolved(baseUrl: baseUrl),
          throwsArgumentError,
          reason: 'must reject $baseUrl before any adapter dispatch',
        );
      }
    });

    test('rejects task, adapter, protocol, provider and disabled contracts before dispatch', () async {
      var calls = 0;
      final transport = AiHttpTransport(
        client: _ResponseClient((_) async {
          calls++;
          throw StateError('unexpected dispatch');
        }),
      );
      addTearDown(transport.close);
      final adapter = _adapter(transport);

      final cases = [
        _resolved(providerProtocol: 'other-adapter'),
        _resolved(apiProtocol: 'other-protocol'),
        _resolved(outputProtocol: 'other-output'),
        _resolved(providerEnabled: false),
        _resolved(modelEnabled: false),
        _resolved(configProviderId: 'different-provider'),
        _resolved(requestedTask: AiTaskKind.embedding),
      ];
      for (final model in cases) {
        await expectLater(
          adapter.invoke(
            model: model,
            request: _request(),
            credential: 'secret',
          ),
          throwsA(_adapterError('AI_CLOUD_RERANKER_MODEL_CONTRACT_MISMATCH')),
        );
      }
      await expectLater(
        adapter.invoke(
          model: _resolved(),
          request: _request(),
          credential: null,
        ),
        throwsA(_adapterError('AI_CLOUD_RERANKER_MODEL_CONTRACT_MISMATCH')),
      );
      expect(calls, 0);
    });

    test('rejects exact-token and candidate-count limit violations before dispatch', () async {
      var calls = 0;
      final transport = AiHttpTransport(
        client: _ResponseClient((_) async {
          calls++;
          throw StateError('unexpected dispatch');
        }),
      );
      addTearDown(transport.close);
      final adapter = _adapter(transport);

      await expectLater(
        adapter.invoke(
          model: _resolved(maxInput: 4),
          request: _request(queryTokenCount: 5),
          credential: 'secret',
        ),
        throwsA(_adapterError('AI_CLOUD_RERANKER_QUERY_LIMIT_EXCEEDED')),
      );
      await expectLater(
        adapter.invoke(
          model: _resolved(maxCandidates: 1),
          request: _request(),
          credential: 'secret',
        ),
        throwsA(_adapterError('AI_CLOUD_RERANKER_CANDIDATE_COUNT_EXCEEDED')),
      );
      await expectLater(
        adapter.invoke(
          model: _resolved(maxCandidateTokens: 7),
          request: _request(),
          credential: 'secret',
        ),
        throwsA(_adapterError('AI_CLOUD_RERANKER_CANDIDATE_LIMIT_EXCEEDED')),
      );
      await expectLater(
        adapter.invoke(
          model: _resolved(maxInput: 32),
          request: _request(
            candidates: [
              _candidate(id: 'candidate-a', tokenCount: 16),
              _candidate(id: 'candidate-b', tokenCount: 16),
            ],
          ),
          credential: 'secret',
        ),
        throwsA(_adapterError('AI_CLOUD_RERANKER_INPUT_BUDGET_EXCEEDED')),
      );
      expect(calls, 0);
    });

    test('rejects duplicate input candidate IDs at request construction', () {
      expect(
        () => _request(
          candidates: [
            _candidate(id: 'same'),
            _candidate(id: 'same'),
          ],
        ),
        throwsArgumentError,
      );
      expect(() => _candidate(id: '  '), throwsArgumentError);
    });

    test('rejects malformed JSON and malformed ID payloads', () async {
      final cases = <({Object? payload, String code})>[
        (payload: 'not-json', code: 'AI_CLOUD_RERANKER_RESPONSE_JSON_INVALID'),
        (payload: [], code: 'AI_CLOUD_RERANKER_RESPONSE_JSON_INVALID'),
        (payload: {}, code: 'AI_CLOUD_RERANKER_RESPONSE_IDS_INVALID'),
        (
          payload: {'ordered_candidate_ids': 'candidate-a'},
          code: 'AI_CLOUD_RERANKER_RESPONSE_IDS_INVALID',
        ),
        (
          payload: {
            'ordered_candidate_ids': ['candidate-a', 2],
          },
          code: 'AI_CLOUD_RERANKER_RESPONSE_IDS_INVALID',
        ),
        (
          payload: {
            'ordered_candidate_ids': ['candidate-a', ' '],
          },
          code: 'AI_CLOUD_RERANKER_RESPONSE_ID_EMPTY',
        ),
        (
          payload: {
            'ordered_candidate_ids': ['candidate-a', 'candidate-a'],
          },
          code: 'AI_CLOUD_RERANKER_RESPONSE_ID_DUPLICATED',
        ),
        (
          payload: {
            'ordered_candidate_ids': ['candidate-a'],
          },
          code: 'AI_CLOUD_RERANKER_RESPONSE_ID_COUNT_MISMATCH',
        ),
        (
          payload: {
            'ordered_candidate_ids': ['candidate-a', 'unknown'],
          },
          code: 'AI_CLOUD_RERANKER_RESPONSE_ID_UNKNOWN',
        ),
      ];

      for (final item in cases) {
        final transport = AiHttpTransport(
          client: _ResponseClient((_) async => _jsonResponse(item.payload)),
        );
        addTearDown(transport.close);
        final adapter = _adapter(transport);
        await expectLater(
          adapter.invoke(
            model: _resolved(),
            request: _request(),
            credential: 'secret',
          ),
          throwsA(_adapterError(item.code)),
        );
      }
    });

    test(
      'maps HTTP status classes without exposing provider response body',
      () async {
        final cases = <({int status, String code})>[
          (status: 400, code: 'AI_HTTP_CLIENT_ERROR'),
          (status: 401, code: 'AI_HTTP_UNAUTHORIZED'),
          (status: 403, code: 'AI_HTTP_FORBIDDEN'),
          (status: 429, code: 'AI_HTTP_RATE_LIMITED'),
          (status: 500, code: 'AI_HTTP_SERVER_ERROR'),
          (status: 503, code: 'AI_HTTP_SERVER_ERROR'),
        ];
        for (final item in cases) {
          final transport = AiHttpTransport(
            client: _ResponseClient(
              (_) async => _jsonResponse({
                'secret': 'provider-body-must-not-leak',
              }, status: item.status),
            ),
          );
          addTearDown(transport.close);
          final adapter = _adapter(transport);
          await expectLater(
            adapter.invoke(
              model: _resolved(),
              request: _request(),
              credential: 'secret',
            ),
            throwsA(_adapterError(item.code)),
          );
        }
      },
    );

    test('rejects redirects and non-JSON media types', () async {
      final redirectTransport = AiHttpTransport(
        client: _ResponseClient(
          (_) async => http.StreamedResponse(
            const Stream<List<int>>.empty(),
            307,
            headers: const {
              'location': 'https://redirect.example.test/collect',
              'content-type': 'application/json',
            },
          ),
        ),
      );
      addTearDown(redirectTransport.close);
      final adapter = _adapter(redirectTransport);
      await expectLater(
        adapter.invoke(
          model: _resolved(),
          request: _request(),
          credential: 'secret',
        ),
        throwsA(_adapterError('AI_HTTP_REDIRECT_REJECTED')),
      );

      final mediaTransport = AiHttpTransport(
        client: _ResponseClient(
          (_) async =>
              _jsonResponse(_payload(), contentType: 'application/jsonp'),
        ),
      );
      addTearDown(mediaTransport.close);
      final mediaAdapter = _adapter(mediaTransport);
      await expectLater(
        mediaAdapter.invoke(
          model: _resolved(),
          request: _request(),
          credential: 'secret',
        ),
        throwsA(_adapterError('AI_CLOUD_RERANKER_CONTENT_TYPE_UNSUPPORTED')),
      );
    });

    test(
      'accepts exact JSON media type with case-insensitive charset parameters',
      () async {
        final transport = AiHttpTransport(
          client: _ResponseClient(
            (_) async => _jsonResponse(
              _payload(),
              contentType: 'Application/JSON; charset=utf-8',
            ),
          ),
        );
        addTearDown(transport.close);
        final adapter = _adapter(transport);

        final result = await adapter.invoke(
          model: _resolved(),
          request: _request(),
          credential: 'secret',
        ) as AiCloudRerankerResponse;

        expect(result.orderedCandidateIds, ['candidate-b', 'candidate-a']);
      },
    );

    test(
      'maps timeout and network failures to stable transport errors',
      () async {
        final timeoutTransport = AiHttpTransport(
          client: _ResponseClient(
            (_) => Completer<http.StreamedResponse>().future,
          ),
          requestTimeout: const Duration(milliseconds: 20),
        );
        addTearDown(timeoutTransport.close);
        final timeoutAdapter = _adapter(timeoutTransport);
        await expectLater(
          timeoutAdapter.invoke(
            model: _resolved(),
            request: _request(),
            credential: 'secret',
          ),
          throwsA(_adapterError('AI_HTTP_TIMEOUT')),
        );

        final networkTransport = AiHttpTransport(
          client: _ResponseClient((_) async {
            throw http.ClientException('network detail must not escape');
          }),
        );
        addTearDown(networkTransport.close);
        final networkAdapter = _adapter(networkTransport);
        await expectLater(
          networkAdapter.invoke(
            model: _resolved(),
            request: _request(),
            credential: 'secret',
          ),
          throwsA(_adapterError('AI_HTTP_NETWORK_FAILED')),
        );
      },
    );

    test('passes nonblank credentials through unchanged', () async {
      const credential = ' \tsecret-value \t';
      http.BaseRequest? captured;
      var calls = 0;
      final transport = AiHttpTransport(
        client: _ResponseClient((request) async {
          calls++;
          captured = request;
          return _jsonResponse(_payload());
        }),
      );
      addTearDown(transport.close);
      final adapter = _adapter(transport);

      final response = await adapter.invoke(
        model: _resolved(),
        request: _request(),
        credential: credential,
      );

      expect(response, isA<AiCloudRerankerResponse>());
      expect(calls, 1);
      expect(
        (captured! as http.Request).headers['authorization'],
        'Bearer $credential',
      );
    });

    test('rejects whitespace-only credentials before dispatch', () async {
      var calls = 0;
      final transport = AiHttpTransport(
        client: _ResponseClient((_) async {
          calls++;
          throw StateError('blank credentials must not be dispatched');
        }),
      );
      addTearDown(transport.close);
      final adapter = _adapter(transport);

      for (final credential in ['', ' \t\n ']) {
        await expectLater(
          adapter.invoke(
            model: _resolved(),
            request: _request(),
            credential: credential,
          ),
          throwsA(_adapterError('AI_CLOUD_RERANKER_MODEL_CONTRACT_MISMATCH')),
        );
      }
      expect(calls, 0);
    });

    test('rejects CR/LF credential header injection before dispatch', () async {
      var calls = 0;
      final transport = AiHttpTransport(
        client: _ResponseClient((_) async {
          calls++;
          throw StateError('dispatch must not occur');
        }),
      );
      addTearDown(transport.close);
      final adapter = _adapter(transport);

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
          throwsA(_adapterError('AI_HTTP_HEADER_INVALID')),
        );
      }
      expect(calls, 0);
    });
  });

  test(
    'rechecks current Provider-bound scopes immediately before HTTP',
    () async {
      var calls = 0;
      var consentLoads = 0;
      final transport = AiHttpTransport(
        client: _ResponseClient((_) async {
          calls++;
          return _jsonResponse(_payload());
        }),
      );
      addTearDown(transport.close);
      final adapter = _adapter(
        transport,
        loadConsent: (provider) async {
          consentLoads++;
          expect(provider.providerId, 'user-provider');
          // Model selection was already resolved and consent was initially
          // granted by the Invocation Service; knowledge scope is now revoked.
          return _adapterConsent(allowKnowledge: false);
        },
      );

      await expectLater(
        adapter.invoke(
          model: _resolved(),
          request: _request(),
          credential: 'secret',
        ),
        throwsA(
          _adapterError(
            'AI_CLOUD_RERANKER_KNOWLEDGE_SCOPE_NOT_AUTHORIZED',
          ),
        ),
      );
      expect(consentLoads, 1);
      expect(calls, 0);
    },
  );

  test(
    'unknown current consent state blocks HTTP without exposing loader error',
    () async {
      var calls = 0;
      final transport = AiHttpTransport(
        client: _ResponseClient((_) async {
          calls++;
          return _jsonResponse(_payload());
        }),
      );
      addTearDown(transport.close);
      final adapter = _adapter(
        transport,
        loadConsent: (_) async => throw StateError('private consent detail'),
      );

      await expectLater(
        adapter.invoke(
          model: _resolved(),
          request: _request(),
          credential: 'secret',
        ),
        throwsA(
          _adapterError('AI_CLOUD_RERANKER_CONSENT_STATUS_UNKNOWN'),
        ),
      );
      expect(calls, 0);
    },
  );

  group('AiCloudRerankerInvocationService', () {
    AiCloudReasoningConsent consent({
      String providerId = 'user-provider',
      String? confirmedProviderId,
      bool allowUserText = true,
      bool allowKnowledge = true,
    }) => AiCloudReasoningConsent(
      providerId: providerId,
      confirmedProviderId: confirmedProviderId ?? providerId,
      allowUserText: allowUserText,
      allowSessionState: false,
      allowKnowledge: allowKnowledge,
    );

    AiCloudRerankerResponse response() => AiCloudRerankerResponse(
      orderedCandidateIds: const ['candidate-b', 'candidate-a'],
    );

    test(
      'loads selected Provider consent and pins exact Provider and Model',
      () async {
        String? dispatchedProviderId;
        String? dispatchedModelConfigId;
        AiCloudRerankerRequest? dispatchedRequest;
        AiCloudReasoningConsent? dispatchedConsent;
        final service = AiCloudRerankerInvocationService(
          resolveRerankingModel: () async => _resolved(),
          loadConsent: (provider) async {
            expect(provider.providerId, 'user-provider');
            return consent();
          },
          dispatch:
              ({
                required String selectedProviderId,
                required String selectedModelConfigId,
                required AiCloudReasoningConsent consent,
                required AiCloudRerankerRequest request,
              }) async {
                dispatchedProviderId = selectedProviderId;
                dispatchedModelConfigId = selectedModelConfigId;
                dispatchedConsent = consent;
                dispatchedRequest = request;
                return response();
              },
        );

        final request = _request();
        final result = await service.rerank(request: request);

        expect(result.orderedCandidateIds, ['candidate-b', 'candidate-a']);
        expect(dispatchedProviderId, 'user-provider');
        expect(dispatchedModelConfigId, 'reranker-model');
        expect(dispatchedRequest, same(request));
        expect(dispatchedConsent?.confirmedProviderId, 'user-provider');
      },
    );

    test('requires user-text consent for the rerank query', () async {
      var dispatchCalls = 0;
      final service = AiCloudRerankerInvocationService(
        resolveRerankingModel: () async => _resolved(),
        loadConsent: (_) async => consent(allowUserText: false),
        dispatch:
            ({
              required String selectedProviderId,
              required String selectedModelConfigId,
              required AiCloudReasoningConsent consent,
              required AiCloudRerankerRequest request,
            }) async {
              dispatchCalls++;
              return response();
            },
      );

      await expectLater(
        service.rerank(request: _request()),
        throwsA(
          isA<AiCloudRerankerInvocationException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_RERANKER_USER_TEXT_SCOPE_NOT_AUTHORIZED',
          ),
        ),
      );
      expect(dispatchCalls, 0);
    });

    test('requires knowledge consent for candidate excerpts', () async {
      var dispatchCalls = 0;
      final service = AiCloudRerankerInvocationService(
        resolveRerankingModel: () async => _resolved(),
        loadConsent: (_) async => consent(allowKnowledge: false),
        dispatch:
            ({
              required String selectedProviderId,
              required String selectedModelConfigId,
              required AiCloudReasoningConsent consent,
              required AiCloudRerankerRequest request,
            }) async {
              dispatchCalls++;
              return response();
            },
      );

      await expectLater(
        service.rerank(request: _request()),
        throwsA(
          isA<AiCloudRerankerInvocationException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_RERANKER_KNOWLEDGE_SCOPE_NOT_AUTHORIZED',
          ),
        ),
      );
      expect(dispatchCalls, 0);
    });

    test(
      'rejects absent or Provider-mismatched consent without dispatch',
      () async {
        var dispatchCalls = 0;
        final noConsent = AiCloudRerankerInvocationService(
          resolveRerankingModel: () async => _resolved(),
          loadConsent: (_) async => null,
          dispatch:
              ({
                required String selectedProviderId,
                required String selectedModelConfigId,
                required AiCloudReasoningConsent consent,
                required AiCloudRerankerRequest request,
              }) async {
                dispatchCalls++;
                return response();
              },
        );
        await expectLater(
          noConsent.rerank(request: _request()),
          throwsA(
            isA<AiCloudRerankerInvocationException>().having(
              (error) => error.code,
              'code',
              'AI_CLOUD_RERANKER_CONSENT_REQUIRED',
            ),
          ),
        );

        final mismatchedConsent = AiCloudRerankerInvocationService(
          resolveRerankingModel: () async => _resolved(),
          loadConsent: (_) async => consent(
            providerId: 'other-provider',
            confirmedProviderId: 'user-provider',
          ),
          dispatch:
              ({
                required String selectedProviderId,
                required String selectedModelConfigId,
                required AiCloudReasoningConsent consent,
                required AiCloudRerankerRequest request,
              }) async {
                dispatchCalls++;
                return response();
              },
        );
        await expectLater(
          mismatchedConsent.rerank(request: _request()),
          throwsA(
            isA<AiCloudRerankerInvocationException>().having(
              (error) => error.code,
              'code',
              'AI_CLOUD_RERANKER_PROVIDER_CONSENT_MISMATCH',
            ),
          ),
        );
        expect(dispatchCalls, 0);
      },
    );

    test(
      'rejects unsupported protocol before loading consent or dispatch',
      () async {
        var consentLoads = 0;
        var dispatchCalls = 0;
        final service = AiCloudRerankerInvocationService(
          resolveRerankingModel: () async =>
              _resolved(providerProtocol: 'different-adapter'),
          loadConsent: (_) async {
            consentLoads++;
            return consent();
          },
          dispatch:
              ({
                required String selectedProviderId,
                required String selectedModelConfigId,
                required AiCloudReasoningConsent consent,
                required AiCloudRerankerRequest request,
              }) async {
                dispatchCalls++;
                return response();
              },
        );

        await expectLater(
          service.rerank(request: _request()),
          throwsA(
            isA<AiCloudRerankerInvocationException>().having(
              (error) => error.code,
              'code',
              'AI_CLOUD_RERANKER_PROTOCOL_UNSUPPORTED',
            ),
          ),
        );
        expect(consentLoads, 0);
        expect(dispatchCalls, 0);
      },
    );

    test(
      'preserves stable task-resolution errors and does not dispatch',
      () async {
        var dispatchCalls = 0;
        final service = AiCloudRerankerInvocationService(
          resolveRerankingModel: () async {
            throw const AiTaskModelResolutionException(
              'AI_MODEL_CONFIG_NOT_FOUND',
            );
          },
          loadConsent: (_) async => consent(),
          dispatch:
              ({
                required String selectedProviderId,
                required String selectedModelConfigId,
                required AiCloudReasoningConsent consent,
                required AiCloudRerankerRequest request,
              }) async {
                dispatchCalls++;
                return response();
              },
        );

        await expectLater(
          service.rerank(request: _request()),
          throwsA(
            isA<AiCloudRerankerInvocationException>().having(
              (error) => error.code,
              'code',
              'AI_MODEL_CONFIG_NOT_FOUND',
            ),
          ),
        );
        expect(dispatchCalls, 0);
      },
    );

    test('rejects a non-Reranker Gateway result', () async {
      final service = AiCloudRerankerInvocationService(
        resolveRerankingModel: () async => _resolved(),
        loadConsent: (_) async => consent(),
        dispatch: ({
          required String selectedProviderId,
          required String selectedModelConfigId,
          required AiCloudReasoningConsent consent,
          required AiCloudRerankerRequest request,
        }) async => 'not-a-reranker-response',
      );

      await expectLater(
        service.rerank(request: _request()),
        throwsA(
          isA<AiCloudRerankerInvocationException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_RERANKER_GATEWAY_RESPONSE_INVALID',
          ),
        ),
      );
    });
    test('keeps candidate request and ordered response IDs immutable snapshots', () {
      final sourceCandidates = <AiCloudRerankerCandidate>[
        _candidate(id: 'candidate-a'),
      ];
      final request = AiCloudRerankerRequest(
        query: '用户当前问题',
        queryTokenCount: 5,
        modelBinding: AiTokenizerModelBinding.fromResolved(_resolved()),
        candidates: sourceCandidates,
      );

      sourceCandidates.clear();
      expect(request.candidates.map((candidate) => candidate.id), ['candidate-a']);
      expect(
        () => request.candidates.add(_candidate(id: 'candidate-b')),
        throwsUnsupportedError,
      );

      final sourceIds = <String>['candidate-a'];
      final response = AiCloudRerankerResponse(orderedCandidateIds: sourceIds);
      sourceIds[0] = 'forged-id';
      sourceIds.add('extra-id');
      expect(response.orderedCandidateIds, ['candidate-a']);
      expect(
        () => response.orderedCandidateIds.add('extra-id'),
        throwsUnsupportedError,
      );
    });
  });

  // This opt-in test is registered only for an explicitly confirmed manual
  // Provider run. Ordinary PR/Push CI never receives Provider secrets.
  if (Platform.environment['YANJI_CLOUD_RERANKER_E2E_CONFIRM'] == 'yes') {
    test('executes a real Cloud Reranker Provider request', () async {
      String requiredEnv(String name) {
        final value = Platform.environment[name];
        if (value == null || value.trim().isEmpty) {
          throw StateError('AI_CLOUD_RERANKER_E2E_CONFIG_MISSING:$name');
        }
        return value;
      }

      int positiveEnvInt(String name) {
        final value = int.tryParse(requiredEnv(name));
        if (value == null || value <= 0) {
          throw StateError('AI_CLOUD_RERANKER_E2E_CONFIG_INVALID:$name');
        }
        return value;
      }

      final baseUrl = requiredEnv('YANJI_CLOUD_RERANKER_E2E_BASE_URL');
      final apiKey = requiredEnv('YANJI_CLOUD_RERANKER_E2E_API_KEY');
      final modelId = requiredEnv('YANJI_CLOUD_RERANKER_E2E_MODEL_ID');
      final fingerprint =
          requiredEnv('YANJI_CLOUD_RERANKER_E2E_MODEL_FINGERPRINT');
      final maxInputTokens =
          positiveEnvInt('YANJI_CLOUD_RERANKER_E2E_MAX_INPUT_TOKENS');
      final maxCandidates =
          positiveEnvInt('YANJI_CLOUD_RERANKER_E2E_MAX_CANDIDATES');
      final maxCandidateTokens =
          positiveEnvInt('YANJI_CLOUD_RERANKER_E2E_MAX_CANDIDATE_TOKENS');
      if (maxCandidates < 2) {
        throw StateError('AI_CLOUD_RERANKER_E2E_CANDIDATE_LIMIT_TOO_SMALL');
      }

      final resolved = _resolved(
        baseUrl: baseUrl,
        modelIdentifier: modelId,
        modelFingerprint: fingerprint,
        maxInput: maxInputTokens,
        maxCandidates: maxCandidates,
        maxCandidateTokens: maxCandidateTokens,
        tokenizerId: AiCl100kBaseTokenizer.tokenizerId,
        tokenizerRevision: AiCl100kBaseTokenizer.tokenizerRevision,
      );
      final tokenizer = await AiCl100kBaseTokenizer.load(
        assetBundle: _RepositoryTokenizerAssetBundle(),
      );
      const query = 'Which source passage best answers the question?';
      final candidates = <AiCloudRerankerCandidate>[
        _candidate(
          id: 'candidate-1',
          title: 'First source',
          text: 'A passage about the requested subject and its context.',
          tokenCount: 1,
        ),
        _candidate(
          id: 'candidate-2',
          title: 'Second source',
          text: 'A separate passage containing related but distinct details.',
          tokenCount: 1,
        ),
      ];
      final queryTokenCount = await tokenizer.countTokens(query);
      final exactCandidateCounts = await Future.wait(
        candidates.map(
          (candidate) => tokenizer.countTokens(
            '${candidate.title}\n${candidate.text}',
          ),
        ),
      );
      final exactCandidates = <AiCloudRerankerCandidate>[
        for (var index = 0; index < candidates.length; index++)
          AiCloudRerankerCandidate(
            id: candidates[index].id,
            title: candidates[index].title,
            text: candidates[index].text,
            tokenCount: exactCandidateCounts[index],
          ),
      ];
      if (queryTokenCount > maxInputTokens ||
          exactCandidateCounts.any((count) => count > maxCandidateTokens) ||
          exactCandidateCounts.fold<int>(queryTokenCount, (sum, count) => sum + count) >
              maxInputTokens) {
        throw StateError('AI_CLOUD_RERANKER_E2E_INPUT_EXCEEDS_CONFIGURED_LIMIT');
      }

      final request = AiCloudRerankerRequest(
        query: query,
        queryTokenCount: queryTokenCount,
        modelBinding: AiTokenizerModelBinding.fromResolved(resolved),
        candidates: exactCandidates,
      );
      final transport = AiHttpTransport();
      addTearDown(transport.close);
      final response = await _adapter(transport).invoke(
        model: resolved,
        request: request,
        credential: apiKey,
      ) as AiCloudRerankerResponse;

      final inputIds = exactCandidates.map((candidate) => candidate.id).toSet();
      expect(response.orderedCandidateIds, hasLength(inputIds.length));
      expect(response.orderedCandidateIds.toSet(), inputIds);
    });
  }

}
