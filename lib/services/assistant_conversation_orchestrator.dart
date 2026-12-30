import '../screens/assistant_tool_router.dart';
import 'dosage_conversion_service.dart';
import 'headless_tool_dispatcher.dart';

/// A single-turn dispatch decision. The selected UI mode may remain automatic;
/// [mode] is the effective domain adapter for this turn.
class AssistantDispatchDecision {
  const AssistantDispatchDecision({
    required this.mode,
    this.tool,
    this.toolArguments,
    this.clarification,
    this.expectsToolSelection = false,
    this.candidateTools = const [],
    this.allowModelSelection = true,
  });

  final AssistantMode mode;
  final AssistantToolDefinition? tool;
  final AssistantToolArguments? toolArguments;
  final String? clarification;
  final bool expectsToolSelection;
  final List<AssistantToolDefinition> candidateTools;

  /// False for deterministic category clarifications where the user named a
  /// category (排盘/起卦/开穴) rather than a concrete tool. The bounded intent
  /// model must not guess one tool and bypass the single clarifying question.
  final bool allowModelSelection;

  bool get needsClarification => clarification != null;
  bool get launchesTool => tool != null;
}

/// Deterministic first-pass dispatcher for the unified assistant.
///
/// Explicit tool actions are resolved before domain classification. Personal
/// symptom narratives go to consultation, educational questions go to local
/// knowledge retrieval, and symptom-only ambiguous phrases are clarified.
/// This is intentionally rule-based: it does not claim model confidence or
/// silently execute an uncertain tool call.
class AssistantConversationOrchestrator {
  static List<AssistantToolDefinition> _boundedCandidates(
    Iterable<AssistantToolDefinition> tools,
  ) {
    final candidates = tools.toList(growable: false);
    if (candidates.length < 2 || candidates.length > 6) {
      return const [];
    }
    final ids = candidates.map((tool) => tool.id).toSet();
    if (ids.length != candidates.length) return const [];
    // E4B may only select capabilities that execute inside this conversation.
    // Page Tools remain deterministic clarifications until they gain a
    // validated Headless executor; never let model routing open another page.
    if (candidates.any((tool) => !HeadlessToolDispatcher.hasExecutor(tool.id))) {
      return const [];
    }
    return List.unmodifiable(candidates);
  }

  static const _personalContextCues = [
    '我最近',
    '我这几天',
    '我今天',
    '我现在',
    '我出现',
    '我有',
    '我感觉',
    '我的症状',
    '帮我看看',
    '帮我分析',
    '我身体',
  ];

  static final RegExp _isoDatePattern = RegExp(
    r'(?<!\d)(\d{4})[-/](\d{1,2})[-/](\d{1,2})(?!\d)',
  );
  static final RegExp _chineseDatePattern = RegExp(
    r'(\d{4})\s*年\s*(\d{1,2})\s*月\s*(\d{1,2})\s*[日号]?',
  );
  static const Map<String, int> _chineseDigits = {
    '零': 0,
    '〇': 0,
    '一': 1,
    '二': 2,
    '两': 2,
    '三': 3,
    '四': 4,
    '五': 5,
    '六': 6,
    '七': 7,
    '八': 8,
    '九': 9,
  };
  static final RegExp _clockTimePattern = RegExp(
    r'(凌晨|清晨|早上|今早|上午|中午|下午|傍晚|晚上|今晚)?\s*'
    r'([0-9]{1,2}|[零〇一二两三四五六七八九十]{1,3})\s*'
    r'(?:(?:[:：]\s*([0-5]\d))|'
    r'(?:(?:点|时)(?:(半)|([0-9]{1,2}|[零〇一二两三四五六七八九十]{1,3})\s*分?)?))',
  );
  static final RegExp _chartCategoryPattern = RegExp(
    r'(?<!一)(?:排|起)(?:一下|一个|一|个)?(?:命盘|盘)',
  );
  static final RegExp _divinationCategoryPattern =
      RegExp(r'(?:起|算|摇|占|卜|排)(?:一下|一个|一|个)?卦');
  static final RegExp _strongLearningCuePattern = RegExp(
    r'学习|教学|课程|原理|理论|历史|沿革|概念|出处|原文|条文|定义',
  );

  static bool _hasStrongLearningCue(String text) =>
      _strongLearningCuePattern.hasMatch(text);

  static bool _isChartCategory(String text) =>
      _chartCategoryPattern.hasMatch(text) || text.contains('命盘');

  static bool _isDivinationCategory(String text) =>
      _divinationCategoryPattern.hasMatch(text) ||
      text.contains('起卦') ||
      text.contains('起课');

  /// Deterministic one-question clarification for a tool category (charting
  /// or divination). Returns null when [text] does not name a category.
  static AssistantDispatchDecision? _categoryClarification(
    String text,
    AssistantMode selectedMode,
  ) {
    final chart = _isChartCategory(text);
    final divination = _isDivinationCategory(text);
    if (!chart && !divination) return null;
    final mode = selectedMode == AssistantMode.automatic
        ? AssistantMode.metaphysics
        : selectedMode;
    if (chart && divination) {
      return AssistantDispatchDecision(
        mode: mode,
        clarification: '你同时提到了排盘和起卦工具；请明确要使用哪一种具体工具。',
        expectsToolSelection: true,
        candidateTools: _boundedCandidates([
          AssistantToolRouter.ziwei,
          AssistantToolRouter.bazi,
          AssistantToolRouter.yijing,
          AssistantToolRouter.xiaoliuren,
          AssistantToolRouter.meihua,
        ]),
        allowModelSelection: false,
      );
    }
    return AssistantDispatchDecision(
      mode: mode,
      clarification: chart
          ? '你想使用哪一种排盘工具：紫微斗数，还是八字四柱？'
          : '你想使用哪一种起卦工具：易经、小六壬，还是梅花易数？',
      expectsToolSelection: true,
      candidateTools: _boundedCandidates(chart
          ? [AssistantToolRouter.ziwei, AssistantToolRouter.bazi]
          : [
              AssistantToolRouter.yijing,
              AssistantToolRouter.xiaoliuren,
              AssistantToolRouter.meihua,
            ]),
      allowModelSelection: false,
    );
  }

  static bool _isDosageConversionRequest(String query) {
    final hasQuantityAndUnit = RegExp(
      r'(?:\d+(?:\.\d+)?|半|[零〇一二两三四五六七八九十]+)\s*'
      r'(两|铢|斤|石|钱|升|合|圭|撮|尺|寸)',
    ).hasMatch(query);
    final hasConversionAction = RegExp(
      r'(换算|转换|折合|换成|折为|多少克|多少毫升|多少厘米)',
    ).hasMatch(query);
    return hasQuantityAndUnit && hasConversionAction;
  }

  static String _formatDateGroups(RegExpMatch match) =>
      match.group(1)!.padLeft(4, '0') +
      '-' +
      match.group(2)!.padLeft(2, '0') +
      '-' +
      match.group(3)!.padLeft(2, '0');

  static Set<String> _extractCalendarDates(String query) {
    final dates = <String>{};
    for (final match in _isoDatePattern.allMatches(query)) {
      dates.add(_formatDateGroups(match));
    }
    for (final match in _chineseDatePattern.allMatches(query)) {
      dates.add(_formatDateGroups(match));
    }
    return dates;
  }

  static int? _parseChineseNumber(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return null;
    final ascii = int.tryParse(value);
    if (ascii != null) return ascii;
    if (value == '十') return 10;
    if (value.contains('十')) {
      final parts = value.split('十');
      if (parts.length != 2) return null;
      final tens = parts[0].isEmpty ? 1 : _chineseDigits[parts[0]];
      final ones = parts[1].isEmpty ? 0 : _chineseDigits[parts[1]];
      if (tens == null || ones == null) return null;
      return tens * 10 + ones;
    }
    if (value.length == 1) return _chineseDigits[value];
    return null;
  }

  static double? _parseQuantityNumber(String raw) {
    final value = raw.trim();
    if (value == '半') return 0.5;
    final ascii = double.tryParse(value);
    if (ascii != null) return ascii;
    return _parseChineseNumber(value)?.toDouble();
  }

  static String _formatQuantityValue(double value) {
    if (value == value.roundToDouble()) return value.round().toString();
    return value.toString();
  }

