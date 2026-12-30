import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:nihaisha_app/data/acupoint_repository.dart';
import 'package:nihaisha_app/data/acupuncture_repository.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/data/formula_repository.dart';
import 'package:nihaisha_app/data/herb_repository.dart';
import 'package:nihaisha_app/data/settings_repository.dart';
import 'package:nihaisha_app/data/zhenjiu_lecture_index.dart';
import 'package:nihaisha_app/screens/acupuncture_screen.dart';
import 'package:nihaisha_app/screens/bazi_paipan_screen.dart';
import 'package:nihaisha_app/screens/formula_detail_screen.dart';
import 'package:nihaisha_app/screens/herb_detail_screen.dart';
import 'package:nihaisha_app/screens/knowledge_screen.dart';
import 'package:nihaisha_app/screens/tools_screen.dart';
import 'package:nihaisha_app/screens/ziwei_chart_screen.dart';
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
  final tokens = brightness == Brightness.dark ? AppColors.dark : AppColors.light;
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

Future<void> _scrollThrough(
  WidgetTester tester, {
  int pages = 8,
  double dy = -350,
  String reason = '',
}) async {
  for (var i = 0; i < pages; i++) {
    final scrollables = find.byType(Scrollable);
    if (scrollables.evaluate().isEmpty) return;
    await tester.drag(scrollables.first, Offset(0, dy), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.takeException(), isNull, reason: '$reason scroll $i');
  }
}

Future<void> _settleBookmarkLookup(WidgetTester tester, String title) async {
  // 详情页 initState 发起收藏查询；用真实异步排空 sqflite 队列，
  // 避免测试收尾关闭数据库时留下 FakeAsync 定时器。
  await tester.runAsync(() => DatabaseHelper.instance.isBookmarked(title));
  await tester.pump();
}

