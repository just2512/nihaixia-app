import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/data/formula_repository.dart';
import 'package:nihaisha_app/widgets/formula_rich_text.dart';

bool _hasBold(InlineSpan span) {
  if (span is TextSpan) {
    if (span.style?.fontWeight == FontWeight.bold &&
        (span.text?.contains('初诊') ?? false)) {
      return true;
    }
    for (final c in span.children ?? const <InlineSpan>[]) {
      if (_hasBold(c)) return true;
    }
  }
  return false;
}

bool _hasLiteralStars(InlineSpan span) {
  if (span is TextSpan) {
    if (span.text?.contains('**') ?? false) return true;
    for (final c in span.children ?? const <InlineSpan>[]) {
      if (_hasLiteralStars(c)) return true;
    }
  }
  return false;
}

void main() {
  testWidgets('方剂组成: **加粗** 渲染为加粗且不显示星号', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FormulaRichText(formula: '**初诊** 患者服药两周'),
        ),
      ),
    );
    final rich = tester.widget<RichText>(find.byType(RichText));
    // 断言：「初诊」以加粗呈现
    expect(_hasBold(rich.text), isTrue);
    // 断言：不再有字面星号
    expect(_hasLiteralStars(rich.text), isFalse);
  });

  test('aliasNames 只收方名异写，剔除称号与合方描述', () async {
    await FormulaRepository.load();
    final al = FormulaRepository.aliasNames;
    for (final good in [
      '桂枝新加汤',
      '柴胡桂姜汤',
      '复脉汤',
      '理中丸',
      '去桂加白术汤',
      '去杖汤',
      '葛芩连汤',
      '麻黄杏仁石膏甘草汤',
      '麻杏薏甘汤',
      '脾约麻仁丸',
      '白散',
      '桔梗白散',
      '当归四逆加萸姜汤',
      '耆芍桂酒汤',
      '夺命丹',
      '四七汤',
      '烧棍散',
      '橘皮枳实生姜汤',
      '芎归胶艾汤',
      '内补当归建中汤',
      '千金苇茎汤',
    ]) {
      expect(al, contains(good), reason: '$good 应可成链');
    }
    for (final bad in [
      '虫剂',
      '群方之魁',
      '回阳救逆第一方',
      '伤寒第一方',
      '苇茎汤加大承气汤',
      '健脾四神汤（区别于温肾止泻四神丸）',
      '蜜煎导',
      '蜜煎导方',
    ]) {
      expect(al, isNot(contains(bad)), reason: '$bad 不应进入成链候选');
    }
  });

  test('多目标别名（救逆汤/肾着汤）存在真实重复记录且不进入成链候选', () async {
    await FormulaRepository.load();
    List<String> namesForAlias(String alias) => FormulaRepository.getAll()
        .where((f) => f.alias.split(',').map((e) => e.trim()).contains(alias))
        .map((f) => f.name)
        .toList();
    expect(namesForAlias('救逆汤'), hasLength(2));
    expect(namesForAlias('肾着汤'), hasLength(2));
    final al = FormulaRepository.aliasNames;
    expect(al, isNot(contains('救逆汤')), reason: '多目标别名不得静默选一条');
    expect(al, isNot(contains('肾着汤')), reason: '多目标别名不得静默选一条');
  });

  testWidgets('方剂别名「复脉汤」「桂枝新加汤」「白散」可点击成链', (tester) async {
    await FormulaRepository.load();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FormulaRichText(
            formula: '临床上讲复脉汤、桂枝新加汤，白散亦可服；群方之魁只是称号。',
          ),
        ),
      ),
    );
    final rich = tester.widget<RichText>(find.byType(RichText));
    expect(_hasLink(rich.text, '复脉汤'), isTrue, reason: '别名应成链');
    expect(_hasLink(rich.text, '桂枝新加汤'), isTrue, reason: '别名应成链');
    expect(_hasLink(rich.text, '白散'), isTrue, reason: '白名单别名应成链');
    expect(_hasLink(rich.text, '群方之魁'), isFalse, reason: '称号不应成链');
  });

  testWidgets('多目标别名（救逆汤/肾着汤）不成链，唯一别名仍成链', (tester) async {
    await FormulaRepository.load();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FormulaRichText(
            formula: '讲稿提到救逆汤与肾着汤，另有复脉汤。',
          ),
        ),
      ),
    );
    final rich = tester.widget<RichText>(find.byType(RichText));
    expect(_hasLink(rich.text, '救逆汤'), isFalse, reason: '多目标别名应 fail-closed 不成链');
    expect(_hasLink(rich.text, '肾着汤'), isFalse, reason: '多目标别名应 fail-closed 不成链');
    expect(_hasLink(rich.text, '复脉汤'), isTrue, reason: '唯一目标别名仍应成链');
  });
}

bool _hasLink(InlineSpan span, String text) {
  if (span is TextSpan) {
    if (span.text == text && span.recognizer != null) return true;
    for (final c in span.children ?? const <InlineSpan>[]) {
      if (_hasLink(c, text)) return true;
    }
  }
  return false;
}
