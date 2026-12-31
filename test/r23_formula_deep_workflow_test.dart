import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/data/formula_repository.dart';
import 'package:nihaisha_app/models/reasoning_request.dart';
import 'package:nihaisha_app/models/session_state_snapshot.dart';
import 'package:nihaisha_app/services/ai_context_prompt_builder.dart';
import 'package:nihaisha_app/services/ai_context_resolver.dart';
import 'package:nihaisha_app/services/assistant_knowledge_context.dart';
import 'package:nihaisha_app/services/reasoning_knowledge_answer_adapter.dart';
import 'package:nihaisha_app/services/reasoning_request_prompt_formatter.dart';

class _FormulaWorkflowFixture {
  _FormulaWorkflowFixture({
    required this.intent,
    required this.context,
    required this.requestValue,
    required this.evidenceId,
    required this.modelContext,
    required this.supplementalContext,
  });

  final String intent;
  final AssistantKnowledgeContextResult context;
  final ReasoningRequest requestValue;
  final String evidenceId;
  final String modelContext;
  final String supplementalContext;

  ReasoningRequest requestFor(String userText) =>
      ReasoningKnowledgeAnswerAdapter.createRequest(
        requestId: requestValue.requestId,
        sessionId: requestValue.sessionId,
        userText: userText,
        mode: requestValue.mode,
        sessionState: requestValue.sessionState!,
        knowledge: context,
      );

  ReasoningKnowledgeAnswerResult decode(
    List<String> segments, {
    String? userText,
  }) => ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
    raw: _payload(
      requestId: requestValue.requestId,
      evidenceId: evidenceId,
      segments: segments,
    ),
    request: requestFor(userText ?? intent),
    knowledge: context,
  );
}

String _payload({
  required String requestId,
  required String evidenceId,
  required List<String> segments,
}) => jsonEncode({
  'schemaVersion': 1,
  'requestId': requestId,
  'responseKind': 'ANSWER',
  'status': 'COMPLETED',
  'segments': segments,
  'referencedEvidenceIds': [evidenceId],
  'unknowns': <String>[],
  'conflicts': <String>[],
  'omittedEvidenceIds': <String>[],
});

