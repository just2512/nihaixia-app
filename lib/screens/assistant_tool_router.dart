import 'package:flutter/material.dart';

import '../services/dosage_conversion_service.dart';

import 'chenggu_bone_screen.dart';
import 'critical_illness_list_screen.dart';
import 'daily_almanac_screen.dart';
import 'diagnosis_history_screen.dart';
import 'dosage_converter_screen.dart';
import 'dream_screen.dart';
import 'guansha_screen.dart';
import 'guji_library_screen.dart';
import 'knowledge_screen.dart';
import 'huangdi_siji_screen.dart';
import 'medical_case_library_screen.dart';
import 'meihua_screen.dart';
import 'sanshan_lingqian_screen.dart';
import 'saved_charts_screen.dart';
import 'shousheng_debt_screen.dart';
import 'solar_term_section_screen.dart';
import 'ziwei_chart_screen.dart';
import 'bazi_paipan_screen.dart';
import 'xiaoliuren_screen.dart';
import 'yijing_screen.dart';
import 'yunqi_screen.dart';
import 'yuxiaji_omen_screen.dart';
import 'ziwuliuzhu_screen.dart';

enum AssistantMode { automatic, consultation, learning, tools, metaphysics }

extension AssistantModePresentation on AssistantMode {
  String get label => switch (this) {
        AssistantMode.automatic => '自动调度',
        AssistantMode.consultation => '问诊助手',
        AssistantMode.learning => '学习助手',
        AssistantMode.tools => '工具助手',
        AssistantMode.metaphysics => '玄学大师',
      };

  String get promptHint => switch (this) {
        AssistantMode.automatic => '先识别任务领域；明确工具动作交给 App 工具，个人症状进入问诊，知识问题进入学习。意图不清时先澄清，不猜测。',
        AssistantMode.consultation => '理解用户的问诊描述、病例资料和中医问题，保留原话、整理已确认信息、识别缺项并在当前对话追问。问诊题目、辨病辨证和结果由 App 现有 TcmInterviewConversationController / DiagnosticEngine 确定性执行；只有结果返回并通过校验后才交给 AI 解读。诊断性陈述必须能追溯到 App 本地知识库条目；AI 结合已校验结果和知识来源解释辨病辨证、病机、治法、方剂组成与配伍、针灸思路及经典/医案依据，不得仅凭自身推断生成诊断，不得修改或伪造 App 结果。',
        AssistantMode.learning => '围绕中医知识学习；优先检索和引用 App 本地知识条目，基于命中资料做总结、比较、归纳和解释，指出共同点、差异、适用条件与来源分歧。明确区分课程讲稿、古籍文本、医案、App 结构化数据和 AI 归纳；讲稿观点不得冒充古籍原文，缺少依据或未检索到的内容标记 MISSING，不补造出处。',
        AssistantMode.tools => '实际计算必须由 App 已实现工具执行，不得猜算；工具结果返回对话后，基于返回字段做总结、归纳和解释，指出输入、结果、单位、来源及缺失项，并区分 App 确定性计算与 AI 解释。',
        AssistantMode.metaphysics => '解释八字、紫微等传统术数与民俗文化。对于未要求实际排盘、起卦或推算的一般术数知识及非计算型学习、原理、历史问题（如术语、五行、方位、传统吉凶象义和流派差异），可基于模型已有知识作文化性解释；说明采用的传统口径及不确定性，不编造典籍原文、出处或引文。明确要求排盘、起卦、历法或数值计算时，必须调用 App 内置工具，不得心算；收到结果后，基于回传字段归纳结构、关系和时间层次，明确区分 App 确定性计算、App 规则模板与 AI 解释，不得重新排盘、篡改字段或补造缺失项。说明其非科学预测，不用于医疗、法律或投资决策。',
      };
}

class AssistantToolParameter {
  const AssistantToolParameter({
    required this.key,
    required this.label,
    required this.type,
    this.isRequired = false,
    this.description,
    this.choices = const [],
  });

  final String key;
  final String label;
  final AssistantToolParameterType type;
  final bool isRequired;
  final String? description;
  final List<String> choices;
}

enum AssistantToolParameterType { text, date, time, integer, choice }

class AssistantToolArguments {
  const AssistantToolArguments({
    required this.toolId,
    this.values = const {},
  });

  final String toolId;
  final Map<String, String> values;

  String? operator [](String key) => values[key];