  static Map<String, String> _parseDosageQuantity(
    String query,
    String unitPattern,
  ) {
    final matches = RegExp(
      r'(半|[零〇一二两三四五六七八九十]+|\d+(?:\.\d+)?)\s*' +
          unitPattern +
          r'\s*(半)?',
    ).allMatches(query).toList(growable: false);
    if (matches.length > 1) {
      return const {'unit': 'AMBIGUOUS_UNIT_SELECTION'};
    }
    if (matches.length != 1) return const {};
    final match = matches.single;
    final base = _parseQuantityNumber(match.group(1)!);
    if (base == null || base <= 0) return const {};
    final value = match.group(3) != null ? base + 0.5 : base;
    return {
      'value': _formatQuantityValue(value),
      'unit': match.group(2)!,
    };
  }

  static String? _normalizeClockHourMinute({
    required String hourRaw,
    required int minute,
    String? period,
  }) {
    final hour = _parseChineseNumber(hourRaw);
    if (hour == null) return null;
    var normalized = hour;
    final isAfternoon = period == '下午' || period == '傍晚' || period == '晚上' ||
        period == '今晚';
    if (isAfternoon && normalized >= 1 && normalized < 12) {
      normalized += 12;
    } else if (period == '凌晨' && normalized == 12) {
      normalized = 0;
    }
    if (normalized < 0 || normalized > 23 || minute < 0 || minute > 59) {
      return null;
    }
    return normalized.toString().padLeft(2, '0') +
        ':' +
        minute.toString().padLeft(2, '0');
  }

  static Set<String> _extractClockTimes(String query) {
    final times = <String>{};
    final hasBirthContext =
        RegExp(r'出生|时间|时刻|钟表|生于').hasMatch(query);
    for (final match in _clockTimePattern.allMatches(query)) {
      final hourRaw = match.group(2)!;
      final period = match.group(1);
      final isAsciiHour = RegExp(r'^[0-9]+$').hasMatch(hourRaw);
      final hasExplicitMinute =
          match.group(3) != null ||
          match.group(4) != null ||
          match.group(5) != null;
      // Avoid reading ordinary phrases such as "有一点不舒服" as 01:00.
      if (!isAsciiHour &&
          period == null &&
          !hasExplicitMinute &&
          !hasBirthContext) {
        continue;
      }
      var minute = 0;
      if (match.group(3) != null) {
        minute = int.parse(match.group(3)!);
      } else if (match.group(4) != null) {
        minute = 30;
      } else if (match.group(5) != null) {
        final parsedMinute = _parseChineseNumber(match.group(5)!);
        if (parsedMinute == null || parsedMinute < 0 || parsedMinute > 59) {
          continue;
        }
        minute = parsedMinute;
      }
      final normalized = _normalizeClockHourMinute(
        hourRaw: hourRaw,
        minute: minute,
        period: period,
      );
      if (normalized != null) times.add(normalized);
    }
    return times;
  }

  static String? _relativeCalendarDate(
    String query, {
    bool includeNow = true,
  }) {
    final hasTomorrow =
        query.contains('明天') || query.contains('明日');
    final hasAfterTomorrow = query.contains('后天');
    final hasYesterday =
        query.contains('昨天') || query.contains('昨日');
    final hasToday = query.contains('今天') ||
        query.contains('今日') ||
        (includeNow && query.contains('现在'));
    if (!hasTomorrow && !hasAfterTomorrow && !hasYesterday && !hasToday) {
      return null;
    }
    final now = DateTime.now();
    final offset = hasTomorrow
        ? 1
        : hasAfterTomorrow
            ? 2
            : hasYesterday
                ? -1
                : 0;
    final date = DateTime(now.year, now.month, now.day + offset);
    return date.year.toString().padLeft(4, '0') +
        '-' +
        date.month.toString().padLeft(2, '0') +
        '-' +
        date.day.toString().padLeft(2, '0');
  }

  static String? _extractGender(String query) {
    final hasMale = query.contains('男性') || query.contains('男');
    final hasFemale = query.contains('女性') || query.contains('女');
    if (hasMale == hasFemale) return null;
    return hasMale ? 'male' : 'female';
  }

  /// Birth-slot birthplace extraction for Bazi/Ziwei/Guansha. Keeps the
  /// existing evidence boundary for free-form narratives such as
  /// "我在上海市出生" (handled by E4B slot extraction), while still accepting
  /// explicit labels and a bare place answer to the birthplace follow-up.
  static String? _extractStrictBirthplace(String query) {
    final labelled = RegExp(
      r'(?:(?:出生地点|出生地|出生城市)\s*(?:是|为|在|于)?\s*[：:]?\s*|'
      r'出生\s*[：:]\s*)([^,，;；。\n]+)',
    ).firstMatch(query);
    if (labelled != null) {
      final place = labelled.group(1)!.trim();
      if (place.isNotEmpty) return place;
    }
    final born = RegExp(
      r'(?:出生于|出生在)\s*([^,，;；。\n]+)',
    ).firstMatch(query);
    if (born != null) {
      final place = born.group(1)!.trim();
      if (place.isNotEmpty) return place;
    }
    final trimmed = query.trim();
    if (RegExp(r'^[\u4e00-\u9fa5]{2,10}(?:市|区|县|省|州|旗|镇)$')
        .hasMatch(trimmed)) {
      return trimmed;
    }
    return null;
  }

  static const _learningCues = [
    '什么是',
    '是什么',
    '介绍一下',
    '讲讲',
    '解释',
    '怎么理解',
    '如何理解',
    '有什么区别',
    '区别是什么',
    '原文',
    '出处',
    '条文',
    '学习',
    '教学',
    '课程',
    '想了解',
    '了解一下',
    '概念',
    '理论',
    '原理',
    '历史背景',
    '发展史',
    '沿革',
    '组成',
    '功效',
    '归经',
    '穴位定位',
    '病机',
  ];

  // General factual questions about a registered metaphysics domain should use
  // the metaphysics model prompt, not the TCM-only local knowledge retriever.
  // Explicit study, theory, and source-text requests remain in learning mode.
  static const _metaphysicsKnowledgeCues = [
    '什么是',
    '是什么',
    '分别是什么',
    '什么含义',
    '含义',
    '什么意思',
    '代表什么',
    '象征什么',
    '介绍一下',
    '讲讲',
    '解释',
    '怎么理解',
    '如何理解',
    '有什么区别',
    '区别是什么',
    '想了解',
    '了解一下',
    '学习',
    '系统学习',
    '教学',
    '课程',
    '概念',
    '原理',
    '历史背景',
    '发展史',
    '沿革',
    '原文',
    '出处',
    '条文',
    '属性',
    '五行',
    '方位',
    '吉凶',
  ];

  // A lone Xiaoliuren palace name is a metaphysics topic even when the
  // question has no generic learning cue such as “是什么” or “解释”.
  static const _xiaoliurenPalaceCues = [
    '大安',
    '留连',
    '速喜',
    '赤口',
    '小吉',
    '空亡',
  ];

  // Require a clear user action before allowing a knowledge question to enter
  // a deterministic metaphysics tool. Explaining a charting concept alone must
  // not be mistaken for a request to create a chart.
  static bool _hasExplicitMetaphysicsExecutionIntent(String text) {
    final prefixedRequest = RegExp(
      r'(?:请帮我|帮我|给我|我要|我想)(?:用.{1,8})?(?:排.{0,8}(?:盘|命盘)|起.{0,8}(?:卦|课)|推算|计算|算一下)',
    ).hasMatch(text);
    if (prefixedRequest) return true;
    // Compound request: execute a tool and then explain its result
    // ("帮我排八字并解释", "紫微斗数排盘并解释十四主星", "推算五运六气，然后解释").
    final compoundRequest = RegExp(
      r'(?:排.{0,8}(?:盘|命盘|八字|四柱|紫微|紫薇|斗数)|起.{0,8}(?:卦|课)|推算|计算|算一下|算一卦|起一卦|摇一卦|占一卦|排一卦|排卦|卜卦)'
      r'[^。；;\n]{0,16}?'
      r'(?:并|然后|再|同时|顺便|还要|也要|并且|[，,])'
      r'[^。；;\n]{0,6}?'
      r'(?:解释|说明|分析|讲解|解读|看看|看一下)',
    ).hasMatch(text);
    if (compoundRequest) return true;
    return const [
      '按时间起卦',
      '根据时间起卦',
      '按当前时间起卦',
    ].any(text.contains);
  }

  // These are ordinary intent-routing cues. They keep personal health narratives
  // out of metaphysics/tool-selection classification; they do not assess urgency
  // or create a clinical safety gate.
  static const _symptomCues = [
    '头痛',
    '头晕',
    '不舒服',
    '难受',
    '不适',
    '疼痛',
    '发热',
    '恶寒',
    '咳嗽',
    '咽痛',
    '胸闷',
    '胸痛',
    '呼吸困难',
    '喘不上气',
    '意识障碍',
    '意识不清',
    '突发偏瘫',
    '偏瘫',
    '言语障碍',
    '说话不清',
    '大量出血',
    '自伤风险',
    '想伤害自己',
    '腹痛',
    '腹胀',
    '腹泻',
    '便秘',
    '口苦',
    '口干',
    '失眠',
    '心悸',
    '乏力',
    '恶心',
    '呕吐',
    '尿频',
    '尿痛',
    '关节痛',
    '出汗',
    '怕冷',
    '怕热',
  ];

