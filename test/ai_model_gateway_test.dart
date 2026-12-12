import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/data/ai_model_config_repository.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/licensing/ai_model_access_platform.dart';
import 'package:nihaisha_app/models/ai_local_model_asset.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_credential_vault.dart';
import 'package:nihaisha_app/services/ai_model_gateway.dart';
import 'package:nihaisha_app/services/ai_token_budget_policy.dart';
import 'package:nihaisha_app/services/ai_runtime_access_coordinator.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';
import 'package:nihaisha_app/services/entitlement_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MemoryCredentialStorage implements AiCredentialVaultStorage {
  final Map<String, String> values = {};
  int readCount = 0;
  int? blockReadNumber;
  Completer<void>? blockedRead;
  Completer<void>? releaseRead;

  @override
  Future<String?> read({required String key}) async {
    readCount++;
    if (readCount == blockReadNumber) {
      blockedRead?.complete();
      await releaseRead?.future;
    }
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
  final List<bool> requests = [];
  bool enabled = false;
  bool failEnable = false;
  bool failDisable = false;

  @override
  Future<void> setEnabled(bool value) async {
    requests.add(value);
    if (value ? failEnable : failDisable) {
      throw StateError('injected native acknowledgement failure');
    }
    enabled = value;
  }
}

class _RecordingAdapter implements AiModelTaskAdapter {
  final String response = 'adapter-result';
  int calls = 0;
  Object? lastRequest;
  String? lastCredential;
  AiResolvedTaskModel? lastModel;

  @override
  String get adapterId => 'provider-chat-v1';

  @override
  String get protocolId => 'chat-completions-v1';

  @override
  Set<AiTaskKind> get supportedTasks =>
      const {AiTaskKind.textReasoning};

  @override
  Future<Object?> invoke({
    required AiResolvedTaskModel model,
    required Object request,
    String? credential,
  }) async {
    calls++;
    lastRequest = request;
    lastCredential = credential;
    lastModel = model;
    return response;
  }
}

class _RecordingAudioAdapter extends _RecordingAdapter {
  @override
  Set<AiTaskKind> get supportedTasks =>
      const {AiTaskKind.audioUnderstanding};
}

class _SanitizedPreflightFailure implements AiTokenBudgetPreflightFailure {
  const _SanitizedPreflightFailure(this.code);
  @override
  final String code;
}

class _FailingAiTokenBudgetEvidenceProvider
    implements AiTokenBudgetEvidenceProvider {
  const _FailingAiTokenBudgetEvidenceProvider({this.error});

  final Object? error;

  @override
  Future<AiTokenBudgetPreflight> preflight({
    required AiResolvedTaskModel model,
    required Object request,
    String? credential,
  }) async {
    throw error ?? StateError('sensitive provider response body');
  }
}

class _TestAiTokenBudgetEvidenceProvider
    implements AiTokenBudgetEvidenceProvider {
  const _TestAiTokenBudgetEvidenceProvider({
    this.promptTokens = 1,
    this.protocolOverheadTokens = 8,
    this.includeEvidence = true,
    this.beforeReturn,
  });

  final int? promptTokens;
  final int? protocolOverheadTokens;
  final bool includeEvidence;
  final Future<void> Function()? beforeReturn;

  @override
  Future<AiTokenBudgetPreflight> preflight({
    required AiResolvedTaskModel model,
    required Object request,
    String? credential,
  }) async {
    if (beforeReturn != null) await beforeReturn!();
    final config = model.modelConfig;
    if (!includeEvidence || config == null) {
      return AiTokenBudgetPreflight(
        evidence: null,
        protocolOverheadTokens: protocolOverheadTokens,
      );
    }
    final AiTokenCountEvidence evidence;
    if (config.runtimeKind == AiRuntimeKind.cloud) {
      evidence = AiTokenCountEvidence(
        source: AiTokenCountSource.providerPreflight,
        modelConfigId: config.modelConfigId,
        modelIdentifier: config.modelIdentifier,
        providerId: model.provider?.providerId,
        promptTokens: promptTokens,
      );
    } else {
      evidence = AiTokenCountEvidence(
        source: AiTokenCountSource.localRuntime,
        modelConfigId: config.modelConfigId,
        modelIdentifier: config.modelIdentifier,
        localAssetId: model.localAsset?.localAssetId,
        modelFingerprint: config.modelFingerprint,
        promptTokens: promptTokens,
      );
    }
    return AiTokenBudgetPreflight(
      evidence: evidence,
      protocolOverheadTokens: protocolOverheadTokens,
    );
  }
}

