import 'package:flutter/material.dart';

import '../models/ai_context_ref.dart';
import '../models/assistant_tool_result.dart';
import '../services/ai_context_resolver.dart';
import '../services/context_resolution_gateway.dart';
import '../services/ai_context_prompt_builder.dart';
import '../services/bazi_context_snapshot.dart';
import 'assistant_tool_router.dart';
import '../widgets/contextual_ai_sheet.dart';
import '../utils/fold_aware_routes.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:share_plus/share_plus.dart';
import '../utils/chart_export.dart';

import 'package:nihaisha_app/services/bazi_service.dart';
import 'package:nihaisha_app/services/assistant_chart_result_formatter.dart';
import 'package:nihaisha_app/data/settings_repository.dart';
import 'package:nihaisha_app/data/saved_chart_repository.dart';
import 'package:nihaisha_app/engine/bazi_twelve_stages.dart' show TwelveStageMode;
import 'package:ziwei_core/ziwei_core.dart' show Location;

import 'package:nihaisha_app/widgets/bazi_location_picker.dart';
import 'package:nihaisha_app/widgets/bazi_fortune_card.dart';
import 'package:nihaisha_app/widgets/bazi_paipan_widgets.dart';
import 'package:nihaisha_app/widgets/scrollable_dialog_frame.dart';

/// 八字排盘：生辰 → 四柱 + 十神 + 旬空 + 刑冲合害 + 长生十二神 + 八字详批。
///
/// 四柱取自项目内 [ZiweiDate.bazi]（与命盘 / 黄历同口径），其余关系检测复用既有
/// 纯函数引擎。长生十二神支持火土同宫 / 水土同宫两种口径（见 [TwelveStageMode]）。
/// 内容属传统命理文化参考，非医疗建议。
///
/// [initialSolar] 等可选参数为命盘库回看回填：传入后自动回填生辰/性别/地点
/// 并立即排盘（与紫微排盘页同口径）。
class BaZiPaipanScreen extends StatefulWidget {
  const BaZiPaipanScreen({
    super.key,
    this.returnResultOnComplete = false,
    this.initialSolar,
    this.initialIsMale,
    this.initialCityName,
    this.initialLng,
    this.initialLat,
  });

  /// 从统一助手打开时，允许把已生成的四柱结果返回对话。
  final bool returnResultOnComplete;

  /// 命盘库回看：已存生辰（解析后公历，晚子时可能已归次日）。
  final DateTime? initialSolar;
  final bool? initialIsMale;
  final String? initialCityName;
  final double? initialLng;
  final double? initialLat;

  @override
  State<BaZiPaipanScreen> createState() => _BaZiPaipanScreenState();
}

class _BaZiPaipanScreenState extends State<BaZiPaipanScreen> {
  final ScrollController _pageScrollController = ScrollController();
  ({
    DateTime solar,
    bool isMale,
    String? cityName,
    double? longitude,
    double? latitude,
    bool useTrueSolarTime,
    bool distinguishZiShi,
    bool fireEarthSame,
  })? _lastComputedInput;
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

  int _year = 1995;
  int _month = 8;
  int _day = 16;
  int _birthHour = 10; // 出生小时（0-23），默认巳时约 10:00
  int _birthMinute = 0; // 出生分钟（0-59）
  bool _isMale = true;
  bool _fireEarthSame = true; // 长生十二神口径：火土同宫(默认) / 水土同宫
  bool _distinguishZiShi = false; // 区分早晚子时开关（默认关：子时归自然日；开启按 23:00/00:00 精确区分）
  bool _useTrueSolarTime = true; // 真太阳时校准开关（默认开，与紫微页同口径）
  String? _locName; // 出生地点（真太阳时校正；null=未设置→引擎默认东经120°）
  double? _locLng;
  double? _locLat;

  BaZiPaipan? _result;
  BaZiFortune? _fortune;
  String? _error;