  static bool shouldExcludeFromIntentModel(String query) {
    final text = query.trim();
    return text.isNotEmpty &&
        (_symptomCues.any(text.contains) ||
            _personalContextCues.any(text.contains));
  }

  /// E4B may only help with a missing Bazi slot when the user's text
  /// contains a concrete cue for that field. Empty requests stay deterministic,
  /// and personal symptom narratives never enter this nonclinical extractor.
  static bool shouldUseBaziSlotModel(
    String query,
    Set<String> missingKeys,
  ) {
    final text = query.trim();
    if (text.isEmpty ||
        text.length > 2000 ||
        missingKeys.isEmpty ||
        _symptomCues.any(text.contains)) {
      return false;
    }
    if (missingKeys.contains('birth_date') &&
        !text.contains('农历') &&
        !text.contains('阴历') &&
        RegExp(
          r'\d{4}(?:年\d{1,2}月\d{1,2}[日号]?|[-/]\d{1,2}[-/]\d{1,2})',
        ).hasMatch(text)) {
      return true;
    }
    if (missingKeys.contains('birth_time') &&
        RegExp(
          r'(?:凌晨|清晨|早晨|早上|上午|中午|下午|傍晚|晚上)?\s*'
          r'[0-9零〇一二两三四五六七八九十]{1,3}(?:点|时)',
        ).hasMatch(text)) {
      return true;
    }
    if (missingKeys.contains('gender') &&
        text.contains('男') != text.contains('女')) {
      return true;
    }
    if (missingKeys.contains('birthplace') &&
        RegExp(
          r'(?:出生地|出生地点|出生于|出生在|生于|在[^，,。；;]{1,24}出生)',
        ).hasMatch(text)) {
      return true;
    }
    return false;
  }

