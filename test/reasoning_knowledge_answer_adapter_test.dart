import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/data/formula_repository.dart';
import 'package:nihaisha_app/data/herb_repository.dart';
import 'package:nihaisha_app/data/acupoint_repository.dart';
import 'package:nihaisha_app/data/acupuncture_repository.dart';
import 'package:nihaisha_app/data/neijing_entries.dart';
import 'package:nihaisha_app/models/reasoning_request.dart';
import 'package:nihaisha_app/models/reasoning_response.dart';
import 'package:nihaisha_app/models/session_state_snapshot.dart';
import 'package:nihaisha_app/services/ai_context_prompt_builder.dart';
import 'package:nihaisha_app/services/ai_context_resolver.dart';
import 'package:nihaisha_app/services/assistant_knowledge_context.dart';
import 'package:nihaisha_app/services/ai_cloud_reasoning_response_adapter.dart';
import 'package:nihaisha_app/services/formula_classic_mentions.dart';
import 'package:nihaisha_app/services/reasoning_knowledge_answer_adapter.dart';

AssistantKnowledgeSourceReference source(String id) =>
    AssistantKnowledgeSourceReference(
      sourceId: id,
      sourceLabel: '本地知识库',
      title: '测试条目',
      localBacklink: 'assets/data/test.json#id=1',
    );

AssistantKnowledgeContextResult knowledge({
  List<AssistantKnowledgeEvidenceReference> ranked = const [
    AssistantKnowledgeEvidenceReference(
      evidenceId: 'evidence-1',
      sourceId: 'source-1',
    ),
  ],
  List<String> known = const ['evidence-1', 'dropped-1'],
  List<AssistantKnowledgeSourceReference>? sources,
}) => AssistantKnowledgeContextResult(
  text: '测试证据块',
  status: AssistantKnowledgeRetrievalStatus.retrieved,
  rankedEvidence: ranked,
  knownEvidenceIds: known,
  sources: sources ?? [source('source-1')],
);

ReasoningRequest request(
  AssistantKnowledgeContextResult context, {
  String mode = 'learning',
  String userText = '用户原始问题',
  ReasoningAttachmentType? attachmentType,
  bool attachmentPromptGenerated = false,
}) => ReasoningKnowledgeAnswerAdapter.createRequest(
  requestId: 'request-1',
  sessionId: 7,
  userText: userText,
  mode: mode,
  sessionState: SessionStateSnapshot(
    sessionId: 7,
    revision: 'rev-1',
    status: SessionStateStatus.unknown,
    facts: const [],
    evidenceReferences: const [],
    diagnostics: const ['SESSION_STATE_UNKNOWN'],
  ),
  knowledge: context,
  attachmentType: attachmentType,
  attachmentPromptGenerated: attachmentPromptGenerated,
);

