import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:nihaisha_app/models/ai_cloud_image_request.dart';
import 'package:nihaisha_app/models/ai_cloud_reasoning_consent.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_cloud_image_dispatch_request.dart';
import 'package:nihaisha_app/services/ai_http_transport.dart';
import 'package:nihaisha_app/services/ai_openai_responses_image_adapter.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';
import 'package:nihaisha_app/services/ai_token_budget_policy.dart';

class _Client extends http.BaseClient {
  _Client(this.handler);

  final Future<http.StreamedResponse> Function(http.BaseRequest) handler;
  final requests = <http.Request>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request as http.Request);
    return handler(request);
  }

  @override
  void close() {}
}

http.StreamedResponse _reply(Map<String, Object?> body, {int status = 200}) =>
    http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(body))),
      status,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );

AiResolvedTaskModel _model({
  AiTaskModelSelectionMode selectionMode =
      AiTaskModelSelectionMode.explicit,
  AiTaskKind configTask = AiTaskKind.imageUnderstanding,
  String protocol = 'openai-responses-v1',
  String adapter = 'openai-responses',
  String baseUrl = 'https://image.example.test/v1',
  String modelId = 'vision-model-id',
  int? contextWindow = 32768,
  int maxOutput = 2048,
}) {
  final provider = AiProviderConfig(
    providerId: 'provider-image',
    displayName: 'Image Provider',
    protocolAdapterId: adapter,
    baseUrl: baseUrl,
    credentialRef: 'opaque-vault-reference',
  );
  final config = AiModelConfig(
    modelConfigId: 'model-image',
    displayName: 'Image Model',
    taskKind: configTask,
    runtimeKind: AiRuntimeKind.cloud,
    modelIdentifier: modelId,
    providerId: provider.providerId,
    apiProtocolId: protocol,
    contextWindowTokens: contextWindow,
    maxOutputTokens: maxOutput,
  );
  return AiResolvedTaskModel(
    requestedTaskKind: AiTaskKind.imageUnderstanding,
    selectionMode: selectionMode,
    modelConfig: config,
    provider: provider,
    credentialRef: provider.credentialRef,
  );
}

AiCloudImageRequest _image() => AiCloudImageRequest(
      prompt: 'Describe only what is visible.',
      imageBytes: const [0xff, 0xd8, 0xff, 0x00],
      mimeType: 'image/jpeg',
    );


AiCloudImageDispatchRequest _pinned(
  AiResolvedTaskModel model,
  AiCloudImageRequest request,
) =>
    AiCloudImageDispatchRequest.pin(
      image: request,
      provider: model.provider!,
      model: model.modelConfig!,
    );

Map<String, Object?> _successfulResponse() => {
      'object': 'response',
      'status': 'completed',
      'output': [
        {
          'type': 'message',
          'role': 'assistant',
          'status': 'completed',
          'content': [
            {'type': 'output_text', 'text': 'image-result'},
          ],
        },
      ],
      'usage': {
        'input_tokens': 37,
        'output_tokens': 8,
        'total_tokens': 45,
      },
    };


AiCloudReasoningConsent _consent({bool image = true}) =>
    AiCloudReasoningConsent(
      providerId: 'provider-image',
      confirmedProviderId: 'provider-image',
      allowUserText: true,
      allowSessionState: false,
      allowKnowledge: false,
      allowUserImage: image,
    );

AiOpenAiResponsesImageAdapter _adapter(
  _Client client, {
  bool allowImage = true,
  Future<AiCloudReasoningConsent?> Function(AiProviderConfig provider)?
      loadConsent,
}) =>
    AiOpenAiResponsesImageAdapter(
      transport: AiHttpTransport(client: client),
      loadConsent: loadConsent ?? (_) async => _consent(image: allowImage),
    );