  static AssistantToolArguments argumentsFor(
    AssistantToolDefinition tool,
    String query,
  ) {
    final values = <String, String>{};
    if (tool.id == 'shousheng_debt') {
      // The two local tables have different source-system conventions.
      // Never infer a method from an omitted choice or silently default to
      // the page's initial selection.
      final methods = <String>{
        if (query.contains('禄库受生经') ||
            query.contains('禄库受生') ||
            query.contains('禄库'))
          'luku',
        if (query.contains('五斗金章') || query.contains('五斗')) 'wudou',
      };
      if (methods.length == 1) {
        values['method'] = methods.single;
      } else if (methods.length > 1) {
        values['method'] = 'AMBIGUOUS_METHOD_SELECTION';
      }

      if (query.contains('农历') || query.contains('阴历')) {
        values['birth_date'] = 'LUNAR_DATE_NOT_SUPPORTED';
      } else {
        final dateMatches = _extractCalendarDates(query);
        if (dateMatches.length == 1) {
          values['birth_date'] = dateMatches.single;
        } else if (dateMatches.length > 1) {
          values['birth_date'] = 'AMBIGUOUS_DATE_SELECTION';
        }
      }

      final timeMatches = _extractClockTimes(query);
      if (timeMatches.length == 1) {
        values['birth_time'] = timeMatches.single;
      } else if (timeMatches.length > 1) {
        values['birth_time'] = 'AMBIGUOUS_TIME_SELECTION';
      }
    } else if (tool.id == 'dream') {
      final marker = RegExp(r'(?:梦见|梦到|梦里有?|梦境(?:是|里)?|做梦(?:时)?)')
          .firstMatch(query);
      final detail = marker == null ? '' : query.substring(marker.end);
      final meaningfulDetail = detail.replaceAll(
        RegExp(r'(?:补充梦境细节|帮我|麻烦|请|解梦|解读|解释|分析|一下|什么意思|是什么意思|怎么理解|代表什么|一个|一条|一只|一群|很多|看到|看见|出现|我|是|被|有|了|的)'),
        '',
      ).replaceAll(RegExp(r'[，,。.!！?？；;：:、()（）“”"‘’·\s]+'), '');
      if (meaningfulDetail.isNotEmpty) {
        values['dream_text'] = query.trim();
      }
    } else if (tool.id == 'solar_terms') {
      final matches = AssistantToolRouter.solarTermNames
          .where(query.contains)
          .toList(growable: false);
      if (matches.length == 1) {
        values['term'] = matches.single;
      }
    } else if (tool.id == 'dosage') {
      const unitPattern = r'(两|铢|斤|石|钱|升|合|圭|撮|尺|寸)';
      final convertedValues = _parseDosageQuantity(query, unitPattern);
      values.addAll(convertedValues);
      if (!values.containsKey('unit') &&
          !values.containsKey('value')) {
        final labelledValue = RegExp(
          r'(?:数值|数量|换算数值|输入)\s*(?:是|为)?\s*[：:]?\s*'
          r'(\d+(?:\.\d+)?|半|[零〇一二两三四五六七八九十]+)',
        ).firstMatch(query);
        final labelledUnit = RegExp(
          r'(?:原始单位|输入单位|单位)\s*(?:是|为)?\s*[：:]?\s*' + unitPattern,
        ).firstMatch(query);
        if (labelledValue != null) {
          final parsed = _parseQuantityNumber(labelledValue.group(1)!);
          if (parsed != null) {
            values['value'] = _formatQuantityValue(parsed);
          }
        }
        if (labelledUnit != null) values['unit'] = labelledUnit.group(1)!;
        if (!values.containsKey('value') || !values.containsKey('unit')) {
          final trimmed = query.trim();
          // Bare follow-up answers: "两" is the input unit, not numeral 2.
          if (!values.containsKey('unit') &&
              DosageConversionService.supportedUnits.contains(trimmed)) {
            values['unit'] = trimmed;
          } else if (!values.containsKey('value') &&
              RegExp(r'^\d+(?:\.\d+)?$').hasMatch(trimmed)) {
            values['value'] = trimmed;
          } else if (!values.containsKey('value') &&
              RegExp(r'^(?:半|[零〇一二三四五六七八九十]+)$')
                  .hasMatch(trimmed)) {
            final parsed = _parseQuantityNumber(trimmed);
            if (parsed != null) {
              values['value'] = _formatQuantityValue(parsed);
            }
          }
        }
      }

      final standards = <String>[
        if (query.contains('汉制')) 'han',
        if (query.contains('台制')) 'taiwan',
        if (query.contains('唐制')) 'tang',
      ];
      if (standards.length == 1) {
        values['standard'] = standards.single;
      } else if (standards.length > 1) {
        values['standard'] = 'AMBIGUOUS_STANDARD_SELECTION';
      }
    } else if (tool.id == 'ziwu_liuzhu') {
      final dateValues = _extractCalendarDates(query);
      if (dateValues.length == 1) {
        final date = dateValues.single;
        final parts = date.split('-').map(int.parse).toList(growable: false);
        final parsed = DateTime(parts[0], parts[1], parts[2]);
        values['date'] = parsed.year == parts[0] &&
                parsed.month == parts[1] &&
                parsed.day == parts[2] &&
                parts[0] >= 1900 &&
                parts[0] <= 2100
            ? date
            : 'INVALID_DATE';
      } else if (dateValues.length > 1) {
        values['date'] = 'AMBIGUOUS_DATE_SELECTION';
      }

      final timeValues = _extractClockTimes(query);
      if (timeValues.length == 1) {
        values['time'] = timeValues.single;
      } else if (timeValues.length > 1) {
        values['time'] = 'AMBIGUOUS_TIME_SELECTION';
      } else if (RegExp(r'(\d{1,2}点|上午|下午|晚上|早上|凌晨|今晚|今早|午时|子时|酉时)')
          .hasMatch(query)) {
        values['time'] = 'UNPARSED_TIME';
      }
      if (dateValues.isEmpty) {
        // Relative dates resolve to the device-local calendar date, matching
        // almanac/yunqi/xiaoliuren/meihua. "现在" alone stays empty so the App
        // injects the exact execution time at the boundary.
        final relative = _relativeCalendarDate(query, includeNow: false);
        if (relative != null) {
          values['date'] = relative;
        } else if (RegExp(r'(\d{4}年|\d{4}[-/])').hasMatch(query)) {
          values['date'] = 'UNPARSED_DATE';
        }
      }
    } else if (tool.id == 'xiaoliuren') {
      final dates = _extractCalendarDates(query);
      if (query.contains('农历') || query.contains('阴历')) {
        values['date'] = 'LUNAR_DATE_NOT_SUPPORTED';
      } else if (dates.length > 1) {
        values['date'] = 'AMBIGUOUS_DATE_SELECTION';
      } else if (dates.length == 1) {
        values['date'] = dates.single;
      } else if (dates.isEmpty &&
          (query.contains('今天') || query.contains('今日') ||
              query.contains('明天') || query.contains('明日') ||
              query.contains('昨天') || query.contains('昨日'))) {
        final offset =
            query.contains('明天') || query.contains('明日') ? 1 :
            query.contains('昨天') || query.contains('昨日') ? -1 : 0;
        final now = DateTime.now();
        final date = DateTime(now.year, now.month, now.day + offset);
        values['date'] = '${date.year.toString().padLeft(4, '0')}-'
            '${date.month.toString().padLeft(2, '0')}-'
            '${date.day.toString().padLeft(2, '0')}';
      }
      final hours = AssistantToolRouter.xiaoliurenHourBranches
          .where(query.contains)
          .toList(growable: false);
      if (hours.length > 1) {
        values['hour'] = 'AMBIGUOUS_HOUR_SELECTION';
      } else if (hours.length == 1) {
        values['hour'] = hours.single;
      }
      final requestsDuoneng = query.contains('多能鄙事');
      final requestsCommon =
          query.contains('通行掌诀') || query.contains('通行口径');
      if (requestsDuoneng && requestsCommon) {
        values['rule'] = 'AMBIGUOUS_RULE_SELECTION';
      } else if (requestsDuoneng != requestsCommon) {
        values['rule'] = requestsDuoneng ? 'duoneng' : 'common';
      }
    } else if (tool.id == 'yijing') {
      final methods = <String>[];
      if (RegExp(r'(铜钱摇卦|摇铜钱|铜钱起卦)').hasMatch(query)) {
        methods.add('coins');
      }
      if (RegExp(r'(手动选卦|手动起卦|手动指定上下卦|静卦|动爻)').hasMatch(query) ||
          RegExp(r'(?:上卦|下卦)\s*(?:是|为)?\s*[：:]?\s*(?:乾|兑|離|离|震|巽|坎|艮|坤|[1-8])').hasMatch(query)) {
        methods.add('manual');
      }
      if (RegExp(r'(按当前时间.{0,6}起卦|当前时间起卦|按现在(?:的)?时间起卦|按当前时刻起卦|现在起卦|此刻起卦)').hasMatch(query)) {
        methods.add('time');
      }
      final numberPair = RegExp(
        r'(?:用|数字)?\s*(\d+)\s*(?:和|与|、|，|,)\s*(\d+)',
      ).firstMatch(query);
      if (query.contains('数字起卦') || query.contains('用数字') ||
          RegExp(r'(第一数|第二数|上卦数|下卦数)').hasMatch(query) ||
          numberPair != null) {
        methods.add('number');
      }
      final uniqueMethods = methods.toSet().toList(growable: false);
      if (uniqueMethods.length == 1) {
        values['method'] = uniqueMethods.single;
      } else if (uniqueMethods.length > 1) {
        values['method'] = 'AMBIGUOUS_METHOD_SELECTION';
      }

      if (uniqueMethods.contains('number')) {
        final first = RegExp(
          r'(?:第一数|上卦数)\s*(?:是|为)?\s*[：:]?\s*(\d+)',
        ).firstMatch(query);
        final second = RegExp(
          r'(?:第二数|下卦数)\s*(?:是|为)?\s*[：:]?\s*(\d+)',
        ).firstMatch(query);
        if (first != null) {
          values['first'] = first.group(1)!;
        }
        if (second != null) {
          values['second'] = second.group(1)!;
        }
        if ((first == null || second == null) && numberPair != null) {
          values['first'] ??= numberPair.group(1)!;
          values['second'] ??= numberPair.group(2)!;
        }
      } else if (uniqueMethods.contains('manual')) {
        String? trigramValue(RegExp expression) {
          final match = expression.firstMatch(query);
          if (match == null) return null;
          final raw = match.group(1)!;
          return AssistantToolRouter.yiJingTrigramNumbers[raw]?.toString() ?? raw;
        }

        final upper = trigramValue(RegExp(
          r'上卦\s*(?:是|为)?\s*[：:]?\s*(乾|兑|離|离|震|巽|坎|艮|坤|[1-8])',
        ));
        final lower = trigramValue(RegExp(
          r'下卦\s*(?:是|为)?\s*[：:]?\s*(乾|兑|離|离|震|巽|坎|艮|坤|[1-8])',
        ));
        if (upper != null) values['upper'] = upper;
        if (lower != null) values['lower'] = lower;
        if (query.contains('静卦') || query.contains('六爻皆静')) {
          values['moving'] = '0';
        } else {
          final moving = RegExp(
            r'(?:动爻\s*[：:]?\s*(?:是|为)?\s*|第\s*)([0-6])\s*爻?(?:动)?',
          ).firstMatch(query);
          if (moving != null) values['moving'] = moving.group(1)!;
        }
      }
      // For time and coin modes, only the App injects the actual local clock
      // or six random outcomes at the execution boundary.
    } else if (tool.id == 'chenggu') {
      final dateValues = _extractCalendarDates(query);
      if (query.contains('农历') || query.contains('阴历')) {
        values['birth_date'] = 'LUNAR_DATE_NOT_SUPPORTED';
      } else if (dateValues.length > 1) {
        values['birth_date'] = 'AMBIGUOUS_DATE_SELECTION';
      } else if (dateValues.length == 1) {
        values['birth_date'] = dateValues.single;
      }

      final timeValues = _extractClockTimes(query);
      if (timeValues.length > 1) {
        values['birth_time'] = 'AMBIGUOUS_TIME_SELECTION';
      } else if (timeValues.length == 1) {
        values['birth_time'] = timeValues.single;
      }
    } else if (tool.id == 'huangdi_siji') {
      final dateValues = _extractCalendarDates(query);
      if (query.contains('农历') || query.contains('阴历')) {
        values['birth_date'] = 'LUNAR_DATE_NOT_SUPPORTED';
      } else if (dateValues.length > 1) {
        values['birth_date'] = 'AMBIGUOUS_DATE_SELECTION';
      } else if (dateValues.length == 1) {
        values['birth_date'] = dateValues.single;
      }

      final timeValues = _extractClockTimes(query);
      if (timeValues.length > 1) {
        values['birth_time'] = 'AMBIGUOUS_TIME_SELECTION';
      } else if (timeValues.length == 1) {
        values['birth_time'] = timeValues.single;
      }
    } else if (tool.id == 'guansha') {
      // Guansha uses the same explicit birth-slot grammar as Bazi; reuse the
      // deterministic parser without invoking E4B or converting lunar dates.
      values.addAll(argumentsFor(AssistantToolRouter.bazi, query).values);
    } else if (tool.id == 'bazi') {
      final dateValues = _extractCalendarDates(query);
      final dateIsLunar = query.contains('农历') || query.contains('阴历');
      if (!dateIsLunar && dateValues.length > 1) {
        values['birth_date'] = 'AMBIGUOUS_DATE_SELECTION';
      } else if (!dateIsLunar && dateValues.length == 1) {
        values['birth_date'] = dateValues.single;
      }
      final timeValues = <String>{
        for (final match in RegExp(r'(\d{1,2}):(\d{2})').allMatches(query))
          '${match.group(1)!.padLeft(2, '0')}:${match.group(2)}',
      };
      if (timeValues.length > 1) {
        values['birth_time'] = 'AMBIGUOUS_TIME_SELECTION';
      } else if (timeValues.length == 1) {
        values['birth_time'] = timeValues.single;
      }
      final gender = _extractGender(query);
      if (gender != null) values['gender'] = gender;
      final place = _extractStrictBirthplace(query);
      if (place != null && place.isNotEmpty) values['birthplace'] = place;
    } else if (tool.id == 'ziwei') {
      final dateValues = _extractCalendarDates(query);
      final dateIsLunar = query.contains('农历') || query.contains('阴历');
      if (dateIsLunar) {
        values['birth_date'] = 'LUNAR_DATE_NOT_SUPPORTED';
      } else if (dateValues.length > 1) {
        values['birth_date'] = 'AMBIGUOUS_DATE_SELECTION';
      } else if (dateValues.length == 1) {
        values['birth_date'] = dateValues.single;
      }
      final timeValues = <String>{
        for (final match in RegExp(r'(\d{1,2}):(\d{2})').allMatches(query))
          '${match.group(1)!.padLeft(2, '0')}:${match.group(2)}',
      };
      if (timeValues.length > 1) {
        values['birth_time'] = 'AMBIGUOUS_TIME_SELECTION';
      } else if (timeValues.length == 1) {
        values['birth_time'] = timeValues.single;
      }
      final gender = _extractGender(query);
      if (gender != null) values['gender'] = gender;
      final place = _extractStrictBirthplace(query);
      if (place != null && place.isNotEmpty) values['birthplace'] = place;
    } else if (tool.id == 'meihua') {
      final isTime = query.contains('时间起卦') || query.contains('按时间起卦');
      final isRandom = query.contains('随机起卦');
      final firstLabel =
          RegExp(r'(?:第一数|上卦数)\s*[：:]?\s*(\d{1,10})').firstMatch(query);
      final secondLabel =
          RegExp(r'(?:第二数|下卦数)\s*[：:]?\s*(\d{1,10})').firstMatch(query);
      final pair = firstLabel == null && secondLabel == null
          ? RegExp(
              r'(?:用|以)?\s*(\d{1,10})\s*(?:和|与|及|、|，|,)\s*(\d{1,10})',
            ).firstMatch(query)
          : null;
      final isNumber = query.contains('数字起卦') ||
          firstLabel != null ||
          secondLabel != null ||
          pair != null;
      final methodSignals = [
        if (isTime) 'time',
        if (isRandom) 'random',
        if (isNumber) 'number',
      ];

      // Method selection and simple slots are deterministic. Never infer a
      // number from an unrelated date, age, or other text.
      if (methodSignals.length > 1) {
        values['method'] = 'AMBIGUOUS_METHOD_SELECTION';
      } else if (methodSignals.length == 1) {
        values['method'] = methodSignals.single;
      }
      if (firstLabel != null) values['first'] = firstLabel.group(1)!;
      if (secondLabel != null) values['second'] = secondLabel.group(1)!;
      if (pair != null) {
        values['first'] = pair.group(1)!;
        values['second'] = pair.group(2)!;
      }

      const branches = ['子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥'];
      final shouldCollectTime = values['method'] == 'time' ||
          values['method'] == null;
      String? explicitBranch;
      if (shouldCollectTime) {
        for (final branch in branches) {
          if (query.contains('${branch}时')) {
            explicitBranch = branch;
            break;
          }
        }
      }
      if (explicitBranch != null) {
        values['hour_branch'] = explicitBranch;
      } else if (shouldCollectTime) {
        final clockTimes = _extractClockTimes(query);
        if (clockTimes.isNotEmpty) {
          final hour = int.parse(clockTimes.first.substring(0, 2));
          values['hour_branch'] = branches[((hour + 1) ~/ 2) % 12];
        }
      }

      final dates = _extractCalendarDates(query);
      if (query.contains('农历') || query.contains('阴历')) {
        // Preserve an explicit unsupported calendar basis as invalid input;
        // the caller must clarify instead of silently substituting today's date.
        values['date'] = 'LUNAR_DATE_NOT_SUPPORTED';
      } else if (dates.length > 1) {
        values['date'] = 'AMBIGUOUS_DATE_SELECTION';
      } else if (dates.length == 1) {
        values['date'] = dates.single;
      } else if (query.contains('明天') || query.contains('明日') ||
          query.contains('昨天') || query.contains('昨日') ||
          query.contains('今天') || query.contains('今日')) {
        final offset =
            query.contains('明天') || query.contains('明日')
                ? 1
                : query.contains('昨天') || query.contains('昨日')
                    ? -1
                    : 0;
        final now = DateTime.now();
        final date = DateTime(now.year, now.month, now.day + offset);
        values['date'] = '${date.year.toString().padLeft(4, '0')}-'
            '${date.month.toString().padLeft(2, '0')}-'
            '${date.day.toString().padLeft(2, '0')}';
      }
    } else if (tool.id == 'yunqi' || tool.id == 'almanac') {
      final dates = _extractCalendarDates(query);
      if (dates.length > 1) {
        values['date'] = 'AMBIGUOUS_DATE_SELECTION';
      } else if (dates.length == 1) {
        // Preserve the normalized token; the execution boundary validates the
        // actual calendar date so invalid input cannot silently become another date.
        values['date'] = dates.single;
      } else {
        final relative = _relativeCalendarDate(query);
        if (relative != null) {
          values['date'] = relative;
        } else if (tool.id == 'almanac') {
          // Daily almanac defaults to the device's local calendar day.
          final now = DateTime.now();
          values['date'] = '${now.year.toString().padLeft(4, '0')}-'
              '${now.month.toString().padLeft(2, '0')}-'
              '${now.day.toString().padLeft(2, '0')}';
        }
      }
    }
    return AssistantToolArguments(toolId: tool.id, values: values);
  }

