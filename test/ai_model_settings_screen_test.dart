import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/data/ai_model_config_repository.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/screens/ai_model_settings_screen.dart';
import 'package:nihaisha_app/services/ai_credential_vault.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Execute real SQLite/Vault futures outside the widget test fake-async zone.
/// Keep one runAsync worker alive for the whole test. Start runAsync
/// synchronously from the executor call and avoid deferring it via Future.then
/// inside FakeAsync.
final List<Future<void>> _pendingOutsideFakeAsync = [];
final List<Future<void> Function()> _outsideFakeAsyncQueue = [];
Completer<void>? _outsideFakeAsyncWakeup;
Future<void>? _outsideFakeAsyncWorker;
bool _outsideFakeAsyncStopping = false;
int _outsideFakeAsyncSequence = 0;

Future<T?> _runOutsideFakeAsync<T>(
  WidgetTester tester,
  Future<T> Function() operation,
) {
  final completer = Completer<T?>();
  final operationId = ++_outsideFakeAsyncSequence;
  _outsideFakeAsyncQueue.add(() async {
    debugPrintSynchronously('AI_SETTINGS_TRACE outside:$operationId started');
    try {
      completer.complete(await operation());
      debugPrintSynchronously('AI_SETTINGS_TRACE outside:$operationId completed');
    } catch (error, stackTrace) {
      debugPrintSynchronously(
        'AI_SETTINGS_TRACE outside:$operationId failed type=\${error.runtimeType}',
      );
      completer.completeError(error, stackTrace);
    }
  });
  debugPrintSynchronously('AI_SETTINGS_TRACE outside:$operationId queued');
  final settled = completer.future.then<void>(
    (_) {},
    onError: (Object _, StackTrace __) {},
  );
  _pendingOutsideFakeAsync.add(settled);
  // Start the sole worker synchronously at the enqueue site.
  _outsideFakeAsyncWorker ??= tester.runAsync(_drainOutsideFakeAsyncQueue);
  final wakeup = _outsideFakeAsyncWakeup;
  if (wakeup != null && !wakeup.isCompleted) wakeup.complete();
  return completer.future;
}

Future<void> _drainOutsideFakeAsyncQueue() async {
  while (true) {
    if (_outsideFakeAsyncQueue.isNotEmpty) {
      final operation = _outsideFakeAsyncQueue.removeAt(0);
      await operation();
      continue;
    }
    if (_outsideFakeAsyncStopping) return;
    final wakeup = Completer<void>();
    _outsideFakeAsyncWakeup = wakeup;
    await wakeup.future;
  }
}

Future<void> _stopOutsideFakeAsyncWorker() async {
  _outsideFakeAsyncStopping = true;
  final wakeup = _outsideFakeAsyncWakeup;
  if (wakeup != null && !wakeup.isCompleted) wakeup.complete();
  final worker = _outsideFakeAsyncWorker;
  if (worker != null) await worker;
  _outsideFakeAsyncWorker = null;
  _outsideFakeAsyncWakeup = null;
  _outsideFakeAsyncStopping = false;
}

Future<void> _drainPendingOutsideFakeAsync() async {
  var nextPending = 0;
  debugPrintSynchronously(
    'AI_SETTINGS_TRACE drain begin pending=\${_pendingOutsideFakeAsync.length}',
  );
  while (nextPending < _pendingOutsideFakeAsync.length) {
    await _pendingOutsideFakeAsync[nextPending++];
  }
  _pendingOutsideFakeAsync.clear();
  debugPrintSynchronously('AI_SETTINGS_TRACE drain complete');
}

Future<void> _runRepositoryWrite(
  WidgetTester tester,
  Future<void> Function() operation,
) async {
  await _runOutsideFakeAsync(tester, operation);
}

Future<T> _runRepositoryRead<T>(
  WidgetTester tester,
  Future<T> Function() operation,
) async {
  final result = await _runOutsideFakeAsync(tester, operation);
  if (result == null) {
    throw StateError('Repository read returned null unexpectedly');
  }
  return result;
}

