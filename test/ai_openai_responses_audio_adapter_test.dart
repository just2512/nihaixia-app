import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:nihaisha_app/models/ai_cloud_audio_request.dart';
import 'package:nihaisha_app/models/ai_cloud_reasoning_consent.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_cloud_audio_dispatch_request.dart';
import 'package:nihaisha_app/services/ai_http_transport.dart';
import 'package:nihaisha_app/services/ai_openai_responses_audio_adapter.dart';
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

const _wave = <int>[
  0x52, 0x49, 0x46, 0x46, 0x26, 0x00, 0x00, 0x00,
  0x57, 0x41, 0x56, 0x45,
  0x66, 0x6d, 0x74, 0x20, 0x10, 0x00, 0x00, 0x00,
  0x01, 0x00, 0x01, 0x00, 0x80, 0x3e, 0x00, 0x00,
  0x00, 0x7d, 0x00, 0x00, 0x02, 0x00, 0x10, 0x00,
  0x64, 0x61, 0x74, 0x61, 0x02, 0x00, 0x00, 0x00,
  0x01, 0x00,
];

AiCloudAudioRequest _audio() =>
    AiCloudAudioRequest(audioBytes: _wave);

AiResolvedTaskModel _resolved({
  String providerId = 'provider-a',
  String baseUrl = 'https://audio.example.test/v1',
  AiTaskKind modelTask = AiTaskKind.audioUnderstanding,
  AiTaskModelSelectionMode selection =
      AiTaskModelSelectionMode.explicit,
}) {
  final provider = AiProviderConfig(
    providerId: providerId,
    displayName: 'Audio Provider',
    protocolAdapterId: AiOpenAiResponsesAudioAdapter.adapterIdentifier,
    baseUrl: baseUrl,
    credentialRef: 'opaque-vault-reference',
  );
  final model = AiModelConfig(
    modelConfigId: 'audio-model-config',
    displayName: 'Audio Model',
    taskKind: modelTask,
    runtimeKind: AiRuntimeKind.cloud,
    modelIdentifier: 'audio-model-id',
    providerId: provider.providerId,
    apiProtocolId: AiOpenAiResponsesAudioAdapter.protocolIdentifier,
    contextWindowTokens: null,
    maxOutputTokens: 256,
  );
  return AiResolvedTaskModel(
    requestedTaskKind: AiTaskKind.audioUnderstanding,
    selectionMode: selection,
    modelConfig: model,
    provider: provider,
    credentialRef: provider.credentialRef,
  );
}

AiCloudAudioDispatchRequest _pinned(
  AiResolvedTaskModel resolved,
  AiCloudAudioRequest request,
) =>
    AiCloudAudioDispatchRequest.pin(
      audio: request,
      provider: resolved.provider!,
      model: resolved.modelConfig!,
    );

AiCloudReasoningConsent _consent({bool audio = true}) =>
    AiCloudReasoningConsent(
      providerId: 'provider-a',
      confirmedProviderId: 'provider-a',
      allowUserText: true,
      allowSessionState: false,
      allowKnowledge: false,
      allowUserAudio: audio,
    );

Map<String, Object?> _response() => {
      'object': 'response',
      'status': 'completed',
      'output': [
        {
          'type': 'message',
          'role': 'assistant',
          'status': 'completed',
          'content': [
            {'type': 'output_text', 'text': 'audio transcript'},
          ],
        },
      ],
      'usage': {
        'input_tokens': 51,
        'output_tokens': 12,
        'total_tokens': 63,
      },
    };

