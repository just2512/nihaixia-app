// 繁体输入命中简体内容（来源 upstream/jangviktor-web 9be168f7）。
//
// 背景：内容库已统一为简体，但三处检索入口此前只用原样字符串匹配 →
// 繁体用户输入「當歸」「麻黃湯」返回空。修法：三个入口的**查询词**过
// chinese_convert.toSimplified（索引正文构建期已简化，故不必逐条归一，
// O(query) 开销）。
//
// 运行：flutter test test/traditional_search_test.dart
import 'package:flutter_test/flutter_test.dart';

import 'package:nihaisha_app/data/chinese_convert.dart';
import 'package:nihaisha_app/data/formula_repository.dart';
import 'package:nihaisha_app/data/herb_repository.dart';
import 'package:nihaisha_app/services/classic_search_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('药材检索：繁体「當歸」命中 当归', () async {
    await HerbRepository.load();
    final names = HerbRepository.search('當歸').map((h) => h.name).toList();
    expect(names, contains('当归'), reason: '繁体查询应命中简体药名，实际：$names');
  });

  test('方剂检索：繁体「麻黃湯」命中 麻黄汤', () async {
    await FormulaRepository.load();
    final names = FormulaRepository.search('麻黃湯').map((f) => f.name).toList();
    expect(names, contains('麻黄汤'), reason: '繁体查询应命中简体方名，实际：$names');
  });

  test('经典全文检索：繁体「當歸」有结果', () async {
    final r = await ClassicSearchService.search('當歸');
    expect(r.total, greaterThan(0), reason: '繁体查询应在经典索引中命中');
  });

  // —— 上游 ffff7ba4 繁简审计表外字切片 ——
  test('逐字归一：核心词与表外字', () {
    expect(toSimplified('傷寒'), '伤寒');
    expect(toSimplified('傷寒論'), '伤寒论');
    expect(toSimplified('太陽病'), '太阳病');
    expect(toSimplified('條文191'), '条文191');
    expect(toSimplified('澤蘭'), '泽兰');
    expect(toSimplified('合歡'), '合欢');
    expect(toSimplified('七釐散'), '七厘散');
    expect(toSimplified('礬石'), '矾石');
  });

  test('药材检索：表外字「澤蘭」命中 泽兰', () async {
    await HerbRepository.load();
    final names = HerbRepository.search('澤蘭').map((h) => h.name).toList();
    expect(names, contains('泽兰'), reason: '表外字繁体也应命中，实际：$names');
  });

  test('药材检索：表外字「合歡」命中 合欢', () async {
    await HerbRepository.load();
    final names = HerbRepository.search('合歡').map((h) => h.name).toList();
    expect(names, contains('合欢'), reason: '表外字繁体也应命中，实际：$names');
  });

  test('方剂检索：表外字「七釐散」命中 七厘散', () async {
    await FormulaRepository.load();
    final names = FormulaRepository.search('七釐散').map((f) => f.name).toList();
    expect(names, contains('七厘散'), reason: '表外字繁体也应命中，实际：$names');
  });

  test('经典全文检索：表外字「礬石」有结果', () async {
    final r = await ClassicSearchService.search('礬石');
    expect(r.total, greaterThan(0), reason: '表外字繁体应在经典索引中命中');
  });

  test('经典全文检索：繁体「傷寒」有结果', () async {
    final r = await ClassicSearchService.search('傷寒');
    expect(r.total, greaterThan(0), reason: '核心词繁体必须能命中');
  });
}
