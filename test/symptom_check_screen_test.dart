import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nihaisha_app/engine/diagnostic_rules.dart';
import 'package:nihaisha_app/screens/symptom_check_screen.dart';
import 'package:nihaisha_app/screens/tools_screen.dart';
import 'package:nihaisha_app/theme/app_colors.dart';

void main() {
  test('寒热真假线索表从旧版辨证聊天页归位到 DiagnosticRules，保留 9 组', () {
    expect(DiagnosticRules.zhenJiaClueKeys.length, 9);
    expect(DiagnosticRules.zhenJiaClueKeys['面红如妆（两颧鲜红界限分明）'], 'face_flush');
    expect(DiagnosticRules.zhenJiaClueKeys['大便硬结/肛门灼热'], 'stool_burning');
  });

  testWidgets('症状自查一页勾选：选寒热总纲 + 十问后出结果', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 915);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: SymptomCheckScreen()));
    await tester.pumpAndSettle();

    expect(find.text('症状自查'), findsOneWidget);
    expect(find.textContaining('请先选寒热总纲'), findsOneWidget);

    // 寒热总纲（必选）
    await tester.tap(find.text('只怕冷不发热 → 太阴/少阴'));
    await tester.pumpAndSettle();
    expect(find.textContaining('十问至少选 3 项'), findsOneWidget);

    // 完整回答十问（与引擎少阴下利证基线一致），滚动到可见再点
    for (final label in const [
      '手脚冰冷（阴·阳虚）',
      '没摸过/不清楚',
      '不渴',
      '不容易出汗',
      '不痛',
      '稀/拉肚子',
      '小便清长',
      '正常三餐',
      '嗜睡但睡不够',
      '但欲寐（昏昏沉沉想睡）',
      '没有此症状',
    ]) {
      final finder = find.text(label);
      await tester.scrollUntilVisible(
        finder,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('开始辨证（十问已选 11 项）'), findsOneWidget);

    await tester.tap(find.textContaining('开始辨证'));
    await tester.pumpAndSettle();

    expect(find.text('自查结果'), findsOneWidget);
    expect(find.textContaining('白通汤'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('工具页提供症状自查入口并可进入自查页', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 915);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          colorScheme: AppColors.colorSchemeFor(Brightness.light),
          useMaterial3: true,
          extensions: [AppColors.light],
        ),
        home: const ToolsScreen(),
      ),
    );
    await tester.pumpAndSettle();

    final entry = find.text('症状自查（一页勾选）');
    await tester.scrollUntilVisible(
      entry,
      260,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(entry);
    await tester.pumpAndSettle();

    expect(find.byType(SymptomCheckScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
