import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:nihaisha_app/data/acupoint_repository.dart';
import 'package:nihaisha_app/data/acupuncture_repository.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/data/formula_repository.dart';
import 'package:nihaisha_app/data/herb_repository.dart';
import 'package:nihaisha_app/data/settings_repository.dart';
import 'package:nihaisha_app/data/zhenjiu_lecture_index.dart';
import 'package:nihaisha_app/data/bencao_lecture_index.dart';
import 'package:nihaisha_app/models/bookmark.dart';
import 'package:nihaisha_app/licensing/license_platform.dart';
import 'package:nihaisha_app/licensing/license_verifier.dart';
import 'package:nihaisha_app/screens/acupuncture_screen.dart';
import 'package:nihaisha_app/screens/assistant_history_screen.dart';
import 'package:nihaisha_app/screens/bookmarks_screen.dart';
import 'package:nihaisha_app/screens/chenggu_bone_screen.dart';
import 'package:nihaisha_app/screens/huangdi_siji_screen.dart';
import 'package:nihaisha_app/screens/meihua_screen.dart';
import 'package:nihaisha_app/screens/minggua_calculator_screen.dart';
import 'package:nihaisha_app/screens/settings_screen.dart';
import 'package:nihaisha_app/screens/shousheng_debt_screen.dart';
import 'package:nihaisha_app/screens/xiaoliuren_screen.dart';
import 'package:nihaisha_app/screens/sanshan_lingqian_screen.dart';
import 'package:nihaisha_app/screens/ziwuliuzhu_screen.dart';
import 'package:nihaisha_app/screens/acupoint_detail_screen.dart';
import 'package:nihaisha_app/screens/herb_detail_screen.dart';
import 'package:nihaisha_app/services/entitlement_service.dart';
import 'package:nihaisha_app/theme/app_colors.dart';

var _databaseSequence = 0;

class _Scenario {
  const _Scenario(
    this.label, {
    required this.size,
    this.scale = 1.0,
    this.brightness = Brightness.light,
    this.bottomInset = 0,
    this.topPadding = 0,
    this.bottomPadding = 0,
  });

  final String label;
  final Size size;
  final double scale;
  final Brightness brightness;
  final double bottomInset;
  final double topPadding;
  final double bottomPadding;
}

Widget _app(
  Widget home, {
  required Brightness brightness,
  required double scale,
}) {
  final tokens =
      brightness == Brightness.dark ? AppColors.dark : AppColors.light;
  return MaterialApp(
    key: UniqueKey(),
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: AppColors.colorSchemeFor(brightness),
      extensions: [tokens],
      cardTheme: const CardThemeData(elevation: 0),
    ),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(scale),
      ),
      child: child!,
    ),
    home: home,
  );
}

Future<void> _pumpScene(
  WidgetTester tester,
  _Scenario scenario,
  Widget home,
) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = scenario.size;
  tester.view.viewInsets = FakeViewPadding(bottom: scenario.bottomInset);
  tester.view.padding = FakeViewPadding(
    top: scenario.topPadding,
    bottom: scenario.bottomPadding,
  );
  tester.view.viewPadding = FakeViewPadding(
    top: scenario.topPadding,
    bottom: scenario.bottomPadding,
  );
  tester.view.displayFeatures = const [];
  await tester.pumpWidget(
    _app(home, brightness: scenario.brightness, scale: scenario.scale),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _waitFor(
  WidgetTester tester,
  Finder finder, {
  int iterations = 30,
}) async {
  for (var i = 0; i < iterations && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
  }
}

Future<void> _scrollTo(WidgetTester tester, Finder target, {int steps = 25}) async {
  for (var i = 0; i < steps && target.evaluate().isEmpty; i++) {
    final scrollables = find.byType(Scrollable);
    if (scrollables.evaluate().isEmpty) return;
    await tester.drag(scrollables.last, const Offset(0, -260),
        warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 150));
  }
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

  final EntitlementSnapshot _value;

  @override
  EntitlementSnapshot get snapshot => _value;
}

const _portrait200 = _Scenario(
  '360x640 200% dark status32 nav24',
  size: Size(360, 640),
  scale: 2.0,
  brightness: Brightness.dark,
  topPadding: 32,
  bottomPadding: 24,
);
const _landscape200 = _Scenario(
  '890x402 200% dark status24 nav24',
  size: Size(890, 402),
  scale: 2.0,
  brightness: Brightness.dark,
  topPadding: 24,
  bottomPadding: 24,
);
const _ime200 = _Scenario(
  '402x640 200% IME300 status32 nav24',
  size: Size(402, 640),
  scale: 2.0,
  bottomInset: 300,
  topPadding: 32,
  bottomPadding: 24,
);

