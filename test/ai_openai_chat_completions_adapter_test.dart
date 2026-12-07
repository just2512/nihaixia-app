import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:nihaisha_app/models/ai_cloud_text_request.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_http_transport.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';
import 'package:nihaisha_app/services/ai_openai_chat_completions_adapter.dart';

class _StreamResponseClient extends http.BaseClient {
  _StreamResponseClient(this.handler);

  final Future<http.StreamedResponse> Function(http.BaseRequest request)
      handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      handler(request);

  @override
  void close() {}
}

AiResolvedTaskModel _resolved({
  String providerId = 'tokenrouter',
  String displayName = 'TokenRouter fixture',
  String baseUrl = 'https://api.tokenrouter.com/v1',
  String modelIdentifier = 'deepseek/deepseek-v4.1-flash-1017-free',
  String protocolIdentifier = 'openai-chat-completions-v1',
  String providerProtocol = 'openai-chat-completions',
  bool providerEnabled = true,
  bool modelEnabled = true,
  String? configProviderId,
}) {
  final provider = AiProviderConfig(
    providerId: providerId,
    displayName: displayName,
    protocolAdapterId: providerProtocol,
    baseUrl: baseUrl,
    credentialRef: 'aicred:v1:opaque-reference',
    enabled: providerEnabled,
  );
  final model = AiModelConfig(
    modelConfigId: 'model-$providerId',
    displayName: '${displayName} model',
    taskKind: AiTaskKind.textReasoning,
    runtimeKind: AiRuntimeKind.cloud,
    modelIdentifier: modelIdentifier,
    providerId: configProviderId ?? provider.providerId,
    apiProtocolId: protocolIdentifier,
    enabled: modelEnabled,
    contextWindowTokens: 32768,
    maxOutputTokens: 1024,
  );
  return AiResolvedTaskModel(
    requestedTaskKind: AiTaskKind.textReasoning,
    selectionMode: AiTaskModelSelectionMode.explicit,
    modelConfig: model,
    provider: provider,
    credentialRef: provider.credentialRef,
  );
}

AiCloudTextRequest _request() => AiCloudTextRequest(
      messages: const [
        AiCloudTextMessage(
          role: AiCloudTextRole.system,
          content: 'Return the App response JSON contract only.',
        ),
        AiCloudTextMessage(
          role: AiCloudTextRole.user,
          content: '请解释阴阳的基本概念。',
        ),
      ],
    );

Map<String, Object?> _chunk(
  Map<String, Object?> delta, {
  Object? finishReason,
  int index = 0,
}) =>
    {
      'choices': [
        {
          'index': index,
          'delta': delta,
          'finish_reason': finishReason,
        }
      ]
    };

String _event(Object value) =>
    'data: ${value is String ? value : jsonEncode(value)}\r\n\r\n';

List<int> _validStream(String answer, {bool includeUsage = true}) =>
    utf8.encode([
      _event(_chunk({'role': 'assistant'})),
      _event(_chunk({'content': answer.substring(0, answer.length ~/ 2)})),
      _event(_chunk({'content': answer.substring(answer.length ~/ 2)})),
      _event(_chunk({}, finishReason: 'stop')),
      if (includeUsage)
        _event({
          'choices': <Object>[],
          'usage': {
            'prompt_tokens': 120,
            'completion_tokens': 80,
            'total_tokens': 200,
          },
        }),
      _event('[DONE]'),
    ].join());

Stream<List<int>> _split(List<int> bytes) async* {
  var offset = 0;
  const sizes = [1, 7, 2, 3, 11, 4, 1, 5];
  var index = 0;
  while (offset < bytes.length) {
    final end = (offset + sizes[index % sizes.length] < bytes.length)
        ? offset + sizes[index % sizes.length]
        : bytes.length;
    yield bytes.sublist(offset, end);
    offset = end;
    index++;
  }
}

Matcher adapterError(String code) =>
    isA<AiOpenAiChatCompletionsException>().having(
      (error) => error.code,
      'code',
      code,
    );

