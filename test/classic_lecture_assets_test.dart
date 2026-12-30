import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nihaisha_app/data/classic_lecture_data.dart';
import 'package:nihaisha_app/data/bencao_lecture_data.dart';
import 'package:nihaisha_app/data/neijing_lecture_data.dart';
import 'package:nihaisha_app/services/classic_search_service.dart';

/// 阅读库索引 ↔ 资产一致性检查。
///
/// 最高风险点是「索引里的 asset 路径」与「实际打包的文件」对不上
/// （改名/漏加 pubspec 目录都会静默 404）。逐条 loadString 断言非空即覆盖。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> expectAllLoadable(List<LectureIndex> list, String label) async {
    expect(list, isNotEmpty, reason: '$label 索引为空');
    final seen = <String>{};
    for (final l in list) {
      expect(seen.add(l.asset), true, reason: '$label 资产重复: ${l.asset}');
      final s = await rootBundle.loadString(l.asset);
      expect(s.trim().isNotEmpty, true, reason: '$label 资产为空: ${l.asset}');
    }
  }

  test('伤寒论 阅读库资产全部可加载', () async {
    // 条文级拆分后：380 条 + 宋本380—390 + 六经附录 + 上游宋本176 + 上游 r19 补录 6 条
    expect(kShangHanLectures.length, 402);
    await expectAllLoadable(kShangHanLectures, '伤寒论');
  });

  test('上游 #27 补录的 6 张宋本讲稿卡进入阅读清单且标题独立于条文N', () async {
    const expected = {
      'assets/shanghan/clause_119_upstream.md': '宋本119：加温针必惊（讲稿「一三三」）',
      'assets/shanghan/clause_120_upstream.md': '宋本120：误吐之过（讲稿「一三四」）',
      'assets/shanghan/clause_121_upstream.md': '宋本121：吐之内烦（讲稿「一三五」）',
      'assets/shanghan/clause_122_upstream.md': '宋本122：脉数为客热（讲稿「一三六」）',
      'assets/shanghan/clause_123_upstream.md': '调胃承气汤（宋本123，讲稿「一三七」）',
      'assets/shanghan/clause_326_upstream.md': '宋本326：厥阴之为病（讲稿「三四〇」，厥阴篇总纲）',
    };
    for (final entry in expected.entries) {
      final lectures =
          kShangHanLectures.where((l) => l.asset == entry.key).toList();
      expect(lectures.length, 1, reason: '阅读清单应唯一登记 ${entry.key}');
      final text = await rootBundle.loadString(entry.key);
      expect(text.split('\n').first.trim(), '#### ${entry.value}');
    }
  });

  test('每条讲稿首行都是标题行（否则搜索标题退化成文件名）', () async {
    // 上游 688d6b30：18 个伤寒条文卡缺 `#### 标题`，搜索索引 t 退化成 clause_NNN。
    for (final l in [...kShangHanLectures, ...kJinguiLectures, ...kNeiJingLectures]) {
      final first =
          (await rootBundle.loadString(l.asset)).split('\n').first.trim();
      expect(first.startsWith('#'), true,
          reason: '缺标题行: ${l.asset} → $first');
    }
  });

  test('补齐标题行的 18 张伤寒卡在索引中标题不再是文件名', () async {
    const expected = {
      'assets/shanghan/clause_173.md': '条文180（一八零）：大柴胡汤',
      'assets/shanghan/clause_190.md': '条文200（二00）：太阳病汗出不彻转属阳明',
      'assets/shanghan/clause_191.md': '条文202（二0二）：伤寒三日阳明脉大',
      'assets/shanghan/clause_270.md': '条文290（二九0）：太阴病脉浮可发汗',
      'assets/shanghan/clause_328.md': '条文360（三六0）：伤寒发热下利厥逆躁不得卧者死',
    };
    for (final entry in expected.entries) {
      final result = await ClassicSearchService.search(entry.value);
      expect(
        result.hits.any(
            (hit) => hit.asset == entry.key && hit.title == entry.value),
        isTrue,
        reason: '搜索标题应命中 ${entry.key}',
      );
    }
  });

  test('上游宋本第176条板书图资源已注册且非空', () async {
    final image = await rootBundle.load('assets/shanghan/176_board.jpg');
    expect(image.lengthInBytes, 135897);
  });

  test('金匮要略 阅读库资产全部可加载', () async {
    // 条文级拆分后：25 篇 → 453 条
    expect(kJinguiLectures.length, 455);
    await expectAllLoadable(kJinguiLectures, '金匮要略');
  });

  test('本草讲稿 335 篇阅读资产全部可加载', () async {
    expect(kBenCaoLectures.length, 335);
    await expectAllLoadable(kBenCaoLectures, '本草讲稿');
  });

  test('内经 阅读库资产仍可加载（回归）', () async {
    await expectAllLoadable(kNeiJingLectures, '内经');
  });
}
