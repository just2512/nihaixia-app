import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nihaisha_app/data/ai_cloud_reasoning_consent_repository.dart';
import 'package:nihaisha_app/data/ai_model_config_repository.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/licensing/ai_model_access_platform.dart';
import 'package:nihaisha_app/models/ai_local_model_asset.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/models/reasoning_request.dart';
import 'package:nihaisha_app/services/ai_cloud_reasoning_app_runtime.dart';
import 'package:nihaisha_app/services/ai_cloud_reasoning_dispatcher.dart';
import 'package:nihaisha_app/services/ai_credential_vault.dart';
import 'package:nihaisha_app/services/ai_http_transport.dart';
import 'package:nihaisha_app/services/ai_openai_chat_completions_adapter.dart';
import 'package:nihaisha_app/services/ai_openai_responses_adapter.dart';
import 'package:nihaisha_app/services/ai_runtime_access_coordinator.dart';
import 'package:nihaisha_app/services/assistant_knowledge_context.dart';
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
  bool enabled = false;

  @override
  Future<void> setEnabled(bool value) async {
    enabled = value;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory databaseDirectory;
  late AiModelConfigRepository repository;
  late AiCloudReasoningConsentRepository consentRepository;
  late _MemoryCredentialStorage credentialStorage;
  late AiCredentialVault vault;
  late ValueNotifier<EntitlementSnapshot> entitlement;
  late ValueNotifier<bool> aiEnabled;
  late _FakeNativeAccessPlatform nativeAccess;
  late AiRuntimeAccessCoordinator accessCoordinator;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    databaseDirectory =
        await Directory.systemTemp.createTemp('cloud-text-app-runtime-');
    DatabaseHelper.configureTestDatabase(
      'cloud-text-app-runtime.db',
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

  Future<void> configureCloudText({
    required String protocolAdapterId,
    required String apiProtocolId,
    int? contextWindowTokens = 8192,
  }) async {
    final credentialRef =
        await vault.createCredential('runtime-test-provider-secret');
    final provider = AiProviderConfig(
      providerId: 'provider-cloud-text',
      displayName: 'Runtime test Provider',
      protocolAdapterId: protocolAdapterId,
      baseUrl: 'https://api.example.test/v1',
      credentialRef: credentialRef,
    );
    await repository.saveProvider(provider);
    await repository.saveModelConfig(
      AiModelConfig(
        modelConfigId: 'cloud-text-runtime-model',
        displayName: 'Cloud text runtime model',
        taskKind: AiTaskKind.textReasoning,
        runtimeKind: AiRuntimeKind.cloud,
        modelIdentifier: 'provider-model-id',
        providerId: provider.providerId,
        apiProtocolId: apiProtocolId,
        contextWindowTokens: contextWindowTokens,
        maxOutputTokens: 512,
      ),
    );
    await repository.saveTaskSelection(
      AiTaskModelSelection(
        taskKind: AiTaskKind.textReasoning,
        selectionMode: AiTaskModelSelectionMode.explicit,
        modelConfigId: 'cloud-text-runtime-model',
      ),
    );
    await consentRepository.saveForProvider(
      provider,
      allowUserText: true,
      allowSessionState: false,
      allowKnowledge: true,
    );
  }

  ReasoningRequest request() => ReasoningRequest(
        requestId: 'cloud-request-1',
        sessionId: 1,
        userText: '请解释本轮资料。',
        mode: 'learning',
        responseSchemaVersion: 1,
      );

  AssistantKnowledgeContextResult knowledge() =>
      const AssistantKnowledgeContextResult(text: '');

  test(
    'explicit Responses selection performs exact input-token preflight before generation',
    () async {
      await configureCloudText(
        protocolAdapterId: AiOpenAiResponsesAdapter.adapterIdentifier,
        apiProtocolId: AiOpenAiResponsesAdapter.protocolIdentifier,
      );
      final paths = <String>[];
      final requestBodies = <Map<String, Object?>>[];
      final client = MockClient((request) async {
        paths.add(request.url.path);
        requestBodies.add(
          jsonDecode(request.body) as Map<String, Object?>,
        );
        if (request.url.path == '/v1/responses/input_tokens') {
          return http.Response(
            jsonEncode({
              'object': 'response.input_tokens',
              'input_tokens': 128,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/v1/responses') {
          final answer = jsonEncode({
            'schemaVersion': 1,
            'requestId': 'cloud-request-1',
            'responseKind': 'ANSWER',
            'status': 'COMPLETED',
            'segments': ['供应商返回的文本解释。'],
            'referencedEvidenceIds': <String>[],
            'unknowns': <String>[],
            'conflicts': <String>[],
            'omittedEvidenceIds': <String>[],
          });
          return http.Response(
            jsonEncode({
              'object': 'response',
              'status': 'completed',
              'output': [
                {
                  'type': 'message',
                  'role': 'assistant',
                  'status': 'completed',
                  'content': [
                    {'type': 'output_text', 'text': answer},
                  ],
                },
              ],
              'usage': {
                'input_tokens': 128,
                'output_tokens': 16,
                'total_tokens': 144,
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('unexpected endpoint', 404);
      });
      final transport = AiHttpTransport(client: client);
      final runtime = await AiCloudReasoningAppRuntime.createIfCloudConfigured(
        accessCoordinator: accessCoordinator,
        repository: repository,
        consentRepository: consentRepository,
        credentialVault: vault,
        transport: transport,
      );

      expect(runtime, isNotNull);
      final result = await runtime!.dispatchText(
        reasoningRequest: request(),
        knowledge: knowledge(),
        roleContext: '当前角色：学习助手。',
        sessionState: null,
      );

      expect(result.isUsable, isTrue);
      expect(result.decoded.response?.segments, ['供应商返回的文本解释。']);
      expect(paths, [
        '/v1/responses/input_tokens',
        '/v1/responses',
      ]);
      expect(requestBodies.first['model'], 'provider-model-id');
      expect(requestBodies.first['input'], isA<List<Object?>>());
      expect(
        requestBodies.first['input'],
        equals(requestBodies.last['input']),
        reason: '计数端点必须接收与生成请求相同的输入内容。',
      );
      expect(requestBodies.last['store'], isFalse);
      expect(credentialStorage.values.values, contains('runtime-test-provider-secret'));
      runtime.dispose();
      client.close();
    },
  );

  test(
    'Responses selection dispatches after exact preflight when context window is unset',
    () async {
      await configureCloudText(
        protocolAdapterId: AiOpenAiResponsesAdapter.adapterIdentifier,
        apiProtocolId: AiOpenAiResponsesAdapter.protocolIdentifier,
        contextWindowTokens: null,
      );
      final paths = <String>[];
      final client = MockClient((request) async {
        paths.add(request.url.path);
        if (request.url.path == '/v1/responses/input_tokens') {
          return http.Response(
            jsonEncode({
              'object': 'response.input_tokens',
              'input_tokens': 128,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/v1/responses') {
          final answer = jsonEncode({
            'schemaVersion': 1,
            'requestId': 'cloud-request-1',
            'responseKind': 'ANSWER',
            'status': 'COMPLETED',
            'segments': ['未配置上下文窗口时的文本解释。'],
            'referencedEvidenceIds': <String>[],
            'unknowns': <String>[],
            'conflicts': <String>[],
            'omittedEvidenceIds': <String>[],
          });
          return http.Response(
            jsonEncode({
              'object': 'response',
              'status': 'completed',
              'output': [
                {
                  'type': 'message',
                  'role': 'assistant',
                  'status': 'completed',
                  'content': [
                    {'type': 'output_text', 'text': answer},
                  ],
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('unexpected endpoint', 404);
      });
      final transport = AiHttpTransport(client: client);
      final runtime = await AiCloudReasoningAppRuntime.createIfCloudConfigured(
        accessCoordinator: accessCoordinator,
        repository: repository,
        consentRepository: consentRepository,
        credentialVault: vault,
        transport: transport,
      );

      expect(runtime, isNotNull);
      final result = await runtime!.dispatchText(
        reasoningRequest: request(),
        knowledge: knowledge(),
        roleContext: '当前角色：学习助手。',
        sessionState: null,
      );

      expect(result.isUsable, isTrue);
      expect(result.decoded.response?.segments, ['未配置上下文窗口时的文本解释。']);
      expect(paths, ['/v1/responses/input_tokens', '/v1/responses']);
      runtime.dispose();
      client.close();
    },
  );

  test(
    'revoking the granted Knowledge scope after token preflight blocks generation',
    () async {
      await configureCloudText(
        protocolAdapterId: AiOpenAiResponsesAdapter.adapterIdentifier,
        apiProtocolId: AiOpenAiResponsesAdapter.protocolIdentifier,
      );
      final provider = (await repository.getProvider('provider-cloud-text'))!;
      final paths = <String>[];
      final client = MockClient((request) async {
        paths.add(request.url.path);
        if (request.url.path == '/v1/responses/input_tokens') {
          // Narrow the persisted grant while exact token counting is in flight.
          await consentRepository.saveForProvider(
            provider,
            allowUserText: true,
            allowSessionState: false,
            allowKnowledge: false,
          );
          return http.Response(
            jsonEncode({
              'object': 'response.input_tokens',
              'input_tokens': 128,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('generation must not be sent', 500);
      });
      final transport = AiHttpTransport(client: client);
      final runtime = await AiCloudReasoningAppRuntime.createIfCloudConfigured(
        accessCoordinator: accessCoordinator,
        repository: repository,
        consentRepository: consentRepository,
        credentialVault: vault,
        transport: transport,
      );

      expect(runtime, isNotNull);
      await expectLater(
        runtime!.dispatchText(
          reasoningRequest: request(),
          knowledge: const AssistantKnowledgeContextResult(
            text: '本轮已授权的学习资料正文',
          ),
          roleContext: '当前角色：学习助手。',
          sessionState: null,
        ),
        throwsA(
          isA<AiCloudReasoningDispatchException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_KNOWLEDGE_SCOPE_NOT_AUTHORIZED',
          ),
        ),
      );
      expect(paths, ['/v1/responses/input_tokens']);
      runtime.dispose();
      client.close();
    },
  );

  test(
    'Chat Completions without matching preflight remains TOKEN_BUDGET_UNKNOWN',
    () async {
      await configureCloudText(
        protocolAdapterId:
            AiOpenAiChatCompletionsAdapter.adapterIdentifier,
        apiProtocolId: AiOpenAiChatCompletionsAdapter.protocolIdentifier,
      );
      var networkCalls = 0;
      final client = MockClient((request) async {
        networkCalls++;
        return http.Response('unexpected dispatch', 500);
      });
      final transport = AiHttpTransport(client: client);
      final runtime = await AiCloudReasoningAppRuntime.createIfCloudConfigured(
        accessCoordinator: accessCoordinator,
        repository: repository,
        consentRepository: consentRepository,
        credentialVault: vault,
        transport: transport,
      );

      expect(runtime, isNotNull);
      await expectLater(
        runtime!.dispatchText(
          reasoningRequest: request(),
          knowledge: knowledge(),
          roleContext: '当前角色：学习助手。',
          sessionState: null,
        ),
        throwsA(
          isA<AiCloudReasoningDispatchException>().having(
            (error) => error.code,
            'code',
            'TOKEN_BUDGET_UNKNOWN',
          ),
        ),
      );
      expect(networkCalls, 0);
      runtime.dispose();
      client.close();
    },
  );

  test('disabled AI blocks composition before Credential Vault reads', () async {
    await configureCloudText(
      protocolAdapterId: AiOpenAiResponsesAdapter.adapterIdentifier,
      apiProtocolId: AiOpenAiResponsesAdapter.protocolIdentifier,
    );
    final vaultReadsBeforeDisable = credentialStorage.readCount;
    aiEnabled.value = false;
    await accessCoordinator.synchronize();

    await expectLater(
      AiCloudReasoningAppRuntime.createIfCloudConfigured(
        accessCoordinator: accessCoordinator,
        repository: repository,
        consentRepository: consentRepository,
        credentialVault: vault,
      ),
      throwsA(
        isA<AiCloudReasoningAppRuntimeException>().having(
          (error) => error.code,
          'code',
          'AI_CLOUD_ACCESS_UNAVAILABLE',
        ),
      ),
    );
    expect(credentialStorage.readCount, vaultReadsBeforeDisable);
  });

  test('no configured text task returns null and opens no HTTP transport', () async {
    final runtime = await AiCloudReasoningAppRuntime.createIfCloudConfigured(
      accessCoordinator: accessCoordinator,
      repository: repository,
      consentRepository: consentRepository,
      credentialVault: vault,
    );
    expect(runtime, isNull);
    expect(credentialStorage.readCount, 0);
  });

  test('explicit Local text selection never creates a Cloud runtime or reads credentials', () async {
    const localAssetSha = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
    await repository.saveLocalAsset(
      AiLocalModelAsset(
        localAssetId: 'local-text-asset',
        modelIdentifier: 'local-model-id',
        taskKind: AiTaskKind.textReasoning,
        assetSource: 'legacy_native',
        runtimeAdapterId: 'litert-lm',
        modelFormat: 'litertlm',
        privateRelativePath: 'ai_models/local-text-asset.litertlm',
        byteLength: 1,
        sha256: localAssetSha,
        manifestJson: '{}',
        installStatus: 'installed',
        modelRevision: '1',
        contextWindowTokens: 8192,
        maxOutputTokens: 512,
      ),
    );
    await repository.saveModelConfig(
      AiModelConfig(
        modelConfigId: 'local-text-runtime-model',
        displayName: 'Local text runtime model',
        taskKind: AiTaskKind.textReasoning,
        runtimeKind: AiRuntimeKind.local,
        modelIdentifier: 'local-model-id',
        localAssetId: 'local-text-asset',
        modelRevision: '1',
        modelFingerprint: localAssetSha,
        contextWindowTokens: 8192,
        maxOutputTokens: 512,
      ),
    );
    await repository.saveTaskSelection(
      AiTaskModelSelection(
        taskKind: AiTaskKind.textReasoning,
        selectionMode: AiTaskModelSelectionMode.explicit,
        modelConfigId: 'local-text-runtime-model',
      ),
    );
    final credentialReadsBefore = credentialStorage.readCount;
    var networkCalls = 0;
    final client = MockClient((request) async {
      networkCalls++;
      return http.Response('unexpected Cloud dispatch', 500);
    });
    final transport = AiHttpTransport(client: client);

    final runtime = await AiCloudReasoningAppRuntime.createIfCloudConfigured(
      accessCoordinator: accessCoordinator,
      repository: repository,
      consentRepository: consentRepository,
      credentialVault: vault,
      transport: transport,
    );

    expect(runtime, isNull);
    expect(credentialStorage.readCount, credentialReadsBefore);
    expect(networkCalls, 0);
    client.close();
  });
}
