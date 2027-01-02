import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/data/formula_repository.dart';
import 'package:nihaisha_app/models/reasoning_request.dart';
import 'package:nihaisha_app/models/session_state_snapshot.dart';
import 'package:nihaisha_app/services/ai_context_prompt_builder.dart';
import 'package:nihaisha_app/services/ai_context_resolver.dart';
import 'package:nihaisha_app/services/assistant_knowledge_context.dart';
import 'package:nihaisha_app/services/formula_classic_mentions.dart';
import 'package:nihaisha_app/services/reasoning_knowledge_answer_adapter.dart';

const _deepIntent =
    '请基于当前方剂条目深入解读：方剂定位与证候依据、整体组方结构、逐味药物角色、'
    '配伍逻辑、真实剂量及比例意义、条文/证候对应、适用边界与核心配伍；'
    '如有相关方剂，补充鉴别与加减依据；勿复述字段或空泛。';

class _FormulaFixture {
  _FormulaFixture({
    required this.intent,
    required this.context,
    required this.requestValue,
    required this.evidenceId,
    required this.modelContext,
  });

  final String intent;
  final AssistantKnowledgeContextResult context;
  final ReasoningRequest requestValue;
  final String evidenceId;
  final String modelContext;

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

Future<_FormulaFixture> _workflowFor(
  String formulaName, {
  List<Map<String, String>>? relatedClauses,
}) async {
  final formula = FormulaRepository.getByName(formulaName);
  expect(formula, isNotNull, reason: 'Missing bundled formula $formulaName');
  final ref = AiContextResolver.buildFormulaContextRef(formula!);
  final clauses =
      relatedClauses ??
      await FormulaClassicContextService.loadForFormula(formulaName);
  final resolution = AiContextResolver.resolveFormula(
    ref: ref,
    relatedClassicClauses: clauses,
  );
  expect(resolution.isResolved, isTrue);
  final entry = resolution.value!;
  final intent = AiContextPromptBuilder.buildKnowledgeEntryInterpretationIntent(
    entry: entry,
  );
  const evidenceId = 'context-entry-r24';
  final context = ReasoningKnowledgeAnswerAdapter.createContextualEntryContext(
    entry: entry,
    evidenceId: evidenceId,
  );
  final requestValue = ReasoningKnowledgeAnswerAdapter.createRequest(
    requestId: 'request-r24',
    sessionId: 7,
    userText: intent,
    mode: 'learning',
    sessionState: SessionStateSnapshot(
      sessionId: 7,
      revision: 'rev-r24',
      status: SessionStateStatus.unknown,
      facts: const [],
      evidenceReferences: const [],
      diagnostics: const ['SESSION_STATE_UNKNOWN'],
    ),
    knowledge: context,
  );
  return _FormulaFixture(
    intent: intent,
    context: context,
    requestValue: requestValue,
    evidenceId: evidenceId,
    modelContext: context.modelContextText,
  );
}

const _guizhiFirst =
    '桂枝汤为太阳中风解表剂，主治发热、汗出、恶风、脉缓。古籍原文：太阳中风，阳浮而阴弱，'
    '阳浮者热自发，阴弱者汗自出，啬啬恶寒，淅淅恶风，翕翕发热，鼻鸣干呕，桂枝汤主之。';
const _guizhiSecond =
    '桂枝三两壮心阳、发汗解肌，芍药三两敛阴和营，生姜三两温胃散寒，大枣十二枚补脾生津，'
    '炙甘草二两调和诸药，桂枝芍药等量相配、一散一收（AI归纳）。水七升微火煮取三升，温服一升。'
    '酒客、吐家及脉浮紧无汗者不可与。讲稿观点：白芍助静脉回流；加减未载（UNKNOWN）。';
const _mahuangFirst =
    '麻黄附子细辛汤为少阴病始得之、反发热、脉沉者的太少两感方。条文：少阴病，始得之，反发热，脉沉者，麻黄附子细辛汤主之。';
const _mahuangSecond =
    '麻黄二两发汗解表，细辛二两温经散寒化饮，炮附子一枚温经助阳；麻黄细辛等量相配，'
    '附子一枚为温里主药，三药合力表里双解（AI归纳）。水一斗先煮麻黄减二升去上沫，'
    '内诸药煮取三升，温服一升，日三服。少阴病久、阳气已衰者不可发汗。'
    '讲稿观点：三药合力；加减未载（UNKNOWN）。';

/// Concise answers written exactly in the checklist order and short labels
/// (讲稿观点 / （AI归纳）). These guard against false rejections caused by the
/// new attribution labels competing with the 2 x 200 character allowance.
const _conciseGuizhiFirst =
    '桂枝汤为太阳中风解表剂，主治发热、汗出、恶风、脉缓。古籍原文：太阳中风，'
    '阳浮而阴弱，阳浮者热自发，阴弱者汗自出，啬啬恶寒，淅淅恶风，翕翕发热，鼻鸣干呕，'
    '桂枝汤主之。水七升微火煮取三升，温服一升。脉浮紧发热汗不出及酒客吐家不可与。';
const _conciseGuizhiSecond =
    '桂枝三两壮心阳，芍药三两敛阴和营，生姜三两温胃散寒，大枣十二枚补脾生津，'
    '炙甘草二两调和诸药；剂量比例：桂枝芍药等量；配伍：一散一收（AI归纳）。'
    '相关方剂麻黄汤[鉴别]太阳伤寒。讲稿观点：五味药调和营卫（非古籍原文）。';
const _conciseMahuangFirst =
    '麻黄附子细辛汤为少阴病始得之、反发热、脉沉者的太少两感方。古籍原文：少阴病，'
    '始得之，反发热，脉沉者，麻黄附子细辛汤主之。水一斗先煮麻黄减二升去上沫，'
    '内诸药煮取三升，温服一升。少阴病久、阳气已衰者不可发汗。';
const _conciseMahuangSecond =
    '麻黄二两发汗解表，细辛二两温经散寒化饮，炮附子一枚温经助阳；'
    '剂量比例：麻黄细辛等量；配伍：三药合力，表里双解（AI归纳）。'
    '讲稿观点：三药合力，表里双解（非古籍原文）。加减未载（UNKNOWN）。';
const _conciseXiaochaihuFirst =
    '小柴胡汤为少阳病和解剂，主治口苦、咽干、目眩、往来寒热、胸胁苦满、心烦喜呕。'
    '古籍原文：伤寒四五日，身热恶风，颈项强，胁下满，手足温而渴者，小柴胡汤主之。'
    '水一斗二升煮取六升，去滓再煎取三升，温服一升，日三服。阳明里实者不可单用，阴虚者慎用。';
const _conciseXiaochaihuSecond =
    '柴胡半斤和解少阳，黄芩三两清热，人参三两益气扶正，半夏半升降逆和胃，生姜三两和胃止呕，'
    '大枣十二枚补脾和营，炙甘草三两调和诸药；剂量比例：柴胡半斤，黄芩等三两；'
    '配伍：柴胡为主，黄芩相配（AI归纳）。讲稿观点：柴胡和解少阳，黄芩清热（非古籍原文）。'
    '加减未载（UNKNOWN）。';

FormulaInterpretationEvidence _syntheticEvidence({
  String explanation = '',
  List<String> classicQuotes = const ['测试原文主之'],
}) => FormulaInterpretationEvidence(
  formulaName: '测试汤',
  aliases: const [],
  components: const [
    FormulaInterpretationComponent(name: '测试药', dosage: '一两', role: '测试角色'),
  ],
  indication: '测试证候',
  contraindication: '测试禁忌',
  preparation: '水一升煮取五合',
  explanation: explanation,
  classicQuotes: classicQuotes,
);

AssistantKnowledgeContextResult _syntheticContext(
  FormulaInterpretationEvidence evidence,
) => AssistantKnowledgeContextResult(
  text: '【方剂资料｜App 本地条目】\n方名：${evidence.formulaName}',
  sources: const [
    AssistantKnowledgeSourceReference(
      sourceId: 'formula:synthetic_r24',
      sourceLabel: 'App 当前知识条目',
      title: '测试汤',
      localBacklink: 'assets/data/formulas.json#id=synthetic_r24',
      sourceKind: 'formula',
    ),
  ],
  status: AssistantKnowledgeRetrievalStatus.retrieved,
  knownEvidenceIds: const ['context-entry-synthetic'],
  rankedEvidence: const [
    AssistantKnowledgeEvidenceReference(
      evidenceId: 'context-entry-synthetic',
      sourceId: 'formula:synthetic_r24',
    ),
  ],
  formulaInterpretation: evidence,
);

ReasoningRequest _syntheticRequest(
  AssistantKnowledgeContextResult context, {
  String userText = _deepIntent,
}) => ReasoningKnowledgeAnswerAdapter.createRequest(
  requestId: 'request-synthetic',
  sessionId: 7,
  userText: userText,
  mode: 'learning',
  sessionState: SessionStateSnapshot(
    sessionId: 7,
    revision: 'rev-synthetic',
    status: SessionStateStatus.unknown,
    facts: const [],
    evidenceReferences: const [],
    diagnostics: const ['SESSION_STATE_UNKNOWN'],
  ),
  knowledge: context,
);

ReasoningKnowledgeAnswerResult _decodeSynthetic(
  AssistantKnowledgeContextResult context,
  List<String> segments, {
  String userText = _deepIntent,
}) => ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
  raw: _payload(
    requestId: 'request-synthetic',
    evidenceId: 'context-entry-synthetic',
    segments: segments,
  ),
  request: _syntheticRequest(context, userText: userText),
  knowledge: context,
);

