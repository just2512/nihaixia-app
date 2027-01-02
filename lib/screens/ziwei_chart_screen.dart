import 'dart:async';
import '../services/ai_tool_result_snapshot.dart';
import 'package:flutter/material.dart';
import '../utils/fold_aware_routes.dart';
import '../widgets/adaptive_master_detail.dart';
import '../widgets/state_view.dart';
import 'package:ziwei_core/ziwei_core.dart';
import 'package:nihaisha_app/services/ziwei_engine.dart';
import 'package:nihaisha_app/services/assistant_chart_result_formatter.dart';
import 'package:nihaisha_app/services/ziwei_interpretation.dart';
import 'package:nihaisha_app/services/city_location_service.dart';
import 'ziwei_reference_screen.dart';
import 'ziwei_doc_screen.dart';
import '../utils/chart_export.dart';
import 'ziwei_cases_list_screen.dart';
import '../data/ziwei_case_data.dart';
import '../data/saved_chart_repository.dart';
import '../data/settings_repository.dart';
import '../theme/app_colors.dart';
import '../utils/ziwei_plate_layout.dart';
import '../models/ai_context_ref.dart';
import '../models/assistant_tool_result.dart';
import '../services/ai_context_resolver.dart';
import '../services/context_resolution_gateway.dart';
import 'assistant_tool_router.dart';
import '../services/ai_context_prompt_builder.dart';
import '../widgets/contextual_ai_sheet.dart';
import '../widgets/scrollable_dialog_frame.dart';

/// 紫微斗数排盘界面。
///
/// 输入公历生辰 + 时辰 + 性别，调用 [calculateZiweiChart] 计算并可视化命盘。
/// 结果属「民俗文化参考」，非医疗诊断。
///
/// [initialSolar] 等参数为可选回填（命盘库回看时传入）：命盘库保存的是生辰与
/// 地点，进入本页后自动重排，不持久化整盘，确保数据准确且可随引擎升级而刷新。
class ZiweiChartScreen extends StatefulWidget {
  /// 从统一助手打开时，允许把命盘摘要返回对话。
  final bool returnResultOnComplete;

  final DateTime? initialSolar;
  final bool? initialGender;
  final String? initialCityName;
  final double? initialLng;
  final double? initialLat;

  const ZiweiChartScreen({
    super.key,
    this.returnResultOnComplete = false,
    this.initialSolar,
    this.initialGender,
    this.initialCityName,
    this.initialLng,
    this.initialLat,
  });

  @override
  State<ZiweiChartScreen> createState() => _ZiweiChartScreenState();
}

class _ZiweiChartScreenState extends State<ZiweiChartScreen> {
  // 时辰表（名称, 代表小时, 时段）
  static const _shiChen = [
    ('子时', 0, '23:00–01:00'),
    ('丑时', 2, '01:00–03:00'),
    ('寅时', 4, '03:00–05:00'),
    ('卯时', 6, '05:00–07:00'),
    ('辰时', 8, '07:00–09:00'),
    ('巳时', 10, '09:00–11:00'),
    ('午时', 12, '11:00–13:00'),
    ('未时', 14, '13:00–15:00'),
    ('申时', 16, '15:00–17:00'),
    ('酉时', 18, '17:00–19:00'),
    ('戌时', 20, '19:00–21:00'),
    ('亥时', 22, '21:00–23:00'),
  ];

  int _year = 2000;
  int _month = 8;
  int _day = 16;
  int _birthHour = 10; // 实际出生钟表小时 0-23（默认 10 时 ≈ 巳时）
  int _birthMinute = 0; // 实际出生分钟 0-59
  /// 由实际小时推导的时辰索引（23:00–23:59 归「子时」；是否将公历日期滚动到次日
  /// 由 resolveBirthSolar 的 enabled 开关决定，这里只负责时辰归类）。
  int get _shiChenIndex => _shiChenIndexForHour(_birthHour);
  bool _isMale = true;

  // ---- 流年盘状态 ----
  FlowYearMark? _flowMark; // 当前选中的流年（null = 不显示流年叠加）
  int? _flowYear; // 选中的流年年份
  // ---- 流月/流日盘状态 ----
  DateTime? _flowDate; // 触发流月/流日的公历日期（null = 不显示）
  FlowMonthMark? _flowMonthMark;
  FlowDayMark? _flowDayMark;
  bool _useTrueSolarTime = true; // 真太阳时校准（专业排盘默认开启）
  bool _distinguishZiShi = false; // 区分早晚子时：默认关闭（子时归自然日）
  bool _fireEarthSame = true; // 长生十二神起长生口径：默认火土同宫（现代子平主流）
  bool _showAllHealth = false; // 健康提醒：展开终身（出生→百岁）vs 默认未来30年
  bool _showPlateFullscreen = false; // 展开内屏时以视口高度缩放盘面，整屏查看十二宫
  final _longitudeCtrl = TextEditingController(); // 出生地经度（东经，留空用默认 120°）
  final ScrollController _pageScrollController = ScrollController();
  CityLocation? _selectedCity; // 选中的出生城市（真太阳时定位，优先于手动经度）

  @override
  void initState() {
    super.initState();
    // 同步共享排盘设置（与设置页双向一致）
    _useTrueSolarTime = SettingsRepository.instance.useTrueSolarTime;
    _distinguishZiShi = SettingsRepository.instance.distinguishZiShiEnabled;
    _fireEarthSame = SettingsRepository.instance.fireEarthSame;
    // 预加载中文城市经纬度数据（真太阳时地点选择，静态缓存、幂等）
    CityLocationService.load();
    // 命盘库回看：回填生辰、性别、地点后自动重排
    if (widget.initialSolar != null) {
      final s = widget.initialSolar!;
      _year = s.year;
      _month = s.month;
      _day = s.day;
      _birthHour = s.hour;
      _birthMinute = s.minute;
      if (widget.initialGender != null) _isMale = widget.initialGender!;
      if (widget.initialLng != null) {
        _longitudeCtrl.text = widget.initialLng!.toStringAsFixed(2);
      }
      // 命盘回看不应被城市名称索引加载阻塞。先按保存的生辰与经度
      // 生成盘面；城市索引加载完成后若能恢复精确坐标，再重算一次。
      _calculate();
      CityLocationService.load().then((cities) {
        if (!mounted || widget.initialCityName == null) return;
        final match = cities
            .where((city) =>
                city.name == widget.initialCityName ||
                city.displayName == widget.initialCityName)
            .firstOrNull;
        if (match == null) return;
        setState(() {
          _selectedCity = match;
          _longitudeCtrl.clear(); // 城市优先于手动经度
        });
        _calculate();
      });
    }
  }

  /// 由实际出生小时（0-23）推导时辰索引。
  /// 时辰时段（标准晚子时口径）：子(23,0) 丑(1,2) 寅(3,4) 卯(5,6) 辰(7,8)
  /// 巳(9,10) 午(11,12) 未(13,14) 申(15,16) 酉(17,18) 戌(19,20) 亥(21,22)。
  /// 注：23 点（晚子时）归「子时」，但公历日期是否滚动到次日由
  /// [resolveBirthSolar] 决定，这里只负责时辰归类。
  int _shiChenIndexForHour(int hour) {
    final h = hour.clamp(0, 23);
    return ((h + 1) ~/ 2) % 12;
  }

  @override
  void dispose() {
    _pageScrollController.dispose();
    _longitudeCtrl.dispose();
    super.dispose();
  }

  /// 打开中文城市搜索弹窗，返回选中的城市（取消返回 null）。
  /// 弹窗内可切「国内 / 国外」，两套数据分开加载、分开搜索（默认国内）。
  Future<CityLocation?> _openCityPicker() async {
    final domestic = await CityLocationService.load(PlaceScope.domestic);
    return _buildCityDialog(domestic);
  }

