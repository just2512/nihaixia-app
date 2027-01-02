import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/assistant_tool_result.dart';
import 'package:nihaisha_app/screens/ziwuliuzhu_screen.dart';

void main() {
  testWidgets('时辰开穴工具把四种计算结果以结构化结果返回统一 AI 对话', (tester) async {
    Object? returned;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                returned = await Navigator.of(context).push<Object?>(
                  MaterialPageRoute(
                    builder: (_) => ZiWuLiuZhuScreen(
                      returnResultOnComplete: true,
                      initialDate: DateTime(2026, 11, 4, 10, 30),
                    ),
                  ),
                );
              },
              child: const Text('打开时辰开穴'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开时辰开穴'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('返回 AI 助手'), findsOneWidget);

    await tester.tap(find.byTooltip('返回 AI 助手'));
    await tester.pumpAndSettle();

    expect(returned, isA<AssistantToolResult>());
    final result = returned! as AssistantToolResult;
    expect(result.toolId, 'ziwu_liuzhu');
    expect(result.status, AssistantToolExecutionStatus.succeeded);
    expect(result.sourceIds, contains('local-engine:ziwuliuzhu'));
    expect(result.arguments, const {'at': '2026-11-04T10:30'});
    expect(result.values['计算时间'], contains('2026-11-04 10:30'));
    expect(result.values['纳子法本穴'], isNotEmpty);
    expect(result.values['纳甲法'], isNotEmpty);
    expect(result.values['灵龟八法'], isNotEmpty);
    expect(result.values['飞腾八法'], isNotEmpty);
    final visible = result.toUserVisibleText();
    expect(visible, contains('2026-11-04 10:30'));
    for (final internal in const [
      '执行状态',
      'SUCCEEDED',
      '执行参数',
      '来源标识',
      'local-engine:ziwuliuzhu',
      'ruleVersion',
      'snapshotId',
    ]) {
      expect(visible, isNot(contains(internal)), reason: internal);
    }
  });
}
