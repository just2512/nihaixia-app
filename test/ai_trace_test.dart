import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/ai_evidence.dart';
import 'package:nihaisha_app/models/evidence_ranking_decision.dart';
import 'package:nihaisha_app/models/session_state_snapshot.dart';
import 'package:nihaisha_app/services/ai_trace.dart';
import 'package:nihaisha_app/services/assistant_knowledge_context.dart';
import 'package:nihaisha_app/services/reasoning_knowledge_answer_adapter.dart';

AssistantKnowledgeSourceReference _source(String id) =>
    AssistantKnowledgeSourceReference(
      sourceId: id,
      sourceLabel: '本地知识库',
      title: '条目标题不应进入TRACE',
      localBacklink: 'assets/data/private.json#id=secret-backlink',
    );

AssistantKnowledgeContextResult _knowledgeResult({
  List<AssistantKnowledgeEvidenceReference> ranked = const [],
  List<AssistantKnowledgeSourceReference> sources = const [],
  RankedEvidenceSet? rankedEvidenceSet,
  List<AssistantKnowledgeCandidateSnapshot> candidateSnapshot = const [],
  List<AssistantKnowledgeSourceResolution> sourceResolution = const [],
  List<String> budgetKeptEvidenceIds = const [],
  List<String> knownEvidenceIds = const [],
}) =>
    AssistantKnowledgeContextResult(
      text: '证据正文不应进入TRACE',
      status: AssistantKnowledgeRetrievalStatus.retrieved,
      knownEvidenceIds: knownEvidenceIds,
      rankedEvidence: ranked,
      rankedEvidenceSet: rankedEvidenceSet,
      candidateSnapshot: candidateSnapshot,
      sourceResolution: sourceResolution,
      budgetKeptEvidenceIds: budgetKeptEvidenceIds,
      sources: sources,
    );

AssistantKnowledgeCandidateSnapshot _candidate({
  required String evidenceId,
  required String sourceId,
  String? chunkId,
  String retrievalMethod = 'AI_EMBEDDING_VECTOR',
}) =>
    AssistantKnowledgeCandidateSnapshot(
      evidenceId: evidenceId,
      sourceId: sourceId,
      origin: CandidateEvidenceOrigin.appData,
      materialKind: 'herb',
      title: '候选标题不应进入TRACE',
      query: '用户问题不应进入TRACE',
      queryReasons: const ['CURRENT_USER_TEXT'],
      retrievalMethod: retrievalMethod,
      matchBasis: 'EMBEDDING_SIMILARITY',
      completeness: CandidateEvidenceCompleteness.complete,
      sourceKey: 'herb',
      sourceLabel: 'App本草库',
      hasLocalBacklink: true,
      chunkId: chunkId,
    );

CandidateEvidenceBatch _embeddingBatch() => CandidateEvidenceBatch(
      requestId: 'embedding-1735000000000000',
      originalQuery: '用户问题不应进入TRACE',
      derivedQueries: [
        DerivedEvidenceQuery(
          queryId: 'embedding-query',
          query: '用户问题不应进入TRACE',
          reasons: const ['CURRENT_USER_TEXT'],
        ),
      ],
      status: CandidateEvidenceBatchStatus.retrieved,
      candidates: const [
        CandidateEvidence(
          evidenceId: 'embedding:herb:chaihu:chunk-1',
          sourceId: 'herb:柴胡',
          origin: CandidateEvidenceOrigin.appData,
          materialKind: 'herb',
          title: '候选标题不应进入TRACE',
          excerpt: '摘录正文不应进入TRACE',
          queryId: 'embedding-query',
          retrievalMethod: 'AI_EMBEDDING_VECTOR',
          matchBasis: 'EMBEDDING_SIMILARITY',
          completeness: CandidateEvidenceCompleteness.complete,
          sourceKey: 'herb',
          sourceLabel: 'App本草库',
          localBacklink: 'assets/data/private.json#id=secret-backlink',
          hasLocalBacklink: true,
          chunkId: 'herb:chaihu:chunk-1',
        ),
      ],
      diagnostics: const ['AI_EMBEDDING_CANDIDATE_ORDER_PRESERVED'],
    );

String _answerJson({
  String requestId = '0123456789abcdef0123456789abcdef',
  String responseKind = 'ANSWER',
  String status = 'COMPLETED',
  String segment = '模型回答正文不应进入TRACE',
  List<String> references = const [],
}) =>
    jsonEncode({
      'schemaVersion': 1,
      'requestId': requestId,
      'responseKind': responseKind,
      'status': status,
      'segments': [segment],
      'referencedEvidenceIds': references,
      'unknowns': <String>[],
      'conflicts': <String>[],
      'omittedEvidenceIds': <String>[],
    });