  /// 同步构建城市搜索弹窗（无 await gap，安全使用 context）。
  /// 国外数据懒加载：打开时只解析国内，切到「国外」才加载 world 列表。
  Future<CityLocation?> _buildCityDialog(List<CityLocation> domestic) {
    return showFoldAwareDialog<CityLocation>(
      context: context,
      builder: (_) => _CitySearchDialog(domestic: domestic),
    );
  }

  /// 某年某月的天数（闰年 2 月 29 天）。
  int _daysInMonth(int year, int month) {
    if (month < 1 || month > 12) return 31;
    if (month == 2) {
      final isLeap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;
      return isLeap ? 29 : 28;
    }
    return (month == 4 || month == 6 || month == 9 || month == 11) ? 30 : 31;
  }

  /// 年月变化后，把超出当月天数的日期钳制为当月最大日（避免非法日期静默错算）。
  void _clampDay() {
    final maxDay = _daysInMonth(_year, _month);
    if (_day > maxDay) _day = maxDay;
  }

  ZiweiChart? _chart;
  DateTime? _calculatedSolar;
  bool? _calculatedUseTrueSolarTime;
  bool? _calculatedDistinguishZiShi;
  String? _calculatedLocationDescription;
  double? _calculatedLongitude;
  double? _calculatedLatitude;
  bool _calculating = false;
  String? _error;

