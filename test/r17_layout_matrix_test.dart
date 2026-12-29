import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:nihaisha_app/data/acupoint_repository.dart';
import 'package:nihaisha_app/data/acupuncture_repository.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/data/formula_repository.dart';
import 'package:nihaisha_app/data/herb_repository.dart';
import 'package:nihaisha_app/data/saved_chart_repository.dart';
import 'package:nihaisha_app/data/zhenjiu_lecture_index.dart';
import 'package:nihaisha_app/licensing/license_platform.dart';
import 'package:nihaisha_app/licensing/license_verifier.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/screens/acupoint_detail_screen.dart';
import 'package:nihaisha_app/screens/acupuncture_screen.dart';
import 'package:nihaisha_app/screens/ai_model_settings_screen.dart';
import 'package:nihaisha_app/screens/assistant_history_screen.dart';
import 'package:nihaisha_app/screens/bazi_paipan_screen.dart';
import 'package:nihaisha_app/screens/bencao_library_screen.dart';
import 'package:nihaisha_app/screens/bookmarks_screen.dart';
import 'package:nihaisha_app/screens/chat_screen.dart';
import 'package:nihaisha_app/screens/chenggu_bone_screen.dart';
import 'package:nihaisha_app/screens/critical_illness_list_screen.dart';
import 'package:nihaisha_app/screens/daily_almanac_screen.dart';
import 'package:nihaisha_app/screens/diagnosis_history_screen.dart';
import 'package:nihaisha_app/screens/dosage_converter_screen.dart';
import 'package:nihaisha_app/screens/dream_screen.dart';
import 'package:nihaisha_app/screens/festival_lookup_screen.dart';
import 'package:nihaisha_app/screens/guansha_screen.dart';
import 'package:nihaisha_app/screens/guji_library_screen.dart';
import 'package:nihaisha_app/screens/herb_detail_screen.dart';
import 'package:nihaisha_app/screens/home_screen.dart';
import 'package:nihaisha_app/screens/huangdi_siji_screen.dart';
import 'package:nihaisha_app/screens/knowledge_screen.dart';
import 'package:nihaisha_app/screens/medical_case_library_screen.dart';
import 'package:nihaisha_app/screens/meihua_screen.dart';
import 'package:nihaisha_app/screens/minggua_calculator_screen.dart';
import 'package:nihaisha_app/screens/minggua_library_screen.dart';
import 'package:nihaisha_app/screens/sanshan_lingqian_screen.dart';
import 'package:nihaisha_app/screens/saved_charts_screen.dart';
import 'package:nihaisha_app/screens/settings_screen.dart';
import 'package:nihaisha_app/screens/shanghan_jingui_screen.dart';
import 'package:nihaisha_app/screens/shousheng_debt_screen.dart';
import 'package:nihaisha_app/screens/solar_term_section_screen.dart';
import 'package:nihaisha_app/screens/symptom_check_screen.dart';
import 'package:nihaisha_app/screens/tools_screen.dart';
import 'package:nihaisha_app/screens/xiaoliuren_screen.dart';
import 'package:nihaisha_app/screens/yijing_screen.dart';
import 'package:nihaisha_app/screens/yunqi_screen.dart';
import 'package:nihaisha_app/screens/yuxiaji_omen_screen.dart';
import 'package:nihaisha_app/screens/zhenjiu_library_screen.dart';
import 'package:nihaisha_app/screens/ziwei_cases_list_screen.dart';
import 'package:nihaisha_app/screens/ziwei_reference_screen.dart';
import 'package:nihaisha_app/screens/ziwuliuzhu_screen.dart';
import 'package:nihaisha_app/services/entitlement_service.dart';
import 'package:nihaisha_app/theme/app_colors.dart';

var _databaseSequence = 0;

class _LayoutScenario {
  const _LayoutScenario(
    this.label, {
    required this.size,
    this.scale = 1.0,
    this.brightness = Brightness.light,
    this.bottomInset = 0,
    this.topPadding = 0,
    this.bottomPadding = 0,
  });

