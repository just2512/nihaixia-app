import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:nihaisha_app/data/acupoint_repository.dart';
import 'package:nihaisha_app/data/acupuncture_repository.dart';
import 'package:nihaisha_app/data/bencao_lecture_index.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/data/formula_repository.dart';
import 'package:nihaisha_app/data/herb_repository.dart';
import 'package:nihaisha_app/data/settings_repository.dart';
import 'package:nihaisha_app/data/zhenjiu_lecture_index.dart';
import 'package:nihaisha_app/screens/bazi_paipan_screen.dart';
import 'package:nihaisha_app/screens/bookmarks_screen.dart';
import 'package:nihaisha_app/screens/guansha_screen.dart';
import 'package:nihaisha_app/screens/ziwei_chart_screen.dart';
import 'package:nihaisha_app/services/city_location_service.dart';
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
    // 预加载城市索引，避免测试首帧后才完成的异步资源加载造成时序抖动。
    await CityLocationService.load();
    await SettingsRepository.instance.load();
  });

  setUp(() async {
    DatabaseHelper.configureTestDatabase(
      'r20_layout_${DateTime.now().microsecondsSinceEpoch}_${_databaseSequence++}.db',
      factory: databaseFactoryFfi,
    );
    await DatabaseHelper.instance.database;
    await SettingsRepository.instance.setHideSolarTermCard(false);
  });

  tearDown(() async {
    await DatabaseHelper.closeTestDatabase();
  });

  const portraitKeyboard = _Scenario(
    '402x640 200% IME300 status32 nav24',
    size: Size(402, 640),
    scale: 2.0,
    bottomInset: 300,
    topPadding: 32,
    bottomPadding: 24,
  );
  const portraitKeyboard360 = _Scenario(
    '360x640 200% IME300 status32 nav24',
    size: Size(360, 640),
    scale: 2.0,
    brightness: Brightness.dark,
    bottomInset: 300,
    topPadding: 32,
    bottomPadding: 24,
  );
  const landscapeKeyboard = _Scenario(
    '890x402 200% IME300 status24 nav24',
    size: Size(890, 402),
    scale: 2.0,
    bottomInset: 300,
    topPadding: 24,
    bottomPadding: 24,
  );
  const portrait200 = _Scenario(
    '360x640 200% dark status32 nav24',
    size: Size(360, 640),
    scale: 2.0,
    brightness: Brightness.dark,
    topPadding: 32,
    bottomPadding: 24,
  );

  group('小儿关煞百科 tab 键盘场景', () {
    for (final scenario in const [
      portraitKeyboard,
      portraitKeyboard360,
      landscapeKeyboard,
    ]) {
      testWidgets('搜索+分类头可滚且不底部溢出：${scenario.label}', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(tester, scenario, const GuanshaScreen());
        expect(tester.takeException(), isNull, reason: 'initial');
        await tester.tap(find.text('百科'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull, reason: 'wiki tab');
        expect(
          find.byKey(const ValueKey('guansha-wiki-header-scroll')),
          findsOneWidget,
          reason: '搜索与分类条必须置于可滚动受限区域内',
        );
        await tester.drag(
          find.byKey(const ValueKey('guansha-wiki-header-scroll')),
          const Offset(0, -200),
          warnIfMissed: false,
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull, reason: 'header scroll');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    }
  });

  group('小儿关煞测算结果', () {
    for (final scenario in const [portrait200]) {
      testWidgets('四柱行 200% 不横向溢出且结果可滚动：${scenario.label}', (
        tester,
      ) async {
        addTearDown(tester.view.reset);
        await _pumpScene(tester, scenario, const GuanshaScreen());
        final calc = find.text('测算关煞');
        final scrollable = find.byType(Scrollable).first;
        for (var i = 0; i < 20 && calc.evaluate().isEmpty; i++) {
          await tester.drag(
            scrollable,
            const Offset(0, -240),
            warnIfMissed: false,
          );
          await tester.pump(const Duration(milliseconds: 150));
        }
        expect(calc, findsOneWidget);
        await tester.ensureVisible(calc);
        await tester.pump(const Duration(milliseconds: 150));
        await tester.tap(calc, warnIfMissed: false);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.textContaining('出生农历'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'result pillars');
        for (var i = 0; i < 8; i++) {
          await tester.drag(
            find.byType(Scrollable).first,
            const Offset(0, -300),
            warnIfMissed: false,
          );
          await tester.pump(const Duration(milliseconds: 120));
          expect(tester.takeException(), isNull, reason: 'result scroll $i');
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    }
  });

  group('输入弹窗在 200% + 键盘下不溢出', () {
    for (final scenario in const [portraitKeyboard, portraitKeyboard360]) {
      testWidgets('八字出生城市弹窗：${scenario.label}', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(tester, scenario, const BaZiPaipanScreen());
        expect(tester.takeException(), isNull, reason: 'initial');
        final row = find.textContaining('出生地点');
        final scrollable = find.byType(Scrollable).first;
        for (var i = 0; i < 20 && row.evaluate().isEmpty; i++) {
          await tester.drag(
            scrollable,
            const Offset(0, -240),
            warnIfMissed: false,
          );
          await tester.pump(const Duration(milliseconds: 150));
        }
        expect(row, findsWidgets, reason: '出生地点行应可达');
        await tester.ensureVisible(row.first);
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(row.first, warnIfMissed: false);
        await _waitFor(tester, find.text('选择出生城市'));
        expect(find.text('选择出生城市'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'city dialog');
        expect(find.text('取消'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });

      testWidgets('八字命盘命名弹窗：${scenario.label}', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(tester, scenario, const BaZiPaipanScreen());
        final button = find.widgetWithText(FilledButton, '排八字');
        final scrollable = find.byType(Scrollable).first;
        for (var i = 0; i < 20 && button.evaluate().isEmpty; i++) {
          await tester.drag(
            scrollable,
            const Offset(0, -240),
            warnIfMissed: false,
          );
          await tester.pump(const Duration(milliseconds: 150));
        }
        expect(button, findsOneWidget);
        await tester.ensureVisible(button);
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(button, warnIfMissed: false);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull, reason: 'result');
        final save = find.text('添加到命盘库');
        for (var i = 0; i < 30 && save.evaluate().isEmpty; i++) {
          await tester.drag(
            scrollable,
            const Offset(0, -260),
            warnIfMissed: false,
          );
          await tester.pump(const Duration(milliseconds: 150));
        }
        expect(save, findsOneWidget);
        await tester.ensureVisible(save);
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(save, warnIfMissed: false);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('命盘名称'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'save dialog');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    }

    for (final scenario in const [
      portraitKeyboard,
      portraitKeyboard360,
      landscapeKeyboard,
    ]) {
      testWidgets('紫微出生城市弹窗：${scenario.label}', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(
          tester,
          scenario,
          ZiweiChartScreen(initialSolar: DateTime(2000, 8, 16, 10)),
        );
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.takeException(), isNull, reason: 'initial');
        final city = find.textContaining('选择出生城市');
        final scrollable = find.byType(Scrollable).first;
        for (var i = 0; i < 20 && city.evaluate().isEmpty; i++) {
          await tester.drag(
            scrollable,
            const Offset(0, -240),
            warnIfMissed: false,
          );
          await tester.pump(const Duration(milliseconds: 150));
        }
        expect(city, findsOneWidget, reason: '城市按钮应可达');
        await tester.ensureVisible(city);
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(city, warnIfMissed: false);
        await _waitFor(tester, find.text('选择出生城市'));
        expect(find.text('选择出生城市'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'ziwei city dialog');
        expect(find.text('取消'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    }

    for (final scenario in const [portraitKeyboard, landscapeKeyboard]) {
      testWidgets('收藏新建文件夹弹窗：${scenario.label}', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(tester, scenario, const BookmarksScreen());
        expect(tester.takeException(), isNull, reason: 'initial');
        await tester.tap(find.byType(PopupMenuButton<String>).first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull, reason: 'menu');
        await tester.tap(find.text('新建文件夹'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('新建文件夹'), findsWidgets);
        expect(find.text('创建'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'create folder dialog');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    }
  });
}