  void _calculate() {
    // 校验经度输入（可选）
    double? lng;
    final lngText = _longitudeCtrl.text.trim();
    if (lngText.isNotEmpty) {
      final v = double.tryParse(lngText);
      if (v == null || v < -180 || v > 180) {
        setState(() {
          _error = '经度格式不正确（范围 -180 ~ 180，如 120 或 116.41）';
          _chart = null;
          _calculatedSolar = null;
          _calculatedUseTrueSolarTime = null;
          _calculatedDistinguishZiShi = null;
          _calculatedLocationDescription = null;
          _calculatedLongitude = null;
          _calculatedLatitude = null;
        });
        return;
      }
      lng = v;
    }
    setState(() {
      _calculating = true;
      _error = null;
      _flowMark = null;
      _flowYear = null;
      _flowDate = null;
      _flowMonthMark = null;
      _flowDayMark = null;
    });
    // 用 microtask 让 loading 先渲染
    Future.microtask(() {
      try {
        // 区分早晚子时：直接传原始公历生辰（含 23 点），由引擎按 ratHourMode 校正，
        // 不再在此预滚动日期（避免与引擎口径重复）。
        final solar = DateTime(_year, _month, _day, _birthHour, _birthMinute);
        final useTrueSolarTime = _useTrueSolarTime;
        final distinguishZiShi = _distinguishZiShi;
        final locationDescription = _selectedCity?.displayName ??
            (lngText.isEmpty
                ? '未指定；引擎使用默认地点'
                : '经度：$lngText');
        // Capture the exact coordinates passed to the deterministic engine.
        // Display labels alone are not a sufficient calculation input snapshot.
        final calculationLongitude = _selectedCity?.lng ?? lng ?? 120;
        final calculationLatitude = _selectedCity?.lat ?? 30;
        final chart = calculateZiweiChart(
          solar: solar,
          gender: _isMale ? Gender.male : Gender.female,
          location: Location(calculationLongitude, calculationLatitude),
          useTrueSolarTime: useTrueSolarTime,
          ratHourMode: distinguishZiShi,
        );
        if (mounted) {
          setState(() {
            _chart = chart;
            _calculatedSolar = solar;
            _calculatedUseTrueSolarTime = useTrueSolarTime;
            _calculatedDistinguishZiShi = distinguishZiShi;
            _calculatedLocationDescription = locationDescription;
            _calculatedLongitude = calculationLongitude;
            _calculatedLatitude = calculationLatitude;
            _calculating = false;
          });
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            _error = '排盘失败：$e';
            _calculating = false;
          });
        }
      }
    });
  }

  /// 将当前排盘存入命盘库。弹出名称输入框（默认「命盘 日期 性别」），
  /// 收集生辰/性别/地点后写入 [SavedChartRepository]，并提示已存入。
  Future<void> _saveToLibrary() async {
    if (_chart == null) return;
    // 存入命盘库的生辰为原始公历生辰（含 23 点），回看时由引擎按 ratHourMode 原样重排。
    final solar = DateTime(_year, _month, _day, _birthHour, _birthMinute);
    final genderLabel = _isMale ? '男' : '女';
    final defaultName =
        '命盘 $_year-${_month.toString().padLeft(2, '0')}-${_day.toString().padLeft(2, '0')} $genderLabel';
    final name = await showFoldAwareDialog<String>(
      context: context,
      builder: (_) => _ZiweiSaveNameDialog(defaultName: defaultName),
    );
    if (name == null) return;

    final lngText = _longitudeCtrl.text.trim();
    final saved = SavedChart(
      name: name,
      isMale: _isMale,
      solarIso: solar.toIso8601String(),
      lng: _selectedCity != null ? _selectedCity!.lng : double.tryParse(lngText),
      lat: _selectedCity?.lat,
      cityName: _selectedCity?.displayName,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    await SavedChartRepository.insert(saved);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已存入命盘库')),
      );
    }
  }

  /// 依据所选公历日期，计算流月/流日盘标记（基于已算出的命盘）。
  void _computeFlowMonthDay() {
    if (_chart == null || _flowDate == null) return;
    setState(() {
      _flowMonthMark = calculateFlowMonthMark(_chart!, _flowDate!);
      _flowDayMark = calculateFlowDayMark(_chart!, _flowDate!);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AdaptiveSinglePane(
      child: Scaffold(
      appBar: AppBar(
        title: const Text('紫微斗数排盘'),
        actions: [
          if (MediaQuery.sizeOf(context).width >= 600 &&
              _chart != null &&
              !_calculating)
            IconButton(
              tooltip: _showPlateFullscreen ? '退出整屏命盘' : '整屏查看命盘',
              icon: Icon(
                _showPlateFullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
              ),
              onPressed: () => setState(
                () => _showPlateFullscreen = !_showPlateFullscreen,
              ),
            ),
          if (widget.returnResultOnComplete && _chart != null && !_calculating)
            IconButton(
              tooltip: '返回 AI 助手',
              icon: const Icon(Icons.reply),
              onPressed: _returnAssistantResult,
            ),
          if (_chart != null && !_calculating)
            IconButton(
              tooltip: '存图 / 分享长图',
              icon: const Icon(Icons.image_outlined),
              onPressed: _exportImage,
            ),
          IconButton(
            tooltip: '十四主星 / 十二宫位 / 倪师论命理',
            icon: const Icon(Icons.menu_book_outlined),
            onPressed: () => Navigator.push(
              context,
              FoldAwareMaterialPageRoute(sourceContext: context, builder: (_) => const ZiweiReferenceScreen()),
            ),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          // 双栏断点按内容区宽度计算。700dp 在 Find N2 展开屏经过系统
          // 安全区/外层留白后可能无法触发；640dp 仍能为两张卡片各留约 300dp。
          final isExpanded = constraints.maxWidth >= 640;
          if (_showPlateFullscreen && _chart != null && !_calculating) {
            final textScale = MediaQuery.textScalerOf(context).scale(1);
            final fitWidth = _plateMaxWidthForHeight(
              constraints.maxHeight,
              textScale,
            );
            // 横屏矮窗口或 150%–200% 字号下，按高度硬缩会把宫格压到
            // 每格 40–50dp，宫名/星曜逐字换行后纵向溢出（实测最多 120px）。
            // 这种情况下保持可读盘面宽度并允许整屏纵向滚动，不缩小字体。
            final minReadableWidth = _minReadablePlateWidth(textScale);
            final plateWidth = fitWidth < minReadableWidth
                ? minReadableWidth
                : fitWidth;
            final plateHeight = _plateHeightForWidth(plateWidth, textScale);
            final needsScroll = plateHeight > constraints.maxHeight + 0.5;
            final plate = _buildPlate(
              cs,
              _chart!,
              _flowMark,
              flowMonthMingIndex: _flowMonthMark?.mingIndex,
              flowDayMingIndex: _flowDayMark?.mingIndex,
              widthOverride: plateWidth,
            );
            final needsHorizontalScroll =
                plateWidth > constraints.maxWidth + 0.5;
            final scrollablePlate = needsHorizontalScroll
                ? SingleChildScrollView(
                    key: const ValueKey('ziwei-fullscreen-plate-hscroll'),
                    scrollDirection: Axis.horizontal,
                    child: plate,
                  )
                : plate;
            return SizedBox.expand(
              key: const ValueKey('ziwei-fullscreen-plate-viewport'),
              child: ColoredBox(
                color: cs.surface,
                child: needsScroll
                    ? SingleChildScrollView(
                        key: const ValueKey('ziwei-fullscreen-plate-scroll'),
                        child: Center(child: scrollablePlate),
                      )
                    : Center(child: scrollablePlate),
              ),
            );
          }
          return ListView(
        key: const ValueKey('ziwei-chart-page-scroll'),
        controller: _pageScrollController,
        padding: const EdgeInsets.all(16),
        children: [
          // 民俗参考声明
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
            decoration: BoxDecoration(
              color: cs.tertiaryContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline,
                  size: 18,
                  color: cs.onTertiaryContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '紫微斗数属民俗文化参考，结果不构成任何医疗诊断或健康建议。',
                    style: TextStyle(
                      fontSize: 12,
                      color: cs.onTertiaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (isExpanded && _chart != null && !_calculating)
            Row(
              key: const ValueKey('ziwei-expanded-input-summary'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _buildInputCard(cs)),
                const SizedBox(width: 12),
                Expanded(child: _buildSummaryCard(cs, _chart!)),
              ],
            )
          else
            _buildInputCard(cs),
          const SizedBox(height: 12),
          if (_calculating)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: StateView.loading(),
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_error!, style: TextStyle(color: cs.error)),
            ),
          if (_chart != null && !_calculating) ...[
            if (!isExpanded) _buildSummaryCard(cs, _chart!),
            const SizedBox(height: 12),
            if (_error == null)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _askAiAboutCurrentResult,
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: const Text('问 AI 解读当前排盘'),
                ),
              ),
            if (_error == null) const SizedBox(height: 12),
            // 添加到命盘库（Material 图标，无 emoji）
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _saveToLibrary,
                icon: const Icon(Icons.bookmark_add_outlined),
                label: const Text('添加到命盘库'),
              ),
            ),
            const SizedBox(height: 12),
            _buildCaseReferenceCard(cs, _chart!),
            const SizedBox(height: 12),
            _buildFlowYearBar(cs, _chart!),
            const SizedBox(height: 8),
            _buildFlowMonthDayBar(cs, _chart!),
            const SizedBox(height: 8),
            _buildInlinePlate(cs, _chart!, _flowMark,
                flowMonthMingIndex: _flowMonthMark?.mingIndex,
                flowDayMingIndex: _flowDayMark?.mingIndex),
            const SizedBox(height: 12),
            _buildDecadeList(cs, _chart!),
            _buildInterpretationSection(cs, _chart!),
          ],
        ],
      );
        },
      ),
      ),
    );
  }


  /// 当前字号下宫格使用的宽高比（与 [_buildPlate] 的判定保持一致）。
  double _cellAspectRatioForWidth(double plateWidth, double textScale) {
    if (textScale >= 1.75) {
      return plateWidth < 420 ? 0.36 : 0.46;
    }
    if (textScale >= 1.5) {
      return plateWidth < 420 ? 0.36 : 0.52;
    }
    return 0.72;
  }

  /// 4×4 盘面在给定宽度下的实际高度预算：
  /// Card 外边距 8 + 内边距 16 + 三行主轴间距 12 = 36；四行宫格高度按宽高比换算。
  double _plateHeightForWidth(double plateWidth, double textScale) {
    const frameExtent = 36.0;
    final aspect = _cellAspectRatioForWidth(plateWidth, textScale);
    return (plateWidth - frameExtent) / aspect + frameExtent;
  }

  /// 保证宫格内文字不溢出所需的最小盘面宽度。数值来自 200% 字号实测：
  /// 宽高比 0.72/0.52/0.46/0.36 下需约 340/420/420/420dp 才能容纳宫名与星曜。
  double _minReadablePlateWidth(double textScale) {
    if (textScale >= 1.5) return 420;
    if (textScale > 1.0) return 440;
    return 360;
  }

  /// 将 4×4 盘面按当前可用高度缩放到单屏可见范围。
  /// 高度预算包含 Card 默认外边距、内边距和 GridView 主轴间距。
  double _plateMaxWidthForHeight(double availableHeight, double textScale) {
    const frameExtent = 36.0;
    final safeHeight = availableHeight.isFinite ? availableHeight : 0.0;
    double fitFor(double aspect) =>
        ((safeHeight - frameExtent).clamp(0.0, double.infinity) * aspect) +
        frameExtent;
    final double fitWidth;
    if (textScale >= 1.5) {
      final wide = fitFor(textScale >= 1.75 ? 0.46 : 0.52);
      fitWidth = wide >= 420 ? wide : fitFor(0.36);
    } else {
      fitWidth = fitFor(0.72);
    }
    return fitWidth.clamp(1.0, 640.0).toDouble();
  }

  Map<String, Object?>? _buildCurrentContextSnapshot() {
    final chart = _chart;
    final solar = _calculatedSolar;
    final useTrueSolarTime = _calculatedUseTrueSolarTime;
    final distinguishZiShi = _calculatedDistinguishZiShi;
    final locationDescription = _calculatedLocationDescription;
    final longitude = _calculatedLongitude;
    final latitude = _calculatedLatitude;
    if (chart == null ||
        solar == null ||
        useTrueSolarTime == null ||
        distinguishZiShi == null ||
        locationDescription == null ||
        longitude == null ||
        latitude == null ||
        _calculating ||
        _error != null) {
      return null;
    }

    final structuredBase = buildZiweiStructuredResultForAssistant(
      solar: solar,
      useTrueSolarTime: useTrueSolarTime,
      distinguishZiShi: distinguishZiShi,
      locationDescription: locationDescription,
      longitude: longitude,
      latitude: latitude,
      chart: chart,
      flowYear: _flowMark,
      flowMonth: _flowMonthMark,
      flowDay: _flowDayMark,
    );
    final snapshotId = AiToolResultSnapshot.createStructuredId(
      snapshot: structuredBase,
    );
    return Map<String, Object?>.unmodifiable({
      ...structuredBase,
      'snapshotId': snapshotId,
    });
  }

  Future<void> _askAiAboutCurrentResult() async {
    final snapshot = _buildCurrentContextSnapshot();
    if (snapshot == null) return;
    final snapshotId = snapshot['snapshotId'];
    final ruleVersion = snapshot['ruleVersion'];
    if (snapshotId is! String || ruleVersion is! String) return;
    final contextRef = AiContextRef(
      kind: AiContextKind.toolResult,
      moduleId: 'ziwei',
      anchorId: 'ziwei:result:$snapshotId',
      anchorVersion: snapshotId,
      snapshotId: snapshotId,
      ruleVersion: ruleVersion,
      sourceId: 'local-engine:ziwei-core@0.13.0',
      title: '紫微斗数排盘结果',
    );
    final prompt = AiContextPromptBuilder.buildToolResult(
      ref: contextRef,
      structuredSnapshot: snapshot,
    );
    await _showContextualAssistant(
      contextRef: contextRef,
      initialPrompt: prompt,
      contextualTitle: '紫微斗数排盘结果',
    );
  }

  Future<void> _showContextualAssistant({
    required AiContextRef contextRef,
    required String initialPrompt,
    required String contextualTitle,
  }) async {
    final pageScrollOffset = _pageScrollController.hasClients
        ? _pageScrollController.position.pixels
        : null;
    final sourcePageRoute = ModalRoute.of(context);
    await showContextualAiSheet(
      context: context,
      contextRef: contextRef,
      initialPrompt: initialPrompt,
      initialMode: AssistantMode.metaphysics,
      contextualTitle: contextualTitle,
      contextualExplanationOnly: true,
    );

    // The modal future resolves before its reverse transition necessarily
    // finishes. Wait until the source page and its viewport are stable.
    var stablePageFrames = 0;
    var pagePositionReady = false;
    for (var frame = 0; frame < 60 && mounted; frame++) {
      final routeIsCurrent =
          sourcePageRoute == null || sourcePageRoute.isCurrent;
      final hasScrollMetrics = _pageScrollController.hasClients &&
          _pageScrollController.position.hasContentDimensions;
      if (routeIsCurrent && hasScrollMetrics) {
        stablePageFrames++;
        if (stablePageFrames >= 18) {
          pagePositionReady = true;
          break;
        }
      } else {
        stablePageFrames = 0;
      }
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted ||
        !pagePositionReady ||
        pageScrollOffset == null ||
        !_pageScrollController.hasClients) {
      return;
    }
    final position = _pageScrollController.position;
    if (!position.hasContentDimensions) return;
    final targetOffset = pageScrollOffset
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    if ((position.pixels - targetOffset).abs() > 0.5) {
      _pageScrollController.jumpTo(targetOffset);
    }
  }

  Future<void> _askAiAboutPalaceField(ZiweiPalace requestedPalace) async {
    final snapshot = _buildCurrentContextSnapshot();
    final chart = _chart;
    if (snapshot == null || chart == null) return;

    final palace = chart.palaces
        .where((candidate) => candidate.index == requestedPalace.index)
        .firstOrNull;
    if (palace == null) return;

    final fieldPath = 'palacesByPhysicalBranch.${palace.index}.stars';
    final snapshotId = snapshot['snapshotId'];
    final ruleVersion = snapshot['ruleVersion'];
    if (snapshotId is! String || ruleVersion is! String) return;
    final contextRef = AiContextRef(
      kind: AiContextKind.fieldValue,
      moduleId: 'ziwei',
      anchorId: 'ziwei:result:$snapshotId:field:$fieldPath',
      anchorVersion: snapshotId,
      snapshotId: snapshotId,
      ruleVersion: ruleVersion,
      fieldPath: fieldPath,
      sourceId: AiContextResolver.ziweiSourceId,
      title: '${palace.roleLabel}星曜',
    );
    const gateway = ContextResolutionGateway();
    final resolution = await gateway.resolve(
      reference: contextRef,
      resolver: () => AiContextResolver.resolveZiweiPalaceStars(
        ref: contextRef,
        chart: chart,
        expectedSnapshotId: snapshotId,
        expectedRuleVersion: ruleVersion,
        structuredSnapshot: snapshot,
      ),
      referenceOf: (resolved) => resolved.ref,
    );
    final resolvedField = resolution.value;
    if (!resolution.isResolved || resolvedField == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '本宫星曜上下文解析失败：${resolution.status.name.toUpperCase()}，已取消提问。',
            ),
          ),
        );
      }
      return;
    }

    final prompt = AiContextPromptBuilder.buildToolResultField(
      resolvedField: resolvedField,
    );
    await _showContextualAssistant(
      contextRef: contextRef,
      initialPrompt: prompt,
      contextualTitle: resolvedField.fieldLabel,
    );
  }


  void _returnAssistantResult() {
    final chart = _chart;
    final solar = _calculatedSolar;
    final useTrueSolarTime = _calculatedUseTrueSolarTime;
    final distinguishZiShi = _calculatedDistinguishZiShi;
    final locationDescription = _calculatedLocationDescription;
    final longitude = _calculatedLongitude;
    final latitude = _calculatedLatitude;
    if (chart == null ||
        solar == null ||
        useTrueSolarTime == null ||
        distinguishZiShi == null ||
        locationDescription == null ||
        longitude == null ||
        latitude == null ||
        _calculating ||
        _error != null) {
      return;
    }

    final date = '${solar.year.toString().padLeft(4, '0')}-'
        '${solar.month.toString().padLeft(2, '0')}-'
        '${solar.day.toString().padLeft(2, '0')}';
    final time = '${solar.hour.toString().padLeft(2, '0')}:'
        '${solar.minute.toString().padLeft(2, '0')}';

    Navigator.pop(
      context,
      AssistantToolResult(
        toolId: 'ziwei',
        title: '紫微斗数排盘',
        values: {
          '出生地坐标':
              '东经 ${longitude.toStringAsFixed(4)}，北纬 ${latitude.toStringAsFixed(4)}',
          '完整排盘结果': formatZiweiChartForAssistant(
            solar: solar,
            useTrueSolarTime: useTrueSolarTime,
            distinguishZiShi: distinguishZiShi,
            locationDescription: locationDescription,
            chart: chart,
            flowYear: _flowMark,
            flowMonth: _flowMonthMark,
            flowDay: _flowDayMark,
          ),
        },
        sourceIds: const ['local-engine:ziwei', 'local-data:city-locations'],
        arguments: Map<String, String>.unmodifiable(<String, String>{
          'birth_date': date,
          'birth_time': time,
          'gender': chart.genderLabel == '男' ? 'male' : 'female',
          'birthplace': locationDescription,
        }),
        disclaimer:
            '本结果由 App 本地确定性紫微排盘引擎计算，AI 只负责解释。采用出生地当地钟表时间、App 当前真太阳时与早晚子时设置；不另做历史时区或夏令时换算。紫微斗数属于传统术数文化参考，不是科学预测，不用于医疗、法律或投资决策。',
      ),
    );
  }

  /// 存图 / 分享长图：命盘 + 概览 + 大限表。
  void _exportImage() {
    final c = _chart;
    if (c == null) return;
    final cs = Theme.of(context).colorScheme;
    final stamp = DateTime.now().toString().substring(0, 10).replaceAll('-', '');
    Navigator.push(
      context,
      FoldAwareMaterialPageRoute(sourceContext: context, 
        builder: (_) => ChartExportPage(
          title: '紫微斗数排盘',
          filename: 'ziwei_$stamp.png',
          content: _buildExportContent(cs, c),
        ),
      ),
    );
  }

  Widget _buildExportContent(ColorScheme cs, ZiweiChart chart) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('研纪 · 紫微斗数排盘',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        _buildSummaryCard(cs, chart),
        const SizedBox(height: 12),
        _buildPlate(cs, chart, _flowMark,
            flowMonthMingIndex: _flowMonthMark?.mingIndex,
            flowDayMingIndex: _flowDayMark?.mingIndex),
        const SizedBox(height: 12),
        _buildDecadeList(cs, chart),
        const SizedBox(height: 16),
        Text('民俗文化参考，非医疗诊断用途',
            style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
      ],
    );
  }

  Widget _buildInputCard(ColorScheme cs) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '生辰信息',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _Dropdown(
                    label: '年',
                    value: _year,
                    items: [
                      // 年份上限跟随当前年（2026 起自动扩展，无需再手改）
                      for (int y = 1920; y <= DateTime.now().year; y++)
                        DropdownMenuItem(value: y, child: Text('$y')),
                    ],
                    onChanged: (v) => setState(() {
                      _year = v!;
                      _clampDay();
                    }),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _Dropdown(
                    label: '月',
                    value: _month,
                    items: [
                      for (int m = 1; m <= 12; m++)
                        DropdownMenuItem(value: m, child: Text('$m')),
                    ],
                    onChanged: (v) => setState(() {
                      _month = v!;
                      _clampDay();
                    }),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _Dropdown(
                    label: '日',
                    value: _day,
                    items: [
                      for (int d = 1; d <= _daysInMonth(_year, _month); d++)
                        DropdownMenuItem(value: d, child: Text('$d')),
                    ],
                    onChanged: (v) => setState(() => _day = v!),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _Dropdown(
                              label: '时',
                              value: _birthHour,
                              items: [
                                for (int h = 0; h <= 23; h++)
                                  DropdownMenuItem(
                                    value: h,
                                    child: Text(h == 23 ? (_distinguishZiShi ? '23(晚子时)' : '23(子时)') : '$h'),
                                  ),
                              ],
                              onChanged: (v) =>
                                  setState(() => _birthHour = v!),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: _Dropdown(
                              label: '分',
                              value: _birthMinute,
                              items: [
                                for (int m = 0; m <= 59; m++)
                                  DropdownMenuItem(
                                    value: m,
                                    child: Text(m.toString().padLeft(2, '0')),
                                  ),
                              ],
                              onChanged: (v) =>
                                  setState(() => _birthMinute = v!),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _chip(
                            '时辰',
                            '${_shiChen[_shiChenIndex].$1} (${_shiChen[_shiChenIndex].$3})',
                            cs.primary,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SegmentedButton<bool>(
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: WidgetStatePropertyAll(
                        EdgeInsets.symmetric(horizontal: 8),
                      ),
                    ),
                    segments: const [
                      ButtonSegment(value: true, label: Text('男')),
                      ButtonSegment(value: false, label: Text('女')),
                    ],
                    selected: {_isMale},
                    onSelectionChanged: (s) =>
                        setState(() => _isMale = s.first),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            // 区分早晚子时开关（默认关闭；开启后由出生时刻自动判定早晚子时）
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: const Text(
                '区分早晚子时',
                style: TextStyle(fontSize: 12),
              ),
              subtitle: Text(
                '默认关闭：子时归自然日（日柱当天）。开启后 23:00-24:00 为晚子时'
                '（日柱当天、时柱次日子时），00:00-01:00 为早子时（属当日子时、日柱当天）。',
                style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant),
              ),
              value: _distinguishZiShi,
              onChanged: (v) {
                setState(() => _distinguishZiShi = v);
                SettingsRepository.instance.setDistinguishZiShiEnabled(v);
              },
            ),
            const SizedBox(height: 4),
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: const Text(
                '真太阳时校准',
                style: TextStyle(fontSize: 12),
              ),
              subtitle: Text(
                '按出生地经度校正平太阳时时差，专业排盘默认开启',
                style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant),
              ),
              value: _useTrueSolarTime,
              onChanged: (v) {
                setState(() => _useTrueSolarTime = v);
                SettingsRepository.instance.setUseTrueSolarTime(v);
              },
            ),
            const SizedBox(height: 4),
            // 长生十二神起长生口径（火土同宫 / 水土同宫）：小白用户生成八字前自选
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '长生十二神 · 起长生口径',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('火土同宫')),
                    ButtonSegment(value: false, label: Text('水土同宫')),
                  ],
                  selected: {_fireEarthSame},
                  onSelectionChanged: (s) {
                    setState(() => _fireEarthSame = s.first);
                    SettingsRepository.instance.setFireEarthSame(s.first);
                  },
                ),
                Text(
                  _fireEarthSame
                      ? '现代子平主流：戊己土寄生于火（戊长生在寅、己长生在酉）'
                      : '部分古籍 / 纳音派：戊己土寄生于水（戊长生在申、己长生在卯）',
                  style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final city = await _openCityPicker();
                      if (city != null) {
                        setState(() {
                          _selectedCity = city;
                          _longitudeCtrl.text =
                              city.lng.toStringAsFixed(2);
                        });
                        // 同步最近出生地点，供八字排盘共用真太阳时校正。
                        SettingsRepository.instance
                            .setLastLocation(city.label, city.lng, city.lat);
                      }
                    },
                    icon: const Icon(Icons.location_city_outlined),
                    label: Text(
                      _selectedCity != null
                          ? _selectedCity!.displayName
                          : '选择出生城市（中文搜索）',
                    ),
                  ),
                ),
                if (_selectedCity != null) ...[
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.clear),
                    tooltip: '清除城市，改用手动经度',
                    onPressed: () => setState(() => _selectedCity = null),
                  ),
                ],
              ],
            ),
            if (_selectedCity != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '已按城市经纬度（${_selectedCity!.lng.toStringAsFixed(2)}°E, '
                  '${_selectedCity!.lat.toStringAsFixed(2)}°N）校正真太阳时',
                  style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant),
                ),
              ),
            const SizedBox(height: 8),
            TextField(
              controller: _longitudeCtrl,
              enabled: _selectedCity == null,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              decoration: InputDecoration(
                labelText: '出生地经度（东经，选城市后可不改）',
                hintText: '留空按东经120°（UTC+8 标准线），如北京 116.41',
                isDense: true,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _calculate,
                icon: const Icon(Icons.auto_awesome),
                label: const Text('开始排盘'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryCard(ColorScheme cs, ZiweiChart chart) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '出生农历：${chart.lunarText}',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 2),
            Text(
              '出生农历月：${chart.lunarMonthDisplay}',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 4),
            // 大字号的八字行需要换行；原先仅在 ≥150% 时改用 Wrap，
            // 在 320dp / 130% 下仍会横向溢出。
            Wrap(
              spacing: 4,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  '八字',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
                Text(
                  chart.baziFull,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                _chip('五行局', chart.elementBureauLabel, cs.primary),
                _chip('命主', chart.mingZhuLabel ?? '—', cs.primary),
                _chip('身主', chart.shenZhuLabel ?? '—', cs.primary),
                _chip('性别', chart.genderLabel, cs.primary),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              '生年四化',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              children: chart.sihua.map((s) {
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _sihuaColor(s.typeLabel).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${s.typeLabel}→${s.starLabelName}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _sihuaColor(s.typeLabel),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  /// 倪师案例参考：按命宫地支 + 性别匹配《天纪》紫微案例。
  Widget _buildCaseReferenceCard(ColorScheme cs, ZiweiChart chart) {
    final ming = chart.palaces[chart.originMingIndex].branchLabel;
    final matched = ziweiCasesFor(ming, chart.genderLabel);
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.menu_book_outlined, size: 20, color: cs.primary),
                const SizedBox(width: 8),
                const Text(
                  '倪师案例参考',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '命宫在「$ming」· ${chart.genderLabel}。'
              '${matched.isEmpty ? '暂未收录完全匹配案例' : '倪师《天纪》讲过 ${matched.length} 例相关案例：'}',
              style: TextStyle(
                fontSize: 12,
                color: cs.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            if (matched.isNotEmpty)
              ...matched.map(
                (e) => ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Text(
                    '案${e.id}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: cs.primary,
                    ),
                  ),
                  title: Text(
                    e.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 18),
                  onTap: () => Navigator.push(
                    context,
                    FoldAwareMaterialPageRoute(sourceContext: context, builder: (_) => ZiweiDocScreen(entry: e)),
                  ),
                ),
              ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  FoldAwareMaterialPageRoute(sourceContext: context, 
                    builder: (_) => const ZiweiCasesListScreen(),
                  ),
                ),
                icon: const Icon(Icons.library_books_outlined, size: 16),
                label: const Text('浏览全部案例与十二宫详解'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFlowYearBar(ColorScheme cs, ZiweiChart chart) {
    final birthYear = _year;
    final maxYear = DateTime.now().year + 10;
    final selected = _flowYear;
    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            Icon(Icons.event_outlined, size: 18, color: cs.primary),
            const SizedBox(width: 8),
            const Text('流年',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButton<int>(
                value: selected,
                isExpanded: true,
                underline: const SizedBox.shrink(),
                hint: const Text('选流年看流曜落宫',
                    style: TextStyle(fontSize: 12)),
                items: [
                  for (var y = birthYear; y <= maxYear; y++)
                    DropdownMenuItem(
                      value: y,
                      child: Text('$y 年',
                          style: const TextStyle(fontSize: 12)),
                    ),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    _flowYear = v;
                    _flowMark = calculateFlowYearMark(year: v);
                  });
                },
              ),
            ),
            if (selected != null) ...[
              if (_flowMark != null)
                Text(_flowMark!.ganzhi,
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: cs.primary)),
              const SizedBox(width: 4),
              IconButton(
                tooltip: '关闭流年',
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() {
                  _flowYear = null;
                  _flowMark = null;
                }),
                icon: const Icon(Icons.close, size: 16),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// 流月/流日选择条：选一个公历日期，展示该日所在「流月」与「流日」干支。
  /// 流月/流日命宫会同步高亮到下方命盘（见 [_buildPalaceCell]）。
  Widget _buildFlowMonthDayBar(ColorScheme cs, ZiweiChart chart) {
    final hasFlow = _flowMonthMark != null && _flowDayMark != null;
    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            Icon(Icons.date_range_outlined, size: 18, color: cs.primary),
            const SizedBox(width: 8),
            const Text('流月/流日',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
            const SizedBox(width: 8),
            Expanded(
              child: TextButton.icon(
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    anchorPoint: foldAwareRouteAnchorPoint(context),
                    initialDate: _flowDate ?? DateTime.now(),
                    firstDate: DateTime(1900),
                    lastDate: DateTime(2100),
                    helpText: '选择流月/流日基准日期',
                  );
                  if (picked != null && mounted) {
                    setState(() => _flowDate = picked);
                    _computeFlowMonthDay();
                  }
                },
                icon: const Icon(Icons.calendar_today_outlined, size: 16),
                label: Text(
                  _flowDate == null
                      ? '选日期看流月/流日'
                      : '${_flowDate!.year}-${_flowDate!.month}-${_flowDate!.day}',
                  style: const TextStyle(fontSize: 12),
                ),
                style: TextButton.styleFrom(
                  alignment: Alignment.centerLeft,
                  padding: EdgeInsets.zero,
                ),
              ),
            ),
            if (hasFlow) ...[
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('流月 ${_flowMonthMark!.ganzhi}',
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: cs.primary)),
                  Text('流日 ${_flowDayMark!.ganzhi}',
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: cs.tertiary)),
                ],
              ),
              IconButton(
                tooltip: '关闭流月/流日',
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() {
                  _flowDate = null;
                  _flowMonthMark = null;
                  _flowDayMark = null;
                }),
                icon: const Icon(Icons.close, size: 16),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInlinePlate(
    ColorScheme cs,
    ZiweiChart chart,
    FlowYearMark? flow, {
    int? flowMonthMingIndex,
    int? flowDayMingIndex,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(1);
        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final minReadableWidth = _minReadablePlateWidth(textScale);
        // 可用宽度不足 360dp（320dp 外屏约 288dp）时，宫格会被压到逐字换行
        // 并纵向溢出；保持可读盘面宽度，允许盘面在卡片区域内横向滚动，
        // 与整屏查看口径一致。402dp 及以上维持现行宽度（既有布局矩阵要求）。
        if (availableWidth > 0 &&
            availableWidth < 360 &&
            availableWidth < minReadableWidth) {
          return SingleChildScrollView(
            key: const ValueKey('ziwei-inline-plate-hscroll'),
            scrollDirection: Axis.horizontal,
            child: _buildPlate(
              cs,
              chart,
              flow,
              flowMonthMingIndex: flowMonthMingIndex,
              flowDayMingIndex: flowDayMingIndex,
              widthOverride: minReadableWidth,
            ),
          );
        }
        return _buildPlate(
          cs,
          chart,
          flow,
          flowMonthMingIndex: flowMonthMingIndex,
          flowDayMingIndex: flowDayMingIndex,
        );
      },
    );
  }

  Widget _buildPlate(
    ColorScheme cs,
    ZiweiChart chart,
    FlowYearMark? flow, {
    int? flowMonthMingIndex,
    int? flowDayMingIndex,
    double? widthOverride,
  }) {
    // 4×4 盘面：外围 12 宫按地支固定盘位，中心 2×2 为命盘核心。
    // slot(0..15) → 地支索引(0子..11亥) 或 -1(核心)
    const slotToBranch = [
      5, 6, 7, 8, // 巳 午 未 申
      4, -1, -1, 9, // 辰 [核][核] 酉
      3, -1, -1, 10, // 卯 [核][核] 戌
      2, 1, 0, 11, // 寅 丑 子 亥
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        // Find N2 外屏约 370dp、展开内屏常见 700dp 以上。
        // 盘面在所有窗口宽度下统一限制为 640dp：避免 640–699dp
        // 过渡区突然比展开屏更宽，也避免宽屏宫格被横向拉伸。
        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final plateWidth = widthOverride ??
            ziweiPlateWidthFor(availableWidth, maxWidth: 640);
        return Center(
          child: SizedBox(
            key: const ValueKey('ziwei-chart-plate-width'),
            width: plateWidth,
            child: Card(
              elevation: 2,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: GridView.count(
                  crossAxisCount: 4,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 4,
                  crossAxisSpacing: 4,
                  // 大字号下宫位文字自然换行会增加纵向行数；
                  // 窄外屏需要更多高度，宽内屏则保持较紧凑比例。
                  childAspectRatio: _cellAspectRatioForWidth(
                    plateWidth,
                    MediaQuery.textScalerOf(context).scale(1),
                  ),
                  children: [
                    for (int slot = 0; slot < 16; slot++)
                      slotToBranch[slot] == -1
                          ? _buildCoreCell(cs, chart, slot)
                          : _buildPalaceCell(
                              cs,
                              chart,
                              chart.palaces[slotToBranch[slot]],
                              flow,
                              flowMonthMingIndex: flowMonthMingIndex,
                              flowDayMingIndex: flowDayMingIndex,
                            ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCoreCell(ColorScheme cs, ZiweiChart chart, int slot) {
    // 中心 2×2：五行局 / 命主 / 身主 / 性别
    final info = <int, String>{
      5: chart.elementBureauLabel,
      6: '命主 ${chart.mingZhuLabel ?? "—"}',
      9: '身主 ${chart.shenZhuLabel ?? "—"}',
      10: chart.genderLabel,
    }[slot]!;
    final title = <int, String>{5: '五行局', 6: '', 9: '', 10: ''}[slot];
    return Container(
      decoration: BoxDecoration(
        color: cs.primaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(4),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (title != null && title.isNotEmpty)
            Text(
              title,
              style: TextStyle(fontSize: 10, color: cs.onPrimaryContainer),
            ),
          Text(
            info,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: cs.onPrimaryContainer,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPalaceCell(
    ColorScheme cs,
    ZiweiChart chart,
    ZiweiPalace p,
    FlowYearMark? flow, {
    int? flowMonthMingIndex,
    int? flowDayMingIndex,
  }) {
    final isLife = p.isLife;
    final isBody = p.isBody;
    final isFlowMing = flow != null && flow.mingIndex == p.index;
    final isFlowMonthMing =
        flowMonthMingIndex != null && flowMonthMingIndex == p.index;
    final isFlowDayMing =
        flowDayMingIndex != null && flowDayMingIndex == p.index;
    final flowStarsHere = flow?.flowStars[p.index] ?? const <String>[];
    final flowLabel = flowStarsHere.isEmpty
        ? null
        : '流 ${flowStarsHere.join(' ')}';
    final largeText = MediaQuery.textScalerOf(context).scale(1) >= 1.5;
    final roleStyle = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.bold,
      color: cs.onSurface,
    );
    final palaceBadges = <Widget>[
      if (isFlowMing) _badge('流年命', cs.primary),
      if (isFlowMonthMing) _badge('流月命', cs.tertiary),
      if (isFlowDayMing) _badge('流日命', cs.secondary),
      if (isLife) _badge('命', cs.error),
      if (isBody) _badge('身', cs.tertiary),
    ];
    return GestureDetector(
      key: ValueKey('ziwei-palace-cell-${p.index}'),
      onTap: () => unawaited(_showPalaceDetail(p, flow)),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(
            color: isFlowMing
                ? cs.primary
                : isFlowMonthMing
                ? cs.tertiary
                : isFlowDayMing
                ? cs.secondary
                : isLife
                ? cs.error
                : isBody
                ? cs.tertiary
                : cs.outlineVariant,
            width: (isFlowMing || isFlowMonthMing || isFlowDayMing)
                ? 2.2
                : (isLife || isBody ? 1.8 : 0.6),
          ),
          borderRadius: BorderRadius.circular(8),
          color: isFlowMing
              ? cs.primaryContainer.withValues(alpha: 0.35)
              : isFlowMonthMing
              ? cs.tertiaryContainer.withValues(alpha: 0.30)
              : isFlowDayMing
              ? cs.secondaryContainer.withValues(alpha: 0.30)
              : isLife
              ? cs.errorContainer.withValues(alpha: 0.25)
              : isBody
              ? cs.tertiaryContainer.withValues(alpha: 0.25)
              : null,
        ),
        padding: const EdgeInsets.all(4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 宫名 + 命/身/流命标记
            if (largeText) ...[
              Text(p.roleLabel, style: roleStyle),
              if (palaceBadges.isNotEmpty)
                Wrap(
                  spacing: 2,
                  runSpacing: 2,
                  children: palaceBadges,
                ),
            ] else
              Row(
                children: [
                  Expanded(
                    child: Text(
                      p.roleLabel,
                      style: roleStyle,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  ...palaceBadges,
                ],
              ),
            Text(
              p.ganzhiLabel,
              style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 2),
            // 主星（含庙旺利陷 + 四化，统一走 starDisplayText）
            ...p.majors.map(
              (s) => Text(
                starDisplayText(s),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: s.sihua != null
                      ? _sihuaColor(s.sihuaText)
                      : cs.onSurface,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            // 吉星
            if (p.luckies.isNotEmpty)
              Text(
                p.luckies.map(starDisplayText).join(' '),
                style: TextStyle(fontSize: 10, color: context.colors.success),
                overflow: TextOverflow.ellipsis,
              ),
            // 煞星
            if (p.bads.isNotEmpty)
              Text(
                p.bads.map(starDisplayText).join(' '),
                style: TextStyle(fontSize: 10, color: context.colors.danger),
                overflow: TextOverflow.ellipsis,
              ),
            // 杂曜（乙级星：红鸾/天喜/天刑/天姚/三台/八座等；
            // 博士/岁建/将前/长生十二神在点按宫格的详情中全量展示）
            if (p.minors.isNotEmpty)
              Text(
                p.minors.map(starDisplayText).join(' '),
                style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            // 流曜（流年盘叠加）
            if (flowLabel != null)
              Text(
                flowLabel,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: cs.primary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
      ),
    );
  }

  /// 点按宫格：展示该宫主管（倪师天机道）与宫内星曜（含流年流曜）。
  Future<void> _showPalaceDetail(ZiweiPalace p, FlowYearMark? flow) async {
    final cs = Theme.of(context).colorScheme;
    final meaning = ZiweiReferenceScreen.palaceMeanings[p.roleLabel];
    final flowStarsHere = flow?.flowStars[p.index] ?? const <String>[];
    final askAi = await showModalBottomSheet<bool>(
      context: context,
      anchorPoint: foldAwareRouteAnchorPoint(context),
      backgroundColor: cs.surface,
      barrierColor: Colors.black54,
      elevation: 12,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => Material(
        key: const ValueKey('ziwei-palace-detail-surface'),
        color: cs.surface,
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        p.roleLabel,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        p.ganzhiLabel,
                        style: TextStyle(
                          fontSize: 14,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      if (p.isLife) _badge('命宫', cs.error),
                      if (p.isBody) _badge('身宫', cs.tertiary),
                      if (flow != null && flow.mingIndex == p.index)
                        _badge('流年命宫 ${flow.ganzhi}', cs.primary),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (meaning != null)
                    Text(
                      '主管：$meaning',
                      style: const TextStyle(fontSize: 14, height: 1.5),
                    ),
                  const SizedBox(height: 12),
                  if (p.stars.isEmpty)
                    Text(
                      '本宫无星曜',
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ...p.stars.map(
                    (s) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            s.label,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: s.isMajor
                                  ? cs.onSurface
                                  : cs.onSurfaceVariant,
                            ),
                          ),
                          if (s.brightness != null)
                            Text(
                              '${s.brightness}',
                              style: TextStyle(
                                fontSize: 12,
                                color: cs.primary,
                              ),
                            ),
                          if (s.sihua != null)
                            Text(
                              s.sihuaText,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: _sihuaColor(s.sihuaText),
                              ),
                            ),
                          Text(
                            _starKindLabel(s),
                            style: TextStyle(
                              fontSize: 10,
                              color: cs.outline,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (flowStarsHere.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Icon(Icons.event, size: 14, color: cs.primary),
                          Text(
                            '流曜：${flowStarsHere.join('、')}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: cs.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).pop(true),
                      icon: const Icon(Icons.auto_awesome_outlined),
                      label: const Text('问 AI 解读本宫星曜'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '宫位主管出自倪师《天纪·天机道》· 民俗文化参考',
                    style: TextStyle(fontSize: 10, color: cs.outline),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (askAi == true && mounted) {
      await _askAiAboutPalaceField(p);
    }
  }
  String _starKindLabel(ZiweiStar s) {
    if (s.isMajor) return '主星';
    if (s.isLucky) return '吉星';
    if (s.isBad) return '煞星';
    switch (s.type) {
      case StarType.boshi12:
        return '博士十二神';
      case StarType.suijian12:
        return '岁建十二神';
      case StarType.jiangqian12:
        return '将前十二神';
      case StarType.changsheng12:
        return '长生十二神';
      default:
        return '杂曜';
    }
  }

  Widget _buildDecadeList(ColorScheme cs, ZiweiChart chart) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '十二大限（十年运）',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            ...chart.decades.map(
              (d) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: MediaQuery.textScalerOf(context).scale(1) >= 1.5
                    ? Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '第${d.index}大限',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: cs.primary,
                            ),
                          ),
                          Text(
                            d.rangeLabel,
                            style: const TextStyle(fontSize: 12),
                          ),
                          Text(
                            '${d.roleLabel} ${d.ganzhiLabel}',
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          SizedBox(
                            width: 64,
                            child: Text(
                              '第${d.index}大限',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: cs.primary,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 84,
                            child: Text(
                              d.rangeLabel,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              '${d.roleLabel} ${d.ganzhiLabel}',
                              style: TextStyle(
                                fontSize: 12,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 「运势总结」区块：整体运势 / 十年大运 / 流年运势 / 健康提醒。
  /// 仅在既有排盘内容之下追加，不改动 _calculate / _buildPalaceGrid / _showPalaceDetail。
  Widget _buildInterpretationSection(ColorScheme cs, ZiweiChart chart) {
    final anchor = DateTime.now().year;
    final birthYear = _year; // 出生年 state（屏内无独立 _birth 字段）
    final healthItems = analyzeHealthWatch(
      chart,
      fromYear: _showAllHealth ? birthYear : anchor,
      toYear: _showAllHealth ? birthYear + 100 : anchor + 30,
      birthYear: birthYear,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        _interpretationCard(
          title: '整体运势',
          cs: cs,
          child: Text(
            summarizeOverall(chart),
            style: const TextStyle(fontSize: 13, height: 1.7),
          ),
        ),
        const SizedBox(height: 12),
        _interpretationCard(
          title: '十年大运',
          cs: cs,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: summarizeDecades(chart)
                .map(
                  (s) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Text(
                      '• $s',
                      style: const TextStyle(fontSize: 12, height: 1.6),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        const SizedBox(height: 12),
        if (_flowMark != null) ...[
          _interpretationCard(
            title: '流年运势（${_flowMark!.ganzhi}）',
            cs: cs,
            child: Text(
              summarizeFlowYear(chart, _flowMark!),
              style: const TextStyle(fontSize: 13, height: 1.7),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (_flowMonthMark != null) ...[
          _interpretationCard(
            title:
                '流月运势（${_flowMonthMark!.ganzhi}${_flowMonthMark!.isLeap ? '闰' : ''}${_flowMonthMark!.month}月）',
            cs: cs,
            child: Text(
              summarizeFlowMonth(chart, _flowMonthMark!),
              style: const TextStyle(fontSize: 13, height: 1.7),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (_flowDayMark != null) ...[
          _interpretationCard(
            title: '流日运势（${_flowDayMark!.ganzhi}）',
            cs: cs,
            child: Text(
              summarizeFlowDay(chart, _flowDayMark!),
              style: const TextStyle(fontSize: 13, height: 1.7),
            ),
          ),
          const SizedBox(height: 12),
        ],
        _interpretationCard(
          title: '健康提醒',
          cs: cs,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.warning, size: 14, color: context.colors.warning),
                  const SizedBox(width: 4),
                  Expanded(
                    child:                   Text(
                      '民俗文化参考·非医疗诊断·身体部位按地支脏腑对应·如有不适请就医',
                      style: TextStyle(fontSize: 10, color: context.colors.warning),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (healthItems.isEmpty)
                Text(
                  '所选区间内流年疾厄宫未见明显煞忌信号。',
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                )
              else
                ...healthItems.map((it) => _healthWatchRow(item: it, cs: cs)),
              if (healthItems.isNotEmpty)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => setState(
                      () => _showAllHealth = !_showAllHealth,
                    ),
                    child: Text(
                      _showAllHealth ? '收起（仅看未来 30 年）' : '展开全部（终身）',
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// 健康提醒单条：年份/虚岁 + 醒目标签 + 信号原因 + 身体部位 + 来源。
  Widget _healthWatchRow({
    required HealthWatchItem item,
    required ColorScheme cs,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning, size: 14, color: context.colors.warning),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${item.year}年 · ${item.age}虚岁',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: cs.primary,
                  ),
                ),
                Text(item.reason, style: const TextStyle(fontSize: 12, height: 1.5)),
                Text(
                  '留意：${item.bodyPart}',
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                ),
                if (item.tcmContext != null)
                  Text(
                    '中医民俗视角：${item.tcmContext}',
                    style: TextStyle(fontSize: 10, color: cs.outline),
                  ),
                Text(
                  '来源：${item.source}',
                  style: TextStyle(fontSize: 10, color: cs.outline),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 解读卡片外壳（统一 Card + 标题，沿用屏内配色约定）。
  Widget _interpretationCard({
    required String title,
    required ColorScheme cs,
    required Widget child,
  }) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: cs.primary),
            ),
            const SizedBox(height: 8),
            child,
          ],
        ),
      ),
    );
  }

  Widget _badge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          color: color,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _chip(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: RichText(
        text: TextSpan(
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurface,
          ),
          children: [
            TextSpan(
              text: '$label ',
              style: TextStyle(color: context.colors.onSurfaceVariant),
            ),
            TextSpan(
              text: value,
              style: TextStyle(fontWeight: FontWeight.bold, color: color),
            ),
          ],
        ),
      ),
    );
  }

  Color _sihuaColor(String t) {
    switch (t) {
      case '禄':
        return context.colors.danger;
      case '权':
        return context.colors.warning;
      case '科':
        return context.colors.info;
      case '忌':
        return context.colors.success;
      default:
        return context.colors.onSurface;
    }
  }
}

/// 城市搜索弹窗（国内/国外两套数据分开加载、分开搜索）。
///
/// 自持 [TextEditingController] 与搜索状态，controller 在 [State.dispose] 中销毁——
/// dispose 晚于路由退场动画，避免退场期间误用已销毁的 controller。
/// 选中城市通过 `Navigator.pop(context, city)` 返回。
class _CitySearchDialog extends StatefulWidget {
  final List<CityLocation> domestic;

  const _CitySearchDialog({required this.domestic});

  @override
  State<_CitySearchDialog> createState() => _CitySearchDialogState();
}

class _CitySearchDialogState extends State<_CitySearchDialog> {
  final TextEditingController _queryCtrl = TextEditingController();
  bool _isDomestic = true; // 默认国内，不持久化
  List<CityLocation>? _world; // 懒加载缓存
  int _searchToken = 0; // 请求令牌：异步返回只认最新，防止快速切 scope 串结果
  late List<CityLocation> _results =
      CityLocationService.searchIn(widget.domestic, '', 80);

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  // 按当前 scope + 关键字重搜（国外懒加载）；异步回来若非最新令牌则丢弃。
  Future<void> _runSearch(String q) async {
    final token = ++_searchToken;
    if (_isDomestic) {
      setState(() =>
          _results = CityLocationService.searchIn(widget.domestic, q, 80));
      return;
    }
    final w = _world ??= await CityLocationService.load(PlaceScope.world);
    if (!mounted || token != _searchToken) return;
    setState(() => _results = CityLocationService.searchIn(w, q, 80));
  }

  @override
  Widget build(BuildContext context) {
    return ScrollableDialogFrame(
      title: '选择出生城市',
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
      ],
      children: [
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: true, label: Text('国内')),
            ButtonSegment(value: false, label: Text('国外')),
          ],
          selected: {_isDomestic},
          onSelectionChanged: (s) {
            setState(() => _isDomestic = s.first);
            _runSearch(_queryCtrl.text); // 切换后按当前关键字重搜
          },
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _queryCtrl,
          autofocus: true,
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            labelText: '搜索城市 / 省份 / 英文名',
            hintText: '如 北京、上海、广州、浙江、Tokyo',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          onChanged: _runSearch,
        ),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 320),
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: _results.length,
            itemBuilder: (_, i) {
              final c = _results[i];
              return ListTile(
                dense: true,
                title: Text(c.displayName),
                subtitle: Text(
                  '${c.lng.toStringAsFixed(2)}°E, '
                  '${c.lat.toStringAsFixed(2)}°N',
                ),
                onTap: () => Navigator.pop(context, c),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// 「添加到命盘库」名称输入弹窗。
///
/// [TextEditingController] 由本 State 持有并在 [State.dispose] 中销毁——
/// 该 dispose 晚于路由退场动画，避免退场期间误用已销毁的 controller。
/// 用户输入的名字通过 `Navigator.pop(context, name)` 原样返回给调用方。
class _ZiweiSaveNameDialog extends StatefulWidget {
  final String defaultName;

  const _ZiweiSaveNameDialog({required this.defaultName});

  @override
  State<_ZiweiSaveNameDialog> createState() => _ZiweiSaveNameDialogState();
}

class _ZiweiSaveNameDialogState extends State<_ZiweiSaveNameDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.defaultName);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScrollableDialogFrame(
      title: '添加到命盘库',
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () {
            final v = _controller.text.trim();
            Navigator.pop(context, v.isEmpty ? widget.defaultName : v);
          },
          child: const Text('保存'),
        ),
      ],
      children: [
        TextField(
          controller: _controller,
          decoration: const InputDecoration(
            labelText: '命盘名称',
            border: OutlineInputBorder(),
          ),
          autofocus: true,
          textInputAction: TextInputAction.done,
        ),
      ],
    );
  }
}

class _Dropdown extends StatelessWidget {
  final String label;
  final int value;
  final List<DropdownMenuItem<int>> items;
  final ValueChanged<int?> onChanged;

  const _Dropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: value,
          isExpanded: true,
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }
}
