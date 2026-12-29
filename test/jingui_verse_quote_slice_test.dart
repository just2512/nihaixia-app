// 金匮条文卡「原文式标题卡」补齐原文引用块（上游 a0380f2a 切片）回归。
// 运行：flutter test test/jingui_verse_quote_slice_test.dart
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nihaisha_app/data/classic_lecture_data.dart';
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('金匮原文式标题卡正文首段为原文引用块（本轮 322 张 + 原有 1 张）', () async {
    var quoted = 0;
    for (final lecture in kJinguiLectures) {
      final lines = await _nonEmptyLines(lecture.asset);
      final heading = lines.first.startsWith('#')
          ? lines.first.replaceFirst(RegExp(r'^#+\s*'), '')
          : '';
      if (lines.length >= 2 && lines[1] == '> $heading') {
        quoted++;
        // 引用块后必须仍有讲解/正文，避免出现只有标题+引用块的空壳卡。
        expect(lines.length, greaterThan(2),
            reason: '引用块后缺正文: ${lecture.asset}');
      }
    }
    // 322 张由 a0380f2a 切片补入；clause_453.md 为 fork 既有上游追加卡，早已带引用块。
    expect(quoted, 323);
  });

  test('标题即原文的卡片不再让原文只存在于标题（代表卡）', () async {
    for (final entry in {
      'assets/jingui/clause_004.md': '经曰：虚虚实实，补不足，损有余，是其义也。余藏准此。',
      'assets/jingui/clause_160.md': '寒气厥逆，赤丸主之。',
      'assets/jingui/clause_202.md': '病痰饮者，当以温药和之。',
      'assets/jingui/clause_292.md': '诸黄，猪膏髪煎主之。',
      'assets/jingui/clause_344.md': '少阴负趺阳者为顺也。',
    }.entries) {
      final lines = await _nonEmptyLines(entry.key);
      expect(lines[0], startsWith('#'), reason: entry.key);
      expect(lines[0].replaceFirst(RegExp(r'^#+\s*'), ''), entry.value,
          reason: '标题与上游原文不一致: ${entry.key}');
      expect(lines[1], '> ${entry.value}', reason: '缺原文引用块: ${entry.key}');
      expect(lines.length, greaterThan(2), reason: '缺讲解正文: ${entry.key}');
    }
  });

  test('拆分的「问曰」单标题卡不重复插入引用块（fork 本地结构）', () async {
    for (final asset in const [
      'assets/jingui/clause_002.md',
      'assets/jingui/clause_006.md',
    ]) {
      final lines = await _nonEmptyLines(asset);
      expect(lines.length, 1, reason: '仅标题卡应保持原样: $asset');
    }
  });

  test('经典搜索索引正文已含标题原文（索引与资产同步）', () async {
    final result = await ClassicSearchService.search('余藏准此');
    final hit = result.hits
        .where((h) => h.asset == 'assets/jingui/clause_004.md')
        .toList();
    expect(hit, isNotEmpty, reason: '应命中 clause_004');
    expect(hit.first.snippet.contains('经曰：虚虚实实'), isTrue,
        reason: '正文命中摘要应包含补入的原文: ${hit.first.snippet}');
  });
}