void main() {
  late Directory directory;
  late AiModelConfigRepository repository;
  late _MemoryCredentialStorage storage;
  late AiCredentialVault vault;
  late ValueNotifier<EntitlementSnapshot> entitlement;
  late ValueNotifier<bool> settings;
  late _FakeNativeAccessPlatform nativeAccess;
  late AiRuntimeAccessCoordinator coordinator;
  late AiTaskModelResolver resolver;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
  });

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('ai-model-gateway-');
    DatabaseHelper.configureTestDatabase(
      'ai-model-gateway.db',
      factory: databaseFactoryFfi,
      directoryPath: directory.path,
    );
    repository = AiModelConfigRepository();
    storage = _MemoryCredentialStorage();
    vault = AiCredentialVault.forTesting(
      storage: storage,
      platform: TargetPlatform.windows,
    );
    resolver = AiTaskModelResolver(
      repository: repository,
      credentialVault: vault,
    );
    entitlement = ValueNotifier<EntitlementSnapshot>(
      EntitlementSnapshot(
        status: EntitlementServiceStatus.active,
        aiAccess: true,
      ),
    );
    settings = ValueNotifier<bool>(true);
    nativeAccess = _FakeNativeAccessPlatform();
    coordinator = AiRuntimeAccessCoordinator(
      entitlementListenable: entitlement,
      readEntitlement: () => entitlement.value,
      settingsListenable: settings,
      readAiEnabled: () => settings.value,
      nativeAccessPlatform: nativeAccess,
      refreshEntitlement: () async {},
    );
    await coordinator.initialize();
  });

  tearDown(() async {
    coordinator.dispose();
    entitlement.dispose();
    settings.dispose();
    await DatabaseHelper.closeTestDatabase();
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  });

  Future<String> saveCloudTextConfiguration() async {
    final credentialRef = await vault.createCredential('transient-provider-secret');
    await repository.saveProvider(
      AiProviderConfig(
        providerId: 'provider-1',
        displayName: 'Provider',
        protocolAdapterId: 'provider-chat-v1',
        baseUrl: 'https://api.example.test/v1',
        credentialRef: credentialRef,
      ),
    );
    await repository.saveModelConfig(
      AiModelConfig(
        modelConfigId: 'cloud-text-1',
        displayName: 'Cloud text',
        taskKind: AiTaskKind.textReasoning,
        runtimeKind: AiRuntimeKind.cloud,
        modelIdentifier: 'chat-model-id',
        providerId: 'provider-1',
        apiProtocolId: 'chat-completions-v1',
        contextWindowTokens: 32768,
        maxOutputTokens: 4096,
      ),
    );
    await repository.saveTaskSelection(
      AiTaskModelSelection(
        taskKind: AiTaskKind.textReasoning,
        selectionMode: AiTaskModelSelectionMode.explicit,
        modelConfigId: 'cloud-text-1',
      ),
    );
    return credentialRef;
  }

  Future<String> saveCloudAudioConfiguration() async {
    final credentialRef = await vault.createCredential('transient-audio-provider-secret');
    await repository.saveProvider(
      AiProviderConfig(
        providerId: 'provider-1',
        displayName: 'Provider',
        protocolAdapterId: 'provider-chat-v1',
        baseUrl: 'https://api.example.test/v1',
        credentialRef: credentialRef,
      ),
    );
    await repository.saveModelConfig(
      AiModelConfig(
        modelConfigId: 'cloud-audio-1',
        displayName: 'Cloud multimodal primary model',
        taskKind: AiTaskKind.textReasoning,
        runtimeKind: AiRuntimeKind.cloud,
        modelIdentifier: 'audio-model-id',
        providerId: 'provider-1',
        apiProtocolId: 'chat-completions-v1',
        contextWindowTokens: 32768,
        maxOutputTokens: 4096,
      ),
    );
    await repository.saveTaskSelection(
      AiTaskModelSelection(
        taskKind: AiTaskKind.textReasoning,
        selectionMode: AiTaskModelSelectionMode.explicit,
        modelConfigId: 'cloud-audio-1',
      ),
    );
    return credentialRef;
  }

  Future<void> saveLegacyNativeTextConfiguration() async {
    final asset = AiLocalModelAsset(
      localAssetId: 'legacy-native-text-1',
      modelIdentifier: 'legacy-e4b-model',
      taskKind: AiTaskKind.textReasoning,
      assetSource: 'legacy_native',
      runtimeAdapterId: 'native-e4b-adapter',
      modelFormat: 'litertlm-chat-v1',
      privateRelativePath: 'ai_models/gemma-4-E4B-it.litertlm',
      byteLength: 1024,
      sha256: List.filled(64, 'a').join(),
      manifestJson: '{"schema":1}',
      installStatus: 'installed',
      modelRevision: 'e4b-revision-1',
      tokenizerId: 'e4b-tokenizer',
      tokenizerRevision: 'e4b-tokenizer-rev-1',
      contextWindowTokens: 4096,
      maxOutputTokens: 1024,
    );
    await repository.saveLocalAsset(asset);
    await repository.saveModelConfig(
      AiModelConfig(
        modelConfigId: 'legacy-native-text-config-1',
        displayName: 'Legacy Native E4B',
        taskKind: AiTaskKind.textReasoning,
        runtimeKind: AiRuntimeKind.local,
        modelIdentifier: asset.modelIdentifier,
        localAssetId: asset.localAssetId,
        modelRevision: asset.modelRevision,
        modelFingerprint: asset.sha256,
        tokenizerId: asset.tokenizerId,
        tokenizerRevision: asset.tokenizerRevision,
        contextWindowTokens: asset.contextWindowTokens,
        maxOutputTokens: asset.maxOutputTokens,
      ),
    );
    await repository.saveTaskSelection(
      AiTaskModelSelection(
        taskKind: AiTaskKind.textReasoning,
        selectionMode: AiTaskModelSelectionMode.explicit,
        modelConfigId: 'legacy-native-text-config-1',
      ),
    );
  }

  AiModelGateway gateway({
    Iterable<AiModelTaskAdapter> adapters = const [],
    AiTokenBudgetEvidenceProvider? tokenBudgetEvidenceProvider,
  }) =>
      AiModelGateway(
        accessCoordinator: coordinator,
        taskModelResolver: resolver,
        credentialVault: vault,
        adapterRegistry: AiModelTaskAdapterRegistry(adapters),
        tokenBudgetEvidenceProvider:
            tokenBudgetEvidenceProvider ??
                const _TestAiTokenBudgetEvidenceProvider(),
      );

  test('does not enter resolver or Vault when the user disables AI', () async {
    settings.value = false;
    await coordinator.synchronize();

    await expectLater(
      gateway().invoke(
        taskKind: AiTaskKind.textReasoning,
        request: 'hello',
      ),
      throwsA(
        isA<AiModelGatewayException>().having(
          (error) => error.code,
          'code',
          'AI_DISABLED',
        ),
      ),
    );
    expect(storage.readCount, 0);
    expect(nativeAccess.enabled, isFalse);
  });

  test('checking entitlement is UNKNOWN and prevents dispatch', () async {
    entitlement.value = EntitlementSnapshot(
      status: EntitlementServiceStatus.checking,
    );
    await coordinator.synchronize();

    await expectLater(
      gateway().invoke(
        taskKind: AiTaskKind.textReasoning,
        request: 'hello',
      ),
      throwsA(
        isA<AiModelGatewayException>().having(
          (error) => error.code,
          'code',
          'AI_ENTITLEMENT_UNKNOWN',
        ),
      ),
    );
    expect(storage.readCount, 0);
  });

  test('explicit entitlement refresh in progress denies Cloud dispatch until verified', () async {
    await saveCloudTextConfiguration();
    final readsBeforeRequest = storage.readCount;
    final refreshStarted = Completer<void>();
    final finishRefresh = Completer<void>();
    var refreshCalls = 0;
    final retryCoordinator = AiRuntimeAccessCoordinator(
      entitlementListenable: entitlement,
      readEntitlement: () => entitlement.value,
      settingsListenable: settings,
      readAiEnabled: () => settings.value,
      nativeAccessPlatform: _FakeNativeAccessPlatform(),
      refreshEntitlement: () async {
        refreshCalls += 1;
        refreshStarted.complete();
        await finishRefresh.future;
      },
    );
    await retryCoordinator.initialize();

    final retry = retryCoordinator.retrySynchronization();
    await refreshStarted.future;
    final concurrentRetry = retryCoordinator.retrySynchronization();
    expect(identical(concurrentRetry, retry), isTrue);
    expect(refreshCalls, 1,
        reason: 'Concurrent resume/manual refresh must share one verification');
    expect(retryCoordinator.snapshot.failureCode,
        'ENTITLEMENT_REFRESH_IN_PROGRESS');
    expect(retryCoordinator.canUseCloudAi, isFalse);

    final adapter = _RecordingAdapter();
    final duringRefreshGateway = AiModelGateway(
      accessCoordinator: retryCoordinator,
      taskModelResolver: resolver,
      credentialVault: vault,
      adapterRegistry: AiModelTaskAdapterRegistry([adapter]),
      tokenBudgetEvidenceProvider:
          const _TestAiTokenBudgetEvidenceProvider(),
    );
    await expectLater(
      duringRefreshGateway.invoke(
        taskKind: AiTaskKind.textReasoning,
        request: 'must-not-dispatch-during-explicit-refresh',
      ),
      throwsA(
        isA<AiModelGatewayException>().having(
          (error) => error.code,
          'code',
          'AI_ENTITLEMENT_UNKNOWN',
        ),
      ),
    );
    expect(adapter.calls, 0);
    expect(storage.readCount, readsBeforeRequest);

    finishRefresh.complete();
    await retry;
    expect(retryCoordinator.canUseCloudAi, isTrue);
    expect(
      await duringRefreshGateway.invoke(
        taskKind: AiTaskKind.textReasoning,
        request: 'dispatch-after-verified-refresh',
      ),
      'adapter-result',
    );
    expect(adapter.calls, 1);
    retryCoordinator.dispose();
  });

  test('temporarily unavailable entitlement prevents Cloud dispatch', () async {
    await saveCloudTextConfiguration();
    final readsBeforeRequest = storage.readCount;
    entitlement.value = EntitlementSnapshot(
      status: EntitlementServiceStatus.temporarilyUnavailable,
      aiAccess: true,
    );
    await coordinator.synchronize();
    final adapter = _RecordingAdapter();

    await expectLater(
      gateway(adapters: [adapter]).invoke(
        taskKind: AiTaskKind.textReasoning,
        request: 'must-not-dispatch',
      ),
      throwsA(
        isA<AiModelGatewayException>().having(
          (error) => error.code,
          'code',
          'AI_ENTITLEMENT_UNKNOWN',
        ),
      ),
    );
    expect(adapter.calls, 0);
    expect(storage.readCount, readsBeforeRequest);
  });

  test('verified entitlement without ai_access prevents Cloud dispatch', () async {
    await saveCloudTextConfiguration();
    final readsBeforeRequest = storage.readCount;
    entitlement.value = EntitlementSnapshot(
      status: EntitlementServiceStatus.active,
      aiAccess: false,
    );
    await coordinator.synchronize();
    final adapter = _RecordingAdapter();

    await expectLater(
      gateway(adapters: [adapter]).invoke(
        taskKind: AiTaskKind.textReasoning,
        request: 'must-not-dispatch',
      ),
      throwsA(
        isA<AiModelGatewayException>().having(
          (error) => error.code,
          'code',
          'AI_ACCESS_DENIED',
        ),
      ),
    );
    expect(adapter.calls, 0);
    expect(storage.readCount, readsBeforeRequest);
  });

  test('failed entitlement refresh plus Native close failure keeps Cloud denied', () async {
    await saveCloudTextConfiguration();
    final readsBeforeRequest = storage.readCount;
    final failedNative = _FakeNativeAccessPlatform();
    final failedCoordinator = AiRuntimeAccessCoordinator(
      entitlementListenable: entitlement,
      readEntitlement: () => entitlement.value,
      settingsListenable: settings,
      readAiEnabled: () => settings.value,
      nativeAccessPlatform: failedNative,
      refreshEntitlement: () async {
        throw StateError('injected entitlement refresh failure');
      },
    );
    await failedCoordinator.initialize();
    failedNative.failDisable = true;
    await failedCoordinator.retrySynchronization();

    expect(failedCoordinator.snapshot.entitlementStatus,
        EntitlementServiceStatus.active);
    expect(failedCoordinator.snapshot.nativeEnabled, isNull);
    expect(failedCoordinator.snapshot.failureCode,
        'ENTITLEMENT_REFRESH_FAILED');
    expect(failedCoordinator.canUseCloudAi, isFalse);

    final adapter = _RecordingAdapter();
    final failedGateway = AiModelGateway(
      accessCoordinator: failedCoordinator,
      taskModelResolver: resolver,
      credentialVault: vault,
      adapterRegistry: AiModelTaskAdapterRegistry([adapter]),
    );
    await expectLater(
      failedGateway.invoke(
        taskKind: AiTaskKind.textReasoning,
        request: 'must-not-dispatch-after-refresh-failure',
      ),
      throwsA(
        isA<AiModelGatewayException>().having(
          (error) => error.code,
          'code',
          'AI_ENTITLEMENT_UNKNOWN',
        ),
      ),
    );
    expect(adapter.calls, 0);
    expect(storage.readCount, readsBeforeRequest);
    failedCoordinator.dispose();
  });

  test('Native Gate acknowledgement failure does not block selected Cloud dispatch', () async {
    await saveCloudTextConfiguration();
    final readsBeforeRequest = storage.readCount;
    final failedNative = _FakeNativeAccessPlatform()
      ..failEnable = true
      ..failDisable = true;
    final failedCoordinator = AiRuntimeAccessCoordinator(
      entitlementListenable: entitlement,
      readEntitlement: () => entitlement.value,
      settingsListenable: settings,
      readAiEnabled: () => settings.value,
      nativeAccessPlatform: failedNative,
      refreshEntitlement: () async {},
    );
    await failedCoordinator.initialize();
    final adapter = _RecordingAdapter();
    final failedGateway = AiModelGateway(
      accessCoordinator: failedCoordinator,
      taskModelResolver: resolver,
      credentialVault: vault,
      adapterRegistry: AiModelTaskAdapterRegistry([adapter]),
      tokenBudgetEvidenceProvider:
          const _TestAiTokenBudgetEvidenceProvider(),
    );

    expect(failedCoordinator.canUseAi, isFalse);
    expect(failedCoordinator.canUseCloudAi, isTrue);
    expect(failedCoordinator.snapshot.nativeEnabled, isNull);
    expect(
      await failedGateway.invoke(
        taskKind: AiTaskKind.textReasoning,
        request: 'cloud request must not wait for Native LiteRT',
      ),
      'adapter-result',
    );
    expect(adapter.calls, 1);
    expect(failedNative.enabled, isFalse);
    // Configuration creation already performed one collision check. This
    // request adds the initial existence check, initial secret read, final
    // secret re-read, and final existence check after asynchronous work.
    expect(storage.readCount, readsBeforeRequest + 4);
    failedCoordinator.dispose();
  });

  test('Native Gate acknowledgement failure still blocks local model dispatch', () async {
    await saveLegacyNativeTextConfiguration();
    final failedNative = _FakeNativeAccessPlatform()..failEnable = true;
    final failedCoordinator = AiRuntimeAccessCoordinator(
      entitlementListenable: entitlement,
      readEntitlement: () => entitlement.value,
      settingsListenable: settings,
      readAiEnabled: () => settings.value,
      nativeAccessPlatform: failedNative,
      refreshEntitlement: () async {},
    );
    await failedCoordinator.initialize();
    final failedGateway = AiModelGateway(
      accessCoordinator: failedCoordinator,
      taskModelResolver: resolver,
      credentialVault: vault,
      adapterRegistry: AiModelTaskAdapterRegistry(const []),
    );

    await expectLater(
      failedGateway.invoke(
        taskKind: AiTaskKind.textReasoning,
        request: 'local request must remain gated',
      ),
      throwsA(
        isA<AiModelGatewayException>().having(
          (error) => error.code,
          'code',
          'AI_NATIVE_GATE_NOT_CONFIRMED',
        ),
      ),
    );
    expect(failedNative.enabled, isFalse);
    expect(storage.readCount, 0);
    failedCoordinator.dispose();
  });

  test('unconfigured retrieval remains deterministic and is not dispatched', () async {
    await expectLater(
      gateway().invoke(
        taskKind: AiTaskKind.embedding,
        request: ['query'],
      ),
      throwsA(
        isA<AiModelGatewayException>().having(
          (error) => error.code,
          'code',
          'AI_TASK_REMAINS_DETERMINISTIC_UNCONFIGURED',
        ),
      ),
    );
    expect(storage.readCount, 0);
  });

  test('missing adapter returns ADAPTER_NOT_REGISTERED without reading secret value', () async {
    await saveCloudTextConfiguration();
    final readsBeforeRequest = storage.readCount;

    await expectLater(
      gateway().invoke(
        taskKind: AiTaskKind.textReasoning,
        request: 'hello',
      ),
      throwsA(
        isA<AiModelGatewayException>().having(
          (error) => error.code,
          'code',
          'AI_ADAPTER_NOT_REGISTERED',
        ),
      ),
    );
    // Resolver performs one existence check; Gateway does not call
    // readCredential until an exact adapter has been found.
    expect(storage.readCount, readsBeforeRequest + 1);
  });

  test('registered adapter receives the current model, request and call-time credential', () async {
    final credentialRef = await saveCloudTextConfiguration();
    final readsBeforeRequest = storage.readCount;
    final adapter = _RecordingAdapter();
    final result = await gateway(adapters: [adapter]).invoke(
      taskKind: AiTaskKind.textReasoning,
      request: {'text': 'hello'},
    );

    expect(result, 'adapter-result');
    expect(adapter.calls, 1);
    expect(adapter.lastRequest, {'text': 'hello'});
    expect(adapter.lastCredential, 'transient-provider-secret');
    expect(adapter.lastModel?.credentialRef, credentialRef);
    expect(adapter.lastModel?.provider?.providerId, 'provider-1');
    // Two reads check reference existence and two read the secret: once for
    // preflight and once immediately before dispatch.
    expect(storage.readCount, readsBeforeRequest + 4);
  });

  test('rechecks AI access after delayed Vault read before adapter dispatch', () async {
    final credentialRef = await saveCloudTextConfiguration();
    final readsBeforeRequest = storage.readCount;
    final adapter = _RecordingAdapter();
    storage
      ..blockReadNumber = readsBeforeRequest + 2
      ..blockedRead = Completer<void>()
      ..releaseRead = Completer<void>();

    final pending = gateway(adapters: [adapter]).invoke(
      taskKind: AiTaskKind.textReasoning,
      request: {'text': 'must-not-dispatch-after-disable'},
    );
    await storage.blockedRead!.future;

    settings.value = false;
    await coordinator.synchronize();
    storage.releaseRead!.complete();

    await expectLater(
      pending,
      throwsA(
        isA<AiModelGatewayException>().having(
          (error) => error.code,
          'code',
          'AI_DISABLED',
        ),
      ),
    );
    expect(adapter.calls, 0,
        reason: 'AI disabled while Vault read is pending must block dispatch');
    // The final secret re-read and second Resolver existence check still run
    // after the delayed initial read, before disabled access blocks dispatch.
    expect(storage.readCount, readsBeforeRequest + 4);
    expect(nativeAccess.enabled, isFalse);
    expect(credentialRef, isNotEmpty);
  });

  test('duplicate adapter contracts fail as ambiguous instead of choosing one', () async {
    await saveCloudTextConfiguration();
    final first = _RecordingAdapter();
    final second = _RecordingAdapter();

    await expectLater(
      gateway(adapters: [first, second]).invoke(
        taskKind: AiTaskKind.textReasoning,
        request: 'hello',
      ),
      throwsA(
        isA<AiModelGatewayException>().having(
          (error) => error.code,
          'code',
          'AI_ADAPTER_REGISTRY_AMBIGUOUS',
        ),
      ),
    );
    expect(first.calls, 0);
    expect(second.calls, 0);
  });

  test('fails closed before reading the secret when no token evidence provider is registered', () async {
    await saveCloudTextConfiguration();
    final adapter = _RecordingAdapter();
    final readsBeforeRequest = storage.readCount;
    final unmeteredGateway = AiModelGateway(
      accessCoordinator: coordinator,
      taskModelResolver: resolver,
      credentialVault: vault,
      adapterRegistry: AiModelTaskAdapterRegistry([adapter]),
    );

    await expectLater(
      unmeteredGateway.invoke(
        taskKind: AiTaskKind.textReasoning,
        request: 'no evidence provider',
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
    expect(
      storage.readCount,
      readsBeforeRequest + 1,
      reason: 'resolver may verify the opaque credential reference, but Gateway must not read the secret without a token counter',
    );
  });

  test('fails closed before reading the Audio secret without exact token evidence', () async {
    await saveCloudAudioConfiguration();
    final adapter = _RecordingAudioAdapter();
    final readsBeforeRequest = storage.readCount;
    final unmeteredGateway = AiModelGateway(
      accessCoordinator: coordinator,
      taskModelResolver: resolver,
      credentialVault: vault,
      adapterRegistry: AiModelTaskAdapterRegistry([adapter]),
    );

    await expectLater(
      unmeteredGateway.invoke(
        taskKind: AiTaskKind.audioUnderstanding,
        request: 'audio-request',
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
    expect(
      storage.readCount,
      readsBeforeRequest + 1,
      reason: 'resolver may verify the opaque credential reference, but Gateway must not read the secret without exact Audio token evidence',
    );
    expect(storage.values.values, contains('transient-audio-provider-secret'));
  });

  test('rejects an over-budget prompt before adapter dispatch', () async {
    await saveCloudTextConfiguration();
    final adapter = _RecordingAdapter();
    final limitedGateway = gateway(
      adapters: [adapter],
      tokenBudgetEvidenceProvider: const _TestAiTokenBudgetEvidenceProvider(
        promptTokens: 28665,
        protocolOverheadTokens: 8,
      ),
    );

    await expectLater(
      limitedGateway.invoke(
        taskKind: AiTaskKind.textReasoning,
        request: 'over budget',
      ),
      throwsA(
        isA<AiModelGatewayException>().having(
          (error) => error.code,
          'code',
          'TOKEN_BUDGET_EXCEEDED',
        ),
      ),
    );
    expect(adapter.calls, 0);
  });

  test('unknown token evidence prevents adapter dispatch', () async {
    await saveCloudTextConfiguration();
    final adapter = _RecordingAdapter();
    final unknownGateway = gateway(
      adapters: [adapter],
      tokenBudgetEvidenceProvider: const _TestAiTokenBudgetEvidenceProvider(
        includeEvidence: false,
        protocolOverheadTokens: null,
      ),
    );

    await expectLater(
      unknownGateway.invoke(
        taskKind: AiTaskKind.textReasoning,
        request: 'unknown token count',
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
  });

  test('preserves typed sanitized Provider rejection from token preflight',
      () async {
    await saveCloudTextConfiguration();
    final adapter = _RecordingAdapter();
    final providerRejected = gateway(
      adapters: [adapter],
      tokenBudgetEvidenceProvider:
          const _FailingAiTokenBudgetEvidenceProvider(
        error: AiModelGatewayException(
          'AI_OPENAI_RESPONSES_PROVIDER_REJECTED_UNSUPPORTED_IMAGE_INPUT',
        ),
      ),
    );

    await expectLater(
      providerRejected.invoke(
        taskKind: AiTaskKind.textReasoning,
        request: 'selected model rejected media input',
      ),
      throwsA(isA<AiModelGatewayException>().having(
        (error) => error.code,
        'code',
        'AI_OPENAI_RESPONSES_PROVIDER_REJECTED_UNSUPPORTED_IMAGE_INPUT',
      )),
    );
    expect(adapter.calls, 0);
  });

  test('preserves sanitized adapter token preflight failures', () async {
    await saveCloudTextConfiguration();
    final adapter = _RecordingAdapter();
    final failingGateway = gateway(
      adapters: [adapter],
      tokenBudgetEvidenceProvider:
          const _FailingAiTokenBudgetEvidenceProvider(
        error: _SanitizedPreflightFailure(
          'AI_OPENAI_RESPONSES_AUTH_REJECTED',
        ),
      ),
    );

    await expectLater(
      failingGateway.invoke(
        taskKind: AiTaskKind.textReasoning,
        request: 'synthetic preflight failure',
      ),
      throwsA(isA<AiModelGatewayException>().having(
        (error) => error.code,
        'code',
        'AI_OPENAI_RESPONSES_AUTH_REJECTED',
      )),
    );
    expect(adapter.calls, 0);
  });

  test('normalizes untyped token preflight errors to UNKNOWN', () async {
    await saveCloudTextConfiguration();
    final adapter = _RecordingAdapter();
    final failingGateway = gateway(
      adapters: [adapter],
      tokenBudgetEvidenceProvider:
          const _FailingAiTokenBudgetEvidenceProvider(),
    );

    await expectLater(
      failingGateway.invoke(
        taskKind: AiTaskKind.textReasoning,
        request: 'must not disclose untyped preflight exception',
      ),
      throwsA(isA<AiModelGatewayException>()
          .having((error) => error.code, 'code', 'TOKEN_BUDGET_UNKNOWN')
          .having((error) => error.toString(), 'redacted',
              isNot(contains('sensitive provider response body')))),
    );
    expect(adapter.calls, 0);
  });

  test('rechecks AI access after asynchronous token preflight', () async {
    await saveCloudTextConfiguration();
    final adapter = _RecordingAdapter();
    final preflightStarted = Completer<void>();
    final releasePreflight = Completer<void>();
    final evidenceProvider = _TestAiTokenBudgetEvidenceProvider(
      beforeReturn: () async {
        if (!preflightStarted.isCompleted) preflightStarted.complete();
        await releasePreflight.future;
      },
    );
    final pending = gateway(
      adapters: [adapter],
      tokenBudgetEvidenceProvider: evidenceProvider,
    ).invoke(
      taskKind: AiTaskKind.textReasoning,
      request: 'access must be rechecked after token preflight',
    );

    await preflightStarted.future;
    settings.value = false;
    await coordinator.synchronize();
    releasePreflight.complete();

    await expectLater(
      pending,
      throwsA(
        isA<AiModelGatewayException>().having(
          (error) => error.code,
          'code',
          'AI_DISABLED',
        ),
      ),
    );
    expect(adapter.calls, 0);
  });


  test(
    'rejects a changed Provider before reading its Vault secret or invoking an adapter',
    () async {
      await saveCloudTextConfiguration();
      final readsBeforeRequest = storage.readCount;
      final adapter = _RecordingAdapter();

      await expectLater(
        gateway(adapters: [adapter]).invoke(
          taskKind: AiTaskKind.textReasoning,
          request: 'must-stay-with-confirmed-provider',
          expectedProviderId: 'provider-b',
          expectedModelConfigId: 'cloud-text-1',
        ),
        throwsA(
          isA<AiModelGatewayException>().having(
            (error) => error.code,
            'code',
            'AI_PROVIDER_SELECTION_CHANGED',
          ),
        ),
      );

      expect(storage.readCount, readsBeforeRequest + 1);
      expect(adapter.calls, 0);
      expect(adapter.lastCredential, isNull);
    },
  );

  test(
    'rejects a changed ModelConfig on the same Provider before dispatch',
    () async {
      await saveCloudTextConfiguration();
      final readsBeforeRequest = storage.readCount;
      final adapter = _RecordingAdapter();

      await expectLater(
        gateway(adapters: [adapter]).invoke(
          taskKind: AiTaskKind.textReasoning,
          request: 'must-stay-with-confirmed-model',
          expectedProviderId: 'provider-1',
          expectedModelConfigId: 'cloud-text-other',
        ),
        throwsA(
          isA<AiModelGatewayException>().having(
            (error) => error.code,
            'code',
            'AI_MODEL_SELECTION_CHANGED',
          ),
        ),
      );

      expect(storage.readCount, readsBeforeRequest + 1);
      expect(adapter.calls, 0);
      expect(adapter.lastCredential, isNull);
    },
  );

  test(
    'rejects a changed Provider configuration during asynchronous preflight',
    () async {
      final credentialRef = await saveCloudTextConfiguration();
      final adapter = _RecordingAdapter();
      final preflightStarted = Completer<void>();
      final releasePreflight = Completer<void>();
      final evidenceProvider = _TestAiTokenBudgetEvidenceProvider(
        beforeReturn: () async {
          if (!preflightStarted.isCompleted) preflightStarted.complete();
          await releasePreflight.future;
        },
      );
      final pending = gateway(
        adapters: [adapter],
        tokenBudgetEvidenceProvider: evidenceProvider,
      ).invoke(
        taskKind: AiTaskKind.textReasoning,
        request: 'do not dispatch to a Provider changed during preflight',
      );

      await preflightStarted.future;
      await repository.saveProvider(
        AiProviderConfig(
          providerId: 'provider-1',
          displayName: 'Provider',
          protocolAdapterId: 'provider-chat-v1',
          baseUrl: 'https://changed.example.test/v1',
          credentialRef: credentialRef,
        ),
      );
      releasePreflight.complete();

      await expectLater(
        pending,
        throwsA(
          isA<AiModelGatewayException>().having(
            (error) => error.code,
            'code',
            'AI_PROVIDER_SELECTION_CHANGED',
          ),
        ),
      );
      expect(adapter.calls, 0);
    },
  );

  test(
    'rejects a ModelConfig edit during preflight even when its ID is unchanged',
    () async {
      await saveCloudTextConfiguration();
      final adapter = _RecordingAdapter();
      final preflightStarted = Completer<void>();
      final releasePreflight = Completer<void>();
      final evidenceProvider = _TestAiTokenBudgetEvidenceProvider(
        beforeReturn: () async {
          if (!preflightStarted.isCompleted) preflightStarted.complete();
          await releasePreflight.future;
        },
      );
      final pending = gateway(
        adapters: [adapter],
        tokenBudgetEvidenceProvider: evidenceProvider,
      ).invoke(
        taskKind: AiTaskKind.textReasoning,
        request: 'do not use a token budget for a stale model config',
      );

      await preflightStarted.future;
      await repository.saveModelConfig(
        AiModelConfig(
          modelConfigId: 'cloud-text-1',
          displayName: 'Cloud text',
          taskKind: AiTaskKind.textReasoning,
          runtimeKind: AiRuntimeKind.cloud,
          modelIdentifier: 'changed-chat-model-id',
          providerId: 'provider-1',
          apiProtocolId: 'chat-completions-v1',
          contextWindowTokens: 32768,
          maxOutputTokens: 4096,
        ),
      );
      releasePreflight.complete();

      await expectLater(
        pending,
        throwsA(
          isA<AiModelGatewayException>().having(
            (error) => error.code,
            'code',
            'AI_MODEL_SELECTION_CHANGED',
          ),
        ),
      );
      expect(adapter.calls, 0);
    },
  );
  test(
    'rejects a credential rotated during asynchronous token preflight',
    () async {
      final credentialRef = await saveCloudTextConfiguration();
      final adapter = _RecordingAdapter();
      final preflightStarted = Completer<void>();
      final releasePreflight = Completer<void>();
      final evidenceProvider = _TestAiTokenBudgetEvidenceProvider(
        beforeReturn: () async {
          if (!preflightStarted.isCompleted) preflightStarted.complete();
          await releasePreflight.future;
        },
      );
      final pending = gateway(
        adapters: [adapter],
        tokenBudgetEvidenceProvider: evidenceProvider,
      ).invoke(
        taskKind: AiTaskKind.textReasoning,
        request: 'do not dispatch with a credential rotated during preflight',
      );

      await preflightStarted.future;
      await vault.replaceCredential(
        credentialRef,
        'rotated-provider-secret',
      );
      releasePreflight.complete();

      await expectLater(
        pending,
        throwsA(
          isA<AiModelGatewayException>().having(
            (error) => error.code,
            'code',
            'AI_CREDENTIAL_CHANGED',
          ),
        ),
      );
      expect(adapter.calls, 0);
      expect(adapter.lastCredential, isNull);
    },
  );

  test(
    'rejects a primary multimodal ModelConfig change during token preflight before dispatch',
    () async {
      await saveCloudAudioConfiguration();
      final adapter = _RecordingAudioAdapter();
      final preflightStarted = Completer<void>();
      final releasePreflight = Completer<void>();
      final evidenceProvider = _TestAiTokenBudgetEvidenceProvider(
        beforeReturn: () async {
          if (!preflightStarted.isCompleted) preflightStarted.complete();
          await releasePreflight.future;
        },
      );
      final pending = gateway(
        adapters: [adapter],
        tokenBudgetEvidenceProvider: evidenceProvider,
      ).invoke(
        taskKind: AiTaskKind.audioUnderstanding,
        request: 'audio request must not use a stale model selection',
      );

      await preflightStarted.future;
      await repository.saveModelConfig(
        AiModelConfig(
          modelConfigId: 'cloud-audio-1',
          displayName: 'Cloud multimodal primary model',
          taskKind: AiTaskKind.textReasoning,
          runtimeKind: AiRuntimeKind.cloud,
          modelIdentifier: 'changed-audio-model-id',
          providerId: 'provider-1',
          apiProtocolId: 'chat-completions-v1',
          contextWindowTokens: 32768,
          maxOutputTokens: 4096,
        ),
      );
      releasePreflight.complete();

      await expectLater(
        pending,
        throwsA(
          isA<AiModelGatewayException>().having(
            (error) => error.code,
            'code',
            'AI_MODEL_SELECTION_CHANGED',
          ),
        ),
      );
      expect(adapter.calls, 0);
      expect(adapter.lastCredential, isNull);
    },
  );

}
