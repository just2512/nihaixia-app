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

  test('金匮原文式标题卡正文首段为原文引用块（同步上游最终态 361 张）', () async {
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
    // r25 同步上游 master 34 commits 后，上游原文引用块补全覆盖 361 张金匮卡；
    // fork r15/r17 的原文式标题卡与新增引用块已包含在同步后的最终语料内。
    expect(quoted, 361);
  });

  test('r17 补充切片沿用 fork 校订用字（不回退成上游异体字）', () async {
    for (final entry in {
      'assets/jingui/clause_081.md': '寸口脉浮而紧，紧则为寒，浮则为虚，寒虚相搏，邪在皮肤。浮者血虚，络脉空虚，贼邪不泻，或左或右，邪气反缓，正气即急，正气引邪，喎僻不遂。邪在于络，肌肤不仁；邪在于经，即重不胜；邪入于府，即不识人；邪入于藏，舌即难言，口吐涎。',
      'assets/jingui/clause_099.md': '劳之为病，其脉浮大，手足烦，春夏剧，秋冬差，阴寒精自出，痠削不能行。',
      'assets/jingui/clause_177.md': '心中寒者，其人苦病心如噉蒜状，剧者心痛彻背，背痛彻心，譬如虫注，其脉浮者，自吐乃愈。',
      'assets/jingui/clause_282.md': '酒瘅，下之，久久为黑瘅，目青面黑，心中如噉蒜状，大便正黑，皮肤爪之不仁，其脉浮弱，虽黑微黄，故知之。',
      'assets/jingui/clause_395.md': '蚘厥者，其人当吐忧，今病者静而复时烦，此为藏寒，蚘上入膈，故烦，须臾复止，得食而呕，又烦者，蚘闻食臭出，其人当自吐蚘。蚘厥者，乌梅丸主之。',
    }.entries) {
      final lines = await _nonEmptyLines(entry.key);
      // 同步上游最终态后，上游原文引用块在前、fork 校订版引用块仍在文件中。
      expect(lines, contains('> ${entry.value}'), reason: entry.key);
      expect(lines.length, greaterThan(2));
    }
  });

  test('r17 补充切片：052/267/365 也补齐引用块，267 重复引文只保留一份', () async {
    for (final entry in {
      'assets/jingui/clause_052.md': '风湿，脉浮，身重，汗出恶风者，防己黄耆汤主之。',
      'assets/jingui/clause_267.md': '杏子汤（方阙陈修园曰恐是麻黄杏仁甘草石膏汤）',
      'assets/jingui/clause_365.md': '气利，诃黎勒散主之。',
    }.entries) {
      final lines = await _nonEmptyLines(entry.key);
      expect(lines[1], '> ${entry.value}', reason: entry.key);
      expect(lines.length, greaterThan(2));
    }
    final md267 = await rootBundle.loadString('assets/jingui/clause_267.md');
    expect(
      RegExp('这里的杏子汤，怎么会有喘和咳嗽呢，所以陈修园经方没有读熟，不对。')
          .allMatches(md267)
          .length,
      1,
      reason: '只在顶部引用块保留一份，原讲解段重复引文已删除',
    );
    final md052 = await rootBundle.loadString('assets/jingui/clause_052.md');
    expect(md052, contains('小编：倪师弟子李宗恩直播中说过，倪师用的是粉防己。'),
        reason: 'fork 保留小编批注；不跟随上游删除');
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

  test('同步上游最终态后「问曰」卡补齐原文引用块与讲稿正文', () async {
    for (final asset in const [
      'assets/jingui/clause_002.md',
      'assets/jingui/clause_006.md',
    ]) {
      final lines = await _nonEmptyLines(asset);
      expect(lines.first, startsWith('#'), reason: asset);
      expect(lines.length, greaterThan(2), reason: '同步后应含引用块与正文: $asset');
      expect(lines[1], startsWith('> '), reason: asset);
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