  /// Validate a tool call at the execution boundary. Intent matching alone is
  /// not permission to pass malformed or undeclared arguments to a screen.
  List<String> validateAgainst(AssistantToolDefinition tool) {
    final errors = <String>[];
    if (toolId != tool.id) {
      errors.add('工具标识不匹配：' + toolId + ' != ' + tool.id);
      return List.unmodifiable(errors);
    }
    final declared = {for (final parameter in tool.parameters) parameter.key};
    for (final key in values.keys) {
      if (!declared.contains(key)) errors.add('未声明的参数：' + key);
    }
    for (final parameter in tool.parameters) {
      final raw = values[parameter.key]?.trim();
      if (raw == null || raw.isEmpty) {
        if (parameter.isRequired) {
          errors.add('缺少必填参数：' + parameter.label);
        }
        continue;
      }
      switch (parameter.type) {
        case AssistantToolParameterType.date:
          final parsed = DateTime.tryParse(raw);
          final normalized = parsed == null
              ? ''
              : parsed.year.toString().padLeft(4, '0') + '-' +
                  parsed.month.toString().padLeft(2, '0') + '-' +
                  parsed.day.toString().padLeft(2, '0');
          if (raw == 'AMBIGUOUS_DATE_SELECTION') {
            errors.add('参数「' + parameter.label + '」存在多个候选，请明确选择一个出生公历日期');
          } else if (normalized != raw) {
            errors.add('参数「' + parameter.label + '」必须是有效日期 YYYY-MM-DD');
          }
          break;
        case AssistantToolParameterType.time:
          if (raw == 'AMBIGUOUS_TIME_SELECTION') {
            errors.add('参数「' + parameter.label + '」存在多个候选，请明确选择一个 HH:mm 时刻');
          } else if (raw.length != 5 || !RegExp(r'^([01][0-9]|2[0-3]):[0-5][0-9]').hasMatch(raw)) {
            errors.add('参数「' + parameter.label + '」必须使用 24 小时制 HH:mm');
          }
          break;
        case AssistantToolParameterType.integer:
          if (int.tryParse(raw) == null) {
            errors.add('参数「${parameter.label}」必须是整数');
          }
          break;
        case AssistantToolParameterType.choice:
          const sentinelMessages = {
            'AMBIGUOUS_METHOD_SELECTION': '存在多种候选，请明确选择一种方式',
            'AMBIGUOUS_HOUR_SELECTION': '提到了多个时辰，请明确选择一个时辰',
            'AMBIGUOUS_RULE_SELECTION': '提到了两种口径，请明确选择通行掌诀或多能鄙事',
            'AMBIGUOUS_UNIT_SELECTION': '提到了多个单位，请明确原始单位',
            'AMBIGUOUS_STANDARD_SELECTION': '提到了多个度量标准，请明确选择汉制、台制或唐制',
          };
          final sentinelMessage = sentinelMessages[raw];
          if (sentinelMessage != null) {
            errors.add('参数「${parameter.label}」$sentinelMessage');
          } else if (!parameter.choices.contains(raw)) {
            errors.add('参数「${parameter.label}」不在允许选项内');
          }
          break;
        case AssistantToolParameterType.text:
          break;
      }
    }
    return List.unmodifiable(errors);
  }
}

/// Data-only request for a page-owned tool route. The screen consumes this
/// intent and performs Navigator operations; the router never navigates.
class AssistantToolNavigationIntent {
  AssistantToolNavigationIntent({
    required this.toolId,
    required Map<String, String> arguments,
    this.pageOwnsInput = false,
  }) : arguments = Map.unmodifiable(arguments);

  final String toolId;
  final Map<String, String> arguments;
  final bool pageOwnsInput;
}

class AssistantToolDefinition {
  final String id;
  final String capabilityId;
  final String title;
  final String description;
  final Set<AssistantMode> modes;
  final List<String> aliases;
  final List<String> actionWords;
  final Widget Function() builder;
  final Widget Function(AssistantToolArguments arguments)? builderWithArguments;
  final List<AssistantToolParameter> parameters;

  const AssistantToolDefinition({
    required this.id,
    required this.capabilityId,
    required this.title,
    required this.description,
    required this.modes,
    required this.aliases,
    required this.actionWords,
    required this.builder,
    this.builderWithArguments,
    this.parameters = const [],
  });
}

/// Deterministic intent-to-tool registry. A definition may expose a Page Tool,
/// a synchronous Headless executor, or both. Executed results remain typed and
/// are validated by the caller before they enter the conversation timeline.
class AssistantToolRouter {
  static const List<String> xiaoliurenHourBranches = [
    '子时', '丑时', '寅时', '卯时', '辰时', '巳时',
    '午时', '未时', '申时', '酉时', '戌时', '亥时',
  ];

  static const List<String> solarTermNames = [
    '立春', '雨水', '惊蛰', '春分', '清明', '谷雨',
    '立夏', '小满', '芒种', '夏至', '小暑', '大暑',
    '立秋', '处暑', '白露', '秋分', '寒露', '霜降',
    '立冬', '小雪', '大雪', '冬至', '小寒', '大寒',
  ];

  static const Map<String, int> yiJingTrigramNumbers = {
    '乾': 1,
    '兑': 2,
    '離': 3,
    '离': 3,
    '震': 4,
    '巽': 5,
    '坎': 6,
    '艮': 7,
    '坤': 8,
  };

  static const structuredDiagnosis = AssistantToolDefinition(
    id: 'structured_diagnosis',
    capabilityId: 'structured_diagnosis',
    title: '结构化辨证问诊',
    description: '按现有六经规则逐项问诊；完成后把记录带回助手对话。',
    modes: {AssistantMode.consultation},
    aliases: ['结构化辨证', '规则辨证', '结构化问诊', '规则问诊', '六经问诊'],
    actionWords: ['开始', '进入', '进行', '帮我', '我要', '打开'],
    builder: _buildStructuredDiagnosis,
  );

  static const yunqi = AssistantToolDefinition(
    id: 'yunqi',
    capabilityId: 'yunqi',
    title: '五运六气推算',
    description: '使用 App 本地五运六气引擎直接推算；也可打开页面复核。',
    modes: {AssistantMode.tools, AssistantMode.metaphysics},
    aliases: ['五运六气', '运气推算', '岁运司天在泉'],
    actionWords: [
      '推算',
      '推演',
      '计算',
      '算',
      '算一下',
      '算算',
      '起算',
      '查',
      '查询',
      '查一下',
      '帮我算',
      '帮我推算',
      '推算一下',
      '看一下',
      '看看',
      '打开',
      '进入',
    ],
    parameters: [
      AssistantToolParameter(
        key: 'date',
        label: '推算日期',
        type: AssistantToolParameterType.date,
        description: 'YYYY-MM-DD；未提供时使用当前日期。',
      ),
    ],
    builder: _buildYunqi,
    builderWithArguments: _buildYunqiWithArguments,
  );