  static const _nonValueSentinels = {
    'AMBIGUOUS_DATE_SELECTION',
    'AMBIGUOUS_TIME_SELECTION',
    'AMBIGUOUS_HOUR_SELECTION',
    'AMBIGUOUS_RULE_SELECTION',
    'AMBIGUOUS_METHOD_SELECTION',
    'AMBIGUOUS_UNIT_SELECTION',
    'AMBIGUOUS_STANDARD_SELECTION',
    'LUNAR_DATE_NOT_SUPPORTED',
    'INVALID_DATE',
    'UNPARSED_DATE',
    'UNPARSED_TIME',
  };

  /// True when [value] is absent or is an internal ambiguity/invalidity
  /// sentinel. UI prompts must never echo such sentinel tokens as recognized
  /// user input.
  static bool isMissingOrSentinelValue(String? value) {
    final raw = value?.trim() ?? '';
    return raw.isEmpty || _nonValueSentinels.contains(raw);
  }

  static AssistantToolParameter? _parameterByKey(
    AssistantToolDefinition tool,
    String key,
  ) {
    for (final parameter in tool.parameters) {
      if (parameter.key == key) return parameter;
    }
    return null;
  }

  /// Return only the single most important missing required parameter for
  /// [tool]. Follow-ups ask one focused question at a time instead of dumping
  /// every missing field into one message.
  static AssistantToolParameter? primaryMissingParameter(
    AssistantToolDefinition tool,
    Map<String, String> values,
  ) {
    bool missing(String key) => isMissingOrSentinelValue(values[key]);

    switch (tool.id) {
      case 'yijing':
        final method = values['method']?.trim() ?? '';
        if (method.isEmpty || _nonValueSentinels.contains(method)) {
          return _parameterByKey(tool, 'method');
        }
        if (method == 'number') {
          if (missing('first')) return _parameterByKey(tool, 'first');
          if (missing('second')) return _parameterByKey(tool, 'second');
        } else if (method == 'manual') {
          if (missing('upper')) return _parameterByKey(tool, 'upper');
          if (missing('lower')) return _parameterByKey(tool, 'lower');
          if (missing('moving')) return _parameterByKey(tool, 'moving');
        }
        return null;
      case 'meihua':
        final method = values['method']?.trim() ?? '';
        if (method.isEmpty || _nonValueSentinels.contains(method)) {
          return _parameterByKey(tool, 'method');
        }
        if (method == 'number') {
          if (missing('first')) return _parameterByKey(tool, 'first');
          if (missing('second')) return _parameterByKey(tool, 'second');
        }
        return null;
      case 'dosage':
        if (missing('value')) return _parameterByKey(tool, 'value');
        if (missing('unit')) return _parameterByKey(tool, 'unit');
        final unit = values['unit']?.trim() ?? '';
        if (DosageConversionService.isWeightUnit(unit) &&
            missing('standard')) {
          return _parameterByKey(tool, 'standard');
        }
        return null;
      default:
        for (final parameter in tool.parameters) {
          if (parameter.isRequired && missing(parameter.key)) {
            return parameter;
          }
        }
        return null;
    }
  }

