import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/ai_cloud_audio_request.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_cloud_audio_dispatch_request.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';

void main() {
  // Complete 16 kHz mono PCM WAV (RIFF size = 38 bytes).
  const wave = <int>[
    0x52, 0x49, 0x46, 0x46, 0x26, 0x00, 0x00, 0x00,
    0x57, 0x41, 0x56, 0x45,
    0x66, 0x6d, 0x74, 0x20, 0x10, 0x00, 0x00, 0x00,
    0x01, 0x00, 0x01, 0x00, 0x80, 0x3e, 0x00, 0x00,
    0x00, 0x7d, 0x00, 0x00, 0x02, 0x00, 0x10, 0x00,
    0x64, 0x61, 0x74, 0x61, 0x02, 0x00, 0x00, 0x00,
    0x01, 0x00,
  ];

  AiProviderConfig provider({String baseUrl = 'https://api.example.com/v1'}) =>
      AiProviderConfig(
        providerId: 'provider-a',
        displayName: 'Provider A',
        protocolAdapterId: 'openai-responses',
        baseUrl: baseUrl,
        credentialRef: 'credential-ref',
      );

  AiModelConfig model({String modelIdentifier = 'audio-model'}) =>
      AiModelConfig(
        modelConfigId: 'audio-config-a',
        displayName: 'Audio model',
        taskKind: AiTaskKind.audioUnderstanding,
        runtimeKind: AiRuntimeKind.cloud,
        modelIdentifier: modelIdentifier,
        providerId: 'provider-a',
        apiProtocolId: 'openai-responses-v1',
        contextWindowTokens: 8192,
        maxOutputTokens: 512,
      );

  AiResolvedTaskModel resolved({
    AiProviderConfig? selectedProvider,
    AiModelConfig? selectedModel,
  }) =>
      AiResolvedTaskModel(
        requestedTaskKind: AiTaskKind.audioUnderstanding,
        selectionMode: AiTaskModelSelectionMode.explicit,
        provider: selectedProvider ?? provider(),
        modelConfig: selectedModel ?? model(),
      );

  test('matches only the pinned Audio task Provider and Model rows', () {
    final selectedProvider = provider();
    final selectedModel = model();
    final request = AiCloudAudioDispatchRequest.pin(
      audio: AiCloudAudioRequest(audioBytes: wave),
      provider: selectedProvider,
      model: selectedModel,
    );

    expect(
      request.matches(
        resolved(
          selectedProvider: selectedProvider,
          selectedModel: selectedModel,
        ),
      ),
      isTrue,
    );
    expect(
      request.matches(
        resolved(selectedProvider: provider(baseUrl: 'https://other.example/v1')),
      ),
      isFalse,
    );
    expect(
      request.matches(
        resolved(selectedModel: model(modelIdentifier: 'other-audio-model')),
      ),
      isFalse,
    );
  });

  test('rejects a resolved non-Audio task even when Provider and Model match', () {
    final request = AiCloudAudioDispatchRequest.pin(
      audio: AiCloudAudioRequest(audioBytes: wave),
      provider: provider(),
      model: model(),
    );
    final textModel = AiModelConfig(
      modelConfigId: 'text-config',
      displayName: 'Text model',
      taskKind: AiTaskKind.textReasoning,
      runtimeKind: AiRuntimeKind.cloud,
      modelIdentifier: 'text-model',
      providerId: 'provider-a',
      apiProtocolId: 'openai-responses-v1',
      contextWindowTokens: 8192,
      maxOutputTokens: 512,
    );

    expect(
      request.matches(
        AiResolvedTaskModel(
          requestedTaskKind: AiTaskKind.textReasoning,
          selectionMode: AiTaskModelSelectionMode.explicit,
          provider: provider(),
          modelConfig: textModel,
        ),
      ),
      isFalse,
    );
  });
}
