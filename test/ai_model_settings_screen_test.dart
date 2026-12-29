import 'dart:async';

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/data/ai_model_config_repository.dart';
import 'package:nihaisha_app/data/ai_cloud_reasoning_consent_repository.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_local_model_asset.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/screens/ai_model_settings_screen.dart';
import 'package:nihaisha_app/services/ai_credential_vault.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Execute a one-off test-owned SQLite/Vault operation in real async time.
Future<T?> _runOutsideFakeAsync<T>(
  WidgetTester tester,
  Future<T> Function() operation,
) =>
    tester.runAsync(operation);

 
/// Run a repository read outside FakeAsync and require an actual result.
Future<T> _runRepositoryRead<T>(
  WidgetTester tester,
  Future<T> Function() operation,
) async {
  final result = await _runOutsideFakeAsync(tester, operation);
  if (result == null) {
    throw StateError('AI_MODEL_SETTINGS_REPOSITORY_READ_DID_NOT_COMPLETE');
  }
  return result;
}

/// Run a repository write in real async time; callers await each write.
Future<void> _runRepositoryWrite(
  WidgetTester tester,
  Future<void> Function() operation,
) async {
  await _runOutsideFakeAsync(tester, operation);
}

/// Queue screen-owned work so the widget test zone controls completion.
/// No background worker runs: only _drainPendingOutsideFakeAsync executes
/// these closures, and it completes each screen Future in the FakeAsync zone.
final List<Future<void> Function()> _pendingScreenOperations = [];

Future<T?> _queueScreenOperation<T>(
  WidgetTester tester,
  Future<T> Function() operation,
) {
  final completion = Completer<T?>();
  _pendingScreenOperations.add(() async {
    Object? result;
    Object? operationError;
    StackTrace? operationStackTrace;

    // Catch inside runAsync so an expected repository rejection does not
    // escape through FlutterTest's real-async zone as an unhandled error.
    final succeeded = await tester.runAsync<bool>(() async {
      try {
        result = await operation();
        return true;
      } catch (error, stackTrace) {
        operationError = error;
        operationStackTrace = stackTrace;
        return false;
      }
    });

    if (succeeded == null) {
      completion.completeError(
        StateError('AI_MODEL_SETTINGS_RUN_ASYNC_DID_NOT_COMPLETE'),
      );
    } else if (succeeded) {
      completion.complete(result as T?);
    } else {
      completion.completeError(operationError!, operationStackTrace);
    }
  });
  return completion.future;
}

Future<void> _drainPendingOutsideFakeAsync() async {
  while (_pendingScreenOperations.isNotEmpty) {
    final execute = _pendingScreenOperations.removeAt(0);
    await execute();
  }
}

/// Wait for asynchronous SQLite/Vault screen loading before settling.
/// pumpAndSettle cannot finish while an indeterminate progress spinner is
/// visible, because that animation continuously schedules frames.
Future<void> _pumpUntilUiSettled(WidgetTester tester) async {
  // A focused TextField keeps scheduling cursor frames; hide the keyboard and
  // finish the dialog transition before draining screen operations.
  if (find.byType(AlertDialog).evaluate().isNotEmpty) {
    tester.testTextInput.hide();
    await tester.pump(const Duration(milliseconds: 300));
  }

  // Run queued screen IO outside FakeAsync, then complete its Future inside
  // FakeAsync. Pumping delivers the screen's setState/catch/finally callback;
  // any follow-up reload or credential rollback is queued for the next pass.
  // Do not use pumpAndSettle: it can advance result SnackBars until they vanish.
  const maxSettlePasses = 12;
  var settled = false;
  for (var pass = 0; pass < maxSettlePasses; pass++) {
    await _drainPendingOutsideFakeAsync();
    await tester.pump();
    final hasPendingOperations = _pendingScreenOperations.isNotEmpty;
    final isLoading =
        find.byType(CircularProgressIndicator).evaluate().isNotEmpty;
    if (!hasPendingOperations && !isLoading) {
      settled = true;
      break;
    }
  }
  // Render overlays scheduled by the final async callback after its loading
  // indicator disappears; SnackBar and AlertDialog nodes need this next frame.
  await tester.pump();
  expect(
    settled,
    isTrue,
    reason:
        'AI model settings must finish chained SQLite/Vault operations and UI updates',
  );
  expect(
    find.byType(CircularProgressIndicator),
    findsNothing,
    reason: 'AI model settings must finish loading SQLite/Vault state',
  );
}