  /// A single focused follow-up question for [parameter] of [tool]. Only the
  /// requested field is mentioned so the user is not asked to fill a form.
  static String missingParameterPrompt(
    AssistantToolDefinition tool,
    AssistantToolParameter parameter,
  ) {
    switch (parameter.key) {
      case 'birth_date':
        return '请提供公历出生日期（YYYY-MM-DD），例如 1990-01-02。';
      case 'birth_time':
        return tool.id == 'ziwu_liuzhu'
            ? '请提供设备本地时刻（24 小时制 HH:mm），例如 10:30。'
            : '请提供出生地当地钟表时间（24 小时制 HH:mm），例如 08:30。';
      case 'gender':
        return '请提供性别：男，或女。';
      case 'birthplace':
        return '请提供能在 App 城市目录中唯一识别的出生城市或区县，例如 上海市。';
      case 'value':
        return '请提供要换算的数值，例如 1.5。';
      case 'unit':
        return '请提供原始单位，例如 两、铢、斤、石、钱、升、合、圭、撮、尺、寸。';
      case 'standard':
        return '请选择重量度量标准：汉制、台制或唐制。';
      case 'date':
        return '请提供公历日期（YYYY-MM-DD），例如 2026-11-14。';
      case 'time':
        return '请提供 24 小时制时刻（HH:mm），例如 10:30。';
      case 'hour':
        return '请选择一个时辰，例如 午时。';
      case 'rule':
        return '请明确起课口径：通行掌诀，或多能鄙事（《多能鄙事》卷八）。';
      case 'method':
        return tool.id == 'meihua'
            ? '请先选择：数字起卦、时间起卦或随机起卦。'
            : '请选择起卦方式：数字起卦、按当前时间起卦、手动选卦，或铜钱摇卦。';
      case 'first':
        return tool.id == 'meihua'
            ? '请提供第一数（上卦，正整数）。'
            : '请提供第一数（非负整数）。';
      case 'second':
        return tool.id == 'meihua'
            ? '请提供第二数（下卦，正整数）。'
            : '请提供第二数（非负整数）。';
      case 'upper':
        return '请提供上卦（先天数 1–8，或乾、兑、离、震、巽、坎、艮、坤）。';
      case 'lower':
        return '请提供下卦（先天数 1–8，或乾、兑、离、震、巽、坎、艮、坤）。';
      case 'moving':
        return '请提供动爻（0–6）；静卦请明确说“静卦”。';
      case 'dream_text':
        return '请描述梦中实际出现的事物和具体情节，例如看到了什么、发生了什么。';
      case 'saved_chart_id':
        return '请回复命盘库列表中的记录 ID，或明确说“最近保存的”。';
      case 'chart_type':
        return '请选择排盘类型：八字，或紫微斗数。';
      default:
        return '请补充' + parameter.label + '。';
    }
  }

  /// Resolve an explicit navigation request ("打开五运六气", "进入经方剂量换算器")
  /// before explanatory or model-routing cues. The model must never produce a
  /// long explanation first when the user only asked the App to open a tool.
  static AssistantDispatchDecision? _explicitNavigationDecision(
    String text,
    AssistantMode selectedMode,
  ) {
    // An explicit "打开…/进入…" command is deterministic navigation in every
    // role. Learning-mode explanatory boundaries are preserved by the earlier
    // learning-cue checks and by non-navigation queries.
    final matches = AssistantToolRouter.matchExplicitNavigation(
      text,
      AssistantMode.automatic,
    );
    if (matches.isEmpty) return null;
    if (matches.length == 1) {
      final tool = matches.single;
      final effectiveMode = selectedMode == AssistantMode.automatic
          ? (tool.modes.contains(AssistantMode.metaphysics)
              ? AssistantMode.metaphysics
              : tool.modes.contains(AssistantMode.tools)
                  ? AssistantMode.tools
                  : AssistantMode.consultation)
          : selectedMode;
      return AssistantDispatchDecision(
        mode: effectiveMode,
        tool: tool,
        toolArguments: argumentsFor(tool, text),
      );
    }
    return AssistantDispatchDecision(
      mode: selectedMode == AssistantMode.automatic
          ? (matches.any((tool) => tool.modes.contains(AssistantMode.metaphysics))
              ? AssistantMode.metaphysics
              : AssistantMode.tools)
          : selectedMode,
      clarification:
          '你同时提出了多个工具（${matches.map((tool) => tool.title).join('、')}），请先选择一个执行。',
      expectsToolSelection: true,
      candidateTools: _boundedCandidates(matches),
      allowModelSelection: false,
    );
  }

