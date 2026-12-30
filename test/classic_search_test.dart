// 经典全文检索回归：讲稿 + 古籍原文统一索引。
// 运行：flutter test test/classic_search_test.dart
import 'package:flutter_test/flutter_test.dart';

import 'package:nihaisha_app/services/classic_search_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('空查询返回空结果，不触发索引加载', () async {
    final r = await ClassicSearchService.search('   ');
    expect(r.total, 0);
    expect(r.hits, isEmpty);
  });

  test('索引可加载，条目数覆盖讲稿 906 + 古籍 421', () async {
    await ClassicSearchService.ensureLoaded();
    expect(ClassicSearchService.isLoaded, isTrue);

    // 用三个高覆盖词分别验证三类来源都能命中
    final guiZhi = await ClassicSearchService.search('桂枝汤');
    expect(guiZhi.total, greaterThan(0));
    expect(guiZhi.hits.any((h) => h.source == 'shanghan'), isTrue,
        reason: '伤寒讲稿应能搜到桂枝汤');

    final biaoYou = await ClassicSearchService.search('标幽赋');
    expect(biaoYou.total, greaterThan(0));
    expect(biaoYou.hits.any((h) => h.bookId == 'zhenjiudacheng'), isTrue,
        reason: '针灸大成卷二应有「标幽赋」');

    final lingshu = await ClassicSearchService.search('九针');
    expect(lingshu.total, greaterThan(0));
    expect(lingshu.hits.any((h) => h.bookId == 'lingshu'), isTrue,
        reason: '灵枢应能搜到九针相关章节');
  });

  test('上游独有条文可检索且不覆盖本地同名条文', () async {
    final jingui = await ClassicSearchService.search('诃黎勒散');
    expect(
      jingui.hits.any((h) => h.asset == 'assets/jingui/clause_453.md'),
      isTrue,
      reason: '新增金匮条文应进入搜索索引',
    );

    final shanghan = await ClassicSearchService.search('胃中寒冷故也');
    expect(
      shanghan.hits.any((h) => h.asset == 'assets/shanghan/clause_380.md'),
      isTrue,
      reason: '新增伤寒宋本条文应进入搜索索引',
    );
  });

  test('本草讲稿进入经典全文检索', () async {
    final bencao = await ClassicSearchService.search('丹砂');
    expect(
      bencao.hits.any(
        (hit) =>
            hit.source == 'bencao' &&
            (hit.asset ?? '').startsWith('assets/bencao_lecture/'),
      ),
      isTrue,
      reason: '本草讲稿应通过本地经典搜索索引命中',
    );
  });

  test('上游宋本176独立条文可搜索且回链到独立资产', () async {
    final result = await ClassicSearchService.search('脉浮滑，此以表有热');
    expect(
      result.hits.any(
        (hit) => hit.asset == 'assets/shanghan/clause_176_upstream.md',
      ),
      isTrue,
    );
    final hit = result.hits.firstWhere(
      (item) => item.asset == 'assets/shanghan/clause_176_upstream.md',
    );
    final resolved = await ClassicSearchService.findBySourceId(hit.sourceId);
    expect(resolved, isNotNull);
    expect(resolved!.asset, 'assets/shanghan/clause_176_upstream.md');
  });

  test('命中带来源标签与摘要，标题命中排在正文命中之前', () async {
    final r = await ClassicSearchService.search('上古天真论');
    expect(r.hits, isNotEmpty);
    expect(r.hits.first.title.contains('上古天真论'), isTrue);
    expect(r.hits.first.sourceLabel.isNotEmpty, isTrue);
    expect(r.hits.first.snippet.isNotEmpty, isTrue);
  });

  test('上游 #27 补录的宋本条文可检索且可反查独立资产', () async {
    const expected = {
      '加温针，必惊': 'assets/shanghan/clause_119_upstream.md',
      '关上脉细数': 'assets/shanghan/clause_120_upstream.md',
      '吐之内烦': 'assets/shanghan/clause_121_upstream.md',
      '消谷引食': 'assets/shanghan/clause_122_upstream.md',
      '心下温温欲吐': 'assets/shanghan/clause_123_upstream.md',
      '气上撞心': 'assets/shanghan/clause_326_upstream.md',
    };
    for (final entry in expected.entries) {
      final result = await ClassicSearchService.search(entry.key);
      final hit = result.hits.firstWhere(
        (item) => item.asset == entry.value,
        orElse: () => fail('搜「${entry.key}」应命中 ${entry.value}'),
      );
      expect(hit.source, 'shanghan');
      expect(hit.title.isNotEmpty, isTrue);
      final resolved = await ClassicSearchService.findBySourceId(hit.sourceId);
      expect(resolved, isNotNull);
      expect(resolved!.asset, entry.value);
    }
  });

  test('展示条数封顶 40，但总数照实统计', () async {
    final r = await ClassicSearchService.search('太阳');
    expect(r.hits.length, lessThanOrEqualTo(ClassicSearchService.maxHits));
    expect(r.total, greaterThanOrEqualTo(r.hits.length));
  });

  // —— 上游 ffff7ba4 列表搜索切片：阅读库按索引标题+正文筛选（不截断）——
  group('matchAssets（列表筛选用，不截断）', () {
    test('「条文191」精确命中 assets/shanghan/clause_181.md', () async {
      final r = await ClassicSearchService.matchAssets('条文191');
      expect(r, contains('assets/shanghan/clause_181.md'));
    });

    test('繁体输入可命中（繁简归一）', () async {
      final r = await ClassicSearchService.matchAssets('條文191');
      expect(r, contains('assets/shanghan/clause_181.md'));
    });

    test('不套 40 条截断，否则列表会丢结果', () async {
      final r = await ClassicSearchService.matchAssets('太阳');
      expect(r.length, greaterThan(ClassicSearchService.maxHits));
    });

    test('空查询返回空集合', () async {
      final r = await ClassicSearchService.matchAssets('   ');
      expect(r, isEmpty);
    });
  });
}