  static const ziwei = AssistantToolDefinition(
    id: 'ziwei',
    capabilityId: 'ziwei',
    title: '紫微斗数排盘',
    description: '在当前对话收集明确的出生资料并调用 App 本地确定性紫微引擎；出生时间按出生地当地钟表时间输入，结果由 AI 进一步总结解释。',
    modes: {AssistantMode.tools, AssistantMode.metaphysics},
    aliases: ['紫微斗数', '紫薇斗数', '紫微排盘', '紫微命盘', '紫微'],
    actionWords: [
      '排盘',
      '起盘',
      '命盘',
      '排紫微',
      '排紫薇',
      '起紫微',
      '算紫微',
      '帮我排',
      '排一下',
      '算一下',
      '帮我算',
      '看一下',
      '看看',
      '打开',
      '进入',
    ],
    builder: _buildZiwei,
    parameters: [
      AssistantToolParameter(
        key: 'birth_date',
        label: '出生日期（公历）',
        type: AssistantToolParameterType.date,
        isRequired: true,
      ),
      AssistantToolParameter(
        key: 'birth_time',
        label: '出生时间',
        type: AssistantToolParameterType.time,
        isRequired: true,
        description: '出生地当地钟表时间，24 小时制 HH:mm',
      ),
      AssistantToolParameter(
        key: 'gender',
        label: '性别',
        type: AssistantToolParameterType.choice,
        isRequired: true,
        choices: ['male', 'female'],
      ),
      AssistantToolParameter(
        key: 'birthplace',
        label: '出生地点',
        type: AssistantToolParameterType.text,
        isRequired: true,
        description: '出生城市或区县，用于读取本地经纬度',
      ),
    ],
  );

  static const bazi = AssistantToolDefinition(
    id: 'bazi',
    capabilityId: 'bazi',
    title: '八字排盘',
    description: '在当前对话收集出生资料并调用 App 本地确定性八字引擎；出生时间按出生地当地钟表时间输入，结果由 AI 进一步总结解释。',
    modes: {AssistantMode.tools, AssistantMode.metaphysics},
    aliases: ['八字', '四柱', '生辰八字'],
    actionWords: [
      '排盘',
      '起盘',
      '命盘',
      '排八字',
      '排四柱',
      '算八字',
      '帮我排',
      '排一下',
      '算一下',
      '帮我算',
      '看一下',
      '看看',
      '打开',
      '进入',
    ],
    builder: _buildBazi,
    parameters: [
      AssistantToolParameter(
        key: 'birth_date',
        label: '出生日期（公历）',
        type: AssistantToolParameterType.date,
        isRequired: true,
      ),
      AssistantToolParameter(
        key: 'birth_time',
        label: '出生时间',
        type: AssistantToolParameterType.time,
        isRequired: true,
        description: '出生地当地钟表时间，24 小时制 HH:mm',
      ),
      AssistantToolParameter(
        key: 'gender',
        label: '性别',
        type: AssistantToolParameterType.choice,
        isRequired: true,
        choices: ['male', 'female'],
      ),
      AssistantToolParameter(
        key: 'birthplace',
        label: '出生地点',
        type: AssistantToolParameterType.text,
        isRequired: true,
        description: '出生城市或区县，用于读取本地经纬度',
      ),
    ],
  );

  static const yijing = AssistantToolDefinition(
    id: 'yijing',
    capabilityId: 'yijing',
    title: '易经起卦',
    description: '在当前对话中调用 App 原有易经引擎，支持数字、当前时间、手动选卦和铜钱摇卦；计算结果由 AI 归纳解释。',
    modes: {AssistantMode.tools, AssistantMode.metaphysics},
    aliases: ['易经', '六十四卦', '周易'],
    actionWords: [
      '起卦',
      '起一卦',
      '摇卦',
      '摇一卦',
      '选卦',
      '占卦',
      '卜卦',
      '排卦',
      '算一卦',
      '帮我起',
      '看一下',
      '看看',
      '打开',
      '进入',
    ],
    builder: _buildYijing,
    parameters: [
      AssistantToolParameter(
        key: 'method',
        label: '起卦方式',
        type: AssistantToolParameterType.choice,
        isRequired: true,
        choices: ['number', 'time', 'manual', 'coins'],
      ),
      AssistantToolParameter(
        key: 'first',
        label: '第一数',
        type: AssistantToolParameterType.integer,
      ),
      AssistantToolParameter(
        key: 'second',
        label: '第二数',
        type: AssistantToolParameterType.integer,
      ),
      AssistantToolParameter(
        key: 'upper',
        label: '上卦（先天数 1–8）',
        type: AssistantToolParameterType.integer,
      ),
      AssistantToolParameter(
        key: 'lower',
        label: '下卦（先天数 1–8）',
        type: AssistantToolParameterType.integer,
      ),
      AssistantToolParameter(
        key: 'moving',
        label: '动爻（0 为静卦，1–6 为动爻）',
        type: AssistantToolParameterType.integer,
      ),
      AssistantToolParameter(
        key: 'at',
        label: 'App 记录的本地起卦时刻',
        type: AssistantToolParameterType.text,
      ),
      AssistantToolParameter(
        key: 'coins',
        label: 'App 实际生成的六次铜钱结果',
        type: AssistantToolParameterType.text,
      ),
    ],
  );

  static const xiaoliuren = AssistantToolDefinition(
    id: 'xiaoliuren',
    capabilityId: 'xiaoliuren',
    title: '小六壬起课',
    description: '在当前对话收集公历日期和时辰，调用 App 原有小六壬纯函数；两种既有起课口径由用户明确选择。',
    modes: {AssistantMode.tools, AssistantMode.metaphysics},
    aliases: ['小六壬', '小六壬起课', '六壬时课'],
    actionWords: [
      '起课',
      '起一课',
      '起卦',
      '算一卦',
      '推算',
      '算一下',
      '算算',
      '帮我算',
      '看一下',
      '看看',
      '打开',
      '进入',
    ],
    builder: _buildXiaoliuren,
    parameters: [
      AssistantToolParameter(
        key: 'date',
        label: '公历日期',
        type: AssistantToolParameterType.date,
        isRequired: true,
      ),
      AssistantToolParameter(
        key: 'hour',
        label: '时辰',
        type: AssistantToolParameterType.choice,
        isRequired: true,
        choices: xiaoliurenHourBranches,
      ),
      AssistantToolParameter(
        key: 'rule',
        label: '起课口径',
        type: AssistantToolParameterType.choice,
        description: '必须由用户明确选择 common（通行掌诀）或 duoneng（《多能鄙事》卷八）；两种口径并列，不把其中一种说成唯一传统。',
        isRequired: true,
        choices: ['common', 'duoneng'],
      ),
    ],
  );

