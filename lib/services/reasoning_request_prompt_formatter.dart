import 'dart:convert';

import '../models/reasoning_request.dart';
import '../models/session_state_snapshot.dart';

/// Renders only the supplemental, request-scoped metadata for Native text input.
///
/// The original [ReasoningRequest.userText] continues through the existing
/// Native "text" argument unchanged. Retrieved evidence bodies continue
/// through the existing bounded knowledge-context argument; this formatter
/// sends identity pointers and App execution results, not duplicate source text.
class ReasoningRequestPromptFormatter {
  static const String header = '【App 本轮推理请求元数据 v1】';

  /// UTF-16 code-unit bound for supplemental metadata only; not a model-token budget.
  static const int maxSupplementalContextCharacters = 24000;

  /// Model-visible bound for known-but-dropped candidate IDs. The complete
  /// `request.knownEvidenceIds` set remains authoritative for response
  /// validation; only the prompt projection is bounded so large retrieval
  /// batches cannot exhaust the Native 4096-token input window.
  static const int maxModelVisibleKnownEvidenceIdCharacters = 1024;

  static List<String> _modelVisibleKnownEvidenceIds(ReasoningRequest request) {
    final all = request.knownEvidenceIds;
    var characters = 0;
    for (final id in all) {
      characters += id.length + 6;
      if (characters > maxModelVisibleKnownEvidenceIdCharacters) {
        final rankedIds = request.rankedEvidence
            .map((item) => item.evidenceId)
            .toSet();
        return all.where(rankedIds.contains).toList(growable: false);
      }
    }
    return all;
  }

  /// Task instructions for the already-supported multimodal attachment path.
  /// Keep audio transcription grounded only in the current audio payload; the
  /// conversation transcript is context, never a substitute for heard speech.
  static String attachmentInstructionsFor(ReasoningAttachmentType? type) =>
      switch (type) {
        ReasoningAttachmentType.image => '本轮提供的是照片。attachmentResult.observations 只写图像中直接可观察到的舌体形态、舌色、舌苔分布和图像质量（最多 4 条、每条不超过 120 字）；不得由照片作现代医学诊断、中医证型辨证或推荐方剂、药物、剂量。',
        ReasoningAttachmentType.audio =>
          '语音识别（ASR）：请将本轮附带音频中的实际语音转写为简体中文文本。'
              '逐句按音频中的真实顺序转写，保留说话人的原始措辞；数字使用阿拉伯数字；无法辨认的片段标记为“听不清”。'
              '本轮音频是转写的唯一内容来源。不得根据此前用户消息、assistant 回复、知识库资料或上下文推测、补齐或复述音频内容。'
              '如果没有可辨认的人声，在 transcriptDraft 中如实写“未识别到清晰语音”，不得编造转写。'
              '将完整转写只写入 attachmentResult.transcriptDraft（最多 400 字；超出会违反当前响应契约）；该草稿未经用户核对，不是用户确认事实。'
              'segments 只放转写之外的解释；不作现代医学诊断、六经辨证结论或方药剂量建议。',
        null => '',
      };

