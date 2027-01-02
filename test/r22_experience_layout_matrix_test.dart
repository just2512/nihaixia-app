import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:nihaisha_app/data/acupoint_repository.dart';
import 'package:nihaisha_app/data/acupuncture_repository.dart';
import 'package:nihaisha_app/data/bencao_lecture_index.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/data/formula_repository.dart';
import 'package:nihaisha_app/data/guansha_data.dart';
import 'package:nihaisha_app/data/guji_data.dart';
import 'package:nihaisha_app/data/herb_repository.dart';
import 'package:nihaisha_app/data/medical_case_data.dart';
import 'package:nihaisha_app/data/saved_chart_repository.dart';
import 'package:nihaisha_app/data/settings_repository.dart';
import 'package:nihaisha_app/data/yijing_data.dart';
import 'package:nihaisha_app/data/zhenjiu_lecture_index.dart';
import 'package:nihaisha_app/data/ziwei_case_data.dart';
import 'package:nihaisha_app/engine/yijing_engine.dart';
import 'package:nihaisha_app/licensing/license_platform.dart';
import 'package:nihaisha_app/licensing/license_verifier.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/bookmark.dart';
import 'package:nihaisha_app/screens/acupoint_detail_screen.dart';
import 'package:nihaisha_app/screens/acupuncture_screen.dart';
import 'package:nihaisha_app/screens/ai_model_settings_screen.dart';
import 'package:nihaisha_app/screens/assistant_history_screen.dart';
import 'package:nihaisha_app/screens/bazi_paipan_screen.dart';
import 'package:nihaisha_app/screens/bencao_library_screen.dart';
import 'package:nihaisha_app/screens/bookmarks_screen.dart';
import 'package:nihaisha_app/screens/chenggu_bone_screen.dart';
import 'package:nihaisha_app/screens/critical_illness_list_screen.dart';
import 'package:nihaisha_app/screens/daily_almanac_screen.dart';
import 'package:nihaisha_app/screens/diagnosis_history_screen.dart';
import 'package:nihaisha_app/screens/dosage_converter_screen.dart';
import 'package:nihaisha_app/screens/dream_screen.dart';
import 'package:nihaisha_app/screens/festival_lookup_screen.dart';
import 'package:nihaisha_app/screens/formula_detail_screen.dart';
import 'package:nihaisha_app/screens/guansha_screen.dart';
import 'package:nihaisha_app/screens/guji_library_screen.dart';
import 'package:nihaisha_app/screens/herb_detail_screen.dart';
import 'package:nihaisha_app/screens/herb_related_screens.dart';
import 'package:nihaisha_app/screens/home_screen.dart';
import 'package:nihaisha_app/screens/huangdi_siji_screen.dart';
import 'package:nihaisha_app/screens/knowledge_screen.dart';
import 'package:nihaisha_app/screens/markdown_doc_screen.dart';
import 'package:nihaisha_app/screens/medical_case_detail_screen.dart';
import 'package:nihaisha_app/screens/medical_case_insights_screen.dart';
import 'package:nihaisha_app/screens/medical_case_library_screen.dart';
import 'package:nihaisha_app/screens/meihua_screen.dart';
import 'package:nihaisha_app/screens/meridian_detail_screen.dart';
import 'package:nihaisha_app/screens/minggua_calculator_screen.dart';
import 'package:nihaisha_app/screens/minggua_library_screen.dart';
import 'package:nihaisha_app/screens/neijing_entries_screen.dart';
import 'package:nihaisha_app/screens/neijing_knowledge_screen.dart';
import 'package:nihaisha_app/screens/neijing_search_screen.dart';
import 'package:nihaisha_app/screens/sanshan_lingqian_screen.dart';
import 'package:nihaisha_app/screens/saved_charts_screen.dart';
import 'package:nihaisha_app/screens/settings_screen.dart';
import 'package:nihaisha_app/screens/shanghan_jingui_screen.dart';
import 'package:nihaisha_app/screens/shousheng_debt_screen.dart';
import 'package:nihaisha_app/screens/solar_term_section_screen.dart';
import 'package:nihaisha_app/screens/symptom_check_screen.dart';
import 'package:nihaisha_app/screens/tools_screen.dart';
import 'package:nihaisha_app/screens/xiaoliuren_screen.dart';
import 'package:nihaisha_app/screens/yijing_detail_screen.dart';
import 'package:nihaisha_app/screens/yijing_result_screen.dart';
import 'package:nihaisha_app/screens/yijing_screen.dart';
import 'package:nihaisha_app/screens/yunqi_screen.dart';
import 'package:nihaisha_app/screens/yuxiaji_omen_screen.dart';
import 'package:nihaisha_app/screens/zhenjiu_library_screen.dart';
import 'package:nihaisha_app/screens/ziwei_cases_list_screen.dart';
import 'package:nihaisha_app/screens/ziwei_chart_screen.dart';
import 'package:nihaisha_app/screens/ziwei_doc_screen.dart';
import 'package:nihaisha_app/screens/ziwei_reference_screen.dart';
import 'package:nihaisha_app/screens/ziwuliuzhu_screen.dart';
import 'package:nihaisha_app/services/entitlement_service.dart';
import 'package:nihaisha_app/theme/app_colors.dart';