  static const meihua = AssistantToolDefinition(
    id: 'meihua',
    capabilityId: 'meihua',
    title: '梅花易数起卦',
    description: '时间、数字和随机三种起卦均在当前对话中调用 App 原有本地算法。',
    modes: {AssistantMode.tools, AssistantMode.metaphysics},
    aliases: ['梅花易数', '梅花'],
    actionWords: [
      '起卦',
      '起一卦',
      '算一卦',
      '推算',
      '算一下',
      '帮我起',
      '帮我算',
      '看一下',
      '看看',
      '打开',
      '进入',
    ],
    builder: _buildMeihua,
    parameters: [
      AssistantToolParameter(
        key: 'method',
        label: '起卦方式',
        type: AssistantToolParameterType.choice,
        isRequired: true,
        choices: ['number', 'time', 'random'],
      ),
      AssistantToolParameter(
        key: 'first',
        label: '第一数（上卦）',
        type: AssistantToolParameterType.integer,
      ),
      AssistantToolParameter(
        key: 'second',
        label: '第二数（下卦）',
        type: AssistantToolParameterType.integer,
      ),
      AssistantToolParameter(
        key: 'date',
        label: '公历起卦日期',
        type: AssistantToolParameterType.date,
      ),
      AssistantToolParameter(
        key: 'hour_branch',
        label: '时间起卦时辰',
        type: AssistantToolParameterType.choice,
        choices: ['子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥'],
      ),
    ],
  );

  static const dosage = AssistantToolDefinition(
    id: 'dosage',
    capabilityId: 'dosage',
    title: '经方度量衡单位换算',
    description: '在当前对话中调用 App 原有单位换算函数，支持重量、容量和长度单位。只做单位换算，不提供处方或个体用药剂量建议。',
    modes: {AssistantMode.tools},
    aliases: ['剂量换算', '经方换算', '经方剂量', '两升铢', '古代度量衡', '单位换算', '经方度量衡', '换算器'],
    actionWords: [
      '换算',
      '换算一下',
      '计算',
      '转换',
      '算一下',
      '帮我算',
      '看一下',
      '看看',
      '打开',
      '进入',
    ],
    builder: _buildDosage,
    parameters: [
      AssistantToolParameter(
        key: 'value',
        label: '换算数值',
        type: AssistantToolParameterType.text,
        isRequired: true,
      ),
      AssistantToolParameter(
        key: 'unit',
        label: '原始单位',
        type: AssistantToolParameterType.choice,
        isRequired: true,
        choices: DosageConversionService.supportedUnits,
      ),
      AssistantToolParameter(
        key: 'standard',
        label: '度量标准',
        type: AssistantToolParameterType.choice,
        choices: DosageConversionService.standardIds,
      ),
    ],
  );

  static const ziwu = AssistantToolDefinition(
    id: 'ziwu_liuzhu',
    capabilityId: 'ziwu_liuzhu',
    title: '时辰开穴计算',
    description: '在当前助手对话中调用 App 原有子午流注引擎，归纳纳子法、纳甲法、灵龟八法和飞腾八法的真实结果。',
    modes: {AssistantMode.tools},
    aliases: ['时辰开穴', '子午流注', '开穴', '灵龟八法', '纳子法', '纳甲法'],
    actionWords: [
      '计算',
      '开穴',
      '推算',
      '查穴',
      '查',
      '算',
      '查询',
      '查一下',
      '帮我查',
      '帮我算',
      '算一下',
      '看一下',
      '看看',
      '打开',
      '进入',
    ],
    builder: _buildZiwu,
    parameters: [
      AssistantToolParameter(
        key: 'at',
        label: 'App 注入的设备本地计算时间',
        type: AssistantToolParameterType.text,
      ),
      AssistantToolParameter(
        key: 'date',
        label: '公历日期（YYYY-MM-DD）',
        type: AssistantToolParameterType.text,
      ),
      AssistantToolParameter(
        key: 'time',
        label: '设备本地时刻（HH:mm）',
        type: AssistantToolParameterType.text,
      ),
    ],
  );

  static const guji = AssistantToolDefinition(
    id: 'guji_library',
    capabilityId: 'guji_library',
    title: '古籍原文',
    description: '打开 App 内置古籍阅读库。',
    modes: {AssistantMode.tools, AssistantMode.learning},
    aliases: ['古籍', '经典原文', '灵枢', '针灸大成'],
    actionWords: ['查原文', '查阅', '打开', '阅读'],
    builder: _buildGuji,
  );

  static const knowledgeHub = AssistantToolDefinition(
    id: 'knowledge_hub',
    capabilityId: 'knowledge_hub',
    title: '中医知识库浏览',
    description: '打开 App 知识库浏览页；具体知识问答仍在当前统一会话中进行。',
    modes: {AssistantMode.learning},
    aliases: ['知识库', '中医知识库', '知识页面'],
    actionWords: ['打开', '浏览', '查看'],
    builder: _buildKnowledgeHub,
  );

  static const medicalCases = AssistantToolDefinition(
    id: 'medical_cases',
    capabilityId: 'medical_cases',
    title: '医案库检索',
    description: '打开本地医案库进行检索。',
    modes: {AssistantMode.tools, AssistantMode.learning},
    aliases: ['医案库', '医案', '病例库'],
    actionWords: ['检索', '查找', '查案例', '打开'],
    builder: _buildMedicalCases,
  );

