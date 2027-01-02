import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/data/formula_repository.dart';
import 'package:nihaisha_app/data/herb_repository.dart';
import 'package:nihaisha_app/data/acupuncture_repository.dart';
import 'package:nihaisha_app/data/acupoint_repository.dart';
import 'package:nihaisha_app/data/neijing_entries.dart';
import 'package:nihaisha_app/models/ai_evidence.dart';
import 'package:nihaisha_app/models/evidence_ranking_decision.dart';
import 'package:nihaisha_app/services/assistant_knowledge_context.dart';
import 'package:nihaisha_app/services/ai_hybrid_evidence_ranking_policy.dart';
import 'package:nihaisha_app/services/ai_cloud_reranker_app_integration.dart';
import 'package:nihaisha_app/services/classic_search_service.dart';

CandidateEvidenceBatch _vectorEmbeddingBatch(
  String query, {
  CandidateEvidenceBatchStatus status = CandidateEvidenceBatchStatus.retrieved,
  List<String> diagnostics = const ['AI_EMBEDDING_CANDIDATE_ORDER_PRESERVED'],
  List<CandidateEvidence>? candidates,
}) {
  final values = candidates ??
      (status == CandidateEvidenceBatchStatus.retrieved
          ? const [
              CandidateEvidence(
                evidenceId: 'embedding:herb:chaihu:chunk-1',
                sourceId: 'herb:柴胡',
                origin: CandidateEvidenceOrigin.appData,
                materialKind: 'herb',
                title: '柴胡',
                excerpt: '向量索引保留的柴胡本草条目摘录。',
                queryId: 'embedding-query',
                retrievalMethod: 'AI_EMBEDDING_VECTOR',
                matchBasis: 'EMBEDDING_SIMILARITY',
                completeness: CandidateEvidenceCompleteness.complete,
                sourceKey: 'herb',
                sourceLabel: 'App本草库',
                localBacklink: 'assets/data/herbs.json#name=柴胡',
                hasLocalBacklink: true,
                chunkId: 'herb:chaihu:chunk-1',
                sourceVersion: 'source-version-1',
                verificationStatus: 'UNKNOWN',
              ),
            ]
          : const <CandidateEvidence>[]);
  return CandidateEvidenceBatch(
    requestId: 'embedding-request-1',
    originalQuery: query,
    derivedQueries: [
      DerivedEvidenceQuery(
        queryId: 'embedding-query',
        query: query,
        reasons: const ['CURRENT_USER_TEXT'],
      ),
    ],
    status: status,
    candidates: values,
    diagnostics: diagnostics,
  );
}