Future<_FormulaWorkflowFixture> _workflowFor(String formulaName) async {
  final formula = FormulaRepository.getByName(formulaName);
  expect(formula, isNotNull, reason: 'Missing bundled formula $formulaName');
  final ref = AiContextResolver.buildFormulaContextRef(formula!);
  // Same resolver entry used by FormulaDetailScreen's contextual ask path.
  final resolution = await AiContextResolver.resolveKnowledgeReference(
    ref: ref,
  );
  expect(resolution.isResolved, isTrue);
  final entry = resolution.value!;
  final intent = AiContextPromptBuilder.buildKnowledgeEntryInterpretationIntent(
    entry: entry,
  );
  const evidenceId = 'context-entry-r23c';
  final context = ReasoningKnowledgeAnswerAdapter.createContextualEntryContext(
    entry: entry,
    evidenceId: evidenceId,
  );
  final requestValue = ReasoningKnowledgeAnswerAdapter.createRequest(
    requestId: 'request-r23c',
    sessionId: 7,
    userText: intent,
    mode: 'learning',
    sessionState: SessionStateSnapshot(
      sessionId: 7,
      revision: 'rev-r23c',
      status: SessionStateStatus.unknown,
      facts: const [],
      evidenceReferences: const [],
      diagnostics: const ['SESSION_STATE_UNKNOWN'],
    ),
    knowledge: context,
  );
  final supplementalContext =
      ReasoningRequestPromptFormatter.formatSupplementalContext(
        requestValue,
        schemaConstrained: true,
      );
  return _FormulaWorkflowFixture(
    intent: intent,
    context: context,
    requestValue: requestValue,
    evidenceId: evidenceId,
    modelContext: context.modelContextText,
    supplementalContext: supplementalContext,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await FormulaRepository.load();
  });

  test('桂枝汤 end-to-end deep interpretation: real asset, classic clause, '
      'related formulas and r19 answer stay grounded', () async {
    final fixture = await _workflowFor('桂枝汤');
    final modelContext = fixture.modelContext;

    // Composition / roles / doses / indication / boundary / preparation.
    for (final expected in const [
      '方名：桂枝汤',
      '桂枝（原载用量：三两；条目角色：壮心阳，发汗解肌）',
      '芍药（原载用量：三两；条目角色：敛阴和营）',
      '生姜（原载用量：三两；条目角色：温胃散寒）',
      '大枣（原载用量：十二枚；条目角色：补脾生津）',
      '炙甘草（原载用量：二两；条目角色：调和诸药）',
      '证候/主治：太阳中风：发热，汗出，恶风，脉缓',
      '禁忌/限制：脉浮紧，发热，汗不出者不可与',
      '煎服法原载：水七升，微火煮取三升',
      '讲稿整理观点（App 条目解说，非古籍原文）：',
      '古籍原文摘录（经典原文）',
      '相关方剂（App 本地条目，供鉴别与加减依据参考）',
      '栝蒌桂枝汤（加减方；',
      '桂枝加附子汤（加减方；',
      '麻黄汤（同类鉴别方；',
      '组成：桂枝三两、芍药三两、生姜三两、大枣十二枚、炙甘草二两、炮附子一枚',
      '主治：太阳病，发汗，遂漏不止',
      '讲稿整理观点：发汗太过，阳气虚脱，汗漏不止',
      '【本轮必达要点】',
      '相关方剂',
      'UNKNOWN/MISSING',
    ]) {
      expect(modelContext, contains(expected), reason: expected);
    }
    expect(fixture.intent, contains('鉴别'));
    expect(fixture.intent, contains('加减'));
    expect(fixture.intent.length, lessThan(120));
    expect(fixture.supplementalContext, contains('context-entry-r23c'));
    expect(fixture.supplementalContext, contains('"requestId":"request-r23c"'));
    expect(modelContext, isNot(contains('"id"')));
    expect(
      modelContext,
      isNot(contains(fixture.context.sources.single.sourceId)),
    );
    expect(modelContext.length, lessThanOrEqualTo(1800));

    // r19 device answer text (397 chars, two segments) stays accepted.
    const r19Seg0 =
        '桂枝汤定位为太阳病中的解表剂，主治太阳中风，其证候依据为阳浮而阴弱，'
        '表现为发热、汗出、恶风、脉缓等症状。古籍原文指出，此方主治“太阳中风”，'
        '即“阳浮而阴弱，阳浮者热自发，阴弱者汗自出，啬啬恶寒，淅淅恶风，'
        '翕翕发热，鼻鸣，干呕者”。煎服法为水七升微火煮取三升，去滓温服一升，'
        '并可啜热稀粥一升余以助药力。禁忌在于脉浮紧、发热汗不出者不可用，'
        '且酒客和吐家亦不可用。';
    const r19Seg1 =
        '方中药物角色与剂量为：桂枝三两（壮心阳，发汗解肌）、芍药三两（敛阴和营）、'
        '生姜三两（温胃散寒）、大枣十二枚（补脾生津）、炙甘草二两（调和诸药）。'
        '剂量比例上，桂枝、芍药、生姜的用量均为三两，显示出其在解表和调和中的重要地位。'
        '配伍逻辑上，桂枝发汗解表，芍药敛阴和营，生姜温胃散寒，三者协同作用；'
        '大枣补脾生津，炙甘草调和诸药，体现了“调和阴阳第一方”的方义，'
        '讲稿观点认为五味药调和营卫。';
    final deep = fixture.decode([r19Seg0, r19Seg1]);
    expect(deep.isUsable, isTrue, reason: deep.failureCode);
    expect(deep.sourceIds, ['formula:guizhi_tang']);
    expect(deep.answerText, contains('水七升'));
    expect(deep.answerText, contains('调和营卫'));

    // Follow-up: differential diagnosis against the attached 麻黄汤.
    final differential = fixture.decode(const [
      '相关方剂麻黄汤主治太阳伤寒，恶寒体痛、脉紧无汗；桂枝汤主太阳中风，发热汗出恶风脉缓。'
          '讲稿观点：无汗用麻黄，有汗用桂枝，二者以有汗无汗、脉缓与脉紧鉴别。',
    ], userText: '桂枝汤和麻黄汤怎么鉴别？');
    expect(differential.isUsable, isTrue, reason: differential.failureCode);

    // Follow-up: modification (加减) against attached modification formulas.
    final modification = fixture.decode(const [
      '相关方剂中，桂枝加附子汤为桂枝汤加炮附子一枚，主治发汗后遂漏不止；'
          '栝蒌桂枝汤为桂枝汤加栝蒌根二两，主治痉病项背强几几。'
          '讲稿观点：其余加减未载（UNKNOWN）。',
    ], userText: '桂枝汤有哪些加减方？');
    expect(modification.isUsable, isTrue, reason: modification.failureCode);
  });

  test('麻黄附子细辛汤 attaches its real 伤寒论 clause and keeps r20 answer '
      'plus grounded 加减/鉴别 follow-ups', () async {
    final fixture = await _workflowFor('麻黄附子细辛汤');
    final modelContext = fixture.modelContext;
    expect(modelContext, contains('古籍原文摘录（经典原文）（伤寒论·三一五'));
    expect(modelContext, contains('“少阴病”，始得之，反发热，脉沉者，麻黄附子细辛汤主之。'));
    expect(modelContext, isNot(contains('本条未附古籍原文')));
    expect(modelContext, contains('麻黄附子甘草汤（加减方；'));
    expect(modelContext, contains('组成：麻黄二两、炮附子一枚、炙甘草二两'));
    expect(
      modelContext,
      contains('讲稿整理观点：少阴病二三日，无里证（无吐利厥逆），故可微发汗。比麻黄附子细辛汤缓和，用甘草代细辛'),
    );
    expect(modelContext.length, lessThanOrEqualTo(1800));

    // r20 device answer text stays accepted with the real quote attached.
    const r20Seg0 =
        '麻黄附子细辛汤为少阴病始得之、反发热、脉沉者的太少两感方。条文：少阴病，始得之，反发热，脉沉者，麻黄附子细辛汤主之。';
    const r20Seg1 =
        '麻黄二两发汗解表，细辛二两温经散寒化饮，炮附子一枚温经助阳；麻黄细辛等量相配，附子一枚为温里主药，三药合力表里双解。水一斗先煮麻黄减二升去上沫，内诸药煮取三升，温服一升，日三服。少阴病久、阳气已衰者不可发汗。讲稿观点：三药合力；加减未载（UNKNOWN）。';
    final deep = fixture.decode([r20Seg0, r20Seg1]);
    expect(deep.isUsable, isTrue, reason: deep.failureCode);
    expect(deep.sourceIds, ['formula:mahuang_xi_xin_fuzi_tang']);

    final differential = fixture.decode(const [
      '麻黄附子细辛汤与麻黄附子甘草汤鉴别：前方麻黄二两、细辛二两、炮附子一枚，'
          '主少阴始得反发热脉沉；后方用炙甘草二两代细辛，发汗力缓。'
          '讲稿观点：甘草代细辛，和中力增。',
    ], userText: '麻黄附子细辛汤和麻黄附子甘草汤怎么鉴别？');
    expect(differential.isUsable, isTrue, reason: differential.failureCode);

    final vague = fixture.decode(const [
      '两方均有温阳解表之功，可据证选用。',
    ], userText: '麻黄附子细辛汤和麻黄附子甘草汤怎么鉴别？');
    expect(vague.isUsable, isFalse);
    expect(
      vague.failureCode,
      'REASONING_RESPONSE_FORMULA_INTERPRETATION_INCOMPLETE',
    );
  });

  test('小柴胡汤 deep interpretation, 鉴别 follow-up and 加减 follow-up are '
      'grounded and generic replies fail closed', () async {
    final fixture = await _workflowFor('小柴胡汤');
    final modelContext = fixture.modelContext;
    for (final expected in const [
      '小柴胡汤',
      '证候/主治：少阳病：口苦，咽干，目眩，往来寒热，胸胁苦满',
      '柴胡（原载用量：半斤；条目角色：和解少阳）',
      '半夏（原载用量：半升；条目角色：降逆和胃）',
      '古籍原文摘录（经典原文）',
      '柴胡加芒硝汤（加减方；',
      '柴胡桂枝汤（加减方；',
      '大柴胡汤（同类鉴别方；',
      '讲稿整理观点：小柴胡去人参甘草',
    ]) {
      expect(modelContext, contains(expected), reason: expected);
    }
    expect(modelContext.length, lessThanOrEqualTo(2000));

    final deep = fixture.decode(const [
      '小柴胡汤为少阳病和解剂，主治口苦、咽干、目眩、往来寒热、胸胁苦满、心烦喜呕，但见一证便是。'
          '古籍原文：伤寒四五日，身热恶风，颈项强，胁下满，手足温而渴者，小柴胡汤主之。'
          '水一斗二升煮取六升，去滓再煎取三升，温服一升，日三服。阳明里实者不可单用，阴虚者慎用。',
      '柴胡半斤和解少阳，黄芩三两清热，人参三两益气扶正，半夏半升降逆和胃，生姜三两和胃止呕，'
          '大枣十二枚补脾和营，炙甘草三两调和诸药；柴胡为主，黄芩等三两相配。'
          '相关方剂大柴胡汤主治少阳阳明合病，呕不止、心下急，为小柴胡去人参甘草兼通腑实（讲稿观点）；'
          '柴胡加芒硝汤主治少阳兼潮热。',
    ]);
    expect(deep.isUsable, isTrue, reason: deep.failureCode);
    expect(deep.sourceIds, ['formula:xiaochaihu_tang']);

    final differential = fixture.decode(const [
      '小柴胡汤与大柴胡汤鉴别：小柴胡主治少阳病往来寒热、胸胁苦满；'
          '大柴胡汤主治少阳阳明合病，呕不止、心下急，纯少阳证无阳明腑实者不可用大黄。'
          '讲稿观点：大柴胡为小柴胡去人参甘草加芍药枳实大黄。',
    ], userText: '小柴胡汤和大柴胡汤怎么鉴别？');
    expect(differential.isUsable, isTrue, reason: differential.failureCode);

    final modification = fixture.decode(const [
      '相关方剂中，柴胡加芒硝汤为小柴胡汤加芒硝二两，主伤寒十三日不解、胸胁满而呕、潮热；'
          '柴胡桂枝汤为桂枝汤与小柴胡汤各半量，主太阳少阳合病。'
          '讲稿观点：其余加减未载（UNKNOWN）。',
    ], userText: '小柴胡汤有哪些加减方？');
    expect(modification.isUsable, isTrue, reason: modification.failureCode);

    final vagueDifferential = fixture.decode(const [
      '两方均属和解剂，临证可据证化裁。',
    ], userText: '小柴胡汤和大柴胡汤怎么鉴别？');
    expect(vagueDifferential.isUsable, isFalse);
    expect(
      vagueDifferential.failureCode,
      'REASONING_RESPONSE_FORMULA_INTERPRETATION_INCOMPLETE',
    );
  });

  test(
    'related-formula grounding stays fail-closed for fabricated dosages, '
    'modern units, unsupported formulas and unattributed lecture wording',
    () async {
      final fixture = await _workflowFor('桂枝汤');
      final deepFirst =
          '桂枝汤为太阳中风解表剂，主治发热、汗出、恶风、脉缓。古籍原文：太阳中风，阳浮而阴弱，'
          '阳浮者热自发，阴弱者汗自出，啬啬恶寒，淅淅恶风，翕翕发热，鼻鸣干呕，桂枝汤主之。';
      const deepSecond =
          '桂枝三两壮心阳、发汗解肌，芍药三两敛阴和营，生姜三两温胃散寒，大枣十二枚补脾生津，'
          '炙甘草二两调和诸药，桂枝芍药等量相配、一散一收。水七升微火煮取三升，温服一升。'
          '酒客、吐家及脉浮紧无汗者不可与。讲稿观点：白芍助静脉回流；加减未载（UNKNOWN）。';

      final fabricatedRelatedDose = fixture.decode([
        deepFirst,
        '相关方剂麻黄汤中麻黄九两。$deepSecond',
      ]);
      expect(fabricatedRelatedDose.isUsable, isFalse);
      expect(
        fabricatedRelatedDose.failureCode,
        'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
      );

      final modernRelatedUnit = fixture.decode([
        deepFirst,
        '相关方剂麻黄汤中麻黄9克。$deepSecond',
      ]);
      expect(modernRelatedUnit.isUsable, isFalse);
      expect(
        modernRelatedUnit.failureCode,
        'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
      );

      final unsupportedFormula = fixture.decode([
        '$deepFirst可与小柴胡汤鉴别。',
        deepSecond,
      ]);
      expect(unsupportedFormula.isUsable, isFalse);
      expect(
        unsupportedFormula.failureCode,
        'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
      );

      final unattributedLecture = fixture.decode(const [
        '麻黄汤开毛孔，桂枝强心阳，杏仁降肺气，甘草调和。',
      ], userText: '桂枝汤和麻黄汤怎么鉴别？');
      expect(unattributedLecture.isUsable, isFalse);
      expect(
        unattributedLecture.failureCode,
        'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
      );
    },
  );

  test('follow-up about a formula outside the attached evidence requires an '
      'explicit UNKNOWN boundary and rejects invented comparison', () async {
    final fixture = await _workflowFor('桂枝汤');

    final boundary = fixture.decode(const [
      '当前条目未提供该方的组成与证候资料，无法给出鉴别依据（UNKNOWN）。',
    ], userText: '桂枝汤和白虎汤怎么鉴别？');
    expect(boundary.isUsable, isTrue, reason: boundary.failureCode);

    final invented = fixture.decode(const [
      '白虎汤主治阳明气分热盛，故与桂枝汤主治太阳中风不同。',
    ], userText: '桂枝汤和白虎汤怎么鉴别？');
    expect(invented.isUsable, isFalse);
    expect(
      invented.failureCode,
      'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
    );
  });
}