  @override
  void initState() {
    super.initState();
    // 同步共享排盘设置（与设置页双向一致）
    _fireEarthSame = SettingsRepository.instance.fireEarthSame;
    _distinguishZiShi = SettingsRepository.instance.distinguishZiShiEnabled;
    _useTrueSolarTime = SettingsRepository.instance.useTrueSolarTime;
    _locName = SettingsRepository.instance.lastCityName;
    _locLng = SettingsRepository.instance.lastLng;
    _locLat = SettingsRepository.instance.lastLat;

    // 命盘库回看：回填生辰/性别/地点后自动排盘（与紫微排盘页同口径）。
    final s = widget.initialSolar;
    if (s != null) {
      _year = s.year;
      _month = s.month;
      _day = s.day;
      // 出生时刻回填（精确到时+分；时辰名由 _birthHour 推导展示）。
      _birthHour = s.hour;
      _birthMinute = s.minute;
      _isMale = widget.initialIsMale ?? _isMale;
      _locName = widget.initialCityName ?? _locName;
      _locLng = widget.initialLng ?? _locLng;
      _locLat = widget.initialLat ?? _locLat;
      _compute(); // 自动排盘展示，无需再点按钮
    }
  }

  /// 由出生小时（0-23）推导时辰索引。
  /// 时辰时段（标准晚子时口径）：子(23,0) 丑(1,2) 寅(3,4) 卯(5,6) 辰(7,8)
  /// 巳(9,10) 午(11,12) 未(13,14) 申(15,16) 酉(17,18) 戌(19,20) 亥(21,22)。
  /// 注：23 点（晚子时）归「子时」，公历日期是否滚动到次日由引擎按
  /// ratHourMode 决定，这里只负责时辰归类。
  int _shiChenIndexOfHour(int hour) => ((hour.clamp(0, 23) + 1) ~/ 2) % 12;

