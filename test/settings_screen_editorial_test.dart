import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:nihaisha_app/data/ai_model_config_repository.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/data/settings_repository.dart';
import 'package:nihaisha_app/licensing/license_platform.dart';
import 'package:nihaisha_app/licensing/license_verifier.dart';
import 'package:nihaisha_app/models/ai_local_model_asset.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/screens/settings_screen.dart';
import 'package:nihaisha_app/services/entitlement_service.dart';
import 'package:nihaisha_app/theme/app_colors.dart';


Future<void> _scrollToAiSettings(WidgetTester tester) async {
  final list = find.byType(ListView).first;
  for (var attempt = 0; attempt < 6; attempt++) {
    if (find.text('\u4f7f\u7528 AI').evaluate().isNotEmpty) return;
    await tester.drag(list, const Offset(0, -360));
    await tester.pumpAndSettle();
  }
  expect(find.text('\u4f7f\u7528 AI'), findsWidgets);
}

Future<void> _scrollToSettingsEntry(
  WidgetTester tester,
  String label,
) async {
  final list = find.byType(ListView).first;
  final target = find.text(label);
  for (var attempt = 0; attempt < 10; attempt++) {
    if (target.evaluate().isNotEmpty) {
      await tester.ensureVisible(target);
      // LocalAiBackendSettingsTile can expose an indeterminate loading animation.
      // Wait for the finite scroll motion without requiring every ticker to stop.
      await tester.pump(const Duration(milliseconds: 300));
      return;
    }
    await tester.drag(list, const Offset(0, -240));
    await tester.pump(const Duration(milliseconds: 300));
  }
  expect(target, findsOneWidget);
}

Future<bool> _selectCloudAiAndAcknowledge(WidgetTester tester) async {
  final cloudRuntime = find.text('云端 AI');
  await tester.ensureVisible(cloudRuntime);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(cloudRuntime);
  await tester.pumpAndSettle();

  final disclosure = find.text('云端 AI 数据提示');
  final shown = disclosure.evaluate().isNotEmpty;
  if (shown) {
    final acknowledge = find.text('我知道了');
    expect(acknowledge, findsOneWidget);
    await tester.tap(acknowledge);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await SettingsRepository.instance.load();
    });
    await tester.pumpAndSettle();
  }

  expect(find.text('云端 AI 数据提示'), findsNothing);
  expect(find.text('我知道了'), findsNothing);
  expect(find.text('云端 AI 配置'), findsOneWidget,
      reason: 'Acknowledging the one-time disclosure must complete the Cloud runtime switch');
  return shown;
}

Future<void> _pumpAuthorizedSettingsWithAiEnabled(
  WidgetTester tester,
) async {
  final entitlement = _FixedEntitlementService(
    EntitlementSnapshot(
      status: EntitlementServiceStatus.active,
      aiAccess: true,
    ),
  );
  await tester.runAsync(() async {
    await SettingsRepository.instance.load();
    await SettingsRepository.instance.setAiEnabled(false);
    await SettingsRepository.instance.setCloudDisclosureAcknowledged(false);
  });

  await tester.pumpWidget(MaterialApp(
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: AppColors.colorSchemeFor(Brightness.light),
      extensions: [AppColors.light],
    ),
    home: EntitlementServiceScope(
      service: entitlement,
      child: SettingsScreen(
        aiModelSettingsAsyncExecutor: <T>(operation) async => <Object>[
          <AiProviderConfig>[],
          <AiModelConfig>[],
          <AiLocalModelAsset>[],
          <AiTaskModelSelection>[],
        ] as T,
      ),
    ),
  ));
  await tester.pump();
  await _scrollToAiSettings(tester);

  final toggle = find.byWidgetPredicate(
    (widget) => widget is SwitchListTile &&
        widget.title is Text &&
        (widget.title as Text).data == '\u4f7f\u7528 AI',
  );
  await tester.tap(toggle);
  await tester.pump();
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
  });
  await tester.pumpAndSettle();
  expect(SettingsRepository.instance.aiEnabled, isTrue);
  expect(find.text('AI 运行方式'), findsOneWidget);
  expect(find.text('本地 AI 配置'), findsNothing);
  await tester.tap(find.text('本地 AI'));
  await tester.pump();
  expect(find.text('本地 AI 配置'), findsOneWidget);
}

class _UnusedLicensePlatform implements LicensePlatform {
  @override
  Future<String?> readActiveToken() async => null;