  final String label;
  final Size size;
  final double scale;
  final Brightness brightness;
  final double bottomInset;
  final double topPadding;
  final double bottomPadding;
}

Widget _app(
  Widget home, {
  required Brightness brightness,
  required double scale,
}) {
  final tokens = brightness == Brightness.dark
      ? AppColors.dark
      : AppColors.light;
  return MaterialApp(
    key: UniqueKey(),
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: AppColors.colorSchemeFor(brightness),
      extensions: [tokens],
      cardTheme: const CardThemeData(elevation: 0),
    ),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: home,
  );
}

Future<void> _pumpScene(
  WidgetTester tester,
  _LayoutScenario scenario,
  Widget home,
) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = scenario.size;
  tester.view.viewInsets = FakeViewPadding(bottom: scenario.bottomInset);
  tester.view.padding = FakeViewPadding(
    top: scenario.topPadding,
    bottom: scenario.bottomPadding,
  );
  tester.view.viewPadding = FakeViewPadding(
    top: scenario.topPadding,
    bottom: scenario.bottomPadding,
  );
  tester.view.displayFeatures = const [];
  await tester.pumpWidget(
    _app(home, brightness: scenario.brightness, scale: scenario.scale),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

class _UnusedLicensePlatform implements LicensePlatform {
  @override
  Future<String?> readActiveToken() async => null;
  @override
  Future<void> writeActiveTokenAtomically(String token) async {}
  @override
  Future<void> deleteActiveToken() async {}
  @override
  Future<DeviceKeyInfo> getDeviceKey() async =>
      throw const LicensePlatformFailure('NOT_USED');
  @override
  Future<DeviceKeyInfo> createDeviceKeyForActivation() async =>
      throw const LicensePlatformFailure('NOT_USED');
  @override
  Future<String> signActivationRequest(String payloadBase64Url) async => '';
  @override
  Future<DeviceKeyInfo> checkPrivateKeyUsability() async =>
      throw const LicensePlatformFailure('NOT_USED');
}

class _FixedEntitlementService extends EntitlementService {
  _FixedEntitlementService(EntitlementSnapshot value)
    : _value = value,
      super(
        platform: _UnusedLicensePlatform(),
        verifier: LicenseVerifier(keyRing: LicenseKeyRing(keys: const [])),
      );

  final EntitlementSnapshot _value;

  @override
  EntitlementSnapshot get snapshot => _value;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await FormulaRepository.load();
    await HerbRepository.load();
    await AcupunctureRepository.load();
    await AcupointRepository.load();
    await ZhenJiuLectureIndex.load();
  });

  setUp(() async {
    DatabaseHelper.configureTestDatabase(
      'r17_layout_matrix_${DateTime.now().microsecondsSinceEpoch}_${_databaseSequence++}.db',
      factory: databaseFactoryFfi,
    );
    await DatabaseHelper.instance.database;
  });

  tearDown(() async {
    await DatabaseHelper.closeTestDatabase();
  });

  final scenarios = <_LayoutScenario>[
    _LayoutScenario('portrait 402x890 100%', size: const Size(402, 890)),
    _LayoutScenario(
      'portrait 360x640 130%',
      size: const Size(360, 640),
      scale: 1.3,
    ),
    _LayoutScenario(
      'portrait 360x640 150% dark',
      size: const Size(360, 640),
      scale: 1.5,
      brightness: Brightness.dark,
    ),
    _LayoutScenario(
      'portrait 360x640 200% dark',
      size: const Size(360, 640),
      scale: 2.0,
      brightness: Brightness.dark,
    ),
    _LayoutScenario(
      'landscape 890x402 200% dark',
      size: const Size(890, 402),
      scale: 2.0,
      brightness: Brightness.dark,
    ),
    _LayoutScenario(
      'landscape 1920x1080 130%',
      size: const Size(1920, 1080),
      scale: 1.3,
    ),
    _LayoutScenario(
      'short 402x640 200% + IME 300',
      size: const Size(402, 640),
      scale: 2.0,
      bottomInset: 300,
    ),
    _LayoutScenario(
      'status 32 / nav 24',
      size: const Size(402, 890),
      topPadding: 32,
      bottomPadding: 24,
    ),
  ];

  group('设置页', () {
    for (final scenario in scenarios) {
      testWidgets('设置页滚动遍历无溢出：${scenario.label}', (tester) async {
        addTearDown(tester.view.reset);
        final entitlement = _FixedEntitlementService(
          EntitlementSnapshot(
            status: EntitlementServiceStatus.active,
            aiAccess: true,
          ),
        );
        await _pumpScene(
          tester,
          scenario,
          EntitlementServiceScope(
            service: entitlement,
            child: SettingsScreen(
              aiModelSettingsAsyncExecutor: <T>(operation) async =>
                  <Object>[<Object>[]] as T,
            ),
          ),
        );
        expect(find.text('设置'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '初始 ${scenario.label}');
        for (var page = 0; page < 12; page++) {
          await tester.drag(find.byType(ListView).first, const Offset(0, -420));
          await tester.pump(const Duration(milliseconds: 200));
          expect(
            tester.takeException(),
            isNull,
            reason: 'scroll $page ${scenario.label}',
          );
        }
      });
    }
  });

  group('历史对话', () {
    final rows = <Map<String, Object?>>[
      {
        'id': 1,
        'title': '这是一条用于验证大字号下自然换行的较长历史对话标题',
        'mode': 'consultation',
        'created_at': '2026-11-03T08:00:00.000',
        'updated_at': '2026-11-03T08:10:00.000',
        'last_message_preview':
            '这段摘要用于检查历史对话列表在窄屏及大字号时是否仍然可读。'
            '内容应随文字缩放自然换行，不应被固定单行布局强制截断。',
      },
      {
        'id': 2,
        'title': '问诊记录乙',
        'mode': 'learning',
        'created_at': '2026-11-03T08:01:00.000',
        'updated_at': '2026-11-03T08:11:00.000',
        'last_message_preview': '桂枝汤的原文出处',
      },
    ];

    for (final scenario in scenarios) {
      testWidgets('历史对话列表与多选态无溢出：${scenario.label}', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(
          tester,
          scenario,
          AssistantHistoryScreen(
            loadConversations: () async =>
                List<Map<String, Object?>>.from(rows),
            deleteConversations: (_) async {},
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('历史对话'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '列表 ${scenario.label}');
        await tester.tap(find.byTooltip('批量选择'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '多选 ${scenario.label}');
      });
    }
  });

  group('首页外壳', () {
    for (final scenario in scenarios) {
      testWidgets('首页外壳五 tab 无溢出：${scenario.label}', (tester) async {
        addTearDown(tester.view.reset);
        await _pumpScene(
          tester,
          scenario,
          HomeScreen(
            testScreens: const [
              Scaffold(body: Center(child: Text('AI 测试页'))),
              ToolsScreen(),
              KnowledgeScreen(resizeToAvoidBottomInset: false),
              BookmarksScreen(),
              SettingsScreen(resizeToAvoidBottomInset: false),
            ],
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull, reason: 'AI tab');
        for (final tab in ['工具', '知识', '收藏', '设置']) {
          final label = find.text(tab);
          expect(label, findsWidgets, reason: tab);
          await tester.tap(label.last);
          await tester.pump(const Duration(milliseconds: 300));
          expect(tester.takeException(), isNull, reason: tab);
        }
        if (scenario.bottomPadding > 0) {
          final selectedIcon = find.byIcon(Icons.chat);
          if (selectedIcon.evaluate().isNotEmpty) {
            expect(
              tester.getRect(selectedIcon.first).bottom,
              lessThanOrEqualTo(scenario.size.height - scenario.bottomPadding),
              reason: '底部导航内容不得被系统手势条遮挡',
            );
          }
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    }
  });

  group('诊断历史', () {
    for (final scenario in scenarios) {
      testWidgets('诊断历史无溢出：${scenario.label}', (tester) async {
        addTearDown(tester.view.reset);
        await tester.runAsync(() async {
          await DatabaseHelper.instance.saveDiagnosisHistory(
            '太阳',
            '太阳中风',
            '桂枝汤：桂枝、芍药、生姜、大枣、炙甘草；用于检查较长方剂名称、组成摘要与记录日期在放大字号下的换行。',
            0.82,
            '{"脉象":"浮缓"}',
          );
        });
        await _pumpScene(tester, scenario, const DiagnosisHistoryScreen());
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 600));
        });
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('诊断历史'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    }

    testWidgets('12 条记录的趋势图在 360x640 / 200% 下可横向滚动且无溢出', (tester) async {
      addTearDown(tester.view.reset);
      await tester.runAsync(() async {
        for (var i = 0; i < 12; i++) {
          await DatabaseHelper.instance.saveDiagnosisHistory(
            i.isEven ? '太阳' : '阳明',
            '证型$i',
            '桂枝汤：桂枝、芍药、生姜、大枣、炙甘草。',
            0.8,
            '{"脉象":"浮缓"}',
          );
        }
      });
      await _pumpScene(
        tester,
        const _LayoutScenario(
          'portrait 360x640 200% dark',
          size: Size(360, 640),
          scale: 2.0,
          brightness: Brightness.dark,
        ),
        const DiagnosisHistoryScreen(),
      );
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 600));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('六经传变趋势'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  group('其余页面巡检', () {
    final sweepScenarios = <_LayoutScenario>[
      _LayoutScenario(
        'portrait 360x640 200% dark',
        size: const Size(360, 640),
        scale: 2.0,
        brightness: Brightness.dark,
      ),
      _LayoutScenario(
        'landscape 890x402 200% dark',
        size: const Size(890, 402),
        scale: 2.0,
        brightness: Brightness.dark,
      ),
      _LayoutScenario(
        'landscape 1920x1080 130%',
        size: const Size(1920, 1080),
        scale: 1.3,
      ),
      _LayoutScenario(
        'status 32 / nav 24 / 150%',
        size: const Size(402, 890),
        scale: 1.5,
        topPadding: 32,
        bottomPadding: 24,
      ),
    ];

    final pages = <String, Widget Function()>{
      '聊天': () => const ChatScreen(),
      '收藏': () => const BookmarksScreen(),
      '命卦计算器': () => const MingGuaCalculatorScreen(),
      '命卦库': () => const MingGuaLibraryScreen(),
      '古籍库': () => const GujiLibraryScreen(),
      '本草库': () => const BenCaoLibraryScreen(),
      '针灸库': () => const ZhenjiuLibraryScreen(),
      '重症列表': () => const CriticalIllnessListScreen(),
      '医案库': () => const MedicalCaseLibraryScreen(),
      '症状自查': () => const SymptomCheckScreen(),
      '已存命盘': () => const SavedChartsScreen(),
      '伤寒金匮': () => const ShangHanJinguiScreen(),
      '时辰开穴': () => const ZiWuLiuZhuScreen(),
      '五运六气': () => const YunQiScreen(),
      '八字排盘': () => const BaZiPaipanScreen(),
      '黄历': () => const DailyAlmanacScreen(),
      '雨侠记': () => const YuxiajiOmenScreen(),
      '解梦': () => const DreamScreen(),
      '关煞': () => const GuanshaScreen(),
      '称骨': () => const ChengguBoneScreen(),
      '受生债': () => const ShoushengDebtScreen(),
      '黄帝四季': () => const HuangdiSijiScreen(),
      '三山灵签': () => const SanshanLingqianScreen(),
      '小六壬': () => const XiaoliurenScreen(),
      '梅花易数': () => const MeihuaScreen(),
      '易经': () => const YiJingScreen(),
      '节气养生': () => const SolarTermSectionScreen(),
      '节日查询': () => const FestivalLookupScreen(),
      '剂量换算': () => const DosageConverterScreen(),
      '针灸': () => const Scaffold(body: AcupunctureScreen()),
      '本草详情': () => HerbDetailScreen(herb: HerbRepository.getAll().first),
      '穴位详情': () =>
          AcupointDetailScreen(acupoint: AcupointRepository.getAll().first),
      'AI模型设置': () => AiModelSettingsScreen(
        runtimeScope: AiRuntimeKind.local,
        asyncExecutor: <T>(operation) async =>
            <Object>[<Object>[], <Object>[]] as T,
      ),
      '紫微案例': () => const ZiweiCasesListScreen(),
      '紫微参考': () => const ZiweiReferenceScreen(),
    };

    testWidgets('方剂列表筛选区与正文空间比例（短屏+大字号+键盘）', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(
        tester,
        const _LayoutScenario(
          '402x640 200% + IME 300',
          size: Size(402, 640),
          scale: 2.0,
          bottomInset: 300,
        ),
        const KnowledgeScreen(),
      );
      final tabBar = tester
          .widgetList<TabBar>(find.byType(TabBar))
          .firstWhere((bar) => bar.controller?.length == 7);
      tabBar.controller!.animateTo(1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final controls = find.byKey(const ValueKey('formula-controls-scroll'));
      final list = find.byKey(const ValueKey('formula-list'));
      expect(controls, findsOneWidget);
      expect(list, findsOneWidget);
      final controlsHeight = tester.getSize(controls).height;
      final listHeight = tester.getSize(list).height;
      expect(listHeight, greaterThan(0));
      expect(
        controlsHeight,
        lessThanOrEqualTo(listHeight + 1),
        reason: '筛选区不得约占超过一半，正文列表至少保留 55% 空间',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('设置页切换本地 AI 运行方式后滚动无溢出（200%）', (tester) async {
      addTearDown(tester.view.reset);
      final entitlement = _FixedEntitlementService(
        EntitlementSnapshot(
          status: EntitlementServiceStatus.active,
          aiAccess: true,
        ),
      );
      await _pumpScene(
        tester,
        const _LayoutScenario(
          'portrait 360x640 200% dark',
          size: Size(360, 640),
          scale: 2.0,
          brightness: Brightness.dark,
        ),
        EntitlementServiceScope(
          service: entitlement,
          child: SettingsScreen(
            aiModelSettingsAsyncExecutor: <T>(operation) async =>
                <Object>[<Object>[]] as T,
          ),
        ),
      );
      final list = find.byType(ListView).first;
      for (var page = 0; page < 6; page++) {
        if (find.text('本地 AI').evaluate().isNotEmpty) break;
        await tester.drag(list, const Offset(0, -320));
        await tester.pump(const Duration(milliseconds: 200));
      }
      final localAi = find.text('本地 AI');
      expect(localAi, findsOneWidget);
      await tester.ensureVisible(localAi);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(localAi);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('本地 AI 配置'), findsOneWidget);
      for (var page = 0; page < 10; page++) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -380));
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull, reason: 'scroll $page');
      }
    });

    for (final entry in pages.entries) {
      for (final scenario in sweepScenarios) {
        testWidgets('${entry.key} 无溢出：${scenario.label}', (tester) async {
          addTearDown(tester.view.reset);
          await _pumpScene(tester, scenario, entry.value());
          if (entry.key == 'AI模型设置') {
            // LocalAiBackendSettingsTile 的 8 秒状态读取超时计时器。
            await tester.pump(const Duration(seconds: 9));
          }
          expect(tester.takeException(), isNull, reason: entry.key);
          // 向下滚动若干屏，触发惰性列表中的更多卡片布局。
          for (var page = 0; page < 2; page++) {
            final scrollables = find.byType(Scrollable);
            if (scrollables.evaluate().isEmpty) break;
            await tester.drag(scrollables.first, const Offset(0, -360));
            await tester.pump(const Duration(milliseconds: 200));
            expect(
              tester.takeException(),
              isNull,
              reason: '${entry.key} scroll $page ${scenario.label}',
            );
          }
          if (scenario.topPadding > 0) {
            final appBar = find.byType(AppBar);
            if (appBar.evaluate().isNotEmpty) {
              final title = find.descendant(
                of: appBar.first,
                matching: find.byType(Text),
              );
              if (title.evaluate().isNotEmpty) {
                expect(
                  tester.getTopLeft(title.first).dy,
                  greaterThanOrEqualTo(scenario.topPadding),
                  reason: '${entry.key} 标题必须位于状态栏安全区下方',
                );
              }
            }
          }
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
        });
      }
    }
  });

  group('底部弹层与大字号', () {
    const shortDark = _LayoutScenario(
      'short 360x640 200% + IME 300',
      size: Size(360, 640),
      scale: 2.0,
      brightness: Brightness.dark,
      bottomInset: 300,
      topPadding: 32,
      bottomPadding: 24,
    );

    testWidgets('玉匣灵兆记录弹层 + 键盘 + 200% 无溢出', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(tester, shortDark, const YuxiajiOmenScreen());
      expect(tester.takeException(), isNull, reason: '页面初始');
      await tester.tap(find.byTooltip('记录身体征兆'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('保存'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('解梦记录弹层 + 键盘 + 200% 无溢出', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(tester, shortDark, const DreamScreen());
      expect(tester.takeException(), isNull, reason: '页面初始');
      await tester.tap(find.byTooltip('记梦'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('保存'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('四柱命卦结果卡与卦象弹层 360x640 / 200% 无溢出', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(
        tester,
        const _LayoutScenario(
          'portrait 360x640 200% dark',
          size: Size(360, 640),
          scale: 2.0,
          brightness: Brightness.dark,
        ),
        const MingGuaCalculatorScreen(),
      );
      await tester.ensureVisible(find.text('排四柱命卦'));
      await tester.tap(find.text('排四柱命卦'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.scrollUntilVisible(find.textContaining('山雷颐'), 300);
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull, reason: '结果卡');
      final ink = find
          .ancestor(
            of: find.textContaining('山雷颐').first,
            matching: find.byType(InkWell),
          )
          .first;
      await tester.ensureVisible(ink);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(ink);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('卦详情（卦辞/爻辞/人间道）'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '卦象弹层');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('已存命盘排盘方式弹层横屏 200% 可滚动无溢出', (tester) async {
      addTearDown(tester.view.reset);
      await tester.runAsync(() async {
        await SavedChartRepository.insert(SavedChart(
          name: '用于验证大字号自然换行的较长命盘名称与家庭备注',
          isMale: true,
          solarIso: DateTime(1990, 6, 15, 8).toIso8601String(),
          lng: 116.41,
          lat: 39.9,
          cityName: '北京市朝阳区一个较长的出生地点名称',
          createdAt: 100,
        ));
      });
      await _pumpScene(
        tester,
        const _LayoutScenario(
          'landscape 890x402 200% dark',
          size: Size(890, 402),
          scale: 2.0,
          brightness: Brightness.dark,
        ),
        const SavedChartsScreen(),
      );
      const longName = '用于验证大字号自然换行的较长命盘名称与家庭备注';
      for (var frame = 0; frame < 30; frame++) {
        if (find.text(longName).evaluate().isNotEmpty) break;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
      }
      expect(find.text(longName), findsOneWidget);
      await tester.tap(find.text(longName));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('紫微斗数排盘'), findsOneWidget);
      expect(find.text('八字排盘'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });
}