/// Wait for asynchronous SQLite/Vault screen loading before settling.
/// pumpAndSettle cannot finish while an indeterminate progress spinner is
/// visible, because that animation continuously schedules frames.
Future<void> _pumpUntilUiSettled(WidgetTester tester) async {
  // A focused TextField keeps scheduling cursor frames, so pumpAndSettle is
  // not suitable here. Hide the test keyboard and advance beyond the dialog
  // transition before awaiting persistence and controller cleanup.
  if (find.byType(AlertDialog).evaluate().isNotEmpty) {
    tester.testTextInput.hide();
    await tester.pump(const Duration(milliseconds: 300));
  }
  await _drainPendingOutsideFakeAsync();
  // All real SQLite/Vault operations have completed above. Advance exactly
  // one widget frame to deliver their setState continuations; repeated polling
  // pumps can overlap the test binding's own frame lifecycle.
  if (find.byType(CircularProgressIndicator).evaluate().isNotEmpty) {
    await tester.pump();
  }
  expect(
    find.byType(CircularProgressIndicator),
    findsNothing,
    reason: 'AI model settings must finish loading SQLite/Vault state',
  );
  // AlertDialog TextFields may keep cursor blink frames scheduled even
  // after the keyboard is hidden; the bounded transition pump above is the
  // completion barrier for dialog states.
  if (find.byType(AlertDialog).evaluate().isEmpty) {
    await tester.pumpAndSettle();
  }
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
    _pendingOutsideFakeAsync.clear();
    _outsideFakeAsyncQueue.clear();
    _outsideFakeAsyncWakeup = null;
    _outsideFakeAsyncStopping = false;
    _outsideFakeAsyncSequence = 0;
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
    await _stopOutsideFakeAsyncWorker();
    await DatabaseHelper.closeTestDatabase();
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  });

  _boundedTestWidgets('provider API key is stored in Vault, not Provider SQLite row',
      (tester) async {
    debugPrintSynchronously('AI_SETTINGS_TRACE test begin');
    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
        asyncExecutor: <T>(operation) => _runOutsideFakeAsync<T>(tester, operation),
      ),
    ));
    debugPrintSynchronously('AI_SETTINGS_TRACE widget mounted');
    await _pumpUntilUiSettled(tester);
    debugPrintSynchronously('AI_SETTINGS_TRACE initial load settled');
    await tester.tap(find.byKey(const ValueKey('add-provider')));
    await _pumpUntilUiSettled(tester);
    debugPrintSynchronously('AI_SETTINGS_TRACE provider dialog opened');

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
    debugPrintSynchronously('AI_SETTINGS_TRACE form entered');
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    debugPrintSynchronously('AI_SETTINGS_TRACE save tapped');
    await _pumpUntilUiSettled(tester);
    debugPrintSynchronously('AI_SETTINGS_TRACE save and reload settled');

    final provider = (await _runRepositoryRead(tester, repository.listProviders)).single;
    debugPrintSynchronously('AI_SETTINGS_TRACE provider read back');
    expect(provider.credentialRef, startsWith('aicred:v1:'));
    expect(provider.toDatabaseRow().values, isNot(contains(secret)));
    expect(storage.values.values, contains(secret));
    final storedSecret = await _runOutsideFakeAsync(tester, () => vault.readCredential(provider.credentialRef!));
    expect(storedSecret, secret);
    expect(find.text(secret), findsNothing);
    expect(find.textContaining('配置已保存；未进行连通性探测'), findsOneWidget);
  });

  _boundedTestWidgets(
      'provider deletion restores its Vault reference when a model starts referencing it',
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
        asyncExecutor: <T>(operation) => _runOutsideFakeAsync<T>(tester, operation),
      ),
    ));
    await _pumpUntilUiSettled(tester);

    // The screen's in-memory model snapshot is empty when the delete flow starts.
    await tester.tap(find.byTooltip('供应商操作'));
    await _pumpUntilUiSettled(tester);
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
    expect(
      await _runOutsideFakeAsync(
        tester,
        () => vault.readCredential(credentialRef),
      ),
      secret,
    );
    expect(find.textContaining('删除供应商失败'), findsOneWidget);
  });

  _boundedTestWidgets('retrieval tasks expose deterministic option, never chat inheritance',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
        asyncExecutor: <T>(operation) => _runOutsideFakeAsync<T>(tester, operation),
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
        asyncExecutor: <T>(operation) => _runOutsideFakeAsync<T>(tester, operation),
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
        asyncExecutor: <T>(operation) => _runOutsideFakeAsync<T>(tester, operation),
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
        asyncExecutor: <T>(operation) => _runOutsideFakeAsync<T>(tester, operation),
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
        asyncExecutor: <T>(operation) => _runOutsideFakeAsync<T>(tester, operation),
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
    expect((disabledModel.child as Text).data, 'Disabled model（模型已停用）');
    expect(disabledProviderModel.enabled, isFalse);
    expect((disabledProviderModel.child as Text).data,
        'Provider disabled model（供应商已停用）');
    final missingProviderModel = dropdown.items!.singleWhere(
      (item) => item.value == 'model-provider-missing',
    );
    expect(missingProviderModel.enabled, isFalse);
    expect((missingProviderModel.child as Text).data,
        'Provider missing model（供应商配置缺失）');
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
        asyncExecutor: <T>(operation) => _runOutsideFakeAsync<T>(tester, operation),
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
    expect(find.text('请输入正整数'), findsNWidgets(2));
    expect(await _runRepositoryRead(tester, () => repository.listModelConfigs()), isEmpty);

    await tester.tap(find.byKey(const ValueKey('model-provider')));
    await _pumpUntilUiSettled(tester);
    await tester.tap(find.text('Provider B').last);
    await _pumpUntilUiSettled(tester);
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await _pumpUntilUiSettled(tester);
    expect(find.text('请输入正整数'), findsNWidgets(2));
    expect(await _runRepositoryRead(tester, () => repository.listModelConfigs()), isEmpty);

    await tester.enterText(
      find.byKey(const ValueKey('model-context-window')),
      '32768',
    );
    await tester.enterText(
      find.byKey(const ValueKey('model-max-output')),
      '4096',
    );
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await _pumpUntilUiSettled(tester);

    final saved = await _runRepositoryRead(tester, () => repository.listModelConfigs());
    expect(saved, hasLength(1));
    expect(saved.single.providerId, providerB.providerId);
    expect(saved.single.contextWindowTokens, 32768);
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
        asyncExecutor: <T>(operation) => _runOutsideFakeAsync<T>(tester, operation),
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
        asyncExecutor: <T>(operation) => _runOutsideFakeAsync<T>(tester, operation),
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
        asyncExecutor: <T>(operation) => _runOutsideFakeAsync<T>(tester, operation),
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

  _boundedTestWidgets('configuration page states it does not probe providers',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
        asyncExecutor: <T>(operation) => _runOutsideFakeAsync<T>(tester, operation),
      ),
    ));
    await _pumpUntilUiSettled(tester);

    expect(find.textContaining('不会连接供应商'), findsOneWidget);
    expect(find.textContaining('配置完整不代表服务已连通'), findsOneWidget);
    expect(find.text('AI 模型与供应商'), findsOneWidget);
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
