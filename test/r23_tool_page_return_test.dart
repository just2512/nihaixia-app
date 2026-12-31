import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sensors_plus/sensors_plus.dart' show AccelerometerEvent;

import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/data/saved_chart_repository.dart';
import 'package:nihaisha_app/models/assistant_tool_result.dart';
import 'package:nihaisha_app/screens/bazi_paipan_screen.dart';
import 'package:nihaisha_app/screens/daily_almanac_screen.dart';
import 'package:nihaisha_app/screens/meihua_screen.dart';
import 'package:nihaisha_app/screens/xiaoliuren_screen.dart';
import 'package:nihaisha_app/screens/ziwei_chart_screen.dart';
import 'package:nihaisha_app/theme/app_colors.dart';

final _theme = ThemeData(
  useMaterial3: true,
  colorScheme: AppColors.colorSchemeFor(Brightness.light),
  extensions: [AppColors.light],
);

Stream<AccelerometerEvent> _emptyAccelerometerStream({
  Duration samplingPeriod = const Duration(milliseconds: 20),
}) => const Stream<AccelerometerEvent>.empty();

Future<Object?> _openAndReturn(WidgetTester tester, Widget page) async {
  Object? returned;
  await tester.pumpWidget(
    MaterialApp(
      theme: _theme,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              returned = await Navigator.of(context)
                  .push<Object?>(MaterialPageRoute(builder: (_) => page));
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  expect(find.byTooltip('返回 AI 助手'), findsOneWidget);
  await tester.tap(find.byTooltip('返回 AI 助手'));
  await tester.pumpAndSettle();
  return returned;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory databaseDirectory;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    databaseDirectory = await Directory.systemTemp.createTemp(
      'nihaisha-r23-tool-return-',
    );
    DatabaseHelper.configureTestDatabase(
      'r23_tool_return_test.db',
      factory: databaseFactoryFfi,
      directoryPath: databaseDirectory.path,
    );
    await DatabaseHelper.instance.database;
  });

  tearDown(() async {
    await DatabaseHelper.closeTestDatabase();
    if (await databaseDirectory.exists()) {
      await databaseDirectory.delete(recursive: true);
    }
  });

  testWidgets('梅花易数页面把结构化结果返回统一助手', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 1400);
    addTearDown(tester.view.reset);
    final returned = await _openAndReturn(
      tester,
      MeihuaScreen(
        returnResultOnComplete: true,
        accelSource: _emptyAccelerometerStream,
      ),
    );
    expect(returned, isA<AssistantToolResult>());
    final result = returned! as AssistantToolResult;
    expect(result.toolId, 'meihua');
    expect(result.status, AssistantToolExecutionStatus.succeeded);
    expect(result.values['主卦'], isNotEmpty);
    expect(result.arguments['method'], isNotEmpty);
    expect(result.sourceIds, isNotEmpty);
  });

  testWidgets('小六壬页面把结构化结果返回统一助手', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 1400);
    addTearDown(tester.view.reset);
    final returned = await _openAndReturn(
      tester,
      const XiaoliurenScreen(returnResultOnComplete: true),
    );
    expect(returned, isA<AssistantToolResult>());
    final result = returned! as AssistantToolResult;
    expect(result.toolId, 'xiaoliuren');
    expect(result.status, AssistantToolExecutionStatus.succeeded);
    expect(result.values['正时主断'] ?? result.values['时辰'], isNotEmpty);
    expect(result.arguments, isNotEmpty);
  });

  testWidgets('八字排盘页面把结构化结果返回统一助手', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 1600);
    addTearDown(tester.view.reset);
    final returned = await _openAndReturn(
      tester,
      BaZiPaipanScreen(
        returnResultOnComplete: true,
        initialSolar: DateTime(1990, 1, 2, 8, 30),
        initialIsMale: true,
      ),
    );
    expect(returned, isA<AssistantToolResult>());
    final result = returned! as AssistantToolResult;
    expect(result.toolId, 'bazi');
    expect(result.status, AssistantToolExecutionStatus.succeeded);
    expect(result.values['完整排盘结果'], contains('四柱：'));
    expect(result.arguments['birth_date'], '1990-01-02');
    expect(result.arguments['birth_time'], '08:30');
    expect(result.arguments['gender'], 'male');
  });

  testWidgets('紫微斗数页面把结构化结果返回统一助手', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 1600);
    addTearDown(tester.view.reset);
    final returned = await _openAndReturn(
      tester,
      ZiweiChartScreen(
        returnResultOnComplete: true,
        initialSolar: DateTime(1990, 1, 2, 8, 30),
        initialGender: true,
      ),
    );
    expect(returned, isA<AssistantToolResult>());
    final result = returned! as AssistantToolResult;
    expect(result.toolId, 'ziwei');
    expect(result.status, AssistantToolExecutionStatus.succeeded);
    expect(result.values['完整排盘结果'], contains('十二宫星曜'));
    expect(result.arguments['birth_date'], '1990-01-02');
    expect(result.arguments['gender'], 'male');
  });

  testWidgets('每日黄历页面把结构化结果返回统一助手', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 1600);
    addTearDown(tester.view.reset);
    Object? returned;
    await tester.pumpWidget(
      MaterialApp(
        theme: _theme,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                returned = await Navigator.of(context).push<Object?>(
                  MaterialPageRoute(
                    builder: (_) =>
                        const DailyAlmanacScreen(returnResultOnComplete: true),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.runAsync(() => SavedChartRepository.getAll());
    await tester.pump();
    expect(find.byTooltip('返回 AI 助手'), findsOneWidget);
    await tester.tap(find.byTooltip('返回 AI 助手'));
    await tester.pumpAndSettle();
    expect(returned, isA<AssistantToolResult>());
    final result = returned! as AssistantToolResult;
    expect(result.toolId, 'almanac');
    expect(result.status, AssistantToolExecutionStatus.succeeded);
    expect(result.values['宜'], isNotEmpty);
    expect(result.arguments['date'], isNotEmpty);
  });
}
