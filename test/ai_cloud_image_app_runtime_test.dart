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
import 'package:nihaisha_app/models/ai_cloud_image_request.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_cloud_image_app_runtime.dart';
import 'package:nihaisha_app/services/ai_cloud_image_invocation_service.dart';
import 'package:nihaisha_app/services/ai_credential_vault.dart';
import 'package:nihaisha_app/services/ai_http_transport.dart';
import 'package:nihaisha_app/services/ai_openai_responses_image_adapter.dart';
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
  });

  late Directory databaseDirectory;
  late AiModelConfigRepository repository;
  late AiCloudReasoningConsentRepository consentRepository;
  late _MemoryCredentialStorage credentialStorage;
  late AiCredentialVault vault;
  late ValueNotifier<EntitlementSnapshot> entitlement;
  late ValueNotifier<bool> aiEnabled;
  late _FakeNativeAccessPlatform nativeAccess;
  late AiRuntimeAccessCoordinator accessCoordinator;

  setUp(() async {
    databaseDirectory =
        await Directory.systemTemp.createTemp('cloud-image-app-runtime-');
    DatabaseHelper.configureTestDatabase(
      'cloud-image-app-runtime.db',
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
    nativeAccess = _FakeNativeAccessPlatform();
    accessCoordinator = AiRuntimeAccessCoordinator(
      entitlementListenable: entitlement,
      readEntitlement: () => entitlement.value,
      settingsListenable: aiEnabled,
      readAiEnabled: () => aiEnabled.value,
      nativeAccessPlatform: nativeAccess,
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

  Future<AiProviderConfig> configureImageTask({
    required bool allowImage,
    required bool legacyImageSelection,
    int? contextWindow = 32768,
  }) async {
    final credentialRef =
        await vault.createCredential('cloud-image-runtime-secret');
    final provider = AiProviderConfig(
      providerId: 'provider-cloud-image',
      displayName: 'Cloud image runtime Provider',
      protocolAdapterId: AiOpenAiResponsesImageAdapter.adapterIdentifier,
      baseUrl: 'https://api.example.test/v1',
      credentialRef: credentialRef,
    );
    await repository.saveProvider(provider);

    final selectedModel = AiModelConfig(
      modelConfigId: 'cloud-image-primary-text-model',
      displayName: 'Cloud multimodal primary model',
      taskKind: AiTaskKind.textReasoning,
      runtimeKind: AiRuntimeKind.cloud,
      modelIdentifier: 'provider-image-model-id',
      providerId: provider.providerId,
      apiProtocolId: AiOpenAiResponsesImageAdapter.protocolIdentifier,
      contextWindowTokens: contextWindow,
      maxOutputTokens: 1024,
    );
    await repository.saveModelConfig(selectedModel);

    await repository.saveTaskSelection(
      AiTaskModelSelection(
        taskKind: AiTaskKind.textReasoning,
        selectionMode: AiTaskModelSelectionMode.explicit,
        modelConfigId: selectedModel.modelConfigId,
      ),
    );
    if (legacyImageSelection) {
      final legacyImageModel = AiModelConfig(
        modelConfigId: 'cloud-image-legacy-per-task-model',
        displayName: 'Legacy Cloud image model',
        taskKind: AiTaskKind.imageUnderstanding,
        runtimeKind: AiRuntimeKind.cloud,
        modelIdentifier: 'legacy-image-model-id',
        providerId: provider.providerId,
        apiProtocolId: AiOpenAiResponsesImageAdapter.protocolIdentifier,
        contextWindowTokens: contextWindow,
        maxOutputTokens: 1024,
      );
      await repository.saveModelConfig(legacyImageModel);
      await repository.saveTaskSelection(
        AiTaskModelSelection(
          taskKind: AiTaskKind.imageUnderstanding,
          selectionMode: AiTaskModelSelectionMode.explicit,
          modelConfigId: legacyImageModel.modelConfigId,
        ),
      );
    }
    await consentRepository.saveForProvider(
      provider,
      allowUserText: true,
      allowSessionState: false,
      allowKnowledge: false,
      allowUserImage: allowImage,
    );
    return provider;
  }

  AiCloudImageRequest imageRequest() => AiCloudImageRequest(
        prompt: 'Describe only the visible contents.',
        imageBytes: const [0xff, 0xd8, 0xff, 0x01],
        mimeType: 'image/jpeg',
      );

  Map<String, Object?> completedImageResponse() => {
        'object': 'response',
        'status': 'completed',
        'output': [
          {
            'type': 'message',
            'role': 'assistant',
            'status': 'completed',
            'content': [
              {'type': 'output_text', 'text': 'visible image description'},
            ],
          },
        ],
        'usage': {
          'input_tokens': 37,
          'output_tokens': 9,
          'total_tokens': 46,
        },
      };

  test('AI preference disabled rejects composition before Vault read', () async {
    await configureImageTask(allowImage: true, legacyImageSelection: false);
    final credentialReadsBefore = credentialStorage.readCount;
    aiEnabled.value = false;
    await accessCoordinator.synchronize();

    var networkCalls = 0;
    final client = MockClient((request) async {
      networkCalls++;
      return http.Response('unexpected network call', 500);
    });
    final transport = AiHttpTransport(client: client);

    await expectLater(
      AiCloudImageAppRuntime.create(
        accessCoordinator: accessCoordinator,
        repository: repository,
        consentRepository: consentRepository,
        credentialVault: vault,
        transport: transport,
      ),
      throwsA(
        isA<AiCloudImageAppRuntimeException>().having(
          (error) => error.code,
          'code',
          'AI_CLOUD_ACCESS_UNAVAILABLE',
        ),
      ),
    );

    expect(credentialStorage.readCount, credentialReadsBefore);
    expect(networkCalls, 0);
    client.close();
  });

  test('missing ai_access rejects Cloud image runtime', () async {
    entitlement.value = EntitlementSnapshot(
      status: EntitlementServiceStatus.active,
      aiAccess: false,
    );
    await accessCoordinator.synchronize();

    await expectLater(
      AiCloudImageAppRuntime.create(
        accessCoordinator: accessCoordinator,
        repository: repository,
        consentRepository: consentRepository,
        credentialVault: vault,
      ),
      throwsA(
        isA<AiCloudImageAppRuntimeException>().having(
          (error) => error.code,
          'code',
          'AI_CLOUD_ACCESS_UNAVAILABLE',
        ),
      ),
    );
    expect(credentialStorage.readCount, 0);
  });

  test('one primary Cloud multimodal model composes image through exact preflight and Gateway',
      () async {
    await configureImageTask(allowImage: true, legacyImageSelection: false);
    final paths = <String>[];
    final bodies = <Map<String, Object?>>[];
    final authorizationHeaders = <String?>[];
    final client = MockClient((request) async {
      paths.add(request.url.path);
      authorizationHeaders.add(request.headers['authorization']);
      bodies.add(jsonDecode(request.body) as Map<String, Object?>);
      if (request.url.path == '/v1/responses/input_tokens') {
        return http.Response(
          jsonEncode({
            'object': 'response.input_tokens',
            'input_tokens': 37,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (request.url.path == '/v1/responses') {
        return http.Response(
          jsonEncode(completedImageResponse()),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('unexpected endpoint', 404);
    });
    final transport = AiHttpTransport(client: client);
    final runtime = await AiCloudImageAppRuntime.create(
      accessCoordinator: accessCoordinator,
      repository: repository,
      consentRepository: consentRepository,
      credentialVault: vault,
      transport: transport,
    );

    final response = await runtime.dispatchImage(imageRequest());

    expect(response.content, 'visible image description');
    expect(paths, [
      '/v1/responses/input_tokens',
      '/v1/responses',
    ]);
    expect(bodies.first['model'], 'provider-image-model-id');
    expect(bodies.first['input'], bodies.last['input']);
    expect(bodies.last['store'], isFalse);
    final message = (bodies.first['input'] as List).single as Map;
    final parts = message['content'] as List;
    expect(parts.first['type'], 'input_text');
    expect(parts.first['text'], 'Describe only the visible contents.');
    expect(parts.last['type'], 'input_image');
    expect(
      parts.last['image_url'],
      'data:image/jpeg;base64,' +
          base64Encode(const [0xff, 0xd8, 0xff, 0x01]),
    );
    expect(authorizationHeaders, [
      'Bearer cloud-image-runtime-secret',
      'Bearer cloud-image-runtime-secret',
    ]);
    expect(
      credentialStorage.values.values,
      contains('cloud-image-runtime-secret'),
    );

    runtime.dispose();
    client.close();
  });

  test('image inherits the single primary Cloud Provider and model', () async {
    await configureImageTask(allowImage: true, legacyImageSelection: true);
    final paths = <String>[];
    final bodies = <Map<String, Object?>>[];
    final client = MockClient((request) async {
      paths.add(request.url.path);
      bodies.add(jsonDecode(request.body) as Map<String, Object?>);
      if (request.url.path == '/v1/responses/input_tokens') {
        return http.Response(
          jsonEncode({
            'object': 'response.input_tokens',
            'input_tokens': 41,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(completedImageResponse()),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    final transport = AiHttpTransport(client: client);
    final runtime = await AiCloudImageAppRuntime.create(
      accessCoordinator: accessCoordinator,
      repository: repository,
      consentRepository: consentRepository,
      credentialVault: vault,
      transport: transport,
    );

    final response = await runtime.dispatchImage(imageRequest());

    expect(response.content, 'visible image description');
    expect(paths, ['/v1/responses/input_tokens', '/v1/responses']);
    expect(bodies.first['model'], 'provider-image-model-id');
    expect(bodies.first['input'], bodies.last['input']);

    runtime.dispose();
    client.close();
  });

  test(
    'dispatches Cloud image after exact preflight when context window is unset',
    () async {
      await configureImageTask(
        allowImage: true,
        legacyImageSelection: false,
        contextWindow: null,
      );
      final paths = <String>[];
      final client = MockClient((request) async {
        paths.add(request.url.path);
        if (request.url.path == '/v1/responses/input_tokens') {
          return http.Response(
            jsonEncode({
              'object': 'response.input_tokens',
              'input_tokens': 37,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode(completedImageResponse()),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final transport = AiHttpTransport(client: client);
      final runtime = await AiCloudImageAppRuntime.create(
        accessCoordinator: accessCoordinator,
        repository: repository,
        consentRepository: consentRepository,
        credentialVault: vault,
        transport: transport,
      );

      final response = await runtime.dispatchImage(imageRequest());

      expect(response.content, 'visible image description');
      expect(paths, ['/v1/responses/input_tokens', '/v1/responses']);
      runtime.dispose();
      client.close();
    },
  );

  test(
    'revoking image consent after preflight blocks generation request',
    () async {
      final provider =
          await configureImageTask(allowImage: true, legacyImageSelection: false);
      final paths = <String>[];
      final client = MockClient((request) async {
        paths.add(request.url.path);
        if (request.url.path == '/v1/responses/input_tokens') {
          // Simulate the user revoking Provider image consent while the
          // token-count request is in flight.
          await consentRepository.revokeForProvider(provider.providerId);
          return http.Response(
            jsonEncode({
              'object': 'response.input_tokens',
              'input_tokens': 37,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('generation must not be sent', 500);
      });
      final transport = AiHttpTransport(client: client);
      final runtime = await AiCloudImageAppRuntime.create(
        accessCoordinator: accessCoordinator,
        repository: repository,
        consentRepository: consentRepository,
        credentialVault: vault,
        transport: transport,
      );

      await expectLater(
        runtime.dispatchImage(imageRequest()),
        throwsA(
          isA<AiCloudImageInvocationException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_IMAGE_SCOPE_NOT_AUTHORIZED',
          ),
        ),
      );

      expect(paths, ['/v1/responses/input_tokens']);
      runtime.dispose();
      client.close();
    },
  );

  test(
    'narrowing image scope after token preflight blocks generation request',
    () async {
      final provider =
          await configureImageTask(allowImage: true, legacyImageSelection: false);
      final paths = <String>[];
      final client = MockClient((request) async {
        paths.add(request.url.path);
        if (request.url.path == '/v1/responses/input_tokens') {
          // Keep user-text permission but revoke image permission while the
          // token-count request is in flight.
          await consentRepository.saveForProvider(
            provider,
            allowUserText: true,
            allowSessionState: false,
            allowKnowledge: false,
            allowUserImage: false,
          );
          return http.Response(
            jsonEncode({
              'object': 'response.input_tokens',
              'input_tokens': 37,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('generation must not be sent', 500);
      });
      final transport = AiHttpTransport(client: client);
      final runtime = await AiCloudImageAppRuntime.create(
        accessCoordinator: accessCoordinator,
        repository: repository,
        consentRepository: consentRepository,
        credentialVault: vault,
        transport: transport,
      );

      await expectLater(
        runtime.dispatchImage(imageRequest()),
        throwsA(
          isA<AiCloudImageInvocationException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_IMAGE_SCOPE_NOT_AUTHORIZED',
          ),
        ),
      );

      expect(paths, ['/v1/responses/input_tokens']);
      runtime.dispose();
      client.close();
    },
  );

  test('missing image scope blocks token preflight and generation', () async {
    await configureImageTask(allowImage: false, legacyImageSelection: false);
    var networkCalls = 0;
    final client = MockClient((request) async {
      networkCalls++;
      return http.Response(
        jsonEncode({
          'object': 'response.input_tokens',
          'input_tokens': 37,
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    final transport = AiHttpTransport(client: client);
    final runtime = await AiCloudImageAppRuntime.create(
      accessCoordinator: accessCoordinator,
      repository: repository,
      consentRepository: consentRepository,
      credentialVault: vault,
      transport: transport,
    );

    await expectLater(
      runtime.dispatchImage(imageRequest()),
      throwsA(
        isA<AiCloudImageInvocationException>().having(
          (error) => error.code,
          'code',
          'AI_CLOUD_IMAGE_SCOPE_NOT_AUTHORIZED',
        ),
      ),
    );

    expect(networkCalls, 0);
    runtime.dispose();
    client.close();
  });

  test(
    'AI master switch revoked during preflight blocks image generation',
    () async {
      await configureImageTask(allowImage: true, legacyImageSelection: false);
      final paths = <String>[];
      final client = MockClient((request) async {
        paths.add(request.url.path);
        if (request.url.path == '/v1/responses/input_tokens') {
          // The user disables AI while the token preflight is in flight.
          aiEnabled.value = false;
          await accessCoordinator.synchronize();
          return http.Response(
            jsonEncode({
              'object': 'response.input_tokens',
              'input_tokens': 37,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('generation must not be sent', 500);
      });
      final transport = AiHttpTransport(client: client);
      final runtime = await AiCloudImageAppRuntime.create(
        accessCoordinator: accessCoordinator,
        repository: repository,
        consentRepository: consentRepository,
        credentialVault: vault,
        transport: transport,
      );

      await expectLater(
        runtime.dispatchImage(imageRequest()),
        throwsA(
          isA<AiCloudImageInvocationException>().having(
            (error) => error.code,
            'code',
            'AI_DISABLED',
          ),
        ),
      );

      expect(paths, ['/v1/responses/input_tokens']);
      runtime.dispose();
      client.close();
    },
  );

  test(
    'ai_access revoked during preflight blocks image generation',
    () async {
      await configureImageTask(allowImage: true, legacyImageSelection: false);
      final paths = <String>[];
      final client = MockClient((request) async {
        paths.add(request.url.path);
        if (request.url.path == '/v1/responses/input_tokens') {
          // Simulate the verified entitlement being revoked during preflight.
          entitlement.value = EntitlementSnapshot(
            status: EntitlementServiceStatus.active,
            aiAccess: false,
          );
          await accessCoordinator.synchronize();
          return http.Response(
            jsonEncode({
              'object': 'response.input_tokens',
              'input_tokens': 37,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('generation must not be sent', 500);
      });
      final transport = AiHttpTransport(client: client);
      final runtime = await AiCloudImageAppRuntime.create(
        accessCoordinator: accessCoordinator,
        repository: repository,
        consentRepository: consentRepository,
        credentialVault: vault,
        transport: transport,
      );

      await expectLater(
        runtime.dispatchImage(imageRequest()),
        throwsA(
          isA<AiCloudImageInvocationException>().having(
            (error) => error.code,
            'code',
            'AI_ACCESS_DENIED',
          ),
        ),
      );

      expect(paths, ['/v1/responses/input_tokens']);
      runtime.dispose();
      client.close();
    },
  );

  test(
    'Provider endpoint changed during preflight blocks generation request',
    () async {
      final provider =
          await configureImageTask(allowImage: true, legacyImageSelection: false);
      final paths = <String>[];
      final client = MockClient((request) async {
        paths.add(request.url.path);
        if (request.url.path == '/v1/responses/input_tokens') {
          // Keep the Provider identity stable but change its persisted endpoint
          // while the token preflight is in flight.
          await repository.saveProvider(
            AiProviderConfig(
              providerId: provider.providerId,
              displayName: provider.displayName,
              protocolAdapterId: provider.protocolAdapterId,
              baseUrl: 'https://changed.example.test/v1',
              credentialRef: provider.credentialRef,
              enabled: provider.enabled,
              createdAt: provider.createdAt,
              updatedAt: provider.updatedAt.add(const Duration(seconds: 1)),
            ),
          );
          return http.Response(
            jsonEncode({
              'object': 'response.input_tokens',
              'input_tokens': 37,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('generation must not be sent', 500);
      });
      final transport = AiHttpTransport(client: client);
      final runtime = await AiCloudImageAppRuntime.create(
        accessCoordinator: accessCoordinator,
        repository: repository,
        consentRepository: consentRepository,
        credentialVault: vault,
        transport: transport,
      );

      await expectLater(
        runtime.dispatchImage(imageRequest()),
        throwsA(
          isA<AiCloudImageInvocationException>().having(
            (error) => error.code,
            'code',
            'AI_PROVIDER_SELECTION_CHANGED',
          ),
        ),
      );

      expect(paths, ['/v1/responses/input_tokens']);
      runtime.dispose();
      client.close();
    },
  );

  test(
    'network loss after dispatch preserves unknown-capable transport failure',
    () async {
      await configureImageTask(allowImage: true, legacyImageSelection: false);
      var networkCalls = 0;
      final client = MockClient((request) async {
        networkCalls++;
        throw const SocketException('connection lost');
      });
      final transport = AiHttpTransport(client: client);
      final runtime = await AiCloudImageAppRuntime.create(
        accessCoordinator: accessCoordinator,
        repository: repository,
        consentRepository: consentRepository,
        credentialVault: vault,
        transport: transport,
      );

      await expectLater(
        runtime.dispatchImage(imageRequest()),
        throwsA(
          isA<AiCloudImageDispatchAmbiguousException>()
              .having((error) => error.code, 'code', 'AI_HTTP_NETWORK_FAILED'),
        ),
      );

      expect(networkCalls, 1);
      runtime.dispose();
      client.close();
    },
  );
}