const _scenarios = [_portrait200, _landscape200, _ime200];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await FormulaRepository.load();
    await HerbRepository.load();
    await AcupunctureRepository.load();
    await AcupointRepository.load();
    await ZhenJiuLectureIndex.load();
    await BenCaoLectureIndex.load();
    await SettingsRepository.instance.load();
    PackageInfo.setMockInitialValues(
      appName: '研纪',
      packageName: 'com.just2512.nihaisha',
      version: '2.0.0',
      buildNumber: '8054',
      buildSignature: '',
      installerStore: '',
    );
  });

  setUp(() async {
    final name = 'r21_experience';
    DatabaseHelper.configureTestDatabase(
      '${name}_${DateTime.now().microsecondsSinceEpoch}_${_databaseSequence++}.db',
      factory: databaseFactoryFfi,
    );
    await DatabaseHelper.instance.database;
    await SettingsRepository.instance.setHideSolarTermCard(false);
    await SettingsRepository.instance.setAiEnabled(true);
    await SettingsRepository.instance.setCloudDisclosureAcknowledged(false);
  });

  tearDown(() async {
    await DatabaseHelper.closeTestDatabase();
  });

  Widget settingsApp() {
    final entitlement = _FixedEntitlementService(
      EntitlementSnapshot(
        status: EntitlementServiceStatus.active,
        aiAccess: true,
      ),
    );
    return EntitlementServiceScope(
      service: entitlement,
      child: SettingsScreen(
        aiModelSettingsAsyncExecutor: <T>(operation) async =>
            <Object>[<Object>[]] as T,
      ),
    );
  }

  group('设置弹窗', () {
    for (final s in _scenarios) {
      testWidgets('关于弹窗滚动无溢出：${s.label}', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(tester, s, settingsApp());
        final about = find.text('关于');
        await _scrollTo(tester, about);
        expect(about, findsOneWidget);
        await tester.ensureVisible(about);
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(about);
        await _waitFor(tester, find.text('研纪'));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('研纪'), findsWidgets);
        expect(tester.takeException(), isNull, reason: 'about initial ${s.label}');
        for (var i = 0; i < 12; i++) {
          final scrollables = find.byType(Scrollable);
          if (scrollables.evaluate().isEmpty) break;
          await tester.drag(scrollables.last, const Offset(0, -400),
              warnIfMissed: false);
          await tester.pump(const Duration(milliseconds: 150));
          expect(tester.takeException(), isNull,
              reason: 'about scroll $i ${s.label}');
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    }

    for (final s in _scenarios) {
      testWidgets('云端 AI 数据提示弹窗无溢出：${s.label}', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(tester, s, settingsApp());
        final cloud = find.text('云端 AI');
        await _scrollTo(tester, cloud);
        expect(cloud, findsOneWidget);
        await tester.ensureVisible(cloud);
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(cloud);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('云端 AI 数据提示'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'cloud dialog ${s.label}');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    }

    testWidgets('清除诊断历史弹窗无溢出', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(tester, _portrait200, settingsApp());
      final tile = find.text('清除诊断历史');
      await _scrollTo(tester, tile);
      expect(tile, findsOneWidget);
      await tester.ensureVisible(tile);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(tile);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('确定要删除所有诊断记录吗？此操作不可恢复。'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'clear history dialog');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  group('命卦结果与卦象弹层', () {
    for (final s in _scenarios) {
      testWidgets('排四柱命卦后滚动与卦象弹层无溢出：${s.label}', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(tester, s, const MingGuaCalculatorScreen());
        final compute = find.text('排四柱命卦');
        await _scrollTo(tester, compute);
        expect(compute, findsOneWidget);
        await tester.ensureVisible(compute);
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(compute);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull, reason: 'result ${s.label}');
        final hex = find.text('先天卦（前半生）');
        await _scrollTo(tester, hex);
        expect(hex, findsOneWidget);
        await tester.ensureVisible(hex);
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(hex);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.textContaining('卦详情'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'hex sheet ${s.label}');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    }
  });

  group('针灸四 tab', () {
    for (final s in const [_portrait200, _ime200]) {
      testWidgets('透针/讲解/耳穴 tab 与搜索无溢出：${s.label}', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(
          tester,
          s,
          const Scaffold(body: AcupunctureScreen()),
        );
        for (final tab in ['透针透穴', '穴位讲解', '耳穴']) {
          await tester.tap(find.text(tab));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          expect(tester.takeException(), isNull, reason: '$tab initial ${s.label}');
          await _scrollTo(tester, find.text('无匹配结果'));
          for (var i = 0; i < 3; i++) {
            final scrollables = find.byType(Scrollable);
            if (scrollables.evaluate().isEmpty) break;
            await tester.drag(scrollables.last, const Offset(0, -300),
                warnIfMissed: false);
            await tester.pump(const Duration(milliseconds: 150));
            expect(tester.takeException(), isNull,
                reason: '$tab scroll $i ${s.label}');
          }
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    }
  });

  group('工具结果态', () {
    for (final s in const [_portrait200, _landscape200]) {
      testWidgets('称骨测算结果无溢出：${s.label}', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(tester, s, const ChengguBoneScreen());
        final btn = find.text('称骨测算');
        await _scrollTo(tester, btn);
        expect(btn, findsOneWidget);
        await tester.ensureVisible(btn);
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(btn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull, reason: 'chenggu ${s.label}');
        for (var i = 0; i < 8; i++) {
          final scrollables = find.byType(Scrollable);
          if (scrollables.evaluate().isEmpty) break;
          await tester.drag(scrollables.first, const Offset(0, -300),
              warnIfMissed: false);
          await tester.pump(const Duration(milliseconds: 120));
          expect(tester.takeException(), isNull, reason: 'scroll $i ${s.label}');
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });

      testWidgets('受生债结果无溢出：${s.label}', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(tester, s, const ShoushengDebtScreen());
        final btn = find.text('查询受生债');
        await _scrollTo(tester, btn);
        expect(btn, findsOneWidget);
        await tester.ensureVisible(btn);
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(btn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull, reason: 'shousheng ${s.label}');
        for (var i = 0; i < 8; i++) {
          final scrollables = find.byType(Scrollable);
          if (scrollables.evaluate().isEmpty) break;
          await tester.drag(scrollables.first, const Offset(0, -300),
              warnIfMissed: false);
          await tester.pump(const Duration(milliseconds: 120));
          expect(tester.takeException(), isNull, reason: 'scroll $i ${s.label}');
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });

      testWidgets('四季歌结果无溢出：${s.label}', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(tester, s, const HuangdiSijiScreen());
        final btn = find.text('查询四季歌');
        await _scrollTo(tester, btn);
        expect(btn, findsOneWidget);
        await tester.ensureVisible(btn);
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(btn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull, reason: 'huangdi ${s.label}');
        for (var i = 0; i < 8; i++) {
          final scrollables = find.byType(Scrollable);
          if (scrollables.evaluate().isEmpty) break;
          await tester.drag(scrollables.first, const Offset(0, -300),
              warnIfMissed: false);
          await tester.pump(const Duration(milliseconds: 120));
          expect(tester.takeException(), isNull, reason: 'scroll $i ${s.label}');
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    }

    testWidgets('小六壬结果滚动无溢出（200% 竖屏）', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(tester, _portrait200, const XiaoliurenScreen());
      expect(tester.takeException(), isNull, reason: 'xiaoliuren initial');
      for (var i = 0; i < 10; i++) {
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -300),
            warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 120));
        expect(tester.takeException(), isNull, reason: 'xiaoliuren $i');
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('梅花易数数字起卦结果无溢出（200% 竖屏）', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(tester, _portrait200, const MeihuaScreen());
      await tester.tap(find.text('数字'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull, reason: 'meihua number');
      final fields = find.byType(TextField);
      expect(fields, findsNWidgets(2));
      await tester.enterText(fields.at(0), '12');
      await tester.pump();
      await tester.enterText(fields.at(1), '34');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull, reason: 'meihua result');
      for (var i = 0; i < 10; i++) {
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -300),
            warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 120));
        expect(tester.takeException(), isNull, reason: 'meihua scroll $i');
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('三山灵签签文弹窗无溢出（200% 竖屏）', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(tester, _portrait200, const SanshanLingqianScreen());
      await tester.tap(find.text('签谱'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final card = find.byType(ListTile).first;
      expect(card, findsOneWidget);
      await tester.ensureVisible(card);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(card);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('关闭'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'sanshan dialog');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('时辰开穴四 tab 无溢出（200% 竖屏）', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(tester, _portrait200, const ZiWuLiuZhuScreen());
      expect(tester.takeException(), isNull, reason: 'ziwuliuzhu initial');
      for (final tab in ['纳甲法', '灵龟八法', '飞腾八法']) {
        final tabFinder = find.text(tab);
        await tester.ensureVisible(tabFinder);
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(tabFinder);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull, reason: tab);
        for (var i = 0; i < 4; i++) {
          final scrollables = find.byType(Scrollable);
          if (scrollables.evaluate().isEmpty) break;
          await tester.drag(scrollables.last, const Offset(0, -300),
              warnIfMissed: false);
          await tester.pump(const Duration(milliseconds: 120));
          expect(tester.takeException(), isNull, reason: '$tab scroll $i');
        }
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  group('收藏与历史对话弹层', () {
    Future<void> seedBookmarks(WidgetTester tester) async {
      await tester.runAsync(() async {
        await DatabaseHelper.instance.insertFolder(
          '一个用于测试超长换行和大量文字布局的收藏文件夹名称',
        );
        await DatabaseHelper.instance.insertFolder('方剂');
        await DatabaseHelper.instance.insertBookmark(
          Bookmark(
            title: '一条用于验证大字号下收藏标题自然换行与弹层布局的超长收藏标题',
            content: '收藏正文内容，用于验证在 200% 字体和窄屏时是否正常滚动。' * 25,
            category: '方剂',
            source: '桂枝汤',
            createdAt: DateTime(2026, 12, 31),
          ),
        );
      });
    }

    for (final s in const [_portrait200, _landscape200]) {
      testWidgets('移动到文件夹弹层无溢出：${s.label}', (tester) async {
        addTearDown(tester.view.reset);
        await seedBookmarks(tester);
        await _pumpScene(tester, s, const BookmarksScreen());
        await _waitFor(tester, find.byType(ListTile));
        expect(find.byType(ListTile), findsWidgets);
        final menu = find.descendant(
          of: find.byType(ListTile).first,
          matching: find.byType(PopupMenuButton<String>),
        );
        await tester.ensureVisible(menu);
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(menu);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('移动到文件夹'), findsOneWidget);
        await tester.tap(find.text('移动到文件夹'));
        await tester.pumpAndSettle();
        expect(find.text('移动到文件夹'), findsWidgets);
        expect(tester.takeException(), isNull, reason: 'move sheet ${s.label}');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    }

    testWidgets('删除长名文件夹弹窗无溢出（200% 竖屏）', (tester) async {
      addTearDown(tester.view.reset);
      await seedBookmarks(tester);
      await _pumpScene(tester, _portrait200, const BookmarksScreen());
      const longName = '一个用于测试超长换行和大量文字布局的收藏文件夹名称';
      final chip = find.text(longName);
      await _waitFor(tester, chip);
      expect(chip, findsOneWidget);
      await tester.ensureVisible(chip);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.longPress(chip);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('删除文件夹'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'delete folder dialog');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('历史对话删除确认弹窗无溢出（200% 竖屏）', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(
        tester,
        _portrait200,
        AssistantHistoryScreen(
          loadConversations: () async => [
            {
              'id': 1,
              'title': '历史对话标题',
              'mode': 'consultation',
              'created_at': '2026-12-31T08:00:00.000',
              'updated_at': '2026-12-31T08:10:00.000',
              'last_message_preview': '预览',
            },
          ],
          deleteConversations: (_) async {},
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('批量选择'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox).first);
      await tester.pump();
      await tester.tap(find.byTooltip('删除所选'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('删除所选对话？'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'delete dialog');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  group('详情页讲义弹层', () {
    for (final s in const [_portrait200, _landscape200]) {
      testWidgets('穴位详情讲义弹层无溢出：${s.label}', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(
          tester,
          s,
          AcupointDetailScreen(acupoint: AcupointRepository.getAll().first),
        );
        final talk = find.text('讲义讲解');
        await _scrollTo(tester, talk, steps: 40);
        expect(talk, findsOneWidget);
        await tester.ensureVisible(talk);
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(talk);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull, reason: 'acupoint sheet ${s.label}');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    }

    testWidgets('药材详情讲义弹层无溢出（200% 竖屏）', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(
        tester,
        _portrait200,
        HerbDetailScreen(herb: HerbRepository.getAll().first),
      );
      final talk = find.text('讲义讲解');
      await _scrollTo(tester, talk, steps: 40);
      expect(talk, findsOneWidget);
      await tester.ensureVisible(talk);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(talk);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull, reason: 'herb sheet');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });
}