String payload({
  String requestId = 'request-1',
  String responseKind = 'ANSWER',
  String status = 'COMPLETED',
  List<String> references = const ['evidence-1'],
  List<String> segments = const ['基于本地证据的解释'],
  List<String> omittedEvidenceIds = const ['dropped-1'],
  Object? proposal,
  Object? attachmentResult,
}) => jsonEncode({
  'schemaVersion': 1,
  'requestId': requestId,
  'responseKind': responseKind,
  'status': status,
  'segments': segments,
  'referencedEvidenceIds': references,
  'unknowns': ['缺少用户确认'],
  'conflicts': ['两处资料表述不同'],
  'omittedEvidenceIds': omittedEvidenceIds,
  if (proposal != null) 'actionProposal': proposal,
  if (attachmentResult != null) 'attachmentResult': attachmentResult,
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ReasoningKnowledgeAnswerAdapter', () {
    test(
      'image attachment observations are rendered as direct visual facts',
      () {
        final context = knowledge(
          ranked: const [],
          known: const [],
          sources: const [],
        );
        final imageRequest = request(
          context,
          mode: 'consultation',
          attachmentType: ReasoningAttachmentType.image,
          attachmentPromptGenerated: true,
        );
        final decoded =
            ReasoningKnowledgeAnswerAdapter.decodeConversationAnswer(
              raw: payload(
                references: const [],
                omittedEvidenceIds: const [],
                attachmentResult: {
                  'type': 'image',
                  'observations': ['照片可见舌体偏淡红', '舌苔分布不均匀'],
                },
              ),
              request: imageRequest,
              knowledge: context,
            );

        expect(decoded.isUsable, isTrue);
        expect(decoded.answerText, contains('照片可直接观察到的内容'));
        expect(decoded.answerText, contains('照片可见舌体偏淡红'));
        expect(imageRequest.attachmentPromptGenerated, isTrue);
      },
    );

    test('audio transcript is displayed as an unconfirmed draft', () {
      final context = knowledge(
        ranked: const [],
        known: const [],
        sources: const [],
      );
      final audioRequest = request(
        context,
        mode: 'consultation',
        attachmentType: ReasoningAttachmentType.audio,
        attachmentPromptGenerated: true,
      );
      final decoded = ReasoningKnowledgeAnswerAdapter.decodeConversationAnswer(
        raw: payload(
          references: const [],
          omittedEvidenceIds: const [],
          attachmentResult: {'type': 'audio', 'transcriptDraft': '这两天睡得不太好。'},
        ),
        request: audioRequest,
        knowledge: context,
      );

      expect(decoded.isUsable, isTrue);
      expect(decoded.answerText, contains('语音转写草稿（尚待用户核对'));
      expect(decoded.answerText, contains('这两天睡得不太好。'));
      expect(audioRequest.attachmentType, ReasoningAttachmentType.audio);
    });

    test('mode-neutral answer accepts no-evidence responses only when no ranked evidence was supplied', () {
      final emptyKnowledge = knowledge(
        ranked: const [],
        known: const [],
        sources: const [],
      );
      final automaticRequest = ReasoningKnowledgeAnswerAdapter.createRequest(
        requestId: 'request-1',
        sessionId: 7,
        userText: '你好',
        mode: 'automatic',
        sessionState: SessionStateSnapshot(
          sessionId: 7,
          revision: 'rev-1',
          status: SessionStateStatus.unknown,
          facts: const [],
          evidenceReferences: const [],
          diagnostics: const ['SESSION_STATE_UNKNOWN'],
        ),
        knowledge: emptyKnowledge,
      );

      final answer = ReasoningKnowledgeAnswerAdapter.decodeConversationAnswer(
        raw: payload(
          responseKind: 'ANSWER',
          references: const [],
          omittedEvidenceIds: const [],
          segments: const ['你好。'],
        ),
        request: automaticRequest,
        knowledge: emptyKnowledge,
      );

      expect(answer.isUsable, isTrue);
      expect(answer.answerText, startsWith('你好。\n'));
      expect(answer.answerText, contains('待确认：缺少用户确认'));
      expect(answer.answerText, contains('存在冲突：两处资料表述不同'));
      expect(answer.sourceIds, isEmpty);
    });

    test('mode-neutral adapter still requires citation when ranked evidence exists', () {
      final context = knowledge();
      final result = ReasoningKnowledgeAnswerAdapter.decodeConversationAnswer(
        raw: payload(references: const [], omittedEvidenceIds: const []),
        request: request(context),
        knowledge: context,
      );

      expect(result.isUsable, isFalse);
      expect(result.failureCode, 'REASONING_RESPONSE_ANSWER_WITHOUT_EVIDENCE');
    });

    test(
      'mode-neutral adapter rejects capability-bearing requests before decode',
      () {
        final emptyKnowledge = knowledge(
          ranked: const [],
          known: const [],
          sources: const [],
        );
        final toolsRequest = ReasoningKnowledgeAnswerAdapter.createRequest(
          requestId: 'request-1',
          sessionId: 7,
          userText: '执行工具',
          mode: 'tools',
          sessionState: SessionStateSnapshot(
            sessionId: 7,
            revision: 'rev-1',
            status: SessionStateStatus.unknown,
            facts: const [],
            evidenceReferences: const [],
            diagnostics: const ['SESSION_STATE_UNKNOWN'],
          ),
          knowledge: emptyKnowledge,
          allowedCapabilityIds: const ['yuxiaji_omen'],
        );

        final result = ReasoningKnowledgeAnswerAdapter.decodeConversationAnswer(
          raw: payload(
            responseKind: 'ANSWER',
            references: const [],
            omittedEvidenceIds: const [],
          ),
          request: toolsRequest,
          knowledge: emptyKnowledge,
        );

        expect(result.isUsable, isFalse);
        expect(
          result.failureCode,
          'REASONING_CONVERSATION_PATH_EXECUTION_MODE_FORBIDDEN',
        );
      },
    );

    test('tools mode cannot fall back to ordinary ANSWER even with an empty capability list', () {
      final emptyKnowledge = knowledge(
        ranked: const [],
        known: const [],
        sources: const [],
      );
      final toolsRequest = ReasoningKnowledgeAnswerAdapter.createRequest(
        requestId: 'request-1',
        sessionId: 7,
        userText: '运行一个工具',
        mode: 'tools',
        sessionState: SessionStateSnapshot(
          sessionId: 7,
          revision: 'rev-1',
          status: SessionStateStatus.unknown,
          facts: const [],
          evidenceReferences: const [],
          diagnostics: const ['SESSION_STATE_UNKNOWN'],
        ),
        knowledge: emptyKnowledge,
        allowedCapabilityIds: const [],
      );

      final result = ReasoningKnowledgeAnswerAdapter.decodeConversationAnswer(
        raw: payload(
          responseKind: 'ANSWER',
          references: const [],
          omittedEvidenceIds: const [],
        ),
        request: toolsRequest,
        knowledge: emptyKnowledge,
      );

      expect(result.isUsable, isFalse);
      expect(
        result.failureCode,
        'REASONING_CONVERSATION_PATH_EXECUTION_MODE_FORBIDDEN',
      );
    });

    test('mode-neutral conversation path rejects action proposals in every non-tool mode', () {
      final context = knowledge(
        ranked: const [],
        known: const [],
        sources: const [],
      );
      final actionProposal = payload(
        responseKind: 'ACTION_PROPOSAL',
        references: const [],
        omittedEvidenceIds: const [],
        proposal: {
          'proposalId': 'proposal-1',
          'capabilityId': 'dosage',
          'arguments': {'value': '1.5', 'unit': '两'},
        },
      );

      for (final mode in ['automatic', 'consultation', 'metaphysics']) {
        final result = ReasoningKnowledgeAnswerAdapter.decodeConversationAnswer(
          raw: actionProposal,
          request: request(context, mode: mode),
          knowledge: context,
        );
        expect(
          result.isUsable,
          isFalse,
          reason: '$mode must never execute tools',
        );
        expect(result.answerText, isEmpty);
        expect(result.sourceIds, isEmpty);
      }
    });

    test('creates an exact one-entry context and resolves its request-local citation', () async {
      await FormulaRepository.load();
      final formula = FormulaRepository.getAll().first;
      final reference = AiContextResolver.buildFormulaContextRef(formula);
      final resolution = AiContextResolver.resolveFormula(ref: reference);
      expect(resolution.isResolved, isTrue);

      const evidenceId = 'context-entry-request-1';
      final context =
          ReasoningKnowledgeAnswerAdapter.createContextualEntryContext(
            entry: resolution.value!,
            evidenceId: evidenceId,
          );
      expect(context.sources, hasLength(1));
      expect(context.sources.single.sourceId, reference.sourceId);
      expect(
        context.sources.single.localBacklink,
        'assets/data/formulas.json#id=${formula.id}',
      );
      expect(context.rankedEvidence, hasLength(1));
      expect(context.rankedEvidence.single.evidenceId, evidenceId);
      expect(context.knownEvidenceIds, [evidenceId]);
      expect(context.modelContextText, contains(formula.name));
      expect(context.modelContextText, contains(formula.components.first.name));
      expect(context.modelContextText, isNot(contains(reference.sourceId)));
      expect(
        context.modelContextText,
        isNot(contains(reference.anchorVersion)),
      );

      final requestValue = request(context);
      expect(requestValue.userText, '用户原始问题');
      expect(requestValue.rankedEvidenceIds, [evidenceId]);
      expect(requestValue.knownEvidenceIds, [evidenceId]);

      final answer = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
        raw: payload(
          references: [evidenceId],
          omittedEvidenceIds: const [],
          segments: [
            '${formula.name}主治${formula.indication}。'
                '${formula.components.map((component) => '${component.name}${component.dosage}${component.role}').join('，')}。'
                '煎服法：${formula.dosage}'
                '禁忌：${formula.contraindication}。'
                '以上为条目解说归纳。',
          ],
        ),
        request: requestValue,
        knowledge: context,
      );
      expect(answer.isUsable, isTrue);
      expect(answer.sourceIds, [reference.sourceId]);
      expect(answer.answerText, isNot(contains(evidenceId)));
      expect(answer.answerText, isNot(contains(reference.sourceId)));
    });

    test(
      'rejects a contextual entry without a request-local evidence ID',
      () async {
        await FormulaRepository.load();
        final formula = FormulaRepository.getAll().first;
        final reference = AiContextResolver.buildFormulaContextRef(formula);
        final resolution = AiContextResolver.resolveFormula(ref: reference);

        expect(
          () => ReasoningKnowledgeAnswerAdapter.createContextualEntryContext(
            entry: resolution.value!,
            evidenceId: '  ',
          ),
          throwsArgumentError,
        );
      },
    );

    test(
      'builds request with exact evidence subset and original user text',
      () {
        final context = knowledge();
        final value = request(context);

        expect(value.userText, '用户原始问题');
        expect(value.requestId, 'request-1');
        expect(value.sessionId, 7);
        expect(value.rankedEvidenceIds, ['evidence-1']);
        expect(value.knownEvidenceIds, ['evidence-1', 'dropped-1']);
      },
    );

    test('decodes response and backfills only referenced source IDs', () {
      final context = knowledge(
        sources: [source('source-1'), source('source-unused')],
      );
      final result = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
        raw: payload(),
        request: request(context),
        knowledge: context,
      );

      expect(result.isUsable, isTrue);
      expect(result.answerText, contains('基于本地证据的解释'));
      expect(result.answerText, contains('待确认：缺少用户确认'));
      expect(result.answerText, contains('存在冲突：两处资料表述不同'));
      expect(result.sourceIds, ['source-1']);
      expect(result.answerText, isNot(contains('source-1')));
      expect(result.answerText, isNot(contains('evidence-1')));
      expect(result.answerText, isNot(contains('assets/data/test.json')));
    });

    test('resolves Cloud Dispatcher decoded output through App-owned source mapping', () {
      final context = knowledge(
        sources: [source('source-1'), source('source-unused')],
      );
      final requestValue = request(context);
      final decoded = const AiCloudReasoningResponseAdapter().decode(
        completionContent: payload(),
        request: requestValue,
      );

      expect(decoded.isUsable, isTrue);
      final result =
          ReasoningKnowledgeAnswerAdapter.resolveDecodedConversationAnswer(
            decoded: decoded,
            request: requestValue,
            knowledge: context,
          );

      expect(result.isUsable, isTrue);
      expect(result.answerText, contains('基于本地证据的解释'));
      expect(result.sourceIds, ['source-1']);
      expect(result.answerText, isNot(contains('source-1')));
      expect(result.answerText, isNot(contains('evidence-1')));
      expect(result.answerText, isNot(contains('assets/data/test.json')));
    });

    test('typed Cloud result still fails closed when App source cannot be resolved', () {
      final requestContext = knowledge(sources: [source('source-1')]);
      final requestValue = request(requestContext);
      final decoded = const AiCloudReasoningResponseAdapter().decode(
        completionContent: payload(),
        request: requestValue,
      );

      final result =
          ReasoningKnowledgeAnswerAdapter.resolveDecodedConversationAnswer(
            decoded: decoded,
            request: requestValue,
            knowledge: knowledge(sources: [source('other-source')]),
          );

      expect(result.isUsable, isFalse);
      expect(result.failureCode, 'REASONING_RESPONSE_SOURCE_NOT_RESOLVED');
      expect(result.answerText, isEmpty);
      expect(result.sourceIds, isEmpty);
    });

    test('typed Cloud result cannot bypass the tools-mode rejection', () {
      final context = knowledge(sources: [source('source-1')]);
      final normalRequest = request(context);
      final decoded = const AiCloudReasoningResponseAdapter().decode(
        completionContent: payload(),
        request: normalRequest,
      );

      final result =
          ReasoningKnowledgeAnswerAdapter.resolveDecodedConversationAnswer(
            decoded: decoded,
            request: request(context, mode: 'tools'),
            knowledge: context,
          );

      expect(result.isUsable, isFalse);
      expect(
        result.failureCode,
        'REASONING_CONVERSATION_PATH_EXECUTION_MODE_FORBIDDEN',
      );
    });

    test('fails closed on empty, invalid JSON and mismatched request IDs', () {
      final context = knowledge(sources: [source('source-1')]);
      final requestValue = request(context);

      for (final raw in ['', 'not-json', payload(requestId: 'other')]) {
        final result = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
          raw: raw,
          request: requestValue,
          knowledge: context,
        );
        expect(result.isUsable, isFalse);
        expect(result.answerText, isEmpty);
        expect(result.sourceIds, isEmpty);
      }
    });

    test('rejects dropped or unknown evidence IDs and unresolved sources', () {
      final context = knowledge(sources: [source('source-1')]);
      final requestValue = request(context);
      final dropped = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
        raw: payload(references: ['dropped-1']),
        request: requestValue,
        knowledge: context,
      );
      expect(dropped.isUsable, isFalse);
      expect(dropped.failureCode, contains('UNRANKED_EVIDENCE'));

      final unknown = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
        raw: payload(references: ['not-known-in-this-request']),
        request: requestValue,
        knowledge: context,
      );
      expect(unknown.isUsable, isFalse);
      expect(unknown.answerText, isEmpty);

      final unresolvedContext = knowledge(sources: []);
      final unresolved = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
        raw: payload(),
        request: request(unresolvedContext),
        knowledge: unresolvedContext,
      );
      expect(unresolved.isUsable, isFalse);
      expect(unresolved.failureCode, contains('UNRANKED_EVIDENCE'));
    });

    test('rejects internal source IDs, evidence IDs and storage locators in answer text', () {
      final context = knowledge(sources: [source('source-1')]);
      final requestValue = request(context);
      final leakingSegments = [
        ['source-1 是对应条目。'],
        ['evidence-1 支持该结论。'],
        ['来源字段 sourceId: source-1'],
        ['本地路径 assets/data/test.json#id=1'],
      ];

      for (final segments in leakingSegments) {
        final result = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
          raw: payload(segments: segments),
          request: requestValue,
          knowledge: context,
        );
        expect(result.isUsable, isFalse);
        expect(
          result.failureCode,
          'REASONING_RESPONSE_CONTAINS_INTERNAL_PROVENANCE',
        );
        expect(result.answerText, isEmpty);
        expect(result.sourceIds, isEmpty);
      }
    });

    test('rejects an ANSWER with no request-local evidence references', () {
      final context = knowledge(sources: [source('source-1')]);
      final result = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
        raw: payload(references: []),
        request: request(context),
        knowledge: context,
      );
      expect(result.isUsable, isFalse);
      expect(result.failureCode, 'REASONING_RESPONSE_ANSWER_WITHOUT_EVIDENCE');
      expect(result.answerText, isEmpty);
    });

    test('rejects empty response segments and duplicate or unresolvable source mappings', () {
      final context = knowledge(sources: [source('source-1')]);
      final requestValue = request(context);
      final empty = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
        raw: payload(segments: const []),
        request: requestValue,
        knowledge: context,
      );
      expect(empty.isUsable, isFalse);
      expect(empty.failureCode, 'REASONING_RESPONSE_FIELD_INVALID:segments');

      final duplicateEvidenceContext = knowledge(
        ranked: const [
          AssistantKnowledgeEvidenceReference(
            evidenceId: 'evidence-1',
            sourceId: 'source-1',
          ),
          AssistantKnowledgeEvidenceReference(
            evidenceId: 'evidence-2',
            sourceId: 'source-1',
          ),
        ],
        known: const ['evidence-1', 'evidence-2', 'dropped-1'],
        sources: [source('source-1')],
      );
      final duplicateMapped = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
        raw: payload(references: ['evidence-1', 'evidence-2']),
        request: request(duplicateEvidenceContext),
        knowledge: duplicateEvidenceContext,
      );
      expect(duplicateMapped.isUsable, isTrue);
      expect(duplicateMapped.sourceIds, ['source-1']);
    });

    test(
      'rejects action proposals because the learning path has no capabilities',
      () {
        final context = knowledge(sources: [source('source-1')]);
        final result = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
          raw: payload(
            responseKind: 'ACTION_PROPOSAL',
            proposal: {
              'proposalId': 'proposal-1',
              'capabilityId': 'dosage',
              'arguments': {'formulaId': 'formula-1'},
            },
          ),
          request: request(context),
          knowledge: context,
        );

        expect(result.isUsable, isFalse);
        expect(
          result.failureCode,
          'REASONING_RESPONSE_CAPABILITY_NOT_REGISTERED',
        );
      },
    );

    test('classifies truncated JSON as parse failure and yields no answer', () {
      final context = knowledge();
      final requestValue = request(context);
      final result = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
        raw: payload().substring(0, 24),
        request: requestValue,
        knowledge: context,
      );

      expect(result.isUsable, isFalse);
      expect(result.failureCode, 'REASONING_RESPONSE_INVALID_JSON');
      expect(result.answerText, isEmpty);
      expect(result.sourceIds, isEmpty);
      expect(result.rawDiagnostics['requestId'], requestValue.requestId);
      expect(result.rawDiagnostics['truncationAssessment'], 'UNKNOWN');
      expect(
        result.rawDiagnostics['truncationHint'],
        'NON_CLOSING_LAST_CHARACTER',
      );
    });

    test(
      'classifies r25-style at-cap truncated JSON as truncation and keeps raw parse diagnostics',
      () {
        final context = knowledge();
        final requestValue = request(context);
        // r25 1efe5939 / r24: model wrote unclosed JSON and kept emitting
        // trailing whitespace until decodeTokens reached maxOutputToken 1024.
        final raw =
            '{"schemaVersion":1,"requestId":"${requestValue.requestId}",'
            '"responseKind":"ANSWER","segments":["未完成的方剂回答"]'
            '${' \n' * 60}';
        final result = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
          raw: raw,
          request: requestValue,
          knowledge: context,
          generationBoundary: const ReasoningGenerationBoundary(
            decodeTokens: 1024,
            maxOutputTokens: 1024,
            decodeAtCap: true,
            finishReason: 'UNKNOWN',
          ),
        );

        expect(result.isUsable, isFalse);
        expect(
          result.failureCode,
          'REASONING_RESPONSE_TRUNCATED_AT_OUTPUT_CAP',
        );
        // The original parse failure stays visible in the diagnostics list.
        expect(
          result.decodeResult.diagnostics,
          [
            'REASONING_RESPONSE_TRUNCATED_AT_OUTPUT_CAP',
            'REASONING_RESPONSE_INVALID_JSON',
          ],
        );
        expect(result.answerText, isEmpty);
        expect(result.sourceIds, isEmpty);
        expect(result.rawDiagnostics['requestId'], requestValue.requestId);
        expect(result.rawDiagnostics['decodeTokens'], 1024);
        expect(result.rawDiagnostics['maxOutputTokens'], 1024);
        expect(result.rawDiagnostics['decodeAtCap'], isTrue);
        expect(result.rawDiagnostics['finishReason'], 'UNKNOWN');
        expect(
          result.rawDiagnostics['originalFailureCode'],
          'REASONING_RESPONSE_INVALID_JSON',
        );
        expect(
          result.rawDiagnostics['truncationAssessment'],
          'TRUNCATED_AT_OUTPUT_CAP',
        );
        expect(result.rawDiagnostics['endsWithClosingBrace'], isFalse);
        expect(result.rawDiagnostics['trailingWhitespaceLength'], 120);
        expect(
          result.rawDiagnostics['parseOffset'],
          result.rawDiagnostics['trimmedLength'],
        );
        expect(result.rawDiagnostics['parseErrorKind'], contains('end of input'));
        expect(result.rawDiagnostics.toString(), isNot(contains('未完成的方剂回答')));
        expect(
          ReasoningKnowledgeAnswerAdapter.failureCategory(result.failureCode),
          ReasoningFailureCategory.jsonParse,
        );
        expect(
          ReasoningKnowledgeAnswerAdapter.isRecoverableFailureCode(
            result.failureCode,
          ),
          isTrue,
        );
      },
    );

    test(
      'keeps trailing-whitespace unclosed JSON below the cap as INVALID_JSON',
      () {
        final context = knowledge();
        final requestValue = request(context);
        final raw =
            '{"schemaVersion":1,"requestId":"${requestValue.requestId}",'
            '"segments":["未完成"]${' ' * 40}';
        final result = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
          raw: raw,
          request: requestValue,
          knowledge: context,
          generationBoundary: const ReasoningGenerationBoundary(
            decodeTokens: 474,
            maxOutputTokens: 1024,
            decodeAtCap: false,
            finishReason: 'UNKNOWN',
          ),
        );

        expect(result.isUsable, isFalse);
        expect(result.failureCode, 'REASONING_RESPONSE_INVALID_JSON');
        expect(result.decodeResult.diagnostics, [
          'REASONING_RESPONSE_INVALID_JSON',
        ]);
        expect(result.rawDiagnostics['decodeAtCap'], isFalse);
        expect(result.rawDiagnostics['decodeTokens'], 474);
        expect(result.rawDiagnostics['maxOutputTokens'], 1024);
        expect(result.rawDiagnostics['finishReason'], 'UNKNOWN');
        expect(
          result.rawDiagnostics['originalFailureCode'],
          'REASONING_RESPONSE_INVALID_JSON',
        );
        expect(
          result.rawDiagnostics['truncationAssessment'],
          'NOT_AT_OUTPUT_CAP',
        );
        expect(result.rawDiagnostics['likelyTruncated'], isTrue);
        expect(result.rawDiagnostics['trailingWhitespaceLength'], 40);
      },
    );

    test(
      'keeps complete JSON usable even when Native reports decoding reached the cap',
      () {
        final context = knowledge();
        final result = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
          raw: payload(),
          request: request(context),
          knowledge: context,
          generationBoundary: const ReasoningGenerationBoundary(
            decodeTokens: 1024,
            maxOutputTokens: 1024,
            decodeAtCap: true,
            finishReason: 'UNKNOWN',
          ),
        );

        expect(result.isUsable, isTrue);
        expect(result.failureCode, isNull);
        expect(result.rawDiagnostics, isEmpty);
        expect(result.answerText, contains('基于本地证据的解释'));
      },
    );

    test(
      'classifies a missing required field as schema, not JSON parse or truncation',
      () {
        final context = knowledge();
        final requestValue = request(context);
        final missingSegments = jsonDecode(payload()) as Map<String, Object?>;
        missingSegments.remove('segments');
        final result = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
          raw: jsonEncode(missingSegments),
          request: requestValue,
          knowledge: context,
          generationBoundary: const ReasoningGenerationBoundary(
            decodeTokens: 1024,
            maxOutputTokens: 1024,
            decodeAtCap: true,
            finishReason: 'UNKNOWN',
          ),
        );

        expect(result.isUsable, isFalse);
        expect(
          result.failureCode,
          'REASONING_RESPONSE_REQUIRED_FIELD_MISSING:segments',
        );
        expect(
          ReasoningKnowledgeAnswerAdapter.failureCategory(result.failureCode),
          ReasoningFailureCategory.schema,
        );
        expect(result.rawDiagnostics, isEmpty);
      },
    );

    test(
      'classifies an empty model reply as recoverable output failure with diagnostics',
      () {
        final context = knowledge();
        final requestValue = request(context);
        final result = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
          raw: '  \n\t ',
          request: requestValue,
          knowledge: context,
          generationBoundary: const ReasoningGenerationBoundary(
            decodeTokens: 1024,
            maxOutputTokens: 1024,
            decodeAtCap: true,
            finishReason: 'UNKNOWN',
          ),
        );

        expect(result.isUsable, isFalse);
        expect(result.failureCode, 'EMPTY_MODEL_RESPONSE');
        expect(
          ReasoningKnowledgeAnswerAdapter.failureCategory(result.failureCode),
          ReasoningFailureCategory.jsonParse,
        );
        expect(
          ReasoningKnowledgeAnswerAdapter.isRecoverableFailureCode(
            result.failureCode,
          ),
          isTrue,
        );
        expect(result.rawDiagnostics['requestId'], requestValue.requestId);
        expect(result.rawDiagnostics['rawLength'], 5);
        expect(result.rawDiagnostics['trimmedLength'], 0);
        expect(result.rawDiagnostics['whitespaceCharacterCount'], 5);
        expect(result.rawDiagnostics['lastCharCategory'], 'EMPTY');
        expect(
          result.rawDiagnostics['truncationAssessment'],
          'EMPTY_AT_OUTPUT_CAP',
        );
        expect(result.rawDiagnostics['truncationHint'], 'EMPTY_OUTPUT');
        expect(result.rawDiagnostics['likelyTruncated'], isFalse);
        expect(result.rawDiagnostics['decodeAtCap'], isTrue);
        expect(result.rawDiagnostics['finishReason'], 'UNKNOWN');
        expect(
          result.rawDiagnostics['originalFailureCode'],
          'EMPTY_MODEL_RESPONSE',
        );
      },
    );

    test(
      'invalid json diagnostics locate whitespace padding without logging text',
      () {
        final raw =
            '{"schemaVersion":1,"requestId":"r18","responseKind":"ANSWER",'
            '"segments":["未完成${' \n' * 60}';
        final diagnostics =
            ReasoningKnowledgeAnswerAdapter.invalidJsonDiagnostics(raw);

        expect(diagnostics['rawLength'], raw.length);
        expect(diagnostics['leadingWhitespaceLength'], 0);
        expect(diagnostics['trailingWhitespaceLength'], 120);
        expect(diagnostics['whitespaceCharacterCount'], 120);
        expect(diagnostics['endsWithClosingBrace'], isFalse);
        expect(diagnostics['likelyTruncated'], isTrue);
        expect(diagnostics.toString(), isNot(contains('未完成')));
      },
    );

    test(
      'classifies protocol field/type failures without producing an answer',
      () {
        final context = knowledge();
        final requestValue = request(context);

        final wrongStatus = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
          raw: payload(status: 'INSUFFICIENT_EVIDENCE'),
          request: requestValue,
          knowledge: context,
        );
        expect(wrongStatus.isUsable, isFalse);
        expect(
          wrongStatus.failureCode,
          'REASONING_RESPONSE_KIND_STATUS_MISMATCH',
        );

        final invalidSegments =
            ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
              raw: payload(segments: const []),
              request: requestValue,
              knowledge: context,
            );
        expect(invalidSegments.isUsable, isFalse);
        expect(
          invalidSegments.failureCode,
          'REASONING_RESPONSE_FIELD_INVALID:segments',
        );
      },
    );

    test(
      'classifies evidence-reference failures (unranked and omitted-unknown)',
      () {
        final context = knowledge();
        final requestValue = request(context);

        final unranked = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
          raw: payload(references: const ['dropped-1']),
          request: requestValue,
          knowledge: context,
        );
        expect(unranked.isUsable, isFalse);
        expect(
          unranked.failureCode,
          'REASONING_RESPONSE_UNRANKED_EVIDENCE_REFERENCE:dropped-1',
        );

        final omittedUnknown = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
          raw: payload(omittedEvidenceIds: const ['not-known']),
          request: requestValue,
          knowledge: context,
        );
        expect(omittedUnknown.isUsable, isFalse);
        expect(
          omittedUnknown.failureCode,
          'REASONING_RESPONSE_UNKNOWN_OMITTED_EVIDENCE:not-known',
        );
      },
    );

    test('learning mode with empty ranked evidence forbids ANSWER and accepts INSUFFICIENT_EVIDENCE', () {
      final context = knowledge(
        ranked: const [],
        known: const [],
        sources: const [],
      );
      final requestValue = request(context, mode: 'learning');

      final emptyAnswer = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
        raw: payload(references: const [], omittedEvidenceIds: const []),
        request: requestValue,
        knowledge: context,
      );
      expect(emptyAnswer.isUsable, isFalse);
      expect(
        emptyAnswer.failureCode,
        'REASONING_RESPONSE_ANSWER_WITHOUT_EVIDENCE',
      );

      final insufficient = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
        raw: payload(
          responseKind: 'INSUFFICIENT_EVIDENCE',
          status: 'INSUFFICIENT_EVIDENCE',
          references: const [],
          segments: const ['当前没有可引用的本地证据。'],
          omittedEvidenceIds: const [],
        ),
        request: requestValue,
        knowledge: context,
      );
      expect(insufficient.isUsable, isTrue);
      expect(insufficient.answerText, contains('当前没有可引用的本地证据。'));
    });

    test('classifies recoverable output failures separately from internal protocol failures', () {
      expect(
        ReasoningKnowledgeAnswerAdapter.isRecoverableFailureCode(
          'REASONING_RESPONSE_INVALID_JSON',
        ),
        isTrue,
      );
      expect(
        ReasoningKnowledgeAnswerAdapter.isRecoverableFailureCode(
          'REASONING_RESPONSE_ANSWER_WITHOUT_EVIDENCE',
        ),
        isTrue,
      );
      expect(
        ReasoningKnowledgeAnswerAdapter.isRecoverableFailureCode(
          'REASONING_RESPONSE_FIELD_INVALID:responseKind',
        ),
        isTrue,
      );
      expect(
        ReasoningKnowledgeAnswerAdapter.isRecoverableFailureCode(
          'REASONING_RESPONSE_UNRANKED_EVIDENCE_REFERENCE:dropped-1',
        ),
        isTrue,
      );
      expect(
        ReasoningKnowledgeAnswerAdapter.isRecoverableFailureCode(
          'REASONING_RESPONSE_TRUNCATED_AT_OUTPUT_CAP',
        ),
        isTrue,
      );
      expect(
        ReasoningKnowledgeAnswerAdapter.isRecoverableFailureCode(
          'EMPTY_MODEL_RESPONSE',
        ),
        isTrue,
      );
      expect(
        ReasoningKnowledgeAnswerAdapter.isRecoverableFailureCode(
          'REASONING_RESPONSE_REQUEST_ID_MISMATCH',
        ),
        isFalse,
      );
      expect(
        ReasoningKnowledgeAnswerAdapter.isRecoverableFailureCode(
          'REASONING_RESPONSE_DECODE_BINDING_MISMATCH',
        ),
        isFalse,
      );
    });

    test('classifies all four structured rejection categories explicitly', () {
      expect(
        ReasoningKnowledgeAnswerAdapter.failureCategory(
          'REASONING_RESPONSE_INVALID_JSON',
        ),
        ReasoningFailureCategory.jsonParse,
      );
      expect(
        ReasoningKnowledgeAnswerAdapter.failureCategory(
          'REASONING_RESPONSE_ROOT_NOT_OBJECT',
        ),
        ReasoningFailureCategory.jsonParse,
      );
      expect(
        ReasoningKnowledgeAnswerAdapter.failureCategory(
          'REASONING_RESPONSE_TRUNCATED_AT_OUTPUT_CAP',
        ),
        ReasoningFailureCategory.jsonParse,
      );
      expect(
        ReasoningKnowledgeAnswerAdapter.failureCategory(
          'EMPTY_MODEL_RESPONSE',
        ),
        ReasoningFailureCategory.jsonParse,
      );
      expect(
        ReasoningKnowledgeAnswerAdapter.failureCategory(
          'REASONING_RESPONSE_FIELD_INVALID:segments',
        ),
        ReasoningFailureCategory.schema,
      );
      expect(
        ReasoningKnowledgeAnswerAdapter.failureCategory(
          'REASONING_RESPONSE_REQUIRED_FIELD_MISSING:segments',
        ),
        ReasoningFailureCategory.schema,
      );
      expect(
        ReasoningKnowledgeAnswerAdapter.failureCategory(
          'REASONING_RESPONSE_KIND_STATUS_MISMATCH',
        ),
        ReasoningFailureCategory.schema,
      );
      expect(
        ReasoningKnowledgeAnswerAdapter.failureCategory(
          'REASONING_RESPONSE_ANSWER_WITHOUT_EVIDENCE',
        ),
        ReasoningFailureCategory.evidence,
      );
      expect(
        ReasoningKnowledgeAnswerAdapter.failureCategory(
          'REASONING_RESPONSE_UNRANKED_EVIDENCE_REFERENCE:dropped-1',
        ),
        ReasoningFailureCategory.evidence,
      );
      expect(
        ReasoningKnowledgeAnswerAdapter.failureCategory(
          'REASONING_RESPONSE_UNKNOWN_OMITTED_EVIDENCE:not-known',
        ),
        ReasoningFailureCategory.evidence,
      );
      expect(
        ReasoningKnowledgeAnswerAdapter.failureCategory(
          'REASONING_RESPONSE_EVIDENCE_BINDING_INVALID',
        ),
        ReasoningFailureCategory.evidence,
      );
      expect(
        ReasoningKnowledgeAnswerAdapter.failureCategory(
          'REASONING_RESPONSE_DECODE_BINDING_MISMATCH',
        ),
        ReasoningFailureCategory.internalProtocolBinding,
      );
      expect(
        ReasoningKnowledgeAnswerAdapter.failureCategory(
          'REASONING_RESPONSE_REQUEST_ID_MISMATCH',
        ),
        ReasoningFailureCategory.internalProtocolBinding,
      );
      expect(
        ReasoningKnowledgeAnswerAdapter.failureCategory(
          'REASONING_RESPONSE_EVIDENCE_SOURCE_MAPPING_MISSING',
        ),
        ReasoningFailureCategory.internalProtocolBinding,
      );
      expect(
        ReasoningKnowledgeAnswerAdapter.failureCategory(
          'REASONING_RESPONSE_SOURCE_NOT_RESOLVED',
        ),
        ReasoningFailureCategory.internalProtocolBinding,
      );
      expect(
        ReasoningKnowledgeAnswerAdapter.failureCategory(null),
        ReasoningFailureCategory.internalProtocolBinding,
      );
    });

    group('contextual formula interpretation quality', () {
      Future<
        ({
          AssistantKnowledgeContextResult context,
          ReasoningRequest requestValue,
          String evidenceId,
          AiResolvedKnowledgeEntry entry,
          String deepIntent,
        })
      >
      contextualFormula(
        String name, {
        List<Map<String, String>>? relatedClauses,
      }) async {
        await FormulaRepository.load();
        final formula = FormulaRepository.getByName(name);
        expect(formula, isNotNull, reason: 'Missing bundled formula $name');
        final ref = AiContextResolver.buildFormulaContextRef(formula!);
        final clauses =
            relatedClauses ??
            await FormulaClassicContextService.loadForFormula(name);
        final resolution = AiContextResolver.resolveFormula(
          ref: ref,
          relatedClassicClauses: clauses,
        );
        expect(resolution.isResolved, isTrue);
        final entry = resolution.value!;
        const evidenceId = 'context-entry-formula-quality';
        final context =
            ReasoningKnowledgeAnswerAdapter.createContextualEntryContext(
              entry: entry,
              evidenceId: evidenceId,
            );
        final deepIntent =
            AiContextPromptBuilder.buildKnowledgeEntryInterpretationIntent(
              entry: entry,
            );
        return (
          context: context,
          requestValue: request(context, userText: deepIntent),
          evidenceId: evidenceId,
          entry: entry,
          deepIntent: deepIntent,
        );
      }

      /// Reads the real bundled 宋本 301 clause for the second benchmark
      /// formula through the production classic-clause resolver (the synced
      /// 宋本 wording is 麻黄细辛「附子汤」). This exercises the classic-quote
      /// gate with real evidence instead of fabricating a clause.
      Future<Map<String, String>> realMahuangClassicClause() async {
        final clauses = await FormulaClassicContextService.loadForFormula(
          '麻黄附子细辛汤',
        );
        expect(clauses, isNotEmpty);
        final clause = clauses.first;
        expect(clause['book'], '伤寒论');
        expect(clause['quote'], contains('主之'));
        return clause;
      }

      ReasoningKnowledgeAnswerResult decodeSegments(
        ({
          AssistantKnowledgeContextResult context,
          ReasoningRequest requestValue,
          String evidenceId,
          AiResolvedKnowledgeEntry entry,
          String deepIntent,
        })
        fixture,
        List<String> segments, {
        String? userText,
      }) => ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
        raw: payload(
          references: [fixture.evidenceId],
          omittedEvidenceIds: const [],
          segments: segments,
        ),
        request: userText == null
            ? fixture.requestValue
            : request(fixture.context, userText: userText),
        knowledge: fixture.context,
      );

      const guizhiDeepFirst =
          '桂枝汤为太阳中风解表剂，主治发热、汗出、恶风、脉缓。古籍原文：太阳中风，阳浮而阴弱，阳浮者热自发，阴弱者汗自出，啬啬恶寒，淅淅恶风，翕翕发热，鼻鸣干呕，桂枝汤主之。';
      const guizhiDeepSecond =
          '桂枝三两壮心阳、发汗解肌，芍药三两敛阴和营，生姜三两温胃散寒，大枣十二枚补脾生津，炙甘草二两调和诸药，桂枝芍药等量相配、一散一收（AI归纳）。水七升微火煮取三升，温服一升。酒客、吐家及脉浮紧无汗者不可与。讲稿观点：白芍助静脉回流；加减未载（UNKNOWN）。';
      const mahuangDeepFirst =
          '麻黄附子细辛汤为少阴病始得之、反发热、脉沉者的太少两感方。条文：「少阴病」始得之，反发热，脉沉者，麻黄细辛「附子汤」主之。';
      const mahuangDeepSecond =
          '麻黄二两发汗解表，细辛二两温经散寒化饮，炮附子一枚温经助阳；麻黄细辛等量相配，附子一枚为温里主药，三药合力表里双解（AI归纳）。水一斗先煮麻黄减二升去上沫，内诸药煮取三升，温服一升，日三服。少阴病久、阳气已衰者不可发汗。讲稿观点：三药合力；加减未载（UNKNOWN）。';

      test(
        'labels lecture commentary separately and appends a coverage checklist',
        () async {
          final fixture = await contextualFormula('桂枝汤');
          final modelContext = fixture.context.modelContextText;
          expect(fixture.context.formulaInterpretation, isNotNull);
          expect(
            fixture.context.formulaInterpretation!.components.map(
              (component) => component.name,
            ),
            containsAll(['桂枝', '芍药', '生姜', '大枣', '炙甘草']),
          );
          expect(
            fixture.context.formulaInterpretation!.classicQuotes,
            isNotEmpty,
          );
          expect(modelContext, contains('讲稿整理观点（非古籍原文）：'));
          expect(modelContext, contains('古籍原文（经典原文）'));
          expect(modelContext, contains('【本轮必达要点】'));
          expect(modelContext, contains('必标「讲稿观点（非古籍原文）」'));
          expect(modelContext, contains('讲稿观点：MISSING'));
          expect(modelContext, contains('「剂量比例」按原单位逐味说明'));
          expect(modelContext, contains('「配伍」/方义/君臣佐使须标（AI归纳）'));
          expect(modelContext, contains('AI归纳'));
          expect(modelContext, contains('古籍原文：MISSING'));
          expect(modelContext, contains('加减'));
          expect(modelContext, contains('UNKNOWN/MISSING'));
          expect(fixture.deepIntent, contains('深入解读'));
          // The two-segment r19 checklist keeps the required coverage while
          // naming each segment and the 200-character sentence boundary.
          // ~1000 characters stays inside the measured 4096-token window.
          expect(modelContext, contains('两段各不超过200字'));
          expect(modelContext, contains('句末收尾'));
          expect(modelContext, contains('不得写到一半被截断'));
          // Lecture attribution is mandatory now, never an optional omission.
          expect(modelContext, isNot(contains('可选补充')));
          expect(modelContext, isNot(contains('优先省略可选讲稿观点')));
          expect(modelContext.length, lessThanOrEqualTo(1000));
        },
      );

      test(
        'labels lecture-derived fields for non-formula contextual entries',
        () async {
          await HerbRepository.load();
          final herb = HerbRepository.getAll().first;
          final herbRef = AiContextResolver.buildHerbContextRef(herb);
          final herbResolution = AiContextResolver.resolveHerb(ref: herbRef);
          expect(herbResolution.isResolved, isTrue);
          final herbContext =
              ReasoningKnowledgeAnswerAdapter.createContextualEntryContext(
                entry: herbResolution.value!,
                evidenceId: 'context-entry-herb',
              );
          expect(herbContext.formulaInterpretation, isNull);
          expect(herbContext.modelContextText, contains('【字段归属】'));
          expect(herbContext.modelContextText, contains('niNote'));
          expect(herbContext.modelContextText, contains('讲稿观点'));
          expect(herbContext.modelContextText, contains('不得写成古籍原文'));
          expect(herbContext.modelContextText, isNot(contains(herbRef.sourceId)));

          final meridianRef = AiContextResolver.buildMeridianContextRef(
            meridian: '太阳',
          );
          final meridianResolution =
              AiContextResolver.resolveMeridianKnowledgeEntry(ref: meridianRef);
          expect(meridianResolution.isResolved, isTrue);
          final meridianContext =
              ReasoningKnowledgeAnswerAdapter.createContextualEntryContext(
                entry: meridianResolution.value!,
                evidenceId: 'context-entry-meridian',
              );
          expect(meridianContext.formulaInterpretation, isNull);
          expect(meridianContext.modelContextText, contains('【字段归属】'));
          expect(meridianContext.modelContextText, contains('classicText'));
          expect(meridianContext.modelContextText, contains('niNote'));
          expect(meridianContext.modelContextText, contains('讲稿观点'));
          expect(
            meridianContext.modelContextText,
            isNot(contains(meridianRef.sourceId)),
          );

          final neijingEntry = kNeijingEntries.first;
          final neijingRef =
              AiContextResolver.buildNeijingEntryContextRef(neijingEntry);
          final neijingResolution =
              AiContextResolver.resolveNeijingEntry(ref: neijingRef);
          expect(neijingResolution.isResolved, isTrue);
          final neijingContext =
              ReasoningKnowledgeAnswerAdapter.createContextualEntryContext(
                entry: neijingResolution.value!,
                evidenceId: 'context-entry-neijing',
              );
          expect(neijingContext.formulaInterpretation, isNull);
          expect(neijingContext.modelContextText, contains('【字段归属】'));
          expect(neijingContext.modelContextText, contains('original'));
          expect(neijingContext.modelContextText, contains('nishi'));
          expect(neijingContext.modelContextText, contains('讲稿观点'));

          // Acupoint and acupuncture entries nest their data under `entry`;
          // the attribution must name the real JSON keys so the model can map
          // lecture-derived fields (clinicalNotes/source) correctly.
          await AcupointRepository.load();
          final acupoint = AcupointRepository.getAll().first;
          final acupointRef = AiContextResolver.buildAcupointContextRef(
            acupoint: acupoint,
          );
          final acupointResolution = AiContextResolver.resolveAcupoint(
            ref: acupointRef,
          );
          expect(acupointResolution.isResolved, isTrue);
          final acupointContext =
              ReasoningKnowledgeAnswerAdapter.createContextualEntryContext(
                entry: acupointResolution.value!,
                evidenceId: 'context-entry-acupoint',
              );
          expect(acupointContext.formulaInterpretation, isNull);
          expect(acupointContext.modelContextText, contains('【字段归属】'));
          expect(acupointContext.modelContextText, contains('entry 内'));
          expect(acupointContext.modelContextText, contains('needling'));
          expect(acupointContext.modelContextText, contains('clinicalNotes'));
          expect(
            acupointContext.modelContextText,
            isNot(contains(acupointRef.sourceId)),
          );

          await AcupunctureRepository.load();
          final acupunctureCategory = AcupunctureRepository.getAll().singleWhere(
            (item) => item.id == '01',
          );
          final acupunctureEntry = acupunctureCategory.entries.singleWhere(
            (item) => item.id == 1,
          );
          final acupunctureRef =
              AiContextResolver.buildAcupunctureEntryContextRef(
                categoryId: acupunctureCategory.id,
                entry: acupunctureEntry,
              );
          final acupunctureResolution =
              AiContextResolver.resolveAcupunctureEntry(ref: acupunctureRef);
          expect(acupunctureResolution.isResolved, isTrue);
          final acupunctureContext =
              ReasoningKnowledgeAnswerAdapter.createContextualEntryContext(
                entry: acupunctureResolution.value!,
                evidenceId: 'context-entry-acupuncture',
              );
          expect(acupunctureContext.formulaInterpretation, isNull);
          expect(acupunctureContext.modelContextText, contains('【字段归属】'));
          expect(acupunctureContext.modelContextText, contains('entry 内'));
          expect(acupunctureContext.modelContextText, contains('acupoints'));
          expect(acupunctureContext.modelContextText, contains('source'));
        },
      );

      test(
        'keeps 麻黄附子细辛汤 benchmark on real data without inventing a clause',
        () async {
          final fixture = await contextualFormula('麻黄附子细辛汤');
          final modelContext = fixture.context.modelContextText;
          expect(modelContext, contains('麻黄附子细辛汤'));
          expect(
            fixture.context.formulaInterpretation!.components.map(
              (component) => component.name,
            ),
            containsAll(['麻黄', '细辛', '炮附子']),
          );
          expect(modelContext, contains('炮附子（一枚；温经助阳）'));
          expect(modelContext, contains('少阴病，始得之，反发热，脉沉者'));
          if (fixture.context.formulaInterpretation!.classicQuotes.isEmpty) {
            expect(modelContext, contains('本条未附古籍原文'));
            expect(modelContext, contains('不得补造原文或出处'));
          }
          expect(modelContext.length, lessThanOrEqualTo(1000));
        },
      );

      test('rejects the r16 vague and unattributed formula answers', () async {
        final guizhi = await contextualFormula('桂枝汤');
        final guizhiResult = decodeSegments(guizhi, [
          '桂枝汤定位为太阳中风的解表剂，其证候依据为阳浮阴弱，表现为发热、汗出、恶风、脉缓等症状。经典原文指出，阳浮者热自发，阴弱者汗自出，啬啬恶寒，淅淅恶风，翕翕发热，鼻鸣，干呕者，主之。',
          '整体组方结构上，桂枝汤以桂枝壮心阳为核心，配以芍药敛阴和营，生姜温胃散寒，大枣补脾生津，炙甘草调和诸药。药物间配伍逻辑在于调和营卫，桂枝发汗解肌，芍药让静脉回流加速，生姜刺激肠胃，大枣补津液，炙甘草解百毒，共同达到调和阴阳的目的，故被誉为群方之魁。',
        ]);
        expect(guizhiResult.isUsable, isFalse);
        expect(
          guizhiResult.failureCode,
          'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
        );

        final mahuang = await contextualFormula('麻黄附子细辛汤');
        final mahuangResult = decodeSegments(mahuang, [
          '麻黄附子细辛汤定位为少阴病解表剂，主治少阴病始得反发热脉沉者。其组方结构为三药合力，表里双解。麻黄（二两）负责发汗解表寒；炮附子（一枚）负责温经助阳；细辛（二两）负责温经散寒化饮。',
          '药物配伍逻辑上，麻黄与细辛共同温经散寒，而附子则侧重于温里阳气。三者结合，既能解表寒邪，又能温煦里阳，达到表里兼顾的治疗目的。剂量上，麻黄与细辛的用量均为二两，比例相等，而附子仅用一枚，体现了其作为温里药的特定作用和相对用量结构。',
        ]);
        expect(mahuangResult.isUsable, isFalse);
        expect(
          mahuangResult.failureCode,
          'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
        );
      });

      test(
        'rejects positioning-only and dosage-free vague answers as incomplete',
        () async {
          final fixture = await contextualFormula('桂枝汤');
          final positioningOnly = decodeSegments(fixture, [
            '桂枝汤是太阳中风的解表方剂，整体结构严谨。',
          ]);
          expect(positioningOnly.isUsable, isFalse);
          expect(
            positioningOnly.failureCode,
            'REASONING_RESPONSE_FORMULA_INTERPRETATION_INCOMPLETE',
          );

          final missingDosage = decodeSegments(fixture, [
            '桂枝汤为太阳中风解表剂，主治发热、汗出、恶风、脉缓。古籍原文：太阳中风，阳浮而阴弱，阳浮者热自发，阴弱者汗自出，啬啬恶寒，淅淅恶风，翕翕发热，鼻鸣干呕，桂枝汤主之。',
            '桂枝壮心阳、发汗解肌，芍药敛阴和营，生姜温胃散寒，大枣补脾生津，炙甘草调和诸药。水七升微火煮取三升，温服一升，啜热稀粥并温覆取微汗。脉浮紧、发热汗不出者及酒客、吐家不可与。',
          ]);
          expect(missingDosage.isUsable, isFalse);
          expect(
            missingDosage.failureCode,
            'REASONING_RESPONSE_FORMULA_INTERPRETATION_INCOMPLETE',
          );

          final missingSharedDosage = decodeSegments(fixture, [
            '桂枝汤为太阳中风解表剂，主治发热、汗出、恶风、脉缓。古籍原文：太阳中风，阳浮而阴弱，阳浮者热自发，阴弱者汗自出，啬啬恶寒，淅淅恶风，翕翕发热，鼻鸣干呕，桂枝汤主之。',
            '桂枝壮心阳、发汗解肌，芍药敛阴和营，生姜温胃散寒，大枣十二枚补脾生津，炙甘草二两调和诸药。水七升微火煮取三升，温服一升，啜热稀粥并温覆取微汗。脉浮紧、发热汗不出者及酒客、吐家不可与。',
          ]);
          expect(missingSharedDosage.isUsable, isFalse);
          expect(
            missingSharedDosage.failureCode,
            'REASONING_RESPONSE_FORMULA_INTERPRETATION_INCOMPLETE',
          );
        },
      );

      test('rejects a field-complete but shallow answer as shallow', () async {
        final fixture = await contextualFormula('桂枝汤');
        final shallow = decodeSegments(fixture, [
          '桂枝汤主治太阳中风：发热、汗出、恶风、脉缓。古籍原文：阳浮而阴弱。桂枝三两壮心阳、发汗解肌，芍药三两敛阴和营，生姜三两温胃散寒，大枣十二枚补脾生津，炙甘草二两调和诸药。水七升煮取三升，酒客不可与。',
        ]);
        expect(shallow.isUsable, isFalse);
        // Structure coverage passed; only depth failed, so schema-valid
        // field listing is no longer mistaken for a qualified explanation.
        expect(
          shallow.failureCode,
          'REASONING_RESPONSE_FORMULA_INTERPRETATION_SHALLOW',
        );
      });

      test(
        'accepts deep evidence-grounded interpretation for both r16 formulas',
        () async {
          final guizhi = await contextualFormula('桂枝汤');
          final guizhiResult = decodeSegments(guizhi, [
            guizhiDeepFirst,
            guizhiDeepSecond,
          ]);
          expect(
            guizhiResult.isUsable,
            isTrue,
            reason: guizhiResult.failureCode,
          );
          expect(guizhiResult.sourceIds, ['formula:guizhi_tang']);
          expect(guizhiResult.answerText, contains('水七升'));
          expect(guizhiResult.answerText, contains('等量相配'));
          expect(guizhiResult.answerText, contains('UNKNOWN'));

          final mahuang = await contextualFormula('麻黄附子细辛汤');
          final mahuangResult = decodeSegments(mahuang, [
            mahuangDeepFirst,
            mahuangDeepSecond,
          ]);
          expect(
            mahuangResult.isUsable,
            isTrue,
            reason: mahuangResult.failureCode,
          );
          expect(mahuangResult.sourceIds, ['formula:mahuang_xi_xin_fuzi_tang']);
          expect(mahuangResult.answerText, contains('不可发汗'));
        },
      );

      test('r18 E4B output (105 chars) still fails the gate for missing content '
          'and passes only after preparation, contraindication, classic quote '
          'and depth are added', () async {
        final fixture = await contextualFormula('桂枝汤');
        const r18First = '桂枝汤定位为太阳病解表剂，主治太阳中风证，表现为发热、汗出、恶风、脉缓等。';
        const r18Second =
            '方中桂枝（三两，壮心阳，发汗解肌）、芍药（三两，敛阴和营）、生姜（三两，温胃散寒）、大枣（十二枚，补脾生津）、炙甘草（二两，调和诸药）。';

        final base = decodeSegments(fixture, [r18First, r18Second]);
        expect(base.isUsable, isFalse);
        // The 105-character reply already covers the formula name,
        // indication, all five doses and all five roles, but the first
        // failing coverage check is 煎服法, followed by 禁忌 and the classic
        // quote. The gate must keep rejecting it: the missing content is
        // required, not a character-cap artifact (2 x 200 chars were
        // available and only ~105 were used).
        expect(
          base.failureCode,
          'REASONING_RESPONSE_FORMULA_INTERPRETATION_INCOMPLETE',
        );

        final withPreparation = decodeSegments(fixture, [
          r18First,
          '$r18Second水七升，微火煮取三升，去滓，温服一升，啜热稀粥，温覆取微汗。',
        ]);
        expect(withPreparation.isUsable, isFalse);
        expect(
          withPreparation.failureCode,
          'REASONING_RESPONSE_FORMULA_INTERPRETATION_INCOMPLETE',
          reason: 'still missing 禁忌 and 古籍原文',
        );

        final withContraindication = decodeSegments(fixture, [
          r18First,
          '$r18Second水七升，微火煮取三升，去滓，温服一升，啜热稀粥，温覆取微汗。'
              '脉浮紧、发热汗不出者及酒客、吐家不可与。',
        ]);
        expect(withContraindication.isUsable, isFalse);
        expect(
          withContraindication.failureCode,
          'REASONING_RESPONSE_FORMULA_INTERPRETATION_INCOMPLETE',
          reason: 'still missing 古籍原文',
        );

        final withClassicQuote = decodeSegments(fixture, [
          '$r18First古籍原文：太阳中风，阳浮而阴弱，阳浮者热自发，阴弱者汗自出，'
              '啬啬恶寒，淅淅恶风，翕翕发热，鼻鸣，干呕者，桂枝汤主之。',
          '$r18Second水七升，微火煮取三升，去滓，温服一升，啜热稀粥，温覆取微汗。'
              '脉浮紧、发热汗不出者及酒客、吐家不可与。',
        ]);
        expect(withClassicQuote.isUsable, isFalse);
        expect(
          withClassicQuote.failureCode,
          'REASONING_RESPONSE_FORMULA_INTERPRETATION_SHALLOW',
          reason: 'structure covered but compatibility/ratio/UNKNOWN absent',
        );

        final complete = decodeSegments(fixture, [
          '$r18First古籍原文：太阳中风，阳浮而阴弱，阳浮者热自发，阴弱者汗自出，'
              '啬啬恶寒，淅淅恶风，翕翕发热，鼻鸣，干呕者，桂枝汤主之。'
              '配伍逻辑上桂枝与芍药等量相配，一散一收（AI归纳）。加减未载（UNKNOWN）。'
              '讲稿观点：五味药调和营卫（非古籍原文）。',
          '$r18Second水七升，微火煮取三升，去滓，温服一升，啜热稀粥，温覆取微汗。'
              '脉浮紧、发热汗不出者及酒客、吐家不可与。',
        ]);
        expect(complete.isUsable, isTrue, reason: complete.failureCode);
      });

      test('accepts the r19 device two-segment answer with attribution and '
          'cross-clause compatibility', () async {
        final fixture = await contextualFormula('桂枝汤');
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
            '配伍逻辑上，桂枝发汗解表，芍药敛阴和营，生姜温胃散寒，三者协同作用（AI归纳）；'
            '大枣补脾生津，炙甘草调和诸药，体现了“调和阴阳第一方”的方义，'
            '讲稿观点认为五味药调和营卫。';

        final accepted = decodeSegments(fixture, [r19Seg0, r19Seg1]);
        expect(accepted.isUsable, isTrue, reason: accepted.failureCode);
        expect(accepted.answerText, contains('讲稿观点'));

        // Removing the attribution exposes the lecture-only wording
        // ("调和营卫") and must still fail closed as an unsupported claim.
        final unattributed = decodeSegments(fixture, [
          r19Seg0,
          r19Seg1.replaceAll('讲稿观点认为', ''),
        ]);
        expect(unattributed.isUsable, isFalse);
        expect(
          unattributed.failureCode,
          'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
        );
      });

      test('requires an explicit uncertainty marker only when the evidence '
          'itself has a missing core field', () async {
        final mahuang = await contextualFormula(
          '麻黄附子细辛汤',
          relatedClauses: const [],
        );
        expect(mahuang.context.formulaInterpretation!.classicQuotes, isEmpty);
        const withoutUnknown =
            '麻黄二两发汗解表，细辛二两温经散寒化饮，炮附子一枚温经助阳；'
            '麻黄细辛等量相配，附子一枚为温里主药，三药合力表里双解。'
            '水一斗先煮麻黄减二升去上沫，内诸药煮取三升，温服一升，日三服。'
            '少阴病久、阳气已衰者不可发汗。讲稿观点：三药合力。';

        // Evidence has no classic clause here, so the answer must not carry
        // the classic quote sentence; it still needs the depth/UNKNOWN check.
        const noClassicFirst =
            '麻黄附子细辛汤为少阴病始得之、反发热、脉沉者的太少两感方。';
        final missingUnknown = decodeSegments(mahuang, [
          noClassicFirst,
          withoutUnknown,
        ]);
        expect(missingUnknown.isUsable, isFalse);
        expect(
          missingUnknown.failureCode,
          'REASONING_RESPONSE_FORMULA_INTERPRETATION_SHALLOW',
        );

        final withUnknown = decodeSegments(mahuang, [
          noClassicFirst,
          '$mahuangDeepSecond古籍原文：MISSING。',
        ]);
        expect(withUnknown.isUsable, isTrue, reason: withUnknown.failureCode);
      });

      test('fails closed when a previous-session sourceId is cited instead of '
          'this turn request-local evidenceId', () async {
        final fixture = await contextualFormula('桂枝汤');
        final stale = ReasoningKnowledgeAnswerAdapter.decodeAndResolve(
          raw: payload(
            references: const ['formula:guizhi_tang'],
            omittedEvidenceIds: const [],
            segments: [guizhiDeepFirst, guizhiDeepSecond],
          ),
          request: fixture.requestValue,
          knowledge: fixture.context,
        );
        expect(stale.isUsable, isFalse);
        expect(
          stale.failureCode,
          'REASONING_RESPONSE_UNRANKED_EVIDENCE_REFERENCE:formula:guizhi_tang',
        );

        final current = decodeSegments(fixture, [
          guizhiDeepFirst,
          guizhiDeepSecond,
        ]);
        expect(current.isUsable, isTrue, reason: current.failureCode);
      });

      test(
        'requires a real classic quote when the resolver supplies one',
        () async {
          final clause = await realMahuangClassicClause();
          final fixture = await contextualFormula(
            '麻黄附子细辛汤',
            relatedClauses: [clause],
          );
          expect(
            fixture.context.formulaInterpretation!.classicQuotes,
            isNotEmpty,
          );
          expect(fixture.context.modelContextText, contains('古籍原文（经典原文）'));
          expect(fixture.context.modelContextText, contains(clause['quote']!));

          final withQuote = decodeSegments(fixture, [
            mahuangDeepFirst,
            mahuangDeepSecond,
          ]);
          expect(withQuote.isUsable, isTrue, reason: withQuote.failureCode);

          final withoutQuote = decodeSegments(fixture, [
            '麻黄附子细辛汤为少阴病始得之、反发热、脉沉者的太少两感方。',
            mahuangDeepSecond,
          ]);
          expect(withoutQuote.isUsable, isFalse);
          expect(
            withoutQuote.failureCode,
            'REASONING_RESPONSE_FORMULA_INTERPRETATION_INCOMPLETE',
          );
        },
      );

      test(
        'applies only evidence grounding to narrow follow-up questions',
        () async {
          final fixture = await contextualFormula('桂枝汤');
          final followUp = decodeSegments(fixture, [
            '脉浮紧、发热、汗不出者不可与；酒客不可与；吐家不可与。',
          ], userText: '桂枝汤的禁忌是什么？');
          expect(followUp.isUsable, isTrue, reason: followUp.failureCode);

          final narrowDeepWording = decodeSegments(fixture, [
            '脉浮紧、发热、汗不出者不可与；酒客不可与；吐家不可与。',
          ], userText: '请深入解读一下桂枝汤的禁忌。');
          expect(
            narrowDeepWording.isUsable,
            isTrue,
            reason: narrowDeepWording.failureCode,
          );

          final fabricatedFollowUp = decodeSegments(fixture, [
            '桂枝9克即可，温服。',
          ], userText: '桂枝汤的禁忌是什么？');
          expect(fabricatedFollowUp.isUsable, isFalse);
          expect(
            fabricatedFollowUp.failureCode,
            'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
          );
        },
      );

      test('rejects fabricated dosage, modern-unit conversion and out-of-evidence formulas', () async {
        final fixture = await contextualFormula('桂枝汤');
        final baseFirst = guizhiDeepFirst;
        const baseSecond =
            '芍药三两敛阴和营，生姜三两温胃散寒，大枣十二枚补脾生津，炙甘草二两调和诸药。水七升微火煮取三升，温服一升，啜热稀粥并温覆取微汗。脉浮紧、发热汗不出者及酒客、吐家不可与。';

        final fabricatedDose = decodeSegments(fixture, [
          baseFirst,
          '桂枝五两壮心阳、发汗解肌，$baseSecond',
        ]);
        expect(fabricatedDose.isUsable, isFalse);
        expect(
          fabricatedDose.failureCode,
          'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
        );

        final modernDose = decodeSegments(fixture, [
          baseFirst,
          '桂枝9克壮心阳、发汗解肌，$baseSecond',
        ]);
        expect(modernDose.isUsable, isFalse);
        expect(
          modernDose.failureCode,
          'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
        );

        final otherFormula = decodeSegments(fixture, [
          '$baseFirst可与小柴胡汤鉴别。',
          '桂枝三两壮心阳、发汗解肌，$baseSecond',
        ]);
        expect(otherFormula.isUsable, isFalse);
        expect(
          otherFormula.failureCode,
          'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
        );
      });

      test(
        'rejects lecture and modern wording attributed to a classic original',
        () async {
          final fixture = await contextualFormula('桂枝汤');
          final misattributed = decodeSegments(fixture, [
            '桂枝汤为太阳中风解表剂，主治发热、汗出、恶风、脉缓。古籍原文指出芍药让静脉回流加速，讲稿观点同此。',
            '桂枝三两壮心阳、发汗解肌，芍药三两敛阴和营，生姜三两温胃散寒，大枣十二枚补脾生津，炙甘草二两调和诸药。水七升微火煮取三升，温服一升，啜热稀粥并温覆取微汗。脉浮紧、发热汗不出者及酒客、吐家不可与。',
          ]);
          expect(misattributed.isUsable, isFalse);
          expect(
            misattributed.failureCode,
            'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
          );

          final analyticAttributedToClassic = decodeSegments(fixture, [
            '桂枝汤为太阳中风解表剂，主治发热、汗出、恶风、脉缓。古籍原文：太阳中风，阳浮而阴弱；古籍原文以桂枝为君药。',
            guizhiDeepSecond,
          ]);
          expect(analyticAttributedToClassic.isUsable, isFalse);
          expect(
            analyticAttributedToClassic.failureCode,
            'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
          );
        },
      );

      test('classifies formula quality failures by cause', () {
        for (final code in const [
          'REASONING_RESPONSE_FORMULA_INTERPRETATION_INCOMPLETE',
          'REASONING_RESPONSE_FORMULA_INTERPRETATION_SHALLOW',
        ]) {
          expect(
            ReasoningKnowledgeAnswerAdapter.failureCategory(code),
            ReasoningFailureCategory.schema,
            reason: code,
          );
        }
        expect(
          ReasoningKnowledgeAnswerAdapter.failureCategory(
            'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
          ),
          ReasoningFailureCategory.evidence,
          reason: '证据接地失败不是结构化协议字段错误',
        );
      });
    });
  });
}
