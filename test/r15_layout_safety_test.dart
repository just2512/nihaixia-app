import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:nihaisha_app/data/acupoint_repository.dart';
import 'package:nihaisha_app/data/acupuncture_repository.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/data/formula_repository.dart';
import 'package:nihaisha_app/data/herb_repository.dart';
import 'package:nihaisha_app/data/zhenjiu_lecture_index.dart';
import 'package:nihaisha_app/screens/acupuncture_screen.dart';
import 'package:nihaisha_app/screens/formula_detail_screen.dart';
import 'package:nihaisha_app/screens/home_screen.dart';
import 'package:nihaisha_app/screens/knowledge_screen.dart';
import 'package:nihaisha_app/screens/meridian_detail_screen.dart';
import 'package:nihaisha_app/screens/neijing_entries_screen.dart';
import 'package:nihaisha_app/screens/neijing_knowledge_screen.dart';
import 'package:nihaisha_app/screens/neijing_library_screen.dart';
import 'package:nihaisha_app/screens/neijing_search_screen.dart';
import 'package:nihaisha_app/screens/search_tab.dart';
import 'package:nihaisha_app/screens/tools_screen.dart';
import 'package:nihaisha_app/theme/app_colors.dart';
import 'package:nihaisha_app/utils/fold_aware_routes.dart';

var _databaseSequence = 0;

/// 布局场景：覆盖 r15 要求的短屏、大字体、横屏、键盘、深色与状态栏 padding。
class _LayoutScenario {
  const _LayoutScenario(
    this.label, {
    required this.size,
    this.scale = 1.0,
    this.brightness = Brightness.light,
    this.bottomInset = 0,
    this.topPadding = 0,
    this.bottomPadding = 0,
    this.features = const [],
  });