CandidateEvidence _neijingAssetCandidate({
  required String evidenceId,
  required String sourceId,
  required String title,
  required String chunkId,
  String excerpt = '向量索引保留的内经讲稿条目摘录。',
}) =>
    CandidateEvidence(
      evidenceId: evidenceId,
      sourceId: sourceId,
      origin: CandidateEvidenceOrigin.appData,
      materialKind: 'lecture',
      title: title,
      excerpt: excerpt,
      queryId: 'embedding-query',
      retrievalMethod: 'AI_EMBEDDING_VECTOR',
      matchBasis: 'EMBEDDING_SIMILARITY',
      completeness: CandidateEvidenceCompleteness.complete,
      sourceKey: 'neijing',
      sourceLabel: '内经讲稿',
      localBacklink: sourceId.substring('neijing:'.length),
      hasLocalBacklink: true,
      chunkId: chunkId,
      sourceVersion: 'source-version-1',
      verificationStatus: 'UNKNOWN',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await FormulaRepository.load();
    await HerbRepository.load();
    await AcupunctureRepository.load();
    await AcupointRepository.load();
  });

  test('精确药名查询返回带来源的本草条目', () {
    final context = AssistantKnowledgeContextBuilder.build('柴胡的传统功用是什么？');
    expect(context, contains('App本草库 assets/data/herbs.json'));
    expect(context, contains('药名：柴胡'));
  });

  test('方剂查询返回方剂库原始字段但不注入剂量', () {
    final context = AssistantKnowledgeContextBuilder.build('桂枝汤的组成和适用条文是什么？');
    expect(context, contains('App方剂库 assets/data/formulas.json'));
    expect(context, contains('方名：桂枝汤'));
    expect(context, isNot(contains('克')));
  });

  test('模型上下文每个资料块只保留一条边界提示', () {
    final modelContext = AssistantKnowledgeContextBuilder.toModelContextText(
      AssistantKnowledgeContextBuilder.build('桂枝汤的组成和适用条文是什么？'),
    );
    expect(modelContext, contains('以下为 App 本地知识库候选资料'));
    expect(modelContext, contains('未覆盖说明未知'));
    expect(modelContext, isNot(contains('以下是 App 本地知识库检索得到的资料摘录')));
    expect(modelContext, isNot(contains('不得补造资料未记载的事实')));
  });

  test('精确方剂查询不扩展到仅共享药味的其他方剂', () {
    final context = AssistantKnowledgeContextBuilder.build('桂枝汤的组成和适用条文是什么？');
    expect(context, contains('方名：桂枝汤'));
    expect(context, isNot(contains('方名：麻黄汤')));
  });

  test('单味药查询仍按方剂组成匹配相关方剂', () {
    // 白蜜在当前方剂库中只属于大半夏汤，避免断言被 maxFormulaEntries
    // 截断的高频药味查询必须返回任意指定的前几首方剂。
    final context = AssistantKnowledgeContextBuilder.build('白蜜');
    expect(context, contains('方名：大半夏汤'));
  });

  test('学习助手可检索并引用本草讲稿的本地来源', () async {
    final result = await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
      '丹砂',
      includeMedicalCases: false,
    );
    final source = result.sources.where(
      (item) =>
          item.sourceKind == 'lecture' &&
          item.sourceId.startsWith('bencao:assets/bencao_lecture/'),
    );
    expect(source, isNotEmpty);
    expect(source.first.localBacklink, startsWith('assets/bencao_lecture/'));
    expect(source.first.localBacklink, isNot('MISSING'));
  });

  test('无命中时返回空上下文，避免把无关数据塞进模型', () {
    expect(AssistantKnowledgeContextBuilder.build('今天的天气怎么样'), isEmpty);
  });

  test('确定性检索门禁只对中医信号或本地知识实体开启', () {
    expect(
      AssistantKnowledgeContextBuilder.shouldRetrieveForQuery('桂枝汤的组成有哪些？'),
      isTrue,
    );
    expect(
      AssistantKnowledgeContextBuilder.shouldRetrieveForQuery('经方度量衡换算'),
      isTrue,
    );
    expect(
      AssistantKnowledgeContextBuilder.shouldRetrieveForQuery('子午流注开穴结果'),
      isTrue,
    );
    expect(
      AssistantKnowledgeContextBuilder.shouldRetrieveForQuery('纳子法与纳甲法'),
      isTrue,
    );
    expect(
      AssistantKnowledgeContextBuilder.shouldRetrieveForQuery('谢谢'),
      isFalse,
    );
    expect(
      AssistantKnowledgeContextBuilder.shouldRetrieveForQuery('正官是什么'),
      isFalse,
    );
    expect(
      AssistantKnowledgeContextBuilder.shouldRetrieveForQuery('今天的天气怎么样'),
      isFalse,
    );
  });


  test('默认检索不加载医案，只有明确要求查看或比较医案才启用', () async {
    final defaultResult =
        await AssistantKnowledgeContextBuilder.buildWithSourcesAsync('桔梗汤');
    expect(
      defaultResult.sources.any((source) => source.sourceKind == 'medical_case'),
      isFalse,
    );

    expect(
      AssistantKnowledgeContextBuilder.shouldIncludeMedicalCases('桔梗汤'),
      isFalse,
    );
    expect(
      AssistantKnowledgeContextBuilder.shouldIncludeMedicalCases('介绍一下医案检索方法'),
      isFalse,
    );
    expect(
      AssistantKnowledgeContextBuilder.shouldIncludeMedicalCases('找几个桔梗汤相关医案来对照'),
      isTrue,
    );
    expect(
      AssistantKnowledgeContextBuilder.shouldIncludeMedicalCases('请举一个病例案例'),
      isTrue,
    );
  });

  test('方剂、本草和穴位的已知实体可独立提供意图路由信号', () {
    expect(AssistantKnowledgeContextBuilder.hasStructuredKnowledgeEntity('桔梗汤'), isTrue);
    expect(AssistantKnowledgeContextBuilder.hasStructuredKnowledgeEntity('桔梗'), isTrue);
    expect(AssistantKnowledgeContextBuilder.hasStructuredKnowledgeEntity('今晚天气'), isFalse);
  });

  test('检索状态具有稳定的大写契约标签', () {
    const expected = {
      AssistantKnowledgeRetrievalStatus.noResults: 'NO_RESULTS',
      AssistantKnowledgeRetrievalStatus.retrieved: 'RETRIEVED',
      AssistantKnowledgeRetrievalStatus.partial: 'PARTIAL',
      AssistantKnowledgeRetrievalStatus.failed: 'FAILED',
    };
    for (final entry in expected.entries) {
      expect(
        AssistantKnowledgeContextResult(
          text: '',
          status: entry.key,
        ).statusLabel,
        entry.value,
      );
    }
  });

  test('异步检索明确区分无命中与成功命中', () async {
    final empty = await AssistantKnowledgeContextBuilder.buildWithSourcesAsync('今天的天气怎么样');
    expect(empty.status, AssistantKnowledgeRetrievalStatus.noResults);
    expect(empty.sources, isEmpty);

    final found = await AssistantKnowledgeContextBuilder.buildWithSourcesAsync('柴胡');
    expect(
      found.status,
      isNot(AssistantKnowledgeRetrievalStatus.noResults),
    );
    expect(found.status, isNot(AssistantKnowledgeRetrievalStatus.failed));
    expect(found.sources, isNotEmpty);
  });

  test('上下文长度有硬上限', () {
    final context = AssistantKnowledgeContextBuilder.build('柴胡 桂枝汤');
    expect(
      context.length,
      lessThanOrEqualTo(AssistantKnowledgeContextBuilder.maxContextCharacters),
    );
  });

  test('穴位查询返回定位和操作字段并保留数据来源', () {
    final context = AssistantKnowledgeContextBuilder.build('足三里穴位定位');
    expect(context, contains('App穴位库 assets/data/acupoints.json'));
    expect(context, contains('穴名：足三里'));
  });

  test('针灸主诉查询返回针灸库的穴位处方记录', () {
    final context = AssistantKnowledgeContextBuilder.build('失眠的针灸治疗');
    expect(context, contains('App针灸处方库 assets/data/acupuncture.json'));
  });

  test('内经条目查询区分原文、出处和倪师解读', () {
    final context = AssistantKnowledgeContextBuilder.build('十二官相使');
    expect(context, contains('App内经结构化条目'));
    expect(context, contains('原文摘录：'));
    expect(context, contains('条目所载出处：'));
    expect(context, contains('倪师解读：'));
  });


  test('方剂与本草命中进入统一 CandidateEvidence 和 KEEP 决策', () async {
    final result = await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
      '查桂枝汤组成，并说明桂枝的本草资料',
    );

    expect(
      result.rankedEvidence.map((item) => item.sourceId),
      containsAll(['formula:guizhi_tang', 'herb:桂枝']),
    );
    expect(
      result.rankedEvidenceSet?.decisions.map((item) => item.reasonCode),
      containsAll([
        'LEGACY_FORMULA_ORDER_WITHIN_LIMIT',
        'LEGACY_HERB_ORDER_WITHIN_LIMIT',
      ]),
    );
    expect(result.knownEvidenceIds, isNotEmpty);
  });

  test('不依赖通用检索 cue 的内经条目也进入统一证据链', () async {
    final result = await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
      '十二官相使',
    );

    expect(result.text, contains('App内经结构化条目'));
    expect(
      result.rankedEvidence.any((item) => item.sourceId.startsWith('neijing:')),
      isTrue,
    );
    expect(
      result.rankedEvidenceSet?.decisions
          .map((item) => item.reasonCode)
          .where((code) => code == 'LEGACY_NEIJING_ORDER_WITHIN_LIMIT'),
      isNotEmpty,
    );
  });

  test('针灸处方与穴位资料以独立来源类型进入统一证据链', () async {
    final acupuncture = await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
      '失眠的针灸治疗',
    );
    final acupoint = await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
      '三阴交穴位定位',
    );

    expect(
      acupuncture.rankedEvidence
          .any((item) => item.sourceId.startsWith('acupuncture:')),
      isTrue,
    );
    expect(
      acupuncture.rankedEvidenceSet?.decisions
          .map((item) => item.reasonCode)
          .where((code) => code == 'LEGACY_ACUPUNCTURE_ORDER_WITHIN_LIMIT'),
      isNotEmpty,
    );
    expect(
      acupoint.rankedEvidence.any((item) => item.sourceId == 'acupoint:三阴交穴'),
      isTrue,
    );
    expect(
      acupoint.rankedEvidenceSet?.decisions
          .map((item) => item.reasonCode)
          .where((code) => code == 'LEGACY_ACUPOINT_ORDER_WITHIN_LIMIT'),
      isNotEmpty,
    );
  });

  test('异步检索可访问古籍原文库并保留书目来源', () async {
    final context = await AssistantKnowledgeContextBuilder.buildAsync('灵枢');
    expect(context, contains('App古籍库'));
    expect(context, contains('App古籍库 · 黄帝内经·灵枢'));
    expect(context, contains('assets/guji/lingshu.txt'));
  });

  test('问诊检索可引用医案库本地条目并保留来源回链', () async {
    final result = await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
      '医案 桂枝汤',
      includeMedicalCases: true,
    );
    final caseSources = result.sources
        .where((source) => source.sourceKind == 'medical_case')
        .toList(growable: false);

    expect(caseSources, isNotEmpty);
    expect(result.text, contains('[App医案库'));
    for (final source in caseSources) {
      expect(source.sourceId, startsWith('medical_case:'));
      expect(source.localBacklink, startsWith('medical_case:'));
    }
  });

  test('古籍章节来源标识可反查到 App 内部章节入口', () async {
    final result = await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
      '灵枢 经脉',
      includeMedicalCases: false,
    );
    final gujiSources = result.sources
        .where((source) => source.sourceId.startsWith('guji:'))
        .toList(growable: false);

    expect(gujiSources, isNotEmpty);
    expect(result.rankedEvidenceIds, isNotEmpty);
    expect(result.knownEvidenceIds.toSet(),
        containsAll(result.rankedEvidenceIds));
    expect(result.sourceIdByEvidenceId.keys.toSet(),
        equals(result.rankedEvidenceIds.toSet()));
    expect(result.rankedEvidence.every((item) =>
        item.sourceId.isNotEmpty &&
        result.text.contains('来源标识：${item.sourceId}') &&
        result.sources.any((source) => source.sourceId == item.sourceId)),
        isTrue);
    expect(result.evidenceIndexContext, contains('evidenceId='));
    expect(
      () => result.rankedEvidence[0] = result.rankedEvidence.first,
      throwsUnsupportedError,
    );
    expect(
      () => result.knownEvidenceIds[0] = result.knownEvidenceIds.first,
      throwsUnsupportedError,
    );

    expect(result.text, contains('来源标识：guji:lingshu:'));
    for (final source in gujiSources) {
      expect(source.sourceLabel, '黄帝内经·灵枢');
      expect(source.localBacklink, startsWith('guji:lingshu#chapter:'));
      expect(source.sourceKind, 'classic_text');
    }
  });

  test('异步检索医案时提供可回查的知识库条目定位', () async {
    final context = await AssistantKnowledgeContextBuilder.buildAsync(
      '桂枝汤',
      includeMedicalCases: true,
    );
    expect(context, contains('App医案库'));
    expect(context, contains('知识库条目定位：medical_case:'));
    expect(context, contains('来源标识：medical_case:'));
  });

  test('异步检索将课程讲稿作为本地知识库资料定位', () async {
    final context = await AssistantKnowledgeContextBuilder.buildAsync('葛根加半夏汤');
    expect(context, contains('App经典全文索引'));
    expect(context, contains('伤寒论讲稿'));
    expect(context, contains('资料类型：倪师讲稿/整理讲义（学习资料）'));
    expect(context, contains('来源标识：shanghan:assets/'));
    expect(context, contains('知识库条目定位：assets/shanghan/'));
    expect(context, contains('资料类型说明：当前检索资料为 App 内课程讲稿/整理讲义知识条目。'));
    expect(context, isNot(contains('版本/底本/卷页：MISSING')));
  });

  test('讲稿检索来源保留本地学习资料回链', () async {
    final result =
        await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
      '葛根加半夏汤',
      includeMedicalCases: false,
    );
    expect(result.status, AssistantKnowledgeRetrievalStatus.retrieved);
    expect(result.text, contains('来源标识：shanghan:assets/'));
    expect(result.sources, isNotEmpty);
    expect(result.sourceIds, isNotEmpty);
    expect(result.sourceIds.every((id) => id.isNotEmpty), isTrue);
  });

  test('检索来源保留在结构化结果中，不再生成可追加到正常对话的引用尾注', () async {
    final result = await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
      '葛根加半夏汤',
      includeMedicalCases: false,
    );
    expect(result.sources, isNotEmpty);
    expect(result.sourceIds, isNotEmpty);
    expect(result.text, isNot(contains('本轮引用的知识库条目')));
  });

  test('模型知识上下文与内部证据审计分离：模型只接收资料正文，不接收来源标识和路径', () async {
    final result = await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
      '葛根加半夏汤',
      includeMedicalCases: false,
    );

    expect(result.text, contains('来源标识：'));
    expect(result.text, contains('assets/data/formulas.json'));
    expect(result.sources, isNotEmpty);

    final modelContext = result.modelContextText;
    expect(modelContext, contains('方名：葛根加半夏汤'));
    expect(modelContext, contains('组成药名：'));
    expect(modelContext, isNot(contains('来源标识：')));
    expect(modelContext, isNot(contains('sourceId')));
    expect(modelContext, isNot(contains('evidenceId')));
    expect(modelContext, isNot(contains('知识库条目定位')));
    expect(modelContext, isNot(contains('本地资料路径')));
    expect(modelContext, isNot(contains('assets/data/')));
  });

  test('App 古籍资料来源对象保留具体知识库章节定位', () {
    const source = AssistantKnowledgeSourceReference(
      sourceId: 'guji:shanghan_lun:1',
      sourceLabel: '伤寒论',
      title: '卷一',
      localBacklink: 'guji:shanghan_lun#chapter:1',
      sourceKind: 'classic_text',
    );
    expect(source.sourceId, 'guji:shanghan_lun:1');
    expect(source.localBacklink, 'guji:shanghan_lun#chapter:1');
  });

  test('本地医案检索注入助手上下文时保留可定位的知识库条目', () async {
    final context = await AssistantKnowledgeContextBuilder.buildAsync(
      '桂枝汤',
      includeMedicalCases: true,
    );
    expect(context, contains('[App医案库 · 条目'));
    expect(context, contains('知识库条目定位：medical_case:'));
    expect(context, contains('来源标识：medical_case:'));
    expect(context, contains('资料类型：App 医案库本地整理记录'));
  });


  test('方剂、本草、针灸、穴位和内经条目均生成可反查的来源引用', () async {
    const scenarios = [
      ('桂枝汤', 'formula'),
      ('柴胡', 'herb'),
      ('失眠的针灸治疗', 'acupuncture'),
      ('足三里穴位定位', 'acupoint'),
      ('十二官相使', 'neijing'),
    ];

    for (final scenario in scenarios) {
      final result = await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
        scenario.$1,
        includeMedicalCases: false,
      );
      final matches = result.sources
          .where((source) => source.sourceKind == scenario.$2)
          .toList(growable: false);
      expect(
        matches,
        isNotEmpty,
        reason: '${scenario.$1} 应返回 ${scenario.$2} 类型的可反查来源',
      );
      for (final source in matches) {
        expect(source.sourceId, isNotEmpty);
        expect(source.localBacklink, isNotEmpty);
        expect(source.localBacklink, isNot('MISSING'));
      }
    }
  });

  test('医案来源回链到 App 本地条目', () async {
    final result = await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
      '医案 肝癌',
      includeMedicalCases: true,
    );
    final caseSources = result.sources
        .where((source) => source.sourceKind == 'medical_case')
        .toList(growable: false);
    expect(caseSources, isNotEmpty);
  });

  test('医案来源标识可反查并保留为结构化来源对象', () async {
    final result = await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
      '桂枝汤',
      includeMedicalCases: true,
    );
    expect(result.text, contains('来源标识：medical_case:'));
    expect(result.text, contains('知识库条目定位：medical_case:'));

    final caseSources = result.sources
        .where((source) => source.sourceKind == 'medical_case')
        .toList(growable: false);
    expect(caseSources, isNotEmpty);
    for (final source in caseSources) {
      expect(source.sourceId, startsWith('medical_case:'));
      expect(source.localBacklink, startsWith('medical_case:'));
    }
  });



  test('经典命中提供本地知识库回链', () {
    const lecture = ClassicHit(
      source: 'shanghan',
      sourceLabel: '伤寒论讲稿',
      title: '葛根加半夏汤',
      asset: 'assets/shanghan/lecture.md',
      snippet: '讲稿摘要',
    );
    expect(lecture.hasLocalBacklink, isTrue);
    expect(lecture.localBacklink, 'assets/shanghan/lecture.md');

    const classic = ClassicHit(
      source: 'guji',
      sourceLabel: '灵枢',
      title: '本神',
      bookId: 'lingshu',
      chapterIndex: 5,
      snippet: '原文摘要',
    );
    expect(classic.hasLocalBacklink, isTrue);
    expect(classic.localBacklink, 'guji:lingshu#chapter:5');
  });

  test('缺少可定位字段的经典命中不得伪造本地回链', () {
    const missing = ClassicHit(
      source: 'unknown',
      sourceLabel: '未知来源',
      title: 'MISSING',
      snippet: 'MISSING',
    );
    expect(missing.hasLocalBacklink, isFalse);
    expect(missing.localBacklink, 'MISSING');
  });


  test('经典检索将本地讲稿标记为学习资料并提供知识库定位', () async {
    final lecture = await AssistantKnowledgeContextBuilder.buildAsync('葛根加半夏汤');
    expect(lecture, contains('知识库条目定位：assets/shanghan/'));
    expect(lecture, contains('来源标识：shanghan:assets/shanghan/'));
    expect(lecture, contains('资料类型说明：当前检索资料为 App 内课程讲稿/整理讲义知识条目。'));
    expect(lecture, isNot(contains('版本/底本/卷页：MISSING')));
  });

  test('医案来源编号只保留在审计记录，不进入模型知识上下文', () async {
    final result = await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
      '医案 肝癌',
      includeMedicalCases: true,
    );
    final medicalSources = result.sources
        .where((source) => source.sourceKind == 'medical_case')
        .toList(growable: false);
    expect(medicalSources, isNotEmpty);

    expect(result.text, contains('medical_case:'));
    expect(result.text, contains('medical_case:'));
    expect(result.modelContextText, contains('[App 整理医案资料]'));
    expect(result.modelContextText, isNot(contains('medical_case:')));
    expect(result.modelContextText, isNot(contains('medical_case')));
    expect(result.modelContextText, isNot(contains('知识库条目定位')));
  });

  test('医案关联上下文使用稳定本地条目编号定位', () async {
    final cases = await AssistantKnowledgeContextBuilder.buildAsync(
      '桂枝汤',
      includeMedicalCases: true,
    );
    expect(cases, contains('[App医案库 · 条目'));
    expect(cases, contains('知识库条目定位：medical_case:'));
    expect(cases, contains('来源标识：medical_case:'));
  });

  test('ACTIVE Cloud Embedding candidates enter the hybrid evidence context without confidence promotion', () async {
    const query = '柴胡的本草资料';
    final result = await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
      query,
      embeddingBatch: _vectorEmbeddingBatch(query),
    );

    expect(result.status, AssistantKnowledgeRetrievalStatus.retrieved);
    expect(
      result.rankedEvidenceSet?.strategyId,
      AiHybridEvidenceRankingPolicy.strategyId,
    );
    expect(
      result.text,
      contains('向量索引保留的柴胡本草条目摘录。'),
    );
    expect(result.text, contains('来源核验状态：UNKNOWN'));
    expect(result.text, contains('相似度不是可信度或来源核验结论'));
    expect(result.text, isNot(contains('cosineSimilarity=')));
    expect(
      result.rankedEvidence.any((item) => item.sourceId == 'herb:柴胡'),
      isTrue,
    );
    expect(
      result.candidateSnapshot.any(
        (candidate) => candidate.retrievalMethod == 'AI_EMBEDDING_VECTOR',
      ),
      isTrue,
    );
    expect(result.modelContextText, contains('向量索引保留的柴胡本草条目摘录。'));
    expect(result.modelContextText, isNot(contains('herb:柴胡')));
    expect(result.modelContextText, isNot(contains('assets/data/herbs.json')));
  });

  test('an unconfigured vector index fails instead of silently using legacy retrieval', () async {
    const query = '桔梗汤的组成';
    final result = await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
      query,
      embeddingBatch: _vectorEmbeddingBatch(
        query,
        status: CandidateEvidenceBatchStatus.missing,
        diagnostics: const ['AI_EMBEDDING_VECTOR_INDEX_NOT_CONFIGURED'],
      ),
    );

    expect(result.status, AssistantKnowledgeRetrievalStatus.failed);
    expect(result.failureMessage, contains('AI_EMBEDDING_VECTOR_INDEX_NOT_CONFIGURED'));
    expect(result.text, isEmpty);
    expect(result.rankedEvidence, isEmpty);
  });

  test('a valid ACTIVE index with no vector matches preserves the exact legacy context', () async {
    const query = '柴胡的本草资料';
    final legacy = await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(query);
    final withNoVectorMatches =
        await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
      query,
      embeddingBatch: _vectorEmbeddingBatch(
        query,
        status: CandidateEvidenceBatchStatus.missing,
        diagnostics: const ['AI_EMBEDDING_VECTOR_NO_MATCHES'],
      ),
    );

    expect(withNoVectorMatches.status, legacy.status);
    expect(withNoVectorMatches.text, legacy.text);
    expect(
      withNoVectorMatches.rankedEvidence.map((item) => item.sourceId).toList(),
      legacy.rankedEvidence.map((item) => item.sourceId).toList(),
    );
    expect(
      withNoVectorMatches.rankedEvidenceSet?.strategyId,
      legacy.rankedEvidenceSet?.strategyId,
    );
  });

  test('vector batches must belong to the exact current App retrieval query', () async {
    final result = await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
      '柴胡的本草资料',
      embeddingBatch: _vectorEmbeddingBatch('earlier conversation query'),
    );

    expect(result.status, AssistantKnowledgeRetrievalStatus.failed);
    expect(result.failureMessage, contains('AI_EMBEDDING_QUERY_ORIGINAL_TEXT_MISMATCH'));
    expect(result.text, isEmpty);
  });

  test('生产检索回传完整排序决策与最终呈现预算且不扩大可引用集合', () async {
    final gujiResult =
        await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
      '灵枢 经脉',
      includeMedicalCases: false,
    );
    final guji = gujiResult.text;
    final ranking = gujiResult.rankedEvidenceSet;

    expect(ranking, isNotNull);
    expect(ranking!.requestId, isNotEmpty);
    expect(ranking.strategyId, isNotEmpty);
    expect(ranking.strategyVersion, isNotEmpty);
    expect(ranking.decisions.map((item) => item.evidenceId).toSet(),
        gujiResult.knownEvidenceIds.toSet());
    final keptDecisions = ranking.decisions
        .where((item) => item.disposition == EvidenceDecisionDisposition.keep)
        .toList()
      ..sort((left, right) => left.orderIndex!.compareTo(right.orderIndex!));
    expect(
      ranking.orderedEvidenceIds,
      keptDecisions.map((item) => item.evidenceId).toList(),
    );
    expect(ranking.budget.unit, EvidenceBudgetUnit.characters);
    expect(ranking.budget.applied, isTrue);
    expect(ranking.budget.limit, AssistantKnowledgeContextBuilder.maxContextCharacters);
    expect(ranking.budget.used, guji.length);
    expect(
      ranking.budget.omittedEvidenceIds.toSet().intersection(
        ranking.orderedEvidenceIds.toSet(),
      ),
      ranking.budget.omittedEvidenceIds.toSet(),
    );
    expect(
      ranking.budget.truncatedEvidenceIds.toSet().intersection(
        ranking.orderedEvidenceIds.toSet(),
      ),
      ranking.budget.truncatedEvidenceIds.toSet(),
    );
    expect(
      gujiResult.rankedEvidenceIds.toSet().intersection(
        {
          ...ranking.budget.omittedEvidenceIds,
          ...ranking.budget.truncatedEvidenceIds,
        },
      ),
      isEmpty,
    );
    expect(
      gujiResult.rankedEvidenceIds.every(ranking.orderedEvidenceIds.contains),
      isTrue,
    );

    final classicIndex = guji.indexOf('[App经典全文索引');
    final gujiIndex = guji.indexOf('[App古籍库');
    expect(gujiIndex, isNonNegative);
    if (classicIndex >= 0) {
      expect(classicIndex, lessThan(gujiIndex));
    }
    expect(RegExp(r'章节：').allMatches(guji).length, lessThanOrEqualTo(2));
    expect(guji, contains('纸本版本/卷页核验状态：UNKNOWN'));

    final medicalResult = await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
      '医案 桂枝汤',
      includeMedicalCases: true,
    );
    final medical = medicalResult.text;
    expect(
      RegExp(r'\[App医案库 · 条目').allMatches(medical).length,
      lessThanOrEqualTo(2),
    );
    expect(medicalResult.rankedEvidenceSet, isNotNull);
    expect(medicalResult.rankedEvidenceSet!.budget.used, medical.length);
    final classicIndexMedical = medical.indexOf('[App经典全文索引');
    final medicalIndex = medical.indexOf('[App医案库');
    if (classicIndexMedical >= 0 && medicalIndex >= 0) {
      expect(classicIndexMedical, lessThan(medicalIndex));
    }
    expect(
      medical.length,
      lessThanOrEqualTo(AssistantKnowledgeContextBuilder.maxContextCharacters),
    );
  });


  test('Cloud Reranker applies only a validated permutation to App-retained candidates', () async {
    const originalQuery = '历史对话 + 本轮柴胡和黄芩本草资料';
    const currentTurn = '本轮用户输入柴胡和黄芩';
    final candidates = [
      CandidateEvidence(
        evidenceId: 'embedding:herb:chaihu:chunk-1',
        sourceId: 'herb:柴胡',
        origin: CandidateEvidenceOrigin.appData,
        materialKind: 'herb',
        title: '柴胡',
        excerpt: '柴胡本草条目摘要。',
        queryId: 'embedding-query',
        retrievalMethod: 'AI_EMBEDDING_VECTOR',
        matchBasis: 'EMBEDDING_SIMILARITY',
        completeness: CandidateEvidenceCompleteness.complete,
        sourceKey: 'herb',
        sourceLabel: 'App本草库',
        localBacklink: 'assets/data/herbs.json#name=柴胡',
        hasLocalBacklink: true,
        chunkId: 'herb:chaihu:chunk-1',
        sourceVersion: 'herb-source-v1',
        verificationStatus: 'UNKNOWN',
      ),
      CandidateEvidence(
        evidenceId: 'embedding:herb:huangqin:chunk-1',
        sourceId: 'herb:黄芩',
        origin: CandidateEvidenceOrigin.appData,
        materialKind: 'herb',
        title: '黄芩',
        excerpt: '黄芩本草条目摘要。',
        queryId: 'embedding-query',
        retrievalMethod: 'AI_EMBEDDING_VECTOR',
        matchBasis: 'EMBEDDING_SIMILARITY',
        completeness: CandidateEvidenceCompleteness.complete,
        sourceKey: 'herb',
        sourceLabel: 'App本草库',
        localBacklink: 'assets/data/herbs.json#name=黄芩',
        hasLocalBacklink: true,
        chunkId: 'herb:huangqin:chunk-1',
        sourceVersion: 'herb-source-v1',
        verificationStatus: 'UNKNOWN',
      ),
    ];
    final batch = CandidateEvidenceBatch(
      requestId: 'embedding-request-1',
      originalQuery: originalQuery,
      derivedQueries: [
        DerivedEvidenceQuery(
          queryId: 'embedding-query',
          query: currentTurn,
          reasons: ['CURRENT_USER_TEXT'],
        ),
      ],
      status: CandidateEvidenceBatchStatus.retrieved,
      candidates: candidates,
      diagnostics: const ['AI_EMBEDDING_CANDIDATE_ORDER_PRESERVED'],
    );
    String? capturedQuery;
    List<CandidateEvidence> capturedCandidates = const [];
    final reranker = AiCloudRerankerAppIntegration.forTesting(
      rerank: ({required query, required candidates}) async {
        capturedQuery = query;
        capturedCandidates = candidates;
        return candidates.reversed.toList(growable: false);
      },
    );

    final result = await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
      originalQuery,
      embeddingBatch: batch,
      rerankerQuery: currentTurn,
      cloudReranker: reranker,
    );

    expect(result.status, AssistantKnowledgeRetrievalStatus.retrieved);
    expect(capturedQuery, currentTurn);
    expect(capturedQuery, isNot(contains('历史对话')));
    expect(capturedCandidates.length, greaterThanOrEqualTo(2));
    expect(
      result.rankedEvidenceSet?.strategyId,
      contains('CLOUD_RERANKER_ORDERED_IDS'),
    );
    expect(
      result.rankedEvidenceSet?.orderedEvidenceIds.take(2).toList(),
      capturedCandidates.reversed
          .take(2)
          .map((candidate) => candidate.evidenceId)
          .toList(),
    );
    expect(
      capturedCandidates.every(
        (candidate) => candidate.verificationStatus == 'UNKNOWN',
      ),
      isTrue,
    );
    expect(
      result.text,
      contains('来源核验状态：UNKNOWN'),
    );
    expect(
      result.rankedEvidenceSet?.diagnostics,
      contains('CLOUD_RERANKER_COMPLETE_ID_PERMUTATION_VALIDATED'),
    );
  });

  test('configured Cloud Reranker failure is returned as a hard retrieval failure', () async {
    const query = '柴胡的本草资料';
    final reranker = AiCloudRerankerAppIntegration.forTesting(
      rerank: ({required query, required candidates}) async {
        throw const AiCloudRerankerAppIntegrationException(
          'AI_CLOUD_RERANKER_TRANSPORT_FAILED',
        );
      },
    );

    final result = await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
      query,
      cloudReranker: reranker,
      rerankerQuery: query,
    );

    expect(result.status, AssistantKnowledgeRetrievalStatus.failed);
    expect(
      result.failureMessage,
      'AI_CLOUD_RERANKER_FAILED:AI_CLOUD_RERANKER_TRANSPORT_FAILED',
    );
    expect(result.text, isEmpty);
    expect(result.rankedEvidence, isEmpty);
  });

  test('explicit Cloud Reranker fails closed when the current-turn query is missing', () async {
    var rerankerCalls = 0;
    final reranker = AiCloudRerankerAppIntegration.forTesting(
      rerank: ({required query, required candidates}) async {
        rerankerCalls++;
        return candidates;
      },
    );

    for (final missingQuery in <String?>[null, '   ']) {
      final result = await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
        '柴胡',
        embeddingBatch: _vectorEmbeddingBatch('柴胡'),
        cloudReranker: reranker,
        rerankerQuery: missingQuery,
      );

      expect(result.status, AssistantKnowledgeRetrievalStatus.failed);
      expect(
        result.failureMessage,
        'AI_CLOUD_RERANKER_FAILED:AI_CLOUD_RERANKER_CURRENT_QUERY_MISSING',
      );
      expect(result.text, isEmpty);
      expect(result.rankedEvidence, isEmpty);
    }

    expect(rerankerCalls, 0);
  });

  test('来源解析结果与预算保留 ID 仅作为可观测性元数据返回', () async {
    const query = '柴胡的本草资料';
    final result = await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
      query,
      embeddingBatch: _vectorEmbeddingBatch(query),
    );

    expect(result.status, AssistantKnowledgeRetrievalStatus.retrieved);
    expect(result.sourceResolution, isNotEmpty);
    expect(
      result.sourceResolution.map((item) => item.sourceId).toSet(),
      result.sourceIds.toSet(),
    );
    expect(result.sourceResolution.every((item) => item.resolved), isTrue);
    expect(result.sourceResolution.every((item) => item.failureCode == null),
        isTrue);

    expect(result.budgetKeptEvidenceIds, isNotEmpty);
    expect(result.budgetKeptEvidenceIds, containsAll(result.rankedEvidenceIds));
    final ranking = result.rankedEvidenceSet!;
    expect(
      result.budgetKeptEvidenceIds.toSet().intersection({
        ...ranking.budget.omittedEvidenceIds,
        ...ranking.budget.truncatedEvidenceIds,
      }),
      isEmpty,
    );
  });

  test('来源解析失败原因码可定位到具体 sourceId', () async {
    expect(
      await AssistantKnowledgeContextBuilder.resolveSourceFailureCode('herb:柴胡'),
      isNull,
    );
    for (final missing in const [
      'formula:__missing_formula__',
      'herb:不存在的药材名',
      'acupoint:不存在的穴位',
      'neijing:__missing_neijing__',
      'guji:missing_book:0',
      'acupuncture:__missing_category__:1',
      'shanghan:assets/__missing_clause__.md',
    ]) {
      expect(
        await AssistantKnowledgeContextBuilder.resolveSourceFailureCode(missing),
        'SOURCE_NOT_FOUND',
        reason: missing,
      );
    }
    for (final malformed in const [
      'acupuncture:bad',
      'acupuncture:cat:notint',
      'guji:lingshu',
      'guji:lingshu:notint',
      'guji:lingshu:-1',
      'medical_case:notint',
    ]) {
      expect(
        await AssistantKnowledgeContextBuilder.resolveSourceFailureCode(malformed),
        'SOURCE_ID_MALFORMED',
        reason: malformed,
      );
    }
  });

  test('neijing 结构化条目与经典全文资产按各自身份解析，未知与畸形保持 fail-closed', () async {
    final structuredId = kNeijingEntries.first.id;
    expect(
      await AssistantKnowledgeContextBuilder.resolveSourceFailureCode(
        'neijing:$structuredId',
      ),
      isNull,
      reason: '结构化 neijing 条目 ID 保持原有解析',
    );
    expect(
      await AssistantKnowledgeContextBuilder.resolveSourceFailureCode(
        'neijing:__missing_neijing__',
      ),
      'SOURCE_NOT_FOUND',
    );

    for (final asset in const [
      'assets/neijing/75_着至教论篇.md',
      'assets/neijing/22_藏气法时论.md',
    ]) {
      final hit = await ClassicSearchService.findBySourceId('neijing:$asset');
      expect(hit, isNotNull, reason: asset);
      expect(hit!.source, 'neijing');
      expect(hit.asset, asset);
      expect(hit.sourceId, 'neijing:$asset');
      expect(
        await AssistantKnowledgeContextBuilder.resolveSourceFailureCode(
          'neijing:$asset',
        ),
        isNull,
        reason: '索引记录精确匹配的 neijing 经典全文资产应可解析：$asset',
      );
    }

    for (final unknown in const [
      'neijing:assets/neijing/__missing__.md',
      'neijing:',
    ]) {
      expect(
        await AssistantKnowledgeContextBuilder.resolveSourceFailureCode(unknown),
        'SOURCE_NOT_FOUND',
        reason: unknown,
      );
    }

    for (final malformed in const [
      'neijing:assets/neijing/75_着至教论篇.txt',
      'neijing:assets/neijing/../shanghan/clause_001.md',
      'neijing:assets/neijing/sub/75_着至教论篇.md',
      'neijing:assets/neijing/..md',
      'neijing:assets/neijing/75_着至教论篇.md:MISSING:标题',
      'neijing:assets/shanghan/clause_001.md',
      'neijing:assets/neijing\\75_着至教论篇.md',
      'neijing:assets/neijing/',
    ]) {
      expect(
        await AssistantKnowledgeContextBuilder.resolveSourceFailureCode(malformed),
        'SOURCE_ID_MALFORMED',
        reason: malformed,
      );
    }
  });

  test('embedding 内经讲稿经典全文资产来源经索引反查解析，未知资产保持拒绝', () async {
    const query = '柴胡的本草资料';
    const resolvedSourceId = 'neijing:assets/neijing/75_着至教论篇.md';
    const missingSourceId = 'neijing:assets/neijing/__missing__.md';
    final result = await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
      query,
      embeddingBatch: _vectorEmbeddingBatch(
        query,
        candidates: [
          _neijingAssetCandidate(
            evidenceId: 'embedding:neijing:75:chunk-1',
            sourceId: resolvedSourceId,
            title: '第七十五篇 着至教论篇',
            chunkId: 'aichunk:v1:75',
          ),
          _neijingAssetCandidate(
            evidenceId: 'embedding:neijing:missing:chunk-1',
            sourceId: missingSourceId,
            title: '未知内经资产',
            chunkId: 'aichunk:v1:missing',
          ),
        ],
      ),
    );

    final resolved = result.sources
        .where((item) => item.sourceId == resolvedSourceId)
        .toList(growable: false);
    expect(resolved, hasLength(1));
    expect(resolved.single.sourceKind, 'lecture');
    expect(resolved.single.sourceLabel, '内经讲稿');
    expect(resolved.single.title, '第七十五篇 着至教论篇');
    expect(resolved.single.localBacklink, 'assets/neijing/75_着至教论篇.md');
    expect(
      result.sourceResolution.any((item) =>
          item.sourceId == resolvedSourceId &&
          item.resolved &&
          item.failureCode == null),
      isTrue,
    );
    expect(
      result.sourceResolution.any((item) =>
          item.sourceId == missingSourceId &&
          !item.resolved &&
          item.failureCode == 'SOURCE_NOT_FOUND'),
      isTrue,
    );
    expect(
      result.sources.any((item) => item.sourceId == missingSourceId),
      isFalse,
    );
    expect(
      result.rankedEvidence.any((item) => item.sourceId == resolvedSourceId),
      isTrue,
    );
    expect(
      result.rankedEvidence.any((item) => item.sourceId == missingSourceId),
      isFalse,
    );
  });

  test('Q5 向量候选在字符预算内全部来源解析并进入可引用证据集合', () async {
    const q5Question =
        '请基于当前方剂条目深入解读：说明方剂定位与证候依据、整体组方结构、逐味药物在方中的具体角色、药物间配伍逻辑与关系、真实剂量及比例意义、条文/证候对应、适用边界与核心配伍总结；不要只复述页面字段或泛泛而谈。';
    const sourceTitles = <String, String>{
      'bencao:assets/bencao_lecture/333_增补灶心土.md': '三百三十三、增补灶心土',
      'neijing:assets/neijing/75_着至教论篇.md': '第七十五篇 着至教论篇',
      'shanghan:assets/shanghan/clause_040.md': '第四十条',
      'jingui:assets/jingui/clause_084.md': '第八十四条',
      'jingui:assets/jingui/clause_109.md': '第一百零九条',
      'jingui:assets/jingui/clause_398.md': '第三百九十八条',
    };
    final sourceIds = sourceTitles.keys.toList(growable: false);
    final batch = CandidateEvidenceBatch(
      requestId: 'embedding-request-q5',
      originalQuery: q5Question,
      derivedQueries: [
        DerivedEvidenceQuery(
          queryId: 'embedding-query',
          query: q5Question,
          reasons: const ['CURRENT_USER_TEXT'],
        ),
      ],
      status: CandidateEvidenceBatchStatus.retrieved,
      candidates: [
        for (var index = 0; index < sourceIds.length; index++)
          _neijingAssetCandidate(
            evidenceId: 'embedding:q5:$index',
            sourceId: sourceIds[index],
            title: sourceTitles[sourceIds[index]]!,
            chunkId: 'aichunk:v1:q5:$index',
            excerpt: '向量索引保留的讲稿条目摘录，用于核对方剂配伍、剂量比例与条文对应，供学习参考。',
          ),
      ],
      diagnostics: const ['AI_EMBEDDING_CANDIDATE_ORDER_PRESERVED'],
    );

    final result = await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
      q5Question,
      embeddingBatch: batch,
    );

    final ranking = result.rankedEvidenceSet!;
    expect(result.candidateSnapshot, hasLength(6));
    expect(ranking.orderedEvidenceIds, hasLength(6));
    expect(ranking.status, RankedEvidenceSetStatus.ranked);
    expect(
      result.text.length,
      lessThanOrEqualTo(AssistantKnowledgeContextBuilder.maxContextCharacters),
    );
    expect(ranking.budget.used, result.text.length);
    expect(ranking.budget.omittedEvidenceIds, isEmpty);
    expect(ranking.budget.truncatedEvidenceIds, isEmpty);
    expect(
      ranking.diagnostics,
      isNot(contains('CONTEXT_PRESENTATION_EVIDENCE_TRUNCATED')),
    );
    expect(result.sourceResolution, hasLength(6));
    expect(result.sourceResolution.every((item) => item.resolved), isTrue);
    expect(result.sources, hasLength(6));
    expect(result.rankedEvidence, hasLength(6));
    expect(result.budgetKeptEvidenceIds, hasLength(6));
    expect(
      result.rankedEvidenceIds.toSet(),
      result.budgetKeptEvidenceIds.toSet(),
    );
    expect(
      result.rankedEvidence.map((item) => item.sourceId).toSet(),
      sourceIds.toSet(),
    );
    for (final sourceId in sourceIds) {
      expect(result.text, contains('来源标识：$sourceId'));
    }
  });

  test('超出 6500 字符预算时仍截断越界证据并保留完整证据', () async {
    const query = '柴胡的本草资料';
    final batch = _vectorEmbeddingBatch(
      query,
      candidates: [
        for (var index = 0; index < 12; index++)
          CandidateEvidence(
            evidenceId: 'embedding:over-budget:$index',
            sourceId: 'herb:柴胡',
            origin: CandidateEvidenceOrigin.appData,
            materialKind: 'herb',
            title: '柴胡',
            excerpt:
                '向量索引保留的柴胡本草长条目摘录，用于验证字符预算截断不会放宽上下文长度上限，也不会把未越界的完整证据误判为截断。' * 5,
            queryId: 'embedding-query',
            retrievalMethod: 'AI_EMBEDDING_VECTOR',
            matchBasis: 'EMBEDDING_SIMILARITY',
            completeness: CandidateEvidenceCompleteness.complete,
            sourceKey: 'herb',
            sourceLabel: 'App本草库',
            localBacklink: 'assets/data/herbs.json#name=柴胡',
            hasLocalBacklink: true,
            chunkId: 'aichunk:v1:over-budget:$index',
            sourceVersion: 'source-version-1',
            verificationStatus: 'UNKNOWN',
          ),
      ],
    );

    final result = await AssistantKnowledgeContextBuilder.buildWithSourcesAsync(
      query,
      embeddingBatch: batch,
    );

    final ranking = result.rankedEvidenceSet!;
    expect(
      result.text.length,
      AssistantKnowledgeContextBuilder.maxContextCharacters,
    );
    expect(
      ranking.budget.used,
      AssistantKnowledgeContextBuilder.maxContextCharacters,
    );
    expect(ranking.status, RankedEvidenceSetStatus.budgetTruncated);
    expect(ranking.budget.truncatedEvidenceIds, hasLength(1));
    expect(ranking.budget.omittedEvidenceIds, isNotEmpty);
    expect(
      ranking.diagnostics,
      contains('CONTEXT_PRESENTATION_EVIDENCE_TRUNCATED'),
    );
    expect(
      result.rankedEvidenceIds.toSet(),
      result.budgetKeptEvidenceIds.toSet(),
    );
    final accounted = <String>{
      ...result.budgetKeptEvidenceIds,
      ...ranking.budget.truncatedEvidenceIds,
      ...ranking.budget.omittedEvidenceIds,
    };
    expect(accounted, ranking.orderedEvidenceIds.toSet());
    expect(
      result.budgetKeptEvidenceIds
          .toSet()
          .intersection(ranking.budget.truncatedEvidenceIds.toSet()),
      isEmpty,
    );
    expect(
      result.budgetKeptEvidenceIds
          .toSet()
          .intersection(ranking.budget.omittedEvidenceIds.toSet()),
      isEmpty,
    );
  });

}
