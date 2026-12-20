import '../models/assistant_tool_result.dart';
import '../models/reasoning_request.dart';
import '../screens/assistant_tool_router.dart';
import 'assistant_knowledge_context.dart';

/// Converts validated App tool results into request-local reasoning data.
///
/// Only a SUCCEEDED result with real output values and source IDs may be
/// projected; CANCELLED/FAILED/NO_RESULT/UNKNOWN never become a successful
/// execution result or trigger a replay. The execution result carries the
/// actual output once (actualArguments/resultValues); evidence entries are
/// identity pointers only, not duplicate result bodies.
class ToolResultReasoningProjection {
  const ToolResultReasoningProjection._();

  static ReasoningExecutionResult? tryProject({
    required AssistantToolResult result,
    required String invocationId,
  }) {
    if (invocationId.trim().isEmpty) return null;
    if (result.status != AssistantToolExecutionStatus.succeeded) return null;
    if (result.values.isEmpty || result.sourceIds.isEmpty) return null;
    final safetyMessage = result.disclaimer?.trim();
    return ReasoningExecutionResult(
      invocationId: invocationId,
      capabilityId: result.toolId,
      status: ReasoningExecutionStatus.succeeded,
      actualArguments: result.arguments,
      resultValues: result.values,
      sourceIds: result.sourceIds,
      safetyMessage:
          safetyMessage == null || safetyMessage.isEmpty ? null : safetyMessage,
    );
  }

  /// Adds identity-only evidence pointers for the execution results. The
  /// actual result values remain exclusively in executionResults so the same
  /// tool result is not injected twice into the model input.
  static AssistantKnowledgeContextResult withEvidencePointers({
    required AssistantKnowledgeContextResult knowledge,
    required List<ReasoningExecutionResult> executionResults,
  }) {
    if (executionResults.isEmpty) return knowledge;
    final sources = [...knowledge.sources];
    final knownEvidenceIds = [...knowledge.knownEvidenceIds];
    final rankedEvidence = [...knowledge.rankedEvidence];
    for (final execution in executionResults) {
      final evidenceId = 'tool-result-${execution.invocationId}';
      final sourceId = 'assistant-tool-invocation:${execution.invocationId}';
      final title = AssistantToolRouter.byId(execution.capabilityId)?.title ??
          execution.capabilityId;
      if (!sources.any((source) => source.sourceId == sourceId)) {
        sources.add(
          AssistantKnowledgeSourceReference(
            sourceId: sourceId,
            sourceLabel: 'App 工具执行结果',
            title: title,
            localBacklink:
                'app://assistant/tool-invocation/${execution.invocationId}',
            sourceKind: 'tool_execution',
          ),
        );
      }
      if (!knownEvidenceIds.contains(evidenceId)) {
        knownEvidenceIds.add(evidenceId);
      }
      if (!rankedEvidence.any((item) => item.evidenceId == evidenceId)) {
        rankedEvidence.add(
          AssistantKnowledgeEvidenceReference(
            evidenceId: evidenceId,
            sourceId: sourceId,
          ),
        );
      }
    }
    return AssistantKnowledgeContextResult(
      text: knowledge.text,
      sources: sources,
      status: knowledge.status == AssistantKnowledgeRetrievalStatus.failed
          ? AssistantKnowledgeRetrievalStatus.partial
          : AssistantKnowledgeRetrievalStatus.retrieved,
      failureMessage: knowledge.failureMessage,
      knownEvidenceIds: knownEvidenceIds,
      rankedEvidence: rankedEvidence,
      rankedEvidenceSet: knowledge.rankedEvidenceSet,
      candidateSnapshot: knowledge.candidateSnapshot,
    );
  }
}