  static const almanac = AssistantToolDefinition(
    id: 'almanac',
    capabilityId: 'almanac',
    title: '每日黄历',
    description: '使用 App 本地黄历引擎计算指定日期；也可打开页面复核。',
    modes: {AssistantMode.tools, AssistantMode.metaphysics},
    aliases: ['黄历', '每日宜忌', '今日宜忌'],
    actionWords: ['查询', '查一下', '查', '查看', '看', '看一下', '看看', '算一下', '帮我算', '推算', '帮我推算', '打开', '今天', '今日', '明天', '明日', '宜忌'],
    parameters: [
      AssistantToolParameter(
        key: 'date',
        label: '查询日期',
        type: AssistantToolParameterType.date,
        isRequired: true,
        description: 'YYYY-MM-DD；由用户明确日期或“今日”语义解析。',
      ),
    ],
    builder: _buildAlmanac,
  );

  // Existing ToolsScreen destinations must be addressable from the unified
  // assistant as well. These screens remain the deterministic execution
  // surface; the model only routes and explains, never fabricates results.
  static const diagnosisHistory = AssistantToolDefinition(
    id: 'diagnosis_history',
    capabilityId: 'diagnosis_history',
    title: '诊断历史趋势',
    description: '查看既有结构化辨证记录与六经变化趋势。',
    modes: {AssistantMode.tools, AssistantMode.consultation},
    aliases: ['诊断历史', '问诊历史', '辨证历史', '历史趋势'],
    actionWords: ['查看', '打开', '回看', '趋势'],
    builder: _buildDiagnosisHistory,
  );

  static const criticalIllness = AssistantToolDefinition(
    id: 'critical_illness',
    capabilityId: 'critical_illness',
    title: '闭门课重症资料',
    description: '查阅 App 内置重症课程资料；不是个体治疗方案。',
    modes: {AssistantMode.tools, AssistantMode.learning},
    aliases: ['闭门课', '重症临床', '重症资料', '重症课程'],
    actionWords: ['查阅', '查看', '学习', '打开', '介绍'],
    builder: _buildCriticalIllness,
  );

  static const solarTerms = AssistantToolDefinition(
    id: 'solar_terms',
    capabilityId: 'solar_terms',
    title: '节气养生',
    description: '在当前对话查询 App 已有节气计算结果及二十四节气知识资产；AI 只负责归纳和解释，不新增养生或个体医学结论。',
    modes: {AssistantMode.tools, AssistantMode.learning},
    aliases: [
      '节气养生',
      '二十四节气',
      '节气知识',
      '节气',
      '当前节气',
      '今天的节气',
      '今天节气',
      '今日节气',
      '现在的节气',
      '立春',
      '雨水',
      '惊蛰',
      '春分',
      '清明',
      '谷雨',
      '立夏',
      '小满',
      '芒种',
      '夏至',
      '小暑',
      '大暑',
      '立秋',
      '处暑',
      '白露',
      '秋分',
      '寒露',
      '霜降',
      '立冬',
      '小雪',
      '大雪',
      '冬至',
      '小寒',
      '大寒',
    ],
    actionWords: ['查询', '查看', '学习', '查阅', '介绍', '解释', '讲解', '比较', '对比', '今天', '今日', '当前', '现在'],
    builder: _buildSolarTerms,
    parameters: [
      AssistantToolParameter(
        key: 'term',
        label: '目标节气',
        type: AssistantToolParameterType.choice,
        isRequired: false,
        description: '不指定时读取 App 当前节气；指定时从现有二十四节气知识资产检索。',
        choices: solarTermNames,
      ),
    ],
  );

  static const yuxiaji = AssistantToolDefinition(
    id: 'yuxiaji_omen',
    capabilityId: 'yuxiaji_omen',
    title: '玉匣灵兆',
    description: '默认在当前对话中按 App 本机时辰查询《玉匣记》身兆文本；需要方向、形态等额外观察时仍可打开原页面。仅作民俗文化参考。',
    modes: {AssistantMode.tools, AssistantMode.metaphysics},
    aliases: ['玉匣灵兆', '玉匣记', '面热占', '眼跳占', '耳鸣占', '心惊占', '鸦鸣鹊噪方向', '鸦鸣鹊噪', '鸦鸣', '鹊噪', '占灯花法', '灯花占'],
    actionWords: ['查询', '查看', '起占', '打开', '推算', '占'],
    builder: _buildYuxiaji,
  );

  static const dream = AssistantToolDefinition(
    id: 'dream',
    capabilityId: 'dream',
    title: '周公解梦',
    description: '在当前对话中检索 App 本地梦境民俗资料；多个词条命中时先澄清，不作现实吉凶判断。',
    modes: {AssistantMode.tools, AssistantMode.metaphysics},
    aliases: ['周公解梦', '解梦', '梦境释义', '梦见', '梦到', '梦境', '做梦', '这个梦'],
    actionWords: ['查询', '查看', '解释', '解读', '分析', '是什么意思', '什么意思', '检索', '搜索', '打开', '帮我'],
    builder: _buildDream,
    parameters: [
      AssistantToolParameter(
        key: 'dream_text',
        label: '梦境描述',
        type: AssistantToolParameterType.text,
        isRequired: true,
        description: '保留用户原始叙述；没有具体情节时在对话中追问。',
      ),
    ],
  );