void main() {
  group('AiOpenAiResponsesAudioAdapter', () {
    test('preflights and dispatches the same WAV input without context metadata',
        () async {
      final paths = <String>[];
      final bodies = <Map<String, Object?>>[];
      final client = _Client((request) async {
        final sent = request as http.Request;
        paths.add(sent.url.path);
        bodies.add(jsonDecode(sent.body) as Map<String, Object?>);
        if (sent.url.path.endsWith('/input_tokens')) {
          return _reply({
            'object': 'response.input_tokens',
            'input_tokens': 51,
          });
        }
        return _reply(_response());
      });
      final transport = AiHttpTransport(client: client);
      final adapter = AiOpenAiResponsesAudioAdapter(
        transport: transport,
        loadConsent: (_) async => _consent(),
      );
      final model = _resolved();
      final audio = _audio();
      final request = _pinned(model, audio);

      final preflight = await adapter.preflight(
        model: model,
        request: request,
        credential: 'short-lived-secret',
      );
      final result = await adapter.invoke(
        model: model,
        request: request,
        credential: 'short-lived-secret',
      ) as AiCloudAudioResponse;

      final generationInput = Map<String, Object?>.from(bodies.last)
        ..remove('max_output_tokens')
        ..remove('store');
      expect(paths, [
        '/v1/responses/input_tokens',
        '/v1/responses',
      ]);
      expect(bodies.first, generationInput);
      expect(client.requests.first.headers['authorization'],
          'Bearer short-lived-secret');
      expect(preflight.evidence?.source,
          AiTokenCountSource.providerPreflight);
      expect(preflight.evidence?.providerId, 'provider-a');
      expect(preflight.evidence?.modelConfigId, 'audio-model-config');
      expect(preflight.evidence?.promptTokens, 51);
      expect(result.content, 'audio transcript');
      expect(result.usage?.totalTokens, 63);

      final input = (bodies.first['input'] as List).single as Map;
      final content = input['content'] as List;
      final part = content.single as Map;
      final audioPart = part['input_audio'] as Map;
      expect(input['role'], 'user');
      expect(part['type'], 'input_audio');
      expect(audioPart['format'], 'wav');
      expect(audioPart['data'], base64Encode(audio.bytes));
      expect(bodies.first['instructions'], contains('不得补写'));
      transport.close();
    });

    test('default-off audio consent blocks preflight before HTTP', () async {
      final client = _Client((request) async =>
          _reply({'object': 'response.input_tokens', 'input_tokens': 1}));
      final transport = AiHttpTransport(client: client);
      final adapter = AiOpenAiResponsesAudioAdapter(
        transport: transport,
        loadConsent: (_) async => _consent(audio: false),
      );
      final model = _resolved();

      await expectLater(
        adapter.preflight(
          model: model,
          request: _pinned(model, _audio()),
          credential: 'short-lived-secret',
        ),
        throwsA(isA<AiOpenAiResponsesAudioException>().having(
          (error) => error.code,
          'code',
          'AI_CLOUD_AUDIO_SCOPE_NOT_AUTHORIZED',
        )),
      );
      expect(client.requests, isEmpty);
      transport.close();
    });

    test('Provider or Model drift after request preparation blocks HTTP',
        () async {
      final client = _Client((request) async =>
          _reply({'object': 'response.input_tokens', 'input_tokens': 1}));
      final transport = AiHttpTransport(client: client);
      final adapter = AiOpenAiResponsesAudioAdapter(
        transport: transport,
        loadConsent: (_) async => _consent(),
      );
      final original = _resolved();
      final pinned = _pinned(original, _audio());
      final changed = _resolved(baseUrl: 'https://other.example.test/v1');

      await expectLater(
        adapter.preflight(
          model: changed,
          request: pinned,
          credential: 'short-lived-secret',
        ),
        throwsA(isA<AiOpenAiResponsesAudioException>().having(
          (error) => error.code,
          'code',
          'AI_PROVIDER_SELECTION_CHANGED',
        )),
      );
      expect(client.requests, isEmpty);
      transport.close();
    });

    test('Provider and adapter mismatch is rejected before HTTP', () async {
      final client = _Client((request) async =>
          _reply({'object': 'response.input_tokens', 'input_tokens': 1}));
      final transport = AiHttpTransport(client: client);
      final adapter = AiOpenAiResponsesAudioAdapter(
        transport: transport,
        loadConsent: (_) async => _consent(),
      );
      final resolved = _resolved();
      final wrongProvider = AiResolvedTaskModel(
        requestedTaskKind: AiTaskKind.audioUnderstanding,
        selectionMode: AiTaskModelSelectionMode.explicit,
        modelConfig: resolved.modelConfig,
        provider: AiProviderConfig(
          providerId: 'provider-a',
          displayName: 'Wrong protocol Provider',
          protocolAdapterId: 'another-adapter',
          baseUrl: 'https://audio.example.test/v1',
          credentialRef: 'opaque-vault-reference',
        ),
      );
      final request = AiCloudAudioDispatchRequest.pin(
        audio: _audio(),
        provider: wrongProvider.provider!,
        model: wrongProvider.modelConfig!,
      );

      await expectLater(
        adapter.preflight(
          model: wrongProvider,
          request: request,
          credential: 'short-lived-secret',
        ),
        throwsA(isA<AiOpenAiResponsesAudioException>().having(
          (error) => error.code,
          'code',
          'AI_OPENAI_RESPONSES_AUDIO_MODEL_CONTRACT_MISMATCH',
        )),
      );
      expect(client.requests, isEmpty);
      transport.close();
    });
  });
}
