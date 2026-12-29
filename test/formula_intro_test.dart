import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/data/classic_lecture_data.dart';
import 'package:nihaisha_app/screens/formula_detail_screen.dart';
import 'package:nihaisha_app/services/formula_classic_mentions.dart';

/// 与运行时同源：全部方名按长优先拼成的正则（最长优先匹配）。
RegExp _nameRe(List<String> names) {
  final sorted = [...names]..sort((a, b) => b.length.compareTo(a.length));
  return RegExp(sorted.map(RegExp.escape).join('|'));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final re = _nameRe(['桂枝汤', '茯苓四逆汤', '通脉四逆汤', '四逆汤', '白虎加人参汤', '真武汤']);

  test('方证标题即该方 → 命中', () {
    expect(clauseIntroducesFormula('#### 条文34：四逆汤（救逆第四方）\n', re, '四逆汤'), isTrue);
    expect(clauseIntroducesFormula('#### 条文20：桂枝汤禁忌——无汗伤寒禁用\n', re, '桂枝汤'), isTrue);
  });

  test('原文「XX主之」→ 命中（中间档仅认主之）', () {
    // 方证标题首行即该方（标题规则仍保留）
    expect(clauseIntroducesFormula('### 三三七：[少阴病]，脉沉者，急温之，宜[四逆汤]。\n', re, '四逆汤'), isTrue);
    // 原文「XX主之」
    expect(clauseIntroducesFormula('### 三六九：大汗，若大下利而厥冷者，「四逆汤」主之。\n', re, '四逆汤'), isTrue);
    expect(clauseIntroducesFormula('> 太阳病发汗…真武汤主之。\n', re, '真武汤'), isTrue);
  });

  test('原文仅有「宜/可与」而无主之 → 不命中（中间档舍去弱信号）', () {
    // 仅「宜/可与」置于原文引文块，无「主之」→ 中间档不计入
    expect(clauseIntroducesFormula('> [少阴病]，脉沉者，急温之，宜[四逆汤]。\n', re, '四逆汤'), isFalse);
    expect(clauseIntroducesFormula('> 舌上白苔者，可与「桂枝汤」，上焦得通\n', re, '桂枝汤'), isFalse);
  });

  test('最长优先：四逆汤 不误命中 茯苓四逆汤 / 通脉四逆汤', () {
    expect(clauseIntroducesFormula('#### 条文74：茯苓四逆汤\n', re, '四逆汤'), isFalse);
    expect(clauseIntroducesFormula('### 三八六：汗出而厥者，『通脉四逆汤』主之。\n', re, '四逆汤'), isFalse);
    expect(clauseIntroducesFormula('#### 条文74：茯苓四逆汤\n', re, '茯苓四逆汤'), isTrue);
  });

  test('误治 / 对比语境不算「专门介绍」', () {
    // 服桂枝汤后转白虎加人参汤：是白虎汤证条文，非「介绍桂枝汤」
    expect(
        clauseIntroducesFormula(
            '> 服桂枝汤，大汗出后，大烦渴不解，脉洪大者，白虎加人参汤主之。\n', re, '桂枝汤'),
        isFalse);
    expect(
        clauseIntroducesFormula('> 伤寒脉浮…反与桂枝汤，欲攻其表，此误也。\n', re, '桂枝汤'),
        isFalse);
  });

  test('只看方证标题 + 原文，讲解小标题里的方名不算', () {
    const md = '#### 条文90：真武汤\n\n> 太阳病发汗…真武汤主之。\n\n#### 与桂枝汤之别\n\n- 此处讲桂枝汤…\n';
    expect(clauseIntroducesFormula(md, re, '桂枝汤'), isFalse);
    expect(clauseIntroducesFormula(md, re, '真武汤'), isTrue);
  });

  test('书名号/方括号拆词：还原后方名整体匹配，不误挂短方名', () {
    final splitRe = _nameRe(['甘草附子汤', '附子汤', '半夏散及汤', '半夏散', '汤']);
    // 上游 5e3974d3：甘草「附子汤」应归 甘草附子汤，不能误挂到 附子汤。
    const verse = '> 伤寒，脉浮，甘草「附子汤」主之。\n';
    expect(clauseIntroducesFormula(verse, splitRe, '甘草附子汤'), isTrue);
    expect(clauseIntroducesFormula(verse, splitRe, '附子汤'), isFalse);
    // Markdown 链接拆词：[半夏散]及[汤] → 半夏散及汤。
    const linked = '### 三一三：[半夏散]及[汤]主之。\n';
    expect(clauseIntroducesFormula(linked, splitRe, '半夏散及汤'), isTrue);
    expect(clauseIntroducesFormula(linked, splitRe, '半夏散'), isFalse);
    // 标题拆词同样还原。
    expect(
      clauseIntroducesFormula('#### 条文12：甘草「附子汤」证\n', splitRe, '甘草附子汤'),
      isTrue,
    );
  });

  test('强制关联：抵当丸（宜抵当丸，无「主之」）挂到 clause_134', () async {
    final asset = 'assets/shanghan/clause_134.md';
    expect(kForcedFormulaClauseAssets['抵当丸'], contains(asset));
    expect(
      kShangHanLectures.any((lecture) => lecture.asset == asset),
      isTrue,
      reason: '强制关联目标必须在伤寒阅读库清单中',
    );
    final text = await rootBundle.loadString(asset);
    final re = _nameRe(['抵当丸', '抵当汤']);
    // 正文规则只认引用块里的「XX主之」，该条原文用「宜」且夹在讲解段内 → 规则不命中。
    expect(clauseIntroducesFormula(text, re, '抵当丸'), isFalse);
    // 带上 asset 后由强制关联表命中。
    expect(
      clauseIntroducesFormula(text, re, '抵当丸', asset: asset),
      isTrue,
    );
  });
}