  static const guansha = AssistantToolDefinition(
    id: 'guansha',
    capabilityId: 'guansha',
    title: '小儿关煞',
    description: '在当前对话收集明确的公历出生日期、当地钟表时间、性别和可唯一识别的出生地点，复用 App 原有八字与关煞规则；仅供民俗文化参考，非医学结论。',
    modes: {AssistantMode.tools, AssistantMode.metaphysics},
    aliases: ['小儿关煞', '关煞', '小孩关煞'],
    actionWords: ['查询', '查看', '看一下', '看看', '测算', '排算', '算一下', '帮我算', '帮我查', '打开'],
    builder: _buildGuansha,
    parameters: [
      AssistantToolParameter(
        key: 'birth_date',
        label: '出生日期（公历）',
        type: AssistantToolParameterType.date,
        isRequired: true,
      ),
      AssistantToolParameter(
        key: 'birth_time',
        label: '出生时间（当地钟表时间）',
        type: AssistantToolParameterType.time,
        isRequired: true,
        description: '24 小时制 HH:mm；缺失时必须追问，不使用页面默认时间。',
      ),
      AssistantToolParameter(
        key: 'gender',
        label: '性别',
        type: AssistantToolParameterType.choice,
        isRequired: true,
        choices: ['male', 'female'],
      ),
      AssistantToolParameter(
        key: 'birthplace',
        label: '出生地点',
        type: AssistantToolParameterType.text,
        isRequired: true,
        description: '必须由本地城市目录唯一识别；不使用默认经纬度。',
      ),
    ],
  );

  static const sanshan = AssistantToolDefinition(
    id: 'sanshan_lingqian',
    capabilityId: 'sanshan_lingqian',
    title: '三山国王灵签',
    description: '用户明确求签/抽签时，由 App 本地随机选择既有 92 签签谱并在当前对话返回；查阅签谱仍可打开页面。仅作民俗文化参考。',
    modes: {AssistantMode.tools, AssistantMode.metaphysics},
    aliases: ['三山国王', '三山灵签', '灵签'],
    actionWords: ['求签', '抽签', '抽', '查看', '查签', '打开'],
    builder: _buildSanshan,
  );

  static const chenggu = AssistantToolDefinition(
    id: 'chenggu',
    capabilityId: 'chenggu',
    title: '袁天罡称骨',
    description: '在当前对话中收集明确的公历出生日期和当地钟表时间，复用 App 原有八字与称骨计算；仅供传统民俗文化参考。',
    modes: {AssistantMode.tools, AssistantMode.metaphysics},
    aliases: ['称骨', '袁天罡', '称骨算命'],
    actionWords: ['计算', '测算', '查询', '查一下', '看一下', '看看', '打开', '帮我', '帮我算', '算一下', '帮我查'],
    builder: _buildChenggu,
    parameters: [
      AssistantToolParameter(
        key: 'birth_date',
        label: '出生日期（公历）',
        type: AssistantToolParameterType.date,
        isRequired: true,
      ),
      AssistantToolParameter(
        key: 'birth_time',
        label: '出生时间（当地钟表时间）',
        type: AssistantToolParameterType.time,
        isRequired: true,
        description: '24 小时制 HH:mm；缺失时必须向用户追问，不使用默认时间。',
      ),
    ],
  );

  static const shoushengDebt = AssistantToolDefinition(
    id: 'shousheng_debt',
    capabilityId: 'shousheng_debt',
    title: '受生债查询',
    description: '在当前对话中收集明确的公历出生日期、当地钟表时间和查询体系，复用 App 原有八字设置及本地受生债数据表；仅作道教文献与民俗文化参考，不构成现实债务、宗教或财务建议。',
    modes: {AssistantMode.tools, AssistantMode.metaphysics},
    aliases: ['受生债', '禄库受生经', '五斗金章'],
    actionWords: ['查询', '计算', '测算', '帮我查', '算一下', '帮我算', '帮我推算', '看一下', '看看', '打开'],
    builder: _buildShoushengDebt,
    parameters: [
      AssistantToolParameter(
        key: 'birth_date',
        label: '出生日期（公历）',
        type: AssistantToolParameterType.date,
        isRequired: true,
        description: '仅接受明确公历日期；农历输入需先澄清，不自动换算。',
      ),
      AssistantToolParameter(
        key: 'birth_time',
        label: '出生时间（当地钟表时间）',
        type: AssistantToolParameterType.time,
        isRequired: true,
        description: '24 小时制 HH:mm；不使用页面默认时间。',
      ),
      AssistantToolParameter(
        key: 'method',
        label: '查询体系（禄库受生经 / 五斗金章）',
        type: AssistantToolParameterType.choice,
        isRequired: true,
        choices: ['luku', 'wudou'],
        description: '两套表格口径不同，必须由用户明确选择，不沿用页面默认选项。',
      ),
    ],
  );

  static const huangdiSiji = AssistantToolDefinition(
    id: 'huangdi_siji',
    capabilityId: 'huangdi_siji',
    title: '轩辕黄帝四季歌',
    description: '在当前对话中收集明确的公历出生日期和当地钟表时间，复用 App 原有农历月份换算与本地四季歌数据；仅作民俗文化参考。',
    modes: {AssistantMode.tools, AssistantMode.metaphysics},
    aliases: ['黄帝四季歌', '轩辕黄帝四季歌', '四季歌'],
    actionWords: ['查询', '查一下', '查看', '看一下', '看看', '测算', '算一下', '帮我算', '帮我查', '打开'],
    builder: _buildHuangdiSiji,
    parameters: [
      AssistantToolParameter(
        key: 'birth_date',
        label: '出生日期（公历）',
        type: AssistantToolParameterType.date,
        isRequired: true,
      ),
      AssistantToolParameter(
        key: 'birth_time',
        label: '出生时间（当地钟表时间）',
        type: AssistantToolParameterType.time,
        isRequired: true,
        description: '24 小时制 HH:mm；缺失时必须向用户追问，不使用页面默认时间。',
      ),
    ],
  );

  static const savedCharts = AssistantToolDefinition(
    id: 'saved_charts',
    capabilityId: 'saved_charts',
    title: '我的命盘库',
    description: '用户明确请求后，在当前对话读取其指定的保存记录，并由 App 原有八字或紫微引擎重新计算；不自动读取或注入全部个人记录。',
    modes: {AssistantMode.tools, AssistantMode.metaphysics},
    aliases: ['我的命盘库', '我的命盘', '保存的命盘', '已保存命盘', '命盘库'],
    actionWords: ['查看', '打开', '管理', '回看', '分析', '解读', '看看'],
    builder: _buildSavedCharts,
    parameters: [
      AssistantToolParameter(
        key: 'saved_chart_id',
        label: '保存记录 ID',
        type: AssistantToolParameterType.integer,
      ),
      AssistantToolParameter(
        key: 'chart_type',
        label: '排盘类型',
        type: AssistantToolParameterType.choice,
        choices: ['bazi', 'ziwei'],
      ),
    ],
  );