void main() {
  group('AiOpenAiChatCompletionsAdapter', () {
    test('sends the exact TokenRouter model over OpenAI Chat SSE and joins UTF-8 chunks',
        () async {
      const answer = '{"schemaVersion":1,"requestId":"abc","segments":["阴阳平衡🙂"]}';
      http.BaseRequest? captured;
      final client = _StreamResponseClient((request) async {
        captured = request;
        return http.StreamedResponse(
          _split(_validStream(answer)),
          200,
          headers: const {'content-type': 'text/event-stream; charset=utf-8'},
        );
      });
      final transport = AiHttpTransport(client: client);
      addTearDown(transport.close);
      final adapter = AiOpenAiChatCompletionsAdapter(transport: transport);

      final result = await adapter.invoke(
        model: _resolved(),
        request: _request(),
        credential: 'tokenrouter-secret',
      ) as AiOpenAiChatCompletionsResponse;

      expect(result.content, answer);
      expect(result.usage?.promptTokens, 120);
      expect(result.usage?.completionTokens, 80);
      expect(result.usage?.totalTokens, 200);
      expect(captured, isA<http.Request>());
      final httpRequest = captured! as http.Request;
      expect(httpRequest.method, 'POST');
      expect(httpRequest.url.toString(),
          'https://api.tokenrouter.com/v1/chat/completions');
      expect(httpRequest.headers['authorization'], 'Bearer tokenrouter-secret');
      expect(httpRequest.headers['accept'], 'text/event-stream');
      expect(httpRequest.headers['content-type'], 'application/json');
      final body = jsonDecode(utf8.decode(httpRequest.bodyBytes)) as Map;
      expect(body['model'], 'deepseek/deepseek-v4.1-flash-1017-free');
      expect(body['stream'], isTrue);
      expect(body['n'], 1);
      expect(body['stream_options'], {'include_usage': true});
      expect(body['max_tokens'], 1024);
      expect(body['messages'], [
        {
          'role': 'system',
          'content': 'Return the App response JSON contract only.',
        },
        {
          'role': 'user',
          'content': '请解释阴阳的基本概念。',
        },
      ]);
    });

    test('leaves provider token usage UNKNOWN when the stream does not report it', () async {
      final client = _StreamResponseClient((request) async =>
          http.StreamedResponse(
            Stream.value(_validStream('{"answer":"ok"}', includeUsage: false)),
            200,
            headers: const {'content-type': 'text/event-stream'},
          ));
      final transport = AiHttpTransport(client: client);
      addTearDown(transport.close);
      final adapter = AiOpenAiChatCompletionsAdapter(transport: transport);

      final response = await adapter.invoke(
        model: _resolved(),
        request: _request(),
        credential: 'secret',
      ) as AiOpenAiChatCompletionsResponse;

      expect(response.content, '{"answer":"ok"}');
      expect(response.usage, isNull);
    });

    test('leaves partial or inconsistent provider usage UNKNOWN', () async {
      final malformedUsage = <Object>[
        {'prompt_tokens': 120, 'completion_tokens': 80},
        {'prompt_tokens': 120, 'total_tokens': 200},
        {'completion_tokens': 80, 'total_tokens': 200},
        {'prompt_tokens': 120, 'completion_tokens': 80, 'total_tokens': 199},
        {'prompt_tokens': -1, 'completion_tokens': 80, 'total_tokens': 79},
        {'prompt_tokens': '120', 'completion_tokens': 80, 'total_tokens': 200},
      ];

      for (final usage in malformedUsage) {
        final stream = [
          _event(_chunk({'role': 'assistant'})),
          _event(_chunk({'content': 'ok'})),
          _event(_chunk({}, finishReason: 'stop')),
          _event({'choices': <Object>[], 'usage': usage}),
          _event('[DONE]'),
        ].join();
        final client = _StreamResponseClient((request) async =>
            http.StreamedResponse(
              Stream.value(utf8.encode(stream)),
              200,
              headers: const {'content-type': 'text/event-stream'},
            ));
        final transport = AiHttpTransport(client: client);
        final adapter = AiOpenAiChatCompletionsAdapter(transport: transport);

        final response = await adapter.invoke(
          model: _resolved(),
          request: _request(),
          credential: 'secret',
        ) as AiOpenAiChatCompletionsResponse;

        expect(response.content, 'ok');
        expect(response.usage, isNull, reason: 'malformed usage: $usage');
        transport.close();
      }
    });

    test('uses an arbitrary provider host, custom API base path and selected model ID', () async {
      http.BaseRequest? captured;
      final client = _StreamResponseClient((request) async {
        captured = request;
        return http.StreamedResponse(
          _split(_validStream('{"answer":"ok"}')),
          200,
          headers: const {'content-type': 'text/event-stream'},
        );
      });
      final transport = AiHttpTransport(client: client);
      addTearDown(transport.close);
      final adapter = AiOpenAiChatCompletionsAdapter(transport: transport);

      final model = _resolved(
        providerId: 'arbitrary-provider-42',
        displayName: 'User supplied provider',
        baseUrl: 'https://gateway.example.test/openai/v1/',
        modelIdentifier: 'vendor-family/sonnet-custom-2026',
      );
      final response = await adapter.invoke(
        model: model,
        request: _request(),
        credential: 'provider-specific-secret',
      ) as AiOpenAiChatCompletionsResponse;

      expect(response.content, '{"answer":"ok"}');
      final request = captured! as http.Request;
      expect(
        request.url.toString(),
        'https://gateway.example.test/openai/v1/chat/completions',
      );
      expect(request.headers['authorization'], 'Bearer provider-specific-secret');
      final body = jsonDecode(utf8.decode(request.bodyBytes)) as Map;
      expect(body['model'], 'vendor-family/sonnet-custom-2026');
    });

    test('provider configuration rejects unsafe base URL forms before dispatch', () {
      for (final baseUrl in [
        'http://api.example.test/v1',
        'https://user:password@api.example.test/v1',
        'https://api.example.test/v1?key=do-not-send',
        'https://api.example.test/v1#fragment',
      ]) {
        expect(
          () => _resolved(baseUrl: baseUrl),
          throwsArgumentError,
          reason: 'Unsafe ProviderConfig URL must not be accepted',
        );
      }
    });

    test('rejects mismatched adapter or API protocol before sending credentials',
        () async {
      var calls = 0;
      final client = _StreamResponseClient((request) async {
        calls++;
        return http.StreamedResponse(Stream.value(utf8.encode('')), 200);
      });
      final transport = AiHttpTransport(client: client);
      addTearDown(transport.close);
      final adapter = AiOpenAiChatCompletionsAdapter(transport: transport);

      await expectLater(
        adapter.invoke(
          model: _resolved(providerProtocol: 'vendor-proprietary-chat'),
          request: _request(),
          credential: 'secret',
        ),
        throwsA(adapterError('AI_OPENAI_CHAT_MODEL_CONTRACT_MISMATCH')),
      );
      await expectLater(
        adapter.invoke(
          model: _resolved(protocolIdentifier: 'openai-responses-v1'),
          request: _request(),
          credential: 'secret',
        ),
        throwsA(adapterError('AI_OPENAI_CHAT_MODEL_CONTRACT_MISMATCH')),
      );
      expect(calls, 0);
    });

    test(
      'rejects disabled or Provider-mismatched model bindings before HTTP',
      () async {
        var calls = 0;
        final client = _StreamResponseClient((request) async {
          calls++;
          return http.StreamedResponse(
            _split(_validStream('{"answer":"unexpected"}')),
            200,
            headers: const {'content-type': 'text/event-stream'},
          );
        });
        final transport = AiHttpTransport(client: client);
        addTearDown(transport.close);
        final adapter = AiOpenAiChatCompletionsAdapter(transport: transport);

        final cases = [
          (
            model: _resolved(modelEnabled: false),
            code: 'disabled-model',
          ),
          (
            model: _resolved(providerEnabled: false),
            code: 'disabled-provider',
          ),
          (
            model: _resolved(configProviderId: 'different-provider'),
            code: 'provider-binding-mismatch',
          ),
        ];
        for (final item in cases) {
          await expectLater(
            adapter.invoke(
              model: item.model,
              request: _request(),
              credential: 'must-not-be-sent',
            ),
            throwsA(adapterError('AI_OPENAI_CHAT_MODEL_CONTRACT_MISMATCH')),
            reason: item.code,
          );
        }

        expect(calls, 0);
      },
    );

    test('maps HTTP authorization and rate-limit failures without body leakage or retry',
        () async {
      var calls = 0;
      final client = _StreamResponseClient((request) async {
        calls++;
        return http.StreamedResponse(
          Stream<List<int>>.fromIterable([utf8.encode('private-error-body')]),
          429,
          headers: const {'content-type': 'application/json'},
        );
      });
      final transport = AiHttpTransport(client: client);
      addTearDown(transport.close);
      final adapter = AiOpenAiChatCompletionsAdapter(transport: transport);

      try {
        await adapter.invoke(
          model: _resolved(),
          request: _request(),
          credential: 'secret-not-to-log',
        );
        fail('Expected a rate-limit failure');
      } on AiOpenAiChatCompletionsException catch (error) {
        expect(error.code, 'AI_OPENAI_CHAT_RATE_LIMITED');
        expect(error.toString(), isNot(contains('private-error-body')));
        expect(error.toString(), isNot(contains('secret-not-to-log')));
      }
      expect(calls, 1);
    });

    test('rejects non-SSE content types', () async {
      final client = _StreamResponseClient((request) async =>
          http.StreamedResponse(
            Stream.value(utf8.encode('not an event stream')),
            200,
            headers: const {'content-type': 'application/json'},
          ));
      final transport = AiHttpTransport(client: client);
      addTearDown(transport.close);
      final adapter = AiOpenAiChatCompletionsAdapter(transport: transport);

      await expectLater(
        adapter.invoke(
          model: _resolved(),
          request: _request(),
          credential: 'secret',
        ),
        throwsA(
          adapterError('AI_OPENAI_CHAT_CONTENT_TYPE_UNSUPPORTED'),
        ),
      );
    });

    test('rejects malformed event JSON and incomplete streams', () async {
      final malformedClient = _StreamResponseClient((request) async =>
          http.StreamedResponse(
            Stream.value(utf8.encode(_event('not-json'))),
            200,
            headers: const {'content-type': 'text/event-stream'},
          ));
      final malformedTransport = AiHttpTransport(client: malformedClient);
      addTearDown(malformedTransport.close);
      final malformedAdapter =
          AiOpenAiChatCompletionsAdapter(transport: malformedTransport);

      await expectLater(
        malformedAdapter.invoke(
          model: _resolved(),
          request: _request(),
          credential: 'secret',
        ),
        throwsA(adapterError('AI_OPENAI_CHAT_STREAM_JSON_INVALID')),
      );

      final incompleteClient = _StreamResponseClient((request) async =>
          http.StreamedResponse(
            Stream.value(utf8.encode(
              _event(_chunk({'content': 'partial'})) +
                  _event(_chunk({}, finishReason: 'stop')),
            )),
            200,
            headers: const {'content-type': 'text/event-stream'},
          ));
      final incompleteTransport = AiHttpTransport(client: incompleteClient);
      addTearDown(incompleteTransport.close);
      final incompleteAdapter =
          AiOpenAiChatCompletionsAdapter(transport: incompleteTransport);

      await expectLater(
        incompleteAdapter.invoke(
          model: _resolved(),
          request: _request(),
          credential: 'secret',
        ),
        throwsA(adapterError('AI_OPENAI_CHAT_STREAM_INCOMPLETE')),
      );
    });

    test('rejects truncated, multi-choice and empty provider outputs', () async {
      final cases = <({List<int> bytes, String code})>[
        (
          bytes: utf8.encode(_event(_chunk(
            {'content': 'partial'},
            finishReason: 'length',
          )) + _event('[DONE]')),
          code: 'AI_OPENAI_CHAT_OUTPUT_TRUNCATED',
        ),
        (
          bytes: utf8.encode(_event({
            'choices': [
              (_chunk({'content': 'one'})['choices'] as List).single,
              (_chunk({'content': 'two'})['choices'] as List).single,
            ],
          }) + _event('[DONE]')),
          code: 'AI_OPENAI_CHAT_STREAM_CHOICE_COUNT_INVALID',
        ),
        (
          bytes: utf8.encode(
            _event(_chunk({}, finishReason: 'stop')) + _event('[DONE]'),
          ),
          code: 'AI_OPENAI_CHAT_EMPTY_RESPONSE',
        ),
      ];

      for (final item in cases) {
        final client = _StreamResponseClient((request) async =>
            http.StreamedResponse(
              Stream<List<int>>.fromIterable([
                item.bytes.sublist(0, item.bytes.length ~/ 2),
                item.bytes.sublist(item.bytes.length ~/ 2),
              ]),
              200,
              headers: const {'content-type': 'text/event-stream'},
            ));
        final transport = AiHttpTransport(client: client);
        final adapter = AiOpenAiChatCompletionsAdapter(transport: transport);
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
  });
}
