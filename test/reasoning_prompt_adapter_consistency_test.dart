import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/reasoning_request.dart';
import 'package:nihaisha_app/models/session_state_snapshot.dart';
import 'package:nihaisha_app/services/assistant_knowledge_context.dart';
import 'package:nihaisha_app/services/reasoning_knowledge_answer_adapter.dart';
import 'package:nihaisha_app/services/reasoning_request_prompt_formatter.dart';

void main() {
  const neutralModes = ['automatic', 'consultation', 'metaphysics'];
  const evidenceRequiredModes = ['learning', 'tools'];

  AssistantKnowledgeContextResult emptyKnowledge() =>
      const AssistantKnowledgeContextResult(
        text: '',
        status: AssistantKnowledgeRetrievalStatus.noResults,
        rankedEvidence: [],
        knownEvidenceIds: [],
        sources: [],
      );

  ReasoningRequest requestFor(
    String mode, {
    List<ReasoningExecutionResult> executionResults = const [],
  }) => ReasoningRequest(
    requestId: 'request-consistency',
    sessionId: 7,
    userText: '用户原话',
    mode: mode,
    responseSchemaVersion: 1,
    sessionState: SessionStateSnapshot(
      sessionId: 7,
      revision: 'rev-1',
      status: SessionStateStatus.unknown,
      facts: [],
      evidenceReferences: [],
    ),
    rankedEvidence: const [],
    knownEvidenceIds: const [],
    executionResults: executionResults,
  );

  String emptyAnswerPayload() => jsonEncode({
    'schemaVersion': 1,
    'requestId': 'request-consistency',
    'responseKind': 'ANSWER',
    'status': 'COMPLETED',
    'segments': ['模型回答'],
    'referencedEvidenceIds': [],
    'unknowns': [],
    'conflicts': [],
    'omittedEvidenceIds': [],
  });

  String insufficientPayload() => jsonEncode({
    'schemaVersion': 1,
    'requestId': 'request-consistency',
    'responseKind': 'INSUFFICIENT_EVIDENCE',
    'status': 'INSUFFICIENT_EVIDENCE',
    'segments': ['当前没有可引用的本地证据。'],
    'referencedEvidenceIds': [],
    'unknowns': [],
    'conflicts': [],
    'omittedEvidenceIds': [],
  });

  Map<String, dynamic> contractFor(
    String mode, {
    List<ReasoningExecutionResult> executionResults = const [],
    bool schemaConstrained = false,
  }) {
    final formatted = ReasoningRequestPromptFormatter.formatSupplementalContext(
      requestFor(mode, executionResults: executionResults),
      schemaConstrained: schemaConstrained,
    );
    final envelope =
        jsonDecode(
              formatted.substring(
                ReasoningRequestPromptFormatter.header.length + 1,
              ),
            )
            as Map<String, dynamic>;
    return envelope['responseContract'] as Map<String, dynamic>;
  }

  test(
    'neutral modes allow empty-ranked ANSWER in both prompt and adapter',
    () {
      for (final mode in neutralModes) {
        final contract = contractFor(mode);
        final rules = (contract['rules'] as List).join('\n');
        expect(
          rules,
          contains(
            'an empty referencedEvidenceIds array is allowed only when no ranked evidence exists',
          ),
          reason: '$mode prompt must allow empty-ranked ANSWER',
        );
        final decoded = ReasoningKnowledgeAnswerAdapter.decodeConversationAnswer(
          raw: emptyAnswerPayload(),
          request: requestFor(mode),
          knowledge: emptyKnowledge(),
        );
        expect(decoded.isUsable, isTrue, reason: '$mode adapter must accept');
        expect(decoded.answerText, contains('模型回答'));
      }
    },
  );

  test(
    'learning and tool-result interpretation forbid empty-ranked ANSWER in prompt and adapter',
    () {
      final toolExecution = ReasoningExecutionResult(
        invocationId: 'invoke-1',
        capabilityId: 'dosage',
        status: ReasoningExecutionStatus.succeeded,
        actualArguments: const {'value': '3', 'unit': '两'},
        resultValues: const {'result': '90'},
        sourceIds: const ['dosage-engine:v1'],
      );
      for (final mode in evidenceRequiredModes) {
        final contract = contractFor(
          mode,
          executionResults: mode == 'tools' ? [toolExecution] : const [],
        );
        final rules = (contract['rules'] as List).join('\n');
        final fieldType =
            (contract['fieldTypes'] as Map<String, dynamic>)['referencedEvidenceIds']
                as String;
        expect(rules, contains('ANSWER is forbidden in this mode'));
        expect(fieldType, contains('ANSWER is forbidden in this mode'));
        expect(
          rules,
          isNot(
            contains(
              'an empty referencedEvidenceIds array is allowed only when no ranked evidence exists',
            ),
          ),
        );
        final rejected = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
          raw: emptyAnswerPayload(),
          request: requestFor(
            mode,
            executionResults: mode == 'tools' ? [toolExecution] : const [],
          ),
          knowledge: emptyKnowledge(),
        );
        expect(rejected.isUsable, isFalse, reason: '$mode adapter must reject');
        expect(
          rejected.failureCode,
          'REASONING_RESPONSE_ANSWER_WITHOUT_EVIDENCE',
        );
        final accepted = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
          raw: insufficientPayload(),
          request: requestFor(
            mode,
            executionResults: mode == 'tools' ? [toolExecution] : const [],
          ),
          knowledge: emptyKnowledge(),
        );
        expect(accepted.isUsable, isTrue);
        expect(accepted.answerText, contains('当前没有可引用的本地证据'));
      }
    },
  );

  test(
    'tools planning requests without executionResults match the permissive rule',
    () {
      final contract = contractFor('tools');
      final rules = (contract['rules'] as List).join('\n');
      expect(
        rules,
        contains(
          'an empty referencedEvidenceIds array is allowed only when no ranked evidence exists',
        ),
      );
      expect(rules, isNot(contains('ANSWER is forbidden in this mode')));
    },
  );

  test(
    'schema-constrained contract preserves the same mode-specific evidence rules',
    () {
      for (final mode in neutralModes) {
        final contract = contractFor(mode, schemaConstrained: true);
        final rules = (contract['rules'] as List).join('\n');
        expect(
          rules,
          contains(
            'an empty referencedEvidenceIds array is allowed only when no ranked evidence exists',
          ),
          reason: '$mode compact prompt must allow empty-ranked ANSWER',
        );
        expect(rules, isNot(contains('ANSWER is forbidden in this mode')));
      }
      final toolExecution = ReasoningExecutionResult(
        invocationId: 'invoke-1',
        capabilityId: 'dosage',
        status: ReasoningExecutionStatus.succeeded,
        actualArguments: const {'value': '3', 'unit': '两'},
        resultValues: const {'result': '90'},
        sourceIds: const ['dosage-engine:v1'],
      );
      for (final mode in evidenceRequiredModes) {
        final contract = contractFor(
          mode,
          schemaConstrained: true,
          executionResults: mode == 'tools' ? [toolExecution] : const [],
        );
        final rules = (contract['rules'] as List).join('\n');
        expect(
          rules,
          contains('ANSWER is forbidden in this mode'),
          reason: '$mode compact prompt must forbid empty-ranked ANSWER',
        );
      }
      final planning = contractFor('tools', schemaConstrained: true);
      expect(
        (planning['rules'] as List).join('\n'),
        contains(
          'an empty referencedEvidenceIds array is allowed only when no ranked evidence exists',
        ),
      );
    },
  );

  test(
    'citation rule binds referencedEvidenceIds to this request rankedEvidence, '
    'not previous-session sourceId (r18 session 188)',
    () {
      final request = ReasoningRequest(
        requestId: 'request-consistency',
        sessionId: 7,
        userText: '用户原话',
        mode: 'learning',
        responseSchemaVersion: 1,
        sessionState: SessionStateSnapshot(
          sessionId: 7,
          revision: 'rev-2',
          status: SessionStateStatus.restored,
          facts: const [],
          evidenceReferences: const [
            SessionEvidenceReference(
              sourceId: 'formula:guizhi_tang',
              evidenceId: 'context-entry-old',
            ),
          ],
        ),
        rankedEvidence: const [
          ReasoningEvidenceReference(
            evidenceId: 'context-entry-new',
            sourceId: 'formula:guizhi_tang',
          ),
        ],
        knownEvidenceIds: const ['context-entry-new'],
      );

      for (final schemaConstrained in [false, true]) {
        final formatted =
            ReasoningRequestPromptFormatter.formatSupplementalContext(
          request,
          schemaConstrained: schemaConstrained,
        );
        final envelope =
            jsonDecode(
                  formatted.substring(
                    ReasoningRequestPromptFormatter.header.length + 1,
                  ),
                )
                as Map<String, dynamic>;
        final contract = envelope['responseContract'] as Map<String, dynamic>;
        final rules = (contract['rules'] as List).join('\n');

        expect(
          rules,
          contains(
            "Use referencedEvidenceIds string-for-string from this request's rankedEvidence[].evidenceId only",
          ),
          reason: 'schemaConstrained=$schemaConstrained',
        );
        expect(
          rules,
          contains('never reuse sourceId or module:id values'),
          reason: 'schemaConstrained=$schemaConstrained',
        );
        expect(rules, contains('prior-turn evidence IDs'));
        expect(rules, contains('session_state_context'));
        expect(rules, contains('conversation history'));
        expect(
          rules,
          contains('omittedEvidenceIds must likewise come only from'),
          reason: 'schemaConstrained=$schemaConstrained',
        );
        expect(
          formatted,
          contains('finish each segment on a complete sentence'),
          reason: 'schemaConstrained=$schemaConstrained',
        );
        expect(envelope['rankedEvidence'], [
          {'evidenceId': 'context-entry-new'},
        ]);
      }
    },
  );
}