var _databaseSequence = 0;
late List<MedicalCase> _medicalCases;

String _gujiFixtureFor(GujiBook book) {
  final buffer = StringBuffer('《${book.title}》测试前言\n');
  for (var index = 0; index < 6; index++) {
    final serial = (index + 1).toString().padLeft(3, '0');
    buffer
      ..writeln('====')
      ..writeln('第$serial章')
      ..writeln('====')
      ..writeln(
        '章节$serial：${book.id} 原文内容，用于检索、显示和布局回归。'
        '太阳病，脉浮，头项强痛而恶寒。桂枝汤主之。',
      );
  }
  return buffer.toString();
}

class _GujiTestAssetBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    final books = kGujiBooks.where((book) => book.asset == key);
    if (books.isEmpty) {
      throw FlutterError('Unexpected test asset request: $key');
    }
    final bytes = Uint8List.fromList(utf8.encode(_gujiFixtureFor(books.first)));
    return ByteData.sublistView(bytes);
  }
}

class _Scenario {
  const _Scenario(
    this.label, {
    required this.size,
    this.scale = 1.0,
    this.brightness = Brightness.dark,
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
  AssetBundle? bundle,
}) {
  final tokens = brightness == Brightness.dark ? AppColors.dark : AppColors.light;
  return MaterialApp(
    key: UniqueKey(),
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: AppColors.colorSchemeFor(brightness),
      extensions: [tokens],
      cardTheme: const CardThemeData(elevation: 0),
    ),
    builder: (context, child) {
      Widget scoped = MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
        ),
        child: child!,
      );
      if (bundle != null) {
        scoped = DefaultAssetBundle(bundle: bundle, child: scoped);
      }
      return scoped;
    },
    home: home,
  );
}

