// 上游 688d6b30（#9 方剂库切片）回归：
// - 新增「桂苓甘草龙骨牡蛎汤」（讲稿一三二条，五味含茯苓）
// - 10 个既有方剂补齐上游校订后的别名/说明/煎服法/关键词
// 运行：flutter test test/formula_upstream_r20_slice_test.dart
import 'package:flutter_test/flutter_test.dart';

import 'package:nihaisha_app/data/formula_repository.dart';
import 'package:nihaisha_app/models/formula.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await FormulaRepository.load();
  });

  Formula byName(String name) =>
      FormulaRepository.getAll().firstWhere((f) => f.name == name);

  test('新增桂苓甘草龙骨牡蛎汤可检索，且与宋本118四味方区分', () {
    final f = byName('桂苓甘草龙骨牡蛎汤');
    expect(
      f.components.map((c) => c.name).toList(),
      containsAll(<String>['桂枝', '甘草', '牡蛎', '龙骨', '茯苓']),
    );
    expect(f.explanation, contains('茯苓四两'));
    expect(f.keywords, containsAll(<String>['火逆', '烧针', '烦躁']));
    expect(
      FormulaRepository.search('脐下悸').map((f) => f.name),
      contains('桂苓甘草龙骨牡蛎汤'),
    );

    final songben118 = byName('桂枝甘草龙骨牡蛎汤');
    expect(songben118.components.map((c) => c.name), isNot(contains('茯苓')));
    expect(songben118.explanation, contains('无茯苓'));
  });

  test('既有方剂别名按上游补齐（同方异写可搜）', () {
    expect(byName('四逆汤').alias, contains('甘草干姜附子汤'));
    expect(
      byName('枳实栀子豉汤').alias.split(','),
      containsAll(<String>['栀子枳实汤', '枳实栀子汤']),
    );
    expect(byName('橘枳姜汤').alias, contains('橘枳生姜汤'));
    expect(byName('诃梨勒散').alias, contains('诃黎勒散'));
    expect(byName('麻黄连轺赤小豆汤').alias, contains('麻黄连翘赤小豆汤'));
    expect(
      byName('桂枝去芍药加麻黄细辛附子汤').alias.split(','),
      containsAll(<String>[
        '桂枝去芍药加麻辛附子汤',
        '桂甘姜枣麻辛附子汤',
        '桂姜草枣辛附汤',
      ]),
    );
  });

  test('栀子干姜汤（宋本80两味）与栀子干姜豉汤（三味）不再混淆', () {
    final liangwei = byName('栀子干姜汤');
    expect(liangwei.components.map((c) => c.name).toList(), ['栀子', '干姜']);
    expect(liangwei.indication, contains('丸药大下'));

    final sanwei = byName('栀子干姜豉汤');
    expect(sanwei.components.map((c) => c.name), contains('香豉'));
    expect(sanwei.explanation, contains('无恶心'));
  });

  test('其余校订方剂补齐讲解/关键词', () {
    expect(byName('厚朴生姜半夏甘草人参汤').keywords, contains('虚胀'));
    expect(byName('桂枝去芍药加麻黄细辛附子汤').explanation, contains('大气一转'));
    expect(byName('橘枳姜汤').explanation, contains('橘皮理气化痰'));
    expect(byName('诃梨勒散').explanation, contains('粥饮'));
    expect(byName('桂枝甘草龙骨牡蛎汤').keywords, containsAll(<String>['烧针', '心阳浮越']));
  });

  test('方剂总数保持 fork 既有条目并追加 1 首（327 → 328）', () {
    expect(FormulaRepository.getAll().length, 328);
    final names = FormulaRepository.getAll().map((f) => f.name).toList();
    expect(names.toSet().length, names.length, reason: '不应有重名方剂');
  });
}
