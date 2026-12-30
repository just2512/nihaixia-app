import 'package:flutter_test/flutter_test.dart';

import 'package:nihaisha_app/data/formula_repository.dart';

/// 上游 688d6b30 切片回归：删掉非经典名「甘草干姜附子汤」「栀子枳实汤」后，
/// 辨证结论改指向的干姜附子汤 / 栀子豉汤必须在方剂库里有正确的条文出处。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await FormulaRepository.load();
  });

  test('干姜附子汤对应伤寒第61条昼日烦躁夜安静，且不再混入产后下利', () async {
    final formula = FormulaRepository.getByName('干姜附子汤');
    expect(formula, isNotNull, reason: '干姜附子汤必须在方剂库中');
    expect(formula!.indication, contains('昼日烦躁'));
    expect(formula.indication, contains('夜而安静'));
    expect(formula.indication, isNot(contains('白头翁')));
    expect(formula.components.map((c) => c.name).toList(), ['干姜', '生附子']);
  });

  test('栀子豉汤覆盖大下后身热不去心中结痛', () async {
    final formula = FormulaRepository.getByName('栀子豉汤');
    expect(formula, isNotNull, reason: '栀子豉汤必须在方剂库中');
    expect(formula!.indication, contains('身热不去'));
    expect(formula.indication, contains('心中结痛'));
  });
}