  final String label;
  final Size size;
  final double scale;
  final Brightness brightness;
  final double bottomInset;
  final double topPadding;
  final double bottomPadding;
  final List<DisplayFeature> features;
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

Future<void> _applyScenario(
  WidgetTester tester,
  _LayoutScenario scenario,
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
  tester.view.displayFeatures = scenario.features;
}

Future<void> _pumpScene(
  WidgetTester tester,
  _LayoutScenario scenario,
  Widget home, {
  bool settle = true,
}) async {
  await _applyScenario(tester, scenario);
  await tester.pumpWidget(
    _app(home, brightness: scenario.brightness, scale: scenario.scale),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }
}

TabBar _knowledgeTabBar(WidgetTester tester) =>
    tester.widgetList<TabBar>(find.byType(TabBar)).firstWhere(
          (bar) => bar.controller?.length == 7,
        );

TabBar _acupunctureTabBar(WidgetTester tester) =>
    tester.widgetList<TabBar>(find.byType(TabBar)).firstWhere(
          (bar) => bar.controller?.length == 4,
        );

Future<void> _openKnowledgeTab(WidgetTester tester, int index) async {
  _knowledgeTabBar(tester).controller!.animateTo(index);
  await tester.pumpAndSettle();
}

const _halfOpenHinge = DisplayFeature(
  bounds: Rect.fromLTWH(388, 0, 24, 900),
  type: DisplayFeatureType.hinge,
  state: DisplayFeatureState.postureHalfOpened,
);

const _flatCrease = DisplayFeature(
  bounds: Rect.fromLTWH(387.5, 0, 0, 900),
  type: DisplayFeatureType.fold,
  state: DisplayFeatureState.postureFlat,
);

const _unknownCrease = DisplayFeature(
  bounds: Rect.fromLTWH(400, 0, 0, 900),
  type: DisplayFeatureType.fold,
  state: DisplayFeatureState.unknown,
);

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
  });

  setUp(() async {
    DatabaseHelper.configureTestDatabase(
      'r15_layout_safety_${_databaseSequence++}.db',
      factory: databaseFactoryFfi,
    );
    await DatabaseHelper.instance.database;
  });

  tearDown(() async {
    await DatabaseHelper.closeTestDatabase();
  });

  Future<void> waitForBookmarkLookup(
    WidgetTester tester,
    String title,
  ) async {
    // 方剂/本草详情在 initState 发起收藏查询；用真实异步等待队列排空，
    // 避免测试结束时遗留 FakeAsync 定时器。
    final result = await tester.runAsync<bool>(
      () => DatabaseHelper.instance.isBookmarked(title),
    );
    expect(result, isNotNull);
    await tester.pump();
  }

  final coreScenarios = <_LayoutScenario>[
    _LayoutScenario('portrait 402x890 100%', size: const Size(402, 890)),
    _LayoutScenario('portrait 360x640 130%', size: const Size(360, 640), scale: 1.3),
    _LayoutScenario(
      'portrait 360x640 200% dark',
      size: const Size(360, 640),
      scale: 2.0,
      brightness: Brightness.dark,
    ),
    _LayoutScenario(
      'landscape 890x402 100%',
      size: const Size(890, 402),
      brightness: Brightness.dark,
    ),
    _LayoutScenario('landscape 890x402 200%', size: const Size(890, 402), scale: 2.0),
    _LayoutScenario(
      'short 402x640 200% + IME 300',
      size: const Size(402, 640),
      scale: 2.0,
      bottomInset: 300,
      brightness: Brightness.dark,
    ),
    _LayoutScenario(
      'status bar 32 / nav bar 24',
      size: const Size(402, 890),
      topPadding: 32,
      bottomPadding: 24,
    ),
  ];

  group('太阳病（六经详情）', () {
    for (final scenario in coreScenarios) {
      testWidgets('无溢出：${scenario.label}', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(
          tester,
          scenario,
          const MeridianDetailScreen(meridian: '太阳'),
        );
        for (final section in ['核心症状', '欲解时', '传变规律', '经典条文', '倪海厦解读']) {
          expect(find.text(section), findsOneWidget, reason: section);
        }
        expect(find.textContaining('常用方剂'), findsOneWidget);
        if (scenario.topPadding > 0) {
          expect(find.byType(AppBar), findsOneWidget);
          expect(
            tester.getTopLeft(find.text('太阳病').first).dy,
            greaterThanOrEqualTo(scenario.topPadding),
            reason: '标题必须位于状态栏安全区下方',
          );
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('桂枝汤与方剂详情', () {
    for (final scenario in coreScenarios) {
      testWidgets('桂枝汤无溢出：${scenario.label}', (tester) async {
        addTearDown(tester.view.reset);
        final formula = FormulaRepository.getByName('桂枝汤')!;
        await _pumpScene(
          tester,
          scenario,
          FormulaDetailScreen(formula: formula),
          settle: false,
        );
        for (final section in ['组成', '适应证', '禁忌', '煎服法', '倪海厦解读', '见于经典']) {
          expect(find.text(section), findsOneWidget, reason: section);
        }
        if (scenario.topPadding > 0) {
          expect(
            tester.getTopLeft(find.text('桂枝汤').first).dy,
            greaterThanOrEqualTo(scenario.topPadding),
            reason: '标题必须位于状态栏安全区下方',
          );
        }
        expect(tester.takeException(), isNull);
        await waitForBookmarkLookup(tester, formula.name);
      });
    }

    testWidgets('最长方名在 360x640 / 200% 与横屏深色下无溢出', (tester) async {
      addTearDown(tester.view.reset);
      final longest = FormulaRepository.getAll().reduce(
        (a, b) => a.name.length >= b.name.length ? a : b,
      );
      expect(longest.name.length, greaterThan(15));
      for (final scenario in [
        _LayoutScenario('360x640 200%', size: const Size(360, 640), scale: 2.0),
        _LayoutScenario(
          '890x402 200% dark',
          size: const Size(890, 402),
          scale: 2.0,
          brightness: Brightness.dark,
        ),
      ]) {
        await _pumpScene(
          tester,
          scenario,
          FormulaDetailScreen(formula: longest),
          settle: false,
        );
        expect(find.text(longest.name), findsWidgets);
        expect(tester.takeException(), isNull, reason: scenario.label);
        await waitForBookmarkLookup(tester, longest.name);
      }
    });

    testWidgets('方剂列表实际路由进入桂枝汤详情（紧凑屏）', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(
        tester,
        const _LayoutScenario(
          'compact 402x890 130%',
          size: Size(402, 890),
          scale: 1.3,
        ),
        const KnowledgeScreen(),
      );
      await _openKnowledgeTab(tester, 1);
      await tester.enterText(
        find.byKey(const ValueKey('formula-search-field')),
        '桂枝汤',
      );
      await tester.pumpAndSettle();
      final formulaScrollable = find.descendant(
        of: find.byKey(const ValueKey('formula-list')),
        matching: find.byType(Scrollable),
      );
      final row = find.descendant(
        of: find.byKey(const ValueKey('formula-list')),
        matching: find.text('桂枝汤'),
      );
      await tester.scrollUntilVisible(
        row,
        160,
        scrollable: formulaScrollable,
      );
      await tester.pumpAndSettle();
      await tester.tap(row.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(FormulaDetailScreen), findsOneWidget);
      expect(find.text('组成'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await waitForBookmarkLookup(tester, '桂枝汤');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  group('内经页面', () {
    for (final scenario in [
      _LayoutScenario('portrait 402x890 100%', size: const Size(402, 890)),
      _LayoutScenario(
        'portrait 360x640 200% dark',
        size: const Size(360, 640),
        scale: 2.0,
        brightness: Brightness.dark,
      ),
      _LayoutScenario('landscape 890x402 200%', size: const Size(890, 402), scale: 2.0),
      _LayoutScenario(
        'short 402x640 200% + IME 300',
        size: const Size(402, 640),
        scale: 2.0,
        bottomInset: 300,
      ),
    ]) {
      testWidgets('黄帝内经速查三 tab 无溢出：${scenario.label}', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(tester, scenario, const NeijingKnowledgeScreen());
        expect(find.text('黄帝内经 · 速查'), findsOneWidget);
        for (final tab in ['望诊', '脉诊', '脏象']) {
          await tester.tap(find.text(tab));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: tab);
        }
      });

      testWidgets('内经阅读库无溢出：${scenario.label}', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(tester, scenario, const NeijingLibraryScreen());
        expect(find.text('黄帝内经 · 阅读库'), findsOneWidget);
        expect(find.byType(TextField), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('内经结构化条目无溢出：${scenario.label}', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(tester, scenario, const NeijingEntriesScreen());
        expect(find.text('内经条目 · 十维度'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('全文搜索键盘弹出（空态与结果态）无溢出', (tester) async {
      addTearDown(tester.view.reset);
      for (final scenario in [
        const _LayoutScenario(
          '402x640 200% + IME 300',
          size: Size(402, 640),
          scale: 2.0,
          bottomInset: 300,
          brightness: Brightness.dark,
        ),
        const _LayoutScenario(
          '890x402 100% + IME 150',
          size: Size(890, 402),
          bottomInset: 150,
        ),
      ]) {
        await _pumpScene(
          tester,
          scenario,
          const NeijingSearchScreen(),
          settle: false,
        );
        expect(tester.takeException(), isNull, reason: '${scenario.label} 空态');

        await tester.enterText(find.byType(TextField), 'ma');
        await tester.pump(const Duration(milliseconds: 300));
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(seconds: 2));
        });
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.byType(TextField), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '${scenario.label} 结果态');
      }
    });

    testWidgets('内经速查 AppBar 三个入口保留真实路由', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(
        tester,
        const _LayoutScenario('402x890', size: Size(402, 890)),
        const NeijingKnowledgeScreen(),
      );

      await tester.tap(find.byTooltip('结构化条目（十维度）'));
      await tester.pumpAndSettle();
      expect(find.byType(NeijingEntriesScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('全文阅读库'));
      await tester.pumpAndSettle();
      expect(find.byType(NeijingLibraryScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('全文搜索'));
      await tester.pumpAndSettle();
      expect(find.byType(NeijingSearchScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('工具页', () {
    for (final scenario in coreScenarios) {
      testWidgets('无溢出：${scenario.label}', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(tester, scenario, const ToolsScreen());
        expect(find.text('实用工具'), findsOneWidget);
        expect(find.text('中医区'), findsOneWidget);
        if (scenario.topPadding > 0) {
          expect(
            tester.getTopLeft(find.text('实用工具')).dy,
            greaterThanOrEqualTo(scenario.topPadding),
          );
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('工具条目实际路由进入经方剂量换算器', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(
        tester,
        const _LayoutScenario('402x890 130%', size: Size(402, 890), scale: 1.3),
        const ToolsScreen(),
      );
      final entry = find.text('经方剂量换算器');
      await tester.ensureVisible(entry);
      await tester.pumpAndSettle();
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(find.text('经方剂量换算器'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });

  group('知识库页面', () {
    for (final scenario in [
      const _LayoutScenario('landscape 890x402 100%', size: Size(890, 402)),
      const _LayoutScenario(
        'landscape 890x402 200% dark',
        size: Size(890, 402),
        scale: 2.0,
        brightness: Brightness.dark,
      ),
      const _LayoutScenario('portrait 360x640 200%', size: Size(360, 640), scale: 2.0),
      const _LayoutScenario(
        'short 402x640 200% + IME 300',
        size: Size(402, 640),
        scale: 2.0,
        bottomInset: 300,
      ),
      const _LayoutScenario(
        'inner 775x900 200% dark',
        size: Size(775, 900),
        scale: 2.0,
        brightness: Brightness.dark,
      ),
    ]) {
      testWidgets('七个 tab 全部无溢出：${scenario.label}', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(tester, scenario, const KnowledgeScreen());

        for (var index = 0; index < 7; index++) {
          await _openKnowledgeTab(tester, index);
          expect(tester.takeException(), isNull, reason: 'tab $index');

          if (index == 2 && scenario.size.width >= 600) {
            // 本草预览（宽屏主从）在短/矮窗口自动改为整块可滚动。
            final herb = HerbRepository.getAll().first;
            await tester.tap(find.text(herb.name).first);
            await tester.pumpAndSettle();
            expect(find.text('打开完整详情'), findsOneWidget);
            expect(tester.takeException(), isNull, reason: 'herb preview');
          }

          if (index == 6) {
            final filterToggle = find.textContaining('高级筛选');
            await tester.ensureVisible(filterToggle);
            await tester.pumpAndSettle();
            await tester.tap(filterToggle);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: 'search filter');
          }
        }
      });
    }

    testWidgets('本草筛选区在矮窗口内部滚动，预览整块可滚动', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(
        tester,
        const _LayoutScenario('landscape 890x402 200%', size: Size(890, 402), scale: 2.0),
        const KnowledgeScreen(),
      );
      await _openKnowledgeTab(tester, 2);
      expect(find.byKey(const ValueKey('herb-controls-scroll')), findsOneWidget);
      final herb = HerbRepository.getAll().first;
      await tester.tap(find.text(herb.name).first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('herb-preview-scroll')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('针灸四个子页在 402x640 / 200% / 键盘 inset 下无溢出', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(
        tester,
        const _LayoutScenario(
          '402x640 200% + IME 300',
          size: Size(402, 640),
          scale: 2.0,
          bottomInset: 300,
        ),
        const KnowledgeScreen(),
      );
      await _openKnowledgeTab(tester, 3);
      expect(find.byType(AcupunctureScreen), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '穴位处方');

      final acupunctureTabs = _acupunctureTabBar(tester);
      for (var index = 1; index < 4; index++) {
        acupunctureTabs.controller!.animateTo(index);
        for (var frame = 0; frame < 10; frame++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        if (index == 3) {
          await tester.runAsync(() async {
            await Future<void>.delayed(const Duration(milliseconds: 500));
          });
          await tester.pump();
        }
        expect(tester.takeException(), isNull, reason: '针灸子页 $index');
      }
    });

    testWidgets('全局搜索 360x640 / 200% 联想与激活筛选无横向溢出', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(
        tester,
        const _LayoutScenario('360x640 200%', size: Size(360, 640), scale: 2.0),
        const Scaffold(body: SearchTab()),
      );

      await tester.enterText(find.byType(TextField).first, '丹');
      await tester.pump(const Duration(milliseconds: 350));
      expect(tester.takeException(), isNull, reason: '联想建议');

      await tester.tap(find.textContaining('高级筛选'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('寒').first);
      await tester.pumpAndSettle();
      expect(find.text('清除筛选'), findsOneWidget);
      expect(
        tester.getRect(find.text('清除筛选')).right,
        lessThanOrEqualTo(360),
        reason: '清除筛选按钮不得横向越界',
      );
      expect(tester.takeException(), isNull);

      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump();
    });

    testWidgets('六经 tab 实际路由进入太阳病详情', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(
        tester,
        const _LayoutScenario('402x890 130%', size: Size(402, 890), scale: 1.3),
        const KnowledgeScreen(),
      );
      final sunEntry = find.text('太阳病').first;
      await tester.ensureVisible(sunEntry);
      await tester.pumpAndSettle();
      await tester.tap(sunEntry);
      await tester.pumpAndSettle();
      final detailButton = find.text('查看详情');
      await tester.ensureVisible(detailButton.first);
      await tester.pumpAndSettle();
      await tester.tap(detailButton.first);
      await tester.pumpAndSettle();
      expect(find.byType(MeridianDetailScreen), findsOneWidget);
      expect(find.text('核心症状'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('折叠屏与半折叠姿态（显式覆盖，真机折叠态仍 UNKNOWN）', () {
    const pages = <(String, Widget)>[
      ('太阳病', MeridianDetailScreen(meridian: '太阳')),
      ('内经速查', NeijingKnowledgeScreen()),
      ('工具', ToolsScreen()),
    ];

    for (final page in pages) {
      testWidgets('展开内屏 775x900 平折：${page.$1} 使用全宽且无溢出', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(
          tester,
          const _LayoutScenario(
            '775x900 200% dark flat fold',
            size: Size(775, 900),
            scale: 2.0,
            brightness: Brightness.dark,
            features: [_flatCrease],
          ),
          page.$2,
        );
        expect(find.byType(Scaffold), findsWidgets);
        expect(tester.takeException(), isNull);
      });

      testWidgets('UNKNOWN 折叠姿态 800x900：${page.$1} 不拆分内容且无溢出', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(
          tester,
          const _LayoutScenario(
            '800x900 200% unknown fold',
            size: Size(800, 900),
            scale: 2.0,
            features: [_unknownCrease],
          ),
          page.$2,
        );
        final scaffold = tester.getRect(find.byType(Scaffold).first);
        expect(scaffold.width, 800, reason: '未知折叠姿态按整屏连续画布布局');
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('半折叠合页内内经详情路由留在右侧安全面板', (tester) async {
      addTearDown(tester.view.reset);
      await _applyScenario(
        tester,
        const _LayoutScenario(
          '800x900 half-open hinge 200% dark',
          size: Size(800, 900),
          scale: 2.0,
          brightness: Brightness.dark,
          features: [_halfOpenHinge],
        ),
      );

      final routeKey = UniqueKey();
      final openKey = UniqueKey();
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: Row(
              children: [
                const SizedBox(width: 412),
                Expanded(
                  child: Builder(
                    builder: (sourceContext) => Center(
                      child: ElevatedButton(
                        key: openKey,
                        onPressed: () {
                          Navigator.of(sourceContext).push<void>(
                            FoldAwareMaterialPageRoute<void>(
                              sourceContext: sourceContext,
                              builder: (_) => KeyedSubtree(
                                key: routeKey,
                                child: const NeijingKnowledgeScreen(),
                              ),
                            ),
                          );
                        },
                        child: const Text('打开内经'),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          brightness: Brightness.dark,
          scale: 2.0,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(openKey));
      await tester.pumpAndSettle();

      final route = find.byKey(routeKey);
      expect(route, findsOneWidget);
      final bounds = tester.getRect(route);
      expect(bounds.left, greaterThanOrEqualTo(412), reason: '路由必须留在右侧物理面板');
      expect(bounds.right, lessThanOrEqualTo(800));
      expect(find.text('黄帝内经 · 速查'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('半折叠合页内真实根导航把工具与知识页面限制在单一面板', (tester) async {
      addTearDown(tester.view.reset);
      await _applyScenario(
        tester,
        const _LayoutScenario(
          '800x900 half-open hinge',
          size: Size(800, 900),
          features: [_halfOpenHinge],
        ),
      );
      await tester.pumpWidget(
        _app(
          HomeScreen(
            testScreens: const [
              Scaffold(body: Center(child: Text('AI 测试页'))),
              ToolsScreen(),
              KnowledgeScreen(),
              Scaffold(body: Center(child: Text('收藏测试页'))),
              Scaffold(body: Center(child: Text('设置测试页'))),
            ],
          ),
          brightness: Brightness.light,
          scale: 1.3,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('工具').last);
      await tester.pumpAndSettle();
      expect(find.text('实用工具'), findsOneWidget);
      expect(
        tester.getRect(find.byType(ToolsScreen)).right,
        lessThanOrEqualTo(388),
        reason: '半折叠时工具页必须留在左侧安全面板',
      );
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('知识').last);
      await tester.pumpAndSettle();
      expect(find.text('中医知识'), findsOneWidget);
      await _openKnowledgeTab(tester, 2);
      expect(
        tester.getRect(find.byType(KnowledgeScreen)).right,
        lessThanOrEqualTo(388),
        reason: '半折叠时知识页必须留在左侧安全面板',
      );
      expect(tester.takeException(), isNull);
    });
  });
}