void main() {
  group('AiOpenAiResponsesImageAdapter', () {
    test('counts and dispatches the exact same explicit image input',
        () async {
      final bodies = <Map<String, Object?>>[];
      final paths = <String>[];
      final client = _Client((request) async {
        final sent = request as http.Request;
        bodies.add(jsonDecode(sent.body) as Map<String, Object?>);
        paths.add(sent.url.path);
        if (sent.url.path.endsWith('/input_tokens')) {
          return _reply({
            'object': 'response.input_tokens',
            'input_tokens': 37,
          });
        }
        return _reply(_successfulResponse());
      });
      final transport = AiHttpTransport(client: client);
      final adapter = AiOpenAiResponsesImageAdapter(
        transport: transport,
        loadConsent: (_) async => _consent(),
      );
      final request = _image();
      final model = _model();
      final pinnedRequest = _pinned(model, request);

      final preflight = await adapter.preflight(
        model: model,
        request: pinnedRequest,
        credential: 'short-lived-secret',
      );
      final response = await adapter.invoke(
        model: model,
        request: pinnedRequest,
        credential: 'short-lived-secret',
      ) as AiCloudImageResponse;

      final generatedInput = Map<String, Object?>.from(bodies.last)
        ..remove('max_output_tokens')
        ..remove('store');
      expect(paths, [
        '/v1/responses/input_tokens',
        '/v1/responses',
      ]);
      expect(bodies.first, generatedInput);
      expect(client.requests.first.headers['authorization'],
          'Bearer short-lived-secret');
      expect(preflight.evidence?.source,
          AiTokenCountSource.providerPreflight);
      expect(preflight.evidence?.providerId, 'provider-image');
      expect(preflight.evidence?.modelConfigId, 'model-image');
      expect(preflight.evidence?.promptTokens, 37);
      expect(preflight.protocolOverheadTokens, 0);
      expect(response.content, 'image-result');
      expect(response.usage?.totalTokens, 45);

      final message = (bodies.first['input'] as List).single as Map;
      final parts = message['content'] as List;
      final imagePart = parts[1] as Map;
      expect((imagePart['image_url'] as String),
          startsWith('data:image/jpeg;base64,'));
      expect(imagePart['type'], 'input_image');
      expect(imagePart['detail'], 'auto');
      client.close();
    });

    test('preflights and invokes Cloud image when context window is not configured', () async {
      final paths = <String>[];
      final client = _Client((request) async {
        paths.add(request.url.path);
        if (request.url.path.endsWith('/input_tokens')) {
          return _reply({
            'object': 'response.input_tokens',
            'input_tokens': 37,
          });
        }
        return _reply(_successfulResponse());
      });
      final adapter = _adapter(client);
      final model = _model(contextWindow: null);
      final pinnedRequest = _pinned(model, _image());

      final preflight = await adapter.preflight(
        model: model,
        request: pinnedRequest,
        credential: 'short-lived-secret',
      );
      final response = await adapter.invoke(
        model: model,
        request: pinnedRequest,
        credential: 'short-lived-secret',
      ) as AiCloudImageResponse;

      expect(preflight.evidence?.source, AiTokenCountSource.providerPreflight);
      expect(preflight.evidence?.promptTokens, 37);
      expect(response.content, 'image-result');
      expect(paths, ['/v1/responses/input_tokens', '/v1/responses']);
      client.close();
    });

    test('inherit keeps the selected text model and returns safe provider code',
        () async {
      final client = _Client((request) async {
        final sent = request as http.Request;
        expect(sent.url.path, '/v1/responses/input_tokens');
        final body = jsonDecode(sent.body) as Map<String, Object?>;
        final message = (body['input'] as List).single as Map;
        expect((message['content'] as List)[1]['type'], 'input_image');
        return _reply({
          'error': {
            'type': 'invalid_request_error',
            'code': 'unsupported_image_input',
            'message': 'Do not expose this provider message to the user.',
          },
        }, status: 400);
      });
      final adapter =
          _adapter(client);
      final inherited = _model(
        selectionMode: AiTaskModelSelectionMode.inheritTextReasoning,
        configTask: AiTaskKind.textReasoning,
      );

      await expectLater(
        adapter.preflight(
          model: inherited,
          request: _pinned(inherited, _image()),
          credential: 'secret',
        ),
        throwsA(isA<AiOpenAiResponsesImageException>()
            .having((error) => error.code, 'code',
                'AI_OPENAI_RESPONSES_PROVIDER_REJECTED_UNSUPPORTED_IMAGE_INPUT')
            .having((error) => error.toString(), 'redacted',
                isNot(contains('Do not expose')))),
      );
      expect(client.requests, hasLength(1));
      client.close();
    });

    test('wrong adapter or protocol fails before network', () async {
      final client = _Client((_) async => _reply(_successfulResponse()));
      final adapter =
          _adapter(client);

      final wrongAdapter = _model(adapter: 'other');
      await expectLater(
        adapter.preflight(
          model: wrongAdapter,
          request: _pinned(wrongAdapter, _image()),
          credential: 'secret',
        ),
        throwsA(isA<AiOpenAiResponsesImageException>().having(
          (error) => error.code,
          'code',
          'AI_OPENAI_RESPONSES_IMAGE_MODEL_CONTRACT_MISMATCH',
        )),
      );
      final wrongProtocol = _model(protocol: 'chat-v1');
      await expectLater(
        adapter.preflight(
          model: wrongProtocol,
          request: _pinned(wrongProtocol, _image()),
          credential: 'secret',
        ),
        throwsA(isA<AiOpenAiResponsesImageException>()),
      );
      expect(client.requests, isEmpty);
      client.close();
    });

    test('Provider endpoint change after consent fails before token preflight',
        () async {
      final client = _Client((_) async => _reply({
            'object': 'response.input_tokens',
            'input_tokens': 37,
          }));
      final adapter =
          _adapter(client);
      final consented = _model();
      final dispatch = _pinned(consented, _image());
      final changed = _model(baseUrl: 'https://changed.example.test/v1');

      await expectLater(
        adapter.preflight(
          model: changed,
          request: dispatch,
          credential: 'secret',
        ),
        throwsA(isA<AiOpenAiResponsesImageException>().having(
          (error) => error.code,
          'code',
          'AI_PROVIDER_SELECTION_CHANGED',
        )),
      );
      expect(client.requests, isEmpty);
      client.close();
    });

    test('malformed token count is rejected, never treated as zero', () async {
      final client = _Client((_) async => _reply({
            'object': 'response.input_tokens',
            'input_tokens': '37',
          }));
      final adapter =
          _adapter(client);

      final model = _model();
      await expectLater(
        adapter.preflight(
          model: model,
          request: _pinned(model, _image()),
          credential: 'secret',
        ),
        throwsA(isA<AiOpenAiResponsesImageException>().having(
          (error) => error.code,
          'code',
          'AI_OPENAI_RESPONSES_IMAGE_TOKEN_COUNT_INVALID',
        )),
      );
      client.close();
    });

    test('non-text and tool outputs are rejected, not executed', () async {
      final client = _Client((_) async => _reply({
            'object': 'response',
            'status': 'completed',
            'output': [
              {'type': 'function_call', 'name': 'unsafe'},
            ],
          }));
      final adapter =
          _adapter(client);

      final model = _model();
      await expectLater(
        adapter.invoke(
          model: model,
          request: _pinned(model, _image()),
          credential: 'secret',
        ),
        throwsA(isA<AiOpenAiResponsesImageException>().having(
          (error) => error.code,
          'code',
          'AI_OPENAI_RESPONSES_IMAGE_NON_TEXT_OUTPUT_UNSUPPORTED',
        )),
      );
      client.close();
    });

    test('rejects ambiguous, incomplete and refused response envelopes',
        () async {
      final validResponse = _successfulResponse();
      final validMessage = Map<String, Object?>.from(
        (validResponse['output'] as List).single as Map,
      );

      final scenarios = <Map<String, Object?>>[
        {
          'body': <String, Object?>{
            ...validResponse,
            'output': [validMessage, validMessage],
          },
          'code': 'AI_OPENAI_RESPONSES_IMAGE_OUTPUT_INVALID',
        },
        {
          'body': <String, Object?>{
            ...validResponse,
            'output': [
              <String, Object?>{...validMessage, 'role': 'user'},
            ],
          },
          'code': 'AI_OPENAI_RESPONSES_IMAGE_OUTPUT_INVALID',
        },
        {
          'body': <String, Object?>{
            ...validResponse,
            'output': [
              <String, Object?>{...validMessage, 'status': 'in_progress'},
            ],
          },
          'code': 'AI_OPENAI_RESPONSES_IMAGE_OUTPUT_INVALID',
        },
        {
          'body': <String, Object?>{
            ...validResponse,
            'output': [
              <String, Object?>{
                ...validMessage,
                'content': [
                  <String, Object?>{
                    'type': 'refusal',
                    'refusal': 'private refusal detail',
                  },
                ],
              },
            ],
          },
          'code': 'AI_OPENAI_RESPONSES_REFUSAL',
        },
        {
          'body': <String, Object?>{...validResponse, 'object': 'not-a-response'},
          'code': 'AI_OPENAI_RESPONSES_IMAGE_RESPONSE_INVALID',
        },
        {
          'body': <String, Object?>{
            ...validResponse,
            'error': {'code': 'provider_failed'},
          },
          'code': 'AI_OPENAI_RESPONSES_IMAGE_PROVIDER_ERROR',
        },
        {
          'body': <String, Object?>{...validResponse, 'status': 'incomplete'},
          'code': 'AI_OPENAI_RESPONSES_IMAGE_OUTPUT_INCOMPLETE',
        },
      ];

      final model = _model();
      for (final scenario in scenarios) {
        final client = _Client((_) async => _reply(
              scenario['body'] as Map<String, Object?>,
            ));
        final adapter = _adapter(client);

        await expectLater(
          adapter.invoke(
            model: model,
            request: _pinned(model, _image()),
            credential: 'short-lived-secret',
          ),
          throwsA(isA<AiOpenAiResponsesImageException>().having(
            (error) => error.code,
            'code',
            scenario['code'],
          )),
        );
        expect(client.requests, hasLength(1));
        client.close();
      }
    });

    test('checks image consent before input-token preflight', () async {
      final client = _Client((_) async => _reply({
            'object': 'response.input_tokens',
            'input_tokens': 37,
          }));
      final adapter = _adapter(client, allowImage: false);
      final model = _model();

      await expectLater(
        adapter.preflight(
          model: model,
          request: _pinned(model, _image()),
          credential: 'secret',
        ),
        throwsA(isA<AiOpenAiResponsesImageException>().having(
          (error) => error.code,
          'code',
          'AI_CLOUD_IMAGE_SCOPE_NOT_AUTHORIZED',
        )),
      );
      expect(client.requests, isEmpty);
      client.close();
    });

    test('rechecks image consent immediately before generation', () async {
      final client = _Client((_) async => _reply(_successfulResponse()));
      final adapter = _adapter(client, allowImage: false);

      final model = _model();
      await expectLater(
        adapter.invoke(
          model: model,
          request: _pinned(model, _image()),
          credential: 'secret',
        ),
        throwsA(isA<AiOpenAiResponsesImageException>().having(
          (error) => error.code,
          'code',
          'AI_CLOUD_IMAGE_SCOPE_NOT_AUTHORIZED',
        )),
      );
      expect(client.requests, isEmpty);
      client.close();
    });

    test('unknown consent status prevents generation', () async {
      final client = _Client((_) async => _reply(_successfulResponse()));
      final adapter = _adapter(
        client,
        loadConsent: (_) async => throw StateError('private storage error'),
      );

      final model = _model();
      await expectLater(
        adapter.invoke(
          model: model,
          request: _pinned(model, _image()),
          credential: 'secret',
        ),
        throwsA(isA<AiOpenAiResponsesImageException>().having(
          (error) => error.code,
          'code',
          'AI_CLOUD_CONSENT_STATUS_UNKNOWN',
        )),
      );
      expect(client.requests, isEmpty);
      client.close();
    });

    test('invalid credentials are rejected before preflight and generation',
        () async {
      final invalidCredentials = <String?>[
        null,
        '',
        '   ',
        'secret\rforged',
        'secret\nforged',
      ];
      final client = _Client((_) async => _reply(_successfulResponse()));
      final adapter = _adapter(client);
      final model = _model();
      final request = _pinned(model, _image());

      for (final credential in invalidCredentials) {
        await expectLater(
          adapter.preflight(
            model: model,
            request: request,
            credential: credential,
          ),
          throwsA(isA<AiOpenAiResponsesImageException>().having(
            (error) => error.code,
            'code',
            'AI_CREDENTIAL_INVALID',
          )),
        );
        await expectLater(
          adapter.invoke(
            model: model,
            request: request,
            credential: credential,
          ),
          throwsA(isA<AiOpenAiResponsesImageException>().having(
            (error) => error.code,
            'code',
            'AI_CREDENTIAL_INVALID',
          )),
        );
      }

      expect(client.requests, isEmpty);
      client.close();
    });

    test('provider failures expose stable codes without response body',
        () async {
      final client = _Client((_) async => http.StreamedResponse(
            Stream.value(utf8.encode('secret provider diagnostic')),
            429,
            headers: const {'content-type': 'text/plain'},
          ));
      final adapter =
          _adapter(client);

      final model = _model();
      await expectLater(
        adapter.invoke(
          model: model,
          request: _pinned(model, _image()),
          credential: 'secret',
        ),
        throwsA(isA<AiOpenAiResponsesImageException>()
            .having((error) => error.code, 'code',
                'AI_OPENAI_RESPONSES_RATE_LIMITED')
            .having((error) => error.toString(), 'redacted',
                isNot(contains('secret provider')))),
      );
      client.close();
    });
  });

  // Explicit manual Provider E2E only; no PR/Push workflow receives secrets.
  if (Platform.environment['YANJI_CLOUD_IMAGE_E2E_CONFIRM'] == 'yes') {
    test('executes real Cloud Image Provider preflight and generation', () async {
      String requiredEnv(String name) {
        final value = Platform.environment[name];
        if (value == null || value.trim().isEmpty) {
          throw StateError('AI_CLOUD_IMAGE_E2E_CONFIG_MISSING:$name');
        }
        return value;
      }

      int positiveEnvInt(String name) {
        final value = int.tryParse(requiredEnv(name));
        if (value == null || value <= 0) {
          throw StateError('AI_CLOUD_IMAGE_E2E_CONFIG_INVALID:$name');
        }
        return value;
      }

      final baseUrl = requiredEnv('YANJI_CLOUD_IMAGE_E2E_BASE_URL');
      final apiKey = requiredEnv('YANJI_CLOUD_IMAGE_E2E_API_KEY');
      final modelId = requiredEnv('YANJI_CLOUD_IMAGE_E2E_MODEL_ID');
      final maxOutput =
          positiveEnvInt('YANJI_CLOUD_IMAGE_E2E_MAX_OUTPUT_TOKENS');

      final model = _model(
        baseUrl: baseUrl,
        modelId: modelId,
        contextWindow: null,
        maxOutput: maxOutput,
      );
      // Small generated geometric fixture; no user or private image data.
      const imageBase64 =
          'iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAIAAAAlC+aJAAAAY0lEQVR42u3aQQ0AIAwEwdrAAf4FoAQbvMFEaUKYzRmY/8V+vAAAAAAAuAKYvaesJQUAAAAAAAAAAAAAAAAAAAAAUANYSY2kAAAAAAAAAAAAAAAAAAAAAABqAB5bAAAAAF8ADpsKsQ4qp72rAAAAAElFTkSuQmCC';
      final request = AiCloudImageRequest(
        prompt: 'Describe the geometric shapes and dominant colors.',
        imageBytes: base64Decode(imageBase64),
        mimeType: 'image/png',
      );
      final pinnedRequest = _pinned(model, request);
      final transport = AiHttpTransport();
      addTearDown(transport.close);
      final adapter = AiOpenAiResponsesImageAdapter(
        transport: transport,
        loadConsent: (_) async => _consent(),
      );

      final preflight = await adapter.preflight(
        model: model,
        request: pinnedRequest,
        credential: apiKey,
      );
      expect(preflight.evidence?.source, AiTokenCountSource.providerPreflight);
      expect(preflight.evidence?.providerId, model.provider!.providerId);
      expect(preflight.evidence?.modelConfigId, model.modelConfig!.modelConfigId);
      expect(preflight.evidence?.promptTokens, greaterThan(0));

      final response = await adapter.invoke(
        model: model,
        request: pinnedRequest,
        credential: apiKey,
      ) as AiCloudImageResponse;
      expect(response.content.trim(), isNotEmpty);
    });
  }

}
