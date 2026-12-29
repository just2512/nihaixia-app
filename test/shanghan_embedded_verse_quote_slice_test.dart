// 伤寒论条文卡「夹在讲解里的原文改为 > 引用块」切片（上游 91c07d0f 内容映射）。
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
  'assets/shanghan/clause_092.md': [
    '> 七一：发汗后，腹胀满者，「厚朴生姜半夏甘草人参汤」主之。',
  ],
  'assets/shanghan/clause_134.md': [
    '> 一四〇：「伤寒」，有热，少腹满，应小便不利，今反利者，为有血也，当下之，不可余药，宜「抵当丸」。',
  ],
  'assets/shanghan/clause_143.md': [
    '> 一五零：「伤寒」十余日，热结在里，复往来寒热者，与「大柴胡汤」。但「结胸」无太热者，此与水结在胸胁也，但头微汗出者，「大陷胸汤」主之。',
  ],
  'assets/shanghan/clause_152.md': [
    '> 一六〇：妇人「伤寒」发热，经水适来，昼日明了，暮则谵语，如见鬼状者，此为「热入血室」，无犯胃气及上下焦，必自愈。',
  ],
  'assets/shanghan/clause_160.md': [
    '> 一七〇：心下「痞」，而复恶寒，汗出者，「附子泻心汤」主之。',
  ],
  'assets/shanghan/clause_169.md': [
    '> 一八〇：「伤寒」，发热、汗出不解，心下痞鞕，呕吐而下利者，「大柴胡汤」主之。',
  ],
  'assets/shanghan/clause_190.md': [
    '> 二0 一：【伤寒】发热，无汗，呕不能食，反而汗出濈濈然者，是转属【阳明】也。',
  ],
  'assets/shanghan/clause_191.md': [
    '> 二0 二：「伤寒」三日「阳明」脉大。',
    '> 二0 三：【伤寒】脉浮而缓，手足自温者，是为系在【太阴】，【太阴】者，身当发黄；若小便自利者，不能发黄；至七八日，大便鞭者，为【阳明】病也。',
    '> 二0 四：【伤寒】转系【阳明】者，其人濈然微汗出也。',
    '> 二0 五：【阳明中风】，口苦，咽干，腹满，微喘，发热，恶寒，脉浮而紧，若下之，胃中空虚，客气动膈。',
    '> 二0 六：【阳明病】，若能食，名【中风】，不能食，名【中寒】。',
    '> 二0 七：【阳明病】，若【中寒】，不能食，小便不利，手足濈濈然汗出，此欲作固瘕】，必大便初鞭后溏，所以然者，以胃中冷，水榖不别故也。',
    '> 二0 八：【阳明病】，欲食，大便自调，小便反不利，其人骨节痛，翕翕如有热状，奄然发烦，濈然汗出而解者，此水不胜谷气，与汗共并，脉紧则愈。',
  ],
  'assets/shanghan/clause_219.md': [
    '> 二四〇：「阳明病」，心中懊憹，舌上胎者，宜「栀子豉汤」主之。若渴欲饮水，口干舌燥者，「白虎加人参汤」主之。',
  ],
  'assets/shanghan/clause_226.md': [
    '> 二三五：汗出，此为风也，谵语者，以有燥矢在胃中；此表虚里实故也，须下之，下之则愈，宜「大承气汤」。',
  ],
  'assets/shanghan/clause_279.md': [
    '> 三O 一：“少阴病”，脉紧，至七八日，自下利，胸暴烦，手足反温，脉紧反去者，为欲解也，渴烦，下利，必自愈。',
    '> 三O 二：“少阴病”，下利，恶寒而倦卧，若利自止，手足温者，可治。',
    '> 三O 三：“少阴病”，恶寒而倦，时自烦，欲去衣被者，可治。',
  ],
  'assets/shanghan/clause_281.md': [
    '> 三〇四：「少阴中风」，脉阳微阴浮者，为欲愈。',
    '> 三0 六：“少阴病”，吐，利，手足不逆冷，反发热者，不死；脉不至者，灸少阴七壮。',
    '> 三0 七：“少阴病”，八九日，一身手足尽热者，若热在膀胱，必便脓血也。',
    '> 三0 八：“少阴病”，但厥，无汗，而强发之，必动其血，未知从何道出，或从口鼻，或从目出，是名下厥上竭，为难治。',
    '> 三0 九：“少阴病”恶寒，身倦而利，手足逆冷者，不治。',
  ],
  'assets/shanghan/clause_301.md': [
    '> 三三〇：少阴病，二三日不已，至四五日，腹痛，小便不利，四肢沉重疼痛，自下利者，此为有水气，其人或咳，或小便利，或下利，或呕者，[真武汤]主之。',
  ],
  'assets/shanghan/clause_309.md': [
    '> 三三八：[少阴病]，饮饮食入口则吐，心中温温，欲吐复不能吐，始得之，手足寒，脉弦迟者，此胸中饮实，不可下也，当吐之；若膈上有寒、干呕者，不可吐也，急温之，宜[四逆汤]。',
  ],
  'assets/shanghan/clause_344.md': [
    '> 三五八:『伤寒』厥四日，热反三日，复厥五日，其病为进；寒多热少，阳气退，故为进也。',
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('15 张卡的夹注原文已改为引用块且全库只出现一次', () async {
    for (final entry in _expectedQuotes.entries) {
      final asset = entry.key;
      final raw = await rootBundle.loadString(asset);
      final lines = await _nonEmptyLines(asset);
      for (final quote in entry.value) {
        expect(lines, contains(quote), reason: '缺引用块: $asset');
        final verse = quote.substring(2);
        final occurrences =
            RegExp(RegExp.escape(verse)).allMatches(raw).length;
        expect(occurrences, 1,
            reason: '原文应只在引用块出现一次（不得留在讲解段）: $asset');
      }
    }
  });

  test('夹注原文从讲解段移除后的代表卡', () async {
    final md092 = (await _nonEmptyLines('assets/shanghan/clause_092.md')).join('\n');
    expect(md092, contains('- 此条和作比较'));
    final md143 = (await _nonEmptyLines('assets/shanghan/clause_143.md')).join('\n');
    expect(md143, contains('是伤寒造成的。诸位看这个'));
    final md281 = (await _nonEmptyLines('assets/shanghan/clause_281.md')).join('\n');
    expect(md281, contains('306 条，少阴病，吐：利：手脚不逆冷'));
    final md344 = (await _nonEmptyLines('assets/shanghan/clause_344.md')).join('\n');
    expect(md344, contains('自己看看气色也可以知道，（前文已有）'));
  });

  test('经典搜索索引与资产同步（抽取后的原文仍可检索）', () async {
    for (final entry in {
      '不可余药': 'assets/shanghan/clause_134.md',
      '复往来寒热': 'assets/shanghan/clause_143.md',
      '灸少阴七壮': 'assets/shanghan/clause_281.md',
      '饮饮食入口则吐': 'assets/shanghan/clause_309.md',
    }.entries) {
      final r = await ClassicSearchService.search(entry.key);
      expect(r.hits.any((h) => h.asset == entry.value), isTrue,
          reason: '搜「${entry.key}」应命中 ${entry.value}');
    }
  });
}