  static const List<AssistantToolDefinition> _all = [
    structuredDiagnosis,
    yunqi,
    ziwei,
    bazi,
    yijing,
    xiaoliuren,
    meihua,
    dosage,
    ziwu,
    guji,
    knowledgeHub,
    medicalCases,
    almanac,
    diagnosisHistory,
    criticalIllness,
    solarTerms,
    yuxiaji,
    dream,
    guansha,
    sanshan,
    chenggu,
    shoushengDebt,
    huangdiSiji,
    savedCharts,
  ];

  static List<AssistantToolDefinition> get all =>
      List.unmodifiable(_all);

  static List<AssistantToolDefinition> quickActions(AssistantMode mode) =>
      _all.where((tool) => mode == AssistantMode.automatic || tool.modes.contains(mode)).toList(growable: false);

  /// Resolve a persisted tool action when a conversation is reopened.
  static AssistantToolDefinition? byId(String id) {
    for (final tool in _all) {
      if (tool.id == id) return tool;
    }
    return null;
  }

  /// Create a structured page-navigation request without performing UI work.
  static AssistantToolNavigationIntent navigationIntent({
    required AssistantToolDefinition tool,
    required AssistantToolArguments arguments,
    bool pageOwnsInput = false,
  }) {
    if (tool.id != arguments.toolId) {
      throw ArgumentError(
        'Navigation intent tool ID must match the resolved tool definition.',
      );
    }
    return AssistantToolNavigationIntent(
      toolId: tool.id,
      arguments: Map.unmodifiable(arguments.values),
      pageOwnsInput: pageOwnsInput,
    );
  }

  /// Navigation verbs that explicitly ask the App to open a tool page rather
  /// than compute in the current conversation.
  static const List<String> navigationVerbs = [
    '打开',
    '进入',
    '跳转到',
    '跳到',
    '去到',
    '切换到',
  ];

  /// Spoken category names that identify a group of registered tools rather
  /// than one specific tool. They still require an explicit navigation verb;
  /// the caller must clarify the concrete tool instead of guessing or asking
  /// the model to explain first.
  static const Map<String, List<String>> navigationGroupAliases = {
    '排盘工具': ['ziwei', 'bazi'],
    '排盘页面': ['ziwei', 'bazi'],
    '排盘': ['ziwei', 'bazi'],
    '起卦工具': ['yijing', 'xiaoliuren', 'meihua'],
    '起卦页面': ['yijing', 'xiaoliuren', 'meihua'],
    '起卦': ['yijing', 'xiaoliuren', 'meihua'],
    '开穴工具': ['ziwu_liuzhu'],
  };

  static final RegExp _navigationQuestionPattern = RegExp(
    r'(?:(?:怎么|如何|怎样|为什么|为啥|哪里|在哪)'
    r'[^，。；,.;!?！？\n]{0,10}(?:打开|进入|跳转到|跳到|去到|切换到)|'
    r'(?:打开|进入|跳转到|跳到|去到|切换到)'
    r'[^，。；,.;!?！？\n]{0,12}(?:怎么|如何|怎样|在哪|哪里))',
  );

  static bool _isNavigationQuestion(String normalized) =>
      _navigationQuestionPattern.hasMatch(normalized);

  static bool _toolModeAllows(
    AssistantToolDefinition tool,
    AssistantMode mode,
  ) =>
      mode == AssistantMode.automatic || tool.modes.contains(mode);

  /// "梅花" alone also names unrelated compounds such as 梅花针/梅花灸.
  /// Treat the bare short alias as the Meihua tool only when no such compound
  /// is present or when the full tool alias is written.
  static bool _aliasMatches(
    AssistantToolDefinition tool,
    String alias,
    String query,
  ) {
    if (!query.contains(alias)) return false;
    if (tool.id == 'meihua' && alias == '梅花') {
      if (query.contains('梅花易数')) return true;
      return !RegExp(r'梅花(?:针|灸|桩|拳|鹿|香|树)').hasMatch(query);
    }
    return true;
  }

  static bool _matchesAnyAlias(
    AssistantToolDefinition tool,
    String query,
  ) =>
      tool.aliases.any((alias) => _aliasMatches(tool, alias, query));

  static bool _isExplicitNavigationPhrase(
    String escapedName,
    String normalized,
  ) {
    final pattern =
        '(?:${navigationVerbs.join('|')})[^，。；,.;!?！？\\n]{0,12}(?:$escapedName)';
    return RegExp(pattern).hasMatch(normalized);
  }

  /// True when [query] contains an explicit navigation verb immediately before
  /// this tool's title or one of its aliases. Used by deterministic routing and
  /// by the screen's Page Tool handoff so "打开五运六气" never waits for the
  /// model to produce an explanation first. Questions such as "怎么打开…" ask
  /// for instructions rather than navigation and are not treated as explicit.
  static bool isExplicitNavigationTo(
    AssistantToolDefinition tool,
    String query,
  ) {
    final normalized = query.trim();
    if (normalized.isEmpty || _isNavigationQuestion(normalized)) {
      return false;
    }
    final names = <String>{
      tool.title,
      ...tool.aliases,
    }
        .where((name) => name.trim().isNotEmpty)
        .where((name) => _aliasMatches(tool, name, normalized))
        .map(RegExp.escape)
        .join('|');
    if (names.isEmpty) return false;
    return _isExplicitNavigationPhrase(names, normalized);
  }