Future<void> _scrollToBottom(WidgetTester tester, {String reason = ''}) async {
  final scrollable = find.byType(Scrollable).first;
  final state = tester.state<ScrollableState>(scrollable);
  for (var i = 0; i < 80; i++) {
    state.position.jumpTo(state.position.maxScrollExtent);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    if ((state.position.pixels - state.position.maxScrollExtent).abs() < 0.5) {
      break;
    }
    expect(tester.takeException(), isNull, reason: '$reason bottom $i');
  }
  expect(tester.takeException(), isNull, reason: '$reason bottom');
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
    await SettingsRepository.instance.load();
  });

  setUp(() async {
    DatabaseHelper.configureTestDatabase(
      'r19_layout_matrix_${DateTime.now().microsecondsSinceEpoch}_${_databaseSequence++}.db',
      factory: databaseFactoryFfi,
    );
    await DatabaseHelper.instance.database;
    await SettingsRepository.instance.setHideSolarTermCard(false);
  });

  tearDown(() async {
    await DatabaseHelper.closeTestDatabase();
  });

  const portrait200 = _Scenario(
    '360x640 200% dark',
    size: Size(360, 640),
    scale: 2.0,
    brightness: Brightness.dark,
  );
  const landscape200 = _Scenario(
    '890x402 200% status24 nav24',
    size: Size(890, 402),
    scale: 2.0,
    brightness: Brightness.dark,
    topPadding: 24,
    bottomPadding: 24,
  );
  const keyboard200 = _Scenario(
    '402x640 200% IME300 status32 nav24',
    size: Size(402, 640),
    scale: 2.0,
    bottomInset: 300,
    topPadding: 32,
    bottomPadding: 24,
  );
  const status150 = _Scenario(
    '402x890 150% status32 nav24',
    size: Size(402, 890),
    scale: 1.5,
    topPadding: 32,
    bottomPadding: 24,
  );
  const inner200 = _Scenario(
    '775x830 200%',
    size: Size(775, 830),
    scale: 2.0,
  );

  group('八字排盘（含结果态）', () {
    for (final scenario in const [portrait200, landscape200, keyboard200, status150]) {
      testWidgets('排八字结果全链无溢出：${scenario.label}', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(tester, scenario, const BaZiPaipanScreen());
        expect(tester.takeException(), isNull, reason: 'input');
        final button = find.widgetWithText(FilledButton, '排八字');
        await tester.ensureVisible(button);
        await tester.pump(const Duration(milliseconds: 150));
        await tester.tap(button);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull, reason: 'result initial');
        await _scrollToBottom(tester, reason: 'bazi');
        expect(find.text('八字详批'), findsOneWidget, reason: '结果必须滚到详批区');
        expect(tester.takeException(), isNull, reason: 'analysis');
        if (scenario.topPadding > 0) {
          final title = find.descendant(
            of: find.byType(AppBar),
            matching: find.text('八字排盘'),
          );
          expect(title, findsOneWidget);
          expect(
            tester.getTopLeft(title).dy,
            greaterThanOrEqualTo(scenario.topPadding),
            reason: '八字排盘标题避让状态栏',
          );
        }
        // 关键行不得横向越界（空亡 / 胎元）。
        for (final label in const ['空亡（各柱）', '胎元 / 胎息']) {
          if (find.text(label).evaluate().isNotEmpty) {
            final rect = tester.getRect(find.text(label));
            expect(rect.left, greaterThanOrEqualTo(0), reason: label);
            expect(rect.right, lessThanOrEqualTo(scenario.size.width), reason: label);
          }
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    }

    testWidgets('大运步骤条 200% 下可展开流年且无纵向溢出', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(tester, portrait200, const BaZiPaipanScreen());
      final button = find.widgetWithText(FilledButton, '排八字');
      await tester.ensureVisible(button);
      await tester.pump(const Duration(milliseconds: 150));
      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final scrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.textContaining('大运 · 流年'),
        280,
        scrollable: scrollable,
      );
      await tester.pump(const Duration(milliseconds: 150));
      expect(tester.takeException(), isNull, reason: 'fortune card');
      final decade = find.textContaining('第1运');
      expect(decade, findsWidgets);
      await tester.ensureVisible(decade.first);
      await tester.pump(const Duration(milliseconds: 150));
      await tester.tap(decade.first, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('流年'), findsWidgets);
      expect(tester.takeException(), isNull, reason: 'expanded fortune');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  group('紫微排盘整屏查看与宫位弹层', () {
    testWidgets('775x830 / 100% 整屏仍按视口完整容纳十二宫', (tester) async {
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(775, 830);
      await tester.pumpWidget(
        _app(
          ZiweiChartScreen(initialSolar: DateTime(2000, 8, 16, 10)),
          brightness: Brightness.light,
          scale: 1.0,
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('整屏查看命盘'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final viewport = find.byKey(
        const ValueKey('ziwei-fullscreen-plate-viewport'),
      );
      final plate = find.byKey(const ValueKey('ziwei-chart-plate-width'));
      expect(viewport, findsOneWidget);
      expect(plate, findsOneWidget);
      final vp = tester.getRect(viewport);
      final pr = tester.getRect(plate);
      expect(pr.width, lessThanOrEqualTo(vp.width + 1));
      expect(pr.height, lessThanOrEqualTo(vp.height + 1));
      expect(
        find.byKey(const ValueKey('ziwei-fullscreen-plate-scroll')),
        findsNothing,
        reason: '100% 内屏应单屏展示，无需滚动',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    for (final scenario in const [inner200, landscape200]) {
      testWidgets('整屏查看 200% 可读宽盘面并支持纵向滚动：${scenario.label}', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(
          tester,
          scenario,
          ZiweiChartScreen(initialSolar: DateTime(2000, 8, 16, 10)),
        );
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.byTooltip('整屏查看命盘'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull, reason: 'fullscreen');
        final viewport = find.byKey(
          const ValueKey('ziwei-fullscreen-plate-viewport'),
        );
        final plate = find.byKey(const ValueKey('ziwei-chart-plate-width'));
        expect(viewport, findsOneWidget);
        expect(plate, findsOneWidget);
        final pr = tester.getRect(plate);
        expect(
          pr.width,
          greaterThanOrEqualTo(420),
          reason: '200% 字号盘面不得缩到宫格溢出',
        );
        final scroll = find.byKey(
          const ValueKey('ziwei-fullscreen-plate-scroll'),
        );
        if (pr.height > tester.getRect(viewport).height + 1) {
          expect(scroll, findsOneWidget, reason: '放不下时必须允许纵向滚动');
          await _scrollThrough(tester, pages: 6, reason: 'fullscreen');
        }
        expect(tester.takeException(), isNull, reason: 'fullscreen scroll');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    }

    testWidgets('宫位详情弹层 200% + 手势条可滚动无溢出', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(
        tester,
        const _Scenario(
          '360x640 200% dark status32 nav24',
          size: Size(360, 640),
          scale: 2.0,
          brightness: Brightness.dark,
          topPadding: 32,
          bottomPadding: 24,
        ),
        ZiweiChartScreen(initialSolar: DateTime(2000, 8, 16, 10)),
      );
      await tester.pump(const Duration(milliseconds: 500));
      final pageScroll = find.byKey(
        const ValueKey('ziwei-chart-page-scroll'),
      );
      for (var i = 0; i < 30; i++) {
        if (find.byKey(const ValueKey('ziwei-chart-plate-width')).evaluate().isNotEmpty) {
          break;
        }
        await tester.drag(pageScroll, const Offset(0, -350), warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 120));
        expect(tester.takeException(), isNull, reason: 'scroll to plate $i');
      }
      final plate = find.byKey(const ValueKey('ziwei-chart-plate-width'));
      expect(plate, findsOneWidget);
      final cell = find.byKey(const ValueKey('ziwei-palace-cell-0'));
      expect(cell, findsOneWidget);
      await tester.ensureVisible(cell);
      await tester.pump(const Duration(milliseconds: 150));
      await tester.tap(cell, warnIfMissed: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final sheet = find.byKey(
        const ValueKey('ziwei-palace-detail-surface'),
      );
      expect(sheet, findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'sheet');
      await _scrollThrough(tester, pages: 4, reason: 'palace sheet');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  group('知识库七 tab 交互与大字号', () {
    for (final scenario in const [portrait200, landscape200, keyboard200]) {
      testWidgets('七 tab、六经展开、最长本草名、方剂与搜索：${scenario.label}', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(tester, scenario, const KnowledgeScreen());
        final tabBar = tester
            .widgetList<TabBar>(find.byType(TabBar))
            .firstWhere((bar) => bar.controller?.length == 7);
        for (var index = 0; index < 7; index++) {
          tabBar.controller!.animateTo(index);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 320));
          expect(tester.takeException(), isNull, reason: 'tab $index');

          if (index == 0) {
            final tile = find.byType(ExpansionTile);
            if (tile.evaluate().isNotEmpty) {
              await tester.tap(tile.first);
              await tester.pump(const Duration(milliseconds: 300));
              expect(tester.takeException(), isNull, reason: 'meridian expand');
              await _scrollThrough(tester, pages: 1, dy: -220, reason: 'meridian');
            }
          }

          if (index == 1) {
            final controls = find.byKey(const ValueKey('formula-controls-scroll'));
            final list = find.byKey(const ValueKey('formula-list'));
            expect(controls, findsOneWidget);
            expect(list, findsOneWidget);
            expect(tester.getSize(list).height, greaterThan(0));
          }

          if (index == 2) {
            final field = find.descendant(
              of: find.byKey(const ValueKey('herb-controls-scroll')),
              matching: find.byType(TextField),
            );
            expect(field, findsOneWidget);
            await tester.enterText(field, '赤芝黑芝');
            await tester.pump(const Duration(milliseconds: 300));
            final longName = find.text('赤芝黑芝青芝白芝黄芝紫芝');
            expect(longName, findsWidgets, reason: '应命中最长本草名');
            final rect = tester.getRect(longName.first);
            expect(rect.left, greaterThanOrEqualTo(0));
            expect(rect.right, lessThanOrEqualTo(scenario.size.width));
            expect(tester.takeException(), isNull, reason: 'long herb name');
          }

          if (index == 3) {
            final subTabs = tester
                .widgetList<TabBar>(find.byType(TabBar))
                .firstWhere((bar) => bar.controller?.length == 4);
            for (var sub = 0; sub < 4; sub++) {
              subTabs.controller!.animateTo(sub);
              await tester.pump();
              await tester.pump(const Duration(milliseconds: 280));
              if (sub == 3) {
                await tester.runAsync(
                  () => Future<void>.delayed(const Duration(milliseconds: 120)),
                );
                await tester.pump();
              }
              expect(tester.takeException(), isNull, reason: 'acupuncture $sub');
            }
          }

          if (index == 6) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 150)),
            );
            await tester.pump();
            final field = find.byType(TextField).first;
            await tester.enterText(field, '桂枝汤');
            await tester.pump(const Duration(milliseconds: 400));
            expect(tester.takeException(), isNull, reason: 'search query');
            await _scrollThrough(tester, pages: 2, reason: 'search');
          }
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    }
  });

  group('针灸处方别名行', () {
    for (final scenario in const [portrait200, landscape200, status150]) {
      testWidgets('展开含最长别名的处方条目：${scenario.label}', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(
          tester,
          scenario,
          const Scaffold(body: AcupunctureScreen()),
        );
        final field = find.byType(TextField).first;
        await tester.enterText(field, '耳炎');
        await tester.pump(const Duration(milliseconds: 300));
        final tile = find.byType(ExpansionTile);
        expect(tile, findsWidgets);
        await tester.ensureVisible(tile.first);
        await tester.pump(const Duration(milliseconds: 150));
        await tester.tap(tile.first, warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 350));
        expect(tester.takeException(), isNull, reason: 'expanded entry');
        final aliases = find.textContaining('急性化脓性中耳炎');
        if (aliases.evaluate().isNotEmpty) {
          final rect = tester.getRect(aliases.first);
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(scenario.size.width));
        }
        await _scrollThrough(tester, pages: 2, reason: 'alias');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    }
  });

  group('药材与方剂详情极端数据', () {
    for (final scenario in const [portrait200, landscape200, keyboard200]) {
      testWidgets('最长药材名（12 字）详情全页无溢出：${scenario.label}', (tester) async {
        addTearDown(tester.view.reset);
        final herb = HerbRepository.getAll().reduce(
          (a, b) => a.name.length >= b.name.length ? a : b,
        );
        expect(herb.name.length, greaterThanOrEqualTo(12));
        await _pumpScene(tester, scenario, HerbDetailScreen(herb: herb));
        await tester.pump(const Duration(milliseconds: 300));
        await _settleBookmarkLookup(tester, herb.name);
        expect(tester.takeException(), isNull, reason: 'initial');
        final entry = find.text('关联医案');
        for (var i = 0; i < 14 && entry.evaluate().isEmpty; i++) {
          await tester.drag(find.byType(Scrollable).first, const Offset(0, -350), warnIfMissed: false);
          await tester.pump(const Duration(milliseconds: 120));
          expect(tester.takeException(), isNull, reason: 'scroll $i');
        }
        expect(entry, findsOneWidget, reason: '底部关联入口必须可达');
        expect(tester.takeException(), isNull, reason: 'bottom');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    }

    testWidgets('最长方名与最多组成方剂详情 200% 无溢出', (tester) async {
      addTearDown(tester.view.reset);
      final formulas = FormulaRepository.getAll();
      final longest = formulas.reduce(
        (a, b) => a.name.length >= b.name.length ? a : b,
      );
      final mostComponents = formulas.reduce(
        (a, b) => a.components.length >= b.components.length ? a : b,
      );
      for (final scenario in const [portrait200, landscape200]) {
        for (final formula in [longest, mostComponents]) {
          await _pumpScene(tester, scenario, FormulaDetailScreen(formula: formula));
          await tester.pump(const Duration(milliseconds: 300));
          await _settleBookmarkLookup(tester, formula.name);
          expect(tester.takeException(), isNull, reason: '${formula.name} initial');
          await _scrollThrough(tester, pages: 8, reason: formula.name);
          expect(tester.takeException(), isNull, reason: '${formula.name} scroll');
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
        }
      }
    });
  });

  group('工具页全量滚动与安全区', () {
    for (final scenario in const [portrait200, landscape200, status150]) {
      testWidgets('全部工具卡片可达且避让状态栏/手势条：${scenario.label}', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(tester, scenario, const ToolsScreen());
        expect(tester.takeException(), isNull, reason: 'initial');
        final last = find.text('我的命盘库');
        final scrollable = find.byType(Scrollable).first;
        for (var i = 0; i < 24 && last.evaluate().isEmpty; i++) {
          await tester.drag(scrollable, const Offset(0, -360), warnIfMissed: false);
          await tester.pump(const Duration(milliseconds: 100));
          expect(tester.takeException(), isNull, reason: 'scroll $i');
        }
        expect(last, findsWidgets, reason: '最后一张工具卡必须可达');
        expect(tester.takeException(), isNull);
        if (scenario.topPadding > 0) {
          final title = find.descendant(
            of: find.byType(AppBar),
            matching: find.text('实用工具'),
          );
          expect(
            tester.getTopLeft(title).dy,
            greaterThanOrEqualTo(scenario.topPadding),
          );
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    }
  });
}
