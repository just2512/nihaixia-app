import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/data/settings_repository.dart';
import 'package:nihaisha_app/licensing/license_model.dart';
import 'package:nihaisha_app/licensing/license_platform.dart';
import 'package:nihaisha_app/licensing/license_verifier.dart';
import 'package:nihaisha_app/services/entitlement_service.dart';
import 'package:nihaisha_app/screens/settings_screen.dart';
import 'package:nihaisha_app/theme/app_colors.dart';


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

  final EntitlementSnapshot _value;

  @override
  EntitlementSnapshot get snapshot => _value;
}

void main() {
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

  testWidgets('璁剧疆椤靛湪402dp涓?00%瀛楀彿涓嬩笉婧㈠嚭涓斾富棰橀€夐」鎸佷箙鍖?,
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

    expect(find.text('澶栬'), findsOneWidget);
    expect(find.text('瀛椾綋澶у皬'), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('娣辫壊'));
    await tester.tap(find.text('娣辫壊'));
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


  testWidgets('璁剧疆椤靛湪775dp娣辫壊涓婚涓?00%瀛楀彿涓嬩繚鎸佸彲璇?, (tester) async {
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
    expect(find.text('璁剧疆'), findsOneWidget);
    expect(find.text('澶栬'), findsOneWidget);
    expect(find.text('瀛椾綋澶у皬'), findsOneWidget);
    expect(find.text('娣辫壊'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('鏈彇寰椾笓涓氱増鎺堟潈鏃朵笉鍏佽寮€鍚?AI锛屼笖闅愯棌鏈湴鍜屼簯绔瓙璁剧疆', (tester) async {
    await tester.runAsync(() async {
      await SettingsRepository.instance.load();
      await SettingsRepository.instance.setAiEnabled(false);
    });

    await tester.pumpWidget(
      const MaterialApp(home: SettingsScreen()),
    );
    await tester.pump();

    await tester.scrollUntilVisible(
      find.text('浣跨敤 AI').last,
      220,
      scrollable: find.byType(Scrollable).first,
    );
    final toggle = find.byWidgetPredicate(
      (widget) => widget is SwitchListTile &&
          widget.title is Text &&
          (widget.title as Text).data == '浣跨敤 AI',
    );
    expect(toggle, findsOneWidget);
    expect(find.text('鏈湴 AI'), findsNothing);
    expect(find.text('浜戠 AI'), findsNothing);
    expect(find.text('浜戠渚涘簲鍟嗕笌妯″瀷'), findsNothing);

    await tester.tap(toggle);
    await tester.pump();

    expect(find.textContaining('浣跨敤 AI 闇€瑕佷笓涓氱増鎺堟潈'), findsOneWidget);
    expect(SettingsRepository.instance.aiEnabled, isFalse);
    expect(find.text('鏈湴 AI'), findsNothing);
    expect(find.text('浜戠 AI'), findsNothing);
  });

  testWidgets('鏃х敤鎴峰凡瀛樺偍寮€鍚亸濂戒絾鎺堟潈鏈敓鏁堟椂浠嶉殣钘?AI 瀛愯缃?, (tester) async {
    await tester.runAsync(() async {
      await SettingsRepository.instance.load();
      await SettingsRepository.instance.setAiEnabled(true);
    });

    await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('浣跨敤 AI').last,
      220,
      scrollable: find.byType(Scrollable).first,
    );

    final toggle = tester.widget<SwitchListTile>(find.byWidgetPredicate(
      (widget) => widget is SwitchListTile &&
          widget.title is Text &&
          (widget.title as Text).data == '浣跨敤 AI',
    ));
    expect(toggle.value, isFalse);
    expect(find.text('鏈湴 AI'), findsNothing);
    expect(find.text('浜戠 AI'), findsNothing);
  });

  testWidgets('宸插彇寰?ai_access 鐨勭敤鎴风偣鍑诲悗鐩存帴寮€鍚苟鏄剧ず鏈湴涓庝簯绔€夐」', (tester) async {
    final entitlement = _FixedEntitlementService(
      EntitlementSnapshot(
        status: EntitlementServiceStatus.active,
        aiAccess: true,
      ),
    );
    await tester.runAsync(() async {
      await SettingsRepository.instance.load();
      await SettingsRepository.instance.setAiEnabled(false);
    });

    await tester.pumpWidget(
      MaterialApp(
        home: EntitlementServiceScope(
          service: entitlement,
          child: const SettingsScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('浣跨敤 AI').last,
      220,
      scrollable: find.byType(Scrollable).first,
    );

    final toggle = find.byWidgetPredicate(
      (widget) => widget is SwitchListTile &&
          widget.title is Text &&
          (widget.title as Text).data == '浣跨敤 AI',
    );
    await tester.tap(toggle);
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });

    expect(SettingsRepository.instance.aiEnabled, isTrue);
    expect(find.text('鏈湴 AI'), findsOneWidget);
    expect(find.text('浜戠 AI'), findsOneWidget);
    expect(find.text('浜戠渚涘簲鍟嗕笌妯″瀷'), findsOneWidget);
    expect(find.textContaining('闇€瑕佷笓涓氱増鎺堟潈'), findsNothing);
    expect(tester.takeException(), isNull);
  });

}