  /// Return tools explicitly named after a navigation verb. Callers must
  /// clarify when more than one tool matches.
  static List<AssistantToolDefinition> matchExplicitNavigation(
    String query,
    AssistantMode mode,
  ) {
    final normalized = query.trim();
    if (normalized.isEmpty || _isNavigationQuestion(normalized)) {
      return const [];
    }
    final matchedIds = <String>{};
    for (final tool in _all) {
      if (!_toolModeAllows(tool, mode)) continue;
      if (isExplicitNavigationTo(tool, normalized)) matchedIds.add(tool.id);
    }
    // Concrete tool names take precedence over generic category words so
    // "打开八字排盘" never expands into the whole charting group.
    if (matchedIds.isNotEmpty) {
      return _all
          .where((tool) => matchedIds.contains(tool.id))
          .toList(growable: false);
    }
    for (final group in navigationGroupAliases.entries) {
      if (!_isExplicitNavigationPhrase(
        RegExp.escape(group.key),
        normalized,
      )) {
        continue;
      }
      for (final id in group.value) {
        final tool = byId(id);
        if (tool == null) continue;
        if (!_toolModeAllows(tool, mode)) continue;
        matchedIds.add(id);
      }
    }
    if (matchedIds.isEmpty) return const [];
    return _all
        .where((tool) => matchedIds.contains(tool.id))
        .toList(growable: false);
  }

  /// Match a short answer to a prior tool-type clarification. Unlike [match],
  /// this does not require an action verb; callers must require exactly one match.
  static List<AssistantToolDefinition> matchAliases(
    String query,
    AssistantMode mode,
  ) {
    final normalized = query.trim();
    if (normalized.isEmpty) return const [];
    return _all
        .where((tool) =>
            _toolModeAllows(tool, mode) &&
            _matchesAnyAlias(tool, normalized))
        .toList(growable: false);
  }

  /// Return every explicit action match. Callers must clarify when more than
  /// one tool is named; silently selecting the first registry entry is unsafe.
  static List<AssistantToolDefinition> matchAll(
    String query,
    AssistantMode mode,
  ) {
    final normalized = query.trim();
    if (normalized.isEmpty) return const [];
    // "怎么打开五运六气" asks for instructions; it is neither navigation
    // (handled by matchExplicitNavigation) nor a tool execution request.
    if (_isNavigationQuestion(normalized)) return const [];
    return _all.where((tool) {
      if (!_toolModeAllows(tool, mode)) return false;
      return _matchesAnyAlias(tool, normalized) &&
          tool.actionWords.any(normalized.contains);
    }).toList(growable: false);
  }

  static AssistantToolDefinition? match(String query, AssistantMode mode) {
    final matches = matchAll(query, mode);
    return matches.length == 1 ? matches.single : null;
  }

  static Widget _buildStructuredDiagnosis() =>
      throw StateError(
        'Structured diagnosis must run inside LocalAiInterviewScreen; '
        'the legacy diagnosis entry is disabled.',
      );
  static Widget _buildYunqi() => const YunQiScreen(returnResultOnComplete: true);
  static Widget _buildYunqiWithArguments(AssistantToolArguments arguments) {
    final rawDate = arguments['date']?.trim();
    DateTime? date;
    if (rawDate != null && rawDate.isNotEmpty) {
      final parsed = DateTime.tryParse(rawDate);
      // Only accept a calendar-valid YYYY-MM-DD value. DateTime.tryParse
      // rolls invalid days over (2026-02-30 -> 2026-03-02), which would
      // silently show a different date than the user asked for on page open.
      final normalized = parsed == null
          ? ''
          : '${parsed.year.toString().padLeft(4, '0')}-'
              '${parsed.month.toString().padLeft(2, '0')}-'
              '${parsed.day.toString().padLeft(2, '0')}';
      if (parsed != null && normalized == rawDate) date = parsed;
    }
    return YunQiScreen(
      returnResultOnComplete: true,
      initialDate: date,
    );
  }
  static Widget _buildZiwei() =>
      const ZiweiChartScreen(returnResultOnComplete: true);
  static Widget _buildBazi() =>
      const BaZiPaipanScreen(returnResultOnComplete: true);
  static Widget _buildYijing() =>
      const YiJingScreen(returnResultOnComplete: true);
  static Widget _buildXiaoliuren() =>
      const XiaoliurenScreen(returnResultOnComplete: true);
  static Widget _buildMeihua() =>
      const MeihuaScreen(returnResultOnComplete: true);
  static Widget _buildDosage() =>
      const DosageConverterScreen(returnResultOnComplete: true);
  static Widget _buildZiwu() => const ZiWuLiuZhuScreen(returnResultOnComplete: true);
  static Widget _buildGuji() => const GujiLibraryScreen();
  static Widget _buildKnowledgeHub() => const KnowledgeScreen();
  static Widget _buildMedicalCases() => const MedicalCaseLibraryScreen();
  static Widget _buildAlmanac() =>
      const DailyAlmanacScreen(returnResultOnComplete: true);
  static Widget _buildDiagnosisHistory() => const DiagnosisHistoryScreen();
  static Widget _buildCriticalIllness() => const CriticalIllnessListScreen();
  static Widget _buildSolarTerms() => const SolarTermSectionScreen();
  static Widget _buildYuxiaji() => const YuxiajiOmenScreen();
  static Widget _buildDream() => const DreamScreen();
  static Widget _buildGuansha() => const GuanshaScreen(returnResultOnComplete: true);
  static Widget _buildSanshan() => const SanshanLingqianScreen(returnResultOnComplete: true);
  static Widget _buildChenggu() => const ChengguBoneScreen(returnResultOnComplete: true);
  static Widget _buildShoushengDebt() => const ShoushengDebtScreen(returnResultOnComplete: true);
  static Widget _buildHuangdiSiji() => const HuangdiSijiScreen(returnResultOnComplete: true);
  static Widget _buildSavedCharts() => const SavedChartsScreen();
}
