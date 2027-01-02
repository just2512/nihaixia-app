// r22 金匮讲稿勘误切片回归（上游 main 3dbf3399 + fcd71ad9 语料侧）。
// 运行：flutter test test/r22_jingui_errata_slice_test.dart
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nihaisha_app/services/classic_search_service.dart';

Future<String> _read(String asset) async {
  return (await rootBundle.loadString(asset)).replaceAll('\r\n', '\n');
}

List<String> _nonEmptyLines(String raw) => raw
    .replaceAll('\r\n', '\n')
    .split('\n')
    .map((line) => line.trim())
    .where((line) => line.isNotEmpty)
    .toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('r22 上游 3dbf3399：金匮 6 张讲稿处方名错字已勘误，旧文本不再出现', () async {
    final expectations = <String, Map<String, Object>>{
      'assets/jingui/clause_068.md': {
        'absent': ['猪苓字散'],
        'present': ['狐惑病者，猪苓散主之'],
        'lines': 35,
        'lecture': '三硫化二砷',
      },
      'assets/jingui/clause_139.md': {
        // 同步上游最终态后，上游原文引用块保留古写「栝萎…」；标题与
        // fork 校订引用块仍为「栝蒌…」。
        'absent': <String>[],
        'present': ['栝蒌薤白半夏汤主之', '#### 栝蒌薤白半夏汤方'],
        'lines': 19,
        'lecture': '背痛彻心',
      },
      'assets/jingui/clause_232.md': {
        'absent': ['白虎人参汤（白虎加人参汤方）'],
        'present': ['#### 白虎加人参汤方 上消', '白虎加人参汤方讲解'],
        'lines': 29,
        'lecture': '石膏一两，知母五钱',
      },
      'assets/jingui/clause_236.md': {
        // 上游原文引用块保留古写「栝瞿麦丸」；标题与校订引用块为「栝蒌瞿麦丸」。
        'absent': <String>[],
        'present': ['栝蒌瞿麦丸主之', '#### 栝蒌瞿麦丸方'],
        'lines': 32,
        'lecture': '急性膀胱结石',
      },
      'assets/jingui/clause_246.md': {
        // 上游原文引用块保留古写「越加术汤」；标题与校订引用块为「越婢加术汤」。
        'absent': <String>[],
        'present': ['越婢加术汤主之'],
        'lines': 11,
        'lecture': '里水，就是水更深一层了',
      },
      'assets/jingui/clause_328.md': {
        // 上游原文引用块保留古写「黄苓加半夏生姜汤」；标题与校订引用块为「黄芩…」。
        'absent': <String>[],
        'present': ['黄芩加半夏生姜汤主之', '#### 黄芩加半夏生姜汤方'],
        'lines': 11,
        'lecture': '黄连不见了',
      },
    };

    for (final entry in expectations.entries) {
      final raw = await _read(entry.key);
      final spec = entry.value;
      for (final bad in (spec['absent']! as List).cast<String>()) {
        expect(raw.contains(bad), isFalse, reason: '${entry.key} 仍含错误写法: $bad');
      }
      for (final good in (spec['present']! as List).cast<String>()) {
        expect(
          raw.contains(good),
          isTrue,
          reason: '${entry.key} 缺少勘误后文本: $good',
        );
      }
      expect(
        _nonEmptyLines(raw).length,
        spec['lines'],
        reason: '${entry.key} 讲稿行数意外变化（可能丢失讲解段）',
      );
      expect(
        raw.contains(spec['lecture']! as String),
        isTrue,
        reason: '${entry.key} 关键讲解段丢失',
      );
    }

    // 同步上游最终态后 clause_269 补齐讲稿段（34 非空行），首引用块使用
    // 校订写法「耆芍桂酒汤」；讲解段内上游原文转写另行保留。
    final raw269 = await _read('assets/jingui/clause_269.md');
    expect(raw269.contains('黄汗之为病'), isTrue);
    expect(raw269.contains('宜耆芍桂酒汤主之'), isTrue);
    expect(_nonEmptyLines(raw269).length, 34);
  });

  test('r22 上游 fcd71ad9：clause_111 大黄蟅虫丸三处勘误，旧写法不再出现', () async {
    final raw = await _read('assets/jingui/clause_111.md');
    expect(raw.contains('大黄虫丸'), isFalse, reason: 'clause_111 仍含掉字写法「大黄虫丸」');
    expect(raw.contains('大黄螗虫丸'), isFalse, reason: 'clause_111 仍含讹字写法「大黄螗虫丸」');
    expect(raw.contains('缓中补虚，大黄蛰虫丸主之'), isTrue);
    expect(raw.contains('这个大黄蟅虫丸有攻、有补'), isTrue);
    expect(raw.contains('因为这大黄蟅虫丸的处方'), isTrue);
    // 同步上游最终态异体字规范化：统一为「饥」。
    expect(raw.contains('食伤忧伤饮伤房室伤饥伤劳伤'), isTrue);
    expect(_nonEmptyLines(raw).length, 56);
    expect(raw.contains('唐容川'), isTrue);
  });

  test('r22 索引同步：旧错字不再命中，勘误文本可检索并回链本地资产', () async {
    await ClassicSearchService.ensureLoaded();
    expect(ClassicSearchService.isLoaded, isTrue);

    // 上游未回退的错字：搜索索引不再命中（栝萎/栝瞿麦/越加术/黄苓四条已在
    // 同步上游原文引用块中恢复为原文古写，由 correctedCases 验证校订文本可搜）。
    final staleCases = <String, String>{
      '猪苓字散': 'assets/jingui/clause_068.md',
      '大黄螗虫丸': 'assets/jingui/clause_111.md',
    };
    for (final entry in staleCases.entries) {
      final result = await ClassicSearchService.search(entry.key);
      expect(
        result.hits.any((hit) => hit.asset == entry.value),
        isFalse,
        reason: '索引仍能搜到旧错字「${entry.key}」(${entry.value})',
      );
    }

    final correctedCases = <String, String>{
      '狐惑病者，猪苓散主之': 'assets/jingui/clause_068.md',
      '缓中补虚，大黄蛰虫丸主之': 'assets/jingui/clause_111.md',
      '胸痹，不得卧，心痛彻背者，栝蒌薤白半夏汤主之': 'assets/jingui/clause_139.md',
      '小便不利者，有水气，其人若渴，栝蒌瞿麦丸主之': 'assets/jingui/clause_236.md',
      '故令渴，越婢加术汤主之': 'assets/jingui/clause_246.md',
      '干呕而利者，黄芩加半夏生姜汤主之': 'assets/jingui/clause_328.md',
    };
    for (final entry in correctedCases.entries) {
      final result = await ClassicSearchService.search(entry.key);
      final hit = result.hits.where((item) => item.asset == entry.value);
      expect(hit, isNotEmpty, reason: '勘误后文本「${entry.key}」未命中 ${entry.value}');
      expect(hit.first.title.isEmpty, isFalse);
      final resolved = await ClassicSearchService.findBySourceId(
        hit.first.sourceId,
      );
      expect(resolved, isNotNull, reason: '勘误条目应能回链本地资产: ${entry.value}');
      expect(resolved!.asset, entry.value);
    }

    // 标题已更新的 4 张卡：搜索命中时索引标题应带勘误后处方名。
    final titledCases = <String, String>{
      '栝蒌薤白半夏汤主之': 'assets/jingui/clause_139.md',
      '栝蒌瞿麦丸主之': 'assets/jingui/clause_236.md',
      '越婢加术汤主之': 'assets/jingui/clause_246.md',
      '黄芩加半夏生姜汤主之': 'assets/jingui/clause_328.md',
    };
    for (final entry in titledCases.entries) {
      final result = await ClassicSearchService.search(entry.key);
      final hit = result.hits.where((item) => item.asset == entry.value);
      expect(hit, isNotEmpty, reason: '${entry.key} 未命中 ${entry.value}');
      expect(
        hit.first.title,
        contains(entry.key),
        reason: '索引标题未同步勘误: ${entry.value} => ${hit.first.title}',
      );
    }
  });
}
