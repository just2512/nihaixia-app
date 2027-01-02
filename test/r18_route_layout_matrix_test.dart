import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:nihaisha_app/data/acupoint_repository.dart';
import 'package:nihaisha_app/data/acupuncture_repository.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/data/formula_repository.dart';
import 'package:nihaisha_app/data/guji_data.dart';
import 'package:nihaisha_app/data/herb_repository.dart';
import 'package:nihaisha_app/data/medical_case_data.dart';
import 'package:nihaisha_app/data/settings_repository.dart';
import 'package:nihaisha_app/data/yijing_data.dart';
import 'package:nihaisha_app/data/zhenjiu_lecture_index.dart';
import 'package:nihaisha_app/data/ziwei_case_data.dart';
import 'package:nihaisha_app/engine/yijing_engine.dart';
import 'package:nihaisha_app/screens/bencao_library_screen.dart';
import 'package:nihaisha_app/screens/classic_library_screen.dart';
import 'package:nihaisha_app/screens/formula_detail_screen.dart';
import 'package:nihaisha_app/screens/festival_lookup_screen.dart';
import 'package:nihaisha_app/screens/guji_library_screen.dart';
import 'package:nihaisha_app/screens/herb_related_screens.dart';
import 'package:nihaisha_app/screens/home_screen.dart';
import 'package:nihaisha_app/screens/knowledge_screen.dart';
import 'package:nihaisha_app/screens/markdown_doc_screen.dart';
import 'package:nihaisha_app/screens/medical_case_detail_screen.dart';
import 'package:nihaisha_app/screens/medical_case_insights_screen.dart';
import 'package:nihaisha_app/screens/medical_case_library_screen.dart';
import 'package:nihaisha_app/screens/meridian_detail_screen.dart';
import 'package:nihaisha_app/screens/neijing_entries_screen.dart';
import 'package:nihaisha_app/screens/neijing_knowledge_screen.dart';
import 'package:nihaisha_app/screens/neijing_library_screen.dart';
import 'package:nihaisha_app/screens/neijing_search_screen.dart';
import 'package:nihaisha_app/screens/symptom_check_screen.dart';
import 'package:nihaisha_app/screens/tools_screen.dart';
import 'package:nihaisha_app/screens/yijing_detail_screen.dart';
import 'package:nihaisha_app/screens/yijing_result_screen.dart';
import 'package:nihaisha_app/screens/zhenjiu_library_screen.dart';
import 'package:nihaisha_app/screens/ziwei_chart_screen.dart';
import 'package:nihaisha_app/screens/ziwei_doc_screen.dart';
import 'package:nihaisha_app/theme/app_colors.dart';
import 'package:nihaisha_app/widgets/adaptive_home_navigation.dart';
import 'package:nihaisha_app/widgets/solar_term_card.dart';

var _databaseSequence = 0;
late List<MedicalCase> _medicalCases;

String _gujiFixtureFor(GujiBook book) {
  final buffer = StringBuffer('《${book.title}》测试前言\n');
  for (var index = 0; index < 6; index++) {
    final serial = (index + 1).toString().padLeft(3, '0');
    buffer
      ..writeln('====')
      ..writeln('第$serial章')
      ..writeln('====')
      ..writeln(
        '章节$serial：${book.id} 原文内容，用于检索、显示和布局回归。'
        '太阳病，脉浮，头项强痛而恶寒。桂枝汤主之。',
      );
  }
  return buffer.toString();
}

class _GujiTestAssetBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    final books = kGujiBooks.where((book) => book.asset == key);
    if (books.isEmpty) {
      throw FlutterError('Unexpected test asset request: $key');
    }
    final bytes = Uint8List.fromList(utf8.encode(_gujiFixtureFor(books.first)));
    return ByteData.sublistView(bytes);
  }
}

class _LayoutScenario {
  const _LayoutScenario(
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
  AssetBundle? bundle,
}) {
  final tokens = brightness == Brightness.dark
      ? AppColors.dark
      : AppColors.light;
  return MaterialApp(
    key: UniqueKey(),
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: AppColors.colorSchemeFor(brightness),
      extensions: [tokens],
      cardTheme: const CardThemeData(elevation: 0),
    ),
    builder: (context, child) {
      Widget scoped = MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      );
      if (bundle != null) {
        scoped = DefaultAssetBundle(bundle: bundle, child: scoped);
      }
      return scoped;
    },
    home: home,
  );
}

