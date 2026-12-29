import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/reasoning_request.dart';
import 'package:nihaisha_app/models/session_state_snapshot.dart';
import 'package:nihaisha_app/services/reasoning_request_prompt_formatter.dart';

SessionStateSnapshot snapshot({
  int sessionId = 7,
  SessionStateStatus status = SessionStateStatus.restored,
}) => SessionStateSnapshot(
  sessionId: sessionId,
  revision: 'rev-3',
  status: status,
  facts: [
    SessionStateFact(
      factId: 'fact-1',
      key: '主诉',
      value: {
        'text': '用户原话',
        'tags': ['头痛', '怕冷'],
      },
      provenance: SessionFactProvenance.userConfirmed,
      sourceIds: const ['local-session:fact-1'],
    ),
    SessionStateFact(
      factId: 'fact-2',
      key: '推断',
      value: '待确认',
      provenance: SessionFactProvenance.modelInferred,
    ),
  ],
  evidenceReferences: const [
    SessionEvidenceReference(
      sourceId: 'source:existing',
      sourceVersion: 'UNKNOWN',
      evidenceId: 'evidence-old',
    ),
  ],
  activeTaskId: 'task-1',
);

ReasoningExecutionResult successResult() => ReasoningExecutionResult(
  invocationId: 'invoke-1',
  capabilityId: 'dosage',
  status: ReasoningExecutionStatus.succeeded,
  actualArguments: const {'formulaId': 'formula-1'},
  resultValues: const {'result': 'App 计算结果'},
  sourceIds: const ['formula-engine:v1'],
);

ReasoningRequest request({
  List<ReasoningEvidenceReference> ranked = const [
    ReasoningEvidenceReference(
      evidenceId: 'evidence-1',
      sourceId: 'source:one',
    ),
  ],
  List<String> known = const ['evidence-1', 'evidence-dropped'],
  List<ReasoningExecutionResult> results = const [],
  SessionStateSnapshot? session,
  List<String> allowedCapabilities = const [],
  ReasoningAttachmentType? attachmentType,
  bool attachmentPromptGenerated = false,
}) => ReasoningRequest(
  requestId: 'request-123',
  sessionId: 7,
  userText: '  用户原始问题：请解释这段原文。\n不要改写  ',
  mode: allowedCapabilities.isEmpty ? 'learning' : 'tools',
  responseSchemaVersion: 1,
  sessionState: session ?? snapshot(),
  rankedEvidence: ranked,
  knownEvidenceIds: known,
  executionResults: results,
  allowedCapabilityIds: allowedCapabilities,
  attachmentType: attachmentType,
  attachmentPromptGenerated: attachmentPromptGenerated,
);

