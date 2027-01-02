import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/screens/assistant_tool_router.dart';
import 'package:nihaisha_app/services/assistant_conversation_orchestrator.dart';
import 'package:nihaisha_app/services/headless_tool_dispatcher.dart';

void main() {
  group('统一助手自动调度', () {
    test('普通寒暄和一般聊天保持自动/通用助手，不强行归类为学习', () {
      for (final query in ['你好', '你能做什么？', '今天有什么值得聊的？']) {
        final decision = AssistantConversationOrchestrator.resolve(
          query: query,
          selectedMode: AssistantMode.automatic,
        );
        expect(decision.mode, AssistantMode.automatic, reason: query);
        expect(decision.tool, isNull, reason: query);
        expect(decision.needsClarification, isFalse, reason: query);
      }
    });

    test('用户明确要求诊断时在同一对话调度现有规则问诊；只描述症状时先不自动诊断', () {
      for (final mode in [
        AssistantMode.automatic,
        AssistantMode.consultation,
      ]) {
        final decision = AssistantConversationOrchestrator.resolve(
          query: '最近不舒服，帮我诊断一下什么问题？',
          selectedMode: mode,
        );
        expect(decision.mode, AssistantMode.consultation);
        expect(decision.tool?.id, 'structured_diagnosis');
      }

      final narrativeOnly = AssistantConversationOrchestrator.resolve(
        query: '我最近三天偶尔头痛，睡眠后会缓解',
        selectedMode: AssistantMode.automatic,
      );
      expect(narrativeOnly.tool, isNull,
          reason: '只有症状叙述而没有诊断请求时先理解/澄清，不擅自进入规则辨证');
    });

    test('个人症状文本被识别为健康叙述，不进入工具意图模型', () {
      expect(
        AssistantConversationOrchestrator.shouldExcludeFromIntentModel(
          '我最近三天口苦，帮我排个盘',
        ),
        isTrue,
      );
      expect(
        AssistantConversationOrchestrator.shouldExcludeFromIntentModel(
          '我最近不舒服，帮我排个盘',
        ),
        isTrue,
      );
      expect(
        AssistantConversationOrchestrator.shouldExcludeFromIntentModel(
          '我有呼吸困难，帮我起卦',
        ),
        isTrue,
        reason: '个人健康叙述即使不含当前显式症状别名，也不进入工具意图模型',
      );
      expect(
        AssistantConversationOrchestrator.shouldExcludeFromIntentModel(
          '帮我排个盘',
        ),
        isFalse,
      );
    });

    test('个人症状叙述进入问诊助手', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '我最近三天口苦，睡眠不好，半夜容易醒',
        selectedMode: AssistantMode.automatic,
      );
      expect(decision.mode, AssistantMode.consultation);
      expect(decision.tool, isNull);
      expect(decision.needsClarification, isFalse);
    });

    test('方剂、本草实体命中与本轮可回查检索结果共同触发学习意图', () {
      for (final query in ['桔梗汤', '桔梗']) {
        final entityOnly = AssistantConversationOrchestrator.resolve(
          query: query,
          selectedMode: AssistantMode.automatic,
          hasStructuredKnowledgeEntity: true,
          hasKnowledgeRetrievalResult: false,
        );
        expect(entityOnly.mode, AssistantMode.automatic,
            reason: '只有实体命中、没有可回查资料时不伪装成知识问答');

        final resolved = AssistantConversationOrchestrator.resolve(
          query: query,
          selectedMode: AssistantMode.automatic,
          hasStructuredKnowledgeEntity: true,
          hasKnowledgeRetrievalResult: true,
        );
        expect(resolved.mode, AssistantMode.learning, reason: query);
        expect(resolved.tool, isNull, reason: query);
        expect(resolved.needsClarification, isFalse, reason: query);
      }

      final personalSymptoms = AssistantConversationOrchestrator.resolve(
        query: '我最近咽痛，想了解桔梗汤',
        selectedMode: AssistantMode.automatic,
        hasStructuredKnowledgeEntity: true,
        hasKnowledgeRetrievalResult: true,
      );
      expect(personalSymptoms.mode, AssistantMode.consultation);
    });

    test('中医概念和经典条文问题进入学习助手', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '《伤寒论》第172条原文和黄芩汤的关系是什么？',
        selectedMode: AssistantMode.automatic,
      );
      expect(decision.mode, AssistantMode.learning);
      expect(decision.tool, isNull);
    });

    test('已注册术数领域的常识、原理与学习问题进入玄学解释，不启动计算工具', () {
      for (final query in [
        '《小六壬》大安的五行、方位、吉凶分别是什么？',
        '解释梅花易数的体用关系',
        '紫微斗数十四主星分别是什么？',
        '紫薇斗数的命宫是什么意思？',
        '紫微斗数的历史背景',
        '八字是什么？',
        '八字十神的原理是什么？',
        '系统学习八字基础知识',
        '小六壬和梅花易数有什么区别？',
        '周公解梦是什么意思？',
      ]) {
        final decision = AssistantConversationOrchestrator.resolve(
          query: query,
          selectedMode: AssistantMode.automatic,
        );
        expect(decision.mode, AssistantMode.metaphysics, reason: query);
        expect(decision.tool, isNull, reason: query);
        expect(decision.needsClarification, isFalse, reason: query);
      }
    });

    test('不带通用学习提示词的术数关键词仍进入玄学模式', () {
      for (final query in [
        '大安对应什么六神',
        '小六壬的大安对应什么六神',
      ]) {
        final decision = AssistantConversationOrchestrator.resolve(
          query: query,
          selectedMode: AssistantMode.automatic,
        );
        expect(decision.mode, AssistantMode.metaphysics, reason: query);
        expect(decision.tool, isNull, reason: query);
        expect(decision.needsClarification, isFalse, reason: query);
      }
    });

    test('六宫名结合五行、方位等知识词进入玄学解释', () {
      for (final query in [
        '大安的五行是什么',
        '大安五行属什么',
        '大安的方位在哪里',
        '留连的五行是什么',
      ]) {
        final decision = AssistantConversationOrchestrator.resolve(
          query: query,
          selectedMode: AssistantMode.automatic,
        );
        expect(decision.mode, AssistantMode.metaphysics, reason: query);
        expect(decision.tool, isNull, reason: query);
        expect(decision.needsClarification, isFalse, reason: query);
      }
    });

    test('五运六气领域优先于同句的小六壬宫名，独立宫名仍进入玄学', () {
      final yunqiTermWithoutKnowledgeCue =
          AssistantConversationOrchestrator.resolve(
        query: '五运六气空亡',
        selectedMode: AssistantMode.automatic,
      );
      expect(
        yunqiTermWithoutKnowledgeCue.mode,
        AssistantMode.automatic,
      );
      expect(yunqiTermWithoutKnowledgeCue.tool, isNull);

      final yunqiKnowledgeQuestion =
          AssistantConversationOrchestrator.resolve(
        query: '五运六气空亡的含义是什么',
        selectedMode: AssistantMode.automatic,
      );
      expect(yunqiKnowledgeQuestion.mode, AssistantMode.learning);
      expect(yunqiKnowledgeQuestion.tool, isNull);

      final palaceOnly = AssistantConversationOrchestrator.resolve(
        query: '空亡',
        selectedMode: AssistantMode.automatic,
      );
      expect(palaceOnly.mode, AssistantMode.metaphysics);
      expect(palaceOnly.tool, isNull);
    });

    test('工具选择待处理时的非五运六气术数知识问题仍进入玄学解释', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '八字十神的原理是什么？',
        selectedMode: AssistantMode.automatic,
        currentMode: AssistantMode.metaphysics,
        pendingToolSelection: true,
      );
      expect(decision.mode, AssistantMode.metaphysics);
      expect(decision.tool, isNull);
      expect(decision.needsClarification, isFalse);
    });

    test('明确要求排盘的复合解释请求仍调用确定性工具', () {
      for (final query in [
        '请帮我排紫微斗数盘，并解释十四主星',
        '紫微斗数排盘并解释十四主星',
      ]) {
        final decision = AssistantConversationOrchestrator.resolve(
          query: query,
          selectedMode: AssistantMode.automatic,
        );
        expect(decision.mode, AssistantMode.metaphysics, reason: query);
        expect(decision.tool?.id, 'ziwei', reason: query);
      }
    });

    test('排盘历史背景问题不得被误识别为实际排盘指令', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '紫微斗数排盘的历史背景',
        selectedMode: AssistantMode.automatic,
      );
      expect(decision.mode, AssistantMode.metaphysics);
      expect(decision.tool, isNull);
      expect(decision.needsClarification, isFalse);
    });

    test('五运六气的明确中医原理学习仍进入学习助手', () {
      for (final query in ['学习五运六气推算原理', '五运六气推算原理', '五运六气课程']) {
        final decision = AssistantConversationOrchestrator.resolve(
          query: query,
          selectedMode: AssistantMode.automatic,
        );
        expect(decision.mode, AssistantMode.learning, reason: query);
        expect(decision.tool, isNull, reason: query);
      }
    });

    test('工具澄清后补充的日期仍进入五运六气 typed arguments', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '五运六气 2026-11-06',
        selectedMode: AssistantMode.automatic,
        currentMode: AssistantMode.metaphysics,
        pendingToolSelection: true,
      );
      expect(decision.tool?.id, 'yunqi');
      expect(decision.toolArguments?['date'], '2026-11-06');
    });

    test('玄学工具澄清后的原理问题仍进入学习，不启动计算器', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '五运六气推算原理',
        selectedMode: AssistantMode.automatic,
        currentMode: AssistantMode.metaphysics,
        pendingToolSelection: true,
      );
      expect(decision.mode, AssistantMode.learning);
      expect(decision.tool, isNull);
    });

    test('学习五运六气推算原理进入学习助手，不启动计算器', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '学习五运六气推算原理',
        selectedMode: AssistantMode.automatic,
      );
      expect(decision.mode, AssistantMode.learning);
      expect(decision.tool, isNull);
    });

    test('介绍医案检索方式进入学习助手，不直接打开资料页', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '介绍一下医案检索的方式',
        selectedMode: AssistantMode.automatic,
      );
      expect(decision.mode, AssistantMode.learning);
      expect(decision.tool, isNull);
    });

    test('明确工具动作自动路由五运六气', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '帮我推算五运六气',
        selectedMode: AssistantMode.automatic,
      );
      expect(decision.mode, AssistantMode.metaphysics);
      expect(decision.tool?.id, 'yunqi');
    });

    test('五运六气请求中的日期进入 typed tool arguments', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '帮我推算五运六气，日期 2026-11-06',
        selectedMode: AssistantMode.automatic,
      );
      expect(decision.tool?.id, 'yunqi');
      expect(decision.toolArguments?.toolId, 'yunqi');
      expect(decision.toolArguments?['date'], '2026-11-06');
    });

    test('每日黄历明确日期进入 Headless 参数，非法日期原样保留待拒绝', () {
      final valid = AssistantConversationOrchestrator.resolve(
        query: '帮我查询黄历 2026-11-12',
        selectedMode: AssistantMode.automatic,
      );
      expect(valid.tool?.id, 'almanac');
      expect(valid.toolArguments?['date'], '2026-11-12');

      final invalid = AssistantConversationOrchestrator.resolve(
        query: '帮我查询黄历 2026-02-30',
        selectedMode: AssistantMode.automatic,
      );
      expect(invalid.tool?.id, 'almanac');
      expect(invalid.toolArguments?['date'], '2026-02-30');
      expect(invalid.toolArguments!.validateAgainst(invalid.tool!), isNotEmpty);
    });

    test('今日与明日黄历使用设备本地日期，不依赖模型推断', () {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final tomorrow = today.add(const Duration(days: 1));
      String iso(DateTime date) =>
          '${date.year.toString().padLeft(4, '0')}-'
          '${date.month.toString().padLeft(2, '0')}-'
          '${date.day.toString().padLeft(2, '0')}';

      final todayDecision = AssistantConversationOrchestrator.resolve(
        query: '查询今日黄历',
        selectedMode: AssistantMode.automatic,
      );
      final tomorrowDecision = AssistantConversationOrchestrator.resolve(
        query: '查看明天黄历',
        selectedMode: AssistantMode.automatic,
      );
      expect(todayDecision.tool?.id, 'almanac');
      expect(todayDecision.toolArguments?['date'], iso(today));
      expect(tomorrowDecision.tool?.id, 'almanac');
      expect(tomorrowDecision.toolArguments?['date'], iso(tomorrow));
    });

    test('玄学助手模式下也能直接调度五运六气计算器', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '推算五运六气',
        selectedMode: AssistantMode.metaphysics,
      );
      expect(decision.mode, AssistantMode.metaphysics);
      expect(decision.tool?.id, 'yunqi');
    });

    test('明确排盘动作自动进入玄学工具域', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '帮我排八字',
        selectedMode: AssistantMode.automatic,
      );
      expect(decision.mode, AssistantMode.metaphysics);
      expect(decision.tool?.id, 'bazi');
    });

    test('紫微请求在对话中抽取出生参数并校验完整性', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '帮我排一个紫微斗数命盘',
        selectedMode: AssistantMode.automatic,
      );
      expect(decision.tool?.id, 'ziwei');
      expect(decision.toolArguments?.values, isEmpty);

      final parsed = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.ziwei,
        '出生日期：1990年1月2日；出生时间：08:30；性别：男；出生地：上海市',
      );
      expect(parsed.values, const {
        'birth_date': '1990-01-02',
        'birth_time': '08:30',
        'gender': 'male',
        'birthplace': '上海市',
      });
      expect(parsed.validateAgainst(AssistantToolRouter.ziwei), isEmpty);

      final ambiguous = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.ziwei,
        '出生日期：1990-02-30；出生时间：25:70；可能是男也可能是女；出生地：朝阳',
      );
      final errors = ambiguous.validateAgainst(AssistantToolRouter.ziwei);
      expect(errors.join('；'), contains('出生日期'));
      expect(errors.join('；'), contains('出生时间'));
      expect(errors.join('；'), contains('性别'));
      expect(ambiguous['gender'], isNull);
      expect(ambiguous['birthplace'], '朝阳');
    });

    test('紫微农历日期不转换为公历，要求用户明确提供公历日期', () {
      final parsed = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.ziwei,
        '农历1990年正月初二出生，出生时间早上8点，帮我排紫微斗数',
      );
      expect(parsed['birth_date'], 'LUNAR_DATE_NOT_SUPPORTED');
      expect(parsed['birth_time'], isNull,
          reason: '没有 HH:mm 明确钟表时间时不猜测时刻');
      expect(
        parsed.validateAgainst(AssistantToolRouter.ziwei),
        isNotEmpty,
      );
    });

    test('八字请求在对话中抽取出生参数并校验完整性', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '帮我排八字',
        selectedMode: AssistantMode.automatic,
      );
      expect(decision.tool?.id, 'bazi');
      expect(decision.toolArguments?.values, isEmpty);

      final parsed = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.bazi,
        '出生日期：1990年1月2日；出生时间：08:30；性别：男；出生地：上海市',
      );
      expect(parsed.values, const {
        'birth_date': '1990-01-02',
        'birth_time': '08:30',
        'gender': 'male',
        'birthplace': '上海市',
      });
      expect(parsed.validateAgainst(AssistantToolRouter.bazi), isEmpty);

      final invalid = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.bazi,
        '出生日期：1990-02-31；出生时间：25:70；性别：女；出生地：朝阳',
      );
      final errors = invalid.validateAgainst(AssistantToolRouter.bazi);
      expect(errors.join('；'), contains('出生日期'));
      expect(errors.join('；'), contains('出生时间'));
      expect(invalid['gender'], 'female');
      expect(invalid['birthplace'], '朝阳');
    });

    test('八字槽位模型只在缺失字段有明确线索时调用', () {
      expect(
        AssistantConversationOrchestrator.shouldUseBaziSlotModel(
          '帮我排八字',
          const {'birth_date', 'birth_time', 'gender', 'birthplace'},
        ),
        isFalse,
      );
      expect(
        AssistantConversationOrchestrator.shouldUseBaziSlotModel(
          '我在上海市出生，早上八点半，帮我排八字',
          const {'birth_time', 'birthplace'},
        ),
        isTrue,
      );
      expect(
        AssistantConversationOrchestrator.shouldUseBaziSlotModel(
          '我最近三天口苦，早上八点半，在上海市出生，帮我排八字',
          const {'birth_time', 'birthplace'},
        ),
        isFalse,
        reason: '个人症状叙述不得进入非医疗术数参数抽取模型',
      );
    });

    test('农历出生日期不进入公历参数，也不交给槽位模型猜算', () {
      final parsed = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.bazi,
        '农历1990年1月2日出生，帮我排八字',
      );
      expect(parsed['birth_date'], isNull);
      expect(
        AssistantConversationOrchestrator.shouldUseBaziSlotModel(
          '农历1990年1月2日出生，帮我排八字',
          const {'birth_date'},
        ),
        isFalse,
      );
    });

    test('八字与关煞的多出生日期和多时刻不默认选取第一个候选', () {
      const query =
          '出生日期：1990-01-02 或 1991年2月3日；出生时间：08:30 或 09:30；性别：男；出生地：上海市';

      for (final tool in [
        AssistantToolRouter.bazi,
        AssistantToolRouter.guansha,
      ]) {
        final parsed = AssistantConversationOrchestrator.argumentsFor(
          tool,
          query,
        );
        expect(
          parsed['birth_date'],
          'AMBIGUOUS_DATE_SELECTION',
          reason: tool.id,
        );
        expect(
          parsed['birth_time'],
          'AMBIGUOUS_TIME_SELECTION',
          reason: tool.id,
        );
        final errors = parsed.validateAgainst(tool).join('；');
        expect(errors, contains('出生日期'));
        expect(errors, contains('出生时间'));
        expect(errors, contains('多个候选'));
      }
    });

    test('紫微多出生日期和多时刻不默认选取第一个候选', () {
      final parsed = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.ziwei,
        '出生日期：1990-01-02 或 1991-02-03；出生时间：08:30 或 09:30；性别：男；出生地：上海市',
      );

      expect(parsed['birth_date'], 'AMBIGUOUS_DATE_SELECTION');
      expect(parsed['birth_time'], 'AMBIGUOUS_TIME_SELECTION');
      final errors = parsed.validateAgainst(AssistantToolRouter.ziwei).join('；');
      expect(errors, contains('出生日期'));
      expect(errors, contains('出生时间'));
      expect(errors, contains('多个候选'));
    });

    test('出生日期和时刻的同值不同格式重复书写不会误判为歧义', () {
      const query =
          '出生日期：1990-01-02；另写公历日期1990年1月2日；出生时间：08:30；另写当地钟表时间8:30；性别：男；出生地：上海市';

      for (final tool in [
        AssistantToolRouter.bazi,
        AssistantToolRouter.guansha,
        AssistantToolRouter.ziwei,
      ]) {
        final parsed = AssistantConversationOrchestrator.argumentsFor(
          tool,
          query,
        );
        expect(parsed['birth_date'], '1990-01-02', reason: tool.id);
        expect(parsed['birth_time'], '08:30', reason: tool.id);
        expect(parsed.validateAgainst(tool), isEmpty, reason: tool.id);
      }
    });

    test('八字自然语言中男女信息冲突时不确定性别', () {
      final parsed = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.bazi,
        '出生日期：1990-01-02；出生时间：08:30；可能是男也可能是女；出生地：上海市',
      );
      expect(parsed['gender'], isNull);
      expect(
        parsed.validateAgainst(AssistantToolRouter.bazi).join('；'),
        contains('性别'),
      );
    });

    test('小六壬在对话中提取公历日期、时辰和明确口径', () {
      final parsed = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.xiaoliuren,
        '小六壬起课，公历日期：2026年11月14日，午时，起课口径：通行掌诀',
      );
      expect(parsed.values, const {
        'date': '2026-11-14',
        'hour': '午时',
        'rule': 'common',
      });
      expect(parsed.validateAgainst(AssistantToolRouter.xiaoliuren), isEmpty);

      final duoneng = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.xiaoliuren,
        '小六壬，2026-11-14，午时，《多能鄙事》卷八',
      );
      expect(duoneng.values, const {
        'date': '2026-11-14',
        'hour': '午时',
        'rule': 'duoneng',
      });
      expect(duoneng.validateAgainst(AssistantToolRouter.xiaoliuren), isEmpty);
    });

    test('小六壬不默认时辰或起课口径，农历日期明确拒绝', () {
      final missing = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.xiaoliuren,
        '小六壬起课，公历日期：2026-11-14',
      );
      expect(missing['date'], '2026-11-14');
      expect(missing['hour'], isNull);
      expect(missing['rule'], isNull);
      final errors = missing.validateAgainst(AssistantToolRouter.xiaoliuren);
      expect(errors.join('；'), contains('时辰'));
      expect(errors.join('；'), contains('起课口径'));

      final lunar = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.xiaoliuren,
        '农历2026年十月初五，午时，通行掌诀，小六壬起课',
      );
      expect(lunar['date'], 'LUNAR_DATE_NOT_SUPPORTED');
      expect(lunar.validateAgainst(AssistantToolRouter.xiaoliuren), isNotEmpty);
    });

    test('小六壬多日期、多时辰和多口径均保留为待澄清状态', () {
      final multipleDates = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.xiaoliuren,
        '小六壬，2026-11-14或2026-11-15，午时，通行掌诀',
      );
      expect(multipleDates['date'], 'AMBIGUOUS_DATE_SELECTION');
      expect(multipleDates.validateAgainst(AssistantToolRouter.xiaoliuren), isNotEmpty);

      final multipleHours = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.xiaoliuren,
        '小六壬，2026-11-14，午时或未时，通行掌诀',
      );
      expect(multipleHours['hour'], 'AMBIGUOUS_HOUR_SELECTION');
      expect(multipleHours.validateAgainst(AssistantToolRouter.xiaoliuren), isNotEmpty);

      final multipleRules = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.xiaoliuren,
        '小六壬，2026-11-14，午时，通行掌诀或多能鄙事',
      );
      expect(multipleRules['rule'], 'AMBIGUOUS_RULE_SELECTION');
      expect(multipleRules.validateAgainst(AssistantToolRouter.xiaoliuren), isNotEmpty);
    });

    test('小六壬明确工具请求中的多日期或多选择先澄清，不执行', () {
      final dates = AssistantConversationOrchestrator.resolve(
        query: '小六壬起课，2026-11-14或2026-11-15，午时，通行掌诀',
        selectedMode: AssistantMode.metaphysics,
      );
      expect(dates.needsClarification, isTrue);
      expect(dates.clarification, contains('多个公历日期'));

      final hours = AssistantConversationOrchestrator.resolve(
        query: '小六壬起课，2026-11-14，午时或未时，通行掌诀',
        selectedMode: AssistantMode.metaphysics,
      );
      expect(hours.needsClarification, isTrue);
      expect(hours.clarification, contains('多个时辰'));

      final rules = AssistantConversationOrchestrator.resolve(
        query: '小六壬起课，2026-11-14，午时，通行掌诀或多能鄙事',
        selectedMode: AssistantMode.metaphysics,
      );
      expect(rules.needsClarification, isTrue);
      expect(rules.clarification, contains('两种起课口径'));
    });

    test('八字出生日期支持常见中文公历格式', () {
      final parsed = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.bazi,
        '1990年1月2日，时间 8:30，男性，出生地：上海市',
      );
      expect(parsed['birth_date'], '1990-01-02');
      expect(parsed['birth_time'], '08:30');
      expect(parsed['gender'], 'male');
    });

    test('没有个人语境的单独症状先澄清，不擅自问诊', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '头痛',
        selectedMode: AssistantMode.automatic,
      );
      expect(decision.needsClarification, isTrue);
      expect(decision.clarification, contains('本人目前的情况'));
      expect(decision.tool, isNull);
    });

    test('问诊中的简短追问沿用问诊角色', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '三天',
        selectedMode: AssistantMode.automatic,
        currentMode: AssistantMode.consultation,
      );
      expect(decision.mode, AssistantMode.consultation);
      expect(decision.needsClarification, isFalse);
    });

    test('学习中的追问沿用学习角色', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '为什么',
        selectedMode: AssistantMode.automatic,
        currentMode: AssistantMode.learning,
      );
      expect(decision.mode, AssistantMode.learning);
      expect(decision.needsClarification, isFalse);
    });

    test('明确的知识问题可以从问诊角色切换到学习角色', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '口苦是什么',
        selectedMode: AssistantMode.automatic,
        currentMode: AssistantMode.consultation,
      );
      expect(decision.mode, AssistantMode.learning);
    });

    test('手动学习模式中的工具相关解释请求不启动工具页面', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '介绍一下医案检索的方式',
        selectedMode: AssistantMode.learning,
      );
      expect(decision.mode, AssistantMode.learning);
      expect(decision.tool, isNull);
      expect(decision.needsClarification, isFalse);
    });

    test('用户明确选择角色时尊重手动模式，不擅自改派', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '介绍一下五运六气',
        selectedMode: AssistantMode.consultation,
      );
      expect(decision.mode, AssistantMode.consultation);
      expect(decision.tool, isNull);
    });

    test('没有指定类型的排盘请求先询问工具类型', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '帮我排个盘',
        selectedMode: AssistantMode.automatic,
      );
      expect(decision.needsClarification, isTrue);
      expect(decision.clarification, contains('紫微斗数'));
      expect(decision.clarification, contains('八字四柱'));
    });

    test('排盘澄清生成受限的紫微/八字候选集', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '帮我排个盘',
        selectedMode: AssistantMode.automatic,
      );

      expect(decision.needsClarification, isTrue);
      expect(
        decision.candidateTools.map((tool) => tool.id),
        ['ziwei', 'bazi'],
        reason: '两种排盘都能在当前对话内确定性执行，候选集允许交给受约束的 E4B 选择',
      );
      expect(
        decision.candidateTools.every((tool) => HeadlessToolDispatcher.hasExecutor(tool.id)),
        isTrue,
      );
    });

    test('起卦澄清生成不超过六项的候选集', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '帮我起卦',
        selectedMode: AssistantMode.automatic,
      );

      expect(decision.needsClarification, isTrue);
      expect(
        decision.candidateTools.map((tool) => tool.id),
        ['yijing', 'xiaoliuren', 'meihua'],
        reason: '三种起卦能力均已具备 Headless 执行器，受约束候选可交给 E4B 选择',
      );
    });

    test('只有全部具备 Headless 执行器的候选集才交给 E4B', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '推算五运六气，并查询黄历',
        selectedMode: AssistantMode.metaphysics,
      );

      expect(decision.needsClarification, isTrue);
      expect(
        decision.candidateTools.map((tool) => tool.id),
        ['yunqi', 'almanac'],
      );
      expect(
        decision.candidateTools.every((tool) => HeadlessToolDispatcher.hasExecutor(tool.id)),
        isTrue,
      );
    });

    test('问诊和学习路由不生成工具候选，避免送入工具意图判别器', () {
      final consultation = AssistantConversationOrchestrator.resolve(
        query: '我最近三天口苦，睡眠不好',
        selectedMode: AssistantMode.automatic,
      );
      final learning = AssistantConversationOrchestrator.resolve(
        query: '讲讲《伤寒论》的历史背景',
        selectedMode: AssistantMode.automatic,
      );

      expect(consultation.mode, AssistantMode.consultation);
      expect(consultation.candidateTools, isEmpty);
      expect(learning.mode, AssistantMode.learning);
      expect(learning.candidateTools, isEmpty);
    });

    test('没有指定体系的起卦请求先询问工具类型', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '帮我起卦',
        selectedMode: AssistantMode.automatic,
      );
      expect(decision.needsClarification, isTrue);
      expect(decision.clarification, contains('易经'));
      expect(decision.clarification, contains('小六壬'));
      expect(decision.clarification, contains('梅花易数'));
    });

    test('排盘澄清后仅回答工具名称即可进入对应排盘工具', () {
      final first = AssistantConversationOrchestrator.resolve(
        query: '帮我排个盘',
        selectedMode: AssistantMode.automatic,
      );
      expect(first.needsClarification, isTrue);
      expect(first.expectsToolSelection, isTrue);

      final answer = AssistantConversationOrchestrator.resolve(
        query: '紫微斗数',
        selectedMode: AssistantMode.automatic,
        currentMode: first.mode,
        pendingToolSelection: first.expectsToolSelection,
      );
      expect(answer.mode, AssistantMode.metaphysics);
      expect(answer.tool?.id, 'ziwei');
      expect(answer.needsClarification, isFalse);
    });

    test('起卦澄清后可识别短答案，多个工具答案继续澄清', () {
      final first = AssistantConversationOrchestrator.resolve(
        query: '帮我起卦',
        selectedMode: AssistantMode.automatic,
      );
      expect(first.expectsToolSelection, isTrue);
      final answer = AssistantConversationOrchestrator.resolve(
        query: '小六壬',
        selectedMode: AssistantMode.automatic,
        currentMode: first.mode,
        pendingToolSelection: first.expectsToolSelection,
      );
      expect(answer.tool?.id, 'xiaoliuren');

      final ambiguous = AssistantConversationOrchestrator.resolve(
        query: '易经和梅花易数',
        selectedMode: AssistantMode.automatic,
        currentMode: first.mode,
        pendingToolSelection: first.expectsToolSelection,
      );
      expect(ambiguous.needsClarification, isTrue);
      expect(ambiguous.clarification, contains('只选择其中一个'));
    });

    test('工具手动模式中的澄清答案不要求重复动作词', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '经方剂量换算',
        selectedMode: AssistantMode.tools,
        currentMode: AssistantMode.tools,
        pendingToolSelection: true,
      );
      expect(decision.tool?.id, 'dosage');
    });

    test('只有存在待选工具澄清状态时，短工具别名才允许启动页面', () {
      final ordinaryMention = AssistantConversationOrchestrator.resolve(
        query: '紫微斗数',
        selectedMode: AssistantMode.automatic,
        currentMode: AssistantMode.metaphysics,
      );
      expect(ordinaryMention.tool, isNull);
      expect(ordinaryMention.expectsToolSelection, isFalse);

      final pendingChoice = AssistantConversationOrchestrator.resolve(
        query: '紫微斗数',
        selectedMode: AssistantMode.automatic,
        currentMode: AssistantMode.metaphysics,
        pendingToolSelection: true,
      );
      expect(pendingChoice.tool?.id, 'ziwei');
    });

    test('待选工具期间询问已注册术数领域的历史背景应进入玄学解释', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '紫微斗数的历史背景',
        selectedMode: AssistantMode.automatic,
        currentMode: AssistantMode.metaphysics,
        pendingToolSelection: true,
      );
      expect(decision.mode, AssistantMode.metaphysics);
      expect(decision.tool, isNull);
      expect(decision.expectsToolSelection, isFalse);
    });

    test('待选工具状态可被明确取消，或由本人症状请求接管', () {
      final cancelled = AssistantConversationOrchestrator.resolve(
        query: '算了，先不排了',
        selectedMode: AssistantMode.automatic,
        currentMode: AssistantMode.metaphysics,
        pendingToolSelection: true,
      );
      expect(cancelled.expectsToolSelection, isFalse);
      expect(cancelled.tool, isNull);
      expect(cancelled.needsClarification, isTrue);
      expect(cancelled.clarification, contains('已取消本次工具选择'));

      // Cancellation must also work from the role tabs, not only automatic.
      for (final mode in const [
        AssistantMode.tools,
        AssistantMode.metaphysics,
        AssistantMode.learning,
        AssistantMode.consultation,
      ]) {
        final decision = AssistantConversationOrchestrator.resolve(
          query: '取消',
          selectedMode: mode,
          currentMode: mode,
          pendingToolSelection: true,
        );
        expect(decision.expectsToolSelection, isFalse, reason: mode.name);
        expect(decision.tool, isNull, reason: mode.name);
        expect(decision.needsClarification, isTrue, reason: mode.name);
        expect(decision.clarification, contains('已取消本次工具选择'));
      }

      final symptom = AssistantConversationOrchestrator.resolve(
        query: '我最近头痛',
        selectedMode: AssistantMode.automatic,
        currentMode: AssistantMode.metaphysics,
        pendingToolSelection: true,
      );
      expect(symptom.mode, AssistantMode.consultation);
      expect(symptom.expectsToolSelection, isFalse);
    });

    test('子午流注将今天/明天相对日期解析为设备本地日期，现在的精确时刻仍由 App 边界注入', () {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final tomorrow = today.add(const Duration(days: 1));
      String iso(DateTime date) =>
          '${date.year.toString().padLeft(4, '0')}-'
          '${date.month.toString().padLeft(2, '0')}-'
          '${date.day.toString().padLeft(2, '0')}';

      final todayArgs = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.ziwu,
        '今天10:30开穴',
      );
      expect(todayArgs.values, {'date': iso(today), 'time': '10:30'});

      final tomorrowArgs = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.ziwu,
        '明天子午流注开穴',
      );
      expect(tomorrowArgs.values, {'date': iso(tomorrow)});

      // "现在" alone still lets the App read the exact device time.
      final nowArgs = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.ziwu,
        '现在开穴',
      );
      expect(nowArgs.values, isEmpty);

      // A malformed year filter still becomes a clarification sentinel.
      final unparsed = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.ziwu,
        '2026年开穴',
      );
      expect(unparsed['date'], 'UNPARSED_DATE');
    });

    test('后天五运六气使用设备本地后天日期，不静默回退到今天', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '帮我推算后天的五运六气',
        selectedMode: AssistantMode.automatic,
      );
      final now = DateTime.now();
      final expected = DateTime(now.year, now.month, now.day + 2);
      expect(decision.tool?.id, 'yunqi');
      expect(
        decision.toolArguments?['date'],
        '${expected.year.toString().padLeft(4, '0')}-'
        '${expected.month.toString().padLeft(2, '0')}-'
        '${expected.day.toString().padLeft(2, '0')}',
      );
    });

    test('梅花易数与小六壬同样解析后天日期，梅花不静默回退到今天', () {
      final expectedDate = () {
        final now = DateTime.now();
        final date = DateTime(now.year, now.month, now.day + 2);
        return '${date.year.toString().padLeft(4, '0')}-'
            '${date.month.toString().padLeft(2, '0')}-'
            '${date.day.toString().padLeft(2, '0')}';
      }();

      final meihua = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.meihua,
        '梅花易数时间起卦，后天',
      );
      expect(meihua['method'], 'time');
      expect(meihua['date'], expectedDate);

      final xiaoliuren = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.xiaoliuren,
        '小六壬起课，后天，午时，通行掌诀',
      );
      expect(xiaoliuren.values, {
        'date': expectedDate,
        'hour': '午时',
        'rule': 'common',
      });
      expect(
        xiaoliuren.validateAgainst(AssistantToolRouter.xiaoliuren),
        isEmpty,
      );
    });

    test('子午流注的全部十二时辰名都进入时刻追问，不静默按当前时刻计算', () {
      for (final branch in const [
        '子', '丑', '寅', '卯', '辰', '巳',
        '午', '未', '申', '酉', '戌', '亥',
      ]) {
        final parsed = AssistantConversationOrchestrator.argumentsFor(
          AssistantToolRouter.ziwu,
          '${branch}时开穴',
        );
        expect(parsed['time'], 'UNPARSED_TIME', reason: branch);
        expect(parsed['date'], isNull, reason: branch);
      }
      // No shichen/time word: "现在" still defers to the App execution clock.
      expect(
        AssistantConversationOrchestrator.argumentsFor(
          AssistantToolRouter.ziwu,
          '子午流注开穴',
        ).values,
        isEmpty,
      );
    });

    test('日期参数保留原始输入，由执行边界拒绝无效日历日期', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '帮我推算五运六气 2026-02-30',
        selectedMode: AssistantMode.automatic,
      );
      expect(decision.tool?.id, 'yunqi');
      expect(decision.toolArguments?.values, const {'date': '2026-02-30'});
      expect(
        decision.toolArguments!.validateAgainst(decision.tool!),
        isNotEmpty,
      );
    });

    test('手动玄学模式的泛化排盘请求也会先澄清', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '帮我排个盘',
        selectedMode: AssistantMode.metaphysics,
      );
      expect(decision.needsClarification, isTrue);
      expect(decision.expectsToolSelection, isTrue);
    });

    test('统一助手工具注册表覆盖 ToolsScreen 的全部可调用业务页面', () {
      final ids = AssistantToolRouter.all.map((tool) => tool.id).toSet();
      expect(ids.length, AssistantToolRouter.all.length);
      expect(ids, containsAll(<String>[
        'structured_diagnosis', 'yunqi', 'ziwei', 'bazi', 'yijing',
        'xiaoliuren', 'meihua', 'dosage', 'ziwu_liuzhu', 'guji_library',
        'medical_cases', 'almanac', 'diagnosis_history', 'critical_illness',
        'solar_terms', 'yuxiaji_omen', 'dream', 'guansha',
        'sanshan_lingqian', 'chenggu', 'shousheng_debt', 'huangdi_siji',
        'saved_charts',
      ]));
    });

    test('玄学工具路由保持民俗工具边界，不混入医学问诊', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '帮我测算小儿关煞',
        selectedMode: AssistantMode.automatic,
      );
      expect(decision.mode, AssistantMode.metaphysics);
      expect(decision.tool?.id, 'guansha');
    });

    test('工具角色能路由到此前未接入 AI 的实用工具', () {
      final cases = <({String query, String id})>[
        (query: '打开诊断历史趋势', id: 'diagnosis_history'),
        (query: '查阅闭门课重症临床', id: 'critical_illness'),
        (query: '查询玉匣灵兆', id: 'yuxiaji_omen'),
        (query: '搜索周公解梦', id: 'dream'),
        (query: '测算小儿关煞', id: 'guansha'),
        (query: '帮我抽三山灵签', id: 'sanshan_lingqian'),
        (query: '计算袁天罡称骨', id: 'chenggu'),
        (query: '查询受生债', id: 'shousheng_debt'),
        (query: '查看黄帝四季歌', id: 'huangdi_siji'),
        (query: '打开我的命盘库', id: 'saved_charts'),
      ];
      for (final item in cases) {
        final decision = AssistantConversationOrchestrator.resolve(
          query: item.query,
          selectedMode: AssistantMode.automatic,
        );
        expect(decision.tool?.id, item.id, reason: item.query);
      }
      final solar = AssistantConversationOrchestrator.resolve(
        query: '打开节气养生',
        selectedMode: AssistantMode.automatic,
      );
      expect(solar.tool?.id, 'solar_terms');
      expect(solar.needsClarification, isFalse);
    });

    test('显式打开工具走确定性路由，不被解释线索拖入模型', () {
      final cases = <({String query, String id, AssistantMode mode})>[
        (
          query: '打开五运六气',
          id: 'yunqi',
          mode: AssistantMode.metaphysics,
        ),
        (
          query: '打开五运六气并解释一下',
          id: 'yunqi',
          mode: AssistantMode.metaphysics,
        ),
        (
          query: '打开紫微斗数',
          id: 'ziwei',
          mode: AssistantMode.metaphysics,
        ),
        (
          query: '打开八字排盘',
          id: 'bazi',
          mode: AssistantMode.metaphysics,
        ),
        (
          query: '打开易经',
          id: 'yijing',
          mode: AssistantMode.metaphysics,
        ),
        (
          query: '打开经方剂量换算器',
          id: 'dosage',
          mode: AssistantMode.tools,
        ),
        (
          query: '打开时辰开穴',
          id: 'ziwu_liuzhu',
          mode: AssistantMode.tools,
        ),
      ];
      for (final item in cases) {
        final decision = AssistantConversationOrchestrator.resolve(
          query: item.query,
          selectedMode: AssistantMode.automatic,
        );
        expect(decision.tool?.id, item.id, reason: item.query);
        expect(decision.mode, item.mode, reason: item.query);
        expect(decision.needsClarification, isFalse, reason: item.query);
      }

      final multiple = AssistantConversationOrchestrator.resolve(
        query: '打开八字和紫微斗数',
        selectedMode: AssistantMode.automatic,
      );
      expect(multiple.tool, isNull);
      expect(multiple.needsClarification, isTrue);
      expect(multiple.expectsToolSelection, isTrue);
      expect(multiple.clarification, contains('八字'));
      expect(multiple.clarification, contains('紫微斗数'));
    });

    test('问诊和工具手动模式也执行明确的自然语言工具请求并保留所选模式', () {
      for (final mode in const [
        AssistantMode.consultation,
        AssistantMode.tools,
      ]) {
        final dosage = AssistantConversationOrchestrator.resolve(
          query: '把 1.5 两换算成克，汉制',
          selectedMode: mode,
        );
        expect(dosage.tool?.id, 'dosage', reason: mode.name);
        expect(dosage.mode, mode, reason: mode.name);
        expect(dosage.toolArguments?.values, const {
          'value': '1.5',
          'unit': '两',
          'standard': 'han',
        });

        final yunqi = AssistantConversationOrchestrator.resolve(
          query: '帮我算一下五运六气，日期 2026-11-06',
          selectedMode: mode,
        );
        expect(yunqi.tool?.id, 'yunqi', reason: mode.name);
        expect(yunqi.mode, mode, reason: mode.name);
        expect(yunqi.toolArguments?['date'], '2026-11-06');

        final dosageWithVerb = AssistantConversationOrchestrator.resolve(
          query: '看一下经方剂量换算',
          selectedMode: mode,
        );
        expect(dosageWithVerb.tool?.id, 'dosage', reason: mode.name);
      }
    });

    test('进入排盘工具等类别导航在所有非学习模式确定性澄清且不猜测具体工具', () {
      for (final mode in const [
        AssistantMode.automatic,
        AssistantMode.consultation,
        AssistantMode.tools,
        AssistantMode.metaphysics,
      ]) {
        final decision = AssistantConversationOrchestrator.resolve(
          query: '进入排盘工具',
          selectedMode: mode,
        );
        expect(decision.tool, isNull, reason: mode.name);
        expect(decision.needsClarification, isTrue, reason: mode.name);
        expect(decision.expectsToolSelection, isTrue, reason: mode.name);
        expect(decision.clarification, contains('紫微斗数'), reason: mode.name);
        expect(decision.clarification, contains('八字'), reason: mode.name);
        expect(
          decision.candidateTools.map((tool) => tool.id),
          ['ziwei', 'bazi'],
          reason: mode.name,
        );
      }
    });

    test('跨模式显式打开工具不被所选模式过滤，学习角色保持解释边界', () {
      final consultation = AssistantConversationOrchestrator.resolve(
        query: '打开五运六气推算',
        selectedMode: AssistantMode.consultation,
      );
      expect(consultation.tool?.id, 'yunqi');
      expect(consultation.needsClarification, isFalse);

      final tools = AssistantConversationOrchestrator.resolve(
        query: '打开八字排盘',
        selectedMode: AssistantMode.tools,
      );
      expect(tools.tool?.id, 'bazi');

      final learning = AssistantConversationOrchestrator.resolve(
        query: '学习五运六气推算原理',
        selectedMode: AssistantMode.learning,
      );
      expect(learning.mode, AssistantMode.learning);
      expect(learning.tool, isNull);
    });

    test('缺参追问只选最关键缺项：按参数定义与工具方式决定顺序', () {
      AssistantToolParameter? primary(
        AssistantToolDefinition tool,
        Map<String, String> values,
      ) =>
          AssistantConversationOrchestrator.primaryMissingParameter(
            tool,
            values,
          );

      expect(primary(AssistantToolRouter.bazi, const {})?.key, 'birth_date');
      expect(
        primary(AssistantToolRouter.bazi, const {'birth_date': '1990-01-02'})
            ?.key,
        'birth_time',
      );
      expect(
        primary(AssistantToolRouter.bazi, const {
          'birth_date': '1990-01-02',
          'birth_time': '08:30',
        })?.key,
        'gender',
      );
      expect(
        primary(AssistantToolRouter.bazi, const {
          'birth_date': '1990-01-02',
          'birth_time': '08:30',
          'gender': 'male',
        })?.key,
        'birthplace',
      );
      expect(
        primary(AssistantToolRouter.dosage, const {
          'value': '1.5',
          'unit': '两',
        })?.key,
        'standard',
      );
      expect(
        primary(AssistantToolRouter.dosage, const {
          'value': '1.5',
          'unit': '升',
        }),
        isNull,
        reason: '容量单位不依赖重量制式',
      );
      expect(
        primary(AssistantToolRouter.yijing, const {'method': 'number'})?.key,
        'first',
      );
      expect(
        primary(AssistantToolRouter.yijing, const {
          'method': 'manual',
          'upper': '1',
          'lower': '8',
        })?.key,
        'moving',
      );
      expect(
        primary(AssistantToolRouter.meihua, const {
          'method': 'number',
          'first': '3',
        })?.key,
        'second',
      );
      expect(
        primary(AssistantToolRouter.meihua, const {'method': 'random'}),
        isNull,
      );
      expect(
        AssistantConversationOrchestrator.missingParameterPrompt(
          AssistantToolRouter.bazi,
          primary(AssistantToolRouter.bazi, const {})!,
        ),
        contains('YYYY-MM-DD'),
      );
    });

    test('同一请求明确调用两个工具时必须澄清，不得静默只执行第一个', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '帮我推算五运六气，再帮我排八字',
        selectedMode: AssistantMode.automatic,
      );
      expect(decision.tool, isNull);
      expect(decision.needsClarification, isTrue);
      expect(decision.expectsToolSelection, isTrue);
      expect(decision.clarification, contains('五运六气'));
      expect(decision.clarification, contains('八字'));
    });

    test('手动工具模式下同时指定多个工具也必须先澄清', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '推算五运六气并计算经方剂量换算',
        selectedMode: AssistantMode.tools,
      );
      expect(decision.tool, isNull);
      expect(decision.needsClarification, isTrue);
      expect(decision.expectsToolSelection, isTrue);
    });

    test('只提到梅花起卦但没有说明方法时不替用户猜选数字/时间/随机', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '梅花易数起卦',
        selectedMode: AssistantMode.automatic,
      );
      expect(decision.tool?.id, 'meihua');
      expect(decision.toolArguments?['method'], isNull);
    });

    test('梅花数字起卦提取用户明确给出的两个数字，不调用模型猜测', () {
      const query = '梅花易数起卦，用 3 和 7';
      final decision = AssistantConversationOrchestrator.resolve(
        query: query,
        selectedMode: AssistantMode.automatic,
      );
      expect(decision.mode, AssistantMode.metaphysics);
      expect(decision.tool?.id, 'meihua');
      expect(decision.toolArguments?['method'], 'number');
      expect(decision.toolArguments?['first'], '3');
      expect(decision.toolArguments?['second'], '7');
      expect(decision.toolArguments?['date'], isNull);
      expect(
        AssistantConversationOrchestrator.shouldUseBaziSlotModel(query, const {}),
        isFalse,
      );
    });

    test('梅花时间和随机起卦路由到对话内 Headless，并识别方法', () {
      for (final item in [
        (query: '梅花易数时间起卦', method: 'time'),
        (query: '梅花易数随机起卦', method: 'random'),
      ]) {
        final decision = AssistantConversationOrchestrator.resolve(
          query: item.query,
          selectedMode: AssistantMode.automatic,
        );
        expect(decision.tool?.id, 'meihua', reason: item.query);
        expect(decision.mode, AssistantMode.metaphysics, reason: item.query);
        expect(decision.toolArguments?['method'], item.method);
      }
    });

    test('梅花时间起卦识别显式日期与十二时辰，不猜测未提供时辰', () {
      final explicitBranch = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.meihua,
        '时间起卦，公历日期 2026-11-13，申时',
      );
      expect(explicitBranch['method'], 'time');
      expect(explicitBranch['date'], '2026-11-13');
      expect(explicitBranch['hour_branch'], '申');

      final explicitClock = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.meihua,
        '时间起卦，2026-11-13，下午3点',
      );
      expect(explicitClock['hour_branch'], '申');

      final slashDate = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.meihua,
        '时间起卦，公历日期 2026/11/13，申时',
      );
      expect(slashDate['date'], '2026-11-13');

      final noClock = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.meihua,
        '时间起卦，公历日期 2026-11-13',
      );
      expect(noClock['method'], 'time');
      expect(noClock['date'], '2026-11-13');
      expect(noClock['hour_branch'], isNull);
      final followUpClock = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.meihua,
        '下午3点',
      );
      expect(followUpClock['method'], isNull);
      expect(followUpClock['hour_branch'], '申');

      final irrelevantBranch = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.meihua,
        '随机起卦，申时',
      );
      expect(irrelevantBranch['method'], 'random');
      expect(irrelevantBranch['hour_branch'], isNull);
    });

    test('梅花起卦支持逐项补充数字和明确的公历日期', () {
      final firstNumber = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.meihua,
        '第一数：3',
      );
      expect(firstNumber['method'], 'number');
      expect(firstNumber['first'], '3');
      expect(firstNumber['second'], isNull);

      final secondNumber = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.meihua,
        '第二数：7；公历日期：2026-11-13',
      );
      expect(secondNumber['method'], 'number');
      expect(secondNumber['second'], '7');
      expect(secondNumber['date'], '2026-11-13');
    });

    test('梅花相对日期确定性解析，农历日期不伪装成公历', () {
      final tomorrow = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.meihua,
        '梅花易数起卦，用3和7，明天',
      );
      expect(tomorrow['method'], 'number');
      expect(tomorrow['first'], '3');
      expect(tomorrow['second'], '7');
      expect(tomorrow['date'], isNotNull);
      expect(
        DateTime.tryParse(tomorrow['date']!),
        isNotNull,
      );

      final lunar = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.meihua,
        '梅花易数起卦，用3和7，农历2026年十月',
      );
      expect(lunar['method'], 'number');
      expect(lunar['date'], 'LUNAR_DATE_NOT_SUPPORTED');
    });

    test('称骨请求确定性提取公历日期和出生钟表时间，不猜缺失字段', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '帮我称骨',
        selectedMode: AssistantMode.automatic,
      );
      expect(decision.tool?.id, 'chenggu');
      expect(decision.toolArguments?.values, isEmpty);

      final parsed = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.chenggu,
        '出生日期：1990年1月2日；出生时间：上午8点半',
      );
      expect(parsed.values, const {
        'birth_date': '1990-01-02',
        'birth_time': '08:30',
      });
      expect(parsed.validateAgainst(AssistantToolRouter.chenggu), isEmpty);

      final pm = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.chenggu,
        '出生日期：1990/01/02，出生时间：晚上8点',
      );
      expect(pm['birth_date'], '1990-01-02');
      expect(pm['birth_time'], '20:00');

      final pmClock = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.chenggu,
        '出生日期：1990-01-02；出生时间：晚上8:30',
      );
      expect(pmClock['birth_time'], '20:30');

      final midnightClock = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.chenggu,
        '出生日期：1990-01-02；出生时间：凌晨12:30',
      );
      expect(midnightClock['birth_time'], '00:30');

      final noonClock = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.chenggu,
        '出生日期：1990-01-02；出生时间：中午12:30',
      );
      expect(noonClock['birth_time'], '12:30');

      final dateOnly = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.chenggu,
        '出生日期：1990-01-02',
      );
      expect(dateOnly['birth_date'], '1990-01-02');
      expect(dateOnly['birth_time'], isNull);

      final lunar = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.chenggu,
        '农历1990年正月初二出生，出生时间早上8点',
      );
      expect(lunar['birth_date'], 'LUNAR_DATE_NOT_SUPPORTED');
      expect(lunar['birth_time'], '08:00');
      expect(
        lunar.validateAgainst(AssistantToolRouter.chenggu),
        isNotEmpty,
      );
    });

    test('节气查询在当前对话选择真实节气或读取 App 当前节气', () {
      final named = AssistantConversationOrchestrator.resolve(
        query: '查询立春养生',
        selectedMode: AssistantMode.automatic,
      );
      expect(named.tool?.id, 'solar_terms');
      expect(named.toolArguments?.values, const {'term': '立春'});

      final current = AssistantConversationOrchestrator.resolve(
        query: '查看当前节气养生',
        selectedMode: AssistantMode.automatic,
      );
      expect(current.tool?.id, 'solar_terms');
      expect(current.toolArguments?.values, isEmpty);

      final learningRole = AssistantConversationOrchestrator.resolve(
        query: '查询立春的三候和食疗',
        selectedMode: AssistantMode.learning,
      );
      expect(learningRole.mode, AssistantMode.learning);
      expect(learningRole.tool?.id, 'solar_terms');
      expect(learningRole.toolArguments?.values, const {'term': '立春'});

      final generic = AssistantConversationOrchestrator.resolve(
        query: '查询二十四节气养生',
        selectedMode: AssistantMode.automatic,
      );
      expect(generic.tool, isNull);
      expect(generic.needsClarification, isTrue);
      expect(generic.clarification, contains('明确要查询哪一个节气'));
      expect(generic.clarification, contains('查询当前节气'));
    });

    test('同时提到多个节气时先澄清，不静默选第一个或查询当前节气', () {
      for (final mode in [
        AssistantMode.automatic,
        AssistantMode.learning,
        AssistantMode.tools,
      ]) {
        final decision = AssistantConversationOrchestrator.resolve(
          query: '查询立春和雨水的节气养生',
          selectedMode: mode,
        );
        expect(decision.tool, isNull, reason: mode.name);
        expect(decision.needsClarification, isTrue, reason: mode.name);
        expect(decision.clarification, contains('立春、雨水'), reason: mode.name);
        expect(decision.clarification, contains('尚未执行查询'), reason: mode.name);
      }
    });

    test('黄帝四季歌请求只提取明确的公历日期和当地钟表时间', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '查询黄帝四季歌',
        selectedMode: AssistantMode.automatic,
      );
      expect(decision.tool?.id, 'huangdi_siji');
      expect(decision.toolArguments?.values, isEmpty);

      final parsed = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.huangdiSiji,
        '出生日期：1990年1月2日；出生时间：晚上8:30',
      );
      expect(parsed.values, const {
        'birth_date': '1990-01-02',
        'birth_time': '20:30',
      });
      expect(parsed.validateAgainst(AssistantToolRouter.huangdiSiji), isEmpty);

      final midnight = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.huangdiSiji,
        '出生日期：1990-01-02；出生时间：凌晨12:30',
      );
      expect(midnight['birth_time'], '00:30');

      final noon = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.huangdiSiji,
        '出生日期：1990-01-02；出生时间：中午12:30',
      );
      expect(noon['birth_time'], '12:30');

      final dateOnly = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.huangdiSiji,
        '出生日期：1990-01-02',
      );
      expect(dateOnly['birth_date'], '1990-01-02');
      expect(dateOnly['birth_time'], isNull);
      expect(
        dateOnly.validateAgainst(AssistantToolRouter.huangdiSiji),
        isNotEmpty,
      );

      final lunar = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.huangdiSiji,
        '农历1990年正月初二出生，出生时间早上8点',
      );
      expect(lunar['birth_date'], 'LUNAR_DATE_NOT_SUPPORTED');
      expect(lunar['birth_time'], '08:00');
      expect(
        lunar.validateAgainst(AssistantToolRouter.huangdiSiji),
        isNotEmpty,
      );
    });

    test('易经在对话中识别四种明确起卦方式并逐轮提取参数', () {
      final numberIntent = AssistantConversationOrchestrator.resolve(
        query: '帮我用易经数字起卦',
        selectedMode: AssistantMode.automatic,
      );
      expect(numberIntent.tool?.id, 'yijing');
      expect(numberIntent.toolArguments?['method'], 'number');
      expect(numberIntent.toolArguments?['first'], isNull);
      expect(numberIntent.toolArguments?['second'], isNull);

      final first = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.yijing,
        '第一数：3',
      );
      expect(first.values, const {'method': 'number', 'first': '3'});
      final second = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.yijing,
        '第二数：7',
      );
      expect(second.values, const {'method': 'number', 'second': '7'});

      final pair = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.yijing,
        '用 3 和 7 起卦',
      );
      expect(pair.values, const {
        'method': 'number',
        'first': '3',
        'second': '7',
      });

      final timeIntent = AssistantConversationOrchestrator.resolve(
        query: '帮我按当前时间用易经起卦',
        selectedMode: AssistantMode.automatic,
      );
      expect(timeIntent.tool?.id, 'yijing');
      expect(timeIntent.toolArguments?.values, const {'method': 'time'});
      expect(timeIntent.toolArguments?.values.containsKey('at'), isFalse,
          reason: '实际本地时刻只能由 App 在执行边界注入');

      final manual = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.yijing,
        '手动选卦，上卦乾，下卦坤，静卦',
      );
      expect(manual.values, const {
        'method': 'manual',
        'upper': '1',
        'lower': '8',
        'moving': '0',
      });
      final manualFollowUp = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.yijing,
        '动爻：六',
      );
      expect(manualFollowUp['method'], 'manual');
      expect(manualFollowUp['moving'], isNull,
          reason: '不把中文数字或不明确的爻位猜测为数字');

      final coinsIntent = AssistantConversationOrchestrator.resolve(
        query: '帮我用易经铜钱摇卦',
        selectedMode: AssistantMode.automatic,
      );
      expect(coinsIntent.tool?.id, 'yijing');
      expect(coinsIntent.toolArguments?['method'], 'coins');
      expect(coinsIntent.toolArguments?.values.containsKey('coins'), isFalse,
          reason: '六次投掷值必须由 App 生成');
    });

    test('经方单位换算在确定性路由中提取数值、单位和制式', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '把1.5两按汉制换算成克',
        selectedMode: AssistantMode.automatic,
      );
      expect(decision.mode, AssistantMode.tools);
      expect(decision.tool?.id, 'dosage');
      expect(decision.toolArguments?.values, const {
        'value': '1.5',
        'unit': '两',
        'standard': 'han',
      });
      expect(
        decision.toolArguments!.validateAgainst(AssistantToolRouter.dosage),
        isEmpty,
      );

      final noStandard = AssistantConversationOrchestrator.resolve(
        query: '把1.5两换算成克',
        selectedMode: AssistantMode.automatic,
      );
      expect(noStandard.tool?.id, 'dosage');
      expect(noStandard.toolArguments?.values, const {
        'value': '1.5',
        'unit': '两',
      });

      final standardFollowUp = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.dosage,
        '汉制',
      );
      expect(standardFollowUp.values, const {'standard': 'han'});

      final quantityFollowUp = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.dosage,
        '换算数值：1.25',
      );
      expect(quantityFollowUp.values, const {'value': '1.25'});

      final unitFollowUp = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.dosage,
        '原始单位：尺',
      );
      expect(unitFollowUp.values, const {'unit': '尺'});

      final volume = AssistantConversationOrchestrator.resolve(
        query: '把1升换算成毫升',
        selectedMode: AssistantMode.automatic,
      );
      expect(volume.tool?.id, 'dosage');
      expect(volume.toolArguments?.values, const {
        'value': '1',
        'unit': '升',
      });

      final ambiguous = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.dosage,
        '把1两和2斤都换算成克',
      );
      expect(ambiguous['unit'], 'AMBIGUOUS_UNIT_SELECTION');

      final ambiguousStandard = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.dosage,
        '汉制和台制的1两分别换算成克',
      );
      expect(ambiguousStandard['standard'], 'AMBIGUOUS_STANDARD_SELECTION');

      final learning = AssistantConversationOrchestrator.resolve(
        query: '学习古代两制和经方度量衡的换算原理',
        selectedMode: AssistantMode.automatic,
      );
      expect(learning.mode, AssistantMode.learning);
      expect(learning.tool, isNull);
    });

    test('子午流注根据用户明确的日期和时刻提取槽位，当前时刻由 App 注入', () {
      final current = AssistantConversationOrchestrator.resolve(
        query: '帮我计算现在子午流注时辰开穴',
        selectedMode: AssistantMode.automatic,
      );
      expect(current.tool?.id, 'ziwu_liuzhu');
      expect(current.mode, AssistantMode.tools);
      expect(current.toolArguments?.values, isEmpty,
          reason: '“现在”由 App 在执行边界读取设备本地时间');

      final explicit = AssistantConversationOrchestrator.resolve(
        query: '请计算2026-11-14 10:30子午流注开穴',
        selectedMode: AssistantMode.automatic,
      );
      expect(explicit.tool?.id, 'ziwu_liuzhu');
      expect(explicit.toolArguments?.values, const {
        'date': '2026-11-14',
        'time': '10:30',
      });

      final dateOnly = AssistantConversationOrchestrator.resolve(
        query: '计算2026年11月14日子午流注开穴',
        selectedMode: AssistantMode.automatic,
      );
      expect(dateOnly.tool?.id, 'ziwu_liuzhu');
      expect(dateOnly.toolArguments?.values, const {
        'date': '2026-11-14',
      });

      final timeOnly = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.ziwu,
        '10:30',
      );
      expect(timeOnly.values, const {'time': '10:30'});

      final multipleDates = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.ziwu,
        '2026-11-14和2026-11-15子午流注开穴',
      );
      expect(multipleDates['date'], 'AMBIGUOUS_DATE_SELECTION');

      final multipleTimes = AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.ziwu,
        '2026-11-14 10:30和11:30子午流注开穴',
      );
      expect(multipleTimes['time'], 'AMBIGUOUS_TIME_SELECTION');

      final learning = AssistantConversationOrchestrator.resolve(
        query: '学习子午流注纳子法、纳甲法的原理',
        selectedMode: AssistantMode.automatic,
      );
      expect(learning.mode, AssistantMode.learning);
      expect(learning.tool, isNull);
    });

    test('学习语境优先于症状关键词', () {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '学习口苦在少阳病中的含义',
        selectedMode: AssistantMode.automatic,
      );
      expect(decision.mode, AssistantMode.learning);
      expect(decision.needsClarification, isFalse);
    });
  });

  test('解梦只在用户明确提出解读需求时进入工具，缺少梦境描述时不伪造参数', () {
    final missing = AssistantConversationOrchestrator.resolve(
      query: '帮我解梦',
      selectedMode: AssistantMode.automatic,
    );
    expect(missing.tool?.id, 'dream');
    expect(missing.toolArguments?.values, isEmpty);

    final described = AssistantConversationOrchestrator.resolve(
      query: '我昨晚梦见一条蛇缠身，帮我解梦',
      selectedMode: AssistantMode.automatic,
    );
    expect(described.tool?.id, 'dream');
    expect(
      described.toolArguments?['dream_text'],
      '我昨晚梦见一条蛇缠身，帮我解梦',
    );

    final narrativeOnly = AssistantConversationOrchestrator.resolve(
      query: '我昨晚梦见一条蛇',
      selectedMode: AssistantMode.automatic,
    );
    expect(narrativeOnly.tool, isNull,
        reason: '只分享梦境不等于请求启动解梦工具');
  });

  test('受生债只提取有明确证据的公历日期、钟表时间和查询体系', () {
    final tool = AssistantToolRouter.shoushengDebt;
    final missing = AssistantConversationOrchestrator.argumentsFor(
      tool,
      '查询受生债',
    );
    expect(missing.values, isEmpty);
    expect(missing.validateAgainst(tool), isNotEmpty);

    final complete = AssistantConversationOrchestrator.argumentsFor(
      tool,
      '查询受生债，公历出生日期1990年1月2日，出生时间晚上8点半，选择禄库受生经',
    );
    expect(complete.values, const {
      'method': 'luku',
      'birth_date': '1990-01-02',
      'birth_time': '20:30',
    });
    expect(complete.validateAgainst(tool), isEmpty);

    final fiveDou = AssistantConversationOrchestrator.argumentsFor(
      tool,
      '出生日期：1990-01-02；出生时间：08:30；五斗金章',
    );
    expect(fiveDou.values['method'], 'wudou');
    expect(fiveDou.values['birth_date'], '1990-01-02');
    expect(fiveDou.values['birth_time'], '08:30');
    expect(fiveDou.validateAgainst(tool), isEmpty);

    final lunar = AssistantConversationOrchestrator.argumentsFor(
      tool,
      '农历1990年正月初二，早上8点，禄库受生经',
    );
    expect(lunar['birth_date'], 'LUNAR_DATE_NOT_SUPPORTED');
    expect(lunar.validateAgainst(tool), isNotEmpty);

    final ambiguousMethod = AssistantConversationOrchestrator.argumentsFor(
      tool,
      '1990-01-02 08:30，查禄库和五斗两种',
    );
    expect(ambiguousMethod['method'], 'AMBIGUOUS_METHOD_SELECTION');
    expect(ambiguousMethod.validateAgainst(tool), isNotEmpty);

    final ambiguousDate = AssistantConversationOrchestrator.argumentsFor(
      tool,
      '1990-01-02和1991-02-03，08:30，禄库受生经',
    );
    expect(ambiguousDate['birth_date'], 'AMBIGUOUS_DATE_SELECTION');
    expect(ambiguousDate.validateAgainst(tool), isNotEmpty);

    final ambiguousTime = AssistantConversationOrchestrator.argumentsFor(
      tool,
      '1990-01-02，08:30和09:30，禄库受生经',
    );
    expect(ambiguousTime['birth_time'], 'AMBIGUOUS_TIME_SELECTION');
    expect(ambiguousTime.validateAgainst(tool), isNotEmpty);
  });

  test('通用动作词无工具目标时不路由到任何工具，类别澄清禁止模型猜测', () {
    for (final query in const ['看看', '算一下', '帮我看看', '帮我算一下']) {
      final decision = AssistantConversationOrchestrator.resolve(
        query: query,
        selectedMode: AssistantMode.automatic,
      );
      expect(decision.tool, isNull, reason: query);
      expect(decision.needsClarification, isFalse, reason: query);
      expect(decision.expectsToolSelection, isFalse, reason: query);
    }
    for (final query in const ['进入排盘工具', '打开起卦工具', '帮我排个盘', '帮我起卦', '帮我算一卦']) {
      final decision = AssistantConversationOrchestrator.resolve(
        query: query,
        selectedMode: AssistantMode.automatic,
      );
      expect(decision.tool, isNull, reason: query);
      expect(decision.needsClarification, isTrue, reason: query);
      expect(decision.allowModelSelection, isFalse, reason: query);
    }
    expect(
      AssistantConversationOrchestrator.resolve(
        query: '怎么打开五运六气',
        selectedMode: AssistantMode.automatic,
      ).tool,
      isNull,
    );
  });

  test('裸工具名只追问缺失参数；开穴与剂量换算同时出现才澄清', () {
    final openPoint = AssistantConversationOrchestrator.resolve(
      query: '开穴',
      selectedMode: AssistantMode.tools,
    );
    expect(openPoint.tool?.id, 'ziwu_liuzhu');
    expect(openPoint.needsClarification, isFalse);

    for (final mode in const [
      AssistantMode.automatic,
      AssistantMode.tools,
      AssistantMode.consultation,
    ]) {
      final dosage = AssistantConversationOrchestrator.resolve(
        query: '剂量换算',
        selectedMode: mode,
      );
      expect(dosage.tool?.id, 'dosage', reason: mode.name);
      expect(dosage.toolArguments?.values, isEmpty, reason: mode.name);
      expect(
        dosage.mode,
        mode == AssistantMode.automatic ? AssistantMode.tools : mode,
        reason: mode.name,
      );
    }

    final both = AssistantConversationOrchestrator.resolve(
      query: '开穴和剂量换算',
      selectedMode: AssistantMode.automatic,
    );
    expect(both.tool, isNull);
    expect(both.needsClarification, isTrue);
    expect(both.allowModelSelection, isFalse);
    expect(both.clarification, contains('子午流注'));
    expect(both.clarification, contains('经方剂量换算'));
  });

  test('问诊与学习模式的待选短答也能确定具体工具', () {
    for (final mode in const [
      AssistantMode.consultation,
      AssistantMode.learning,
    ]) {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '八字',
        selectedMode: mode,
        currentMode: AssistantMode.metaphysics,
        pendingToolSelection: true,
      );
      expect(decision.tool?.id, 'bazi', reason: mode.name);
      expect(decision.needsClarification, isFalse, reason: mode.name);
    }
  });

  test('学习模式明确打开工具仍直接导航，不因学习角色改为解释', () {
    final explicit = AssistantConversationOrchestrator.resolve(
      query: '打开五运六气',
      selectedMode: AssistantMode.learning,
    );
    expect(explicit.tool?.id, 'yunqi');
    expect(explicit.needsClarification, isFalse);
    final learning = AssistantConversationOrchestrator.resolve(
      query: '学习五运六气推算原理',
      selectedMode: AssistantMode.learning,
    );
    expect(learning.tool, isNull);
    expect(learning.mode, AssistantMode.learning);
  });

  test('五运六气日期支持中文/斜杠格式并保留非法日期给执行边界，缺日期由 App 默认', () {
    const cases = {
      '帮我算一下五运六气，日期 2026年11月6日': '2026-11-06',
      '帮我算一下五运六气 2026/11/6': '2026-11-06',
      '帮我算一下五运六气，日期 2026年11月6号': '2026-11-06',
      '帮我算一下五运六气，日期 2026年2月30日': '2026-02-30',
    };
    for (final entry in cases.entries) {
      final decision = AssistantConversationOrchestrator.resolve(
        query: entry.key,
        selectedMode: AssistantMode.automatic,
      );
      expect(decision.tool?.id, 'yunqi', reason: entry.key);
      expect(decision.toolArguments?['date'], entry.value, reason: entry.key);
    }
    final ambiguous = AssistantConversationOrchestrator.resolve(
      query: '帮我算一下五运六气，日期 2026-11-06 和 2026年11月7日',
      selectedMode: AssistantMode.automatic,
    );
    expect(ambiguous.toolArguments?['date'], 'AMBIGUOUS_DATE_SELECTION');
    final noDate = AssistantConversationOrchestrator.resolve(
      query: '帮我算一下五运六气',
      selectedMode: AssistantMode.automatic,
    );
    expect(noDate.tool?.id, 'yunqi');
    expect(
      noDate.toolArguments?['date'],
      isNull,
      reason: '未提供日期时由 App 在执行边界使用设备本地日期',
    );

    final tomorrow = AssistantConversationOrchestrator.resolve(
      query: '帮我推算明天的五运六气',
      selectedMode: AssistantMode.automatic,
    );
    final now = DateTime.now();
    final expected = DateTime(now.year, now.month, now.day + 1);
    expect(
      tomorrow.toolArguments?['date'],
      '${expected.year.toString().padLeft(4, '0')}-'
      '${expected.month.toString().padLeft(2, '0')}-'
      '${expected.day.toString().padLeft(2, '0')}',
    );
  });

  test('经方剂量换算识别中文数字、半量、纯数值/单位追问与汉制', () {
    final oneLiang = AssistantConversationOrchestrator.argumentsFor(
      AssistantToolRouter.dosage,
      '把一两换算成克',
    );
    expect(oneLiang.values, const {'value': '1', 'unit': '两'});
    expect(oneLiang.validateAgainst(AssistantToolRouter.dosage), isEmpty);

    final half = AssistantConversationOrchestrator.argumentsFor(
      AssistantToolRouter.dosage,
      '把半斤换算成克，汉制',
    );
    expect(
      half.values,
      const {'value': '0.5', 'unit': '斤', 'standard': 'han'},
    );

    final oneAndHalf = AssistantConversationOrchestrator.argumentsFor(
      AssistantToolRouter.dosage,
      '把一两半换算成克',
    );
    expect(oneAndHalf.values, const {'value': '1.5', 'unit': '两'});

    final two = AssistantConversationOrchestrator.argumentsFor(
      AssistantToolRouter.dosage,
      '把二两按汉制换算成克',
    );
    expect(two.values, const {'value': '2', 'unit': '两', 'standard': 'han'});
    expect(two.validateAgainst(AssistantToolRouter.dosage), isEmpty);

    final resolved = AssistantConversationOrchestrator.resolve(
      query: '把一两换算成克，汉制',
      selectedMode: AssistantMode.automatic,
    );
    expect(resolved.tool?.id, 'dosage');
    expect(
      resolved.toolArguments?.values,
      const {'value': '1', 'unit': '两', 'standard': 'han'},
    );

    expect(
      AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.dosage,
        '1.5',
      ).values,
      const {'value': '1.5'},
    );
    expect(
      AssistantConversationOrchestrator.argumentsFor(
        AssistantToolRouter.dosage,
        '两',
      ).values,
      const {'unit': '两'},
      reason: '裸“两”按追问单位处理，不误当作数值 2',
    );
    final chineseFollowUp = AssistantConversationOrchestrator.argumentsFor(
      AssistantToolRouter.dosage,
      '半',
    );
    expect(chineseFollowUp.values, const {'value': '0.5'});
  });

  test('子午流注与梅花时间起卦同步支持中文日期和钟表时间', () {
    final ziwu = AssistantConversationOrchestrator.argumentsFor(
      AssistantToolRouter.ziwu,
      '2026年11月14日上午10点30分子午流注开穴',
    );
    expect(ziwu.values, const {'date': '2026-11-14', 'time': '10:30'});

    final meihua = AssistantConversationOrchestrator.argumentsFor(
      AssistantToolRouter.meihua,
      '时间起卦，公历日期 2026年11月13号，下午3点',
    );
    expect(meihua['method'], 'time');
    expect(meihua['date'], '2026-11-13');
    expect(meihua['hour_branch'], '申');
  });

  test('八字/紫微追问可接受裸城市短答，但自由叙述仍交由带证据槽位抽取', () {
    for (final tool in [AssistantToolRouter.bazi, AssistantToolRouter.ziwei]) {
      expect(
        AssistantConversationOrchestrator.argumentsFor(tool, '上海市')['birthplace'],
        '上海市',
        reason: tool.id,
      );
      expect(
        AssistantConversationOrchestrator.argumentsFor(tool, '出生于上海市')['birthplace'],
        '上海市',
        reason: tool.id,
      );
      final narrative = AssistantConversationOrchestrator.argumentsFor(
        tool,
        '我在上海市出生，1990年1月2日早上八点半，男性',
      );
      expect(narrative['birthplace'], isNull, reason: '${tool.id} 自由叙述不抢走 E4B');
      expect(narrative['birth_time'], isNull, reason: '${tool.id} 自由叙述不抢走 E4B');
      expect(
        AssistantConversationOrchestrator.shouldUseBaziSlotModel(
          '我在上海市出生，1990年1月2日早上八点半，男性',
          const {'birth_time', 'birthplace'},
        ),
        isTrue,
      );
    }
  });

  test('具体排盘工具加解释的复合请求仍先执行对应确定性工具', () {
    for (final item in const [
      (query: '帮我排八字并解释', id: 'bazi', mode: AssistantMode.metaphysics),
      (query: '帮我排八字，分析一下五行', id: 'bazi', mode: AssistantMode.metaphysics),
      (query: '帮我算一下紫微斗数并解释', id: 'ziwei', mode: AssistantMode.metaphysics),
      (query: '帮我排紫微斗数然后解读', id: 'ziwei', mode: AssistantMode.metaphysics),
      (query: '五运六气推算，然后解释', id: 'yunqi', mode: AssistantMode.metaphysics),
      (query: '帮我推算五运六气并解释', id: 'yunqi', mode: AssistantMode.metaphysics),
    ]) {
      final decision = AssistantConversationOrchestrator.resolve(
        query: item.query,
        selectedMode: AssistantMode.automatic,
      );
      expect(decision.tool?.id, item.id, reason: item.query);
      expect(decision.mode, item.mode, reason: item.query);
      expect(decision.needsClarification, isFalse, reason: item.query);
    }

    // A pure historical question still must not execute a charting tool.
    final historical = AssistantConversationOrchestrator.resolve(
      query: '紫微斗数排盘的历史背景',
      selectedMode: AssistantMode.automatic,
    );
    expect(historical.mode, AssistantMode.metaphysics);
    expect(historical.tool, isNull);
    expect(historical.needsClarification, isFalse);
  });

  test('单数类别口语（排一个盘/起一个卦）与类别加解释仍确定性澄清且禁止模型猜选', () {
    final chartForms = <String>[
      '帮我排一个盘',
      '排一个盘',
      '帮我起盘',
      '帮我排盘并解释',
      '排盘并解释',
    ];
    for (final query in chartForms) {
      for (final mode in const [
        AssistantMode.automatic,
        AssistantMode.tools,
        AssistantMode.consultation,
        AssistantMode.metaphysics,
      ]) {
        final decision = AssistantConversationOrchestrator.resolve(
          query: query,
          selectedMode: mode,
        );
        expect(decision.tool, isNull, reason: '$mode/$query');
        expect(decision.needsClarification, isTrue, reason: '$mode/$query');
        expect(decision.expectsToolSelection, isTrue, reason: '$mode/$query');
        expect(decision.allowModelSelection, isFalse, reason: '$mode/$query');
        expect(
          decision.candidateTools.map((tool) => tool.id),
          ['ziwei', 'bazi'],
          reason: '$mode/$query',
        );
        expect(decision.clarification, contains('紫微斗数'), reason: '$mode/$query');
      }
    }

    final divinationForms = <String>[
      '帮我起一个卦',
      '起一个卦',
      '帮我起卦并解释',
      '帮我算一卦并解释',
    ];
    for (final query in divinationForms) {
      for (final mode in const [
        AssistantMode.automatic,
        AssistantMode.tools,
        AssistantMode.metaphysics,
      ]) {
        final decision = AssistantConversationOrchestrator.resolve(
          query: query,
          selectedMode: mode,
        );
        expect(decision.tool, isNull, reason: '$mode/$query');
        expect(decision.needsClarification, isTrue, reason: '$mode/$query');
        expect(decision.allowModelSelection, isFalse, reason: '$mode/$query');
        expect(
          decision.candidateTools.map((tool) => tool.id),
          ['yijing', 'xiaoliuren', 'meihua'],
          reason: '$mode/$query',
        );
      }
    }
  });

  test('打开口语别名开穴直接导航子午流注，今日节气命中当前节气查询', () {
    for (final item in const [
      (mode: AssistantMode.automatic, effective: AssistantMode.tools),
      (mode: AssistantMode.tools, effective: AssistantMode.tools),
      (mode: AssistantMode.metaphysics, effective: AssistantMode.metaphysics),
    ]) {
      final decision = AssistantConversationOrchestrator.resolve(
        query: '打开开穴',
        selectedMode: item.mode,
      );
      expect(decision.tool?.id, 'ziwu_liuzhu', reason: item.mode.name);
      expect(decision.needsClarification, isFalse, reason: item.mode.name);
      expect(decision.mode, item.effective, reason: item.mode.name);
    }

    final currentTerm = AssistantConversationOrchestrator.resolve(
      query: '今日节气',
      selectedMode: AssistantMode.automatic,
    );
    expect(currentTerm.tool?.id, 'solar_terms');
    expect(currentTerm.toolArguments?.values, isEmpty);
    expect(currentTerm.needsClarification, isFalse);

    final bareCurrentTerm = AssistantConversationOrchestrator.resolve(
      query: '当前节气',
      selectedMode: AssistantMode.automatic,
    );
    expect(bareCurrentTerm.tool?.id, 'solar_terms');
    expect(bareCurrentTerm.toolArguments?.values, isEmpty);
    expect(bareCurrentTerm.needsClarification, isFalse);

    // A study question about solar terms stays in Learning.
    final study = AssistantConversationOrchestrator.resolve(
      query: '学习节气养生',
      selectedMode: AssistantMode.automatic,
    );
    expect(study.mode, AssistantMode.learning);
    expect(study.tool, isNull);
    expect(study.needsClarification, isFalse);
  });

  test('梅花多方法与易经动爻“是/为”口语解析', () {
    final ambiguousMethod = AssistantConversationOrchestrator.argumentsFor(
      AssistantToolRouter.meihua,
      '梅花易数时间起卦还是随机起卦',
    );
    expect(ambiguousMethod['method'], 'AMBIGUOUS_METHOD_SELECTION');
    expect(ambiguousMethod.validateAgainst(AssistantToolRouter.meihua), isNotEmpty);

    final timeWithNumber = AssistantConversationOrchestrator.argumentsFor(
      AssistantToolRouter.meihua,
      '梅花易数时间起卦，用 3 和 7',
    );
    expect(timeWithNumber['method'], 'AMBIGUOUS_METHOD_SELECTION');

    final onlyTime = AssistantConversationOrchestrator.argumentsFor(
      AssistantToolRouter.meihua,
      '梅花易数时间起卦，公历日期 2026-11-13，申时',
    );
    expect(onlyTime['method'], 'time');
    expect(onlyTime['hour_branch'], '申');
    expect(onlyTime['date'], '2026-11-13');

    final movingShi = AssistantConversationOrchestrator.argumentsFor(
      AssistantToolRouter.yijing,
      '帮我用易经手动选卦，上卦是乾，下卦是坤，动爻是3',
    );
    expect(movingShi['method'], 'manual');
    expect(movingShi['upper'], '1');
    expect(movingShi['lower'], '8');
    expect(movingShi['moving'], '3');

    final movingWei = AssistantConversationOrchestrator.argumentsFor(
      AssistantToolRouter.yijing,
      '帮我用易经手动选卦，上卦为1，下卦为8，动爻为0',
    );
    expect(movingWei['moving'], '0');
  });

  test('r23 常见口语动作词直接命中工具，不落入说明或模型', () {
    final cases = <({String query, String id})>[
      (query: '查五运六气', id: 'yunqi'),
      (query: '算五运六气', id: 'yunqi'),
      (query: '五运六气推演', id: 'yunqi'),
      (query: '五运六气查询一下', id: 'yunqi'),
      (query: '查子午流注', id: 'ziwu_liuzhu'),
      (query: '子午流注查询', id: 'ziwu_liuzhu'),
      (query: '查黄历', id: 'almanac'),
      (query: '看黄历', id: 'almanac'),
      (query: '换算经方剂量', id: 'dosage'),
      (query: '经方剂量转换', id: 'dosage'),
    ];
    for (final item in cases) {
      final decision = AssistantConversationOrchestrator.resolve(
        query: item.query,
        selectedMode: AssistantMode.automatic,
      );
      expect(decision.tool?.id, item.id, reason: item.query);
      expect(decision.needsClarification, isFalse, reason: item.query);
    }

    // Every registered tool's title or alias still opens its page directly
    // when prefixed by the explicit navigation verb.
    for (final tool in AssistantToolRouter.all) {
      for (final name in <String>{tool.title, ...tool.aliases}) {
        final query = '打开$name';
        final decision = AssistantConversationOrchestrator.resolve(
          query: query,
          selectedMode: AssistantMode.automatic,
        );
        expect(decision.tool?.id, tool.id, reason: query);
        expect(decision.needsClarification, isFalse, reason: query);
      }
    }
  });

}
