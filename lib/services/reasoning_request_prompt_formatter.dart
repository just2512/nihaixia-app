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
        ReasoningAttachmentType.image => '本轮提供的是照片。attachmentResult.observations 只写图像中直接可观察到的舌体形态、舌色、舌苔分布和图像质量；不得由照片作现代医学诊断、中医证型辨证或推荐方剂、药物、剂量。',
        ReasoningAttachmentType.audio =>
          '语音识别（ASR）：请将本轮附带音频中的实际语音转写为简体中文文本。'
              '逐句按音频中的真实顺序转写，保留说话人的原始措辞；数字使用阿拉伯数字；无法辨认的片段标记为“听不清”。'
              '本轮音频是转写的唯一内容来源。不得根据此前用户消息、assistant 回复、知识库资料或上下文推测、补齐或复述音频内容。'
              '如果没有可辨认的人声，在 transcriptDraft 中如实写“未识别到清晰语音”，不得编造转写。'
              '将完整转写只写入 attachmentResult.transcriptDraft；该草稿未经用户核对，不是用户确认事实。'
              'segments 只放转写之外的解释；不作现代医学诊断、六经辨证结论或方药剂量建议。',
        null => '',
      };

  static String formatSupplementalContext(ReasoningRequest request) {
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
          'responseShape':
              request.attachmentType == ReasoningAttachmentType.image
              ? {
                  'type': 'image',
                  'observations': ['直接可观察到的描述'],
                }
              : {'type': 'audio', 'transcriptDraft': '完整转写草稿'},
        },
      'responseContract': {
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
          'schemaVersion': 'integer; exactly 1',
          'requestId': 'non-empty string; copy the top-level requestId exactly',
          'responseKind': 'one of ANSWER, CLARIFICATION, ACTION_PROPOSAL, REFUSAL, INSUFFICIENT_EVIDENCE',
          'status': 'COMPLETED except INSUFFICIENT_EVIDENCE responses, whose status must also be INSUFFICIENT_EVIDENCE',
          'segments': 'non-empty JSON array of non-empty strings',
          'referencedEvidenceIds': requiresEvidenceWhenRankedEmpty
              ? 'JSON array of unique non-empty strings copied only from rankedEvidence[].evidenceId; when responseKind is ANSWER: if rankedEvidence is non-empty, include at least one actual ranked ID; if rankedEvidence is empty, ANSWER is forbidden in this mode — return INSUFFICIENT_EVIDENCE with non-empty segments instead; [] is allowed only for non-ANSWER kinds'
              : 'JSON array of unique non-empty strings copied only from rankedEvidence[].evidenceId; when responseKind is ANSWER and rankedEvidence is non-empty, include at least one actual ranked ID; [] only when no ranked evidence exists or the response is not an evidence-backed ANSWER',
          'unknowns': 'JSON array of unique non-empty strings; [] when none',
          'conflicts': 'JSON array of unique non-empty strings; [] when none',
          'omittedEvidenceIds': 'JSON array of unique non-empty strings copied only from knownEvidenceIds; [] when none',
          'actionProposal': 'required only for ACTION_PROPOSAL; exact object fields proposalId, capabilityId, arguments; every argument key/value is a non-empty string',
          'attachmentResult': 'required only when this request has an attachment; use the exact image/audio response shape described by attachmentResultRules',
        },
        'attachmentResultRules':
            request.attachmentType == ReasoningAttachmentType.image
            ? 'Required: image observations must contain directly visible details; do not infer a diagnosis.'
            : request.attachmentType == ReasoningAttachmentType.audio
            ? 'Required: audio transcriptDraft must be non-empty and remains an unconfirmed draft, never user fact.'
            : null,
        'rules': [
          'Return exactly one JSON object; do not wrap it in Markdown fences.',
          'requestId must exactly equal this requestId.',
          'Every referencedEvidenceId must be present in rankedEvidence.',
          requiresEvidenceWhenRankedEmpty
              ? 'When responseKind is ANSWER: if rankedEvidence is non-empty, reference at least one actual rankedEvidence[].evidenceId; if rankedEvidence is empty, ANSWER is forbidden in this mode — return INSUFFICIENT_EVIDENCE with non-empty segments instead.'
              : 'When responseKind is ANSWER and rankedEvidence is non-empty, reference at least one actual rankedEvidence[].evidenceId; an empty referencedEvidenceIds array is allowed only when no ranked evidence exists.',
          'knownEvidenceIds may validate omissions but must never be cited unless also ranked.',
          'ACTION_PROPOSAL is an untrusted proposal; it is not authorization or execution.',
          'If actionCapabilityAllowlist is empty, never return ACTION_PROPOSAL.',
          'A proposal may name only one capability in actionCapabilityAllowlist; the App still requires explicit confirmation.',
          'Do not claim SUCCEEDED for any action unless the App supplied a SUCCEEDED execution result.',
          'Use INSUFFICIENT_EVIDENCE when the supplied evidence cannot support the answer.',
        ],
      },
      'sessionStateMetadata': sessionStateMetadata,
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
      'boundaries': const [
        'userText is supplied separately as the original Native text input; do not rewrite or replace it.',
        'SessionStateSnapshot facts and source references are supplied once through the Native session_state_context field; use provenance and do not duplicate them.',
        'rankedEvidence contains only evidence IDs whose complete blocks are present in this request context.',
        'knownEvidenceIds may include dropped candidates; they are not allowed citations.',
        'sourceId is an App lookup pointer, not a verification or authority claim.',
        'executionResults are App-projected results; preserve UNKNOWN and never claim an unverified action succeeded.',
        'actionCapabilityAllowlist is the exact App-owned capability set for this request; it is not user consent.',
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