  /// Formats the per-request protocol metadata.
  ///
  /// Native local inference passes [schemaConstrained] = true because
  /// LiteRT-LM receives `ResponseFormat.json(schemaFor(requestId))`: the JSON
  /// schema/grammar already enforces field names, required fields, enum
  /// values, array/item bounds and `additionalProperties=false`. That mode
  /// keeps only the semantic rules the schema cannot enforce (evidence
  /// binding, mode-specific empty-evidence behavior, status binding,
  /// authorization and failure semantics) so the same facts are not sent
  /// twice in one model input. Cloud requests have no grammar constraint and
  /// keep the complete field-level contract (the default).
  static String formatSupplementalContext(
    ReasoningRequest request, {
    bool schemaConstrained = false,
  }) {
    // SessionStateSnapshot content already travels through the dedicated
    // Native session_state_context field, where MainActivity validates the
    // active SQLite conversation owner. Keep only its bounded metadata here
    // to avoid sending the same memory facts twice in one model input.
    final sessionState = request.sessionState;
    final sessionStateMetadata = <String, Object?>{
      'sessionId': request.sessionId,
      'revision': sessionState?.revision ?? 'UNKNOWN',
      'status': switch (sessionState?.status) {
        SessionStateStatus.restored => 'RESTORED',
        SessionStateStatus.partial => 'PARTIAL',
        SessionStateStatus.sessionMismatch => 'SESSION_MISMATCH',
        SessionStateStatus.unknown || null => 'UNKNOWN',
      },
      'contentTransport': 'NATIVE_SESSION_STATE_CONTEXT',
    };

    // Mirrors the actual decoder/adapter contract:
    // - automatic, consultation and metaphysics use decodeConversationAnswer
    //   (citation required only when ranked evidence exists);
    // - learning and tool-result interpretation (tools mode carrying
    //   executionResults) enforce requireEvidenceForAnswer=true, so an ANSWER
    //   with no ranked evidence is impossible and the prompt must say so;
    // - a tools-mode planning request without executionResults uses
    //   ReasoningActionProposalAdapter, which allows an evidence-free ANSWER
    //   when ranked evidence is empty.
    final allowsEmptyEvidenceAnswerWhenRankedEmpty =
        request.mode == 'automatic' ||
        request.mode == 'consultation' ||
        request.mode == 'metaphysics' ||
        (request.mode == 'tools' && request.executionResults.isEmpty);
    final requiresEvidenceWhenRankedEmpty =
        !allowsEmptyEvidenceAnswerWhenRankedEmpty;

    // The prompt projection is compact on purpose: the full request keeps all
    // ids and validation stays fail-closed in Dart; this model-visible contract
    // only states what the model must produce, so fixed metadata cannot crowd
    // required evidence out of the 4096-token Native input window.
    final requiresEvidenceFieldRule = requiresEvidenceWhenRankedEmpty
        ? 'rankedEvidence[].evidenceId; ANSWER needs at least one actual ranked ID; if rankedEvidence empty, ANSWER is forbidden in this mode — return INSUFFICIENT_EVIDENCE; [] only non-ANSWER'
        : 'rankedEvidence[].evidenceId; ANSWER needs at least one actual ranked ID; an empty referencedEvidenceIds array is allowed only when no ranked evidence exists';
    final requiresEvidenceRule = requiresEvidenceWhenRankedEmpty
        ? 'When responseKind is ANSWER: if rankedEvidence is non-empty, reference at least one actual rankedEvidence[].evidenceId; if rankedEvidence is empty, ANSWER is forbidden in this mode — return INSUFFICIENT_EVIDENCE with non-empty segments instead.'
        : 'When responseKind is ANSWER and rankedEvidence is non-empty, reference at least one actual rankedEvidence[].evidenceId; an empty referencedEvidenceIds array is allowed only when no ranked evidence exists.';
    final attachmentRules =
        request.attachmentType == ReasoningAttachmentType.image
        ? 'Required: image observations must contain directly visible details (max 4 items, each max 120 characters); do not infer a diagnosis.'
        : request.attachmentType == ReasoningAttachmentType.audio
        ? 'Required: audio transcriptDraft must be non-empty (max 400 characters) and remains an unconfirmed draft, never user fact.'
        : null;
    final compactRequiresEvidenceRule = requiresEvidenceWhenRankedEmpty
        ? 'When responseKind is ANSWER: if rankedEvidence is non-empty, cite at least one actual rankedEvidence[].evidenceId; if rankedEvidence is empty, ANSWER is forbidden in this mode — return INSUFFICIENT_EVIDENCE with non-empty segments instead.'
        : 'When responseKind is ANSWER and rankedEvidence is non-empty, cite at least one actual rankedEvidence[].evidenceId; an empty referencedEvidenceIds array is allowed only when no ranked evidence exists.';
    final schemaConstrainedContract = <String, Object?>{
      'rules': <String>[
        'status must be INSUFFICIENT_EVIDENCE exactly when responseKind is INSUFFICIENT_EVIDENCE; otherwise COMPLETED.',
        'segments: use both items (each up to 200 characters) for a complete, substantive answer; no filler; finish each segment on a complete sentence — if planned content would exceed 200 characters, compress it or move it to the other segment instead of being cut at the limit.',
        'For a whole-entry interpretation, fill both segments with the evidence-backed items userText asks for (positioning/indication, per-item dosage and role, dosage ratios, compatibility, preparation, contraindications, source clause); write UNKNOWN/MISSING for unprovided items instead of ending early.',
        compactRequiresEvidenceRule,
        'Every referencedEvidenceId must be an actual rankedEvidence[].evidenceId; knownEvidenceIds may validate omissions but must never be cited unless also ranked.',
        'Use referencedEvidenceIds string-for-string from this request\'s rankedEvidence[].evidenceId only; never reuse sourceId or module:id values (for example "formula:..."), prior-turn evidence IDs, or IDs shown in session_state_context or conversation history. omittedEvidenceIds must likewise come only from this request\'s knownEvidenceIds, never from sourceId or prior-turn/session_state IDs.',
        'unknowns/conflicts: only genuine gaps or conflicts, [] if none; omittedEvidenceIds only from knownEvidenceIds, [] if none.',
        'ACTION_PROPOSAL: only when actionCapabilityAllowlist is non-empty; one allowlisted capabilityId; untrusted proposal, not authorization or execution; the App still requires explicit confirmation.',
        'Include the actionProposal field ONLY when responseKind is ACTION_PROPOSAL; for ANSWER, CLARIFICATION, REFUSAL and INSUFFICIENT_EVIDENCE omit actionProposal entirely. If actionCapabilityAllowlist is empty, never return ACTION_PROPOSAL and always omit actionProposal.',
        'Do not claim SUCCEEDED unless the matching executionResults item is SUCCEEDED; preserve FAILED, UNKNOWN and NOT_STARTED.',
        if (request.executionResults.isNotEmpty)
            'executionResults are authoritative App tool results: an ANSWER must reference at least one ranked tool-result evidenceId; never state that the tool result was not received, and mark absent fields MISSING.',
        'Use INSUFFICIENT_EVIDENCE with non-empty segments when the supplied evidence cannot support an ANSWER.',
        'userText is separate Native text input; never rewrite it. Session memory, if present, travels once via Native session_state_context; do not duplicate it.',
        'Ranked evidence is candidate material, not proof of sufficiency; answer only from the supplied knowledge content and state unknowns explicitly.',
        'sourceId is an App pointer, not authority; never output sourceId, evidenceId, paths or protocol metadata in the answer text.',
      ],
    };
    final envelope = <String, Object?>{
      'schemaVersion': 1,
      'requestId': request.requestId,
      'sessionId': request.sessionId,
      'mode': request.mode,
      'responseSchemaVersion': request.responseSchemaVersion,
      if (request.attachmentType != null)
        'attachment': {
          'type': request.attachmentType!.name,
          'userTextOrigin': request.attachmentPromptGenerated
              ? 'APP_ATTACHMENT_PROMPT'
              : 'USER_ORIGINAL',
          if (!schemaConstrained)
            'responseShape':
                request.attachmentType == ReasoningAttachmentType.image
                ? {
                    'type': 'image',
                    'observations': ['直接可观察到的描述'],
                  }
                : {'type': 'audio', 'transcriptDraft': '完整转写草稿'},
        },
      'responseContract': schemaConstrained
          ? schemaConstrainedContract
          : {
              'schemaVersion': request.responseSchemaVersion,
              'requiredFields': [
                'schemaVersion',
                'requestId',
                'responseKind',
                'status',
                'segments',
                'referencedEvidenceIds',
                'unknowns',
                'conflicts',
                'omittedEvidenceIds',
                if (request.attachmentType != null) 'attachmentResult',
              ],
              'responseKinds': const [
                'ANSWER',
                'CLARIFICATION',
                'ACTION_PROPOSAL',
                'REFUSAL',
                'INSUFFICIENT_EVIDENCE',
              ],
              'modelStatuses': const ['COMPLETED', 'INSUFFICIENT_EVIDENCE'],
              'fieldTypes': {
                'schemaVersion': 'integer; 1',
                'requestId': 'string; copy requestId',
                'responseKind': 'one of responseKinds',
                'status':
                    'COMPLETED, or INSUFFICIENT_EVIDENCE iff responseKind=INSUFFICIENT_EVIDENCE',
                'segments':
                    'non-empty JSON array of non-empty strings; max 2 items, each max 200 characters; use the full allowance for a complete, substantive answer (pathogenesis, treatment, formula composition/compatibility, key differentiations) rather than filler; finish each segment on a complete sentence and never let a sentence be cut at the 200-character limit',
                'referencedEvidenceIds':
                    '$requiresEvidenceFieldRule; max 4 items, each max 96 characters',
                'unknowns':
                    'string[]; [] if none; max 2 items, each max 40 characters',
                'conflicts':
                    'string[]; [] if none; max 2 items, each max 40 characters',
                'omittedEvidenceIds':
                    'string[] from knownEvidenceIds; [] if none; max 4 items, each max 96 characters',
                'actionProposal':
                    'ACTION_PROPOSAL only: proposalId (max 48 chars), capabilityId (max 32 chars), arguments (allowed keys only: value, unit, standard, term; each value non-empty max 32 chars)',
                'attachmentResult':
                    'if attachment: image/audio shape per attachmentResultRules',
              },
              if (attachmentRules != null)
                'attachmentResultRules': attachmentRules,
              'rules': [
                'Return one JSON object only; no Markdown fences or extra text.',
                'requestId must exactly equal this requestId.',
                'Every referencedEvidenceId must be present in rankedEvidence.',
                'Use referencedEvidenceIds string-for-string from this request\'s rankedEvidence[].evidenceId only; never reuse sourceId or module:id values (for example "formula:..."), prior-turn evidence IDs, or IDs shown in sessionStateMetadata/session_state_context or conversation history. omittedEvidenceIds must likewise come only from this request\'s knownEvidenceIds, never from sourceId or prior-turn/session_state IDs.',
                requiresEvidenceRule,
                'knownEvidenceIds may validate omissions but must never be cited unless also ranked.',
                'ACTION_PROPOSAL is an untrusted proposal; it is not authorization or execution.',
                'If actionCapabilityAllowlist is empty, never return ACTION_PROPOSAL.',
                'Include the actionProposal field ONLY when responseKind is ACTION_PROPOSAL; for ANSWER, CLARIFICATION, REFUSAL and INSUFFICIENT_EVIDENCE omit actionProposal entirely.',
                'A proposal may name only one capability in actionCapabilityAllowlist; the App still requires explicit confirmation.',
                'Do not claim SUCCEEDED for any action unless the App supplied a SUCCEEDED execution result.',
                if (request.executionResults.isNotEmpty)
            'executionResults are authoritative App tool results: an ANSWER must reference at least one ranked tool-result evidenceId; never state that the tool result was not received, and mark absent fields MISSING.',
                'Use INSUFFICIENT_EVIDENCE when the supplied evidence cannot support the answer.',
              ],
            },
      if (!schemaConstrained) 'sessionStateMetadata': sessionStateMetadata,
      // The model receives evidence IDs only. App source IDs remain in the
      // adapter's private mapping and are never exposed as natural-language or
      // prompt-visible provenance.
      'rankedEvidence': request.rankedEvidence
          .map((item) => {'evidenceId': item.evidenceId})
          .toList(),
      'knownEvidenceIds': _modelVisibleKnownEvidenceIds(request),
      'actionCapabilityAllowlist': request.allowedCapabilityIds,
      // Execution values and status are model-visible; provenance and
      // invocation identity remain App-owned metadata and never enter prompt.
      'executionResults': request.executionResults
          .map(
            (item) => <String, Object?>{
              'capabilityId': item.capabilityId,
              'status': switch (item.status) {
                ReasoningExecutionStatus.notStarted => 'NOT_STARTED',
                ReasoningExecutionStatus.succeeded => 'SUCCEEDED',
                ReasoningExecutionStatus.failed => 'FAILED',
                ReasoningExecutionStatus.unknown => 'UNKNOWN',
              },
              'actualArguments': item.actualArguments,
              'resultValues': item.resultValues,
              if (item.safetyMessage != null)
                'safetyMessage': item.safetyMessage,
            },
          )
          .toList(),
      if (!schemaConstrained)
        'boundaries': const [
          'userText is separate Native text input; never rewrite it.',
          'sessionState travel once via Native session_state_context; do not duplicate.',
          'rankedEvidence IDs have full blocks in this context.',
          'knownEvidenceIds may include dropped candidates; not allowed citations.',
          'sourceId is an App pointer, not authority.',
          'executionResults are App-projected; preserve UNKNOWN; never claim unverified success.',
          'actionCapabilityAllowlist is App-owned capability set, not consent.',
          'This contract does not grant permission or authorize tool execution.',
        ],
    };
    final formatted = [header, jsonEncode(envelope)].join('\n');
    if (formatted.length > maxSupplementalContextCharacters) {
      throw StateError(
        'REASONING_REQUEST_SUPPLEMENTAL_CONTEXT_EXCEEDS_CHARACTER_BOUND',
      );
    }
    return formatted;
  }
}