  void _compute() {
    final cityName = _locName?.trim();
    final executedInput = (
      solar: DateTime(_year, _month, _day, _birthHour, _birthMinute),
      isMale: _isMale,
      cityName: cityName == null || cityName.isEmpty ? null : cityName,
      longitude: _locLng,
      latitude: _locLng == null ? null : (_locLat ?? 30.0),
      useTrueSolarTime: _useTrueSolarTime,
      distinguishZiShi: _distinguishZiShi,
      fireEarthSame: _fireEarthSame,
    );
    setState(() {
      _result = null;
      _fortune = null;
      _lastComputedInput = null;
      _error = null;
    });
    try {
      final location = executedInput.longitude != null
          ? Location(
              executedInput.longitude!,
              executedInput.latitude ?? 30,
            )
          : null;
      final r = computeBaZiPaipan(
        executedInput.solar,
        isMale: executedInput.isMale,
        useTrueSolarTime: executedInput.useTrueSolarTime,
        twelveStageMode: executedInput.fireEarthSame
            ? TwelveStageMode.fireEarthSame
            : TwelveStageMode.waterEarthSame,
        ratHourMode: executedInput.distinguishZiShi,
        location: location,
      );
      final fortune = computeBaZiFortune(
        executedInput.solar,
        isMale: executedInput.isMale,
        location: location,
        ratHourMode: executedInput.distinguishZiShi,
        useTrueSolarTime: executedInput.useTrueSolarTime,
      );
      if (!mounted) return;
      setState(() {
        _result = r;
        _fortune = fortune;
        _lastComputedInput = executedInput;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '计算失败：$e');
    }
  }

  /// 拼接纯文本排盘结果（复制 / 分享共用）。
  /// 存图 / 分享长图：内容与结果区同源（去掉交互按钮）。
  void _exportImage() {
    final r = _result;
    if (r == null) return;
    final stamp = '$_year${_month.toString().padLeft(2, '0')}'
        '${_day.toString().padLeft(2, '0')}';
    Navigator.push(
      context,
      FoldAwareMaterialPageRoute(sourceContext: context, 
        builder: (_) => ChartExportPage(
          title: '八字排盘',
          filename: 'bazi_$stamp.png',
          content: _buildExportContent(),
        ),
      ),
    );
  }

  Widget _buildExportContent() {
    final r = _result!;
    final cs = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('研纪 · 八字排盘',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text('出生农历：${r.lunarText}',
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
        const SizedBox(height: 12),
        BaZiFourPillarsCard(result: r),
        const SizedBox(height: 12),
        if (_fortune != null) BaZiFortuneCard(fortune: _fortune!),
        if (_fortune != null) const SizedBox(height: 12),
        BaZiRelationsCard(result: r),
        const SizedBox(height: 12),
        BaZiTwelveStagesCard(result: r),
        const SizedBox(height: 12),
        BaZiAnalysisCard(analysis: r.analysis),
        const SizedBox(height: 12),
        Text('仅供学习参考，非医疗诊断建议',
            style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
      ],
    );
  }

  void _returnAssistantResult() {
    final result = _result;
    final input = _lastComputedInput;
    if (result == null || input == null) return;

    final solar = input.solar;
    final locationDescription = input.cityName != null
        ? '${input.cityName}（经度：${input.longitude ?? 'MISSING'}，纬度：${input.latitude ?? 'MISSING'}）'
        : input.longitude != null
            ? '经度：${input.longitude}，纬度：${input.latitude ?? 'MISSING'}'
            : '未指定；引擎默认地点为东经120°、北纬30°';
    final date = '${solar.year.toString().padLeft(4, '0')}-'
        '${solar.month.toString().padLeft(2, '0')}-'
        '${solar.day.toString().padLeft(2, '0')}';
    final time = '${solar.hour.toString().padLeft(2, '0')}:'
        '${solar.minute.toString().padLeft(2, '0')}';

    Navigator.pop(
      context,
      AssistantToolResult(
        toolId: 'bazi',
        title: '八字排盘',
        values: {
          '出生地坐标': '东经 ${input.longitude ?? 120}，北纬 ${input.latitude ?? 30}',
          '完整排盘结果': formatBaZiChartForAssistant(
            solar: solar,
            isMale: input.isMale,
            useTrueSolarTime: input.useTrueSolarTime,
            distinguishZiShi: input.distinguishZiShi,
            locationDescription: locationDescription,
            result: result,
            fortune: _fortune,
          ),
        },
        sourceIds: const ['local-engine:bazi', 'local-data:city-locations'],
        arguments: Map<String, String>.unmodifiable(<String, String>{
          'birth_date': date,
          'birth_time': time,
          'gender': input.isMale ? 'male' : 'female',
          if (input.cityName != null) 'birthplace': input.cityName!,
        }),
        disclaimer:
            '本结果由 App 本地确定性排盘引擎计算，AI 只负责解释。出生时间按出生地当地钟表时间输入；当前引擎按地点经度执行真太阳时校正，不另做历史时区或夏令时换算。传统命理仅供文化学习参考，不是科学预测，不用于医疗、法律或投资决策。',
      ),
    );
  }


  ({
    AiContextRef contextRef,
    Map<String, Object?> snapshot,
  }) _buildCurrentBaziContext() {
    final result = _result;
    final executedInput = _lastComputedInput;
    if (result == null || executedInput == null) {
      throw StateError('No successful Bazi result is available.');
    }

    // This tuple is captured only when the visible result is successfully
    // calculated. Unsaved form edits never become the source of a snapshot.
    final solar = executedInput.solar;
    final cityName = executedInput.cityName;
    final hasCityLabel = cityName != null && cityName.isNotEmpty;
    final hasExplicitCoordinates = executedInput.longitude != null;
    final locationMode = !hasExplicitCoordinates
        ? 'engine-default'
        : hasCityLabel
            ? 'city-directory'
            : 'provided-coordinates';
    final longitude = executedInput.longitude ?? 120.0;
    final latitude =
        hasExplicitCoordinates ? (executedInput.latitude ?? 30.0) : 30.0;
    final birthplace = locationMode == 'city-directory'
        ? cityName!
        : locationMode == 'provided-coordinates'
            ? '用户提供坐标'
            : 'MISSING';
    final arguments = <String, String>{
      'birth_date':
          '${solar.year}-${solar.month.toString().padLeft(2, '0')}-${solar.day.toString().padLeft(2, '0')}',
      'birth_time':
          '${solar.hour.toString().padLeft(2, '0')}:${solar.minute.toString().padLeft(2, '0')}',
      'gender': executedInput.isMale ? 'male' : 'female',
      'birthplace': birthplace,
    };
    final snapshot = BaziContextSnapshot.createFromCurrentResult(
      arguments: arguments,
      result: result,
      fortune: _fortune,
      locationMode: locationMode,
      locationLabel: locationMode == 'city-directory' ? cityName : null,
      longitude: longitude,
      latitude: latitude,
      useTrueSolarTime: executedInput.useTrueSolarTime,
      distinguishZiShi: executedInput.distinguishZiShi,
      twelveStageMode: executedInput.fireEarthSame
          ? TwelveStageMode.fireEarthSame
          : TwelveStageMode.waterEarthSame,
    );
    final contextRef = AiContextResolver.buildBaziResultContextRef(
      structuredSnapshot: snapshot,
    );
    return (contextRef: contextRef, snapshot: snapshot);
  }

  Future<void> _askAiAboutCurrentResult() async {
    if (_result == null || _lastComputedInput == null) return;
    try {
      final baziContext = _buildCurrentBaziContext();
      final gateway = ContextResolutionGateway(
      );
      final resolution = await gateway.resolve(
        reference: baziContext.contextRef,
        resolver: () => AiContextResolver.resolveBaziToolResult(
        ref: baziContext.contextRef,
        structuredSnapshot: baziContext.snapshot,
      ),
        referenceOf: (resolved) => resolved.ref,
      );
      final resolved = resolution.value;
      if (!mounted) return;
      if (!resolution.isResolved || resolved == null) {
        _showBaziContextError(resolution.status.name.toUpperCase());
        return;
      }
      await _openBaziContextSheet(
        contextRef: baziContext.contextRef,
        initialPrompt: AiContextPromptBuilder.buildBaziToolResult(
          resolvedResult: resolved,
        ),
      );
    } catch (_) {
      _showBaziContextError('UNKNOWN');
    }
  }

  Future<void> _askAiAboutField(String fieldPath) async {
    if (_result == null || _lastComputedInput == null) return;
    try {
      final baziContext = _buildCurrentBaziContext();
      final fieldLabel = switch (fieldPath) {
        'result.analysis.pattern' => '八字格局',
        'result.analysis.strengthScore' => '日主强弱分值',
        _ when fieldPath.startsWith('result.analysis.fiveElements.') =>
          '五行分布字段',
        _ => fieldPath,
      };
      final fieldRef = AiContextResolver.buildBaziFieldContextRef(
        resultRef: baziContext.contextRef,
        fieldPath: fieldPath,
        fieldLabel: fieldLabel,
      );
      final gateway = ContextResolutionGateway(
      );
      final resolution = await gateway.resolve(
        reference: fieldRef,
        resolver: () => AiContextResolver.resolveBaziResultField(
        ref: fieldRef,
        structuredSnapshot: baziContext.snapshot,
      ),
        referenceOf: (resolved) => resolved.ref,
      );
      final resolved = resolution.value;
      if (!mounted) return;
      if (!resolution.isResolved || resolved == null) {
        _showBaziContextError(resolution.status.name.toUpperCase());
        return;
      }
      await _openBaziContextSheet(
        contextRef: fieldRef,
        initialPrompt: AiContextPromptBuilder.buildBaziToolField(
          resolvedField: resolved,
        ),
      );
    } catch (_) {
      _showBaziContextError('UNKNOWN');
    }
  }

  void _showBaziContextError(String status) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('八字结果上下文解析失败：$status，已取消提问。'),
      ),
    );
  }

  Future<void> _openBaziContextSheet({
    required AiContextRef contextRef,
    required String initialPrompt,
  }) async {
    final sourcePageRoute = ModalRoute.of(context);
    final pageScrollOffset = _pageScrollController.hasClients
        ? _pageScrollController.position.pixels
        : null;
    await showContextualAiSheet(
      context: context,
      contextRef: contextRef,
      initialPrompt: initialPrompt,
      initialMode: AssistantMode.tools,
      contextualTitle: contextRef.title ?? '八字排盘结果',
      contextualExplanationOnly: true,
    );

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
    final targetOffset = pageScrollOffset
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    if ((position.pixels - targetOffset).abs() > 0.5) {
      _pageScrollController.jumpTo(targetOffset);
    }
  }

  @override
  void dispose() {
    _pageScrollController.dispose();
    super.dispose();
  }

  String _buildShareText() {
    final r = _result!;
    final pillars = [r.bazi.year, r.bazi.month, r.bazi.day, r.bazi.time];
    final b = StringBuffer()
      ..writeln('【八字排盘】')
      ..writeln('四柱：${pillars.join(' ')}')
      ..writeln('十神：${r.tenGods.join(' ')}')
      ..writeln(
          '纳音：${[for (final p in pillars) nayinOfPillar(p)].join(' ')}')
      ..writeln('旬空：${r.kongWang.isEmpty ? '无' : r.kongWang.join('、')}')
      ..writeln('关系：${r.relations.isEmpty ? '无' : r.relations.join('、')}');
    final f = _fortune;
    if (f != null) {
      b.writeln(
          '起运：${f.startAge.toStringAsFixed(1)} 岁（${f.qiYunTime.year} 年交运）');
      b.writeln('大运：${f.decades.map((d) => d.ganZhi).join(' → ')}');
    }
    b.writeln('—— 来自研纪（民俗文化参考，非医疗建议）');
    return b.toString();
  }

  Future<void> _copyShareText() async {
    await Clipboard.setData(ClipboardData(text: _buildShareText()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已复制排盘文本')),
    );
  }

  Future<void> _shareResult() async {
    await Share.share(_buildShareText(), subject: '八字排盘');
  }

  /// 将当前八字排盘存入命盘库（与紫微排盘共用同一 [SavedChartRepository]）。
  /// 存入前按当前子时口径解析生辰（晚子时归次日，与紫微存盘同口径），
  /// 回看时由紫微排盘页统一重排。
  Future<void> _saveToLibrary() async {
    if (_result == null) return;
    // 原始公历生辰（含出生时/分）；子时校正交由引擎按 ratHourMode 处理。
    final solar = DateTime(_year, _month, _day, _birthHour, _birthMinute);
    final genderLabel = _isMale ? '男' : '女';
    final defaultName =
        '命盘 $_year-${_month.toString().padLeft(2, '0')}-${_day.toString().padLeft(2, '0')} $genderLabel';
    final name = await showFoldAwareDialog<String>(
      context: context,
      builder: (_) => _SaveNameDialog(defaultName: defaultName),
    );
    if (name == null) return;

    final saved = SavedChart(
      name: name,
      isMale: _isMale,
      solarIso: solar.toIso8601String(),
      lng: _locLng,
      lat: _locLat,
      cityName: _locName,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    try {
      await SavedChartRepository.insert(saved);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已存入命盘库')),
        );
      }
    } catch (e) {
      debugPrint('[BaZiPaipan] 存入命盘库失败：$e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('存入失败，请重试')),
        );
      }
    }
  }

  int _daysInMonth(int year, int month) {
    if (month < 1 || month > 12) return 31;
    if (month == 2) {
      final isLeap =
          (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;
      return isLeap ? 29 : 28;
    }
    return (month == 4 || month == 6 || month == 9 || month == 11)
        ? 30
        : 31;
  }

  void _clampDay() {
    final maxDay = _daysInMonth(_year, _month);
    if (_day > maxDay) _day = maxDay;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('八字排盘'), actions: [
    if (widget.returnResultOnComplete && _result != null)
      IconButton(
        icon: const Icon(Icons.reply),
        tooltip: '返回 AI 助手',
        onPressed: _returnAssistantResult,
      ),
    if (_result != null) ...[
      IconButton(
        icon: const Icon(Icons.image_outlined),
        tooltip: '存图 / 分享长图',
        onPressed: _exportImage,
      ),
      IconButton(
        icon: const Icon(Icons.copy_outlined),
        tooltip: '复制排盘文本',
        onPressed: _copyShareText,
      ),
      IconButton(
        icon: const Icon(Icons.share_outlined),
        tooltip: '分享',
        onPressed: _shareResult,
      ),
    ],
  ]),
      body: ListView(
        controller: _pageScrollController,
        padding: const EdgeInsets.all(16),
        children: [
          _narrowContent(_disclaimer(cs)),
          const SizedBox(height: 12),
          _narrowContent(_buildInputCard(cs)),
          _narrowContent(BaZiLocationRow(
            cityName: _locName,
            lng: _locLng,
            lat: _locLat,
            onSelected: (city) {
              setState(() {
                _locName = city.label;
                _locLng = city.lng;
                _locLat = city.lat;
              });
              SettingsRepository.instance
                  .setLastLocation(city.label, city.lng, city.lat);
              if (_result != null) _compute(); // 地点变更后重排
            },
          )),
          if (_result != null) ...[
            const SizedBox(height: 12),
            Text(
              '出生农历：${_result!.lunarText}',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            BaZiFourPillarsCard(result: _result!),
            const SizedBox(height: 12),
            // 添加到命盘库（与紫微排盘共用命盘库；Material 图标，无 emoji）
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _saveToLibrary,
                icon: const Icon(Icons.bookmark_add_outlined),
                label: const Text('添加到命盘库'),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _askAiAboutCurrentResult,
                icon: const Icon(Icons.auto_awesome, size: 18),
                label: const Text('问 AI 解读当前八字排盘'),
              ),
            ),
            const SizedBox(height: 12),
            if (_fortune != null) ...[
              BaZiFortuneCard(fortune: _fortune!),
              const SizedBox(height: 12),
            ],
            BaZiRelationsCard(result: _result!),
            const SizedBox(height: 12),
            BaZiTwelveStagesCard(result: _result!),
            const SizedBox(height: 12),
            BaZiAnalysisCard(
              analysis: _result!.analysis,
              onAskField: _askAiAboutField,
            ),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_error!, style: TextStyle(color: cs.error)),
            ),
        ],
      ),
    );
  }

  /// Foldable layout: keep the birth form readable on the wide inner display,
  /// while allowing the outer display to use its full available width.
  Widget _narrowContent(Widget child) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 0),
          child: SizedBox(width: double.infinity, child: child),
        ),
      ),
    );
  }

  Widget _disclaimer(ColorScheme cs) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
      decoration: BoxDecoration(
        color: cs.tertiaryContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, size: 18, color: cs.onTertiaryContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '八字排盘依传统子平法推算，属民俗文化参考，非医疗建议；'
              '长生十二神口径可在下方切换。',
              style: TextStyle(fontSize: 12, color: cs.onTertiaryContainer),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputCard(ColorScheme cs) {
    final shiChenIndex = _shiChenIndexOfHour(_birthHour);
    return Card(
      key: const ValueKey('bazi-input-card'),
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
            LayoutBuilder(
              builder: (context, constraints) {
                final yearField = _Dropdown(
                  key: const ValueKey('bazi-year-field'),
                  label: '年',
                  value: _year,
                  items: [
                    for (int y = 1920; y <= DateTime.now().year; y++)
                      DropdownMenuItem(value: y, child: Text('$y')),
                  ],
                  onChanged: (v) => setState(() {
                    _year = v!;
                    _clampDay();
                  }),
                );
                final monthField = _Dropdown(
                  key: const ValueKey('bazi-month-field'),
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
                );
                final dayField = _Dropdown(
                  key: const ValueKey('bazi-day-field'),
                  label: '日',
                  value: _day,
                  items: [
                    for (int d = 1; d <= _daysInMonth(_year, _month); d++)
                      DropdownMenuItem(value: d, child: Text('$d')),
                  ],
                  onChanged: (v) => setState(() => _day = v!),
                );
                if (constraints.maxWidth < 420) {
                  final fieldWidth = (constraints.maxWidth - 8) / 2;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      SizedBox(width: fieldWidth, child: yearField),
                      SizedBox(width: fieldWidth, child: monthField),
                      SizedBox(width: fieldWidth, child: dayField),
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: yearField),
                    const SizedBox(width: 8),
                    Expanded(child: monthField),
                    const SizedBox(width: 8),
                    Expanded(child: dayField),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final timeFields = Column(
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
                                  child: Text(
                                    h == 23
                                        ? (_distinguishZiShi
                                            ? '23(晚子时)'
                                            : '23(子时)')
                                        : '$h',
                                  ),
                                ),
                            ],
                            onChanged: (v) => setState(() => _birthHour = v!),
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
                            onChanged: (v) => setState(() => _birthMinute = v!),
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
                          '${_shiChen[shiChenIndex].$1} '
                          '(${_shiChen[shiChenIndex].$3})',
                          cs.primary,
                        ),
                      ],
                    ),
                  ],
                );
                final genderField = SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('男')),
                    ButtonSegment(value: false, label: Text('女')),
                  ],
                  selected: {_isMale},
                  onSelectionChanged: (s) =>
                      setState(() => _isMale = s.first),
                );
                if (constraints.maxWidth < 420) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      timeFields,
                      const SizedBox(height: 8),
                      SizedBox(width: double.infinity, child: genderField),
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(flex: 2, child: timeFields),
                    const SizedBox(width: 8),
                    Expanded(child: genderField),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                  value: true,
                  label: Text('火土同宫'),
                ),
                ButtonSegment(
                  value: false,
                  label: Text('水土同宫'),
                ),
              ],
              selected: {_fireEarthSame},
              onSelectionChanged: (s) {
                setState(() => _fireEarthSame = s.first);
                SettingsRepository.instance.setFireEarthSame(s.first);
              },
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: const Text(
                '区分早晚子时',
                style: TextStyle(fontSize: 12),
              ),
              subtitle: Text(
                '默认关闭：子时归自然日（日柱当天、时柱当日子时）。'
                '开启后 23:00–24:00 算晚子时（日柱当天、时柱次日子时），'
                '00:00–01:00 算早子时（属当日子时、日柱当天）。仅影响子时生人。',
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
            Text(
              '长生十二神口径：火土同宫为现代子平主流；水土同宫见于部分古籍 / 纳音派。',
              style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _compute,
                icon: const Icon(Icons.auto_awesome),
                label: const Text('排八字'),
              ),
            ),
          ],
        ),
      ),
    );
  }
  /// 圆角小标签：用于展示由出生时刻推导的时辰名（与紫微排盘页同口径）。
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
              style:
                  TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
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
}

/// 「添加到命盘库」名称输入弹窗。
///
/// [TextEditingController] 由本 State 持有并在 [State.dispose] 中销毁——
/// 该 dispose 晚于路由退场动画，避免退场期间误用已销毁的 controller。
/// 用户输入的名字通过 `Navigator.pop(context, name)` 原样返回给调用方。
class _SaveNameDialog extends StatefulWidget {
  final String defaultName;

  const _SaveNameDialog({required this.defaultName});

  @override
  State<_SaveNameDialog> createState() => _SaveNameDialogState();
}

class _SaveNameDialogState extends State<_SaveNameDialog> {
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
    super.key,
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
