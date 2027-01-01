// 伤寒论条文卡「夹在讲解里的原文改为 > 引用块」切片（上游 91c07d0f 内容映射）。
// r25 同步上游 master 34 commits 后，伤寒论已切换为宋本统一版（394 条）；原
// fork 1955 编号切片映射到宋本卡位，验证同步后引用块唯一且可检索。
// 运行：flutter test test/shanghan_embedded_verse_quote_slice_test.dart
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nihaisha_app/services/classic_search_service.dart';

Future<List<String>> _nonEmptyLines(String asset) async {
  final raw = await rootBundle.loadString(asset);
  return raw
      .replaceAll('\r\n', '\n')
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList();
}

const Map<String, List<String>> _expectedQuotes = {
  'assets/shanghan/clause_126.md': [
    '> 「伤寒」有热，少腹满，应小便不利，今反利者，为有血也，当下之，不可余药，宜「抵当丸」。',
  ],
  'assets/shanghan/clause_136.md': [
    '> 「伤寒」十余日，热结在里，复往来寒热者，与「大柴胡汤」；但「结胸」，无大热者，此为水结在胸胁也，但头微汗出者，「大陷胸汤」主之。',
  ],
  'assets/shanghan/clause_155.md': [
    '> 心下痞，而复恶寒汗出者，「附子泻心汤」主之。',
  ],
  'assets/shanghan/clause_324.md': [
    '> 「少阴病」饮食入口则吐，心中温温欲吐，复不能吐，始得之，手足寒，脉弦迟者，此胸中实，不可下也，当吐之。若膈上有寒饮，干呕者，不可吐也，当温之，宜四逆汤。',
  ],
  'assets/shanghan/clause_287.md': [
    '> 「少阴病」脉紧，至七八日，自下利，脉暴微，手足反温，脉紧反去者，为欲解也，虽烦下利，必自愈。',
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('宋本统一版 5 张卡的关键原文以引用块出现且在全文只出现一次', () async {
    for (final entry in _expectedQuotes.entries) {
      final asset = entry.key;
      final lines = await _nonEmptyLines(asset);
      final bodyLines =
          lines.where((line) => !line.startsWith('#')).toList();
      for (final quote in entry.value) {
        expect(lines, contains(quote), reason: '缺引用块: $asset');
        final verse = quote.substring(2);
        final occurrences =
            bodyLines.where((line) => line.contains(verse)).length;
        expect(occurrences, 1, reason: '原文应只在引用块出现一次（标题除外）: $asset');
      }
    }
  });

  test('宋本统一版代表卡的引用块为首段原文（不重复堆叠）', () async {
    for (final entry in _expectedQuotes.entries) {
      final lines = await _nonEmptyLines(entry.key);
      expect(lines.first, startsWith('#'), reason: entry.key);
      expect(lines[1], entry.value.first, reason: entry.key);
    }
  });

  test('经典搜索索引与资产同步（抽取后的原文仍可检索）', () async {
    for (final entry in {
      '不可余药': 'assets/shanghan/clause_126.md',
      '复往来寒热': 'assets/shanghan/clause_136.md',
      '附子泻心汤': 'assets/shanghan/clause_155.md',
      '饮食入口则吐': 'assets/shanghan/clause_324.md',
      '脉紧反去者': 'assets/shanghan/clause_287.md',
    }.entries) {
      final r = await ClassicSearchService.search(entry.key);
      expect(r.hits.any((h) => h.asset == entry.value), isTrue,
          reason: '搜「${entry.key}」应命中 ${entry.value}');
    }
  });
}