Future<void> _pumpScene(
  WidgetTester tester,
  _LayoutScenario scenario,
  Widget home, {
  AssetBundle? bundle,
}) async {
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
    _app(
      home,
      brightness: scenario.brightness,
      scale: scenario.scale,
      bundle: bundle,
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _waitForAsync(WidgetTester tester, int milliseconds) async {
  await tester.runAsync(
    () => Future<void>.delayed(Duration(milliseconds: milliseconds)),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
}

/// 从真实路由入口（main → HomeScreen → 各 tab/工具/知识库/详情）枚举出的
/// 全部页面类。r17 矩阵覆盖一批、r18 矩阵覆盖新增/补齐一批；两套矩阵合起来
/// 必须覆盖 lib/ 中所有可路由 Screen（已退役的旧聊天页源文件显式跳过，
/// LocalAiInterviewScreen 由并行 Worker C 所有，不在布局矩阵范围）。
const _coveredByR17OrR18 = <String>{
  'AcupointDetailScreen',
  'AcupunctureScreen',
  'AiModelSettingsScreen',
  'AssistantHistoryScreen',
  'BaZiPaipanScreen',
  'BenCaoLibraryScreen',
  'BookmarksScreen',
  'ChengguBoneScreen',
  'ClassicLibraryScreen',
  'CriticalIllnessListScreen',
  'DailyAlmanacScreen',
  'DiagnosisHistoryScreen',
  'DosageConverterScreen',
  'DreamScreen',
  'FestivalLookupScreen',
  'FormulaDetailScreen',
  'GuanshaScreen',
  'GujiBookScreen',
  'GujiChapterScreen',
  'GujiLibraryScreen',
  'HerbDetailScreen',
  'HerbRelatedCasesScreen',
  'HerbRelatedCriticalScreen',
  'HerbRelatedFormulasScreen',
  'HomeScreen',
  'HuangdiSijiScreen',
  'KnowledgeScreen',
  'MarkdownDocScreen',
  'MedicalCaseDetailScreen',
  'MedicalCaseInsightsScreen',
  'MedicalCaseLibraryScreen',
  'MeihuaScreen',
  'MeridianDetailScreen',
  'MingGuaCalculatorScreen',
  'MingGuaLibraryScreen',
  'NeijingEntriesScreen',
  'NeijingKnowledgeScreen',
  'NeijingLibraryScreen',
  'NeijingSearchScreen',
  'SanshanLingqianScreen',
  'SavedChartsScreen',
  'SettingsScreen',
  'ShangHanJinguiScreen',
  'ShoushengDebtScreen',
  'SolarTermSectionScreen',
  'SymptomCheckScreen',
  'ToolsScreen',
  'XiaoliurenScreen',
  'YiJingHexagramDetailScreen',
  'YiJingResultScreen',
  'YiJingScreen',
  'YunQiScreen',
  'YuxiajiOmenScreen',
  'ZhenjiuLibraryScreen',
  'ZiweiCasesListScreen',
  'ZiweiChartScreen',
  'ZiweiDocScreen',
  'ZiweiReferenceScreen',
  'ZiWuLiuZhuScreen',
};

const _notInMatrixByDesign = <String>{
  'LocalAiInterviewScreen', // Worker C 所有权，本轮不纳入布局矩阵
};

/// 已退役的旧聊天页源文件：不得被 import/构造（见退役审计测试），
/// 因此清单扫描按文件路径跳过而不是在矩阵中引用其类名。
const _retiredScreenFile = 'lib/screens/chat_screen.dart';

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
    _medicalCases = await getAllMedicalCases();
  });

  setUp(() async {
    DatabaseHelper.configureTestDatabase(
      'r18_route_layout_${DateTime.now().microsecondsSinceEpoch}_${_databaseSequence++}.db',
      factory: databaseFactoryFfi,
    );
    await DatabaseHelper.instance.database;
    await SettingsRepository.instance.setHideSolarTermCard(false);
    GujiRepository.clearCache();
  });

  tearDown(() async {
    GujiRepository.clearCache();
    await DatabaseHelper.closeTestDatabase();
  });

  group('真实路由页面清单（全部可达页面纳入矩阵）', () {
    test('lib 中所有路由页面类均被 r17/r18 矩阵覆盖或显式排除', () {
      final directories = [Directory('lib/screens'), Directory('lib/widgets')];
      final screenClasses = <String>{};
      final classPattern = RegExp(
        r'class\s+([A-Z][A-Za-z0-9]*Screen)\s+extends\s+(?:Stateful|Stateless)Widget',
      );
      for (final dir in directories) {
        for (final entity in dir.listSync(recursive: true)) {
          if (entity is! File || !entity.path.endsWith('.dart')) continue;
          final normalizedPath = entity.path
              .replaceAll('\\', '/')
              .replaceFirst('./', '');
          if (normalizedPath.endsWith(_retiredScreenFile)) continue;
          final source = entity.readAsStringSync();
          for (final match in classPattern.allMatches(source)) {
            screenClasses.add(match.group(1)!);
          }
        }
      }
      final unaccounted =
          screenClasses
              .difference(_coveredByR17OrR18)
              .difference(_notInMatrixByDesign)
              .toList()
            ..sort();
      expect(
        unaccounted,
        isEmpty,
        reason: '以下页面未纳入 r17/r18 布局矩阵，请补矩阵或确认不可达: $unaccounted',
      );
      // 已退役旧聊天页已被跳过；同时确保清单未误删可路由页面。
      expect(screenClasses.contains('HomeScreen'), isTrue);
      expect(screenClasses.contains('ToolsScreen'), isTrue);
      expect(screenClasses.contains('ZiweiChartScreen'), isTrue);
      expect(screenClasses.contains('GujiBookScreen'), isTrue);
      expect(screenClasses.contains('MedicalCaseInsightsScreen'), isTrue);
      expect(screenClasses.contains('NeijingSearchScreen'), isTrue);
    });

    test('真实导航入口引用到的 Screen 全部在覆盖清单内', () {
      const routeSources = [
        'lib/main.dart',
        'lib/screens/home_screen.dart',
        'lib/screens/tools_screen.dart',
        'lib/screens/knowledge_screen.dart',
        'lib/screens/bookmarks_screen.dart',
        'lib/screens/settings_screen.dart',
        'lib/screens/neijing_knowledge_screen.dart',
        'lib/screens/classic_library_screen.dart',
        'lib/screens/guji_library_screen.dart',
        'lib/screens/herb_detail_screen.dart',
        'lib/screens/medical_case_library_screen.dart',
        'lib/screens/medical_case_detail_screen.dart',
        'lib/screens/ziwei_chart_screen.dart',
        'lib/screens/ziwei_reference_screen.dart',
        'lib/screens/ziwei_cases_list_screen.dart',
        'lib/screens/yijing_screen.dart',
        'lib/screens/yijing_result_screen.dart',
        'lib/screens/minggua_calculator_screen.dart',
        'lib/screens/acupoint_detail_screen.dart',
        'lib/screens/acupuncture_screen.dart',
        'lib/screens/search_tab.dart',
        'lib/screens/bencao_library_screen.dart',
        'lib/screens/zhenjiu_library_screen.dart',
        'lib/screens/neijing_library_screen.dart',
        'lib/screens/shanghan_jingui_screen.dart',
        'lib/screens/herb_related_screens.dart',
        'lib/screens/assistant_history_screen.dart',
        'lib/screens/diagnosis_history_screen.dart',
      ];
      final reference = RegExp(r'([A-Z][A-Za-z0-9]*Screen)(?:\s*\(|\.)');
      final referenced = <String>{};
      for (final path in routeSources) {
        final source = File(path).readAsStringSync();
        for (final match in reference.allMatches(source)) {
          referenced.add(match.group(1)!);
        }
      }
      referenced.removeAll(_notInMatrixByDesign);
      referenced.removeAll(_coveredByR17OrR18);
      expect(
        referenced,
        isEmpty,
        reason: '导航入口引用了未登记页面: ${referenced.toList()..sort()}',
      );
    });
  });

  group('r18 新增真实路由页面巡检', () {
    final sweepScenarios = <_LayoutScenario>[
      _LayoutScenario(
        'portrait 360x640 200% dark',
        size: const Size(360, 640),
        scale: 2.0,
        brightness: Brightness.dark,
      ),
      _LayoutScenario(
        'portrait 360x640 130%',
        size: const Size(360, 640),
        scale: 1.3,
      ),
      _LayoutScenario(
        'landscape 890x402 200% status24',
        size: const Size(890, 402),
        scale: 2.0,
        brightness: Brightness.dark,
        topPadding: 24,
      ),
      _LayoutScenario(
        'status 32 / nav 24 / 150%',
        size: const Size(402, 890),
        scale: 1.5,
        topPadding: 32,
        bottomPadding: 24,
      ),
      _LayoutScenario(
        'short 402x640 200% + IME 300',
        size: const Size(402, 640),
        scale: 2.0,
        bottomInset: 300,
        topPadding: 32,
        bottomPadding: 24,
      ),
    ];

    final cast = YiJingEngine.castByNumbers(3, 7);
    final gujiBook = kGujiBooks.first;

    final pages = <String, ({Widget Function() build, int settleMs})>{
      '方剂详情': (
        build: () =>
            FormulaDetailScreen(formula: FormulaRepository.getAll().first),
        settleMs: 0,
      ),
      '六经详情': (
        build: () => const MeridianDetailScreen(meridian: '太阳'),
        settleMs: 0,
      ),
      '内经速查': (build: () => const NeijingKnowledgeScreen(), settleMs: 0),
      '内经阅读库': (build: () => const NeijingLibraryScreen(), settleMs: 0),
      '本草讲稿': (build: () => const BenCaoLibraryScreen(), settleMs: 0),
      '针灸讲稿': (build: () => const ZhenjiuLibraryScreen(), settleMs: 0),
      '内经结构化条目': (build: () => const NeijingEntriesScreen(), settleMs: 0),
      '内经全文搜索': (build: () => const NeijingSearchScreen(), settleMs: 0),
      '古籍章节目录': (build: () => GujiBookScreen(book: gujiBook), settleMs: 350),
      '古籍章节正文': (
        build: () => GujiChapterScreen(
          book: gujiBook,
          chapter: GujiChapter(
            index: 0,
            title: '第一章 测试正文',
            body:
                '太阳病，脉浮，头项强痛而恶寒。\n桂枝汤主之。\n'
                '这一段正文用于验证大字号、窄屏、横屏与键盘场景下的换行和滚动。',
          ),
        ),
        settleMs: 350,
      ),
      '通用Markdown阅读': (
        build: () => const MarkdownDocScreen(
          title: '测试阅读页',
          content:
              '# 标题\n\n正文内容，用于布局回归测试。\n\n## 第二节\n\n'
              '这是较长的正文段落，用来检查大字号下的换行与滚动是否正常。'
              '太阳病，脉浮，头项强痛而恶寒。桂枝汤主之。',
          linkFormulas: true,
        ),
        settleMs: 0,
      ),
      '紫微排盘': (
        build: () => ZiweiChartScreen(initialSolar: DateTime(2000, 8, 16, 10)),
        settleMs: 200,
      ),
      '紫微原文': (
        build: () => ZiweiDocScreen(
          entry: kZiweiOverview,
          loadDocument: (_) async =>
              '## 紫微斗数总论\n\n${'紫微星系与十二宫位说明。' * 12}\n\n'
              '${'行运与四化说明。' * 12}',
        ),
        settleMs: 150,
      ),
      '易经结果': (
        build: () => YiJingResultScreen(
          cast: cast,
          executionArguments: const {
            'method': 'number',
            'first': '3',
            'second': '7',
          },
        ),
        settleMs: 100,
      ),
      '卦辞详情': (
        build: () => YiJingHexagramDetailScreen(hex: kHexagrams[0]),
        settleMs: 100,
      ),
      '医案详情': (
        build: () => MedicalCaseDetailScreen(
          c: _medicalCases[1],
          allCases: _medicalCases,
        ),
        settleMs: 300,
      ),
      '医案洞察': (
        build: () => MedicalCaseInsightsScreen(all: _medicalCases),
        settleMs: 900,
      ),
      '关联医案': (
        build: () =>
            HerbRelatedCasesScreen(herb: HerbRepository.getAll().first),
        settleMs: 350,
      ),
      '关联闭门课': (
        build: () =>
            HerbRelatedCriticalScreen(herb: HerbRepository.getAll().first),
        settleMs: 100,
      ),
      '关联方剂': (
        build: () =>
            HerbRelatedFormulasScreen(herb: HerbRepository.getAll().first),
        settleMs: 100,
      ),
    };

    for (final entry in pages.entries) {
      for (final scenario in sweepScenarios) {
        testWidgets('${entry.key} 无溢出：${scenario.label}', (tester) async {
          addTearDown(tester.view.reset);
          await _pumpScene(
            tester,
            scenario,
            entry.value.build(),
            bundle: _GujiTestAssetBundle(),
          );
          if (entry.value.settleMs > 0) {
            await _waitForAsync(tester, entry.value.settleMs);
          }
          expect(tester.takeException(), isNull, reason: '${entry.key} 初始');
          for (var page = 0; page < 3; page++) {
            final scrollables = find.byType(Scrollable);
            if (scrollables.evaluate().isEmpty) break;
            await tester.drag(
              scrollables.first,
              const Offset(0, -300),
              warnIfMissed: false,
            );
            await tester.pump(const Duration(milliseconds: 200));
            expect(
              tester.takeException(),
              isNull,
              reason: '${entry.key} scroll $page ${scenario.label}',
            );
          }
          if (scenario.topPadding > 0) {
            final appBar = find.byType(AppBar);
            if (appBar.evaluate().isNotEmpty) {
              final title = find.descendant(
                of: appBar.first,
                matching: find.byType(Text),
              );
              if (title.evaluate().isNotEmpty) {
                expect(
                  tester.getTopLeft(title.first).dy,
                  greaterThanOrEqualTo(scenario.topPadding),
                  reason: '${entry.key} 标题必须位于状态栏安全区下方',
                );
              }
            }
          }
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
        });
      }
    }

    testWidgets('横屏状态栏高度变化（24 → 0 → 40）不重叠不溢出', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(
        tester,
        const _LayoutScenario(
          'landscape 890x402 200% status24',
          size: Size(890, 402),
          scale: 2.0,
          brightness: Brightness.dark,
          topPadding: 24,
        ),
        const ToolsScreen(),
      );
      Future<void> expectTitleBelow(double padding) async {
        tester.view.padding = FakeViewPadding(top: padding);
        tester.view.viewPadding = FakeViewPadding(top: padding);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        final title = find.descendant(
          of: find.byType(AppBar),
          matching: find.text('实用工具'),
        );
        expect(title, findsOneWidget);
        expect(
          tester.getTopLeft(title).dy,
          greaterThanOrEqualTo(padding),
          reason: '状态栏高度 $padding 时标题必须在其下方',
        );
        expect(tester.takeException(), isNull, reason: '状态栏高度 $padding');
      }

      await expectTitleBelow(24);
      await expectTitleBelow(0);
      await expectTitleBelow(40);
    });
  });

  group('系统状态栏与侧栏安全区', () {
    final destinations = const [
      AppNavigationDestination(
        icon: Icon(Icons.chat_bubble_outline),
        selectedIcon: Icon(Icons.chat),
        label: 'AI',
      ),
      AppNavigationDestination(
        icon: Icon(Icons.grid_view_outlined),
        selectedIcon: Icon(Icons.grid_view_rounded),
        label: '工具',
      ),
      AppNavigationDestination(
        icon: Icon(Icons.menu_book_outlined),
        selectedIcon: Icon(Icons.menu_book),
        label: '知识',
      ),
      AppNavigationDestination(
        icon: Icon(Icons.bookmark_border),
        selectedIcon: Icon(Icons.bookmark),
        label: '收藏',
      ),
      AppNavigationDestination(
        icon: Icon(Icons.settings_outlined),
        selectedIcon: Icon(Icons.settings),
        label: '设置',
      ),
    ];

    testWidgets('宽屏/横屏侧栏 Logo 与底部控件避让状态栏与手势条', (tester) async {
      addTearDown(tester.view.reset);
      for (final scenario in const [
        _LayoutScenario(
          'landscape 890x402 200% status24 nav24',
          size: Size(890, 402),
          scale: 2.0,
          topPadding: 24,
          bottomPadding: 24,
          brightness: Brightness.dark,
        ),
        _LayoutScenario(
          'wide 900x900 150% status32 nav24',
          size: Size(900, 900),
          scale: 1.5,
          topPadding: 32,
          bottomPadding: 24,
        ),
      ]) {
        await _pumpScene(
          tester,
          scenario,
          AdaptiveHomeNavigation(
            currentIndex: 0,
            onDestinationSelected: (_) {},
            destinations: destinations,
            screens: List.generate(
              destinations.length,
              (index) => Scaffold(
                appBar: AppBar(title: Text('页面 $index')),
                body: Center(child: Text('内容 $index')),
              ),
            ),
          ),
        );
        final logo = find.descendant(
          of: find.byType(NavigationRail),
          matching: find.byType(Image),
        );
        expect(logo, findsOneWidget, reason: '${scenario.label} 侧栏 Logo');
        expect(
          tester.getTopLeft(logo).dy,
          greaterThanOrEqualTo(scenario.topPadding),
          reason: '${scenario.label} 侧栏 Logo 不得压进系统通知栏',
        );
        final themeToggle = find.byTooltip('切换深色模式');
        final toggle = themeToggle.evaluate().isNotEmpty
            ? themeToggle
            : find.byTooltip('切换浅色模式');
        expect(toggle, findsOneWidget);
        expect(
          tester.getBottomLeft(toggle).dy,
          lessThanOrEqualTo(scenario.size.height - scenario.bottomPadding),
          reason: '${scenario.label} 侧栏底部按钮不得被手势条遮挡',
        );
        expect(tester.takeException(), isNull, reason: scenario.label);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    });

    testWidgets('紧凑布局 AppBar 标题避让状态栏、底部导航避让手势条', (tester) async {
      addTearDown(tester.view.reset);
      const scenario = _LayoutScenario(
        'portrait 402x890 150% status32 nav24',
        size: Size(402, 890),
        scale: 1.5,
        topPadding: 32,
        bottomPadding: 24,
      );
      await _pumpScene(
        tester,
        scenario,
        HomeScreen(
          testScreens: const [
            ToolsScreen(),
            Scaffold(body: Center(child: Text('工具占位'))),
            Scaffold(body: Center(child: Text('知识占位'))),
            Scaffold(body: Center(child: Text('收藏占位'))),
            Scaffold(body: Center(child: Text('设置占位'))),
          ],
        ),
      );
      final title = find.descendant(
        of: find.byType(AppBar),
        matching: find.text('实用工具'),
      );
      expect(title, findsOneWidget);
      expect(tester.getTopLeft(title).dy, greaterThanOrEqualTo(32));
      final selectedIcon = find.byIcon(Icons.chat);
      expect(selectedIcon, findsOneWidget);
      expect(
        tester.getRect(selectedIcon).bottom,
        lessThanOrEqualTo(scenario.size.height - 24),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('知识库占屏、筛选区比例与键盘', () {
    testWidgets('200% 字号下节气卡占屏不超过 1/4 且可滚动查看全文', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(
        tester,
        const _LayoutScenario(
          'portrait 360x640 200% dark',
          size: Size(360, 640),
          scale: 2.0,
          brightness: Brightness.dark,
        ),
        const KnowledgeScreen(),
      );
      final viewport = find.byKey(
        const ValueKey('knowledge-solar-card-viewport'),
      );
      expect(viewport, findsOneWidget);
      final solarHeight = tester.getSize(viewport).height;
      expect(
        solarHeight,
        lessThanOrEqualTo(640 * 0.25),
        reason: '节气卡为辅助入口，200% 字号下也不得占屏超过 25%',
      );
      expect(
        find.descendant(of: viewport, matching: find.byType(SolarTermCard)),
        findsOneWidget,
      );
      // 卡片内容在受限视口内可滚动，信息不丢失。
      final solarScroll = find.descendant(
        of: viewport,
        matching: find.byType(SingleChildScrollView),
      );
      expect(solarScroll, findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('键盘弹出时隐藏节气卡，方剂筛选区不超过正文 75%', (tester) async {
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
      expect(
        find.byType(SolarTermCard),
        findsNothing,
        reason: '键盘弹出时应让出辅助卡片高度给搜索与筛选',
      );
      final tabBar = tester
          .widgetList<TabBar>(find.byType(TabBar))
          .firstWhere((bar) => bar.controller?.length == 7);
      tabBar.controller!.animateTo(1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final controls = find.byKey(const ValueKey('formula-controls-scroll'));
      final list = find.byKey(const ValueKey('formula-list'));
      expect(controls, findsOneWidget);
      expect(list, findsOneWidget);
      final controlsHeight = tester.getSize(controls).height;
      final listHeight = tester.getSize(list).height;
      expect(listHeight, greaterThan(0));
      expect(
        controlsHeight,
        lessThanOrEqualTo(listHeight * 0.75),
        reason: '筛选区不得挤占正文：controls=$controlsHeight list=$listHeight',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('200% 字号正常屏：方剂列表正文至少为筛选区 1.3 倍', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(
        tester,
        const _LayoutScenario(
          'portrait 360x640 200% dark',
          size: Size(360, 640),
          scale: 2.0,
          brightness: Brightness.dark,
        ),
        const KnowledgeScreen(),
      );
      final tabBar = tester
          .widgetList<TabBar>(find.byType(TabBar))
          .firstWhere((bar) => bar.controller?.length == 7);
      tabBar.controller!.animateTo(1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final controlsHeight = tester
          .getSize(find.byKey(const ValueKey('formula-controls-scroll')))
          .height;
      final listHeight = tester
          .getSize(find.byKey(const ValueKey('formula-list')))
          .height;
      expect(listHeight, greaterThan(controlsHeight * 1.3));
      expect(tester.takeException(), isNull);
    });

    testWidgets('横屏 200% 隐藏节气卡，七 tab 与搜索/针灸/内经顶区不溢出', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(
        tester,
        const _LayoutScenario(
          'landscape 890x402 200% status24',
          size: Size(890, 402),
          scale: 2.0,
          brightness: Brightness.dark,
          topPadding: 24,
        ),
        const KnowledgeScreen(),
      );
      expect(find.byType(SolarTermCard), findsNothing);
      final tabBar = tester
          .widgetList<TabBar>(find.byType(TabBar))
          .firstWhere((bar) => bar.controller?.length == 7);
      for (final index in const [1, 2, 3, 4, 6]) {
        tabBar.controller!.animateTo(index);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(tester.takeException(), isNull, reason: 'tab $index');
      }
      // 搜索 tab 顶区上限 40%
      tabBar.controller!.animateTo(6);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      final header = find.byKey(const ValueKey('search-header-scroll'));
      if (header.evaluate().isNotEmpty) {
        expect(tester.getSize(header).height, lessThanOrEqualTo(402 * 0.41));
      }
      expect(tester.takeException(), isNull);
    });
  });

  group('键盘场景页面溢出回归', () {
    const keyboardScenarios = <_LayoutScenario>[
      _LayoutScenario(
        'landscape 890x402 200% + IME 300',
        size: Size(890, 402),
        scale: 2.0,
        brightness: Brightness.dark,
        bottomInset: 300,
        topPadding: 24,
        bottomPadding: 24,
      ),
      _LayoutScenario(
        'portrait 360x640 200% + IME 300',
        size: Size(360, 640),
        scale: 2.0,
        bottomInset: 300,
        topPadding: 32,
        bottomPadding: 24,
      ),
    ];

    final pages = <String, ({Widget Function() build, int settleMs})>{
      '节日查询': (build: () => const FestivalLookupScreen(), settleMs: 0),
      '医案库': (build: () => const MedicalCaseLibraryScreen(), settleMs: 600),
      '古籍章节目录': (
        build: () => GujiBookScreen(book: kGujiBooks.first),
        settleMs: 350,
      ),
      '内经阅读库': (build: () => const NeijingLibraryScreen(), settleMs: 0),
      '本草讲稿': (build: () => const BenCaoLibraryScreen(), settleMs: 0),
      '针灸讲稿': (build: () => const ZhenjiuLibraryScreen(), settleMs: 0),
      '内经结构化条目': (build: () => const NeijingEntriesScreen(), settleMs: 0),
    };

    for (final entry in pages.entries) {
      for (final scenario in keyboardScenarios) {
        testWidgets('${entry.key} ${scenario.label}', (tester) async {
          addTearDown(tester.view.reset);
          await _pumpScene(
            tester,
            scenario,
            entry.value.build(),
            bundle: _GujiTestAssetBundle(),
          );
          if (entry.value.settleMs > 0) {
            await _waitForAsync(tester, entry.value.settleMs);
          }
          // 确认页面真实内容已加载（避免只测 loading 态）。
          if (entry.key == '医案库') {
            expect(find.textContaining('共 '), findsWidgets);
          }
          if (entry.key == '古籍章节目录') {
            expect(find.textContaining('第001章'), findsWidgets);
          }
          if (entry.key == '内经阅读库' ||
              entry.key == '本草讲稿' ||
              entry.key == '针灸讲稿') {
            expect(find.byType(ClassicLibraryScreen), findsOneWidget);
            expect(find.byType(TextField), findsOneWidget);
          }
          expect(tester.takeException(), isNull, reason: '${entry.key} 初始');
          await tester.drag(
            find.byType(Scrollable).last,
            const Offset(0, -200),
            warnIfMissed: false,
          );
          await tester.pump(const Duration(milliseconds: 200));
          expect(tester.takeException(), isNull, reason: '${entry.key} 滚动');
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
        });
      }
    }
  });

  group('底部弹层与键盘', () {
    testWidgets('症状自查健康基线弹层 200% + 状态栏 + 手势条无溢出', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(
        tester,
        const _LayoutScenario(
          'portrait 360x640 200% dark status32 nav24',
          size: Size(360, 640),
          scale: 2.0,
          brightness: Brightness.dark,
          topPadding: 32,
          bottomPadding: 24,
        ),
        const SymptomCheckScreen(),
      );
      Future<void> tapOption(String text) async {
        final target = find.descendant(
          of: find.byType(ChoiceChip),
          matching: find.textContaining(text),
        );
        for (var i = 0; i < 30 && target.evaluate().isEmpty; i++) {
          await tester.drag(find.byType(ListView).first, const Offset(0, -180));
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(target, findsWidgets, reason: '应能找到症状选项：$text');
        await tester.ensureVisible(target.first);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(target.first);
        await tester.pump(const Duration(milliseconds: 100));
      }

      await tapOption('不发烧也不怕冷');
      await tapOption('手脚温热（正常·阳）');
      await tapOption('不渴');
      await tapOption('一觉到天亮');
      final button = find.byType(FilledButton);
      expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('倪师六条健康基线全部达标'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '健康基线弹层初始');
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -300));
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull, reason: '健康基线弹层滚动');
      // 弹层内容位于安全区内，不被底部手势条遮挡。
      final sheetText = find.textContaining('继续保持');
      expect(
        tester.getBottomLeft(sheetText).dy,
        lessThanOrEqualTo(640 - 24 + 1),
        reason: '弹层正文必须避让底部手势条',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('证型结果弹层 200% + 状态栏 + 手势条可滚动无溢出', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(
        tester,
        const _LayoutScenario(
          'portrait 360x640 200% dark status32 nav24',
          size: Size(360, 640),
          scale: 2.0,
          brightness: Brightness.dark,
          topPadding: 32,
          bottomPadding: 24,
        ),
        const SymptomCheckScreen(),
      );
      Future<void> tapOption(String text) async {
        final target = find.descendant(
          of: find.byType(ChoiceChip),
          matching: find.textContaining(text),
        );
        for (var i = 0; i < 30 && target.evaluate().isEmpty; i++) {
          await tester.drag(find.byType(ListView).first, const Offset(0, -180));
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(target, findsWidgets, reason: '应能找到症状选项：$text');
        await tester.ensureVisible(target.first);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(target.first);
        await tester.pump(const Duration(milliseconds: 100));
      }

      await tapOption('发热 + 怕冷');
      await tapOption('手脚冰冷（阴·阳虚）');
      await tapOption('不渴');
      await tapOption('不容易出汗');
      final button = find.byType(FilledButton);
      expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('自查结果'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '证型弹层初始');
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -400));
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull, reason: '证型弹层滚动');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });
}
