import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/data/ai_model_config_repository.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/licensing/ai_model_access_platform.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_credential_vault.dart';
import 'package:nihaisha_app/services/ai_model_gateway.dart';
import 'package:nihaisha_app/services/ai_runtime_access_coordinator.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';
import 'package:nihaisha_app/services/ai_token_budget_policy.dart';
import 'package:nihaisha_app/services/entitlement_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MemoryCredentialStorage implements AiCredentialVaultStorage {
  final Map<String, String> values = <String, String>{};

  @override
  Future<String?> read({required String key}) async => values[key];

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
  @override
  Future<void> setEnabled(bool value) async {}
}

class _RecordingProviderAdapter implements AiModelTaskAdapter {
  int calls = 0;

  @override
  String get adapterId => 'test-audio-adapter';

  @override
  String get protocolId => 'test-audio-v1';

  @override
  Set<AiTaskKind> get supportedTasks => const {
        AiTaskKind.audioUnderstanding,
        AiTaskKind.textReasoning,
      };

  @override
  Future<Object?> invoke({
    required AiResolvedTaskModel model,
    required Object request,
    String? credential,
  }) async {
    calls++;
    return 'unexpected-provider-dispatch';
  }
}

class _ProviderEstimateEvidence implements AiTokenBudgetEvidenceProvider {
  _ProviderEstimateEvidence({this.promptTokens = 12});

  final int? promptTokens;

  @override
  Future<AiTokenBudgetPreflight> preflight({
    required AiResolvedTaskModel model,
    required Object request,
    String? credential,
  }) async {
    final config = model.modelConfig;
    final provider = model.provider;
    if (config == null || provider == null) {
      return const AiTokenBudgetPreflight.unknown();
    }
    return AiTokenBudgetPreflight(
      evidence: AiTokenCountEvidence(
        source: AiTokenCountSource.providerEstimate,
        modelConfigId: config.modelConfigId,
        modelIdentifier: config.modelIdentifier,
        providerId: provider.providerId,
        promptTokens: promptTokens,
      ),
      protocolOverheadTokens: 8,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
  });

  late Directory databaseDirectory;
  late AiModelConfigRepository repository;
  late AiCredentialVault vault;
  late ValueNotifier<EntitlementSnapshot> entitlement;
  late ValueNotifier<bool> aiEnabled;
  late AiRuntimeAccessCoordinator accessCoordinator;
  late AiTaskModelResolver resolver;
  late _RecordingProviderAdapter adapter;

  setUp(() async {
    databaseDirectory =
        await Directory.systemTemp.createTemp('ai-audio-estimate-gateway-');
    DatabaseHelper.configureTestDatabase(
      'ai-audio-estimate-gateway.db',
      factory: databaseFactoryFfi,
      directoryPath: databaseDirectory.path,
    );

    repository = AiModelConfigRepository();
    final storage = _MemoryCredentialStorage();
    vault = AiCredentialVault.forTesting(
      storage: storage,
      platform: TargetPlatform.windows,
    );
    final credentialRef =
        await vault.createCredential('audio-provider-test-secret');

    await repository.saveProvider(
      AiProviderConfig(
        providerId: 'audio-provider',
        displayName: 'Audio test provider',
        protocolAdapterId: 'test-audio-adapter',
        baseUrl: 'https://audio.example.test/v1',
        credentialRef: credentialRef,
      ),
    );
    await repository.saveModelConfig(
      AiModelConfig(
        modelConfigId: 'audio-model',
        displayName: 'Audio understanding model',
        taskKind: AiTaskKind.audioUnderstanding,
        runtimeKind: AiRuntimeKind.cloud,
        modelIdentifier: 'audio-understanding-test-model',
        providerId: 'audio-provider',
        apiProtocolId: 'test-audio-v1',
        contextWindowTokens: 32768,
        maxOutputTokens: 4096,
      ),
    );
    await repository.saveTaskSelection(
      AiTaskModelSelection(
        taskKind: AiTaskKind.audioUnderstanding,
        selectionMode: AiTaskModelSelectionMode.explicit,
        modelConfigId: 'audio-model',
      ),
    );
    await repository.saveModelConfig(
      AiModelConfig(
        modelConfigId: 'text-model',
        displayName: 'Text reasoning model',
        taskKind: AiTaskKind.textReasoning,
        runtimeKind: AiRuntimeKind.cloud,
        modelIdentifier: 'text-reasoning-test-model',
        providerId: 'audio-provider',
        apiProtocolId: 'test-audio-v1',
        contextWindowTokens: 32768,
        maxOutputTokens: 4096,
      ),
    );
    await repository.saveTaskSelection(
      AiTaskModelSelection(
        taskKind: AiTaskKind.textReasoning,
        selectionMode: AiTaskModelSelectionMode.explicit,
        modelConfigId: 'text-model',
      ),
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
    resolver = AiTaskModelResolver(
      repository: repository,
      credentialVault: vault,
    );
    adapter = _RecordingProviderAdapter();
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

  test(
    'Provider estimate cannot authorize audio understanding dispatch',
    () async {
      final gateway = AiModelGateway(
        accessCoordinator: accessCoordinator,
        taskModelResolver: resolver,
        credentialVault: vault,
        adapterRegistry: AiModelTaskAdapterRegistry([adapter]),
        tokenBudgetEvidenceProvider: _ProviderEstimateEvidence(),
      );

      await expectLater(
        gateway.invoke(
          taskKind: AiTaskKind.audioUnderstanding,
          request: 'test-only in-memory audio request',
        ),
        throwsA(
          isA<AiModelGatewayException>().having(
            (error) => error.code,
            'code',
            'TOKEN_BUDGET_UNKNOWN',
          ),
        ),
      );

      expect(adapter.calls, 0);
    },
  );

  test(
    'missing Provider estimate cannot authorize audio understanding dispatch',
    () async {
      final gateway = AiModelGateway(
        accessCoordinator: accessCoordinator,
        taskModelResolver: resolver,
        credentialVault: vault,
        adapterRegistry: AiModelTaskAdapterRegistry([adapter]),
        tokenBudgetEvidenceProvider:
            _ProviderEstimateEvidence(promptTokens: null),
      );

      await expectLater(
        gateway.invoke(
          taskKind: AiTaskKind.audioUnderstanding,
          request: 'test-only in-memory audio request without a token count',
        ),
        throwsA(
          isA<AiModelGatewayException>().having(
            (error) => error.code,
            'code',
            'TOKEN_BUDGET_UNKNOWN',
          ),
        ),
      );

      expect(adapter.calls, 0);
    },
  );

  test(
    'Provider estimate cannot authorize text reasoning dispatch',
    () async {
      final gateway = AiModelGateway(
        accessCoordinator: accessCoordinator,
        taskModelResolver: resolver,
        credentialVault: vault,
        adapterRegistry: AiModelTaskAdapterRegistry([adapter]),
        tokenBudgetEvidenceProvider: _ProviderEstimateEvidence(),
      );

      await expectLater(
        gateway.invoke(
          taskKind: AiTaskKind.textReasoning,
          request: 'test-only text reasoning request',
        ),
        throwsA(
          isA<AiModelGatewayException>().having(
            (error) => error.code,
            'code',
            'TOKEN_BUDGET_UNKNOWN',
          ),
        ),
      );

      expect(adapter.calls, 0);
    },
  );
}