  @override
  Future<void> writeActiveTokenAtomically(String token) async {}

  @override
  Future<void> deleteActiveToken() async {}

  @override
  Future<DeviceKeyInfo> getDeviceKey() async =>
      throw const LicensePlatformFailure('NOT_USED');

  @override
  Future<DeviceKeyInfo> createDeviceKeyForActivation() async =>
      throw const LicensePlatformFailure('NOT_USED');

  @override
  Future<String> signActivationRequest(String payloadBase64Url) async => '';

  @override
  Future<DeviceKeyInfo> checkPrivateKeyUsability() async =>
      throw const LicensePlatformFailure('NOT_USED');
}

class _FixedEntitlementService extends EntitlementService {
  _FixedEntitlementService(EntitlementSnapshot value)
      : _value = value,
        super(
          platform: _UnusedLicensePlatform(),
          verifier: LicenseVerifier(keyRing: LicenseKeyRing(keys: const [])),
        );

  EntitlementSnapshot _value;

  @override
  EntitlementSnapshot get snapshot => _value;

  void setSnapshot(EntitlementSnapshot value) {
    _value = value;
    notifyListeners();
  }
}

void main() {

  testWidgets(
      'hides the Pro authorization section after active ai_access is confirmed',
      (tester) async {
    await _pumpAuthorizedSettingsWithAiEnabled(tester);
    await _scrollToSettingsEntry(tester, '紫微斗数排盘');

    expect(find.text('专业版授权'), findsNothing);
    expect(find.text('研纪专业版'), findsNothing);
    expect(find.text('生成设备激活申请'), findsNothing);
    expect(find.text('授权令牌'), findsNothing);
    expect(find.text('验证并安装授权'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'nested SettingsScreen delegates keyboard inset resize to outer scaffold',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: const SettingsScreen(resizeToAvoidBottomInset: false),
    ));
    final scaffold = tester.widget<Scaffold>(
      find.descendant(
        of: find.byType(SettingsScreen),
        matching: find.byType(Scaffold),
      ).first,
    );
    expect(scaffold.resizeToAvoidBottomInset, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'license token field remains above the keyboard in the nested Settings tab',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);

    final entitlement = _FixedEntitlementService(
      EntitlementSnapshot(
        status: EntitlementServiceStatus.unlicensed,
        aiAccess: false,
      ),
    );
    await tester.runAsync(() async {
      await SettingsRepository.instance.load();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: AppColors.colorSchemeFor(Brightness.light),
          extensions: [AppColors.light],
        ),
        home: Scaffold(
          resizeToAvoidBottomInset: true,
          body: EntitlementServiceScope(
            service: entitlement,
            child: const SettingsScreen(resizeToAvoidBottomInset: false),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final tokenField = find.byType(TextField);
    final settingsList = find.byType(ListView).first;
    for (var attempt = 0; attempt < 8 && tokenField.evaluate().isEmpty; attempt++) {
      await tester.drag(settingsList, const Offset(0, -320));
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(tokenField, findsOneWidget);
    await tester.ensureVisible(tokenField);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(tokenField);
    await tester.pump();

    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pumpAndSettle();

    final fieldBottom = tester.getRect(tokenField).bottom;
    expect(
      fieldBottom,
      lessThanOrEqualTo(480),
      reason: 'The outer tab scaffold must resize for the keyboard while the '
          'nested Settings scaffold delegates inset handling.',
    );
    expect(tester.takeException(), isNull);
    entitlement.dispose();
  });
  setUpAll(() {
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    DatabaseHelper.configureTestDatabase(
      'settings_editorial_${DateTime.now().microsecondsSinceEpoch}.db',
      factory: databaseFactoryFfi,
    );
  });

  tearDown(() async {
    await DatabaseHelper.closeTestDatabase();
  });

  testWidgets('设置页在402dp与200%字号下不溢出且主题选项持久化',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(402, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.runAsync(() async {
      await SettingsRepository.instance.load();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: AppColors.colorSchemeFor(Brightness.light),
          extensions: [AppColors.light],
        ),
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(402, 900),
            textScaler: TextScaler.linear(2),
          ),
          child: const SettingsScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(seconds: 1));
    });
    for (var frame = 0; frame < 8; frame++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(find.text('外观'), findsOneWidget);
    expect(find.text('字体大小'), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('深色'));
    await tester.tap(find.text('深色'));
    for (var frame = 0; frame < 8; frame++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });

    expect(SettingsRepository.instance.themeMode, ThemeMode.dark);
    expect(
      await tester.runAsync(
        () => DatabaseHelper.instance.getSetting('theme_mode'),
      ),
      'dark',
    );
    expect(tester.takeException(), isNull);
  });


  testWidgets('设置页在775dp深色主题与200%字号下保持可读', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(775, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.runAsync(() async {
      await SettingsRepository.instance.load();
      await SettingsRepository.instance.setThemeMode(ThemeMode.dark);
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: AppColors.colorSchemeFor(Brightness.dark),
          extensions: [AppColors.dark],
        ),
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(775, 900),
            textScaler: TextScaler.linear(2),
          ),
          child: const SettingsScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(seconds: 1));
    });
    for (var frame = 0; frame < 8; frame++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text('设置'), findsOneWidget);
    expect(find.text('外观'), findsOneWidget);
    expect(find.text('字体大小'), findsOneWidget);
    expect(find.text('深色'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('未取得专业版授权时不允许开启 AI，且隐藏本地和云端子设置', (tester) async {
    await tester.runAsync(() async {
      await SettingsRepository.instance.load();
      await SettingsRepository.instance.setAiEnabled(false);
    });

    await tester.pumpWidget(
      const MaterialApp(home: SettingsScreen()),
    );
    await tester.pump();

    await _scrollToAiSettings(tester);
    final toggle = find.byWidgetPredicate(
      (widget) => widget is SwitchListTile &&
          widget.title is Text &&
          (widget.title as Text).data == '使用 AI',
    );
    expect(toggle, findsOneWidget);
    expect(find.text('本地 AI'), findsNothing);
    expect(find.text('云端 AI'), findsNothing);
    expect(find.text('云端供应商与模型'), findsNothing);

    expect(find.text('\u4f7f\u7528 AI \u9700\u8981\u4e13\u4e1a\u7248\u6388\u6743\uff0c\u70b9\u51fb\u53ef\u67e5\u770b\u63d0\u793a\u3002'), findsOneWidget);
    await tester.tap(toggle);
    await tester.pump();

    expect(find.text('使用 AI 需要专业版授权，请先在“专业版授权”中激活。'), findsOneWidget);
    expect(SettingsRepository.instance.aiEnabled, isFalse);
    expect(find.text('本地 AI'), findsNothing);
    expect(find.text('云端 AI'), findsNothing);
  });

  testWidgets('旧用户已存储开启偏好但授权未生效时仍隐藏 AI 子设置', (tester) async {
    await tester.runAsync(() async {
      await SettingsRepository.instance.load();
      await SettingsRepository.instance.setAiEnabled(true);
    });

    await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
    await tester.pump();
    await _scrollToAiSettings(tester);

    final toggle = tester.widget<SwitchListTile>(find.byWidgetPredicate(
      (widget) => widget is SwitchListTile &&
          widget.title is Text &&
          (widget.title as Text).data == '使用 AI',
    ));
    expect(toggle.value, isFalse);
    expect(find.text('本地 AI'), findsNothing);
    expect(find.text('云端 AI'), findsNothing);
  });

  testWidgets('已取得 ai_access 的用户直接开启，但必须主动选择运行方式后才显示配置', (tester) async {
    final entitlement = _FixedEntitlementService(
      EntitlementSnapshot(
        status: EntitlementServiceStatus.unlicensed,
        aiAccess: false,
      ),
    );
    await tester.runAsync(() async {
      await SettingsRepository.instance.load();
      await SettingsRepository.instance.setAiEnabled(false);
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: AppColors.colorSchemeFor(Brightness.light),
          extensions: [AppColors.light],
        ),
        home: EntitlementServiceScope(
          service: entitlement,
          child: const SettingsScreen(),
        ),
      ),
    );
    await tester.pump();
    await _scrollToAiSettings(tester);
    entitlement.setSnapshot(
      EntitlementSnapshot(
        status: EntitlementServiceStatus.active,
        aiAccess: true,
      ),
    );
    await tester.pump();

    final toggle = find.byWidgetPredicate(
      (widget) => widget is SwitchListTile &&
          widget.title is Text &&
          (widget.title as Text).data == '使用 AI',
    );
    await tester.tap(toggle);
    await tester.pump();
    await tester.drag(find.byType(ListView).first, const Offset(0, -300));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });

    expect(SettingsRepository.instance.aiEnabled, isTrue);
    expect(
      find.text('启用 AI 学习与辅助功能；关闭后保留模型配置、本地模型和凭证。'),
      findsOneWidget,
    );
    expect(find.text('AI 运行方式'), findsOneWidget);
    expect(find.text('本地 AI'), findsOneWidget);
    expect(find.text('云端 AI'), findsOneWidget);
    expect(find.text('本地 AI 配置'), findsNothing);
    expect(find.text('云端 AI 配置'), findsNothing);
    expect(find.text('本地模型配置'), findsNothing);
    expect(find.text('云端供应商与模型'), findsNothing);
    expect(
      find.text('请选择本地 AI 或云端 AI，再显示对应的配置入口。'),
      findsNothing,
    );
    expect(
      find.text('本地模型使用固定配置；云端模型和供应商仅在选择云端 AI 时单独管理。'),
      findsNothing,
    );

    await tester.tap(find.text('本地 AI'));
    await tester.pump();
    expect(find.text('本地 AI 配置'), findsOneWidget);
    expect(find.text('本地模型配置'), findsWidgets);
    expect(find.text('云端 AI 配置'), findsNothing);
    expect(
      find.text('本地模型使用固定配置；云端模型和供应商仅在选择云端 AI 时单独管理。'),
      findsNothing,
    );

    final disclosureShown =
        await _selectCloudAiAndAcknowledge(tester);
    expect(disclosureShown, isTrue,
        reason: 'The first Cloud runtime selection must show the one-time disclosure');
    expect(find.text('云端 AI 配置'), findsOneWidget);
    await tester.runAsync(() async {
      await SettingsRepository.instance.load();
    });
    expect(SettingsRepository.instance.cloudDisclosureAcknowledged, isTrue);
    expect(find.text('云端供应商与模型'), findsOneWidget);
    expect(find.text('本地 AI 配置'), findsNothing);
    expect(find.text('本地模型配置'), findsNothing);

    await tester.tap(find.text('本地 AI'));
    await tester.pump();
    expect(find.text('本地 AI 配置'), findsOneWidget);
    expect(find.text('云端 AI 配置'), findsNothing);
    final repeatedDisclosureShown =
        await _selectCloudAiAndAcknowledge(tester);
    expect(repeatedDisclosureShown, isFalse,
        reason: 'Acknowledged Cloud disclosure must not be shown again');
    expect(find.textContaining('需要专业版授权'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('本地模型入口只打开本地设置范围', (tester) async {
    await _pumpAuthorizedSettingsWithAiEnabled(tester);
    await _scrollToSettingsEntry(tester, '本地模型配置');
    expect(find.text('导入与加载固定的 Gemma 4 E4B 本地模型'), findsOneWidget);
    expect(find.textContaining('EmbeddingGemma'), findsNothing);
    await tester.tap(find.text('本地模型配置'));
    // Local E4B backend status has an indeterminate loading indicator.
    // Advance the route without waiting for that ticker to stop.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    // The Native status query may remain queued behind a long-running AI task.
    // Advance the bounded timeout so the route test leaves no pending fake timer.
    await tester.pump(const Duration(seconds: 9));
    await tester.pump();

    expect(find.text('本地 AI 模型配置'), findsOneWidget);
    expect(find.text('本地模型配置'), findsWidgets);
    expect(find.text('云端供应商连接'), findsNothing);
    expect(find.byKey(const ValueKey('add-provider')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('云端供应商入口只打开云端设置范围', (tester) async {
    await _pumpAuthorizedSettingsWithAiEnabled(tester);
    await _scrollToSettingsEntry(tester, '云端 AI');
    await _selectCloudAiAndAcknowledge(tester);
    await _scrollToSettingsEntry(tester, '云端供应商与模型');
    await tester.tap(find.text('云端供应商与模型'));
    // Avoid waiting for an indeterminate async status animation on the route.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    expect(find.text('云端 AI 供应商与模型'), findsOneWidget);
    expect(find.text('云端供应商连接'), findsOneWidget);
    expect(find.byKey(const ValueKey('add-provider')), findsOneWidget);
    expect(find.text('本地模型配置'), findsNothing);
    expect(find.text('本地模型导入尚未开放'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('关闭 AI 隐藏运行方式并保留本地模型、云端模型及供应商配置',
      (tester) async {
    final repository = AiModelConfigRepository();
    final entitlement = _FixedEntitlementService(
      EntitlementSnapshot(
        status: EntitlementServiceStatus.active,
        aiAccess: true,
      ),
    );

    await tester.runAsync(() async {
      await SettingsRepository.instance.load();
      await SettingsRepository.instance.setAiEnabled(false);
      await SettingsRepository.instance.setCloudDisclosureAcknowledged(false);
      await repository.saveLocalAsset(AiLocalModelAsset(
        localAssetId: 'settings-toggle-local-asset',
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
      ));
      await repository.saveModelConfig(AiModelConfig(
        modelConfigId: 'settings-toggle-local-model',
        displayName: 'Local E4B',
        taskKind: AiTaskKind.textReasoning,
        runtimeKind: AiRuntimeKind.local,
        modelIdentifier: 'gemma-e4b-local',
        modelFingerprint: 'a' * 64,
        localAssetId: 'settings-toggle-local-asset',
        contextWindowTokens: 4096,
        maxOutputTokens: 512,
      ));
      await repository.saveProvider(AiProviderConfig(
        providerId: 'settings-toggle-cloud-provider',
        displayName: 'Cloud Provider',
        protocolAdapterId: 'settings-toggle-chat-v1',
        baseUrl: 'https://settings-toggle.example.test/v1',
      ));
      await repository.saveModelConfig(AiModelConfig(
        modelConfigId: 'settings-toggle-cloud-model',
        displayName: 'Cloud Model',
        taskKind: AiTaskKind.textReasoning,
        runtimeKind: AiRuntimeKind.cloud,
        modelIdentifier: 'cloud-model-id',
        providerId: 'settings-toggle-cloud-provider',
        apiProtocolId: 'settings-toggle-chat-v1',
        contextWindowTokens: 8192,
        maxOutputTokens: 1024,
      ));
    });

    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: AppColors.colorSchemeFor(Brightness.light),
        extensions: [AppColors.light],
      ),
      home: EntitlementServiceScope(
        service: entitlement,
        child: const SettingsScreen(),
      ),
    ));
    await tester.pump();
    await _scrollToAiSettings(tester);

    final toggle = find.byWidgetPredicate(
      (widget) => widget is SwitchListTile &&
          widget.title is Text &&
          (widget.title as Text).data == '使用 AI',
    );
    await tester.tap(toggle);
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });

    expect(SettingsRepository.instance.aiEnabled, isTrue);
    expect(find.text('AI 运行方式'), findsOneWidget);
    await _selectCloudAiAndAcknowledge(tester);
    expect(find.text('云端 AI 配置'), findsOneWidget);

    final aiSwitch = find.byWidgetPredicate(
      (widget) => widget is SwitchListTile &&
          widget.title is Text &&
          (widget.title as Text).data == '使用 AI',
    );
    final settingsList = find.byType(ListView).first;
    for (var attempt = 0;
        attempt < 10 && aiSwitch.evaluate().isEmpty;
        attempt++) {
      // Cloud configuration is lower in the same settings list. Return to the
      // AI toggle without depending on a lazily built off-screen child.
      await tester.drag(settingsList, const Offset(0, 360));
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(aiSwitch, findsOneWidget);
    await tester.ensureVisible(aiSwitch);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(aiSwitch);
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });

    expect(SettingsRepository.instance.aiEnabled, isFalse);
    expect(find.text('AI 运行方式'), findsNothing);
    expect(find.text('本地 AI 配置'), findsNothing);
    expect(find.text('云端 AI 配置'), findsNothing);
    expect(find.text('本地模型配置'), findsNothing);
    expect(find.text('云端供应商与模型'), findsNothing);

    final preserved = await tester.runAsync(() async => (
          providers: await repository.listProviders(),
          models: await repository.listModelConfigs(),
          assets: await repository.listLocalAssets(),
        ));
    expect(preserved?.providers.map((provider) => provider.providerId),
        contains('settings-toggle-cloud-provider'));
    expect(preserved?.models.map((model) => model.modelConfigId),
        containsAll([
          'settings-toggle-local-model',
          'settings-toggle-cloud-model',
        ]));
    expect(preserved?.assets.map((asset) => asset.localAssetId),
        contains('settings-toggle-local-asset'));
    expect(tester.takeException(), isNull);
  });

}
