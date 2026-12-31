import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/data/formula_repository.dart';
import 'package:nihaisha_app/services/ai_context_prompt_builder.dart';
import 'package:nihaisha_app/services/ai_context_resolver.dart';
import 'package:nihaisha_app/services/formula_classic_mentions.dart';
import 'package:nihaisha_app/services/reasoning_knowledge_answer_adapter.dart';

const _formulaDosageRules = <String>[
  '原载剂量必须按条目原载数值与原始计量单位分别呈现',
  '不同单位不混写、不合并',
  '相对用量结构只依据条目原文数值说明',
  '原文未给出时标 UNKNOWN，不臆测',
  '不得将原载计量单位直接换算为现代克数',
  '两→克',
  '缺失标 MISSING',
  '出处无法确认标 UNKNOWN',
];

void _expectCompactGenericFormulaContext(
  String modelContext, {
  required String formulaName,
}) {
  expect(modelContext, startsWith('【方剂资料｜App 本地条目】'));
  expect(modelContext, contains('方名：$formulaName'));
  // r19/r20 two-segment checklist plus the rule-based related formulas
  // (加减/鉴别, up to 3 entries) put the real 桂枝汤 context at ~1750
  // characters. This remains inside the unchanged 4096-token model window.
  expect(modelContext.length, lessThanOrEqualTo(1800));
  final rulesAt = modelContext.indexOf('【解读要求】');
  expect(rulesAt, greaterThan(0));
  expect(
    modelContext.indexOf('组成与条目角色'),
    lessThan(rulesAt),
    reason: 'Formula data must stay ahead of interpretation rules.',
  );
  final rules = modelContext.substring(rulesAt);
  for (final rule in _formulaDosageRules) {
    expect(rules, contains(rule), reason: 'Missing generic dosage rule: $rule');
  }
  // The rules are generic and must not name a specific formula.
  for (final name in const ['桂枝汤', '四逆汤', '一物瓜蒂汤']) {
    expect(rules, isNot(contains(name)),
        reason: 'Dosage rules must not hardcode $name.');
  }
  final data = modelContext.substring(0, rulesAt);
  // The compact projection must not inject modern gram clinical columns.
  expect(data, isNot(contains('克')));
  expect(
    RegExp('经典原文摘录').allMatches(modelContext).length,
    lessThanOrEqualTo(1),
    reason: 'Only the first classic clause may be projected.',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await FormulaRepository.load();
  });

  test('formula deep-analysis context projects real 桂枝汤 data with explicit structure requirements', () {
    final formula = FormulaRepository.getByName('桂枝汤');
    expect(formula, isNotNull);
    final ref = AiContextResolver.buildFormulaContextRef(formula!);
    final resolution = AiContextResolver.resolveFormula(ref: ref);
    expect(resolution.isResolved, isTrue);
    final entry = resolution.value!;

    final intent =
        AiContextPromptBuilder.buildKnowledgeEntryInterpretationIntent(
          entry: entry,
        );
    expect(intent.length, lessThan(120));
    for (final requirement in const [
      '方剂定位',
      '整体组方结构',
      '逐味药物',
      '配伍逻辑',
      '剂量',
      '条文',
      '适用边界',
    ]) {
      expect(intent, contains(requirement));
    }
    expect(intent, isNot(contains('sourceId')));
    expect(intent, isNot(contains('"components"')));

    final context =
        ReasoningKnowledgeAnswerAdapter.createContextualEntryContext(
          entry: entry,
          evidenceId: 'context-entry-guizhi',
        );
    final modelContext = context.modelContextText;
    // Real bundled data reaches the model verbatim and is not replaced by
    // model common sense or a formula-specific canned answer.
    for (final realData in const [
      '桂枝汤',
      '群方之魁',
      '解表剂',
      '三两',
      '十二枚',
      '二两',
      '太阳中风：发热，汗出，恶风，脉缓',
      '脉浮紧，发热，汗不出者不可与',
      '水七升，微火煮取三升',
      '壮心阳，发汗解肌',
      '敛阴和营',
      '温胃散寒',
      '补脾生津',
      '调和诸药',
      '五味药调和营卫，为群方之魁',
    ]) {
      expect(modelContext, contains(realData));
    }
    for (final componentLine in const [
      '桂枝（原载用量：三两；条目角色：壮心阳，发汗解肌）',
      '大枣（原载用量：十二枚；条目角色：补脾生津）',
      '炙甘草（原载用量：二两；条目角色：调和诸药）',
    ]) {
      expect(modelContext, contains(componentLine));
    }
    _expectCompactGenericFormulaContext(modelContext, formulaName: '桂枝汤');
    expect(modelContext, startsWith('【方剂资料｜App 本地条目】'));
    expect(
      modelContext.indexOf('组成与条目角色'),
      lessThan(modelContext.indexOf('【解读要求】')),
    );
    expect(modelContext, contains('依据上述资料分析方剂定位'));
    expect(modelContext, contains('配伍关系及剂量比例'));
    expect(modelContext, contains('MISSING'));
    expect(modelContext.length, lessThanOrEqualTo(1800));
    expect(modelContext, isNot(contains('"id"')));
    expect(modelContext, isNot(contains(ref.sourceId)));
    expect(modelContext, isNot(contains(ref.anchorVersion)));
    expect(context.sources.single.sourceId, 'formula:guizhi_tang');
    expect(context.rankedEvidence.single.evidenceId, 'context-entry-guizhi');
  });

  test('formula requirements are generic and do not hardcode 桂枝汤', () async {
    final formula = FormulaRepository.getByName('四逆汤');
    expect(formula, isNotNull);
    final ref = AiContextResolver.buildFormulaContextRef(formula!);
    final resolution = AiContextResolver.resolveFormula(ref: ref);
    expect(resolution.isResolved, isTrue);
    final modelContext = AiContextPromptBuilder.buildKnowledgeEntryModelContext(
      entry: resolution.value!,
    );
    expect(modelContext, contains('四逆汤'));
    expect(modelContext, isNot(contains('桂枝汤')));
    for (final componentLine in const [
      '生附子（原载用量：一枚；条目角色：回阳救逆）',
      '干姜（原载用量：一两半；条目角色：温中散寒）',
      '炙甘草（原载用量：二两；条目角色：缓和药性，护中）',
    ]) {
      expect(modelContext, contains(componentLine));
    }
    _expectCompactGenericFormulaContext(modelContext, formulaName: '四逆汤');
    expect(modelContext, contains('方剂定位'));
    expect(modelContext, contains('逐味药物'));
    expect(modelContext, contains('配伍关系'));
    expect(modelContext, contains('MISSING'));
    expect(modelContext, contains('UNKNOWN'));
  });

  test('formula dosage rules cover multiple formulas and mixed original units generically', () async {
    const expectedDosages = <String, List<String>>{
      '四逆汤': ['一枚', '一两半', '二两'],
      '一物瓜蒂汤': ['二七个', '一升', '五合'],
      '麻黄汤': ['三两', '二两', '七十个', '一两'],
      '白虎汤': ['六两', '一斤', '二两', '六合'],
    };
    for (final entry in expectedDosages.entries) {
      final formula = FormulaRepository.getByName(entry.key);
      expect(formula, isNotNull, reason: 'Missing bundled formula ${entry.key}');
      final ref = AiContextResolver.buildFormulaContextRef(formula!);
      final resolution = await AiContextResolver.resolveKnowledgeReference(
        ref: ref,
      );
      expect(resolution.isResolved, isTrue);
      final modelContext = AiContextPromptBuilder.buildKnowledgeEntryModelContext(
        entry: resolution.value!,
      );
      _expectCompactGenericFormulaContext(
        modelContext,
        formulaName: entry.key,
      );
      final primaryContext = modelContext.contains('相关方剂（App 本地条目')
          ? modelContext.substring(
              0, modelContext.indexOf('相关方剂（App 本地条目'))
          : modelContext;
      expect(
        primaryContext,
        isNot(contains('桂枝汤')),
        reason: 'The formula own data must not hardcode another formula.',
      );
      for (final dosage in entry.value) {
        expect(modelContext, contains(dosage),
            reason: '${entry.key} must retain original dosage $dosage');
      }
    }
  });

  test('formula relative dosage structure stays grounded in original entry text', () async {
    for (final name in const ['半夏麻黄丸', '十枣汤']) {
      final formula = FormulaRepository.getByName(name);
      expect(formula, isNotNull, reason: 'Missing bundled formula $name');
      final ref = AiContextResolver.buildFormulaContextRef(formula!);
      final resolution = await AiContextResolver.resolveKnowledgeReference(
        ref: ref,
      );
      expect(resolution.isResolved, isTrue);
      final modelContext = AiContextPromptBuilder.buildKnowledgeEntryModelContext(
        entry: resolution.value!,
      );
      _expectCompactGenericFormulaContext(modelContext, formulaName: name);
      final data = modelContext.substring(
        0,
        modelContext.indexOf('【解读要求】'),
      );
      expect(data, contains('等分'),
          reason: '$name keeps its original equality wording verbatim.');
    }
    final banxia = FormulaRepository.getByName('半夏麻黄丸')!;
    final banxiaContext = AiContextPromptBuilder.buildKnowledgeEntryModelContext(
      entry: AiContextResolver.resolveFormula(
        ref: AiContextResolver.buildFormulaContextRef(banxia),
      ).value!,
    );
    expect(banxiaContext, contains('半夏（原载用量：等分）'));
    expect(banxiaContext, contains('麻黄（原载用量：等分）'));
  });

  test('formula missing component dosage is marked MISSING without fabricated amounts', () {
    final formula = FormulaRepository.getByName('牡蛎泽泻散');
    expect(formula, isNotNull);
    final ref = AiContextResolver.buildFormulaContextRef(formula!);
    final resolution = AiContextResolver.resolveFormula(ref: ref);
    expect(resolution.isResolved, isTrue);
    final modelContext = AiContextPromptBuilder.buildKnowledgeEntryModelContext(
      entry: resolution.value!,
    );
    _expectCompactGenericFormulaContext(
      modelContext,
      formulaName: '牡蛎泽泻散',
    );
    expect(modelContext, contains('泽泻（原载用量：MISSING；条目角色：利水渗湿）'));
    expect(modelContext, contains('栝蒌根（原载用量：MISSING；条目角色：生津止渴）'));
  });

  test('formula context retains only the first classic clause when more are supplied', () async {
    final formula = FormulaRepository.getByName('桂枝汤')!;
    final ref = AiContextResolver.buildFormulaContextRef(formula);
    final clauses = await FormulaClassicContextService.loadForFormula('桂枝汤');
    expect(clauses, isNotEmpty);
    final twoClauses = <Map<String, String>>[
      clauses.first,
      const <String, String>{
        'book': '伤寒论',
        'title': '第二条追加条文',
        'quote': '第二条追加条文不应进入模型上下文',
      },
    ];
    final resolution = AiContextResolver.resolveFormula(
      ref: ref,
      relatedClassicClauses: twoClauses,
    );
    expect(resolution.isResolved, isTrue);
    final modelContext = AiContextPromptBuilder.buildKnowledgeEntryModelContext(
      entry: resolution.value!,
    );
    _expectCompactGenericFormulaContext(modelContext, formulaName: '桂枝汤');
    expect(modelContext, contains(clauses.first['quote']!));
    expect(modelContext, isNot(contains('第二条追加条文不应进入模型上下文')));
  });

  test('knowledge reference resolution attaches bundled classic clauses', () async {
    final formula = FormulaRepository.getByName('桂枝汤')!;
    final ref = AiContextResolver.buildFormulaContextRef(formula);
    final resolution = await AiContextResolver.resolveKnowledgeReference(
      ref: ref,
    );
    expect(resolution.isResolved, isTrue);
    final entry = resolution.value!;
    final clauses = entry.content['relatedClassicClauses'] as List<Object?>?;
    expect(clauses, isNotNull);
    expect(clauses, isNotEmpty);
    expect(
      (clauses!.first as Map)['quote'],
      isNotEmpty,
    );
    final modelContext = AiContextPromptBuilder.buildKnowledgeEntryModelContext(
      entry: entry,
    );
    expect(modelContext, contains('经典原文摘录'));
  });

  test('formula contextual resolution includes real bundled classic original clauses', () async {
    final clauses = await FormulaClassicContextService.loadForFormula('桂枝汤');
    expect(clauses, isNotEmpty);
    expect(
      clauses.length,
      lessThanOrEqualTo(FormulaClassicContextService.maxClauses),
    );
    expect(clauses.first['book'], '伤寒论');
    expect(
      clauses.any(
        (clause) =>
            (clause['quote'] ?? '').contains('桂枝汤') &&
            (clause['quote'] ?? '').contains('主之'),
      ),
      isTrue,
    );
    for (final clause in clauses) {
      expect(clause['title'], isNotEmpty);
      expect(clause['quote'], isNotEmpty);
      expect(clause['quote'], isNot(contains('倪海厦解读')));
      expect(clause['quote']!.length, lessThanOrEqualTo(141));
    }

    final formula = FormulaRepository.getByName('桂枝汤')!;
    final ref = AiContextResolver.buildFormulaContextRef(formula);
    final resolution = AiContextResolver.resolveFormula(
      ref: ref,
      relatedClassicClauses: clauses,
    );
    expect(resolution.isResolved, isTrue);
    final modelContext = AiContextPromptBuilder.buildKnowledgeEntryModelContext(
      entry: resolution.value!,
    );
    expect(modelContext, contains('经典原文摘录'));
    expect(modelContext, contains(clauses.first['quote']!));
    expect(modelContext, startsWith('【方剂资料｜App 本地条目】'));
    expect(modelContext.length, lessThanOrEqualTo(1800));

    final otherClauses = await FormulaClassicContextService.loadForFormula(
      '四逆汤',
    );
    expect(otherClauses, isNotEmpty);
    expect(
      otherClauses.any(
        (clause) =>
            (clause['title'] ?? '').contains('四逆汤') ||
            (clause['quote'] ?? '').contains('四逆汤'),
      ),
      isTrue,
    );
    for (final clause in otherClauses) {
      expect(clause['book'], isNotEmpty);
      expect(clause['title'], isNotEmpty);
      expect(clause['quote'], isNotEmpty);
    }
  });
}