void main() {
  group('ReasoningRequest', () {
    test('preserves the exact user text and freezes its collections', () {
      final value = request(results: [successResult()]);

      expect(value.userText, '  用户原始问题：请解释这段原文。\n不要改写  ');
      expect(value.sessionId, 7);
      expect(value.rankedEvidenceIds, ['evidence-1']);
      expect(value.knownEvidenceIds, ['evidence-1', 'evidence-dropped']);
      expect(
        () => value.rankedEvidence.add(
          const ReasoningEvidenceReference(
            evidenceId: 'another',
            sourceId: 'source:another',
          ),
        ),
        throwsUnsupportedError,
      );
      expect(
        () => value.knownEvidenceIds.add('another'),
        throwsUnsupportedError,
      );
      expect(
        () => value.executionResults.add(successResult()),
        throwsUnsupportedError,
      );
      expect(
        () => value.rankedEvidence[0] = const ReasoningEvidenceReference(
          evidenceId: 'replace',
          sourceId: 'source:replace',
        ),
        throwsUnsupportedError,
      );
    });

    test('toMap recursively freezes DTO, evidence, session and execution projections', () {
      final value = request(results: [successResult()]);
      final projection = value.toMap();

      expect(() => projection['mode'] = 'changed', throwsUnsupportedError);
      final ranked = projection['rankedEvidence'] as List;
      expect(() => ranked.add(const {}), throwsUnsupportedError);
      expect(
        () => (ranked.single as Map)['sourceId'] = 'changed',
        throwsUnsupportedError,
      );

      final execution = projection['executionResults'] as List;
      expect(() => execution.clear(), throwsUnsupportedError);
      expect(
        () => (execution.single as Map)['capabilityId'] = 'changed',
        throwsUnsupportedError,
      );
      final actualArguments =
          (execution.single as Map)['actualArguments'] as Map;
      expect(
        () => actualArguments['formulaId'] = 'changed',
        throwsUnsupportedError,
      );

      final session = projection['sessionState'] as Map;
      expect(() => session['status'] = 'UNKNOWN', throwsUnsupportedError);
      final facts = session['facts'] as List;
      expect(() => facts.clear(), throwsUnsupportedError);
      expect(
        () => (facts.first as Map)['key'] = 'changed',
        throwsUnsupportedError,
      );
      final nestedValue = (facts.first as Map)['value'] as Map;
      expect(() => nestedValue['text'] = 'changed', throwsUnsupportedError);
      final evidenceReferences = session['evidenceReferences'] as List;
      expect(() => evidenceReferences.clear(), throwsUnsupportedError);
      expect(
        () => (evidenceReferences.first as Map)['sourceId'] = 'changed',
        throwsUnsupportedError,
      );
    });

    test('accepts valid zero-argument deterministic execution results', () {
      final noArgumentResult = ReasoningExecutionResult(
        invocationId: 'invoke-yuxiaji',
        capabilityId: 'yuxiaji_omen',
        status: ReasoningExecutionStatus.succeeded,
        resultValues: const {'当前时辰': '午时', '数据范围': '本地时辰条目'},
        sourceIds: const ['local-data:yuxiaji-omen'],
      );
      final value = request(results: [noArgumentResult]);

      expect(
        value.executionResults.single.status,
        ReasoningExecutionStatus.succeeded,
      );
      expect(value.executionResults.single.actualArguments, isEmpty);
      expect(value.executionResults.single.resultValues, isNotEmpty);
      expect(value.executionResults.single.sourceIds, [
        'local-data:yuxiaji-omen',
      ]);
    });

    test(
      'rejects invalid request identity, session scope and schema version',
      () {
        expect(
          () => ReasoningRequest(
            requestId: ' ',
            sessionId: 7,
            userText: '问题',
            mode: 'learning',
            responseSchemaVersion: 1,
          ),
          throwsArgumentError,
        );
        expect(
          () => request(session: snapshot(sessionId: 8)),
          throwsArgumentError,
        );
        expect(
          () => ReasoningRequest(
            requestId: 'request-1',
            sessionId: 0,
            userText: '问题',
            mode: 'learning',
            responseSchemaVersion: 1,
          ),
          throwsArgumentError,
        );
        expect(
          () => ReasoningRequest(
            requestId: 'request-1',
            sessionId: 7,
            userText: '问题',
            mode: 'learning',
            responseSchemaVersion: 2,
          ),
          throwsArgumentError,
        );
      },
    );

    test('requires ranked IDs to be unique members of known candidates', () {
      expect(
        () => request(
          ranked: const [
            ReasoningEvidenceReference(
              evidenceId: 'missing',
              sourceId: 'source:missing',
            ),
          ],
        ),
        throwsArgumentError,
      );
      expect(
        () => request(
          ranked: const [
            ReasoningEvidenceReference(
              evidenceId: 'evidence-1',
              sourceId: 'source:one',
            ),
            ReasoningEvidenceReference(
              evidenceId: 'evidence-1',
              sourceId: 'source:duplicate',
            ),
          ],
        ),
        throwsArgumentError,
      );
      expect(
        () => request(known: const ['evidence-1', 'evidence-1']),
        throwsArgumentError,
      );
    });

    test(
      'does not expose facts from UNKNOWN or mismatched session snapshots',
      () {
        final unknown = request(
          session: snapshot(status: SessionStateStatus.unknown),
        );
        final unknownMap = unknown.toMap()['sessionState'] as Map;
        expect(unknownMap['facts'], isEmpty);
        expect(unknownMap['evidenceReferences'], isEmpty);
        expect(unknownMap.containsKey('activeTaskId'), isFalse);

        final mismatched = request(
          session: snapshot(status: SessionStateStatus.sessionMismatch),
        );
        final mismatchedMap = mismatched.toMap()['sessionState'] as Map;
        expect(mismatchedMap['facts'], isEmpty);
        expect(mismatchedMap['evidenceReferences'], isEmpty);
        expect(mismatchedMap.containsKey('activeTaskId'), isFalse);
      },
    );

    test(
      'keeps UNKNOWN execution state and rejects unsubstantiated success',
      () {
        final unknown = ReasoningExecutionResult(
          invocationId: 'invoke-unknown',
          capabilityId: 'dosage',
          status: ReasoningExecutionStatus.unknown,
          actualArguments: const {'formulaId': 'formula-1'},
          failureCode: 'EXECUTION_RESULT_LOST',
        );
        final value = request(results: [unknown, successResult()]);
        expect(
          value.executionResults.first.status,
          ReasoningExecutionStatus.unknown,
        );
        expect(value.executionResults.first.toMap()['status'], 'UNKNOWN');

        expect(
          () => ReasoningExecutionResult(
            invocationId: 'invoke-invalid',
            capabilityId: 'dosage',
            status: ReasoningExecutionStatus.succeeded,
            actualArguments: const {'formulaId': 'formula-1'},
          ),
          throwsArgumentError,
        );
        expect(
          () => ReasoningExecutionResult(
            invocationId: 'invoke-invalid',
            capabilityId: 'dosage',
            status: ReasoningExecutionStatus.notStarted,
            resultValues: const {'result': '伪结果'},
          ),
          throwsArgumentError,
        );
        expect(
          () => ReasoningExecutionResult(
            invocationId: 'invoke-invalid',
            capabilityId: 'dosage',
            status: ReasoningExecutionStatus.unknown,
            resultValues: const {'result': '未验证结果'},
            failureCode: 'EXECUTION_RESULT_LOST',
          ),
          throwsArgumentError,
        );
        expect(
          () => ReasoningExecutionResult(
            invocationId: 'invoke-invalid',
            capabilityId: 'dosage',
            status: ReasoningExecutionStatus.failed,
          ),
          throwsArgumentError,
        );
        expect(
          () => ReasoningExecutionResult(
            invocationId: 'invoke-invalid',
            capabilityId: 'dosage',
            status: ReasoningExecutionStatus.failed,
            failureCode: '   ',
          ),
          throwsArgumentError,
        );
        expect(
          () => ReasoningExecutionResult(
            invocationId: 'invoke-invalid',
            capabilityId: 'dosage',
            status: ReasoningExecutionStatus.unknown,
            failureCode: ' EXECUTION_RESULT_LOST ',
          ),
          throwsArgumentError,
        );
        expect(
          () => ReasoningExecutionResult(
            invocationId: 'invoke-invalid',
            capabilityId: 'dosage',
            status: ReasoningExecutionStatus.notStarted,
            actualArguments: const {'formulaId': 'formula-1'},
          ),
          throwsArgumentError,
        );
        expect(
          () => request(results: [successResult(), successResult()]),
          throwsArgumentError,
        );
      },
    );

    test('deep-freezes App result maps and nested session facts', () {
      final appResult = successResult();
      expect(
        () => appResult.actualArguments['formulaId'] = 'changed',
        throwsUnsupportedError,
      );
      expect(
        () => appResult.resultValues['result'] = 'changed',
        throwsUnsupportedError,
      );
      final value = request();
      final factValue = value.sessionState!.facts.first.value as Map;
      expect(() => factValue['text'] = 'changed', throwsUnsupportedError);
      final nestedTags = factValue['tags'] as List;
      expect(() => nestedTags.add('new'), throwsUnsupportedError);
    });
  });

  group('ReasoningRequestPromptFormatter', () {
    test(
      'keeps original text separate and formats bounded request metadata',
      () {
        final value = request(
          results: [
            successResult(),
            ReasoningExecutionResult(
              invocationId: 'invoke-unknown',
              capabilityId: 'almanac',
              status: ReasoningExecutionStatus.unknown,
              failureCode: 'NATIVE_RESULT_UNKNOWN',
            ),
          ],
        );
        final formatted =
            ReasoningRequestPromptFormatter.formatSupplementalContext(value);

        expect(formatted, startsWith(ReasoningRequestPromptFormatter.header));
        final envelope = jsonDecode(
          formatted.substring(
            ReasoningRequestPromptFormatter.header.length + 1,
          ),
        ) as Map<String, dynamic>;

        expect(envelope['requestId'], 'request-123');
        expect(envelope['sessionId'], 7);
        expect(envelope['mode'], 'learning');
        expect(envelope['responseSchemaVersion'], 1);
        expect(envelope.containsKey('userText'), isFalse);
        expect(formatted, isNot(contains('用户原始问题：')));
        final sessionMetadata =
            envelope['sessionStateMetadata'] as Map<String, dynamic>;
        expect(sessionMetadata['sessionId'], 7);
        expect(sessionMetadata['revision'], 'rev-3');
        expect(sessionMetadata['status'], 'RESTORED');
        expect(
          sessionMetadata['contentTransport'],
          'NATIVE_SESSION_STATE_CONTEXT',
        );
        // Facts/source references are already passed via the Native-owned
        // session_state_context field and must not be duplicated here.
        expect(formatted, isNot(contains('用户原话')));
        expect(formatted, isNot(contains('待确认')));
        expect(formatted, isNot(contains('source:existing')));
        expect(envelope['rankedEvidence'], [
          {'evidenceId': 'evidence-1'},
        ]);
        expect(
          formatted,
          isNot(contains('source:one')),
          reason: 'sourceId is an App-owned lookup pointer and is not exposed to the model',
        );
        expect(envelope['knownEvidenceIds'], [
          'evidence-1',
          'evidence-dropped',
        ]);
        final results = envelope['executionResults'] as List;
        expect((results[0] as Map)['status'], 'SUCCEEDED');
        expect((results[1] as Map)['status'], 'UNKNOWN');
        expect((results[0] as Map).containsKey('invocationId'), isFalse);
        expect((results[0] as Map).containsKey('sourceIds'), isFalse);
        expect((results[0] as Map).containsKey('failureCode'), isFalse);
        expect(formatted, isNot(contains('invoke-1')));
        expect(formatted, isNot(contains('formula-engine:v1')));
        expect(formatted, contains('not allowed citations'));
        expect(formatted, contains('does not grant permission'));
      },
    );

    test('binds an immutable action allowlist to tool mode only', () {
      final value = request(
        allowedCapabilities: const ['dosage', 'solar_terms'],
      );
      expect(value.mode, 'tools');
      expect(value.allowedCapabilityIds, ['dosage', 'solar_terms']);
      expect(value.toMap()['allowedCapabilityIds'], ['dosage', 'solar_terms']);
      expect(
        () => value.allowedCapabilityIds.add('yuxiaji_omen'),
        throwsUnsupportedError,
      );

      final formatted =
          ReasoningRequestPromptFormatter.formatSupplementalContext(value);
      final envelope = jsonDecode(
        formatted.substring(ReasoningRequestPromptFormatter.header.length + 1),
      ) as Map<String, dynamic>;
      expect(envelope['actionCapabilityAllowlist'], ['dosage', 'solar_terms']);
    });

    test('rejects duplicate, malformed, or non-tools action allowlists', () {
      expect(
        () => ReasoningRequest(
          requestId: 'bad-duplicate',
          sessionId: 7,
          userText: '请计算剂量',
          mode: 'tools',
          responseSchemaVersion: 1,
          allowedCapabilityIds: const ['dosage', 'dosage'],
        ),
        throwsArgumentError,
      );
      expect(
        () => ReasoningRequest(
          requestId: 'bad-empty-id',
          sessionId: 7,
          userText: '请计算剂量',
          mode: 'tools',
          responseSchemaVersion: 1,
          allowedCapabilityIds: const ['dosage', ' '],
        ),
        throwsArgumentError,
      );
      expect(
        () => ReasoningRequest(
          requestId: 'learning-action',
          sessionId: 7,
          userText: '解释方剂',
          mode: 'learning',
          responseSchemaVersion: 1,
          allowedCapabilityIds: const ['dosage'],
        ),
        throwsArgumentError,
      );
      expect(
        () => ReasoningRequest(
          requestId: 'consultation-action',
          sessionId: 7,
          userText: '我有头痛',
          mode: 'consultation',
          responseSchemaVersion: 1,
          allowedCapabilityIds: const ['dosage'],
        ),
        throwsArgumentError,
      );
    });

    test('learning and non-tool requests expose an empty action allowlist', () {
      final value = request();
      final formatted =
          ReasoningRequestPromptFormatter.formatSupplementalContext(value);
      final envelope = jsonDecode(
        formatted.substring(ReasoningRequestPromptFormatter.header.length + 1),
      ) as Map<String, dynamic>;
      expect(value.allowedCapabilityIds, isEmpty);
      expect(envelope['actionCapabilityAllowlist'], isEmpty);
      expect(formatted, contains('If actionCapabilityAllowlist is empty'));
    });

    test(
      'rejects supplemental metadata that exceeds its explicit character bound',
      () {
        final largeResult = ReasoningExecutionResult(
          invocationId: 'invoke-large',
          capabilityId: 'dosage',
          status: ReasoningExecutionStatus.succeeded,
          actualArguments: const {'formulaId': 'formula-1'},
          resultValues: {'result': 'x' * 25000},
          sourceIds: const ['formula-engine:v1'],
        );
        final largeRequest = request(results: [largeResult]);
        expect(
          () => ReasoningRequestPromptFormatter.formatSupplementalContext(
            largeRequest,
          ),
          throwsStateError,
        );
      },
    );

    test('includes strict response schema and action/evidence boundaries', () {
      final formatted =
          ReasoningRequestPromptFormatter.formatSupplementalContext(request());
      final envelope = jsonDecode(
        formatted.substring(ReasoningRequestPromptFormatter.header.length + 1),
      ) as Map<String, dynamic>;
      final contract = envelope['responseContract'] as Map<String, dynamic>;
      expect(contract['schemaVersion'], 1);
      expect(contract['requiredFields'], contains('referencedEvidenceIds'));
      expect(contract['responseKinds'], contains('ACTION_PROPOSAL'));
      expect(contract['modelStatuses'], ['COMPLETED', 'INSUFFICIENT_EVIDENCE']);
      expect(
        contract['rules'],
        contains(
          'ACTION_PROPOSAL is an untrusted proposal; it is not authorization or execution.',
        ),
      );
      expect(
        contract['rules'],
        contains(
          'When responseKind is ANSWER: if rankedEvidence is non-empty, reference at least one actual rankedEvidence[].evidenceId; if rankedEvidence is empty, ANSWER is forbidden in this mode — return INSUFFICIENT_EVIDENCE with non-empty segments instead.',
        ),
      );
      final fieldTypes = contract['fieldTypes'] as Map<String, dynamic>;
      expect(fieldTypes['schemaVersion'], contains('integer'));
      expect(fieldTypes['segments'], contains('non-empty JSON array'));
      expect(fieldTypes['segments'], contains('max 2 items, each max 200 characters'));
      expect(fieldTypes['segments'], contains('substantive answer'));
      expect(fieldTypes['unknowns'], contains('max 2 items, each max 40 characters'));
      expect(fieldTypes['conflicts'], contains('max 2 items, each max 40 characters'));
      expect(fieldTypes['referencedEvidenceIds'], contains('rankedEvidence'));
      expect(
        fieldTypes['referencedEvidenceIds'],
        contains('at least one actual ranked ID'),
      );
      expect(
        fieldTypes['referencedEvidenceIds'],
        contains('max 4 items, each max 96 characters'),
      );
      expect(fieldTypes['omittedEvidenceIds'], contains('knownEvidenceIds'));
      expect(
        fieldTypes['omittedEvidenceIds'],
        contains('max 4 items, each max 96 characters'),
      );
      expect(
        fieldTypes['actionProposal'],
        contains('value, unit, standard, term'),
      );
      expect(fieldTypes['actionProposal'], contains('max 48 chars'));
      expect(fieldTypes['actionProposal'], contains('max 32 chars'));
      expect(fieldTypes['attachmentResult'], contains('image/audio'));
    });

    test(
      'schema-constrained contract drops schema restatements and keeps semantic rules',
      () {
        final full =
            ReasoningRequestPromptFormatter.formatSupplementalContext(request());
        final compact =
            ReasoningRequestPromptFormatter.formatSupplementalContext(
          request(),
          schemaConstrained: true,
        );
        final envelope = jsonDecode(
          compact.substring(ReasoningRequestPromptFormatter.header.length + 1),
        ) as Map<String, dynamic>;
        final contract = envelope['responseContract'] as Map<String, dynamic>;
        final rules = (contract['rules'] as List).join('\n');

        expect(contract.keys, ['rules']);
        expect(contract.containsKey('requiredFields'), isFalse);
        expect(contract.containsKey('responseKinds'), isFalse);
        expect(contract.containsKey('modelStatuses'), isFalse);
        expect(contract.containsKey('fieldTypes'), isFalse);
        expect(contract.containsKey('attachmentResultRules'), isFalse);
        expect(envelope.containsKey('sessionStateMetadata'), isFalse);
        expect(envelope.containsKey('boundaries'), isFalse);
        expect(rules, contains('status must be INSUFFICIENT_EVIDENCE exactly when responseKind is INSUFFICIENT_EVIDENCE; otherwise COMPLETED.'));
        expect(rules, contains('segments: use both items (each up to 200 characters)'));
        expect(rules, contains('ANSWER is forbidden in this mode'));
        expect(rules, contains('Every referencedEvidenceId must be an actual rankedEvidence[].evidenceId'));
        expect(rules, contains('knownEvidenceIds may validate omissions but must never be cited unless also ranked.'));
        expect(rules, contains('ACTION_PROPOSAL: only when actionCapabilityAllowlist is non-empty'));
        expect(rules, contains('Include the actionProposal field ONLY when responseKind is ACTION_PROPOSAL'));
        expect(rules, contains('always omit actionProposal'));
        expect(rules, contains('untrusted proposal, not authorization or execution'));
        expect(rules, contains('the App still requires explicit confirmation'));
        expect(rules, contains('Do not claim SUCCEEDED unless the matching executionResults item is SUCCEEDED'));
        expect(rules, contains('Use INSUFFICIENT_EVIDENCE with non-empty segments'));
        expect(rules, contains('userText is separate Native text input; never rewrite it.'));
        expect(rules, contains('Native session_state_context'));
        expect(rules, contains('candidate material, not proof of sufficiency'));
        expect(rules, contains('sourceId is an App pointer, not authority'));
        expect(envelope['rankedEvidence'], [
          {'evidenceId': 'evidence-1'},
        ]);
        expect(envelope['actionCapabilityAllowlist'], isEmpty);
        expect(compact.length, lessThan(full.length));
      },
    );

    test('schema-constrained attachment metadata keeps provenance without schema shape', () {
      final compact =
          ReasoningRequestPromptFormatter.formatSupplementalContext(
        request(
          attachmentType: ReasoningAttachmentType.image,
          attachmentPromptGenerated: true,
        ),
        schemaConstrained: true,
      );
      final envelope = jsonDecode(
        compact.substring(ReasoningRequestPromptFormatter.header.length + 1),
      ) as Map<String, dynamic>;
      final attachment = envelope['attachment'] as Map<String, dynamic>;
      final contract = envelope['responseContract'] as Map<String, dynamic>;

      expect(attachment['type'], 'image');
      expect(attachment['userTextOrigin'], 'APP_ATTACHMENT_PROMPT');
      expect(attachment.containsKey('responseShape'), isFalse);
      expect(contract.containsKey('attachmentResultRules'), isFalse);
      expect(contract.containsKey('fieldTypes'), isFalse);
    });

    test(
      'declares image attachment provenance and requires typed observations',
      () {
        final value = request(
          attachmentType: ReasoningAttachmentType.image,
          attachmentPromptGenerated: true,
        );
        final formatted =
            ReasoningRequestPromptFormatter.formatSupplementalContext(value);
        final envelope = jsonDecode(
          formatted.substring(
            ReasoningRequestPromptFormatter.header.length + 1,
          ),
        ) as Map<String, dynamic>;
        final attachment = envelope['attachment'] as Map<String, dynamic>;
        final contract = envelope['responseContract'] as Map<String, dynamic>;

        expect(attachment['type'], 'image');
        expect(attachment['userTextOrigin'], 'APP_ATTACHMENT_PROMPT');
        expect(attachment['responseShape'], containsPair('type', 'image'));
        expect(contract['requiredFields'], contains('attachmentResult'));
        expect(
          contract['attachmentResultRules'],
          contains('directly visible details'),
        );
        expect(contract['attachmentResultRules'], contains('max 4 items'));
      },
    );

    test('audio ASR instructions transcribe only current audio in Chinese', () {
      final instructions =
          ReasoningRequestPromptFormatter.attachmentInstructionsFor(
            ReasoningAttachmentType.audio,
          );

      expect(instructions, contains('语音识别（ASR）'));
      expect(instructions, contains('简体中文文本'));
      expect(instructions, contains('数字使用阿拉伯数字'));
      expect(instructions, contains('本轮音频是转写的唯一内容来源'));
      expect(instructions, contains('不得根据此前用户消息、assistant 回复'));
      expect(instructions, contains('未识别到清晰语音'));
      expect(instructions, contains('attachmentResult.transcriptDraft'));
      expect(
        ReasoningRequestPromptFormatter.attachmentInstructionsFor(null),
        isEmpty,
      );
    });

    test('declares audio transcript as an unconfirmed draft', () {
      final value = request(attachmentType: ReasoningAttachmentType.audio);
      final formatted =
          ReasoningRequestPromptFormatter.formatSupplementalContext(value);
      final envelope = jsonDecode(
        formatted.substring(ReasoningRequestPromptFormatter.header.length + 1),
      ) as Map<String, dynamic>;
      final attachment = envelope['attachment'] as Map<String, dynamic>;
      final contract = envelope['responseContract'] as Map<String, dynamic>;

      expect(attachment['type'], 'audio');
      expect(attachment['userTextOrigin'], 'USER_ORIGINAL');
      expect(attachment['responseShape'], containsPair('type', 'audio'));
      expect(contract['requiredFields'], contains('attachmentResult'));
      expect(contract['attachmentResultRules'], contains('unconfirmed draft'));
      expect(contract['attachmentResultRules'], contains('max 400 characters'));
    });

    test('marks absent session state as UNKNOWN without inventing facts', () {
      final value = ReasoningRequest(
        requestId: 'request-no-memory',
        sessionId: 7,
        userText: '用户原话',
        mode: 'automatic',
        responseSchemaVersion: 1,
      );
      final formatted =
          ReasoningRequestPromptFormatter.formatSupplementalContext(value);
      final envelope = jsonDecode(
        formatted.substring(ReasoningRequestPromptFormatter.header.length + 1),
      ) as Map<String, dynamic>;
      final metadata = envelope['sessionStateMetadata'] as Map<String, dynamic>;
      expect(metadata['status'], 'UNKNOWN');
      expect(metadata['revision'], 'UNKNOWN');
      expect(metadata['contentTransport'], 'NATIVE_SESSION_STATE_CONTEXT');
      expect(formatted, isNot(contains('结构化事实：未提供')));
    });

    test('bounds model-visible knownEvidenceIds when retrieval candidates are large', () {
      final rankedIds = List<String>.generate(
        3,
        (i) => 'ranked-evidence-$i-${'r' * 120}',
      );
      final knownIds = <String>[
        ...rankedIds,
        ...List<String>.generate(37, (i) => 'known-evidence-$i-${'k' * 120}'),
      ];
      final value = request(
        ranked: [
          for (final id in rankedIds)
            ReasoningEvidenceReference(evidenceId: id, sourceId: 'source:x'),
        ],
        known: knownIds,
      );
      final formatted =
          ReasoningRequestPromptFormatter.formatSupplementalContext(value);
      final envelope = jsonDecode(
        formatted.substring(ReasoningRequestPromptFormatter.header.length + 1),
      ) as Map<String, dynamic>;

      expect(envelope['knownEvidenceIds'], rankedIds);
      expect(value.knownEvidenceIds, knownIds);
      expect(formatted.length, lessThan(24000));
    });

    test(
      'automatic mode keeps the mode-neutral empty-ranked-evidence ANSWER rule',
      () {
        final value = ReasoningRequest(
          requestId: 'request-neutral',
          sessionId: 7,
          userText: '用户原话',
          mode: 'automatic',
          responseSchemaVersion: 1,
          sessionState: snapshot(),
        );
        final formatted =
            ReasoningRequestPromptFormatter.formatSupplementalContext(value);
        final envelope = jsonDecode(
          formatted.substring(
            ReasoningRequestPromptFormatter.header.length + 1,
          ),
        ) as Map<String, dynamic>;
        final contract = envelope['responseContract'] as Map<String, dynamic>;
        expect(
          contract['rules'],
          contains(
            'When responseKind is ANSWER and rankedEvidence is non-empty, reference at least one actual rankedEvidence[].evidenceId; an empty referencedEvidenceIds array is allowed only when no ranked evidence exists.',
          ),
        );
      },
    );
  });
}