Future<void> _pumpScene(
  WidgetTester tester,
  _Scenario scenario,
  Widget home, {
  AssetBundle? bundle,
}) async {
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
    _app(
      home,
      brightness: scenario.brightness,
      scale: scenario.scale,
      bundle: bundle,
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _waitForAsync(WidgetTester tester, int milliseconds) async {
  await tester.runAsync(
    () => Future<void>.delayed(Duration(milliseconds: milliseconds)),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
}

Future<void> _dragPage(
  WidgetTester tester, {
  int steps = 8,
  double dy = -320,
}) async {
  for (var page = 0; page < steps; page++) {
    final scrollables = find.byType(Scrollable);
    if (scrollables.evaluate().isEmpty) return;
    await tester.drag(scrollables.first, Offset(0, dy), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 160));
    expect(tester.takeException(), isNull, reason: 'scroll $page');
  }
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

const _narrow200 = _Scenario(
  '320x640 200% dark',
  size: Size(320, 640),
  scale: 2.0,
);
const _narrow130 = _Scenario(
  '320x640 130% light',
  size: Size(320, 640),
  scale: 1.3,
  brightness: Brightness.light,
);
const _narrowShort200 = _Scenario(
  '320x568 200% dark',
  size: Size(320, 568),
  scale: 2.0,
);
const _narrowShortIme200 = _Scenario(
  '320x568 200% dark IME280',
  size: Size(320, 568),
  scale: 2.0,
  bottomInset: 280,
);
const _landscape200 = _Scenario(
  '890x402 200% dark status24 nav24',
  size: Size(890, 402),
  scale: 2.0,
  topPadding: 24,
  bottomPadding: 24,
);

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
    await BenCaoLectureIndex.load();
    await SettingsRepository.instance.load();
    _medicalCases = await getAllMedicalCases();
    PackageInfo.setMockInitialValues(
      appName: '研纪',
      packageName: 'com.just2512.nihaisha',
      version: '2.0.0',
      buildNumber: '8054',
      buildSignature: '',
      installerStore: '',
    );
  });

  setUp(() async {
    DatabaseHelper.configureTestDatabase(
      'r22_experience_${DateTime.now().microsecondsSinceEpoch}_${_databaseSequence++}.db',
      factory: databaseFactoryFfi,
    );
    await DatabaseHelper.instance.database;
    await SettingsRepository.instance.setHideSolarTermCard(false);
    await SettingsRepository.instance.setAiEnabled(true);
    await SettingsRepository.instance.setCloudDisclosureAcknowledged(false);
  });

  tearDown(() async {
    await DatabaseHelper.closeTestDatabase();
  });

  Widget settingsApp() {
    final entitlement = _FixedEntitlementService(
      EntitlementSnapshot(status: EntitlementServiceStatus.active, aiAccess: true),
    );
    return EntitlementServiceScope(
      service: entitlement,
      child: SettingsScreen(
        aiModelSettingsAsyncExecutor: <T>(operation) async =>
            <Object>[<Object>[]] as T,
      ),
    );
  }

  group('320dp 窄屏全页面巡检（200% 暗色，含深滚动）', () {
    final cast = YiJingEngine.castByNumbers(3, 7);
    final gujiBook = kGujiBooks.first;
    final pages = <String, ({Widget Function() build, int settleMs})>{
      '设置': (build: settingsApp, settleMs: 0),
      'AI模型设置': (
        build: () => AiModelSettingsScreen(
          runtimeScope: AiRuntimeKind.local,
          asyncExecutor: <T>(operation) async =>
              <Object>[<Object>[], <Object>[]] as T,
        ),
        settleMs: 0,
      ),
      '工具': (build: () => const ToolsScreen(), settleMs: 0),
      '知识库': (build: () => const KnowledgeScreen(), settleMs: 0),
      '收藏': (build: () => const BookmarksScreen(), settleMs: 0),
      '首页': (
        build: () => HomeScreen(
          testScreens: [
            const Scaffold(body: Center(child: Text('AI'))),
            const ToolsScreen(),
            const KnowledgeScreen(resizeToAvoidBottomInset: false),
            const BookmarksScreen(),
            settingsApp(),
          ],
        ),
        settleMs: 0,
      ),
      '命卦计算器': (build: () => const MingGuaCalculatorScreen(), settleMs: 0),
      '命卦库': (build: () => const MingGuaLibraryScreen(), settleMs: 0),
      '古籍库': (build: () => const GujiLibraryScreen(), settleMs: 0),
      '古籍章节': (build: () => GujiBookScreen(book: gujiBook), settleMs: 350),
      '伤寒金匮': (build: () => const ShangHanJinguiScreen(), settleMs: 0),
      '本草库': (build: () => const BenCaoLibraryScreen(), settleMs: 0),
      '针灸库': (build: () => const ZhenjiuLibraryScreen(), settleMs: 0),
      '重症列表': (build: () => const CriticalIllnessListScreen(), settleMs: 0),
      '医案库': (build: () => const MedicalCaseLibraryScreen(), settleMs: 600),
      '医案洞察': (
        build: () => MedicalCaseInsightsScreen(all: _medicalCases),
        settleMs: 600,
      ),
      '医案详情': (
        build: () => MedicalCaseDetailScreen(
          c: _medicalCases.first,
          allCases: _medicalCases,
        ),
        settleMs: 150,
      ),
      '症状自查': (build: () => const SymptomCheckScreen(), settleMs: 0),
      '已存命盘': (build: () => const SavedChartsScreen(), settleMs: 0),
      '时辰开穴': (build: () => const ZiWuLiuZhuScreen(), settleMs: 0),
      '五运六气': (build: () => const YunQiScreen(), settleMs: 0),
      '八字排盘': (build: () => const BaZiPaipanScreen(), settleMs: 0),
      '紫微排盘': (
        build: () => ZiweiChartScreen(initialSolar: DateTime(2000, 8, 16, 10)),
        settleMs: 300,
      ),
      '紫微案例': (build: () => const ZiweiCasesListScreen(), settleMs: 0),
      '紫微参考': (build: () => const ZiweiReferenceScreen(), settleMs: 0),
      '紫微文档': (
        build: () => ZiweiDocScreen(
          entry: kZiweiCases.first,
          loadDocument: (_) async =>
              '## 紫微斗数\n\n${'紫微星系与十二宫位说明。' * 12}',
        ),
        settleMs: 150,
      ),
      '黄历': (build: () => const DailyAlmanacScreen(), settleMs: 0),
      '雨侠记': (build: () => const YuxiajiOmenScreen(), settleMs: 0),
      '解梦': (build: () => const DreamScreen(), settleMs: 0),
      '关煞': (build: () => const GuanshaScreen(), settleMs: 0),
      '称骨': (build: () => const ChengguBoneScreen(), settleMs: 0),
      '受生债': (build: () => const ShoushengDebtScreen(), settleMs: 0),
      '黄帝四季': (build: () => const HuangdiSijiScreen(), settleMs: 0),
      '三山灵签': (build: () => const SanshanLingqianScreen(), settleMs: 0),
      '小六壬': (build: () => const XiaoliurenScreen(), settleMs: 0),
      '梅花易数': (build: () => const MeihuaScreen(), settleMs: 0),
      '易经': (build: () => const YiJingScreen(), settleMs: 0),
      '易经结果': (
        build: () => YiJingResultScreen(
          cast: cast,
          executionArguments: const {
            'method': 'number',
            'first': '3',
            'second': '7',
          },
        ),
        settleMs: 100,
      ),
      '卦详情': (
        build: () => YiJingHexagramDetailScreen(hex: kHexagrams[0]),
        settleMs: 100,
      ),
      '节气养生': (build: () => const SolarTermSectionScreen(), settleMs: 0),
      '节日查询': (build: () => const FestivalLookupScreen(), settleMs: 0),
      '剂量换算': (build: () => const DosageConverterScreen(), settleMs: 0),
      '针灸': (
        build: () => const Scaffold(body: AcupunctureScreen()),
        settleMs: 0,
      ),
      '本草详情': (
        build: () => HerbDetailScreen(herb: HerbRepository.getAll().first),
        settleMs: 150,
      ),
      '穴位详情': (
        build: () =>
            AcupointDetailScreen(acupoint: AcupointRepository.getAll().first),
        settleMs: 150,
      ),
      '药材相关医案': (
        build: () => HerbRelatedCasesScreen(herb: HerbRepository.getAll().first),
        settleMs: 150,
      ),
      '药材相关重症': (
        build: () =>
            HerbRelatedCriticalScreen(herb: HerbRepository.getAll().first),
        settleMs: 0,
      ),
      '药材相关方剂': (
        build: () =>
            HerbRelatedFormulasScreen(herb: HerbRepository.getAll().first),
        settleMs: 0,
      ),
      '方剂详情': (
        build: () =>
            FormulaDetailScreen(formula: FormulaRepository.getAll().first),
        settleMs: 150,
      ),
      '六经详情': (
        build: () => const MeridianDetailScreen(meridian: '太阳'),
        settleMs: 0,
      ),
      '内经速查': (build: () => const NeijingKnowledgeScreen(), settleMs: 0),
      '内经条目': (build: () => const NeijingEntriesScreen(), settleMs: 0),
      '内经搜索': (build: () => const NeijingSearchScreen(), settleMs: 0),
      '通用阅读': (
        build: () => const MarkdownDocScreen(
          title: '测试阅读页',
          content: '# 标题\n\n正文内容，用于布局回归测试。\n\n## 第二节\n\n'
              '这是较长的正文段落，用来检查大字号下的换行与滚动是否正常。'
              '太阳病，脉浮，头项强痛而恶寒。桂枝汤主之。',
          linkFormulas: true,
        ),
        settleMs: 0,
      ),
      '历史对话': (
        build: () => AssistantHistoryScreen(
          loadConversations: () async => [
            {
              'id': 1,
              'title': '历史对话标题',
              'mode': 'consultation',
              'created_at': '2026-12-31T08:00:00.000',
              'updated_at': '2026-12-31T08:10:00.000',
              'last_message_preview': '预览',
            },
          ],
          deleteConversations: (_) async {},
        ),
        settleMs: 0,
      ),
      '诊断历史': (build: () => const DiagnosisHistoryScreen(), settleMs: 0),
    };

    for (final scenario in const [_narrow200, _narrow130, _narrowShort200]) {
      for (final entry in pages.entries) {
        testWidgets('${entry.key} 无溢出：${scenario.label}', (tester) async {
          addTearDown(tester.view.reset);
          await _pumpScene(
            tester,
            scenario,
            entry.value.build(),
            bundle: _GujiTestAssetBundle(),
          );
          if (entry.value.settleMs > 0) {
            await _waitForAsync(tester, entry.value.settleMs);
          }
          expect(tester.takeException(), isNull,
              reason: '${entry.key} 初始 ${scenario.label}');
          for (var page = 0; page < 8; page++) {
            final scrollables = find.byType(Scrollable);
            if (scrollables.evaluate().isEmpty) break;
            await tester.drag(scrollables.first, const Offset(0, -320),
                warnIfMissed: false);
            await tester.pump(const Duration(milliseconds: 160));
            expect(
              tester.takeException(),
              isNull,
              reason: '${entry.key} scroll $page ${scenario.label}',
            );
          }
          if (entry.key == 'AI模型设置') {
            // 解除测试环境无原生通道时的状态读取超时计时器。
            await tester.pump(const Duration(seconds: 9));
          }
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
        });
      }
    }
  });

  group('320dp 真缺陷回归：标题行/说明区/动爻行', () {
    testWidgets('易经结果动爻行 320dp 200% 自然换行不横向溢出', (tester) async {
      addTearDown(tester.view.reset);
      final cast = YiJingEngine.castByNumbers(3, 7);
      await _pumpScene(
        tester,
        _narrow200,
        YiJingResultScreen(
          cast: cast,
          executionArguments: const {
            'method': 'number',
            'first': '3',
            'second': '7',
          },
        ),
      );
      await _waitForAsync(tester, 100);
      expect(tester.takeException(), isNull, reason: '动爻卡初始');
      final movingTitle = find.text(cast.movingTitles.join('、'));
      for (var i = 0; i < 12 && movingTitle.evaluate().isEmpty; i++) {
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -260),
            warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 150));
        expect(tester.takeException(), isNull, reason: '动爻行 scroll $i');
      }
      expect(movingTitle, findsOneWidget);
      await tester.ensureVisible(movingTitle);
      await tester.pump(const Duration(milliseconds: 150));
      expect(tester.takeException(), isNull, reason: '动爻标题行');
      await _dragPage(tester, steps: 6);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('紫微排盘 320dp 200%：盘面保持可读宽度横向滚动且整屏无溢出', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      await _pumpScene(
        tester,
        _narrow200,
        ZiweiChartScreen(initialSolar: DateTime(2000, 8, 16, 10)),
      );
      await _waitForAsync(tester, 300);
      final pageScroll = find.byKey(const ValueKey('ziwei-chart-page-scroll'));
      final hscroll = find.byKey(const ValueKey('ziwei-inline-plate-hscroll'));
      for (var i = 0; i < 12 && hscroll.evaluate().isEmpty; i++) {
        await tester.drag(pageScroll, const Offset(0, -320),
            warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 160));
        expect(tester.takeException(), isNull, reason: '紫微盘面 scroll $i');
      }
      expect(hscroll, findsOneWidget, reason: '窄屏盘面应保持可读宽度并可横向滚动');
      final plate = find.byKey(const ValueKey('ziwei-chart-plate-width'));
      expect(plate, findsOneWidget);
      expect(tester.getSize(plate).width, greaterThanOrEqualTo(420));
      await tester.ensureVisible(find.byKey(const ValueKey('ziwei-palace-cell-0')));
      await tester.pump(const Duration(milliseconds: 150));
      expect(tester.takeException(), isNull, reason: '紫微盘面宫格');
      await tester.drag(hscroll, const Offset(-160, 0), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 150));
      expect(tester.takeException(), isNull, reason: '紫微盘面横向滚动');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('五运六气 320dp 200%：说明卡标题换行、三图切换与客主加临全页无溢出', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      await _pumpScene(tester, _narrow200, const YunQiScreen());
      expect(tester.takeException(), isNull, reason: '五运六气初始');
      final pageScroll = find.byKey(const ValueKey('yunqi-page-scroll'));
      final firstChartTab = find.text('运气五行图');
      for (var i = 0; i < 12 && firstChartTab.evaluate().isEmpty; i++) {
        await tester.drag(pageScroll, const Offset(0, -320),
            warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 140));
        expect(tester.takeException(), isNull, reason: '五运六气图表 scroll $i');
      }
      expect(firstChartTab, findsOneWidget);
      for (final tab in const ['五运图', '六气图', '运气五行图']) {
        final tabFinder = find.text(tab);
        await tester.ensureVisible(tabFinder);
        await tester.pump(const Duration(milliseconds: 150));
        await tester.tap(tabFinder);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(tester.takeException(), isNull, reason: '图表 tab $tab');
      }
      final daLun = find.text('《内经》大论原文');
      for (var i = 0; i < 16 && daLun.evaluate().isEmpty; i++) {
        await tester.drag(pageScroll, const Offset(0, -320),
            warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 140));
        expect(tester.takeException(), isNull, reason: '五运六气 scroll $i');
      }
      expect(daLun, findsOneWidget);
      await tester.ensureVisible(daLun);
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull, reason: '《内经》大论原文卡');
      final jiaLin = find.text('客主加临（顺逆）');
      final scrollable = find
          .descendant(of: pageScroll, matching: find.byType(Scrollable))
          .first;
      final scrollState = tester.state<ScrollableState>(scrollable);
      for (var i = 0; i < 80; i++) {
        scrollState.position.jumpTo(scrollState.position.maxScrollExtent);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        expect(tester.takeException(), isNull, reason: '五运六气底部 $i');
        if ((scrollState.position.pixels - scrollState.position.maxScrollExtent)
                .abs() <
            0.5) {
          break;
        }
      }
      expect(jiaLin, findsOneWidget);
      await tester.ensureVisible(jiaLin);
      await tester.pump(const Duration(milliseconds: 150));
      expect(tester.takeException(), isNull, reason: '客主加临卡');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('时辰开穴四 Tab 320dp 200%：结果卡标题换行且全页滚动无溢出', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      await _pumpScene(tester, _narrow200, const ZiWuLiuZhuScreen());
      expect(tester.takeException(), isNull, reason: '时辰开穴初始');
      for (final tab in const ['纳子法', '纳甲法', '灵龟八法', '飞腾八法']) {
        final tabFinder = find.text(tab);
        await tester.ensureVisible(tabFinder);
        await tester.pump(const Duration(milliseconds: 150));
        await tester.tap(tabFinder);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(tester.takeException(), isNull, reason: '$tab 初始');
        await _dragPage(tester, steps: 8, dy: -300);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('解梦 320x568 200% + 键盘：顶部说明/搜索/分类区可滚动且无纵向溢出', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      await _pumpScene(tester, _narrowShortIme200, const DreamScreen());
      expect(tester.takeException(), isNull, reason: '解梦键盘初始');
      final header = find.byKey(const ValueKey('dream-header-scroll'));
      expect(header, findsOneWidget);
      await tester.drag(header, const Offset(0, -120));
      await tester.pump(const Duration(milliseconds: 150));
      expect(tester.takeException(), isNull, reason: '解梦顶部区滚动');
      final results = find.byKey(const ValueKey('dream-results-list'));
      expect(results, findsOneWidget);
      await tester.drag(results, const Offset(0, -300), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 150));
      expect(tester.takeException(), isNull, reason: '解梦结果区滚动');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('解梦记梦弹层 320x568 200% + 键盘无溢出', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(tester, _narrowShortIme200, const DreamScreen());
      await tester.tap(find.byTooltip('记梦'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('保存'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '记梦弹层初始');
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -160),
          warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 150));
      expect(tester.takeException(), isNull, reason: '记梦弹层滚动');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('关煞 320x568 200% + 键盘：说明条可滚动、百科与详情弹层无溢出', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      await _pumpScene(tester, _narrowShortIme200, const GuanshaScreen());
      expect(tester.takeException(), isNull, reason: '关煞键盘初始');
      final disclaimer = find.byKey(const ValueKey('guansha-disclaimer-scroll'));
      expect(disclaimer, findsOneWidget);
      await tester.tap(find.text('百科'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(tester.takeException(), isNull, reason: '关煞百科 tab');
      final first = searchGuansha('').first;
      final entry = find.text(first.name);
      for (var i = 0; i < 20 && entry.evaluate().isEmpty; i++) {
        await tester.drag(find.byType(Scrollable).last, const Offset(0, -180),
            warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 120));
        expect(tester.takeException(), isNull, reason: '关煞百科 scroll $i');
      }
      await tester.ensureVisible(entry.first);
      await tester.pump(const Duration(milliseconds: 150));
      await tester.tap(entry.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('查法'), findsWidgets);
      expect(tester.takeException(), isNull, reason: '关煞详情弹层');
      for (var i = 0; i < 4; i++) {
        final scrollables = find.byType(Scrollable);
        if (scrollables.evaluate().isEmpty) break;
        await tester.drag(scrollables.last, const Offset(0, -220),
            warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 150));
        expect(tester.takeException(), isNull, reason: '关煞详情滚动 $i');
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('诊断历史在数据库返回前离开页面不会 setState after dispose', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      await _pumpScene(tester, _narrow200, const DiagnosisHistoryScreen());
      // 数据库查询尚未完成即退出页面，随后等待异步结果返回。
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 150)),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: '诊断历史快速退出');
    });
  });

  group('320dp 交互弹层核验（无需修复，锁定现状）', () {
    for (final s in const [_narrow200, _landscape200]) {
      testWidgets('已存命盘选择排盘弹层无溢出：${s.label}', (tester) async {
        addTearDown(tester.view.reset);
        await tester.runAsync(() async {
          await SavedChartRepository.insert(
            SavedChart(
              name: '一个用于测试超长换行和大量文字布局的命盘名称',
              isMale: true,
              solarIso: '2000-08-16T10:00:00.000',
              lng: 116.4,
              lat: 39.9,
              cityName: '北京',
              createdAt: 1767196800000,
            ),
          );
        });
        await _pumpScene(tester, s, const SavedChartsScreen());
        await _waitForAsync(tester, 150);
        final title = find.textContaining('一个用于测试');
        expect(title, findsOneWidget);
        await tester.ensureVisible(title);
        await tester.pump(const Duration(milliseconds: 150));
        await tester.tap(title);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('紫微斗数排盘'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
    }

    testWidgets('雨侠记记录弹层 320dp 200% + 键盘无溢出', (tester) async {
      addTearDown(tester.view.reset);
      await _pumpScene(
        tester,
        const _Scenario(
          '320x640 200% dark IME280',
          size: Size(320, 640),
          scale: 2.0,
          bottomInset: 280,
        ),
        const YuxiajiOmenScreen(),
      );
      await tester.tap(find.byTooltip('记录身体征兆'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('保存'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('收藏长标题内容弹窗 320dp 200% 可滚动无溢出', (tester) async {
      addTearDown(tester.view.reset);
      await tester.runAsync(() async {
        await DatabaseHelper.instance.insertFolder(
          '一个用于测试超长换行和大量文字布局的收藏文件夹名称',
        );
        await DatabaseHelper.instance.insertBookmark(
          Bookmark(
            title: '一条用于验证大字号下收藏标题自然换行与弹层布局的超长收藏标题',
            content: '收藏正文内容，用于验证在 200% 字体和窄屏时是否正常滚动。' * 25,
            category: '方剂',
            source: '桂枝汤',
            createdAt: DateTime(2026, 12, 31),
          ),
        );
      });
      await _pumpScene(tester, _narrow200, const BookmarksScreen());
      for (var i = 0; i < 30 && find.byType(ListTile).evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
      }
      final item = find.text('一条用于验证大字号下收藏标题自然换行与弹层布局的超长收藏标题');
      expect(item, findsWidgets);
      await tester.ensureVisible(item.first);
      await tester.pump(const Duration(milliseconds: 150));
      await tester.tap(item.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('关闭'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('黄历日期选择器 320dp 200% 与横屏 200% 无溢出', (tester) async {
      for (final s in const [_narrow200, _landscape200]) {
        addTearDown(tester.view.reset);
        await _pumpScene(tester, s, const DailyAlmanacScreen());
        await _waitForAsync(tester, 300);
        await tester.tap(find.byTooltip('选择日期'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.takeException(), isNull, reason: '日期选择器 ${s.label}');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    });
  });
}
