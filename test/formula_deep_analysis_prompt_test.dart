import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/data/formula_repository.dart';
import 'package:nihaisha_app/services/ai_context_prompt_builder.dart';
import 'package:nihaisha_app/services/ai_context_resolver.dart';
import 'package:nihaisha_app/services/formula_classic_mentions.dart';
import 'package:nihaisha_app/services/reasoning_knowledge_answer_adapter.dart';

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
    for (final requirement in const [
      '不要逐项复述字段',
      '逐味药物在该方中的具体作用',
      '不得只贴“君臣佐使”标签',
      '剂量及比例意义',
      '条文/出处证据',
      '禁止输出没有具体药物或条目原文支撑的空泛句',
      '不得把“本轮检索资料不代表模型逐条引用或已核验”等系统/元数据提示写进回答正文',
      '条目与 relatedClassicClauses 均未提供原文或出处',
      '明确写“条目未记载/MISSING”',
      '不得杜撰',
      '不得用常识补齐',
      'MISSING 或 UNKNOWN',
    ]) {
      expect(modelContext, contains(requirement));
    }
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
    expect(modelContext, contains('方剂定位与证候依据'));
    expect(modelContext, contains('逐味药物'));
    expect(modelContext, contains('配伍逻辑与关系'));
    expect(modelContext, contains('MISSING 或 UNKNOWN'));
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
    expect(modelContext, contains('relatedClassicClauses'));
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
      expect(clause['quote']!.length, lessThanOrEqualTo(361));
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
    expect(modelContext, contains('relatedClassicClauses'));
    expect(modelContext, contains(clauses.first['quote']!));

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
