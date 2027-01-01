// 上游 main 方剂别名切片回归（fcd71ad9 / dc397a3f / cdce0249 / 8fe708cb）：
// - 20 首方剂补齐异写/简称别名（不改变 fork 328 条与重复变体策略）
// - getByName / resolveFormula 对别名精确解析
// - aliasNames 过滤称号/外治名/正名重复，保留加减方名与 2 字「白散」
// - MarkdownDocScreen 正文按别名注入 formula:// 链接
// 运行：flutter test test/formula_upstream_main_alias_slice_test.dart
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nihaisha_app/data/formula_repository.dart';
import 'package:nihaisha_app/screens/markdown_doc_screen.dart';
import 'package:nihaisha_app/theme/app_colors.dart';

TapGestureRecognizer? _findTapRecognizer(InlineSpan span, String label) {
  if (span is TextSpan) {
    if (span.text == label && span.recognizer is TapGestureRecognizer) {
      return span.recognizer as TapGestureRecognizer;
    }
    for (final c in span.children ?? const <InlineSpan>[]) {
      final r = _findTapRecognizer(c, label);
      if (r != null) return r;
    }
  }
  return null;
}

TapGestureRecognizer? _findRenderedLink(WidgetTester tester, String label) {
  for (final rt in tester.widgetList<RichText>(find.byType(RichText))) {
    final r = _findTapRecognizer(rt.text, label);
    if (r != null) return r;
  }
  for (final st in tester.widgetList<SelectableText>(
    find.byType(SelectableText),
  )) {
    final span = st.textSpan;
    if (span != null) {
      final r = _findTapRecognizer(span, label);
      if (r != null) return r;
    }
  }
  return null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await FormulaRepository.load();
  });

  group('formulas.json 别名数据切片', () {
    test('总数采用上游去重最终态 314 且无重名方剂', () {
      final names = FormulaRepository.getAll().map((f) => f.name).toList();
      expect(names.length, 314);
      expect(names.toSet().length, names.length);
    });

    test('异体字/简称/加减方名别名按上游 main 补入，且不覆盖 fork 独立条目', () {
      String aliasOf(String name) =>
          FormulaRepository.getAll().firstWhere((f) => f.name == name).alias;

      expect(aliasOf('大黄蟅虫丸'), '大黄蛰虫丸,大黄䗪虫丸,大黄虫丸');
      expect(aliasOf('抵当汤'), '抵挡汤');
      expect(aliasOf('防己黄芪汤'), '防己黄耆汤');
      expect(aliasOf('黄芪建中汤'), '黄耆建中汤');
      expect(aliasOf('黄芪桂枝五物汤'), '黄耆桂枝五物汤');
      expect(aliasOf('桂枝加黄芪汤'), '桂枝加黄耆汤');
      expect(aliasOf('旋覆代赭石汤'), '旋复花代赭石汤');
      expect(aliasOf('旋覆花汤'), '旋复花汤');
      expect(aliasOf('橘皮汤'), '桔皮汤');
      expect(aliasOf('赤豆当归散'), '赤小豆当归散');
      expect(aliasOf('白虎加人参汤'), '白虎人参汤');
      expect(aliasOf('百合鸡子黄汤'), '百合鸡子汤');
      expect(aliasOf('桂枝加龙骨牡蛎汤'), '桂枝龙骨牡蛎汤');
      expect(aliasOf('桂枝加厚朴杏仁汤'), '桂枝加厚朴杏子汤');
      expect(aliasOf('桂枝去芍药加附子汤'), '桂枝汤去芍药方中加附子汤');
      expect(aliasOf('木防己去石膏加茯苓芒硝汤'), '木防己汤去石膏加茯苓芒硝汤');
      expect(
        aliasOf('白通加猪胆汁汤').split(','),
        containsAll(<String>['白通汤加猪胆汁汤', '白通汤加猪胆汁']),
      );
      expect(
        aliasOf('麻杏甘石汤').split(','),
        containsAll(<String>['麻黄杏仁石膏甘草汤', '麻黄杏仁甘草石膏汤', '麻黄杏子甘草石膏汤']),
      );
      expect(aliasOf('麻子仁丸').split(','), containsAll(<String>['脾约麻仁丸', '麻仁丸']));
      // 上游含斜杠的整串别名被丢弃：改为逗号分隔并补八味肾气丸。
      expect(
        aliasOf('肾气丸').split(','),
        containsAll(<String>['桂附八味丸', '金匮肾气丸', '八味肾气丸']),
      );
      expect(aliasOf('肾气丸'), isNot(contains('/')));

      // 上游合并同方重复条目后，原独立条目名成为正名的别名。
      expect(aliasOf('栀子厚朴汤'), '栀子厚朴枳实汤');
      expect(aliasOf('猪膏发煎'), '猪膏髪煎');
      expect(aliasOf('蜜煎方'), '蜜煎导方');
      expect(
        aliasOf('甘草干姜茯苓白术汤').split(','),
        containsAll(<String>['肾著汤', '肾着汤', '甘姜苓术汤', '干姜苓术汤']),
      );
    });
  });

  group('别名解析', () {
    test('getByName 精确命中别名并回到正名', () {
      const pairs = <String, String>{
        '大黄蛰虫丸': '大黄蟅虫丸',
        '大黄䗪虫丸': '大黄蟅虫丸',
        '抵挡汤': '抵当汤',
        '防己黄耆汤': '防己黄芪汤',
        '麻仁丸': '麻子仁丸',
        '八味肾气丸': '肾气丸',
        '白通汤加猪胆汁汤': '白通加猪胆汁汤',
        '白通汤加猪胆汁': '白通加猪胆汁汤',
        '木防己汤去石膏加茯苓芒硝汤': '木防己去石膏加茯苓芒硝汤',
        '桂枝汤去芍药方中加附子汤': '桂枝去芍药加附子汤',
        '桔皮汤': '橘皮汤',
        '旋复花汤': '旋覆花汤',
        '赤小豆当归散': '赤豆当归散',
        '白虎人参汤': '白虎加人参汤',
        '百合鸡子汤': '百合鸡子黄汤',
        '桂枝龙骨牡蛎汤': '桂枝加龙骨牡蛎汤',
        '黄耆建中汤': '黄芪建中汤',
      };
      for (final entry in pairs.entries) {
        expect(
          FormulaRepository.getByName(entry.key)?.name,
          entry.value,
          reason: '${entry.key} 应解析为 ${entry.value}',
        );
      }
    });

    test('resolveFormula 同样命中新增别名', () {
      expect(FormulaRepository.resolveFormula('抵挡汤')?.name, '抵当汤');
      expect(FormulaRepository.resolveFormula('大黄蛰虫丸')?.name, '大黄蟅虫丸');
      expect(FormulaRepository.resolveFormula('麻仁丸')?.name, '麻子仁丸');
    });
  });

  group('aliasNames 候选过滤', () {
    test('保留真方名异写与白名单，过滤称号/外治名/正名重复', () {
      final names = FormulaRepository.aliasNames;
      expect(
        names,
        containsAll(<String>[
          '大黄蛰虫丸',
          '抵挡汤',
          '防己黄耆汤',
          '黄耆建中汤',
          '白散',
          '白通汤加猪胆汁',
          '木防己汤去石膏加茯苓芒硝汤',
          '桂枝汤去芍药方中加附子汤',
        ]),
      );
      expect(names, isNot(contains('虫剂')));
      expect(names, isNot(contains('蜜煎导')));
      expect(names, isNot(contains('三物小白散')));
      expect(names, isNot(contains('桂枝汤')));
      expect(names.toSet().length, names.length);
    });
  });

  group('MarkdownDocScreen 别名成链', () {
    testWidgets('正文中的异写/简称被注入 formula:// 链接', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: [AppColors.light], useMaterial3: true),
          home: const MarkdownDocScreen(
            title: '别名成链回归',
            content:
                '桃核承气汤、抵挡汤、大黄蛰虫丸等；'
                '防己黄耆汤主之；麻仁丸主之；白散亦可服。'
                '木防己汤去石膏加茯苓芒硝汤主之。',
            linkFormulas: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (final label in const [
        '抵挡汤',
        '大黄蛰虫丸',
        '防己黄耆汤',
        '麻仁丸',
        '白散',
        '木防己汤去石膏加茯苓芒硝汤',
      ]) {
        expect(
          _findRenderedLink(tester, label),
          isNotNull,
          reason: '「$label」应被注入 formula:// 链接',
        );
      }
    });

    testWidgets('外治名「蜜煎导」不被当作方剂链接', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: [AppColors.light], useMaterial3: true),
          home: const MarkdownDocScreen(
            title: '外治名排除回归',
            content: '宜蜜煎导而通之。',
            linkFormulas: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(_findRenderedLink(tester, '蜜煎导'), isNull);
    });
  });
}