void _expectSegmentsWithinSchema(List<String> segments) {
  for (final segment in segments) {
    expect(segment.length, lessThanOrEqualTo(200));
    expect(
      RegExp(r'[。！？]$').hasMatch(segment),
      isTrue,
      reason: 'segment must end on a complete sentence: $segment',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await FormulaRepository.load();
  });

  test('lecture commentary must be explicitly attributed; marking it missing '
      'or omitting the attribution fails closed', () async {
    final fixture = await _workflowFor('桂枝汤');
    final modelContext = fixture.modelContext;
    expect(modelContext, contains('讲稿整理观点（非古籍原文）：'));
    expect(modelContext, contains('必标「讲稿观点（非古籍原文）」'));
    expect(modelContext, contains('讲稿观点：MISSING'));
    expect(modelContext, contains('古籍原文/App条目/讲稿观点/AI归纳分开'));
    expect(modelContext, contains('古籍原文（经典原文）'));
    expect(modelContext, contains('「剂量比例」按原单位逐味说明'));
    expect(modelContext, contains('「配伍」/方义/君臣佐使须标（AI归纳）'));
    expect(modelContext, isNot(contains('可选补充')));
    // Four provenance layers stay distinct in the supplied context.
    expect(modelContext, contains('【方剂资料｜App 本地条目】'));
    expect(modelContext, contains('讲稿整理观点（非古籍原文）'));
    expect(modelContext, contains('古籍原文（经典原文）'));
    expect(modelContext.length, lessThanOrEqualTo(1000));

    _expectSegmentsWithinSchema(const [_guizhiFirst, _guizhiSecond]);
    final accepted = fixture.decode(const [_guizhiFirst, _guizhiSecond]);
    expect(accepted.isUsable, isTrue, reason: accepted.failureCode);

    final withoutLectureAttribution = fixture.decode([
      _guizhiFirst,
      _guizhiSecond.replaceAll('讲稿观点：白芍助静脉回流；', ''),
    ]);
    expect(withoutLectureAttribution.isUsable, isFalse);
    expect(
      withoutLectureAttribution.failureCode,
      'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
    );

    final markedMissing = fixture.decode([
      _guizhiFirst,
      _guizhiSecond.replaceAll('讲稿观点：白芍助静脉回流；', '讲稿观点：MISSING；'),
    ]);
    expect(markedMissing.isUsable, isFalse);
    expect(
      markedMissing.failureCode,
      'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
    );
  });

  test('an entry without lecture commentary requires 讲稿观点：MISSING', () async {
    final context = _syntheticContext(_syntheticEvidence());
    const first =
        '测试汤定位为测试证候，主治测试证候。古籍原文：测试原文主之。'
        '煎服法为水一升煮取五合。禁忌为测试禁忌。';
    const second = '测试药一两，测试角色；剂量比例意义为单味药。讲稿观点：MISSING。';

    _expectSegmentsWithinSchema(const [first, second]);
    final accepted = _decodeSynthetic(context, const [first, second]);
    expect(accepted.isUsable, isTrue, reason: accepted.failureCode);

    final halfWidthColon = _decodeSynthetic(context, const [
      first,
      '测试药一两，测试角色；剂量比例意义为单味药。讲稿观点:MISSING。',
    ]);
    expect(halfWidthColon.isUsable, isTrue, reason: halfWidthColon.failureCode);

    final missingDisclosure = _decodeSynthetic(context, const [
      first,
      '测试药一两，测试角色；剂量比例意义为单味药。',
    ]);
    expect(missingDisclosure.isUsable, isFalse);
    expect(
      missingDisclosure.failureCode,
      'REASONING_RESPONSE_FORMULA_INTERPRETATION_INCOMPLETE',
    );

    final falseLectureContent = _decodeSynthetic(context, const [
      first,
      '测试药一两，测试角色；剂量比例意义为单味药。讲稿观点：调和营卫（非古籍原文）。',
    ]);
    expect(falseLectureContent.isUsable, isFalse);
    expect(
      falseLectureContent.failureCode,
      'REASONING_RESPONSE_FORMULA_INTERPRETATION_INCOMPLETE',
    );
  });

  test(
    'a missing classic original must be explicitly labelled MISSING/UNKNOWN',
    () async {
      final fixture = await _workflowFor('麻黄附子细辛汤', relatedClauses: const []);
      expect(fixture.modelContext, contains('本条未附古籍原文'));
      expect(fixture.modelContext, contains('古籍原文：MISSING'));
      expect(fixture.modelContext.length, lessThanOrEqualTo(1000));

      const withDisclosure = '$_mahuangSecond古籍原文：MISSING。';
      _expectSegmentsWithinSchema(const [_mahuangFirst, withDisclosure]);
      final accepted = fixture.decode(const [_mahuangFirst, withDisclosure]);
      expect(accepted.isUsable, isTrue, reason: accepted.failureCode);

      final halfWidthColon = fixture.decode(const [
        _mahuangFirst,
        '$_mahuangSecond古籍原文:MISSING。',
      ]);
      expect(
        halfWidthColon.isUsable,
        isTrue,
        reason: halfWidthColon.failureCode,
      );

      final unknownVariant = fixture.decode(const [
        _mahuangFirst,
        '$_mahuangSecond古籍原文未载（UNKNOWN）。',
      ]);
      expect(
        unknownVariant.isUsable,
        isTrue,
        reason: unknownVariant.failureCode,
      );

      final silentlyOmitted = fixture.decode(const [
        _mahuangFirst,
        _mahuangSecond,
      ]);
      expect(silentlyOmitted.isUsable, isFalse);
      expect(
        silentlyOmitted.failureCode,
        'REASONING_RESPONSE_FORMULA_INTERPRETATION_SHALLOW',
      );
    },
  );

  test('a classic clause with an unconfirmed source must stay UNKNOWN and '
      'must not fabricate a source book', () async {
    final realClauses = await FormulaClassicContextService.loadForFormula(
      '麻黄附子细辛汤',
    );
    expect(realClauses, isNotEmpty);
    final clause = realClauses.first;
    final fixture = await _workflowFor(
      '麻黄附子细辛汤',
      relatedClauses: [
        <String, String>{'book': '', 'title': '', 'quote': clause['quote']!},
      ],
    );
    expect(fixture.modelContext, contains('古籍原文（经典原文；出处 UNKNOWN）'));
    expect(fixture.modelContext.length, lessThanOrEqualTo(1000));

    const unknownSourceFirst =
        '麻黄附子细辛汤为少阴病始得之、反发热、脉沉者的太少两感方。'
        '古籍原文（出处 UNKNOWN）：少阴病，始得之，反发热，脉沉者，麻黄附子细辛汤主之。';
    _expectSegmentsWithinSchema(const [unknownSourceFirst, _mahuangSecond]);
    final accepted = fixture.decode(const [unknownSourceFirst, _mahuangSecond]);
    expect(accepted.isUsable, isTrue, reason: accepted.failureCode);

    final omittedUnknown = fixture.decode(const [
      '麻黄附子细辛汤为少阴病始得之、反发热、脉沉者的太少两感方。'
          '古籍原文：少阴病，始得之，反发热，脉沉者，麻黄附子细辛汤主之。',
      _mahuangSecond,
    ]);
    expect(omittedUnknown.isUsable, isFalse);
    expect(
      omittedUnknown.failureCode,
      'REASONING_RESPONSE_FORMULA_INTERPRETATION_SHALLOW',
    );

    final fabricatedBook = fixture.decode(const [
      '麻黄附子细辛汤为少阴病始得之、反发热、脉沉者的太少两感方。'
          '伤寒论古籍原文：少阴病，始得之，反发热，脉沉者，麻黄附子细辛汤主之。',
      _mahuangSecond,
    ]);
    expect(fabricatedBook.isUsable, isFalse);
    expect(
      fabricatedBook.failureCode,
      'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
    );
  });

  test('compatibility, 君臣佐使 and 方义 must be attributed as AI 归纳 and '
      'never as a classic original', () async {
    final fixture = await _workflowFor('桂枝汤');

    final withoutAiAttribution = fixture.decode([
      _guizhiFirst,
      _guizhiSecond.replaceAll('（AI归纳）', ''),
    ]);
    expect(withoutAiAttribution.isUsable, isFalse);
    expect(
      withoutAiAttribution.failureCode,
      'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
    );

    final analyticAsClassic = fixture.decode(const [
      '桂枝汤为太阳中风解表剂，主治发热、汗出、恶风、脉缓。'
          '古籍原文：太阳中风，阳浮而阴弱；古籍原文以桂枝为君药体现方义（AI归纳）。',
      _guizhiSecond,
    ]);
    expect(analyticAsClassic.isUsable, isFalse);
    expect(
      analyticAsClassic.failureCode,
      'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
    );

    final modernAsClassic = fixture.decode([
      '桂枝汤为太阳中风解表剂，主治发热、汗出、恶风、脉缓。'
          '古籍原文指出芍药让静脉回流加速，讲稿观点同此。',
      _guizhiSecond,
    ]);
    expect(modernAsClassic.isUsable, isFalse);
    expect(
      modernAsClassic.failureCode,
      'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
    );
  });

  test(
    'related formulas may be cited only when attached; unattached '
    'formulas are rejected and differential gaps need UNKNOWN/MISSING',
    () async {
      final guizhi = await _workflowFor('桂枝汤');
      const relatedSecond =
          '桂枝三两壮心阳、发汗解肌，芍药三两敛阴和营，生姜三两温胃散寒，大枣十二枚补脾生津，'
          '炙甘草二两调和诸药；桂枝芍药等量相配、一散一收（AI归纳）。水七升微火煮取三升，温服一升；'
          '酒客、吐家及脉浮紧无汗者不可与。相关方剂麻黄汤[鉴别]组成为麻黄、桂枝、杏仁、炙甘草，'
          '主治太阳伤寒（App条目）。讲稿观点：无汗用麻黄，有汗用桂枝。';
      _expectSegmentsWithinSchema(const [_guizhiFirst, relatedSecond]);
      final accepted = guizhi.decode(const [_guizhiFirst, relatedSecond]);
      expect(accepted.isUsable, isTrue, reason: accepted.failureCode);

      final fabricatedRelatedDose = guizhi.decode(const [
        _guizhiFirst,
        '相关方剂麻黄汤中麻黄九两。$_guizhiSecond',
      ]);
      expect(fabricatedRelatedDose.isUsable, isFalse);
      expect(
        fabricatedRelatedDose.failureCode,
        'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
      );

      final unattachedModification = guizhi.decode(const [
        '相关方剂桂枝加葛根汤[加减]组成含葛根，主治太阳病项背强几几。'
            '讲稿观点：其余加减未载（UNKNOWN）。',
      ], userText: '桂枝汤有哪些加减方？');
      expect(unattachedModification.isUsable, isFalse);
      expect(
        unattachedModification.failureCode,
        'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
      );

      // 猪肤汤 has no attached related formula evidence.
      expect(FormulaRelatedContextService.relatedForName('猪肤汤'), isEmpty);
      final zhufu = await _workflowFor('猪肤汤');
      const boundary = '当前条目未提供该方组成与证候资料，无法给出鉴别依据（UNKNOWN/MISSING）。';
      final gapAccepted = zhufu.decode(const [
        boundary,
      ], userText: '猪肤汤和桂枝汤怎么鉴别？');
      expect(gapAccepted.isUsable, isTrue, reason: gapAccepted.failureCode);

      final invented = zhufu.decode(const [
        '桂枝汤主治太阳中风，发热汗出恶风脉缓，故与猪肤汤不同。',
      ], userText: '猪肤汤和桂枝汤怎么鉴别？');
      expect(invented.isUsable, isFalse);
      expect(
        invented.failureCode,
        'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
      );

      final vague = zhufu.decode(const [
        '两方各有特点，临证可据证选用。',
      ], userText: '猪肤汤和桂枝汤怎么鉴别？');
      expect(vague.isUsable, isFalse);
      expect(
        vague.failureCode,
        'REASONING_RESPONSE_FORMULA_INTERPRETATION_INCOMPLETE',
      );
    },
  );

  test('concise answers written exactly in the checklist short-label order '
      'pass for all three retest formulas', () async {
    final cases = <String, List<String>>{
      '桂枝汤': const [_conciseGuizhiFirst, _conciseGuizhiSecond],
      '麻黄附子细辛汤': const [_conciseMahuangFirst, _conciseMahuangSecond],
      '小柴胡汤': const [_conciseXiaochaihuFirst, _conciseXiaochaihuSecond],
    };
    for (final entry in cases.entries) {
      final fixture = await _workflowFor(entry.key);
      _expectSegmentsWithinSchema(entry.value);
      // Checklist literal wording: second segment carries 剂量比例 and 配伍.
      expect(entry.value.last, contains('剂量比例'));
      expect(entry.value.last, contains('配伍'));
      final result = fixture.decode(entry.value);
      expect(
        result.isUsable,
        isTrue,
        reason: '${entry.key}: ${result.failureCode}',
      );
    }
  });

  test(
    'reasonable attribution label variants are not falsely rejected',
    () async {
      final fixture = await _workflowFor('桂枝汤');
      final variantWithNote = fixture.decode([
        _conciseGuizhiFirst,
        _conciseGuizhiSecond
            .replaceAll('（AI归纳）', 'AI分析')
            .replaceAll('讲稿观点：', '讲稿观点（非古籍原文）：'),
      ]);
      expect(
        variantWithNote.isUsable,
        isTrue,
        reason: variantWithNote.failureCode,
      );

      final variantWithArchiveLabel = fixture.decode([
        _conciseGuizhiFirst,
        _conciseGuizhiSecond
            .replaceAll('（AI归纳）', '（归纳）')
            .replaceAll('讲稿观点：', '讲稿整理观点：'),
      ]);
      expect(
        variantWithArchiveLabel.isUsable,
        isTrue,
        reason: variantWithArchiveLabel.failureCode,
      );

      final variantWithNiShi = fixture.decode([
        _conciseGuizhiFirst,
        _conciseGuizhiSecond
            .replaceAll('（AI归纳）', 'AI归纳')
            .replaceAll('讲稿观点：', '倪师观点：'),
      ]);
      expect(
        variantWithNiShi.isUsable,
        isTrue,
        reason: variantWithNiShi.failureCode,
      );
    },
  );

  test(
    'formula gate failures log content-free sub-reasons for device diagnosis',
    () async {
      final logs = <String>[];
      final originalDebugPrint = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {
        if (message != null) logs.add(message);
      };
      try {
        final guizhi = await _workflowFor('桂枝汤');
        // No compatibility/relationship wording at all -> relationship_missing.
        const relationshipMissingSecond =
            '桂枝三两壮心阳、发汗解肌，芍药三两敛阴和营，生姜三两温胃散寒，大枣十二枚补脾生津，'
            '炙甘草二两调和诸药。水七升微火煮取三升，温服一升。酒客、吐家及脉浮紧无汗者不可与。'
            '讲稿观点：白芍助静脉回流。';
        final relationshipMissing = guizhi.decode(const [
          _conciseGuizhiFirst,
          relationshipMissingSecond,
        ]);
        expect(relationshipMissing.isUsable, isFalse);
        expect(
          relationshipMissing.failureCode,
          'REASONING_RESPONSE_FORMULA_INTERPRETATION_SHALLOW',
        );
        expect(
          logs.any(
            (line) =>
                line.contains('gate=depth') &&
                line.contains('sub=relationship_missing'),
          ),
          isTrue,
          reason: logs.join('\n'),
        );

        // Compatibility wording present but no ratio wording -> ratio_missing.
        final ratioMissing = guizhi.decode([
          _conciseGuizhiFirst,
          _conciseGuizhiSecond.replaceAll('剂量比例：桂枝芍药等量', '桂枝芍药相配'),
        ]);
        expect(ratioMissing.isUsable, isFalse);
        expect(
          logs.any(
            (line) =>
                line.contains('gate=depth') &&
                line.contains('sub=ratio_missing'),
          ),
          isTrue,
          reason: logs.join('\n'),
        );

        final lectureMissing = guizhi.decode([
          _conciseGuizhiFirst,
          _conciseGuizhiSecond.replaceAll('讲稿观点：五味药调和营卫（非古籍原文）。', ''),
        ]);
        expect(lectureMissing.isUsable, isFalse);
        expect(
          logs.any(
            (line) =>
                line.contains('gate=source_attribution') &&
                line.contains('sub=lecture_attribution_missing'),
          ),
          isTrue,
          reason: logs.join('\n'),
        );

        final aiMissing = guizhi.decode([
          _conciseGuizhiFirst,
          _conciseGuizhiSecond.replaceAll('（AI归纳）', ''),
        ]);
        expect(aiMissing.isUsable, isFalse);
        expect(
          logs.any(
            (line) =>
                line.contains('gate=source_attribution') &&
                line.contains('sub=ai_synthesis_missing'),
          ),
          isTrue,
          reason: logs.join('\n'),
        );

        final xiaochaihu = await _workflowFor('小柴胡汤');
        final coverage = xiaochaihu.decode([
          _conciseXiaochaihuFirst,
          _conciseXiaochaihuSecond.replaceAll('人参三两益气扶正，', ''),
        ]);
        expect(coverage.isUsable, isFalse);
        expect(
          logs.any(
            (line) =>
                line.contains('gate=coverage') &&
                line.contains('sub=coverage_missing:component_name'),
          ),
          isTrue,
          reason: logs.join('\n'),
        );

        final mahuangNoClause = await _workflowFor(
          '麻黄附子细辛汤',
          relatedClauses: const [],
        );
        final missingClassic = mahuangNoClause.decode(const [
          _mahuangFirst,
          _mahuangSecond,
        ]);
        expect(missingClassic.isUsable, isFalse);
        expect(
          logs.any(
            (line) =>
                line.contains('gate=depth') &&
                line.contains('sub=classic_missing_disclosure'),
          ),
          isTrue,
          reason: logs.join('\n'),
        );

        final fabricatedDose = guizhi.decode([
          _conciseGuizhiFirst,
          '相关方剂麻黄汤中麻黄九两。$_conciseGuizhiSecond',
        ]);
        expect(fabricatedDose.isUsable, isFalse);
        expect(
          logs.any(
            (line) =>
                line.contains('gate=quantity') &&
                line.contains('sub=fabricated_quantity'),
          ),
          isTrue,
          reason: logs.join('\n'),
        );

        final zhufu = await _workflowFor('猪肤汤');
        final invented = zhufu.decode(const [
          '桂枝汤主治太阳中风，发热汗出恶风脉缓，故与猪肤汤不同。',
        ], userText: '猪肤汤和桂枝汤怎么鉴别？');
        expect(invented.isUsable, isFalse);
        expect(
          logs.any(
            (line) =>
                line.contains('gate=formula_name') &&
                line.contains('sub=unsupported_formula_name'),
          ),
          isTrue,
          reason: logs.join('\n'),
        );

        // The probe and failure lines carry only stable codes/booleans/lengths,
        // never answer or user text.
        expect(
          logs.any(
            (line) =>
                line.startsWith('[FormulaGate] gate=probe') &&
                line.contains('segLengths=') &&
                line.contains('lecturePresent='),
          ),
          isTrue,
          reason: logs.join('\n'),
        );
        for (final line in logs) {
          expect(line, startsWith('[FormulaGate] '));
          expect(line, isNot(contains('太阳中风')));
          expect(line, isNot(contains('五味药')));
          expect(line, isNot(contains('猪肤汤和')));
        }
      } finally {
        debugPrint = originalDebugPrint;
      }
    },
  );

  test('all 314 formula contexts including 桂枝汤/麻黄附子细辛汤/小柴胡汤 stay '
      'within the 1000-character device budget', () async {
    for (final name in const ['桂枝汤', '麻黄附子细辛汤', '小柴胡汤']) {
      final fixture = await _workflowFor(name);
      expect(
        fixture.modelContext.length,
        lessThanOrEqualTo(1000),
        reason: '$name context length=${fixture.modelContext.length}',
      );
      expect(fixture.modelContext, contains('【本轮必达要点】'));
      expect(fixture.modelContext, contains('讲稿观点：MISSING'));
    }
    final all = FormulaRepository.getAll();
    expect(all.length, 314);
    var maxLength = 0;
    var maxName = '';
    for (final formula in all) {
      final ref = AiContextResolver.buildFormulaContextRef(formula);
      final resolution = await AiContextResolver.resolveKnowledgeReference(
        ref: ref,
      );
      expect(resolution.isResolved, isTrue, reason: formula.name);
      final context =
          ReasoningKnowledgeAnswerAdapter.createContextualEntryContext(
            entry: resolution.value!,
            evidenceId: 'budget-${formula.id}',
          );
      final length = context.modelContextText.length;
      if (length > maxLength) {
        maxLength = length;
        maxName = formula.name;
      }
      expect(
        length,
        lessThanOrEqualTo(1000),
        reason: '${formula.name} context length=$length',
      );
    }
    expect(maxLength, lessThanOrEqualTo(1000), reason: 'max=$maxName');
  });

  test('r25 桂枝汤: real evidence keeps 调和营卫 relationship wording inside '
      'the depth contract while a bare role list still fails closed', () async {
    final fixture = await _workflowFor('桂枝汤');
    final modelContext = fixture.modelContext;
    // The complete real evidence path reaches the model (986/1000 chars in
    // r24-int3 device trace contextChars=1221 includes this 986-char body).
    for (final expected in const [
      '方名：桂枝汤（太阳/解表剂）',
      '桂枝（三两；壮心阳，发汗解肌）',
      '芍药（三两；敛阴和营）',
      '生姜（三两；温胃散寒）',
      '大枣（十二枚；补脾生津）',
      '炙甘草（二两；调和诸药）',
      '讲稿整理观点（非古籍原文）：桂枝壮心阳，白芍让静脉回流加速，生姜刺激肠胃，大枣补津液，炙甘草解百毒。五味药调和营卫，为群方之魁。',
      '古籍原文（经典原文）（伤寒论·一二）',
      '相关方剂（App条目）：',
      '- 栝蒌桂枝汤[加减]',
      '- 麻黄汤[鉴别]',
      '【本轮必达要点】',
    ]) {
      expect(modelContext, contains(expected), reason: expected);
    }
    expect(modelContext.length, lessThanOrEqualTo(1000));
    expect(
      FormulaRelatedContextService.relatedForName('桂枝汤').length,
      2,
      reason: 'r24 probe relatedCount=2 must be real attached evidence',
    );

    const segFirst =
        '桂枝汤为太阳中风解表剂，主治发热、汗出、恶风、脉缓。古籍原文（伤寒论·一二）：'
        '太阳中风，阳浮而阴弱，阳浮者热自发，阴弱者汗自出，啬啬恶寒，淅淅恶风，'
        '翕翕发热，鼻鸣，干呕者，桂枝汤主之。煎服法：水七升，微火煮取三升，去滓，'
        '温服一升，啜热稀粥以助药力。禁忌：脉浮紧、发热、汗不出者及酒客、吐家不可与。';
    // Same provenance shape as the r24-int3 probe: lectureMarker=true,
    // aiSynthesis=false, aiAttribution=false, classicPresent=true,
    // relatedCount=2. Its relationship wording is the entry's own lecture
    // phrase "五味药调和营卫" instead of the literal "配伍".
    const segSecond =
        '桂枝三两壮心阳、发汗解肌，芍药三两敛阴和营，生姜三两温胃散寒，大枣十二枚补脾生津，'
        '炙甘草二两调和诸药。剂量比例：桂枝、芍药、生姜各三两。'
        '讲稿观点：五味药调和营卫，为群方之魁（非古籍原文）。'
        '相关方剂：栝蒌桂枝汤[加减]、麻黄汤[鉴别]。';

    final logs = <String>[];
    final originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) logs.add(message);
    };
    try {
      final accepted = fixture.decode(const [segFirst, segSecond]);
      expect(accepted.isUsable, isTrue, reason: accepted.failureCode);
      expect(
        logs.any(
          (line) =>
              line.startsWith('[FormulaGate] gate=probe') &&
              line.contains('aiSynthesis=false') &&
              line.contains('aiAttribution=false') &&
              line.contains('relation=true') &&
              line.contains('ratio=true'),
        ),
        isTrue,
        reason: logs.join('\n'),
      );
      expect(
        logs.any((line) => line.contains('gate=depth')),
        isFalse,
        reason: logs.join('\n'),
      );

      // Removing the only evidence-grounded relationship wording still fails
      // the depth gate: the gate was not lowered to accept a bare role list.
      final bareRoleList = fixture.decode([
        segFirst,
        segSecond.replaceAll(
          '讲稿观点：五味药调和营卫，为群方之魁（非古籍原文）。',
          '讲稿观点：桂枝壮心阳。',
        ),
      ]);
      expect(bareRoleList.isUsable, isFalse);
      expect(
        bareRoleList.failureCode,
        'REASONING_RESPONSE_FORMULA_INTERPRETATION_SHALLOW',
      );
      expect(
        logs.any(
          (line) =>
              line.contains('gate=depth') &&
              line.contains('sub=relationship_missing'),
        ),
        isTrue,
        reason: logs.join('\n'),
      );
    } finally {
      debugPrint = originalDebugPrint;
    }
  });

  test('r25 小柴胡汤: mixed original units reach the model intact and a '
      'blanket "两" unit claim is rejected while corrected wording passes',
      () async {
    final fixture = await _workflowFor('小柴胡汤');
    final modelContext = fixture.modelContext;
    for (final expected in const [
      '柴胡（半斤；和解少阳）',
      '黄芩（三两；清热）',
      '人参（三两；益气扶正）',
      '半夏（半升；降逆和胃）',
      '生姜（三两；和胃止呕）',
      '大枣（十二枚；补脾和营）',
      '炙甘草（三两；调和诸药）',
    ]) {
      expect(modelContext, contains(expected), reason: expected);
    }
    expect(modelContext.length, lessThanOrEqualTo(1000));
    final formula = FormulaRepository.getByName('小柴胡汤')!;
    expect(
      formula.components.map((component) => '${component.name}:${component.dosage}'),
      containsAll(<String>[
        '柴胡:半斤',
        '黄芩:三两',
        '人参:三两',
        '半夏:半升',
        '生姜:三两',
        '大枣:十二枚',
        '炙甘草:三两',
      ]),
    );

    // Exact r24-int3 FINALIZED answer (DB msg 595): the first segment and the
    // per-herb list carry the right units, but the ratio summary claims every
    // listed herb uses 两 while 半夏 is 半升 (大枣 is 十二枚).
    const r24First =
        '小柴胡汤定位为少阳和解剂，主治少阳病，证候包括口苦、咽干、目眩、往来寒热、胸胁苦满、'
        '默默不欲饮食、心烦喜呕，但见一证便是，不必悉具。古籍原文（伤寒论·九六）记载：'
        '「伤寒」五六日，「中风」，往来寒热，胸胁苦满，嘿嘿不欲饮食，心烦喜呕。'
        '煎服法为水一斗二升，煮取六升，'
        '去滓，再煎取三升，温服一升，日三服。禁忌包括阳明里实者不可单用，阴虚者慎用柴胡劫肝阴。';
    const r24SecondWrongUnit =
        '逐味药物角色及配伍：柴胡（半斤）和解少阳，黄芩（三两）清热，人参（三两）益气扶正，'
        '半夏（半升）降逆和胃，生姜（三两）和胃止呕，大枣（十二枚）补脾和营，炙甘草（三两）调和诸药。'
        '剂量比例上，柴胡、黄芩、人参、半夏、生姜、炙甘草的用量均以“两”为单位，剂量比例结构清晰。'
        '配伍逻辑上，方义属AI归纳为“和解少阳”，讲稿观点（非古籍原文）指出“柴胡和解少阳，黄芩清热，'
        '半夏生姜降逆止呕，人参甘草大枣补中扶正”。';
    final logs = <String>[];
    final originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) logs.add(message);
    };
    try {
      final rejected = fixture.decode(const [r24First, r24SecondWrongUnit]);
      expect(rejected.isUsable, isFalse);
      expect(
        rejected.failureCode,
        'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
      );
      expect(
        logs.any(
          (line) =>
              line.contains('gate=quantity') &&
              line.contains('sub=unsupported_unit_claim'),
        ),
        isTrue,
        reason: logs.join('\n'),
      );

      // Corrected per-unit wording from the same evidence: 柴胡 half-jin, the
      // 两 group is only the herbs that really are 三两, 半夏 半升, 大枣 十二枚.
      const correctedSecond =
          '逐味药物角色及配伍：柴胡（半斤）和解少阳，黄芩（三两）清热，人参（三两）益气扶正，'
          '半夏（半升）降逆和胃，生姜（三两）和胃止呕，大枣（十二枚）补脾和营，炙甘草（三两）调和诸药。'
          '剂量比例上，柴胡半斤为主，黄芩、人参、生姜、炙甘草各三两，半夏半升，大枣十二枚。'
          '配伍逻辑上，方义属AI归纳为“和解少阳”，讲稿观点（非古籍原文）指出“柴胡和解少阳，黄芩清热，'
          '半夏生姜降逆止呕，人参甘草大枣补中扶正”。';
      final accepted = fixture.decode(const [r24First, correctedSecond]);
      expect(accepted.isUsable, isTrue, reason: accepted.failureCode);
      expect(accepted.answerText, contains('半夏半升'));
      expect(accepted.answerText, contains('大枣十二枚'));

      // A compliant exclusion wording must not be false-killed: the herbs
      // excluded before 其余 are not bound to the claimed unit, and the four
      // remaining herbs really are all 两.
      final exclusionSecond = correctedSecond.replaceAll(
        '剂量比例上，柴胡半斤为主，黄芩、人参、生姜、炙甘草各三两，半夏半升，大枣十二枚。',
        '柴胡半斤、半夏半升、大枣十二枚单列；除柴胡、半夏、大枣外，其余四味均以“两”为单位。',
      );
      final exclusionAccepted = fixture.decode([
        r24First,
        exclusionSecond,
      ]);
      expect(
        exclusionAccepted.isUsable,
        isTrue,
        reason: exclusionAccepted.failureCode,
      );

      // A partial exclusion that still sweeps 柴胡 (半斤) into the "两" group
      // contradicts the entry and remains rejected.
      final partialExclusionSecond = correctedSecond.replaceAll(
        '剂量比例上，柴胡半斤为主，黄芩、人参、生姜、炙甘草各三两，半夏半升，大枣十二枚。',
        '半夏半升、大枣十二枚，其余各药均以两为单位。',
      );
      final partialExclusion = fixture.decode([
        r24First,
        partialExclusionSecond,
      ]);
      expect(partialExclusion.isUsable, isFalse);
      expect(
        partialExclusion.failureCode,
        'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
      );
    } finally {
      debugPrint = originalDebugPrint;
    }
  });

  test('r25 麻黄附子细辛汤 r24 FINALIZED answer still passes the widened '
      'dose-claim and relationship checks', () async {
    final fixture = await _workflowFor('麻黄附子细辛汤');
    const r24First =
        '麻黄附子细辛汤定位为少阴/解表剂，主治少阴病始得之反发热脉沉者。古籍原文记载为'
        '《伤寒论·三〇一》：「少阴病」始得之，反发热，脉沉者，麻黄细辛「附子汤」主之。'
        '煎服法为水一斗，先煮麻黄减二升，去上沫，内诸药，煮取三升，去滓，温服一升，日三服。'
        '禁忌在于少阴病久、阳气已衰者不可发汗。';
    const r24Second =
        '逐味药角色为：麻黄（二两；发汗解表）、炮附子（一枚；温经助阳）、细辛（二两；温经散寒，化饮）。'
        '剂量比例上，麻黄与细辛均为二两，炮附子为一枚，体现了表里双解的配伍逻辑。'
        'AI归纳认为，麻黄解表寒，附子温里阳，细辛温经化饮，三药合力。'
        '讲稿观点指出少阴本不当发热，今反发热即为太少两感。'
        '相关方剂可参考麻黄附子甘草汤[加减]，其加减依据为少阴病得之二三日，麻黄附子甘草汤微发汗。';
    final result = fixture.decode(const [r24First, r24Second]);
    expect(result.isUsable, isTrue, reason: result.failureCode);
    expect(result.answerText, contains('麻黄（二两'));
    expect(result.answerText, contains('炮附子（一枚'));
  });

  test('r26 麻黄附子细辛汤: lecture-verbatim 合力/表里双解 quoted under '
      '讲稿观点 passes without an extra AI 归纳 label, while model-added '
      'analysis still requires one', () async {
    final fixture = await _workflowFor('麻黄附子细辛汤');
    // r25 final device probes for this formula (3/3): segCount=2,
    // lectureMarker=true, aiSynthesis=true, aiAttribution=false,
    // relation=true, ratio=true -> gate=source_attribution
    // sub=ai_synthesis_missing. The entry's own lecture ends with
    // "三药合力，表里双解", both of which were in `_aiSynthesisMarkers`.
    const first =
        '麻黄附子细辛汤为少阴/解表剂，主治少阴病始得之、反发热、脉沉者。古籍原文（伤寒论·三〇一）：'
        '「少阴病」始得之，反发热，脉沉者，麻黄细辛「附子汤」主之。煎服法：水一斗，先煮麻黄减二升，'
        '去上沫，内诸药，煮取三升，去滓，温服一升，日三服。禁忌：少阴病久、阳气已衰者不可发汗。';
    const lectureQuoteSecond =
        '麻黄（二两；发汗解表）、炮附子（一枚；温经助阳）、细辛（二两；温经散寒，化饮）。'
        '剂量比例：麻黄与细辛等量，炮附子一枚。'
        '讲稿观点：少阴本不当发热，今反发热即为太少两感；三药合力，表里双解（非古籍原文）。';
    _expectSegmentsWithinSchema(const [first, lectureQuoteSecond]);
    final logs = <String>[];
    final originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) logs.add(message);
    };
    try {
      final accepted = fixture.decode(const [first, lectureQuoteSecond]);
      expect(accepted.isUsable, isTrue, reason: accepted.failureCode);
      expect(
        logs.any(
          (line) =>
              line.startsWith('[FormulaGate] gate=probe') &&
              line.contains('lectureMarker=true') &&
              line.contains('aiSynthesis=false') &&
              line.contains('aiLectureQuote=true') &&
              line.contains('aiAttribution=false') &&
              line.contains('relation=true') &&
              line.contains('ratio=true'),
        ),
        isTrue,
        reason: logs.join('\n'),
      );

      // Same lecture wording with no 讲稿 label still fails closed; the
      // related-formula mention satisfies the reuse gate so the explicit
      // lecture-attribution gate is the one that rejects.
      final unattributedSecond = lectureQuoteSecond.replaceAll(
        '讲稿观点：少阴本不当发热，今反发热即为太少两感；三药合力，表里双解（非古籍原文）。',
        '少阴本不当发热，今反发热即为太少两感；三药合力，表里双解。相关方剂：麻黄附子甘草汤[加减]。',
      );
      final unattributed = fixture.decode([first, unattributedSecond]);
      expect(unattributed.isUsable, isFalse);
      expect(
        unattributed.failureCode,
        'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
      );
      expect(
        logs.any(
          (line) =>
              line.contains('gate=source_attribution') &&
              line.contains('sub=lecture_attribution_missing'),
        ),
        isTrue,
        reason: logs.join('\n'),
      );

      // Model-added compatibility wording that the lecture never supplies
      // (配伍/相配/共奏) still requires AI 归纳 even with 讲稿 attribution.
      final addedAnalysisSecond = lectureQuoteSecond.replaceAll(
        '讲稿观点：少阴本不当发热，今反发热即为太少两感；三药合力，表里双解（非古籍原文）。',
        '配伍：麻黄与细辛相配，共奏温经散寒之功。'
        '讲稿观点：少阴本不当发热，今反发热即为太少两感（非古籍原文）。',
      );
      final addedAnalysis = fixture.decode([first, addedAnalysisSecond]);
      expect(addedAnalysis.isUsable, isFalse);
      expect(
        addedAnalysis.failureCode,
        'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
      );
      expect(
        logs.any(
          (line) =>
              line.contains('gate=source_attribution') &&
              line.contains('sub=ai_synthesis_missing'),
        ),
        isTrue,
        reason: logs.join('\n'),
      );

      // Labelling that model-added analysis as AI 归纳 passes.
      final labeledSecond = addedAnalysisSecond.replaceAll(
        '配伍：麻黄与细辛相配，共奏温经散寒之功。',
        '配伍（AI归纳）：麻黄与细辛相配，共奏温经散寒之功。',
      );
      final labeled = fixture.decode([first, labeledSecond]);
      expect(labeled.isUsable, isTrue, reason: labeled.failureCode);
    } finally {
      debugPrint = originalDebugPrint;
    }
  });

  test('r26 小柴胡汤: mandatory provenance labels precede the optional related '
      'formula summary, and r25 device failure patterns stay fail-closed', () async {
    final fixture = await _workflowFor('小柴胡汤');
    final modelContext = fixture.modelContext;
    expect(modelContext.length, lessThanOrEqualTo(1000));
    // r25 final device: segment 2 hit 199/200 while the lecture label was
    // still unwritten because related formulas were listed before it.
    final lectureLabelAt = modelContext.indexOf('必标「讲稿观点（非古籍原文）」');
    final relatedAt = modelContext.indexOf('余量内引已列方剂');
    expect(lectureLabelAt, greaterThan(0));
    expect(relatedAt, greaterThan(lectureLabelAt));
    expect(modelContext, contains('「剂量比例」按原单位逐味说明'));

    // r25 segment 1 (151 chars) shape: positioning, indication, classic
    // quote, preparation and contraindications.
    const first =
        '小柴胡汤定位为少阳和解剂，主治少阳病，证候包括口苦、咽干、目眩、往来寒热、胸胁苦满、'
        '默默不欲饮食、心烦喜呕，但见一证便是，不必悉具。古籍原文（伤寒论·九六）记载：'
        '「伤寒」五六日，「中风」，往来寒热，胸胁苦满，嘿嘿不欲饮食，心烦喜呕。'
        '煎服法为水一斗二升，煮取六升，去滓，再煎取三升，温服一升，日三服。'
        '禁忌包括阳明里实者不可单用，阴虚者慎用柴胡劫肝阴。';
    // Reordered checklist allows the 200-char segment to carry per-unit ratio,
    // labelled compatibility analysis and the mandatory 讲稿观点 label; the
    // optional related-formula summary is omitted when it does not fit.
    const compliantSecond =
        '柴胡（半斤）和解少阳，黄芩（三两）清热，人参（三两）益气扶正，半夏（半升）降逆和胃，'
        '生姜（三两）和胃止呕，大枣（十二枚）补脾和营，炙甘草（三两）调和诸药。'
        '剂量比例：柴胡半斤为主，黄芩、人参、生姜、炙甘草各三两，半夏半升，大枣十二枚。'
        '配伍：柴胡为主，黄芩相配（AI归纳）。'
        '讲稿观点：柴胡和解少阳，黄芩清热，半夏生姜降逆止呕，人参甘草大枣补中扶正（非古籍原文）。';
    _expectSegmentsWithinSchema(const [first, compliantSecond]);
    final logs = <String>[];
    final originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) logs.add(message);
    };
    try {
      final accepted = fixture.decode(const [first, compliantSecond]);
      expect(accepted.isUsable, isTrue, reason: accepted.failureCode);
      expect(
        logs.any(
          (line) =>
              line.startsWith('[FormulaGate] gate=probe') &&
              line.contains('segCount=2') &&
              line.contains('lectureMarker=true') &&
              line.contains('aiSynthesis=true') &&
              line.contains('aiAttribution=true') &&
              line.contains('relation=true') &&
              line.contains('ratio=true'),
        ),
        isTrue,
        reason: logs.join('\n'),
      );

      // r25 final req f6decf8d pattern: two segments, related formulas
      // mentioned (so the reuse gate passes), 配伍 without AI 归纳, no 讲稿
      // label -> explicit lecture attribution still rejected.
      const missingLectureSecond =
          '柴胡（半斤）和解少阳，黄芩（三两）清热，人参（三两）益气扶正，半夏（半升）降逆和胃，'
          '生姜（三两）和胃止呕，大枣（十二枚）补脾和营，炙甘草（三两）调和诸药。'
          '剂量比例：柴胡半斤为主，黄芩、人参、生姜、炙甘草各三两，半夏半升，大枣十二枚。'
          '配伍：柴胡为主，黄芩相配。相关方剂：柴胡加芒硝汤[加减]、大柴胡汤[鉴别]。';
      _expectSegmentsWithinSchema(const [first, missingLectureSecond]);
      final missingLecture = fixture.decode([
        first,
        missingLectureSecond,
      ]);
      expect(missingLecture.isUsable, isFalse);
      expect(
        missingLecture.failureCode,
        'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
      );
      expect(
        logs.any(
          (line) =>
              line.contains('gate=source_attribution') &&
              line.contains('sub=lecture_attribution_missing'),
        ),
        isTrue,
        reason: logs.join('\n'),
      );

      // r25 final req 07ee2bb6 pattern: one 200-char segment that recycles
      // lecture-only wording (降逆止呕/补中扶正/和合之性) with no attribution,
      // no relation and no ratio wording -> rejected.
      const singleSegment =
          '小柴胡汤主治少阳病，证候为口苦、咽干、目眩、往来寒热、胸胁苦满、心烦喜呕。'
          '柴胡半斤，黄芩三两，人参三两，半夏半升，生姜三两，大枣十二枚，炙甘草三两；'
          '柴胡和解少阳，黄芩清热，半夏、生姜降逆止呕，人参、甘草、大枣补中扶正，'
          '和解剂去滓再煎取其和合之性。'
          '少阳病见口苦、咽干、目眩，往来寒热，胸胁苦满，默默不欲饮食，心烦喜呕者，'
          '但见一证便是，不必悉具；本方为少阳和解代表方；煎服法为水一斗二升，煮取六升，去滓。';
      expect(singleSegment.length, 200);
      final single = fixture.decode(const [singleSegment]);
      expect(single.isUsable, isFalse);
      expect(
        single.failureCode,
        'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
      );
      expect(
        logs.any(
          (line) =>
              line.contains('gate=attribution') &&
              line.contains('sub=lecture_reuse_unattributed'),
        ),
        isTrue,
        reason: logs.join('\n'),
      );
      expect(
        logs.any(
          (line) =>
              line.startsWith('[FormulaGate] gate=probe') &&
              line.contains('segCount=1') &&
              line.contains('lectureMarker=false') &&
              line.contains('aiSynthesis=false') &&
              line.contains('aiAttribution=false') &&
              line.contains('relation=false') &&
              line.contains('ratio=false'),
        ),
        isTrue,
        reason: logs.join('\n'),
      );

      // r25 final req aee4c129 pattern: the model's real blanket "两" unit
      // claim is still rejected by the quantity gate.
      final wrongUnitSecond = compliantSecond.replaceAll(
        '剂量比例：柴胡半斤为主，黄芩、人参、生姜、炙甘草各三两，半夏半升，大枣十二枚。',
        '剂量比例上，柴胡、黄芩、人参、半夏、生姜、炙甘草的用量均以“两”为单位，剂量比例结构清晰。',
      );
      _expectSegmentsWithinSchema([first, wrongUnitSecond]);
      final wrongUnit = fixture.decode([first, wrongUnitSecond]);
      expect(wrongUnit.isUsable, isFalse);
      expect(
        wrongUnit.failureCode,
        'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
      );
      expect(
        logs.any(
          (line) =>
              line.contains('gate=quantity') &&
              line.contains('sub=unsupported_unit_claim'),
        ),
        isTrue,
        reason: logs.join('\n'),
      );
    } finally {
      debugPrint = originalDebugPrint;
    }
  });

  test('r26 桂枝汤: r25 FINALIZED device answer still passes the unchanged '
      'attribution, relation and ratio gates', () async {
    final fixture = await _workflowFor('桂枝汤');
    // r25 final device req 5a03b9f6 FINALIZED reply (DB msg 663): lecture
    // attribution and 调和营卫 satisfy relation without any AI 归纳 label.
    const first =
        '桂枝汤定位为太阳解表剂，主治太阳中风，证候为发热、汗出、恶风、脉缓等。'
        '古籍原文指出，此方主治“太阳中风”阳浮而阴弱，汗自出，啬啬恶寒，淅淅恶风，'
        '翕翕发热，鼻鸣干呕者。煎服法为水七升微火煮取三升，去滓温服一升，'
        '并可啜热稀粥一升余以助药力，禁忌包括脉浮紧、发热汗不出者、酒客及吐家。';
    const second =
        '桂枝（三两）壮心阳，芍药（三两）敛阴和营，生姜（三两）温胃散寒，大枣（十二枚）补脾生津，'
        '炙甘草（二两）调和诸药。讲稿观点认为五味药调和营卫，桂枝壮心阳，白芍让静脉回流加速。'
        '剂量比例上，桂枝、芍药、生姜的用量相等，大枣和炙甘草用量相对较少。'
        '相关方剂包括栝蒌桂枝汤（加减）和麻黄汤（鉴别）。';
    _expectSegmentsWithinSchema(const [first, second]);
    final logs = <String>[];
    final originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) logs.add(message);
    };
    try {
      final result = fixture.decode(const [first, second]);
      expect(result.isUsable, isTrue, reason: result.failureCode);
      expect(
        logs.any(
          (line) =>
              line.startsWith('[FormulaGate] gate=probe') &&
              line.contains('lectureMarker=true') &&
              line.contains('aiSynthesis=false') &&
              line.contains('aiAttribution=false') &&
              line.contains('relation=true') &&
              line.contains('ratio=true'),
        ),
        isTrue,
        reason: logs.join('\n'),
      );
    } finally {
      debugPrint = originalDebugPrint;
    }
  });
}