void _boundedTestWidgets(
  String description,
  Future<void> Function(WidgetTester) callback,
) {
  testWidgets(
    description,
    callback,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory directory;
  late AiModelConfigRepository repository;
  late _MemoryCredentialStorage storage;
  late AiCredentialVault vault;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    _pendingScreenOperations.clear();
    directory = await Directory.systemTemp.createTemp('ai-model-settings-');
    DatabaseHelper.configureTestDatabase(
      'ai-model-settings.db',
      factory: databaseFactoryFfi,
      directoryPath: directory.path,
    );
    repository = AiModelConfigRepository();
    storage = _MemoryCredentialStorage();
    vault = AiCredentialVault.forTesting(
      storage: storage,
      platform: TargetPlatform.android,
    );
  });

  tearDown(() async {
    // Do not close/reset the test database while a queued screen operation is
    // still running, including when an assertion above failed.
    await _drainPendingOutsideFakeAsync();
    await DatabaseHelper.closeTestDatabase();
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  });

  _boundedTestWidgets(
      'fixed Local E4B settings do not show an unregistered-model placeholder',
      (tester) async {
    const localAiChannel = MethodChannel('com.nihaisha.app/local_ai');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(localAiChannel, (call) async {
      if (call.method != 'getModelStatus') {
        throw PlatformException(code: 'unexpected_method', message: call.method);
      }
      return <String, Object?>{
        'installed': true,
        'fileExists': true,
        'hashVerified': true,
        'ready': false,
        'modelPath': '/app/files/ai_models/gemma-4-E4B-it.litertlm',
        'sizeBytes': 3659530240,
        'expectedSizeBytes': 3659530240,
        'backend': 'not_loaded',
        'preferredBackend': 'gpu',
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(localAiChannel, null));

    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        runtimeScope: AiRuntimeKind.local,
        repository: repository,
        credentialVault: vault,
        asyncExecutor: <T>(operation) =>
            _queueScreenOperation<T>(tester, operation),
      ),
    ));
    await _pumpUntilUiSettled(tester);

    expect(find.text('本地模型配置'), findsOneWidget);
    expect(find.text('尚未登记本地模型'), findsNothing);
    expect(find.text('Gemma 4 E4B 已导入并通过文件校验。'), findsOneWidget);
    expect(find.byKey(const ValueKey('load-e4b-model')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  _boundedTestWidgets('provider API key is stored in Vault, not Provider SQLite row',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
        asyncExecutor: <T>(operation) => _queueScreenOperation<T>(tester, operation),
      ),
    ));
    await _pumpUntilUiSettled(tester);
    await tester.tap(find.byKey(const ValueKey('add-provider')));
    await _pumpUntilUiSettled(tester);

    await tester.enterText(
      find.byKey(const ValueKey('provider-display-name')),
      'Test Provider',
    );
    await tester.enterText(
      find.byKey(const ValueKey('provider-protocol-adapter')),
      'unregistered-test-adapter',
    );
    await tester.enterText(
      find.byKey(const ValueKey('provider-base-url')),
      'https://api.example.test/v1',
    );
    const secret = 'api-key-secret-must-not-enter-sqlite';
    await tester.enterText(
      find.byKey(const ValueKey('provider-api-key')),
      secret,
    );
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await _pumpUntilUiSettled(tester);

    final provider = (await _runRepositoryRead(tester, repository.listProviders)).single;
    expect(provider.credentialRef, startsWith('aicred:v1:'));
    expect(provider.toDatabaseRow().values, isNot(contains(secret)));
    expect(storage.values.values, contains(secret));
    final storedSecret = await _runOutsideFakeAsync(tester, () => vault.readCredential(provider.credentialRef!));
    expect(storedSecret, secret);
    expect(find.text(secret), findsNothing);
    expect(find.textContaining('供应商配置已保存；尚未进行网络探测。'), findsOneWidget);
  });

  _boundedTestWidgets(
      'provider deletion preserves its Vault reference when a model starts referencing it',
      (tester) async {
    const secret = 'provider-delete-race-secret';
    final credentialRef = (await _runOutsideFakeAsync(
      tester,
      () => vault.createCredential(secret),
    ))!;
    final provider = AiProviderConfig(
      providerId: 'provider-delete-race',
      displayName: 'Provider Delete Race',
      protocolAdapterId: 'test-chat-adapter',
      baseUrl: 'https://delete-race.example.test/v1',
      credentialRef: credentialRef,
    );
    await _runRepositoryWrite(tester, () => repository.saveProvider(provider));

    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
        asyncExecutor: <T>(operation) => _queueScreenOperation<T>(tester, operation),
      ),
    ));
    await _pumpUntilUiSettled(tester);

    // The screen's in-memory model snapshot is empty when the delete flow starts.
    await tester.tap(find.byTooltip('供应商操作'));
    await _pumpUntilUiSettled(tester);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('删除').last);
    await _pumpUntilUiSettled(tester);
    expect(find.byType(AlertDialog), findsOneWidget);

    // Simulate another settings writer creating a reference after the UI check
    // but before confirmation. The repository transaction must be authoritative.
    await _runRepositoryWrite(
      tester,
      () => repository.saveModelConfig(AiModelConfig(
        modelConfigId: 'model-created-during-provider-delete',
        displayName: 'Racing model',
        taskKind: AiTaskKind.textReasoning,
        runtimeKind: AiRuntimeKind.cloud,
        modelIdentifier: 'racing-model-id',
        providerId: provider.providerId,
        apiProtocolId: 'test-chat-completions-v1',
        contextWindowTokens: 4096,
        maxOutputTokens: 1024,
      )),
    );

    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await _pumpUntilUiSettled(tester);

    final persistedProviders =
        await _runRepositoryRead(tester, repository.listProviders);
    expect(persistedProviders, hasLength(1));
    expect(persistedProviders.single.providerId, provider.providerId);
    expect(persistedProviders.single.credentialRef, credentialRef);
    // This test has already completed all screen-owned async operations.
    // The Vault read API is covered independently above; inspect the injected
    // storage seam synchronously here so FakeAsync/runAsync zone handoff cannot
    // turn a completed read into a null test-runner result.
    expect(storage.values.values, contains(secret));
    expect(find.textContaining('删除供应商失败'), findsOneWidget);
  });

  _boundedTestWidgets(
      'provider consent dialog persists independent data scopes and revoke clears grant',
      (tester) async {
    final provider = AiProviderConfig(
      providerId: 'provider-consent-ui',
      displayName: 'Consent UI Provider',
      protocolAdapterId: 'test-cloud-text-v1',
      baseUrl: 'https://consent-ui.example.test/v1',
    );
    await _runRepositoryWrite(tester, () => repository.saveProvider(provider));

    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
        asyncExecutor: <T>(operation) =>
            _queueScreenOperation<T>(tester, operation),
      ),
    ));
    await _pumpUntilUiSettled(tester);

    expect(find.textContaining('云端数据范围：'), findsNothing);
    await tester.tap(
      find.byKey(const ValueKey('provider-consent-provider-consent-ui')),
    );
    await _pumpUntilUiSettled(tester);

    expect(find.text('本轮用户输入文本（必需）'), findsOneWidget);
    expect(find.text('会话状态快照'), findsOneWidget);
    expect(find.text('本轮检索知识片段'), findsOneWidget);
    expect(find.text('本轮音频附件'), findsOneWidget);
    expect(find.text('\u672c\u8f6e\u56fe\u7247\u9644\u4ef6'), findsOneWidget);
    expect(tester.widget<SwitchListTile>(
      find.byKey(const ValueKey('provider-consent-user-image')),
    ).value, isFalse);
    expect(tester.widget<SwitchListTile>(
      find.byKey(const ValueKey('provider-consent-user-audio')),
    ).value, isFalse);
    expect(find.byKey(const ValueKey('provider-consent-user-text')), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('provider-consent-session-state')),
    );
    await tester.pump();
    final imageConsentSwitch =
        find.byKey(const ValueKey('provider-consent-user-image'));
    await tester.ensureVisible(imageConsentSwitch);
    await tester.pump();
    await tester.tap(imageConsentSwitch);
    await tester.pump();
    final audioConsentSwitch =
        find.byKey(const ValueKey('provider-consent-user-audio'));
    await tester.ensureVisible(audioConsentSwitch);
    await tester.pump();
    await tester.tap(audioConsentSwitch);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('save-cloud-consent')));
    await _pumpUntilUiSettled(tester);

    final consentRepository = AiCloudReasoningConsentRepository();
    final granted = await _runOutsideFakeAsync(
      tester,
      () => consentRepository.loadForProvider(provider),
    );
    expect(granted?.allowUserText, isTrue);
    expect(granted?.allowSessionState, isTrue);
    expect(granted?.allowKnowledge, isFalse);
    expect(granted?.allowUserImage, isTrue);
    expect(granted?.allowUserAudio, isTrue);
    expect(find.textContaining('\u56fe\u7247\u5df2\u5141\u8bb8'), findsNothing);
    expect(find.textContaining('音频已允许'), findsNothing);
    expect(find.textContaining('会话状态已允许'), findsNothing);

    await tester.tap(
      find.byKey(const ValueKey('provider-consent-provider-consent-ui')),
    );
    await _pumpUntilUiSettled(tester);
    expect(find.byKey(const ValueKey('revoke-cloud-consent')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('revoke-cloud-consent')));
    await _pumpUntilUiSettled(tester);

    final revoked = await _runOutsideFakeAsync(
      tester,
      () => consentRepository.loadForProvider(provider),
    );
    expect(revoked, isNull);
    expect(find.textContaining('云端数据范围：'), findsNothing);
  });

  _boundedTestWidgets(
      'disabled provider cannot open Cloud reasoning consent dialog',
      (tester) async {
    final provider = AiProviderConfig(
      providerId: 'provider-consent-disabled',
      displayName: 'Disabled Consent Provider',
      protocolAdapterId: 'test-cloud-text-v1',
      baseUrl: 'https://consent-disabled.example.test/v1',
      enabled: false,
    );
    await _runRepositoryWrite(tester, () => repository.saveProvider(provider));
    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
        asyncExecutor: <T>(operation) =>
            _queueScreenOperation<T>(tester, operation),
      ),
    ));
    await _pumpUntilUiSettled(tester);

    expect(find.textContaining('云端数据范围：'), findsNothing);
    final button = tester.widget<OutlinedButton>(
      find.byKey(const ValueKey('provider-consent-provider-consent-disabled')),
    );
    expect(button.onPressed, isNull);
    expect(find.text('数据范围授权'), findsOneWidget);
  });

  _boundedTestWidgets(
      'task model selection labels Local and Cloud runtime choices explicitly and persists the selected runtime',
      (tester) async {
    const providerId = 'runtime-choice-cloud-provider';
    const localAssetId = 'runtime-choice-local-asset';
    await _runRepositoryWrite(tester, () => repository.saveProvider(AiProviderConfig(
      providerId: providerId,
      displayName: 'Runtime Choice Provider',
      protocolAdapterId: 'runtime-choice-chat-v1',
      baseUrl: 'https://runtime-choice.example.test/v1',
    )));
    await _runRepositoryWrite(tester, () => repository.saveLocalAsset(AiLocalModelAsset(
      localAssetId: localAssetId,
      modelIdentifier: 'gemma-e4b-local',
      taskKind: AiTaskKind.textReasoning,
      assetSource: 'legacy_native',
      runtimeAdapterId: 'litert-lm',
      modelFormat: 'litertlm',
      privateRelativePath: 'ai_models/gemma-e4b.litertlm',
      byteLength: 128,
      sha256: 'a' * 64,
      manifestJson: '{}',
      installStatus: 'installed',
      contextWindowTokens: 4096,
      maxOutputTokens: 512,
    )));
    await _runRepositoryWrite(tester, () => repository.saveModelConfig(AiModelConfig(
      modelConfigId: 'runtime-choice-local-model',
      displayName: 'Local E4B',
      taskKind: AiTaskKind.textReasoning,
      runtimeKind: AiRuntimeKind.local,
      modelIdentifier: 'gemma-e4b-local',
      modelFingerprint: 'a' * 64,
      localAssetId: localAssetId,
      contextWindowTokens: 4096,
      maxOutputTokens: 512,
    )));
    await _runRepositoryWrite(tester, () => repository.saveModelConfig(AiModelConfig(
      modelConfigId: 'runtime-choice-cloud-model',
      displayName: 'Cloud Model',
      taskKind: AiTaskKind.textReasoning,
      runtimeKind: AiRuntimeKind.cloud,
      modelIdentifier: 'cloud-model-id',
      providerId: providerId,
      apiProtocolId: 'runtime-choice-chat-v1',
      contextWindowTokens: 8192,
      maxOutputTokens: 1024,
    )));
    await _runRepositoryWrite(tester, () => repository.saveModelConfig(AiModelConfig(
      modelConfigId: 'runtime-choice-cloud-alternate',
      displayName: 'Cloud Alternate',
      taskKind: AiTaskKind.textReasoning,
      runtimeKind: AiRuntimeKind.cloud,
      modelIdentifier: 'cloud-alternate-id',
      providerId: providerId,
      apiProtocolId: 'runtime-choice-chat-v1',
      contextWindowTokens: 8192,
      maxOutputTokens: 1024,
    )));
    await _runRepositoryWrite(tester, () => repository.saveModelConfig(AiModelConfig(
      modelConfigId: 'runtime-choice-cloud-image',
      displayName: 'Legacy Cloud Image',
      taskKind: AiTaskKind.imageUnderstanding,
      runtimeKind: AiRuntimeKind.cloud,
      modelIdentifier: 'legacy-cloud-image-id',
      providerId: providerId,
      apiProtocolId: 'openai-responses-v1',
      maxOutputTokens: 1024,
    )));
    await _runRepositoryWrite(tester, () => repository.saveTaskSelection(
      AiTaskModelSelection(
        taskKind: AiTaskKind.imageUnderstanding,
        selectionMode: AiTaskModelSelectionMode.explicit,
        modelConfigId: 'runtime-choice-cloud-image',
      ),
    ));

    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
        asyncExecutor: <T>(operation) =>
            _queueScreenOperation<T>(tester, operation),
      ),
    ));
    await _pumpUntilUiSettled(tester);
    const key = ValueKey('task-selection-text_reasoning');
    final taskSelection = find.byKey(key);
    final scrollable = find.byType(Scrollable).first;
    for (var attempt = 0; attempt < 8 && taskSelection.evaluate().isEmpty; attempt++) {
      await tester.drag(scrollable, const Offset(0, -350));
      await tester.pumpAndSettle();
    }
    expect(taskSelection, findsOneWidget);
    await tester.ensureVisible(taskSelection);
    await _pumpUntilUiSettled(tester);

    DropdownButton<String> dropdown() => tester.widget<DropdownButton<String>>(
          find.descendant(
            of: find.byKey(key),
            matching: find.byType(DropdownButton<String>),
          ),
        );
    final labels = dropdown().items!
        .map((item) => (item.child as Text).data)
        .whereType<String>()
        .toList();
    expect(labels, contains('本地 \u00b7 Local E4B'));
    expect(labels, contains('云端 \u00b7 Cloud Model'));

    await tester.tap(find.byKey(key));
    await tester.pump();
    await tester.tap(find.text('本地 \u00b7 Local E4B').last);
    await _pumpUntilUiSettled(tester);
    expect(
      (await _runRepositoryRead(
        tester,
        () => repository.getTaskSelection(AiTaskKind.textReasoning),
      ))?.modelConfigId,
      'runtime-choice-local-model',
    );

    for (var attempt = 0;
        attempt < 8 && taskSelection.evaluate().isEmpty;
        attempt++) {
      await tester.drag(scrollable, const Offset(0, -350));
      await tester.pumpAndSettle();
    }
    expect(taskSelection, findsOneWidget);
    await tester.ensureVisible(taskSelection);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(key));
    await tester.pump();
    await tester.tap(find.text('云端 \u00b7 Cloud Model').last);
    await _pumpUntilUiSettled(tester);
    expect(
      (await _runRepositoryRead(
        tester,
        () => repository.getTaskSelection(AiTaskKind.textReasoning),
      ))?.modelConfigId,
      'runtime-choice-cloud-model',
    );

    const localAiChannel = MethodChannel('com.nihaisha.app/local_ai');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(localAiChannel, (call) async {
      if (call.method != 'getModelStatus') {
        throw PlatformException(code: 'unexpected_method', message: call.method);
      }
      return <String, Object?>{
        'installed': true,
        'fileExists': true,
        'hashVerified': true,
        'ready': false,
        'modelPath': '/app/files/ai_models/gemma-4-E4B-it.litertlm',
        'sizeBytes': 3659530240,
        'expectedSizeBytes': 3659530240,
        'backend': 'not_loaded',
        'preferredBackend': 'gpu',
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(localAiChannel, null));

    await tester.pumpWidget(MaterialApp(
      key: const ValueKey('local-runtime-scope-app'),
      home: AiModelSettingsScreen(
        runtimeScope: AiRuntimeKind.local,
        repository: repository,
        credentialVault: vault,
        asyncExecutor: <T>(operation) =>
            _queueScreenOperation<T>(tester, operation),
      ),
    ));
    await _pumpUntilUiSettled(tester);
    expect(find.text('本地模型配置'), findsOneWidget);
    expect(find.text('云端供应商连接'), findsNothing);
    expect(find.byKey(const ValueKey('add-provider')), findsNothing);
    expect(find.byKey(const ValueKey('task-selection-embedding')), findsNothing);
    expect(find.byKey(const ValueKey('model-task-kind')), findsNothing);
    expect(find.text('EmbeddingGemma 2 Text 270M'), findsNothing);
    expect(find.byKey(const ValueKey('task-selection-embedding')), findsNothing);
    expect(find.byKey(key), findsNothing);
    expect(find.byKey(const ValueKey('import-e4b-model')), findsNothing);
    expect(
      find.text('Gemma 4 E4B 已导入并通过文件校验。'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('load-e4b-model')), findsOneWidget);
    expect(find.byType(PopupMenuButton<String>), findsNothing);
    final localImportEntry =
        find.byKey(const ValueKey('import-local-embedding-model'));
    await tester.scrollUntilVisible(
      localImportEntry,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await _pumpUntilUiSettled(tester);
    expect(find.text('EmbeddingGemma 文件导入'), findsOneWidget);
    expect(localImportEntry, findsOneWidget);
    expect(
      (await _runRepositoryRead(
        tester,
        () => repository.getTaskSelection(AiTaskKind.textReasoning),
      ))?.modelConfigId,
      'runtime-choice-cloud-model',
      reason: 'Local settings must not rewrite or inherit Cloud task selections',
    );

    await tester.pumpWidget(MaterialApp(
      key: const ValueKey('cloud-runtime-scope-app'),
      home: AiModelSettingsScreen(
        runtimeScope: AiRuntimeKind.cloud,
        repository: repository,
        credentialVault: vault,
        asyncExecutor: <T>(operation) =>
            _queueScreenOperation<T>(tester, operation),
      ),
    ));
    await _pumpUntilUiSettled(tester);
    expect(find.text('云端供应商连接'), findsOneWidget);
    expect(find.byKey(const ValueKey('add-provider')), findsOneWidget);
    expect(find.byType(PopupMenuButton<String>), findsWidgets);
    expect(find.text('本地模型配置'), findsNothing);
    expect(find.text('EmbeddingGemma 文件导入'), findsNothing);
    expect(find.byKey(const ValueKey('import-local-embedding-model')), findsNothing);
    expect(find.text('云端任务分配'), findsNothing);
    expect(find.byKey(key), findsNothing);
    expect(find.byKey(const ValueKey('task-selection-image_understanding')),
        findsNothing);
    expect(find.byKey(const ValueKey('task-selection-audio_understanding')),
        findsNothing);
    expect(find.byKey(const ValueKey('task-selection-embedding')), findsNothing);
    expect(find.byKey(const ValueKey('task-selection-reranking')), findsNothing);
    expect(find.textContaining('文本 · 图片 · 音频统一模型'), findsNWidgets(2));
    expect(find.text('Legacy Cloud Image'), findsNothing);
    expect(find.text('Cloud Model'), findsOneWidget);
    expect(find.text('Cloud Alternate'), findsOneWidget);
    expect(find.text('Local E4B'), findsNothing);
    expect(find.textContaining('当前使用'), findsOneWidget);

    // Only one primary multimodal model is active. Switching it does not
    // expose Text/Image/Audio task assignment controls.
    final alternateModelMenu = find.byKey(
      const ValueKey('cloud-model-actions-runtime-choice-cloud-alternate'),
    );
    await tester.tap(alternateModelMenu);
    await tester.pumpAndSettle();
    expect(find.text('设为当前云端大模型'), findsOneWidget);
    await tester.tap(find.text('设为当前云端大模型'));
    await _pumpUntilUiSettled(tester);
    expect(
      (await _runRepositoryRead(
        tester,
        () => repository.getTaskSelection(AiTaskKind.textReasoning),
      ))?.modelConfigId,
      'runtime-choice-cloud-alternate',
    );
    expect(find.textContaining('当前使用'), findsOneWidget);

    // Editing the Cloud model no longer asks the user to pick a task type.
    await tester.tap(alternateModelMenu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('model-task-kind')), findsNothing);
    expect(find.byKey(const ValueKey('model-provider')), findsOneWidget);
  });

  _boundedTestWidgets('retrieval tasks expose deterministic option, never chat inheritance',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
        asyncExecutor: <T>(operation) => _queueScreenOperation<T>(tester, operation),
      ),
    ));
    await _pumpUntilUiSettled(tester);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('task-selection-embedding')),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await _pumpUntilUiSettled(tester);

    DropdownButton<String> dropdownFor(String key) {
      return tester.widget<DropdownButton<String>>(
        find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byType(DropdownButton<String>),
        ),
      );
    }

    final embedding = dropdownFor('task-selection-embedding');
    final reranking = dropdownFor('task-selection-reranking');
    expect(embedding.items!.map((item) => item.value),
        contains('__deterministic__'));
    expect(reranking.items!.map((item) => item.value),
        contains('__deterministic__'));
    expect(embedding.items!.map((item) => item.value),
        isNot(contains('__inherit_text__')));
    expect(reranking.items!.map((item) => item.value),
        isNot(contains('__inherit_text__')));
  });

  _boundedTestWidgets('image and audio may inherit text, retrieval tasks cannot',
      (tester) async {
    await _runRepositoryWrite(tester, () => repository.saveProvider(AiProviderConfig(
      providerId: 'provider-1',
      displayName: 'Provider',
      protocolAdapterId: 'adapter-not-registered',
      baseUrl: 'https://api.example.test/v1',
    )));
    await _runRepositoryWrite(tester, () => repository.saveModelConfig(AiModelConfig(
      modelConfigId: 'text-model-1',
      displayName: 'Text model',
      taskKind: AiTaskKind.textReasoning,
      runtimeKind: AiRuntimeKind.cloud,
      modelIdentifier: 'text-model-id',
      providerId: 'provider-1',
      apiProtocolId: 'chat-protocol-id',
      contextWindowTokens: 32768,
      maxOutputTokens: 4096,
    )));
    await _runRepositoryWrite(tester, () => repository.saveTaskSelection(AiTaskModelSelection(
      taskKind: AiTaskKind.textReasoning,
      selectionMode: AiTaskModelSelectionMode.explicit,
      modelConfigId: 'text-model-1',
    )));
    await _runRepositoryWrite(tester, () => repository.saveTaskSelection(AiTaskModelSelection(
      taskKind: AiTaskKind.imageUnderstanding,
      selectionMode: AiTaskModelSelectionMode.inheritTextReasoning,
    )));

    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
        asyncExecutor: <T>(operation) => _queueScreenOperation<T>(tester, operation),
      ),
    ));
    await _pumpUntilUiSettled(tester);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('task-selection-image_understanding')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await _pumpUntilUiSettled(tester);

    final image = tester.widget<DropdownButton<String>>(
      find.descendant(
        of: find.byKey(const ValueKey('task-selection-image_understanding')),
        matching: find.byType(DropdownButton<String>),
      ),
    );
    expect(image.items!.map((item) => item.value),
        contains('__inherit_text__'));

    await _runRepositoryWrite(tester, () => repository.saveTaskSelection(AiTaskModelSelection(
      taskKind: AiTaskKind.audioUnderstanding,
      selectionMode: AiTaskModelSelectionMode.inheritTextReasoning,
    )));
    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
        asyncExecutor: <T>(operation) => _queueScreenOperation<T>(tester, operation),
      ),
    ));
    await _pumpUntilUiSettled(tester);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('task-selection-audio_understanding')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await _pumpUntilUiSettled(tester);
    final audio = tester.widget<DropdownButton<String>>(
      find.descendant(
        of: find.byKey(const ValueKey('task-selection-audio_understanding')),
        matching: find.byType(DropdownButton<String>),
      ),
    );
    expect(audio.items!.map((item) => item.value),
        contains('__inherit_text__'));

    await _runOutsideFakeAsync(tester, () async {
      await expectLater(
        repository.clearTaskSelection(AiTaskKind.textReasoning),
        throwsA(isA<StateError>()),
      );
    });
    await _runRepositoryWrite(tester, () => repository.clearTaskSelection(AiTaskKind.imageUnderstanding));
    await _runRepositoryWrite(tester, () => repository.clearTaskSelection(AiTaskKind.audioUnderstanding));
    await _runRepositoryWrite(tester, () => repository.clearTaskSelection(AiTaskKind.textReasoning));
    final clearedTextSelection = await _runOutsideFakeAsync(tester, () => repository.getTaskSelection(AiTaskKind.textReasoning));
    expect(clearedTextSelection, isNull);
  });

  _boundedTestWidgets(
      'disabled current provider stays visible while model can be rebound',
      (tester) async {
    final providerA = AiProviderConfig(
      providerId: 'provider-a',
      displayName: 'Provider A',
      protocolAdapterId: 'adapter-a',
      baseUrl: 'https://a.example.test/v1',
    );
    final providerB = AiProviderConfig(
      providerId: 'provider-b',
      displayName: 'Provider B',
      protocolAdapterId: 'adapter-b',
      baseUrl: 'https://b.example.test/v1',
    );
    await _runRepositoryWrite(tester, () => repository.saveProvider(providerA));
    await _runRepositoryWrite(tester, () => repository.saveProvider(providerB));
    await _runRepositoryWrite(tester, () => repository.saveModelConfig(AiModelConfig(
      modelConfigId: 'model-a',
      displayName: 'Model A',
      taskKind: AiTaskKind.textReasoning,
      runtimeKind: AiRuntimeKind.cloud,
      modelIdentifier: 'model-a-id',
      providerId: providerA.providerId,
      apiProtocolId: 'chat-completions-v1',
      contextWindowTokens: 32768,
      maxOutputTokens: 4096,
    )));
    await _runRepositoryWrite(tester, () => repository.saveProvider(AiProviderConfig(
      providerId: providerA.providerId,
      displayName: providerA.displayName,
      protocolAdapterId: providerA.protocolAdapterId,
      baseUrl: providerA.baseUrl,
      enabled: false,
    )));

    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
        asyncExecutor: <T>(operation) => _queueScreenOperation<T>(tester, operation),
      ),
    ));
    await _pumpUntilUiSettled(tester);

    await tester.scrollUntilVisible(
      find.byTooltip('模型操作'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await _pumpUntilUiSettled(tester);
    await tester.scrollUntilVisible(
      find.byTooltip('模型操作'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await _pumpUntilUiSettled(tester);
    await tester.tap(find.byTooltip('模型操作'));
    await _pumpUntilUiSettled(tester);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('编辑').last);
    await _pumpUntilUiSettled(tester);
    expect(tester.takeException(), isNull);

    final providerField = find.byKey(const ValueKey('model-provider'));
    final dropdown = tester.widget<DropdownButton<String>>(
      find.descendant(
        of: providerField,
        matching: find.byType(DropdownButton<String>),
      ),
    );
    expect(dropdown.value, providerA.providerId);
    final disabledItem = dropdown.items!.singleWhere(
      (item) => item.value == providerA.providerId,
    );
    expect(disabledItem.enabled, isFalse);
    expect(disabledItem.child, isA<Text>());
    expect((disabledItem.child as Text).data, 'Provider A（已停用）');
    expect(dropdown.items!.map((item) => item.value),
        contains(providerB.providerId));

    await tester.tap(providerField);
    await _pumpUntilUiSettled(tester);
    await tester.tap(find.text('Provider B').last);
    await _pumpUntilUiSettled(tester);
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await _pumpUntilUiSettled(tester);

    expect((await _runOutsideFakeAsync(tester, () => repository.getModelConfig('model-a')))?.providerId,
        providerB.providerId);
    expect(tester.takeException(), isNull);
  });

  _boundedTestWidgets('disabled models and models bound to disabled providers are not selectable',
      (tester) async {
    final providerA = AiProviderConfig(
      providerId: 'provider-a',
      displayName: 'Provider A',
      protocolAdapterId: 'chat-a',
      baseUrl: 'https://a.example.test/v1',
    );
    final providerB = AiProviderConfig(
      providerId: 'provider-b',
      displayName: 'Provider B',
      protocolAdapterId: 'chat-b',
      baseUrl: 'https://b.example.test/v1',
    );
    await _runRepositoryWrite(tester, () => repository.saveProvider(providerA));
    await _runRepositoryWrite(tester, () => repository.saveProvider(providerB));
    await _runRepositoryWrite(tester, () => repository.saveModelConfig(AiModelConfig(
      modelConfigId: 'model-current',
      displayName: 'Current valid model',
      taskKind: AiTaskKind.textReasoning,
      runtimeKind: AiRuntimeKind.cloud,
      modelIdentifier: 'model-current-id',
      providerId: providerA.providerId,
      apiProtocolId: 'chat-completions-v1',
      contextWindowTokens: 32768,
      maxOutputTokens: 4096,
    )));
    await _runRepositoryWrite(tester, () => repository.saveModelConfig(AiModelConfig(
      modelConfigId: 'model-disabled',
      displayName: 'Disabled model',
      taskKind: AiTaskKind.textReasoning,
      runtimeKind: AiRuntimeKind.cloud,
      modelIdentifier: 'model-disabled-id',
      providerId: providerA.providerId,
      apiProtocolId: 'chat-completions-v1',
      enabled: false,
      contextWindowTokens: 32768,
      maxOutputTokens: 4096,
    )));
    await _runRepositoryWrite(tester, () => repository.saveModelConfig(AiModelConfig(
      modelConfigId: 'model-provider-disabled',
      displayName: 'Provider disabled model',
      taskKind: AiTaskKind.textReasoning,
      runtimeKind: AiRuntimeKind.cloud,
      modelIdentifier: 'model-provider-disabled-id',
      providerId: providerB.providerId,
      apiProtocolId: 'chat-completions-v1',
      contextWindowTokens: 32768,
      maxOutputTokens: 4096,
    )));

    final missingProvider = AiProviderConfig(
      providerId: 'provider-missing',
      displayName: 'Provider Missing',
      protocolAdapterId: 'chat-missing',
      baseUrl: 'https://missing.example.test/v1',
    );
    await _runRepositoryWrite(tester, () => repository.saveProvider(missingProvider));
    await _runRepositoryWrite(tester, () => repository.saveModelConfig(AiModelConfig(
      modelConfigId: 'model-provider-missing',
      displayName: 'Provider missing model',
      taskKind: AiTaskKind.textReasoning,
      runtimeKind: AiRuntimeKind.cloud,
      modelIdentifier: 'model-provider-missing-id',
      providerId: missingProvider.providerId,
      apiProtocolId: 'chat-completions-v1',
      contextWindowTokens: 32768,
      maxOutputTokens: 4096,
    )));
    // Simulate a restored/corrupt configuration whose Provider row is absent.
    // The Repository correctly prevents deleting an in-use Provider through
    // its public delete API; this raw DB removal exercises the stale-reference
    // fail-closed UI path without weakening that Repository invariant.
    final db = await _runOutsideFakeAsync(tester, () => DatabaseHelper.instance.database);
    if (db == null) throw StateError('Test database initialization returned null');
    await _runOutsideFakeAsync(tester, () => db.delete(
      'ai_provider_configs',
      where: 'provider_id = ?',
      whereArgs: [missingProvider.providerId],
    ));
    await _runRepositoryWrite(tester, () => repository.saveProvider(AiProviderConfig(
      providerId: providerB.providerId,
      displayName: providerB.displayName,
      protocolAdapterId: providerB.protocolAdapterId,
      baseUrl: providerB.baseUrl,
      enabled: false,
    )));
    await _runRepositoryWrite(tester, () => repository.saveTaskSelection(AiTaskModelSelection(
      taskKind: AiTaskKind.textReasoning,
      selectionMode: AiTaskModelSelectionMode.explicit,
      modelConfigId: 'model-current',
    )));

    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
        asyncExecutor: <T>(operation) => _queueScreenOperation<T>(tester, operation),
      ),
    ));
    await _pumpUntilUiSettled(tester);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('task-selection-text_reasoning')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await _pumpUntilUiSettled(tester);

    final dropdown = tester.widget<DropdownButton<String>>(
      find.descendant(
        of: find.byKey(const ValueKey('task-selection-text_reasoning')),
        matching: find.byType(DropdownButton<String>),
      ),
    );
    final disabledModel = dropdown.items!.singleWhere(
      (item) => item.value == 'model-disabled',
    );
    final disabledProviderModel = dropdown.items!.singleWhere(
      (item) => item.value == 'model-provider-disabled',
    );
    expect(disabledModel.enabled, isFalse);
    expect((disabledModel.child as Text).data, '云端 · Disabled model（模型已停用）');
    expect(disabledProviderModel.enabled, isFalse);
    expect((disabledProviderModel.child as Text).data,
        '云端 · Provider disabled model（供应商已停用）');
    final missingProviderModel = dropdown.items!.singleWhere(
      (item) => item.value == 'model-provider-missing',
    );
    expect(missingProviderModel.enabled, isFalse);
    expect((missingProviderModel.child as Text).data,
        '云端 · Provider missing model（供应商配置缺失）');
    expect(
      dropdown.items!.singleWhere((item) => item.value == 'model-current').enabled,
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  _boundedTestWidgets('new cloud model requires an explicit provider selection',
      (tester) async {
    final providerA = AiProviderConfig(
      providerId: 'provider-explicit-a',
      displayName: 'Provider A',
      protocolAdapterId: 'adapter-a',
      baseUrl: 'https://a.example.test/v1',
    );
    final providerB = AiProviderConfig(
      providerId: 'provider-explicit-b',
      displayName: 'Provider B',
      protocolAdapterId: 'adapter-b',
      baseUrl: 'https://b.example.test/v1',
    );
    await _runRepositoryWrite(tester, () => repository.saveProvider(providerA));
    await _runRepositoryWrite(tester, () => repository.saveProvider(providerB));

    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
        asyncExecutor: <T>(operation) => _queueScreenOperation<T>(tester, operation),
      ),
    ));
    await _pumpUntilUiSettled(tester);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('add-model')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await _pumpUntilUiSettled(tester);
    await tester.tap(find.byKey(const ValueKey('add-model')));
    await _pumpUntilUiSettled(tester);

    DropdownButton<String> providerDropdown() => tester.widget<DropdownButton<String>>(
          find.descendant(
            of: find.byKey(const ValueKey('model-provider')),
            matching: find.byType(DropdownButton<String>),
          ),
        );

    expect(providerDropdown().value, isNull);
    expect(
      providerDropdown().items!.map((item) => item.value).toSet(),
      {providerA.providerId, providerB.providerId},
    );
    expect(
      tester.widget<TextFormField>(
        find.byKey(const ValueKey('model-context-window')),
      ).controller!.text,
      isEmpty,
    );
    expect(
      tester.widget<TextFormField>(
        find.byKey(const ValueKey('model-max-output')),
      ).controller!.text,
      isEmpty,
    );

    await tester.enterText(
      find.byKey(const ValueKey('model-display-name')),
      'Explicit provider model',
    );
    await tester.enterText(
      find.byKey(const ValueKey('model-identifier')),
      'model-explicit-id',
    );
    await tester.enterText(
      find.byKey(const ValueKey('model-api-protocol')),
      'openai-chat-completions-v1',
    );
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await _pumpUntilUiSettled(tester);
    expect(find.text('请选择已启用的供应商'), findsOneWidget);
    expect(find.text('请输入正整数'), findsOneWidget);
    expect(await _runRepositoryRead(tester, () => repository.listModelConfigs()), isEmpty);

    await tester.tap(find.byKey(const ValueKey('model-provider')));
    await _pumpUntilUiSettled(tester);
    await tester.tap(find.text('Provider B').last);
    await _pumpUntilUiSettled(tester);
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await _pumpUntilUiSettled(tester);
    expect(find.text('请输入正整数'), findsOneWidget);
    expect(await _runRepositoryRead(tester, () => repository.listModelConfigs()), isEmpty);

    await tester.enterText(
      find.byKey(const ValueKey('model-max-output')),
      '4096',
    );
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await _pumpUntilUiSettled(tester);

    final saved = await _runRepositoryRead(tester, () => repository.listModelConfigs());
    expect(saved, hasLength(1));
    expect(saved.single.providerId, providerB.providerId);
    expect(saved.single.contextWindowTokens, isNull);
    expect(saved.single.maxOutputTokens, 4096);
    expect(tester.takeException(), isNull);
  });

  _boundedTestWidgets('embedding and reranker limits require explicit model metadata',
      (tester) async {
    final provider = AiProviderConfig(
      providerId: 'provider-retrieval',
      displayName: 'Retrieval Provider',
      protocolAdapterId: 'retrieval-adapter',
      baseUrl: 'https://retrieval.example.test/v1',
    );
    await _runRepositoryWrite(tester, () => repository.saveProvider(provider));

    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
        asyncExecutor: <T>(operation) => _queueScreenOperation<T>(tester, operation),
      ),
    ));
    await _pumpUntilUiSettled(tester);

    Future<void> openTask(AiTaskKind task) async {
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('add-model')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await _pumpUntilUiSettled(tester);
      await tester.tap(find.byKey(const ValueKey('add-model')));
      await _pumpUntilUiSettled(tester);
      await tester.tap(find.byKey(const ValueKey('model-task-kind')));
      await _pumpUntilUiSettled(tester);
      await tester.tap(find.text(task == AiTaskKind.embedding
          ? 'Embedding'
          : 'Reranker').last);
      await _pumpUntilUiSettled(tester);
    }

    Future<void> fillCommon(String name, String modelId) async {
      await tester.enterText(
        find.byKey(const ValueKey('model-display-name')),
        name,
      );
      await tester.enterText(
        find.byKey(const ValueKey('model-identifier')),
        modelId,
      );
      await tester.enterText(
        find.byKey(const ValueKey('model-api-protocol')),
        'retrieval-protocol-v1',
      );
      await tester.tap(find.byKey(const ValueKey('model-provider')));
      await _pumpUntilUiSettled(tester);
      await tester.tap(find.text('Retrieval Provider').last);
      await _pumpUntilUiSettled(tester);
    }

    await openTask(AiTaskKind.embedding);
    for (final key in [
      'model-max-input',
      'model-embedding-dimension',
      'model-max-batch-items',
    ]) {
      expect(
        tester.widget<TextFormField>(find.byKey(ValueKey(key))).controller!.text,
        isEmpty,
      );
    }
    expect(
      tester.widget<DropdownButton<String>>(
        find.descendant(
          of: find.byKey(const ValueKey('model-embedding-normalization')),
          matching: find.byType(DropdownButton<String>),
        ),
      ).value,
      isNull,
    );
    await fillCommon('Explicit embedding', 'embedding-model-id');
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await _pumpUntilUiSettled(tester);
    expect(find.text('请输入正整数'), findsNWidgets(3));
    expect(find.text('请选择归一化策略').last, findsOneWidget);
    expect(await _runRepositoryRead(tester, () => repository.listModelConfigs()), isEmpty);

    await tester.enterText(find.byKey(const ValueKey('model-max-input')), '8192');
    await tester.enterText(
      find.byKey(const ValueKey('model-embedding-dimension')),
      '1536',
    );
    await tester.enterText(
      find.byKey(const ValueKey('model-max-batch-items')),
      '32',
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('model-embedding-normalization')),
    );
    await _pumpUntilUiSettled(tester);
    await tester.tap(find.byKey(const ValueKey('model-embedding-normalization')));
    await _pumpUntilUiSettled(tester);
    await tester.tap(find.text('L2').last);
    await _pumpUntilUiSettled(tester);
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await _pumpUntilUiSettled(tester);

    var models = await _runRepositoryRead(tester, () => repository.listModelConfigs());
    expect(models, hasLength(1));
    expect(models.single.maxInputTokens, 8192);
    expect(models.single.embeddingDimension, 1536);
    expect(models.single.maxBatchItems, 32);
    expect(models.single.embeddingNormalization, 'l2');

    await openTask(AiTaskKind.reranking);
    for (final key in [
      'model-max-input',
      'model-max-candidates',
      'model-max-candidate-tokens',
    ]) {
      expect(
        tester.widget<TextFormField>(find.byKey(ValueKey(key))).controller!.text,
        isEmpty,
      );
    }
    await fillCommon('Explicit reranker', 'reranker-model-id');
    await tester.enterText(
      find.byKey(const ValueKey('model-output-protocol')),
      'rerank-output-v1',
    );
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await _pumpUntilUiSettled(tester);
    expect(find.text('请输入正整数'), findsNWidgets(3));
    expect(await _runRepositoryRead(tester, () => repository.listModelConfigs()), hasLength(1));

    await tester.enterText(find.byKey(const ValueKey('model-max-input')), '4096');
    await tester.enterText(
      find.byKey(const ValueKey('model-max-candidates')),
      '50',
    );
    await tester.enterText(
      find.byKey(const ValueKey('model-max-candidate-tokens')),
      '1024',
    );
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await _pumpUntilUiSettled(tester);

    models = await _runRepositoryRead(tester, () => repository.listModelConfigs());
    expect(models, hasLength(2));
    final reranker =
        models.singleWhere((model) => model.taskKind == AiTaskKind.reranking);
    expect(reranker.maxInputTokens, 4096);
    expect(reranker.maxCandidates, 50);
    expect(reranker.maxCandidateTokens, 1024);
    expect(reranker.outputProtocolId, 'rerank-output-v1');
    expect(tester.takeException(), isNull);
  });

  _boundedTestWidgets('missing current provider stays visible disabled and can be rebound',
      (tester) async {
    const missingProviderId = 'provider-no-longer-present';
    final validProvider = AiProviderConfig(
      providerId: 'provider-replacement',
      displayName: 'Replacement provider',
      protocolAdapterId: 'adapter-replacement',
      baseUrl: 'https://replacement.example.test/v1',
    );
    await _runRepositoryWrite(tester, () => repository.saveProvider(validProvider));
    await _runRepositoryWrite(tester, () => repository.saveProvider(AiProviderConfig(
      providerId: missingProviderId,
      displayName: 'Old provider',
      protocolAdapterId: 'adapter-old',
      baseUrl: 'https://old.example.test/v1',
    )));
    await _runRepositoryWrite(tester, () => repository.saveModelConfig(AiModelConfig(
      modelConfigId: 'model-orphan-provider',
      displayName: 'Orphan provider model',
      taskKind: AiTaskKind.textReasoning,
      runtimeKind: AiRuntimeKind.cloud,
      modelIdentifier: 'orphan-model-id',
      providerId: missingProviderId,
      apiProtocolId: 'chat-completions-v1',
      contextWindowTokens: 32768,
      maxOutputTokens: 4096,
    )));
    final db = await _runOutsideFakeAsync(tester, () => DatabaseHelper.instance.database);
    if (db == null) throw StateError('Test database initialization returned null');
    await _runOutsideFakeAsync(tester, () => db.delete(
      'ai_provider_configs',
      where: 'provider_id = ?',
      whereArgs: [missingProviderId],
    ));

    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
        asyncExecutor: <T>(operation) => _queueScreenOperation<T>(tester, operation),
      ),
    ));
    await _pumpUntilUiSettled(tester);
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.byTooltip('模型操作'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await _pumpUntilUiSettled(tester);
    await tester.tap(find.byTooltip('模型操作'));
    await _pumpUntilUiSettled(tester);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('编辑'));
    await _pumpUntilUiSettled(tester);

    final providerDropdown = tester.widget<DropdownButton<String>>(
      find.descendant(
        of: find.byKey(const ValueKey('model-provider')),
        matching: find.byType(DropdownButton<String>),
      ),
    );
    expect(providerDropdown.value, missingProviderId);
    final missingProvider = providerDropdown.items!.singleWhere(
      (item) => item.value == missingProviderId,
    );
    expect(missingProvider.enabled, isFalse);
    expect((missingProvider.child as Text).data, '当前供应商配置缺失');

    await tester.tap(find.byKey(const ValueKey('model-provider')));
    await _pumpUntilUiSettled(tester);
    await tester.tap(find.text('Replacement provider').last);
    await _pumpUntilUiSettled(tester);
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await _pumpUntilUiSettled(tester);

    final rebound = await _runOutsideFakeAsync(tester, () => repository.getModelConfig('model-orphan-provider'));
    expect(rebound?.providerId, validProvider.providerId);
    expect(tester.takeException(), isNull);
  });

  _boundedTestWidgets('stale image inheritance remains visible but disabled when text model is disabled',
      (tester) async {
    final provider = AiProviderConfig(
      providerId: 'provider-text',
      displayName: 'Text provider',
      protocolAdapterId: 'chat-text',
      baseUrl: 'https://text.example.test/v1',
    );
    await _runRepositoryWrite(tester, () => repository.saveProvider(provider));
    final enabledTextModel = AiModelConfig(
      modelConfigId: 'text-model',
      displayName: 'Text model',
      taskKind: AiTaskKind.textReasoning,
      runtimeKind: AiRuntimeKind.cloud,
      modelIdentifier: 'text-model-id',
      providerId: provider.providerId,
      apiProtocolId: 'chat-completions-v1',
      contextWindowTokens: 32768,
      maxOutputTokens: 4096,
    );
    await _runRepositoryWrite(tester, () => repository.saveModelConfig(enabledTextModel));
    await _runRepositoryWrite(tester, () => repository.saveTaskSelection(AiTaskModelSelection(
      taskKind: AiTaskKind.textReasoning,
      selectionMode: AiTaskModelSelectionMode.explicit,
      modelConfigId: enabledTextModel.modelConfigId,
    )));
    await _runRepositoryWrite(tester, () => repository.saveTaskSelection(AiTaskModelSelection(
      taskKind: AiTaskKind.imageUnderstanding,
      selectionMode: AiTaskModelSelectionMode.inheritTextReasoning,
    )));
    final db = await _runOutsideFakeAsync(tester, () => DatabaseHelper.instance.database);
    if (db == null) throw StateError('Test database initialization returned null');
    await _runOutsideFakeAsync(tester, () => db.update(
      'ai_model_configs',
      {'enabled': 0},
      where: 'model_config_id = ?',
      whereArgs: [enabledTextModel.modelConfigId],
    ));

    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
        asyncExecutor: <T>(operation) => _queueScreenOperation<T>(tester, operation),
      ),
    ));
    await _pumpUntilUiSettled(tester);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('task-selection-image_understanding')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await _pumpUntilUiSettled(tester);

    final imageDropdown = tester.widget<DropdownButton<String>>(
      find.descendant(
        of: find.byKey(const ValueKey('task-selection-image_understanding')),
        matching: find.byType(DropdownButton<String>),
      ),
    );
    expect(imageDropdown.value, '__inherit_text__');
    final staleInheritance = imageDropdown.items!.singleWhere(
      (item) => item.value == '__inherit_text__',
    );
    expect(staleInheritance.enabled, isFalse);
    expect((staleInheritance.child as Text).data,
        contains('当前继承配置不可用（模型已停用）'));
    expect(tester.takeException(), isNull);
  });

  _boundedTestWidgets('configuration page has no persistent cloud disclosure card',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
        asyncExecutor: <T>(operation) => _queueScreenOperation<T>(tester, operation),
      ),
    ));
    await _pumpUntilUiSettled(tester);

    expect(find.text('配置边界'), findsNothing);
    expect(find.text('云端 AI 数据提示'), findsNothing);
    expect(find.text('AI 模型与供应商'), findsOneWidget);
  });

  _boundedTestWidgets(
      'Local Embedding file import persists the verified asset and fixed ModelConfig',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    const channel = MethodChannel('com.nihaisha.app/local_ai');
    var importCalls = 0;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'getModelStatus':
          return <String, Object?>{
            'installed': false,
            'fileExists': false,
            'hashVerified': false,
            'ready': false,
            'modelPath': '/app/files/ai_models/gemma-4-E4B-it.litertlm',
            'sizeBytes': 0,
            'expectedSizeBytes': 3659530240,
            'backend': 'not_loaded',
            'preferredBackend': 'gpu',
          };
        case 'importEmbeddingModel':
          importCalls++;
          return <String, Object?>{
            'local_asset_id': 'embeddinggemma2_text_270m_8c9f652',
            'model_identifier':
                'litert-community/embeddinggemma-2-text-270m-litert-lm',
            'task_kind': 'embedding',
            'asset_source': 'user_import',
            'provisioning_source': 'local_file_import',
            'runtime_adapter_id': 'litertlm_embedding_v1',
            'model_format': 'litertlm',
            'private_relative_path':
                'ai_models/embeddinggemma-2-text-270m.litertlm',
            'byte_length': 164626432,
            'sha256':
                '2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb',
            'manifest_json':
                '{"manifest_version":1,"provisioning_source":"local_file_import",'
                    '"task_kind":"embedding","max_input_tokens":512}',
            'install_status': 'installed',
            'model_revision': '8c9f652b5233a80313d5c848f3656e492cf0397f',
            'tokenizer_id': 'embeddinggemma_sentencepiece',
            'tokenizer_revision': '8c9f652b5233a80313d5c848f3656e492cf0397f',
            'max_input_tokens': 512,
            'embedding_dimension': 768,
            'embedding_normalization': 'l2',
            'max_batch_items': 1,
            'license_id': 'Apache-2.0',
            'license_url': 'https://www.apache.org/licenses/LICENSE-2.0',
            'notice': 'User-imported local file.',
          };
        default:
          throw PlatformException(
              code: 'unexpected_method', message: call.method);
      }
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    try {
    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        runtimeScope: AiRuntimeKind.local,
        repository: repository,
        credentialVault: vault,
        asyncExecutor: <T>(operation) =>
            _queueScreenOperation<T>(tester, operation),
      ),
    ));
    await _pumpUntilUiSettled(tester);

    final importButton =
        find.byKey(const ValueKey('import-local-embedding-model'));
    await tester.scrollUntilVisible(
      importButton,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await _pumpUntilUiSettled(tester);
    await tester.tap(importButton);
    await _pumpUntilUiSettled(tester);

    expect(importCalls, 1);
    final assets =
        await _runRepositoryRead(tester, () => repository.listLocalAssets());
    expect(assets, hasLength(1));
    expect(assets.single.localAssetId, 'embeddinggemma2_text_270m_8c9f652');
    expect(assets.single.taskKind, AiTaskKind.embedding);
    expect(assets.single.installStatus, 'installed');
    expect(assets.single.maxInputTokens, 512);
    expect(assets.single.embeddingDimension, 768);
    expect(assets.single.manifestJson, contains('local_file_import'));

    final models =
        await _runRepositoryRead(tester, () => repository.listModelConfigs());
    expect(models, hasLength(1));
    expect(models.single.modelConfigId,
        'model_embeddinggemma2_text_270m_8c9f652');
    expect(models.single.taskKind, AiTaskKind.embedding);
    expect(models.single.runtimeKind, AiRuntimeKind.local);
    expect(models.single.localAssetId, assets.single.localAssetId);
    expect(models.single.modelFingerprint, assets.single.sha256);
    expect(models.single.maxInputTokens, 512);
    expect(
      await _runOutsideFakeAsync(
        tester,
        () => repository.getTaskSelection(AiTaskKind.embedding),
      ),
      isNull,
      reason: 'import must not silently assign the global Embedding task slot',
    );
    expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  _boundedTestWidgets(
      'Local Embedding file import surfaces the Native ai_access gate denial',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    const channel = MethodChannel('com.nihaisha.app/local_ai');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'getModelStatus':
          return <String, Object?>{
            'installed': false,
            'fileExists': false,
            'hashVerified': false,
            'ready': false,
            'modelPath': '/app/files/ai_models/gemma-4-E4B-it.litertlm',
            'sizeBytes': 0,
            'expectedSizeBytes': 3659530240,
            'backend': 'not_loaded',
            'preferredBackend': 'gpu',
          };
        case 'importEmbeddingModel':
          throw PlatformException(
            code: 'AI_ACCESS_REQUIRED',
            message: 'AI_ACCESS_REQUIRED: 需要有效的研纪专业版 AI 授权',
          );
        default:
          throw PlatformException(
              code: 'unexpected_method', message: call.method);
      }
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    try {
    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        runtimeScope: AiRuntimeKind.local,
        repository: repository,
        credentialVault: vault,
        asyncExecutor: <T>(operation) =>
            _queueScreenOperation<T>(tester, operation),
      ),
    ));
    await _pumpUntilUiSettled(tester);

    final importButton =
        find.byKey(const ValueKey('import-local-embedding-model'));
    await tester.scrollUntilVisible(
      importButton,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await _pumpUntilUiSettled(tester);
    await tester.tap(importButton);
    await _pumpUntilUiSettled(tester);

    expect(find.textContaining('专业版授权'), findsOneWidget);
    final assets =
        await _runRepositoryRead(tester, () => repository.listLocalAssets());
    expect(assets, isEmpty);
    expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

class _MemoryCredentialStorage implements AiCredentialVaultStorage {
  final Map<String, String> values = {};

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
