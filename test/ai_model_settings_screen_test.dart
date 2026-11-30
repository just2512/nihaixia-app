import 'dart:io';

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

/// Wait for asynchronous SQLite/Vault screen loading before settling.
/// pumpAndSettle cannot finish while an indeterminate progress spinner is
/// visible, because that animation continuously schedules frames.
var _diagnosticSettleAttempt = 0;

Future<void> _pumpUntilUiSettled(WidgetTester tester) async {
  final attempt = ++_diagnosticSettleAttempt;
  print('AI_SETTINGS_DIAG settle#$attempt begin');
  await tester.pump();
  print('AI_SETTINGS_DIAG settle#$attempt initial-pump-complete');
  const maxPolls = 200;
  for (var poll = 0;
      poll < maxPolls &&
          find.byType(CircularProgressIndicator).evaluate().isNotEmpty;
      poll++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 16));
  }
  expect(
    find.byType(CircularProgressIndicator),
    findsNothing,
    reason: 'AI model settings must finish loading SQLite/Vault state',
  );
  print('AI_SETTINGS_DIAG settle#$attempt pumpAndSettle-start');
  await tester.pumpAndSettle();
  print('AI_SETTINGS_DIAG settle#$attempt complete');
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
    await DatabaseHelper.closeTestDatabase();
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  });

  testWidgets('provider API key is stored in Vault, not Provider SQLite row',
      (tester) async {
    print('AI_SETTINGS_DIAG T1 begin; initial pumpWidget start');
    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
      ),
    ));
    print('AI_SETTINGS_DIAG T1 initial pumpWidget complete; settle start');
    await _pumpUntilUiSettled(tester);
    print('AI_SETTINGS_DIAG T1 initial settle complete; add-provider tap start');
    await tester.tap(find.byKey(const ValueKey('add-provider')));
    print('AI_SETTINGS_DIAG T1 add-provider tap complete; dialog settle start');
    await _pumpUntilUiSettled(tester);
    print('AI_SETTINGS_DIAG T1 dialog settle complete');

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
    print('AI_SETTINGS_DIAG T1 form-entry complete; save tap start');
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    print('AI_SETTINGS_DIAG T1 save tap complete; reload settle start');
    await _pumpUntilUiSettled(tester);
    print('AI_SETTINGS_DIAG T1 save/reload settle complete; listProviders start');

    final provider = (await repository.listProviders()).single;
    print('AI_SETTINGS_DIAG T1 listProviders complete');
    expect(provider.credentialRef, startsWith('aicred:v1:'));
    expect(provider.toDatabaseRow().values, isNot(contains(secret)));
    expect(storage.values.values, contains(secret));
    print('AI_SETTINGS_DIAG T1 vault read start');
    final storedSecret = await tester.runAsync(
      () => vault.readCredential(provider.credentialRef!),
    );
    expect(storedSecret, secret);
    print('AI_SETTINGS_DIAG T1 vault read complete');
    expect(find.text(secret), findsNothing);
    expect(find.textContaining('尚未进行网络探测'), findsOneWidget);
  });

  testWidgets('retrieval tasks expose deterministic option, never chat inheritance',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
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

  testWidgets('image and audio may inherit text, retrieval tasks cannot',
      (tester) async {
    print('AI_SETTINGS_DIAG T2 begin; seed provider start');
    await repository.saveProvider(AiProviderConfig(
      providerId: 'provider-1',
      displayName: 'Provider',
      protocolAdapterId: 'adapter-not-registered',
      baseUrl: 'https://api.example.test/v1',
    ));
    print('AI_SETTINGS_DIAG T2 provider seed complete; model seed start');
    await tester.runAsync(
      () => repository.saveModelConfig(AiModelConfig(
        modelConfigId: 'text-model-1',
        displayName: 'Text model',
        taskKind: AiTaskKind.textReasoning,
        runtimeKind: AiRuntimeKind.cloud,
        modelIdentifier: 'text-model-id',
        providerId: 'provider-1',
        apiProtocolId: 'chat-protocol-id',
        contextWindowTokens: 32768,
        maxOutputTokens: 4096,
      )),
    );
    print('AI_SETTINGS_DIAG T2 model seed complete; text selection save start');
    await repository.saveTaskSelection(AiTaskModelSelection(
      taskKind: AiTaskKind.textReasoning,
      selectionMode: AiTaskModelSelectionMode.explicit,
      modelConfigId: 'text-model-1',
    ));
    print('AI_SETTINGS_DIAG T2 text selection complete; image selection save start');
    await repository.saveTaskSelection(AiTaskModelSelection(
      taskKind: AiTaskKind.imageUnderstanding,
      selectionMode: AiTaskModelSelectionMode.inheritTextReasoning,
    ));

    print('AI_SETTINGS_DIAG T2 initial pumpWidget start');
    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
      ),
    ));
    print('AI_SETTINGS_DIAG T2 initial pumpWidget complete; initial settle start');
    await _pumpUntilUiSettled(tester);
    print('AI_SETTINGS_DIAG T2 initial settle complete; image scroll start');
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('task-selection-image_understanding')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    print('AI_SETTINGS_DIAG T2 image scroll complete; settle start');
    await _pumpUntilUiSettled(tester);
    print('AI_SETTINGS_DIAG T2 image settle complete');

    final image = tester.widget<DropdownButton<String>>(
      find.descendant(
        of: find.byKey(const ValueKey('task-selection-image_understanding')),
        matching: find.byType(DropdownButton<String>),
      ),
    );
    expect(image.items!.map((item) => item.value),
        contains('__inherit_text__'));

    print('AI_SETTINGS_DIAG T2 audio selection save start');
    await repository.saveTaskSelection(AiTaskModelSelection(
      taskKind: AiTaskKind.audioUnderstanding,
      selectionMode: AiTaskModelSelectionMode.inheritTextReasoning,
    ));
    print('AI_SETTINGS_DIAG T2 second pumpWidget start');
    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
      ),
    ));
    print('AI_SETTINGS_DIAG T2 second pumpWidget complete; audio reload settle start');
    await _pumpUntilUiSettled(tester);
    print('AI_SETTINGS_DIAG T2 audio reload settle complete; audio scroll start');
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('task-selection-audio_understanding')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    print('AI_SETTINGS_DIAG T2 audio scroll complete; settle start');
    await _pumpUntilUiSettled(tester);
    print('AI_SETTINGS_DIAG T2 audio settle complete');
    final audio = tester.widget<DropdownButton<String>>(
      find.descendant(
        of: find.byKey(const ValueKey('task-selection-audio_understanding')),
        matching: find.byType(DropdownButton<String>),
      ),
    );
    expect(audio.items!.map((item) => item.value),
        contains('__inherit_text__'));

    print('AI_SETTINGS_DIAG T2 clear-text expected rejection start');
    await expectLater(
      repository.clearTaskSelection(AiTaskKind.textReasoning),
      throwsA(isA<StateError>()),
    );
    print('AI_SETTINGS_DIAG T2 expected rejection complete; clear image start');
    await repository.clearTaskSelection(AiTaskKind.imageUnderstanding);
    print('AI_SETTINGS_DIAG T2 clear image complete; clear audio start');
    await repository.clearTaskSelection(AiTaskKind.audioUnderstanding);
    print('AI_SETTINGS_DIAG T2 clear audio complete; clear text start');
    await repository.clearTaskSelection(AiTaskKind.textReasoning);
    print('AI_SETTINGS_DIAG T2 all clear operations complete');
    expect(await repository.getTaskSelection(AiTaskKind.textReasoning), isNull);
  });

  testWidgets(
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
    await repository.saveProvider(providerA);
    await repository.saveProvider(providerB);
    await repository.saveModelConfig(AiModelConfig(
      modelConfigId: 'model-a',
      displayName: 'Model A',
      taskKind: AiTaskKind.textReasoning,
      runtimeKind: AiRuntimeKind.cloud,
      modelIdentifier: 'model-a-id',
      providerId: providerA.providerId,
      apiProtocolId: 'chat-completions-v1',
      contextWindowTokens: 32768,
      maxOutputTokens: 4096,
    ));
    await repository.saveProvider(AiProviderConfig(
      providerId: providerA.providerId,
      displayName: providerA.displayName,
      protocolAdapterId: providerA.protocolAdapterId,
      baseUrl: providerA.baseUrl,
      enabled: false,
    ));

    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
      ),
    ));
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

    expect((await repository.getModelConfig('model-a'))?.providerId,
        providerB.providerId);
    expect(tester.takeException(), isNull);
  });

  testWidgets('disabled models and models bound to disabled providers are not selectable',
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
    await repository.saveProvider(providerA);
    await repository.saveProvider(providerB);
    await repository.saveModelConfig(AiModelConfig(
      modelConfigId: 'model-current',
      displayName: 'Current valid model',
      taskKind: AiTaskKind.textReasoning,
      runtimeKind: AiRuntimeKind.cloud,
      modelIdentifier: 'model-current-id',
      providerId: providerA.providerId,
      apiProtocolId: 'chat-completions-v1',
      contextWindowTokens: 32768,
      maxOutputTokens: 4096,
    ));
    await repository.saveModelConfig(AiModelConfig(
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
    ));
    await repository.saveModelConfig(AiModelConfig(
      modelConfigId: 'model-provider-disabled',
      displayName: 'Provider disabled model',
      taskKind: AiTaskKind.textReasoning,
      runtimeKind: AiRuntimeKind.cloud,
      modelIdentifier: 'model-provider-disabled-id',
      providerId: providerB.providerId,
      apiProtocolId: 'chat-completions-v1',
      contextWindowTokens: 32768,
      maxOutputTokens: 4096,
    ));

    final missingProvider = AiProviderConfig(
      providerId: 'provider-missing',
      displayName: 'Provider Missing',
      protocolAdapterId: 'chat-missing',
      baseUrl: 'https://missing.example.test/v1',
    );
    await repository.saveProvider(missingProvider);
    await repository.saveModelConfig(AiModelConfig(
      modelConfigId: 'model-provider-missing',
      displayName: 'Provider missing model',
      taskKind: AiTaskKind.textReasoning,
      runtimeKind: AiRuntimeKind.cloud,
      modelIdentifier: 'model-provider-missing-id',
      providerId: missingProvider.providerId,
      apiProtocolId: 'chat-completions-v1',
      contextWindowTokens: 32768,
      maxOutputTokens: 4096,
    ));
    // Simulate a restored/corrupt configuration whose Provider row is absent.
    // The Repository correctly prevents deleting an in-use Provider through
    // its public delete API; this raw DB removal exercises the stale-reference
    // fail-closed UI path without weakening that Repository invariant.
    final db = await DatabaseHelper.instance.database;
    await db.delete(
      'ai_provider_configs',
      where: 'provider_id = ?',
      whereArgs: [missingProvider.providerId],
    );
    await repository.saveProvider(AiProviderConfig(
      providerId: providerB.providerId,
      displayName: providerB.displayName,
      protocolAdapterId: providerB.protocolAdapterId,
      baseUrl: providerB.baseUrl,
      enabled: false,
    ));
    await repository.saveTaskSelection(AiTaskModelSelection(
      taskKind: AiTaskKind.textReasoning,
      selectionMode: AiTaskModelSelectionMode.explicit,
      modelConfigId: 'model-current',
    ));

    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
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

  testWidgets('new cloud model requires an explicit provider selection',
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
    await repository.saveProvider(providerA);
    await repository.saveProvider(providerB);

    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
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
    expect(await repository.listModelConfigs(), isEmpty);

    await tester.tap(find.byKey(const ValueKey('model-provider')));
    await _pumpUntilUiSettled(tester);
    await tester.tap(find.text('Provider B').last);
    await _pumpUntilUiSettled(tester);
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await _pumpUntilUiSettled(tester);
    expect(find.text('请输入正整数'), findsNWidgets(2));
    expect(await repository.listModelConfigs(), isEmpty);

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

    final saved = await repository.listModelConfigs();
    expect(saved, hasLength(1));
    expect(saved.single.providerId, providerB.providerId);
    expect(saved.single.contextWindowTokens, 32768);
    expect(saved.single.maxOutputTokens, 4096);
    expect(tester.takeException(), isNull);
  });

  testWidgets('embedding and reranker limits require explicit model metadata',
      (tester) async {
    final provider = AiProviderConfig(
      providerId: 'provider-retrieval',
      displayName: 'Retrieval Provider',
      protocolAdapterId: 'retrieval-adapter',
      baseUrl: 'https://retrieval.example.test/v1',
    );
    await repository.saveProvider(provider);

    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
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
    expect(find.text('请选择归一化策略'), findsOneWidget);
    expect(await repository.listModelConfigs(), isEmpty);

    await tester.enterText(find.byKey(const ValueKey('model-max-input')), '8192');
    await tester.enterText(
      find.byKey(const ValueKey('model-embedding-dimension')),
      '1536',
    );
    await tester.enterText(
      find.byKey(const ValueKey('model-max-batch-items')),
      '32',
    );
    await tester.tap(find.byKey(const ValueKey('model-embedding-normalization')));
    await _pumpUntilUiSettled(tester);
    await tester.tap(find.text('L2').last);
    await _pumpUntilUiSettled(tester);
    await tester.tap(find.widgetWithText(FilledButton, '保存'));
    await _pumpUntilUiSettled(tester);

    var models = await repository.listModelConfigs();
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
    expect(await repository.listModelConfigs(), hasLength(1));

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

    models = await repository.listModelConfigs();
    expect(models, hasLength(2));
    final reranker =
        models.singleWhere((model) => model.taskKind == AiTaskKind.reranking);
    expect(reranker.maxInputTokens, 4096);
    expect(reranker.maxCandidates, 50);
    expect(reranker.maxCandidateTokens, 1024);
    expect(reranker.outputProtocolId, 'rerank-output-v1');
    expect(tester.takeException(), isNull);
  });

  testWidgets('missing current provider stays visible disabled and can be rebound',
      (tester) async {
    const missingProviderId = 'provider-no-longer-present';
    final validProvider = AiProviderConfig(
      providerId: 'provider-replacement',
      displayName: 'Replacement provider',
      protocolAdapterId: 'adapter-replacement',
      baseUrl: 'https://replacement.example.test/v1',
    );
    await repository.saveProvider(validProvider);
    await repository.saveProvider(AiProviderConfig(
      providerId: missingProviderId,
      displayName: 'Old provider',
      protocolAdapterId: 'adapter-old',
      baseUrl: 'https://old.example.test/v1',
    ));
    await repository.saveModelConfig(AiModelConfig(
      modelConfigId: 'model-orphan-provider',
      displayName: 'Orphan provider model',
      taskKind: AiTaskKind.textReasoning,
      runtimeKind: AiRuntimeKind.cloud,
      modelIdentifier: 'orphan-model-id',
      providerId: missingProviderId,
      apiProtocolId: 'chat-completions-v1',
      contextWindowTokens: 32768,
      maxOutputTokens: 4096,
    ));
    final db = await DatabaseHelper.instance.database;
    await db.delete(
      'ai_provider_configs',
      where: 'provider_id = ?',
      whereArgs: [missingProviderId],
    );

    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
      ),
    ));
    await _pumpUntilUiSettled(tester);
    expect(tester.takeException(), isNull);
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

    final rebound = await repository.getModelConfig('model-orphan-provider');
    expect(rebound?.providerId, validProvider.providerId);
    expect(tester.takeException(), isNull);
  });

  testWidgets('stale image inheritance remains visible but disabled when text model is disabled',
      (tester) async {
    final provider = AiProviderConfig(
      providerId: 'provider-text',
      displayName: 'Text provider',
      protocolAdapterId: 'chat-text',
      baseUrl: 'https://text.example.test/v1',
    );
    await repository.saveProvider(provider);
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
    await repository.saveModelConfig(enabledTextModel);
    await repository.saveTaskSelection(AiTaskModelSelection(
      taskKind: AiTaskKind.textReasoning,
      selectionMode: AiTaskModelSelectionMode.explicit,
      modelConfigId: enabledTextModel.modelConfigId,
    ));
    await repository.saveTaskSelection(AiTaskModelSelection(
      taskKind: AiTaskKind.imageUnderstanding,
      selectionMode: AiTaskModelSelectionMode.inheritTextReasoning,
    ));
    await repository.saveModelConfig(AiModelConfig(
      modelConfigId: enabledTextModel.modelConfigId,
      displayName: enabledTextModel.displayName,
      taskKind: enabledTextModel.taskKind,
      runtimeKind: enabledTextModel.runtimeKind,
      modelIdentifier: enabledTextModel.modelIdentifier,
      providerId: enabledTextModel.providerId,
      apiProtocolId: enabledTextModel.apiProtocolId,
      enabled: false,
      contextWindowTokens: enabledTextModel.contextWindowTokens,
      maxOutputTokens: enabledTextModel.maxOutputTokens,
    ));

    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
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

  testWidgets('configuration page states it does not probe providers',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: AiModelSettingsScreen(
        repository: repository,
        credentialVault: vault,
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
