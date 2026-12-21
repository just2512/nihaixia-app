import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/data/formula_repository.dart';
import 'package:nihaisha_app/data/herb_repository.dart';
import 'package:nihaisha_app/screens/knowledge_screen.dart';
import 'package:nihaisha_app/theme/app_colors.dart';

Future<void> _pumpKnowledge(
  WidgetTester tester, {
  required Size size,
  double textScale = 1,
  Brightness brightness = Brightness.light,
  double keyboardInset = 0,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.view.viewInsets = FakeViewPadding(bottom: keyboardInset);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetViewInsets);
  final tokens =
      brightness == Brightness.dark ? AppColors.dark : AppColors.light;
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(
        brightness: brightness,
        colorScheme: AppColors.colorSchemeFor(brightness),
        extensions: [tokens],
        useMaterial3: true,
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: const KnowledgeScreen(),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('方剂'));
  await tester.pumpAndSettle();
}

Future<void> _tapFormulaRow(WidgetTester tester, String name) async {
  final row = find
      .descendant(
        of: find.byKey(const ValueKey('formula-list')),
        matching: find.text(name),
      )
      .first;
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await FormulaRepository.load();
    await HerbRepository.load();
  });

  final layoutCases = <(String, Size, double, Brightness)>[
    ('outer portrait 100%', const Size(402, 890), 1.0, Brightness.light),
    ('outer portrait 200%', const Size(402, 890), 2.0, Brightness.light),
    ('outer portrait dark 150%', const Size(402, 890), 1.5, Brightness.dark),
    ('inner expanded 100%', const Size(775, 900), 1.0, Brightness.light),
    ('inner expanded 200%', const Size(775, 900), 2.0, Brightness.light),
    ('inner expanded dark 150%', const Size(775, 900), 1.5, Brightness.dark),
    ('wide landscape 100%', const Size(890, 402), 1.0, Brightness.light),
    ('wide landscape 150%', const Size(890, 402), 1.5, Brightness.light),
    ('wide landscape 200%', const Size(890, 402), 2.0, Brightness.dark),
    ('small phone 100%', const Size(360, 640), 1.0, Brightness.light),
    ('small phone 200%', const Size(360, 640), 2.0, Brightness.light),
    ('large tablet 150%', const Size(1200, 800), 1.5, Brightness.light),
  ];

  for (final (label, size, scale, brightness) in layoutCases) {
    testWidgets('方剂页无溢出并保留全部筛选信息：$label', (tester) async {
      await _pumpKnowledge(
        tester,
        size: size,
        textScale: scale,
        brightness: brightness,
      );

      // Every existing filter and summary stays present.
      for (final meridian in const [
        '全部',
        '太阳',
        '阳明',
        '少阳',
        '太阴',
        '少阴',
        '厥阴',
      ]) {
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('formula-meridian-filters')),
            matching: find.text(meridian),
          ),
          findsOneWidget,
        );
      }
      for (final category in const [
        '金疮药',
        '倪海厦经验方',
        '解表剂',
        '止血剂',
        '驱虫剂',
      ]) {
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('formula-category-filters')),
            matching: find.text(category),
          ),
          findsOneWidget,
        );
      }
      expect(find.textContaining(RegExp(r'共 \d+ 首方剂')), findsOneWidget);
      expect(find.byKey(const ValueKey('formula-search-field')), findsOneWidget);
      expect(find.byKey(const ValueKey('formula-list')), findsOneWidget);
      expect(tester.getSize(find.byKey(const ValueKey('formula-list'))).height,
          greaterThan(0));

      if (size.width >= 600) {
        final formula = FormulaRepository.getAll().first;
        await _tapFormulaRow(tester, formula.name);
        expect(find.byKey(const ValueKey('formula-detail-pane')), findsOneWidget);
        expect(find.text('打开完整详情'), findsOneWidget);
        expect(find.text('适应证'), findsOneWidget);
        expect(find.text('组成'), findsOneWidget);
        final listWidth =
            tester.getSize(find.byKey(const ValueKey('formula-list'))).width;
        final detailWidth = tester
            .getSize(find.byKey(const ValueKey('formula-detail-pane')))
            .width;
        expect(listWidth, greaterThanOrEqualTo(248));
        expect(detailWidth, greaterThanOrEqualTo(300));
        expect(detailWidth, greaterThan(listWidth),
            reason: '展开屏应把更多空间让给方剂详情');
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('展开屏筛选与搜索状态在窗口折叠/展开及键盘弹出后保持', (tester) async {
    await _pumpKnowledge(tester, size: const Size(775, 900));

    await tester.enterText(
      find.byKey(const ValueKey('formula-search-field')),
      '桂枝汤',
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('formula-meridian-filters')),
        matching: find.text('太阳'),
      ),
    );
    await tester.pumpAndSettle();
    final filteredCountText = tester
        .widget<Text>(find.textContaining('共 '))
        .data!;
    expect(filteredCountText, isNot(contains('共 327 首方剂')));

    await _tapFormulaRow(tester, '桂枝汤');
    expect(find.text('打开完整详情'), findsOneWidget);

    // Collapse to outer screen: single-pane layout keeps the same state.
    tester.view.physicalSize = const Size(402, 890);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('formula-search-field')))
          .controller!
          .text,
      '桂枝汤',
    );
    final sunChip = tester.widget<FilterChip>(
      find.ancestor(
        of: find.text('太阳'),
        matching: find.byType(FilterChip),
      ),
    );
    expect(sunChip.selected, isTrue);
    expect(tester.takeException(), isNull);

    // Keyboard inset on the compact screen must not overflow or reset state.
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('formula-search-field')))
          .controller!
          .text,
      '桂枝汤',
    );
    expect(tester.takeException(), isNull);

    // Unfold again: the selected formula preview is restored.
    tester.view.viewInsets = FakeViewPadding.zero;
    tester.view.physicalSize = const Size(775, 900);
    await tester.pumpAndSettle();
    expect(find.text('打开完整详情'), findsOneWidget);
    expect(find.text('适应证'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('formula-search-field')))
          .controller!
          .text,
      '桂枝汤',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('窄屏筛选行横向滚动且可选择末尾分类', (tester) async {
    await _pumpKnowledge(tester, size: const Size(402, 890));
    final categoryRow = find.byKey(const ValueKey('formula-category-filters'));
    final scrollView = tester.widget<SingleChildScrollView>(categoryRow);
    expect(scrollView.scrollDirection, Axis.horizontal);

    final firstVisible = tester.getRect(find.text('全部').last);
    await tester.dragUntilVisible(
      find.text('驱虫剂'),
      categoryRow,
      const Offset(-160, 0),
    );
    await tester.pumpAndSettle();
    final lastRect = tester.getRect(find.text('驱虫剂'));
    expect(lastRect.left, isNot(equals(firstVisible.left)));
    expect(lastRect.right, lessThanOrEqualTo(402));
    await tester.tap(find.text('驱虫剂'));
    await tester.pumpAndSettle();
    final chosen = tester.widget<ChoiceChip>(
      find.ancestor(
        of: find.text('驱虫剂'),
        matching: find.byType(ChoiceChip),
      ),
    );
    expect(chosen.selected, isTrue);
    expect(find.textContaining(RegExp(r'共 \d+ 首方剂')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('最长方名在窄屏与展开屏、200% 字号下不溢出', (tester) async {
    final formulas = FormulaRepository.getAll();
    final longest = formulas.reduce(
      (a, b) => a.name.length >= b.name.length ? a : b,
    );
    expect(longest.name.length, greaterThan(6));

    await _pumpKnowledge(
      tester,
      size: const Size(402, 890),
      textScale: 2.0,
    );
    await tester.enterText(
      find.byKey(const ValueKey('formula-search-field')),
      longest.name,
    );
    await tester.pumpAndSettle();
    expect(find.text(longest.name), findsWidgets);
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(775, 900);
    await tester.pumpAndSettle();
    await _tapFormulaRow(tester, longest.name);
    expect(find.text('打开完整详情'), findsOneWidget);
    expect(find.text(longest.name), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('极矮窗口下筛选区内部滚动，列表与详情仍有可用高度', (tester) async {
    await _pumpKnowledge(tester, size: const Size(890, 402));
    final listHeight =
        tester.getSize(find.byKey(const ValueKey('formula-list'))).height;
    expect(listHeight, greaterThan(40));
    final formula = FormulaRepository.getAll().first;
    await _tapFormulaRow(tester, formula.name);
    expect(find.byKey(const ValueKey('formula-preview-scroll')), findsOneWidget);
    expect(find.text('打开完整详情'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