  static AssistantDispatchDecision resolve({
    required String query,
    required AssistantMode selectedMode,
    AssistantMode? currentMode,
    bool pendingToolSelection = false,
    bool hasStructuredKnowledgeEntity = false,
    bool hasKnowledgeRetrievalResult = false,
  }) {
    final text = query.trim();
    if (text.isEmpty) {
      return AssistantDispatchDecision(mode: selectedMode);
    }

    // Cancelling a pending tool-choice clarification must work in every role,
    // not only automatic mode. Without this the metaphysics/tools/learning
    // pending-selection branch keeps asking the user to choose a tool.
    if (pendingToolSelection &&
        ['取消', '算了', '先不排', '不用了'].any(text.contains)) {
      return AssistantDispatchDecision(
        mode: currentMode ?? selectedMode,
        clarification: '已取消本次工具选择；尚未执行任何工具。',
      );
    }

    final explicitSolarTool =
        AssistantToolRouter.matchAll(text, selectedMode)
            .where((tool) => tool.id == 'solar_terms')
            .toList(growable: false);
    if (explicitSolarTool.length == 1) {
      final mentionedTerms = AssistantToolRouter.solarTermNames
          .where(text.contains)
          .toList(growable: false);
      if (mentionedTerms.length > 1) {
        return AssistantDispatchDecision(
          mode: selectedMode == AssistantMode.automatic
              ? AssistantMode.tools
              : selectedMode,
          clarification:
              '你同时提到了${mentionedTerms.join('、')}。一次只查询一个节气；请重新发送一个明确的节气名称，例如“查询立春养生”。尚未执行查询。',
        );
      }
      final asksForCurrentTerm = const [
        '当前节气',
        '今天的节气',
        '现在的节气',
        '今日节气',
        '今天节气',
      ].any(text.contains);
      if (mentionedTerms.isEmpty && !asksForCurrentTerm) {
        if (_hasStrongLearningCue(text)) {
          // A study question such as "学习节气养生" stays in Learning instead
          // of being intercepted by the term clarification.
        } else {
          return AssistantDispatchDecision(
            mode: selectedMode == AssistantMode.automatic
                ? AssistantMode.tools
                : selectedMode,
            clarification:
                '请明确要查询哪一个节气；也可以说“查询当前节气”。目前尚未执行查询。',
          );
        }
      }
    }

    final explicitXiaoliurenTools =
        AssistantToolRouter.matchAll(text, selectedMode)
            .where((tool) => tool.id == 'xiaoliuren')
            .toList(growable: false);
    if (explicitXiaoliurenTools.length == 1) {
      final isoDates = RegExp(
        r'(\d{4})[-/](\d{1,2})[-/](\d{1,2})',
      ).allMatches(text).toList(growable: false);
      final chineseDates = RegExp(
        r'(\d{4})年(\d{1,2})月(\d{1,2})日?',
      ).allMatches(text).toList(growable: false);
      final dateValues = [...isoDates, ...chineseDates]
          .map((match) =>
              '${match.group(1)!.padLeft(4, '0')}-'
              '${match.group(2)!.padLeft(2, '0')}-'
              '${match.group(3)!.padLeft(2, '0')}')
          .toSet();
      final dateCount = dateValues.length;
      final hourCount = AssistantToolRouter.xiaoliurenHourBranches
          .where(text.contains)
          .length;
      final requestsDuoneng = text.contains('多能鄙事');
      final requestsCommon =
          text.contains('通行掌诀') || text.contains('通行口径');
      final ruleCount = requestsDuoneng || requestsCommon
          ? (requestsDuoneng ? 1 : 0) + (requestsCommon ? 1 : 0)
          : 0;
      if (dateCount > 1 || hourCount > 1 || ruleCount > 1) {
        return AssistantDispatchDecision(
          mode: selectedMode == AssistantMode.automatic
              ? AssistantMode.metaphysics
              : selectedMode,
          clarification: dateCount > 1
              ? '你提供了多个公历日期，请明确本次起课使用哪一天；尚未执行。'
              : hourCount > 1
                  ? '你提到了多个时辰，请明确选择一个时辰；尚未执行。'
                  : '你提到了两种起课口径，请明确选择通行掌诀或《多能鄙事》卷八口径；尚未执行。',
        );
      }
    }

    if (selectedMode != AssistantMode.learning &&
        text.contains('开穴') &&
        text.contains('剂量换算') &&
        !_learningCues.any(text.contains)) {
      return AssistantDispatchDecision(
        mode: selectedMode == AssistantMode.automatic
            ? AssistantMode.tools
            : selectedMode,
        clarification: '你想使用子午流注/时辰开穴工具，还是经方剂量换算工具？',
        expectsToolSelection: true,
        candidateTools: _boundedCandidates([
          AssistantToolRouter.ziwu,
          AssistantToolRouter.dosage,
        ]),
        allowModelSelection: false,
      );
    }

    if (selectedMode != AssistantMode.automatic) {
      // The explicitly selected learning role is explanatory, not an execution
      // surface. A query such as “介绍医案检索方式” must not open the case page
      // merely because it contains a tool alias and an action word.
      if (selectedMode == AssistantMode.learning &&
          _learningCues.any(text.contains)) {
        return const AssistantDispatchDecision(mode: AssistantMode.learning);
      }
      final explicitNavigation =
          _explicitNavigationDecision(text, selectedMode);
      if (explicitNavigation != null) return explicitNavigation;
      if (selectedMode == AssistantMode.metaphysics &&
          (text.contains('梅花易数') || text.contains('梅花')) &&
          (text.contains('时间起卦') ||
              text.contains('按时间起卦') ||
              text.contains('随机起卦'))) {
        return AssistantDispatchDecision(
          mode: selectedMode,
          tool: AssistantToolRouter.meihua,
          toolArguments: argumentsFor(AssistantToolRouter.meihua, text),
        );
      }
      if (selectedMode != AssistantMode.learning &&
          _isDosageConversionRequest(text)) {
        return AssistantDispatchDecision(
          mode: selectedMode,
          tool: AssistantToolRouter.dosage,
          toolArguments: argumentsFor(AssistantToolRouter.dosage, text),
        );
      }
      // Learning mode keeps its explanatory boundary; every other manually
      // selected role can still dispatch an explicit registered tool action.
      final explicitMode = selectedMode == AssistantMode.learning
          ? AssistantMode.learning
          : AssistantMode.automatic;
      final explicitMatches =
          AssistantToolRouter.matchAll(text, explicitMode);
      if (explicitMatches.length == 1) {
        return AssistantDispatchDecision(
          mode: selectedMode,
          tool: explicitMatches.single,
          toolArguments: argumentsFor(explicitMatches.single, text),
        );
      }
      if (explicitMatches.length > 1) {
        return AssistantDispatchDecision(
          mode: selectedMode,
          clarification:
              '你同时提出了多个工具（${explicitMatches.map((tool) => tool.title).join('、')}），请先选择一个执行。',
          expectsToolSelection: true,
          candidateTools: _boundedCandidates(explicitMatches),
        );
      }
      if (selectedMode != AssistantMode.learning &&
          !_hasStrongLearningCue(text) &&
          _hasExplicitMetaphysicsExecutionIntent(text)) {
        final categoryClarification =
            _categoryClarification(text, selectedMode);
        if (categoryClarification != null) return categoryClarification;
      }
      final explicitlyRequestsDiagnosis = RegExp(
        r'(帮我|请帮我|给我)(?:做|进行)?(?:个|一次)?(诊断|辨证)|诊断一下|辨证一下',
      ).hasMatch(text);
      if (explicitlyRequestsDiagnosis) {
        return AssistantDispatchDecision(
          mode: AssistantMode.consultation,
          tool: AssistantToolRouter.structuredDiagnosis,
          toolArguments: AssistantToolArguments(toolId: 'structured_diagnosis'),
        );
      }

      if (pendingToolSelection &&
          !_learningCues.any(text.contains)) {
        final matches = AssistantToolRouter.matchAliases(
          text,
          selectedMode == AssistantMode.consultation ||
                  selectedMode == AssistantMode.learning
              ? AssistantMode.automatic
              : selectedMode,
        );
        if (matches.length == 1) {
          return AssistantDispatchDecision(
            mode: selectedMode,
            tool: matches.single,
            toolArguments: argumentsFor(matches.single, text),
          );
        }
        if (matches.length > 1) {
          return AssistantDispatchDecision(
            mode: selectedMode,
            clarification: '你提到了多个工具（${matches.map((tool) => tool.title).join('、')}），请只选择其中一个。',
            expectsToolSelection: true,
            candidateTools: _boundedCandidates(matches),
            allowModelSelection: false,
          );
        }
        return AssistantDispatchDecision(
          mode: selectedMode,
          clarification: selectedMode == AssistantMode.metaphysics
              ? '请明确选择工具：五运六气、紫微斗数、八字、易经、小六壬或梅花易数。'
              : '请明确说出要使用的 App 工具名称。',
          expectsToolSelection: true,
        );
      }
      if (!_learningCues.any(text.contains)) {
        final categoryClarification =
            _categoryClarification(text, selectedMode);
        if (categoryClarification != null) return categoryClarification;
        if (selectedMode != AssistantMode.learning) {
          final mentionsOpenPoint = text.contains('开穴');
          final mentionsDosage = text.contains('剂量换算');
          if (mentionsOpenPoint && mentionsDosage) {
            return AssistantDispatchDecision(
              mode: selectedMode,
              clarification: '你想使用子午流注/时辰开穴工具，还是经方剂量换算工具？',
              expectsToolSelection: true,
              candidateTools: _boundedCandidates([
                AssistantToolRouter.ziwu,
                AssistantToolRouter.dosage,
              ]),
              allowModelSelection: false,
            );
          }
          if (mentionsOpenPoint) {
            return AssistantDispatchDecision(
              mode: selectedMode,
              tool: AssistantToolRouter.ziwu,
              toolArguments: argumentsFor(AssistantToolRouter.ziwu, text),
            );
          }
          if (mentionsDosage) {
            return AssistantDispatchDecision(
              mode: selectedMode,
              tool: AssistantToolRouter.dosage,
              toolArguments: argumentsFor(AssistantToolRouter.dosage, text),
            );
          }
        }
      }
      return AssistantDispatchDecision(mode: selectedMode);
    }

    final explicitNavigation =
        _explicitNavigationDecision(text, AssistantMode.automatic);
    if (explicitNavigation != null) return explicitNavigation;

    // Resolve a clear deterministic action before explanatory cues. This keeps
    // compound requests such as "please chart and explain" on the App tool path.
    final metaphysicsDomainMatches =
        AssistantToolRouter.matchAliases(text, AssistantMode.metaphysics);
    final hasMetaphysicsKnowledgeCue =
        _metaphysicsKnowledgeCues.any(text.contains);
    final isYunqiOnlyDomain =
        metaphysicsDomainMatches.isNotEmpty &&
        metaphysicsDomainMatches.every((tool) => tool.id == 'yunqi');
    final hasExplicitMetaphysicsExecutionIntent =
        _hasExplicitMetaphysicsExecutionIntent(text);

    if (metaphysicsDomainMatches.isNotEmpty &&
        hasMetaphysicsKnowledgeCue &&
        hasExplicitMetaphysicsExecutionIntent) {
      final explicitTools =
          AssistantToolRouter.matchAliases(text, AssistantMode.metaphysics);
      if (explicitTools.length == 1) {
        return AssistantDispatchDecision(
          mode: AssistantMode.metaphysics,
          tool: explicitTools.single,
          toolArguments: argumentsFor(explicitTools.single, text),
        );
      }
      if (explicitTools.length > 1) {
        return AssistantDispatchDecision(
          mode: AssistantMode.metaphysics,
          clarification:
              '你同时指定了多个术数工具（${explicitTools.map((tool) => tool.title).join('、')}），请先选择一个执行。',
          expectsToolSelection: true,
          candidateTools: _boundedCandidates(explicitTools),
        );
      }
    }

    // Pure metaphysics keywords must not fall through to Automatic mode merely
    // because a short factual question lacks a generic learning cue. Preserve
    // explicit tool execution and pending-tool-selection clarification, and keep
    // Five Movements and Six Qi in the TCM learning adapter.
    final pureMetaphysicsAliases = metaphysicsDomainMatches
        .where((tool) => tool.id != 'yunqi')
        .toList(growable: false);
    final mentionsXiaoliurenPalace =
        _xiaoliurenPalaceCues.any(text.contains);
    final hasMatchedMetaphysicsToolAction = metaphysicsDomainMatches.any(
      (tool) => tool.actionWords.any(text.contains),
    );
    final isNonYunqiXiaoliurenPalaceCue =
        mentionsXiaoliurenPalace && !isYunqiOnlyDomain;
    if ((pureMetaphysicsAliases.isNotEmpty ||
            isNonYunqiXiaoliurenPalaceCue) &&
        !hasExplicitMetaphysicsExecutionIntent &&
        !hasMatchedMetaphysicsToolAction &&
        !hasMetaphysicsKnowledgeCue &&
        !pendingToolSelection) {
      return const AssistantDispatchDecision(mode: AssistantMode.metaphysics);
    }

    // Five Movements and Six Qi remains in the source-backed TCM learning
    // adapter. Other registered metaphysics knowledge questions use the
    // metaphysics model adapter, even when a prior tool choice is pending.
    if ((metaphysicsDomainMatches.isNotEmpty || mentionsXiaoliurenPalace) &&
        hasMetaphysicsKnowledgeCue) {
      return AssistantDispatchDecision(
        mode: isYunqiOnlyDomain
            ? AssistantMode.learning
            : AssistantMode.metaphysics,
      );
    }

    // Personal symptoms with explicit personal context outrank generic learning
    // wording in the same sentence (for example, "我最近咽痛，想了解桔梗汤").
    // Keep the turn in Consultation so the assistant asks whether it is a personal
    // health concern or a study question before treating it as general learning.
    if (_personalContextCues.any(text.contains) &&
        _symptomCues.any(text.contains)) {
      return const AssistantDispatchDecision(mode: AssistantMode.consultation);
    }

    // "帮我排盘并解释" still needs the single ambiguous-category question;
    // the generic 解释 cue must not drag an explicit execution request into
    // the explanatory learning path before clarification. A concrete tool
    // name (e.g. 紫微斗数命盘/易经) keeps priority and is not intercepted here.
    if (!_hasStrongLearningCue(text) &&
        _hasExplicitMetaphysicsExecutionIntent(text) &&
        AssistantToolRouter.matchAll(text, AssistantMode.automatic).isEmpty) {
      final categoryClarification =
          _categoryClarification(text, AssistantMode.automatic);
      if (categoryClarification != null) return categoryClarification;
    }

    // A pending tool selection is cancelled by an unrelated explicit learning
    // question; it must not force a non-Yunqi metaphysics topic into TCM retrieval.
    if (pendingToolSelection && _learningCues.any(text.contains)) {
      return const AssistantDispatchDecision(mode: AssistantMode.learning);
    }

    // Explicit learning/interpretation requests still take priority over
    // action words; this prevents “学习五运六气推算原理” from executing a tool.
    if (_learningCues.any(text.contains)) {
      return const AssistantDispatchDecision(mode: AssistantMode.learning);
    }
    if ((text.contains('梅花易数') || text.contains('梅花')) &&
        (text.contains('时间起卦') ||
            text.contains('按时间起卦') ||
            text.contains('随机起卦'))) {
      return AssistantDispatchDecision(
        mode: AssistantMode.metaphysics,
        tool: AssistantToolRouter.meihua,
        toolArguments: argumentsFor(AssistantToolRouter.meihua, text),
      );
    }
    if (pendingToolSelection &&
        _personalContextCues.any(text.contains) &&
        _symptomCues.any(text.contains)) {
      return const AssistantDispatchDecision(mode: AssistantMode.consultation);
    }

    // A one-word answer such as “紫微” is meaningful only immediately after
    // the dispatcher has asked which tool the user wants. Keep the alias-only
    // path context-gated so ordinary mentions do not launch a calculator.
    if (pendingToolSelection &&
        currentMode != null &&
        currentMode != AssistantMode.learning &&
        currentMode != AssistantMode.automatic) {
      final mode = currentMode;
      final matches = AssistantToolRouter.matchAliases(
        text,
        mode == AssistantMode.consultation ? AssistantMode.automatic : mode,
      );
      if (matches.length == 1) {
        return AssistantDispatchDecision(
          mode: mode,
          tool: matches.single,
          toolArguments: argumentsFor(matches.single, text),
        );
      }
      if (matches.length > 1) {
        return AssistantDispatchDecision(
          mode: mode,
          clarification: '你提到了多个工具（${matches.map((tool) => tool.title).join('、')}），请只选择其中一个。',
          expectsToolSelection: true,
          candidateTools: _boundedCandidates(matches),
          allowModelSelection: false,
        );
      }
      return AssistantDispatchDecision(
        mode: mode,
        clarification: mode == AssistantMode.metaphysics
            ? '请明确选择工具：五运六气、紫微斗数、八字、易经、小六壬或梅花易数。'
            : '请明确说出要使用的 App 工具名称。',
        expectsToolSelection: true,
      );
    }

    if (_isDosageConversionRequest(text)) {
      return AssistantDispatchDecision(
        mode: AssistantMode.tools,
        tool: AssistantToolRouter.dosage,
        toolArguments: argumentsFor(AssistantToolRouter.dosage, text),
      );
    }
    final explicitMatches =
        AssistantToolRouter.matchAll(text, AssistantMode.automatic);
    if (explicitMatches.length > 1) {
      final titles = explicitMatches.map((tool) => tool.title).join('、');
      final mode = explicitMatches.any(
        (tool) => tool.modes.contains(AssistantMode.metaphysics),
      )
          ? AssistantMode.metaphysics
          : AssistantMode.tools;
      return AssistantDispatchDecision(
        mode: mode,
        clarification: '你同时提出了多个工具（$titles），请先选择一个执行，避免只运行其中一项。',
        expectsToolSelection: true,
        candidateTools: _boundedCandidates(explicitMatches),
      );
    }
    if (explicitMatches.length == 1) {
      final tool = explicitMatches.single;
      final effectiveMode = tool.modes.contains(AssistantMode.metaphysics)
          ? AssistantMode.metaphysics
          : tool.modes.contains(AssistantMode.tools)
              ? AssistantMode.tools
              : AssistantMode.consultation;
      return AssistantDispatchDecision(
        mode: effectiveMode,
        tool: tool,
        toolArguments: argumentsFor(tool, text),
      );
    }

      final explicitlyRequestsDiagnosis = RegExp(
        r'(帮我|请帮我|给我)(?:做|进行)?(?:个|一次)?(诊断|辨证)|诊断一下|辨证一下',
      ).hasMatch(text);
      if (explicitlyRequestsDiagnosis) {
        return AssistantDispatchDecision(
          mode: AssistantMode.consultation,
          tool: AssistantToolRouter.structuredDiagnosis,
          toolArguments: AssistantToolArguments(toolId: 'structured_diagnosis'),
        );
      }

    final categoryClarification =
        _categoryClarification(text, AssistantMode.automatic);
    if (categoryClarification != null) return categoryClarification;
    if (text.contains('开穴') || text.contains('剂量换算')) {
      final mentionsOpenPoint = text.contains('开穴');
      final mentionsDosage = text.contains('剂量换算');
      if (mentionsOpenPoint && mentionsDosage) {
        return AssistantDispatchDecision(
          mode: AssistantMode.tools,
          clarification: '你想使用子午流注/时辰开穴工具，还是经方剂量换算工具？',
          expectsToolSelection: true,
          candidateTools: _boundedCandidates([
            AssistantToolRouter.ziwu,
            AssistantToolRouter.dosage,
          ]),
          allowModelSelection: false,
        );
      }
      if (mentionsOpenPoint) {
        return AssistantDispatchDecision(
          mode: AssistantMode.tools,
          tool: AssistantToolRouter.ziwu,
          toolArguments: argumentsFor(AssistantToolRouter.ziwu, text),
        );
      }
      return AssistantDispatchDecision(
        mode: AssistantMode.tools,
        tool: AssistantToolRouter.dosage,
        toolArguments: argumentsFor(AssistantToolRouter.dosage, text),
      );
    }

    final hasSymptoms = _symptomCues.any(text.contains);
    final hasPersonalContext = _personalContextCues.any(text.contains);
    if (hasSymptoms && hasPersonalContext) {
      return const AssistantDispatchDecision(mode: AssistantMode.consultation);
    }

    // A registered formula/herb/acupoint name and an actual source-backed
    // retrieval result must both be present before routing to Learning. An
    // entity name alone is not evidence that the local corpus has a usable hit.
    if (hasStructuredKnowledgeEntity && hasKnowledgeRetrievalResult) {
      return const AssistantDispatchDecision(mode: AssistantMode.learning);
    }

    if (_learningCues.any(text.contains)) {
      return const AssistantDispatchDecision(mode: AssistantMode.learning);
    }

    if (hasSymptoms && text.startsWith('我')) {
      return const AssistantDispatchDecision(mode: AssistantMode.consultation);
    }

    if (hasSymptoms) {
      if (currentMode == AssistantMode.consultation) {
        return const AssistantDispatchDecision(mode: AssistantMode.consultation);
      }
      if (currentMode == AssistantMode.learning) {
        return const AssistantDispatchDecision(mode: AssistantMode.learning);
      }
      return const AssistantDispatchDecision(
        mode: AssistantMode.consultation,
        clarification: '你提到了具体症状。请确认：这是你本人目前的情况，还是想学习该症状的中医理论？',
      );
    }

    // No new explicit intent: continue the active domain for short answers and
    // follow-up questions instead of silently switching roles every turn.
    return AssistantDispatchDecision(
      // A new, unclassified conversation remains in automatic/general mode.
      // Do not silently label ordinary chat as TCM learning.
      mode: currentMode ?? AssistantMode.automatic,
    );
  }
}
