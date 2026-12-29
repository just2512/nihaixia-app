import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/assistant_tool_result.dart';
import 'package:nihaisha_app/models/reasoning_request.dart';
import 'package:nihaisha_app/models/session_state_snapshot.dart';
import 'package:nihaisha_app/services/assistant_knowledge_context.dart';
import 'package:nihaisha_app/services/headless_tool_result_handler.dart';
import 'package:nihaisha_app/services/reasoning_knowledge_answer_adapter.dart';
import 'package:nihaisha_app/services/tool_result_reasoning_projection.dart';

void main() {
  const succeeded = AssistantToolResult(
    toolId: 'yunqi',
    title: '五运六气推算',
    values: {'推算日期': '2026-11-12', '岁运': '水运太过'},
    arguments: {'date': '2026-11-12'},
    sourceIds: ['local-engine:yunqi'],
    disclaimer: '仅供理论学习参考。',
  );

  test('projects only a complete SUCCEEDED result into one execution result', () {
    final projected = ToolResultReasoningProjection.tryProject(
      result: succeeded,
      invocationId: 'tool-1',
    );
    expect(projected, isNotNull);
    expect(projected!.invocationId, 'tool-1');
    expect(projected.capabilityId, 'yunqi');
    expect(projected.status, ReasoningExecutionStatus.succeeded);
    expect(projected.actualArguments, const {'date': '2026-11-12'});
    expect(projected.resultValues, succeeded.values);
    expect(projected.sourceIds, const ['local-engine:yunqi']);
    expect(projected.safetyMessage, '仅供理论学习参考。');
  });

  test('never projects cancelled, failed, unknown or incomplete results', () {
    for (final status in const [
      AssistantToolExecutionStatus.cancelled,
      AssistantToolExecutionStatus.failed,
      AssistantToolExecutionStatus.noResult,
      AssistantToolExecutionStatus.unknown,
    ]) {
      final result = AssistantToolResult(
        toolId: 'yunqi',
        title: '五运六气推算',
        values: const {'字段': '不应进入成功解释'},
        sourceIds: const ['local-engine:yunqi'],
        status: status,
        disclaimer: '未执行或状态未知。',
      );
      expect(
        ToolResultReasoningProjection.tryProject(
          result: result,
          invocationId: 'tool-$status',
        ),
        isNull,
        reason: '$status 不能投影为 SUCCEEDED 执行结果',
      );
    }
    expect(
      ToolResultReasoningProjection.tryProject(
        result: const AssistantToolResult(
          toolId: 'yunqi',
          title: '五运六气推算',
          values: {},
          sourceIds: ['local-engine:yunqi'],
        ),
        invocationId: 'empty-values',
      ),
      isNull,
    );
    expect(
      ToolResultReasoningProjection.tryProject(
        result: const AssistantToolResult(
          toolId: 'yunqi',
          title: '五运六气推算',
          values: {'字段': '值'},
          sourceIds: [],
        ),
        invocationId: 'missing-sources',
      ),
      isNull,
    );
    expect(
      ToolResultReasoningProjection.tryProject(
        result: succeeded,
        invocationId: '   ',
      ),
      isNull,
    );
  });

  test('adds only an identity pointer without duplicating result bodies or sources', () {
    final projected = ToolResultReasoningProjection.tryProject(
      result: succeeded,
      invocationId: 'tool-1',
    )!;
    const baseKnowledge = AssistantKnowledgeContextResult(
      text: '已命中的本地资料原文',
    );
    final enriched = ToolResultReasoningProjection.withEvidencePointers(
      knowledge: baseKnowledge,
      executionResults: [projected],
    );
    expect(enriched.sources, hasLength(1));
    expect(enriched.sources.single.sourceId, 'assistant-tool-invocation:tool-1');
    expect(enriched.sources.single.title, '五运六气推算');
    expect(enriched.sources.single.localBacklink,
        'app://assistant/tool-invocation/tool-1');
    expect(enriched.rankedEvidence, hasLength(1));
    expect(enriched.rankedEvidence.single.evidenceId, 'tool-result-tool-1');
    expect(enriched.knownEvidenceIds, ['tool-result-tool-1']);
    expect(enriched.modelContextText, '已命中的本地资料原文');
    expect(enriched.modelContextText, isNot(contains('水运太过')));
    expect(enriched.modelContextText, isNot(contains('local-engine:yunqi')));

    // Applying the same projection again stays idempotent: one pointer only.
    final again = ToolResultReasoningProjection.withEvidencePointers(
      knowledge: enriched,
      executionResults: [projected],
    );
    expect(again.sources, hasLength(1));
    expect(again.rankedEvidence, hasLength(1));
    expect(again.knownEvidenceIds, ['tool-result-tool-1']);
    expect(again.modelContextText, isNot(contains('水运太过')));
  });

  test('result explanation must cite the actual tool result evidence id', () {
    final projected = ToolResultReasoningProjection.tryProject(
      result: succeeded,
      invocationId: 'tool-1',
    )!;
    const baseKnowledge = AssistantKnowledgeContextResult(
      text: '方剂资料摘录',
      status: AssistantKnowledgeRetrievalStatus.retrieved,
      sources: [
        AssistantKnowledgeSourceReference(
          sourceId: 'formula:test',
          sourceLabel: '方剂资料',
          title: '测试方剂',
          localBacklink: 'app://formula/test',
        ),
      ],
      knownEvidenceIds: ['formula-1'],
      rankedEvidence: [
        AssistantKnowledgeEvidenceReference(
          evidenceId: 'formula-1',
          sourceId: 'formula:test',
        ),
      ],
    );
    final knowledge = ToolResultReasoningProjection.withEvidencePointers(
      knowledge: baseKnowledge,
      executionResults: [projected],
    );
    final request = ReasoningKnowledgeAnswerAdapter.createRequest(
      requestId: 'tool-result-citation',
      sessionId: 1,
      userText: '请解释五运六气结果',
      mode: 'tools',
      sessionState: SessionStateSnapshot(
        sessionId: 1,
        revision: 'rev-1',
        status: SessionStateStatus.unknown,
        facts: const [],
        evidenceReferences: const [],
      ),
      knowledge: knowledge,
      executionResults: [projected],
    );
    Map<String, Object?> answerWith(String evidenceId) => {
          'schemaVersion': 1,
          'requestId': 'tool-result-citation',
          'responseKind': 'ANSWER',
          'status': 'COMPLETED',
          'segments': ['基于实际工具结果的解释'],
          'referencedEvidenceIds': [evidenceId],
          'unknowns': <String>[],
          'conflicts': <String>[],
          'omittedEvidenceIds': <String>[],
        };

    final unrelatedOnly = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
      raw: jsonEncode(answerWith('formula-1')),
      request: request,
      knowledge: knowledge,
    );
    expect(unrelatedOnly.isUsable, isFalse);
    expect(unrelatedOnly.failureCode, 'REASONING_RESPONSE_TOOL_RESULT_NOT_CITED');

    final toolCited = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
      raw: jsonEncode(answerWith('tool-result-tool-1')),
      request: request,
      knowledge: knowledge,
    );
    expect(toolCited.isUsable, isTrue);
    expect(toolCited.sourceIds, ['assistant-tool-invocation:tool-1']);
  });

  test('user-visible result text removes internal status, args, sources and boilerplate', () {
    expect(
      succeeded.toUserVisibleText(),
      '推算日期：2026-11-12\n岁运：水运太过',
    );
    final successText = succeeded.toUserVisibleText();
    for (final internal in const [
      '工具：',
      '执行状态',
      'SUCCEEDED',
      '执行参数',
      '来源标识',
      'local-engine:yunqi',
      '仅供理论学习参考',
    ]) {
      expect(successText, isNot(contains(internal)));
    }

    const cancelled = AssistantToolResult(
      toolId: 'yunqi',
      title: '五运六气推算',
      status: AssistantToolExecutionStatus.cancelled,
      values: {},
      arguments: {'date': '2026-11-12'},
      disclaimer: '用户退出工具页面，未提交执行结果。',
    );
    expect(cancelled.toUserVisibleText(), '用户退出工具页面，未提交执行结果。');
    expect(cancelled.toUserVisibleText(), isNot(contains('SUCCEEDED')));

    const failed = AssistantToolResult(
      toolId: 'yunqi',
      title: '五运六气推算',
      status: AssistantToolExecutionStatus.failed,
      values: {'错误': '参数无效'},
      arguments: {'date': '2026-13-40'},
      disclaimer: '本次没有执行工具。',
    );
    expect(failed.toUserVisibleText(), '错误：参数无效\n本次没有执行工具。');
    expect(failed.toUserVisibleText(), isNot(contains('工具：')));
    expect(failed.toUserVisibleText(), isNot(contains('FAILED')));
  });

  test('default interpretation prompt does not repeat tool identity, status or diagnostics', () {
    final presentation = HeadlessToolResultHandler.handle(
      userText: '帮我推算五运六气 2026-11-12',
      toolId: 'yunqi',
      toolTitle: '五运六气推算',
      expectedArguments: const {'date': '2026-11-12'},
      result: succeeded,
      aiReady: true,
    );
    expect(presentation.contractErrors, isEmpty);
    expect(presentation.responseText, '推算日期：2026-11-12\n岁运：水运太过');
    for (final diagnostic in const [
      '五运六气推算',
      '工具：',
      '执行状态：',
      '来源标识：',
      'local-engine:yunqi',
      'sourceId',
      '执行参数：',
    ]) {
      expect(presentation.interpretationPrompt, isNot(contains(diagnostic)));
    }
    expect(presentation.interpretationPrompt, contains('直接解释实际输入'));
  });
}