ReasoningKnowledgeAnswerResult _decode({
  required String raw,
  required AssistantKnowledgeContextResult knowledge,
  String requestId = '0123456789abcdef0123456789abcdef',
}) {
  final request = ReasoningKnowledgeAnswerAdapter.createRequest(
    requestId: requestId,
    sessionId: 7,
    userText: '用户原始问题不应进入TRACE',
    mode: 'learning',
    sessionState: SessionStateSnapshot(
      sessionId: 7,
      revision: 'rev-1',
      status: SessionStateStatus.unknown,
      facts: const [],
      evidenceReferences: const [],
      diagnostics: const ['SESSION_STATE_UNKNOWN'],
    ),
    knowledge: knowledge,
  );
  return ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
    raw: raw,
    request: request,
    knowledge: knowledge,
  );
}

Set<String> _allKeys(Object? value) {
  final keys = <String>{};
  if (value is Map) {
    for (final entry in value.entries) {
      keys.add(entry.key.toString());
      keys.addAll(_allKeys(entry.value));
    }
  } else if (value is List) {
    for (final item in value) {
      keys.addAll(_allKeys(item));
    }
  }
  return keys;
}

void main() {
  group('AiTraceRecorder', () {
    test('is disabled by default and performs no ID generation or writes', () async {
      var ids = 0;
      var writes = 0;
      final recorder = AiTraceRecorder(
        writer: (_) async => writes++,
        idFactory: () {
          ids++;
          return 'trace';
        },
      );

      final context = recorder.start(stage: AiTraceStage.input);
      await recorder.record(
        context,
        stage: AiTraceStage.dispatch,
        status: AiTraceStatus.succeeded,
      );

      expect(context.enabled, isFalse);
      expect(context.traceId, isNull);
      expect(ids, 0);
      expect(writes, 0);
    });

    test('uses one trace ID and emits NOT_STARTED then terminal metadata', () async {
      final events = <AiTraceEvent>[];
      final times = <DateTime>[
        DateTime.utc(2026, 11, 11, 10),
        DateTime.utc(2026, 11, 11, 10, 0, 1),
      ];
      final recorder = AiTraceRecorder(
        enabled: true,
        writer: (event) async => events.add(event),
        idFactory: () => '0123456789abcdef0123456789abcdef',
        clock: () => times.removeAt(0),
      );

      final context = recorder.start(
        stage: AiTraceStage.input,
        route: 'consultation',
        mode: 'automatic',
      );
      await Future<void>.delayed(Duration.zero);
      await recorder.record(
        context,
        stage: AiTraceStage.nativeInference,
        status: AiTraceStatus.unknown,
        durationMs: -10,
        backend: 'gpu',
        modelVersion: 'local-e4b',
        errorCode: 'NATIVE_TIMEOUT',
      );

      expect(events, hasLength(2));
      expect(events.map((event) => event.traceId).toSet(), {context.traceId});
      expect(events.first.status, AiTraceStatus.notStarted);
      expect(events.last.status, AiTraceStatus.unknown);
      expect(events.last.durationMs, 0);
      expect(events.last.backend, 'gpu');
    });

    test('event JSON contains only allowlisted metadata', () {
      final event = AiTraceEvent(
        traceId: 'trace',
        stage: AiTraceStage.retrieval,
        status: AiTraceStatus.succeeded,
        occurredAt: DateTime.utc(2026, 11, 11),
        sourceIds: ['formula:guizhi_tang'],
      );

      final json = event.toJson();
      expect(json['status'], 'SUCCEEDED');
      expect(json['stage'], 'RETRIEVAL');
      expect(json.keys, containsAll([
        'schema_version',
        'trace_id',
        'stage',
        'status',
        'occurred_at',
        'source_ids',
      ]));
      expect(json.keys, isNot(contains('text')));
      expect(json.keys, isNot(contains('prompt')));
      expect(json.keys, isNot(contains('response')));
      expect(json.keys, isNot(contains('symptoms')));
      expect(json.keys, isNot(contains('attachment_path')));
    });

    test('Native failure details are separately allowlisted, normalized and bounded', () {
      final event = AiTraceEvent(
        traceId: 'trace',
        stage: AiTraceStage.nativeInference,
        status: AiTraceStatus.unknown,
        occurredAt: DateTime.utc(2026, 12, 12),
        errorCode: 'NATIVE_CALL_FAILED',
        nativeErrorCode: 'LOCAL_AI_ERROR',
        nativeErrorMessage: '  Native inference failed:\nGPU delegate error  ',
      );

      final json = event.toJson();
      expect(json['error_code'], 'NATIVE_CALL_FAILED');
      expect(json['native_error_code'], 'LOCAL_AI_ERROR');
      expect(
        json['native_error_message'],
        'Native inference failed: GPU delegate error',
      );
      expect(json.keys, isNot(contains('user_text')));
      expect(json.keys, isNot(contains('prompt')));
      expect(json.keys, isNot(contains('response')));
      expect(json.keys, isNot(contains('attachment_path')));
      expect(json.keys, isNot(contains('conversation_content')));

      final longMessage = AiTraceEvent(
        traceId: 'trace',
        stage: AiTraceStage.nativeInference,
        status: AiTraceStatus.unknown,
        occurredAt: DateTime.utc(2026, 12, 12),
        nativeErrorCode: 'LOCAL_AI_ERROR',
        nativeErrorMessage: 'x' * 700,
      ).toJson()['native_error_message'] as String;
      expect(longMessage, hasLength(512));
    });

    test('trace schema exposes required stages and NOT_APPLICABLE status', () {
      expect(AiTraceStatus.notApplicable.wireValue, 'NOT_APPLICABLE');
      expect(AiTraceStage.input.wireValue, 'INPUT');
      final currentStages =
          AiTraceStage.values.map((stage) => stage.wireValue).toList();
      expect(currentStages, isNot(contains('PREFLIGHT')));
      expect(currentStages, isNot(contains('RED_FLAG')));
      expect(AiTraceStage.route.wireValue, 'ROUTE');
      expect(AiTraceStage.entityResolution.wireValue, 'ENTITY_RESOLUTION');
      expect(AiTraceStage.retrieval.wireValue, 'RETRIEVAL');
      expect(AiTraceStage.contextAssembly.wireValue, 'CONTEXT_ASSEMBLY');
      expect(AiTraceStage.modelInput.wireValue, 'MODEL_INPUT');
      expect(AiTraceStage.modelOutput.wireValue, 'MODEL_OUTPUT');
      expect(AiTraceStage.toolExecution.wireValue, 'TOOL_EXECUTION');
      expect(AiTraceStage.argumentValidation.wireValue, 'ARGUMENT_VALIDATION');
      expect(AiTraceStage.businessExecution.wireValue, 'BUSINESS_EXECUTION');
      expect(AiTraceStage.resultValidation.wireValue, 'RESULT_VALIDATION');
      expect(AiTraceStage.finalRender.wireValue, 'FINAL_RENDER');
      expect(AiTraceStage.persistedState.wireValue, 'PERSISTED_STATE');
    });

    test('writer failures do not propagate to the caller', () async {
      final recorder = AiTraceRecorder(
        enabled: true,
        writer: (_) async => throw StateError('storage unavailable'),
        idFactory: () => 'trace',
      );
      final context = recorder.start(stage: AiTraceStage.input);
      await Future<void>.delayed(Duration.zero);

      await expectLater(
        recorder.record(
          context,
          stage: AiTraceStage.presentation,
          status: AiTraceStatus.succeeded,
        ),
        completes,
      );
    });

    test('trace ID factory failure does not escape or block the request', () {
      final recorder = AiTraceRecorder(
        enabled: true,
        writer: (_) async {},
        idFactory: () => throw StateError('secure random unavailable'),
      );

      final context = recorder.start(stage: AiTraceStage.input);
      expect(context.enabled, isFalse);
      expect(context.traceId, isNull);
    });

    test('does not create an enabled context without a writer', () {
      var ids = 0;
      final recorder = AiTraceRecorder(
        enabled: true,
        idFactory: () {
          ids++;
          return 'trace';
        },
      );

      final context = recorder.start(stage: AiTraceStage.input);
      expect(context.enabled, isFalse);
      expect(ids, 0);
    });
  });

  test('disableAndFlush waits for queued writes and rejects later events', () async {
    final started = Completer<void>();
    final release = Completer<void>();
    var writes = 0;
    final recorder = AiTraceRecorder(
      enabled: true,
      writer: (_) async {
        writes++;
        if (writes == 1) {
          started.complete();
          await release.future;
        }
      },
    );

    final context = recorder.start(stage: AiTraceStage.input);
    final flush = recorder.disableAndFlush();
    await started.future;
    expect(recorder.isEnabled, isFalse);
    var flushed = false;
    flush.then((_) => flushed = true);
    await Future<void>.value();
    expect(flushed, isFalse);

    release.complete();
    final wasEnabled = await flush;
    expect(wasEnabled, isTrue);
    await recorder.record(
      context,
      stage: AiTraceStage.modelOutput,
      status: AiTraceStatus.succeeded,
    );

    expect(flushed, isTrue);
    expect(writes, 1);
  });

  test('enable resumes recording after a controlled clear', () async {
    final events = <AiTraceEvent>[];
    final recorder = AiTraceRecorder(
      enabled: true,
      writer: (event) async => events.add(event),
    );

    final first = recorder.start(stage: AiTraceStage.input);
    final wasEnabled = await recorder.disableAndFlush();
    expect(wasEnabled, isTrue);
    expect(recorder.isEnabled, isFalse);
    expect(recorder.start(stage: AiTraceStage.input).enabled, isFalse);

    recorder.enable();
    expect(recorder.isEnabled, isTrue);
    final second = recorder.start(stage: AiTraceStage.input);
    await recorder.record(
      second,
      stage: AiTraceStage.modelOutput,
      status: AiTraceStatus.succeeded,
    );

    expect(first.enabled, isTrue);
    expect(events, hasLength(3));
    expect(events.map((event) => event.traceId).toSet(), hasLength(2));
  });

  group('AiEvidenceTrace', () {
    AssistantKnowledgeContextResult answerKnowledge() => _knowledgeResult(
          ranked: const [
            AssistantKnowledgeEvidenceReference(
              evidenceId: 'evidence-1',
              sourceId: 'source-1',
            ),
          ],
          knownEvidenceIds: const ['evidence-1'],
          sources: [_source('source-1')],
        );

    test(
        'retrieval phase records embedding request, ordered candidates, ranking, budget and source resolution',
        () {
      final trace = AiEvidenceTrace.retrieval(
        embeddingRequestId: 'embedding-1735000000000000',
        embeddingBatch: _embeddingBatch(),
        result: _knowledgeResult(
          ranked: const [
            AssistantKnowledgeEvidenceReference(
              evidenceId: 'embedding:herb:chaihu:chunk-1',
              sourceId: 'herb:柴胡',
            ),
          ],
          rankedEvidenceSet: RankedEvidenceSet(
            requestId: 'ranking-request:all-sources',
            strategyId: 'AI_HYBRID',
            strategyVersion: '1',
            decisions: const [
              EvidenceRankingDecision(
                evidenceId: 'embedding:herb:chaihu:chunk-1',
                disposition: EvidenceDecisionDisposition.keep,
                reasonCode: 'KEEP_EMBEDDING_ORDER',
                reason: '人类可读原因不应进入TRACE',
                orderIndex: 0,
              ),
              EvidenceRankingDecision(
                evidenceId: 'classic:shanghan:clause_049',
                disposition: EvidenceDecisionDisposition.keep,
                reasonCode: 'KEEP_CLASSIC_ORDER',
                reason: '人类可读原因不应进入TRACE',
                orderIndex: 1,
              ),
              EvidenceRankingDecision(
                evidenceId: 'classic:jingui:clause_109',
                disposition: EvidenceDecisionDisposition.keep,
                reasonCode: 'KEEP_CLASSIC_ORDER',
                reason: '人类可读原因不应进入TRACE',
                orderIndex: 2,
              ),
              EvidenceRankingDecision(
                evidenceId: 'classic:jingui:clause_084',
                disposition: EvidenceDecisionDisposition.drop,
                reasonCode: 'DROP_CAP',
                reason: '人类可读原因不应进入TRACE',
              ),
            ],
            orderedEvidenceIds: const [
              'embedding:herb:chaihu:chunk-1',
              'classic:shanghan:clause_049',
              'classic:jingui:clause_109',
            ],
            budget: EvidenceBudgetSnapshot(
              unit: EvidenceBudgetUnit.characters,
              limit: 6500,
              used: 6400,
              applied: true,
              omittedEvidenceIds: const ['classic:jingui:clause_109'],
              truncatedEvidenceIds: const ['classic:shanghan:clause_049'],
            ),
            status: RankedEvidenceSetStatus.budgetTruncated,
            diagnostics: const ['CONTEXT_PRESENTATION_BUDGET_CHARACTERS_APPLIED'],
          ),
          candidateSnapshot: [
            _candidate(
              evidenceId: 'embedding:herb:chaihu:chunk-1',
              sourceId: 'herb:柴胡',
              chunkId: 'herb:chaihu:chunk-1',
            ),
            _candidate(
              evidenceId: 'classic:shanghan:clause_049',
              sourceId: 'shanghan:assets/shanghan/clause_049.md',
              retrievalMethod: 'CLASSIC_SUBSTRING_INDEX',
            ),
            _candidate(
              evidenceId: 'classic:jingui:clause_109',
              sourceId: 'jingui:assets/jingui/clause_109.md',
              retrievalMethod: 'CLASSIC_SUBSTRING_INDEX',
            ),
          ],
          sourceResolution: const [
            AssistantKnowledgeSourceResolution(
              sourceId: 'herb:柴胡',
              resolved: true,
            ),
            AssistantKnowledgeSourceResolution(
              sourceId: 'shanghan:assets/shanghan/clause_049.md',
              resolved: false,
              failureCode: 'SOURCE_NOT_FOUND',
            ),
          ],
          budgetKeptEvidenceIds: const [
            'embedding:herb:chaihu:chunk-1',
            'classic:shanghan:clause_049',
          ],
        ),
      );
      final json = trace.toJson();

      expect(json['phase'], 'retrieval');
      expect(json['embedding_request_id'], 'embedding-1735000000000000');
      expect(json['embedding_batch_request_id'], 'embedding-1735000000000000');
      expect(json['embedding_status'], 'RETRIEVED');
      expect(
        json['embedding_diagnostics'],
        ['AI_EMBEDDING_CANDIDATE_ORDER_PRESERVED'],
      );
      expect(json['embedding_candidate_count'], 1);
      expect(json['candidate_count'], 3);

      final candidates =
          (json['candidates'] as List).cast<Map<String, Object?>>();
      expect(candidates.map((c) => c['order']).toList(), [0, 1, 2]);
      expect(
        candidates.map((c) => c['evidence_id']).toList(),
        [
          'embedding:herb:chaihu:chunk-1',
          'classic:shanghan:clause_049',
          'classic:jingui:clause_109',
        ],
      );
      expect(
        candidates.map((c) => c['chunk_id']).toList(),
        ['herb:chaihu:chunk-1', null, null],
      );
      expect(candidates.first['source_id'], 'herb:柴胡');
      expect(candidates.first['retrieval_method'], 'AI_EMBEDDING_VECTOR');

      final ranking = json['ranking'] as Map<String, Object?>;
      expect(ranking['request_id'], 'ranking-request:all-sources');
      expect(ranking['strategy_id'], 'AI_HYBRID');
      expect(ranking['strategy_version'], '1');
      expect(ranking['status'], 'BUDGET_TRUNCATED');
      expect(ranking['ordered_evidence_ids'], [
        'embedding:herb:chaihu:chunk-1',
        'classic:shanghan:clause_049',
        'classic:jingui:clause_109',
      ]);
      final decisions =
          (ranking['decisions'] as List).cast<Map<String, Object?>>();
      expect(
        decisions.map((d) => d['disposition']).toList(),
        ['KEEP', 'KEEP', 'KEEP', 'DROP'],
      );
      expect(
        decisions.take(3).map((d) => d['order_index']).toList(),
        [0, 1, 2],
      );
      expect(decisions.last.containsKey('order_index'), isFalse);
      expect(decisions.last['reason_code'], 'DROP_CAP');
      expect(ranking['diagnostics'], [
        'CONTEXT_PRESENTATION_BUDGET_CHARACTERS_APPLIED',
      ]);

      final budget = json['budget'] as Map<String, Object?>;
      expect(budget['unit'], 'CHARACTERS');
      expect(budget['limit'], 6500);
      expect(budget['used'], 6400);
      expect(budget['applied'], isTrue);
      expect(budget['omitted_evidence_ids'], ['classic:jingui:clause_109']);
      expect(budget['truncated_evidence_ids'], ['classic:shanghan:clause_049']);
      expect(json['budget_kept_evidence_ids'], [
        'embedding:herb:chaihu:chunk-1',
        'classic:shanghan:clause_049',
      ]);
      expect(json['context_ranked_evidence'], [
        {
          'evidence_id': 'embedding:herb:chaihu:chunk-1',
          'source_id': 'herb:柴胡',
        },
      ]);
      expect(json['source_resolution'], [
        {'source_id': 'herb:柴胡', 'resolved': true},
        {
          'source_id': 'shanghan:assets/shanghan/clause_049.md',
          'resolved': false,
          'failure_code': 'SOURCE_NOT_FOUND',
        },
      ]);
    });

    test(
        'model input records the exact createRequest allowlist and context character counts',
        () {
      final knowledge = _knowledgeResult(
        ranked: const [
          AssistantKnowledgeEvidenceReference(
            evidenceId: 'evidence-1',
            sourceId: 'source-1',
          ),
          AssistantKnowledgeEvidenceReference(
            evidenceId: 'evidence-2',
            sourceId: 'source-2',
          ),
          AssistantKnowledgeEvidenceReference(
            evidenceId: 'evidence-unresolved',
            sourceId: 'source-missing',
          ),
        ],
        sources: [_source('source-1'), _source('source-2')],
        knownEvidenceIds: const [
          'evidence-1',
          'evidence-2',
          'evidence-unresolved',
          'evidence-dropped',
        ],
      );
      final request = ReasoningKnowledgeAnswerAdapter.createRequest(
        requestId: '0123456789abcdef0123456789abcdef',
        sessionId: 7,
        userText: '用户原始问题不应进入TRACE',
        mode: 'learning',
        sessionState: SessionStateSnapshot(
          sessionId: 7,
          revision: 'rev-1',
          status: SessionStateStatus.unknown,
          facts: const [],
          evidenceReferences: const [],
          diagnostics: const ['SESSION_STATE_UNKNOWN'],
        ),
        knowledge: knowledge,
      );
      expect(
        request.rankedEvidence.map((item) => item.evidenceId).toList(),
        ['evidence-1', 'evidence-2'],
      );

      final json = AiEvidenceTrace.modelInput(
        reasoningRequestId: request.requestId,
        request: request,
        contextStatistics: const AiEvidenceContextStatistics(
          guardedContextCharacters: 1200,
          supplementalContextCharacters: 700,
          sessionStateContextCharacters: 300,
        ),
      ).toJson();

      expect(json['phase'], 'model_input');
      expect(json['reasoning_request_id'], '0123456789abcdef0123456789abcdef');
      expect(json['reasoning_ranked_evidence'], [
        {'evidence_id': 'evidence-1', 'source_id': 'source-1'},
        {'evidence_id': 'evidence-2', 'source_id': 'source-2'},
      ]);
      expect(json['model_input_evidence_ids'], ['evidence-1', 'evidence-2']);
      expect(
        json['model_input_evidence_ids'],
        request.rankedEvidence.map((item) => item.evidenceId).toList(),
      );
      expect(json['model_input_evidence_count'], 2);
      expect(json['known_evidence_count'], 4);
      expect(json['context_characters'], {
        'guarded': 1200,
        'supplemental': 700,
        'session_state': 300,
      });
      expect(jsonEncode(json), isNot(contains('用户原始问题不应进入TRACE')));
    });

    test('model output records OBSERVED for non-empty structured references',
        () {
      final result = _decode(
        raw: _answerJson(references: const ['evidence-1']),
        knowledge: answerKnowledge(),
      );
      expect(result.isUsable, isTrue);

      final json = AiEvidenceTrace.modelOutput(
        reasoningRequestId: '0123456789abcdef0123456789abcdef',
        result: result,
      ).toJson();

      expect(json['phase'], 'model_output');
      expect(json['reasoning_request_id'], '0123456789abcdef0123456789abcdef');
      expect(json['decode_status'], 'COMPLETED');
      expect(json['response_kind'], 'ANSWER');
      expect(json['referenced_evidence_state'], 'OBSERVED');
      expect(json['referenced_evidence_ids'], ['evidence-1']);
      expect(json['referenced_evidence_count'], 1);
      expect(jsonEncode(json), isNot(contains('模型回答正文不应进入TRACE')));
    });

    test(
        'model output records OBSERVED_EMPTY when the structured reply cites no evidence',
        () {
      final result = _decode(
        raw: _answerJson(references: const []),
        knowledge: answerKnowledge(),
      );
      expect(result.isUsable, isFalse);
      expect(result.failureCode, 'REASONING_RESPONSE_ANSWER_WITHOUT_EVIDENCE');

      final json = AiEvidenceTrace.modelOutput(
        reasoningRequestId: '0123456789abcdef0123456789abcdef',
        result: result,
      ).toJson();

      expect(json['decode_status'], 'COMPLETED');
      expect(json['response_kind'], 'ANSWER');
      expect(json['referenced_evidence_state'], 'OBSERVED_EMPTY');
      expect(json['referenced_evidence_ids'], isEmpty);
      expect(json['referenced_evidence_count'], 0);
    });

    test(
        'ANSWER_WITHOUT_EVIDENCE rejection correlates with the observed structured reference state',
        () {
      final result = _decode(
        raw: _answerJson(references: const []),
        knowledge: answerKnowledge(),
      );
      expect(result.failureCode, 'REASONING_RESPONSE_ANSWER_WITHOUT_EVIDENCE');
      expect(result.observedResponse, isNotNull);
      expect(result.observedResponse!.responseKind.name, 'answer');
      expect(result.observedResponse!.referencedEvidenceIds, isEmpty);
      expect(result.observedDecodeStatus?.name, 'completed');

      final modelOutput = AiEvidenceTrace.modelOutput(
        reasoningRequestId: '0123456789abcdef0123456789abcdef',
        result: result,
      ).toJson();
      final adapter = AiEvidenceTrace.adapterResult(
        reasoningRequestId: '0123456789abcdef0123456789abcdef',
        result: result,
      ).toJson();

      expect(modelOutput['referenced_evidence_state'], 'OBSERVED_EMPTY');
      expect(modelOutput['referenced_evidence_ids'], isEmpty);
      expect(adapter['failure_code'], 'REASONING_RESPONSE_ANSWER_WITHOUT_EVIDENCE');
      expect(adapter['failure_category'], 'EVIDENCE');
      expect(adapter['resolved_source_ids'], isEmpty);
      expect(adapter['resolved_evidence_ids'], isEmpty);
    });

    test('model output records UNKNOWN without an ID list when JSON cannot be parsed',
        () {
      final result = _decode(
        raw: '{"schemaVersion":1,"requestId":"0123456789abcdef0123456789abcdef"',
        knowledge: answerKnowledge(),
      );
      expect(result.isUsable, isFalse);
      expect(result.decodeResult.response, isNull);

      final json = AiEvidenceTrace.modelOutput(
        reasoningRequestId: '0123456789abcdef0123456789abcdef',
        result: result,
      ).toJson();

      expect(json['decode_status'], 'PARSE_FAILED');
      expect(json['referenced_evidence_state'], 'UNKNOWN');
      expect(json.containsKey('referenced_evidence_ids'), isFalse);
      expect(json.containsKey('referenced_evidence_count'), isFalse);
      expect(json.containsKey('response_kind'), isFalse);

      final adapter = AiEvidenceTrace.adapterResult(
        reasoningRequestId: '0123456789abcdef0123456789abcdef',
        result: result,
      ).toJson();
      expect(adapter['failure_code'], 'REASONING_RESPONSE_INVALID_JSON');
      expect(adapter['failure_category'], 'JSON_PARSE');
    });

    test('adapter result records resolved source and evidence IDs for a usable answer',
        () {
      final result = _decode(
        raw: _answerJson(references: const ['evidence-1']),
        knowledge: answerKnowledge(),
      );
      expect(result.isUsable, isTrue);

      final json = AiEvidenceTrace.adapterResult(
        reasoningRequestId: '0123456789abcdef0123456789abcdef',
        result: result,
      ).toJson();

      expect(json['phase'], 'adapter_result');
      expect(json['reasoning_request_id'], '0123456789abcdef0123456789abcdef');
      expect(json.containsKey('failure_code'), isFalse);
      expect(json.containsKey('failure_category'), isFalse);
      expect(json['resolved_source_ids'], ['source-1']);
      expect(json['resolved_evidence_ids'], ['evidence-1']);
      expect(jsonEncode(json), isNot(contains('assets/data/private.json')));
    });

    test('oversized lists and strings are explicitly marked TRUNCATED', () {
      final json = AiEvidenceTrace.retrieval(
        embeddingRequestId: 'embedding-1',
        result: _knowledgeResult(
          candidateSnapshot: [
            for (var i = 0; i < 70; i++)
              _candidate(
                evidenceId: 'cand-$i',
                sourceId: 'source-$i',
                chunkId: 'chunk-$i',
              ),
          ],
          sourceResolution: [
            for (var i = 0; i < 70; i++)
              AssistantKnowledgeSourceResolution(
                sourceId: 'source-$i',
                resolved: true,
              ),
          ],
          ranked: [
            AssistantKnowledgeEvidenceReference(
              evidenceId: 'x' * 300,
              sourceId: 'source-1',
            ),
          ],
        ),
      ).toJson();

      expect(json['truncated'], isTrue);
      expect(
        json['truncated_fields'],
        containsAll([
          'candidates',
          'source_resolution',
          'context_ranked_evidence.evidence_id',
        ]),
      );
      expect(json['candidate_count'], 70);
      expect(json['candidates'] as List, hasLength(64));
      expect(json['source_resolution'] as List, hasLength(64));
      final ranked = (json['context_ranked_evidence'] as List).single
          as Map<String, Object?>;
      expect(ranked['evidence_id'], 'x' * 256);
      expect(json.containsKey('embedding_status'), isFalse);
      expect(json.containsKey('truncated'), isTrue);
    });

    test('evidence trace never records user text, model text, excerpts or local paths',
        () {
      const sentinels = [
        '用户问题不应进入TRACE',
        '摘录正文不应进入TRACE',
        '候选标题不应进入TRACE',
        '人类可读原因不应进入TRACE',
        '证据正文不应进入TRACE',
        '条目标题不应进入TRACE',
        '模型回答正文不应进入TRACE',
        'assets/data/private.json',
        'secret-backlink',
      ];
      final retrieval = AiEvidenceTrace.retrieval(
        embeddingRequestId: 'embedding-1',
        embeddingBatch: _embeddingBatch(),
        result: _knowledgeResult(
          sources: [_source('herb:柴胡')],
          candidateSnapshot: [
            _candidate(
              evidenceId: 'embedding:herb:chaihu:chunk-1',
              sourceId: 'herb:柴胡',
              chunkId: 'herb:chaihu:chunk-1',
            ),
          ],
          rankedEvidenceSet: RankedEvidenceSet(
            requestId: 'ranking-request',
            strategyId: 'AI_HYBRID',
            strategyVersion: '1',
            decisions: const [
              EvidenceRankingDecision(
                evidenceId: 'embedding:herb:chaihu:chunk-1',
                disposition: EvidenceDecisionDisposition.keep,
                reasonCode: 'KEEP_EMBEDDING_ORDER',
                reason: '人类可读原因不应进入TRACE',
                orderIndex: 0,
              ),
            ],
            orderedEvidenceIds: const ['embedding:herb:chaihu:chunk-1'],
            budget: EvidenceBudgetSnapshot(
              unit: EvidenceBudgetUnit.characters,
              limit: 6500,
              used: 100,
              applied: true,
              omittedEvidenceIds: const [],
              truncatedEvidenceIds: const [],
            ),
            status: RankedEvidenceSetStatus.ranked,
            diagnostics: const [],
          ),
        ),
      );
      final decoded = _decode(
        raw: _answerJson(references: const ['evidence-1']),
        knowledge: answerKnowledge(),
      );
      final events = [
        AiTraceEvent(
          traceId: 'trace',
          stage: AiTraceStage.retrieval,
          status: AiTraceStatus.succeeded,
          occurredAt: DateTime.utc(2026, 12, 31),
          evidenceTrace: retrieval,
        ),
        AiTraceEvent(
          traceId: 'trace',
          stage: AiTraceStage.modelOutput,
          status: AiTraceStatus.succeeded,
          occurredAt: DateTime.utc(2026, 12, 31),
          evidenceTrace: AiEvidenceTrace.modelOutput(
            reasoningRequestId: 'trace',
            result: decoded,
          ),
        ),
        AiTraceEvent(
          traceId: 'trace',
          stage: AiTraceStage.resultValidation,
          status: AiTraceStatus.succeeded,
          occurredAt: DateTime.utc(2026, 12, 31),
          evidenceTrace: AiEvidenceTrace.adapterResult(
            reasoningRequestId: 'trace',
            result: decoded,
          ),
        ),
      ];
      final encoded = jsonEncode([
        for (final event in events) event.toJson(),
      ]);
      for (final sentinel in sentinels) {
        expect(encoded, isNot(contains(sentinel)));
      }
      final keys = _allKeys(events.first.toJson());
      expect(
        keys.intersection({
          'text',
          'user_text',
          'question',
          'prompt',
          'response',
          'excerpt',
          'segments',
          'answer',
          'local_backlink',
          'localbacklink',
          'backlink',
          'query',
          'title',
          'reason',
          'content',
          'path',
          'attachment',
          'attachment_path',
          'cosine',
          'similarity',
          'score',
          'symptoms',
          'conversation_content',
        }),
        isEmpty,
      );
      expect(
        events.first.toJson()['evidence_trace'],
        retrieval.toJson(),
      );
    });

    test('TRACE disabled records no evidence trace events', () async {
      var writes = 0;
      final recorder = AiTraceRecorder(writer: (_) async => writes++);
      final context = recorder.start(stage: AiTraceStage.retrieval);
      await recorder.record(
        context,
        stage: AiTraceStage.retrieval,
        status: AiTraceStatus.succeeded,
        evidenceTrace: AiEvidenceTrace.retrieval(
          embeddingRequestId: 'embedding-1',
        ),
      );

      expect(context.enabled, isFalse);
      expect(writes, 0);
    });

    test('writer failures with evidence trace do not propagate', () async {
      final recorder = AiTraceRecorder(
        enabled: true,
        writer: (_) async => throw StateError('storage unavailable'),
        idFactory: () => 'trace',
      );
      final context = recorder.start(stage: AiTraceStage.retrieval);
      await Future<void>.delayed(Duration.zero);

      await expectLater(
        recorder.record(
          context,
          stage: AiTraceStage.retrieval,
          status: AiTraceStatus.succeeded,
          evidenceTrace: AiEvidenceTrace.retrieval(
            embeddingRequestId: 'embedding-1',
          ),
        ),
        completes,
      );
    });

    test('enabled recorder persists evidence_trace inside schema_version 1 event JSON',
        () async {
      final events = <AiTraceEvent>[];
      final recorder = AiTraceRecorder(
        enabled: true,
        writer: (event) async => events.add(event),
        idFactory: () => 'trace-1',
      );
      final context = recorder.start(stage: AiTraceStage.retrieval);
      await recorder.record(
        context,
        stage: AiTraceStage.retrieval,
        status: AiTraceStatus.succeeded,
        evidenceTrace: AiEvidenceTrace.retrieval(
          embeddingRequestId: 'embedding-1',
        ),
      );

      final json = events.last.toJson();
      expect(json['schema_version'], 1);
      expect(
        (json['evidence_trace'] as Map<String, Object?>)['embedding_request_id'],
        'embedding-1',
      );
    });
  });
}
