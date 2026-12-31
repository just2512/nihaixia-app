// 上游 main 医案标题切片回归（8f699a25）：
// displayName 收敛为「首句 + 20 字上限」，findRelatedCases 回退改比原始 diagnosis。
// 运行：flutter test test/medical_case_title_slice_test.dart
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nihaisha_app/data/medical_case_data.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MedicalCase.displayName 标题收敛', () {
    test('取首句，去掉句后病程记录', () {
      final c = MedicalCase(
        seq: 905,
        diagnosis: '消渴重症，肝積毒素，腎陽不足。；方：石膏六兩、知母五錢、炙甘草三錢',
      );
      expect(c.displayName, '消渴重症，肝積毒素，腎陽不足');
      expect(c.displayName.length, lessThanOrEqualTo(20));
    });

    test('首句超长时按逗号累加到 18 字内再停，不硬切词', () {
      final c = MedicalCase(seq: 2, diagnosis: '甲甲甲甲甲甲甲甲甲，乙乙乙乙乙乙乙乙乙，丙丙丙');
      // 第一段 9 字；追加第二段后 9+1+9=19 > 18，于是只留第一段。
      expect(c.displayName, '甲甲甲甲甲甲甲甲甲');
    });

    test('无标点长句硬截到 20 字并加省略号', () {
      final long = '頭'.padRight(30, '痛');
      final c = MedicalCase(seq: 3, diagnosis: long);
      expect(c.displayName.length, 21);
      expect(c.displayName.endsWith('…'), isTrue);
      expect(c.displayName.substring(0, 20), long.substring(0, 20));
    });

    test('折叠空白，诊断为空时回退病机，二者皆空显未命名', () {
      expect(
        MedicalCase(seq: 4, diagnosis: '  頭痛   惡風  ').displayName,
        '頭痛 惡風',
      );
      expect(
        MedicalCase(seq: 5, mechanism: '肝受損，痰迷心竅；疫苗傷害').displayName,
        '肝受損，痰迷心竅',
      );
      expect(MedicalCase(seq: 6).displayName, '（未命名）');
    });
  });

  group('findRelatedCases 回退按原始 diagnosis 比对', () {
    test('两条诊断仅前缀相同不会被判成同病，完全相同仍相关', () {
      final base = '甲' * 20;
      final c1 = MedicalCase(seq: 10, diagnosis: '$base乙乙乙');
      final different = MedicalCase(seq: 11, diagnosis: '$base丙丙丙');
      final same = MedicalCase(seq: 12, diagnosis: '$base乙乙乙');
      // 截断后 c1 与 different 的 displayName 相同，但原始诊断不同。
      expect(c1.displayName, different.displayName);

      final related = findRelatedCases(c1, [c1, different, same]);
      expect(related.map((c) => c.seq).toList(), [12]);
    });
  });

  test('真实 1256 条医案：displayName 均不超过 21 字', () async {
    final markdown = await rootBundle.loadString(
      'assets/medical_cases/cases_table.md',
    );
    final cases = parseMedicalCaseTable(markdown);
    expect(cases, hasLength(1256));
    final tooLong = cases.where((c) => c.displayName.length > 21).toList();
    expect(tooLong, isEmpty);
    expect(cases.every((c) => c.displayName.trim().isNotEmpty), isTrue);
  });
}
