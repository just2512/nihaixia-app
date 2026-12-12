import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nihaisha_app/data/ai_cloud_reasoning_consent_repository.dart';
import 'package:nihaisha_app/data/ai_model_config_repository.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/licensing/ai_model_access_platform.dart';
import 'package:nihaisha_app/models/ai_cloud_audio_request.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_cloud_audio_app_runtime.dart';
import 'package:nihaisha_app/services/ai_cloud_audio_invocation_service.dart';
import 'package:nihaisha_app/services/ai_credential_vault.dart';
import 'package:nihaisha_app/services/ai_http_transport.dart';
import 'package:nihaisha_app/services/ai_openai_responses_audio_adapter.dart';
import 'package:nihaisha_app/services/ai_runtime_access_coordinator.dart';
import 'package:nihaisha_app/services/entitlement_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MemoryCredentialStorage implements AiCredentialVaultStorage {
  final Map<String, String> values = <String, String>{};
  int readCount = 0;

  @override
  Future<String?> read({required String key}) async {
    readCount++;
    return values[key];
  }

  @override
  Future<void> write({required String key, required String value}) async {
    values[key] = value;
  }

  @override
  Future<void> delete({required String key}) async {
    values.remove(key);
  }
}

class _FakeNativeAccessPlatform implements AiModelAccessPlatform {
  bool? enabled;

  @override
  Future<void> setEnabled(bool value) async {
    enabled = value;
  }
}

const _wave = <int>[
  0x52, 0x49, 0x46, 0x46, 0x26, 0x00, 0x00, 0x00,
  0x57, 0x41, 0x56, 0x45,
  0x66, 0x6d, 0x74, 0x20, 0x10, 0x00, 0x00, 0x00,
  0x01, 0x00, 0x01, 0x00, 0x80, 0x3e, 0x00, 0x00,
  0x00, 0x7d, 0x00, 0x00, 0x02, 0x00, 0x10, 0x00,
  0x64, 0x61, 0x74, 0x61, 0x02, 0x00, 0x00, 0x00,
  0x01, 0x00,
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(sqfliteFfiInit);

  late Directory databaseDirectory;
  late AiModelConfigRepository repository;
  late AiCloudReasoningConsentRepository consentRepository;
  late _MemoryCredentialStorage credentialStorage;
  late AiCredentialVault vault;
  late ValueNotifier<EntitlementSnapshot> entitlement;
  late ValueNotifier<bool> aiEnabled;
  late AiRuntimeAccessCoordinator accessCoordinator;

  setUp(() async {
    databaseDirectory =
        await Directory.systemTemp.createTemp('cloud-audio-app-runtime-');
    DatabaseHelper.configureTestDatabase(
      'cloud-audio-app-runtime.db',
      factory: databaseFactoryFfi,
      directoryPath: databaseDirectory.path,
    );
    repository = AiModelConfigRepository();
    consentRepository = AiCloudReasoningConsentRepository();
    credentialStorage = _MemoryCredentialStorage();
    vault = AiCredentialVault.forTesting(
      storage: credentialStorage,
      platform: TargetPlatform.windows,
    );
    entitlement = ValueNotifier<EntitlementSnapshot>(
      EntitlementSnapshot(
        status: EntitlementServiceStatus.active,
        aiAccess: true,
      ),
    );
    aiEnabled = ValueNotifier<bool>(true);
    accessCoordinator = AiRuntimeAccessCoordinator(
      entitlementListenable: entitlement,
      readEntitlement: () => entitlement.value,
      settingsListenable: aiEnabled,
      readAiEnabled: () => aiEnabled.value,
      nativeAccessPlatform: _FakeNativeAccessPlatform(),
      refreshEntitlement: () async {},
    );
    await accessCoordinator.initialize();
  });

  tearDown(() async {
    accessCoordinator.dispose();
    entitlement.dispose();
    aiEnabled.dispose();
    await DatabaseHelper.closeTestDatabase();
    if (await databaseDirectory.exists()) {
      await databaseDirectory.delete(recursive: true);
    }
  });

  Future<AiProviderConfig> configureAudioTask({required bool allowAudio}) async {
    final credentialRef = await vault.createCredential('cloud-audio-runtime-secret');
    final provider = AiProviderConfig(
      providerId: 'provider-cloud-audio',
      displayName: 'Cloud Audio Provider',
      protocolAdapterId: AiOpenAiResponsesAudioAdapter.adapterIdentifier,
      baseUrl: 'https://api.example.test/v1',
      credentialRef: credentialRef,
    );
    await repository.saveProvider(provider);
    final model = AiModelConfig(
      modelConfigId: 'cloud-audio-primary-text-model',
      displayName: 'Cloud multimodal primary model',
      taskKind: AiTaskKind.textReasoning,
      runtimeKind: AiRuntimeKind.cloud,
      modelIdentifier: 'provider-audio-model-id',
      providerId: provider.providerId,
      apiProtocolId: AiOpenAiResponsesAudioAdapter.protocolIdentifier,
      contextWindowTokens: null,
      maxOutputTokens: 256,
    );
    await repository.saveModelConfig(model);
    await repository.saveTaskSelection(
      AiTaskModelSelection(
        taskKind: AiTaskKind.textReasoning,
        selectionMode: AiTaskModelSelectionMode.explicit,
        modelConfigId: model.modelConfigId,
      ),
    );
    await consentRepository.saveForProvider(
      provider,
      allowUserText: true,
      allowSessionState: false,
      allowKnowledge: false,
      allowUserAudio: allowAudio,
    );
    return provider;
  }

  Map<String, Object?> completedResponse() => {
        'object': 'response',
        'status': 'completed',
        'output': [
          {
            'type': 'message',
            'role': 'assistant',
            'status': 'completed',
            'content': [
              {'type': 'output_text', 'text': 'runtime audio transcript'},
            ],
          },
        ],
        'usage': {
          'input_tokens': 13,
          'output_tokens': 8,
          'total_tokens': 21,
        },
      };

  test('primary Cloud multimodal model traverses Audio consent, Vault, Gateway and exact preflight',
      () async {
    await configureAudioTask(allowAudio: true);
    final paths = <String>[];
    final bodies = <Map<String, Object?>>[];
    final auth = <String?>[];
    final client = MockClient((request) async {
      paths.add(request.url.path);
      bodies.add(jsonDecode(request.body) as Map<String, Object?>);
      auth.add(request.headers['authorization']);
      if (request.url.path == '/v1/responses/input_tokens') {
        return http.Response(
          jsonEncode({
            'object': 'response.input_tokens',
            'input_tokens': 13,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(completedResponse()),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    final transport = AiHttpTransport(client: client);
    final runtime = await AiCloudAudioAppRuntime.create(
      accessCoordinator: accessCoordinator,
      repository: repository,
      consentRepository: consentRepository,
      credentialVault: vault,
      transport: transport,
    );

    final response = await runtime.dispatchAudio(
      AiCloudAudioRequest(audioBytes: _wave),
    );

    expect(response.content, 'runtime audio transcript');
    expect(paths, ['/v1/responses/input_tokens', '/v1/responses']);
    expect(bodies.first['model'], 'provider-audio-model-id');
    expect(bodies.first['input'], bodies.last['input']);
    expect(bodies.last['store'], isFalse);
    expect(bodies.last['max_output_tokens'], 256);
    final message = (bodies.first['input'] as List).single as Map;
    final part = ((message['content'] as List).single as Map);
    expect(part['type'], 'input_audio');
    expect((part['input_audio'] as Map)['format'], 'wav');
    expect((part['input_audio'] as Map)['data'], base64Encode(_wave));
    expect(auth, [
      'Bearer cloud-audio-runtime-secret',
      'Bearer cloud-audio-runtime-secret',
    ]);
    expect(
      credentialStorage.values.values,
      contains('cloud-audio-runtime-secret'),
    );

    runtime.dispose();
    client.close();
  });

  test('audio consent remains default-off and prevents Gateway HTTP calls',
      () async {
    await configureAudioTask(allowAudio: false);
    var networkCalls = 0;
    final client = MockClient((request) async {
      networkCalls++;
      return http.Response('unexpected request', 500);
    });
    final transport = AiHttpTransport(client: client);
    final runtime = await AiCloudAudioAppRuntime.create(
      accessCoordinator: accessCoordinator,
      repository: repository,
      consentRepository: consentRepository,
      credentialVault: vault,
      transport: transport,
    );

    await expectLater(
      runtime.dispatchAudio(AiCloudAudioRequest(audioBytes: _wave)),
      throwsA(isA<AiCloudAudioInvocationException>().having(
        (error) => error.code,
        'code',
        'AI_CLOUD_AUDIO_SCOPE_NOT_AUTHORIZED',
      )),
    );
    expect(networkCalls, 0);

    runtime.dispose();
    client.close();
  });

  test('revoking audio consent during token preflight blocks generation',
      () async {
    final provider = await configureAudioTask(allowAudio: true);
    final paths = <String>[];
    final client = MockClient((request) async {
      paths.add(request.url.path);
      if (request.url.path == '/v1/responses/input_tokens') {
        await consentRepository.saveForProvider(
          provider,
          allowUserText: true,
          allowSessionState: false,
          allowKnowledge: false,
          allowUserAudio: false,
        );
        return http.Response(
          jsonEncode({
            'object': 'response.input_tokens',
            'input_tokens': 13,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('generation must not be sent', 500);
    });
    final transport = AiHttpTransport(client: client);
    final runtime = await AiCloudAudioAppRuntime.create(
      accessCoordinator: accessCoordinator,
      repository: repository,
      consentRepository: consentRepository,
      credentialVault: vault,
      transport: transport,
    );

    await expectLater(
      runtime.dispatchAudio(AiCloudAudioRequest(audioBytes: _wave)),
      throwsA(isA<AiCloudAudioInvocationException>().having(
        (error) => error.code,
        'code',
        'AI_CLOUD_AUDIO_SCOPE_NOT_AUTHORIZED',
      )),
    );

    expect(paths, ['/v1/responses/input_tokens']);
    runtime.dispose();
    client.close();
  });

  test('disabled AI preference rejects composition before Vault access',
      () async {
    await configureAudioTask(allowAudio: true);
    final readsBefore = credentialStorage.readCount;
    aiEnabled.value = false;
    await accessCoordinator.synchronize();
    final client = MockClient((request) async {
      fail('Cloud Audio must not reach HTTP when AI is disabled');
    });
    final transport = AiHttpTransport(client: client);

    await expectLater(
      AiCloudAudioAppRuntime.create(
        accessCoordinator: accessCoordinator,
        repository: repository,
        consentRepository: consentRepository,
        credentialVault: vault,
        transport: transport,
      ),
      throwsA(isA<AiCloudAudioAppRuntimeException>().having(
        (error) => error.code,
        'code',
        'AI_CLOUD_ACCESS_UNAVAILABLE',
      )),
    );

    expect(credentialStorage.readCount, readsBefore);
    transport.close();
    client.close();
  });
}
