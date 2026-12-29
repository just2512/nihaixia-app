import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;

import '../models/reasoning_request.dart';
import '../models/reasoning_response.dart';
import '../models/session_state_snapshot.dart';
import 'ai_context_prompt_builder.dart';
import 'ai_context_resolver.dart';
import 'assistant_knowledge_context.dart';
import 'reasoning_response_codec.dart';

/// Validates one knowledge-only Core-3 turn and resolves citations back to
/// App-owned source records. It intentionally has no capability registry.
class ReasoningKnowledgeAnswerResult {
  ReasoningKnowledgeAnswerResult({
    required this.decodeResult,
    this.answerText = '',
    List<String> sourceIds = const [],
    this.rawDiagnostics = const {},
  }) : sourceIds = List.unmodifiable(sourceIds);

  final ReasoningResponseDecodeResult decodeResult;
  final String answerText;
  final List<String> sourceIds;

  /// Non-content diagnostics for a rejected model reply (length, parse offset,
  /// closing-brace/truncation hints). Never contains model-produced text.
  final Map<String, Object?> rawDiagnostics;

  bool get isUsable => decodeResult.isUsable;
  String? get failureCode => isUsable || decodeResult.diagnostics.isEmpty
      ? null
      : decodeResult.diagnostics.first;
}

/// Explicit rejection categories for a structured ReasoningResponse.
///
/// Validation stays fail-closed in every category; the category only makes the
/// rejection cause unambiguous for user guidance, logs and regression tests.
enum ReasoningFailureCategory {
  /// Model output is not a parseable JSON object (truncated/malformed JSON).
  jsonParse,

  /// Parseable JSON violated the response schema or field/type contract.
  schema,

  /// ANSWER/evidence binding violated the ranked/known evidence allowlist.
  evidence,

  /// App-side protocol binding or internal contract failed.
  internalProtocolBinding,
}

class ReasoningKnowledgeAnswerAdapter {
  const ReasoningKnowledgeAnswerAdapter._();

  /// Classifies a structured-response rejection into exactly four categories:
  /// JSON parse error, schema error, evidence missing/unauthorized, or internal
  /// protocol binding failure. The validation decision itself is unchanged.
  static ReasoningFailureCategory failureCategory(String? code) {
    if (code == null || code.isEmpty) {
      return ReasoningFailureCategory.internalProtocolBinding;
    }
    const jsonParse = <String>{
      'REASONING_RESPONSE_INVALID_JSON',
      'REASONING_RESPONSE_ROOT_NOT_OBJECT',
      'REASONING_RESPONSE_NON_STRING_KEY',
    };
    if (jsonParse.contains(code)) return ReasoningFailureCategory.jsonParse;

    const evidence = <String>{
      'REASONING_RESPONSE_ANSWER_WITHOUT_EVIDENCE',
      'REASONING_RESPONSE_EVIDENCE_BINDING_INVALID',
      'REASONING_RESPONSE_TOOL_RESULT_NOT_CITED',
    };
    if (evidence.contains(code)) return ReasoningFailureCategory.evidence;
    const evidencePrefixes = <String>[
      'REASONING_RESPONSE_UNRANKED_EVIDENCE_REFERENCE:',
      'REASONING_RESPONSE_UNKNOWN_OMITTED_EVIDENCE:',
    ];
    if (evidencePrefixes.any(code.startsWith)) {
      return ReasoningFailureCategory.evidence;
    }

    const schema = <String>{
      'REASONING_RESPONSE_EMPTY_RENDERED_ANSWER',
      'REASONING_RESPONSE_DUPLICATE_LIST_VALUE',
      'REASONING_RESPONSE_KIND_STATUS_MISMATCH',
      'REASONING_RESPONSE_ATTACHMENT_RESULT_INVALID_OR_MISMATCHED',
      'REASONING_RESPONSE_UNEXPECTED_ATTACHMENT_RESULT',
      'REASONING_RESPONSE_ACTION_PROPOSAL_INVALID',
      'REASONING_RESPONSE_UNEXPECTED_ACTION_PROPOSAL',
      'REASONING_RESPONSE_SCHEMA_VERSION_UNSUPPORTED',
      'REASONING_RESPONSE_REQUEST_ID_INVALID',
      'REASONING_RESPONSE_CAPABILITY_NOT_REGISTERED',
      'REASONING_RESPONSE_CONTAINS_INTERNAL_PROVENANCE',
    };
    if (schema.contains(code)) return ReasoningFailureCategory.schema;
    const schemaPrefixes = <String>[
      'REASONING_RESPONSE_UNKNOWN_FIELD:',
      'REASONING_RESPONSE_REQUIRED_FIELD_MISSING:',
      'REASONING_RESPONSE_FIELD_INVALID:',
    ];
    if (schemaPrefixes.any(code.startsWith)) {
      return ReasoningFailureCategory.schema;
    }
    return ReasoningFailureCategory.internalProtocolBinding;
  }

  /// True for the three model-output categories (JSON parse, schema, evidence);
  /// false for internal protocol binding failures. The validation decision
  /// itself is unchanged; this only selects user-facing guidance.
  static bool isRecoverableFailureCode(String? code) =>
      failureCategory(code) != ReasoningFailureCategory.internalProtocolBinding;

  /// Materializes one explicitly anchored App knowledge entry as the complete
  /// request-local evidence for a contextual interpretation turn.
  ///
  /// This is not keyword retrieval or a CandidateEvidence projection: the
  /// source has already been resolved against its exact typed App anchor.
  /// App source IDs and backlinks stay in the source map, never in model text.
  static AssistantKnowledgeContextResult createContextualEntryContext({
    required AiResolvedKnowledgeEntry entry,
    required String evidenceId,
  }) {
    final normalizedEvidenceId = evidenceId.trim();
    if (normalizedEvidenceId.isEmpty) {
      throw ArgumentError.value(
        evidenceId,
        'evidenceId',
        'A contextual entry requires a request-local evidence ID.',
      );
    }
    final reference = entry.ref;
    if (reference.sourceId.trim().isEmpty ||
        reference.anchorId.trim().isEmpty ||
        reference.anchorVersion.trim().isEmpty) {
      throw ArgumentError(
        'A contextual entry requires a complete resolved App source reference.',
      );
    }
    final localBacklink = switch (reference.moduleId) {
      'formula' => () {
        final formulaId = entry.content['id'];
        if (formulaId is! String || formulaId.trim().isEmpty) {
          throw StateError(
            'Resolved formula entry is missing its local asset ID.',
          );
        }
        return 'assets/data/formulas.json#id=$formulaId';
      }(),
      // Other resolver-backed knowledge entries already store their stable
      // local locator in sourceId (for example herbs and Neijing records).
      _ => reference.sourceId,
    };
    return AssistantKnowledgeContextResult(
      text: normalizeNonDosageComponentNotes(
        AiContextPromptBuilder.buildKnowledgeEntryModelContext(entry: entry),
        entry.content['components'],
      ),
      sources: [
        AssistantKnowledgeSourceReference(
          sourceId: reference.sourceId,
          sourceLabel: 'App 当前知识条目',
          title: entry.title,
          localBacklink: localBacklink,
          sourceKind: reference.moduleId,
        ),
      ],
      status: AssistantKnowledgeRetrievalStatus.retrieved,
      knownEvidenceIds: [normalizedEvidenceId],
      rankedEvidence: [
        AssistantKnowledgeEvidenceReference(
          evidenceId: normalizedEvidenceId,
          sourceId: reference.sourceId,
        ),
      ],
    );
  }

  static ReasoningRequest createRequest({
    required String requestId,
    required int sessionId,
    required String userText,
    required String mode,
    required SessionStateSnapshot sessionState,
    required AssistantKnowledgeContextResult knowledge,
    List<String> allowedCapabilityIds = const [],
    List<ReasoningExecutionResult> executionResults = const [],
    ReasoningAttachmentType? attachmentType,
    bool attachmentPromptGenerated = false,
  }) {
    return ReasoningRequest(
      requestId: requestId,
      sessionId: sessionId,
      userText: userText,
      mode: mode,
      responseSchemaVersion: 1,
      sessionState: sessionState,
      rankedEvidence: knowledge.rankedEvidence
          .where((item) => knowledge.sourceIds.contains(item.sourceId))
          .map(
            (item) => ReasoningEvidenceReference(
              evidenceId: item.evidenceId,
              sourceId: item.sourceId,
            ),
          )
          .toList(growable: false),
      knownEvidenceIds: knowledge.knownEvidenceIds,
      executionResults: executionResults,
      allowedCapabilityIds: allowedCapabilityIds,
      attachmentType: attachmentType,
      attachmentPromptGenerated: attachmentPromptGenerated,
    );
  }

  static String evidenceIndexContext(ReasoningRequest request) =>
      request.rankedEvidence.isEmpty
      ? ''
      : '【本轮已完整提供、允许引用的证据 ID】\n' +
            request.rankedEvidence
                .map((item) => '- evidenceId=${item.evidenceId}')
                .join('\n');

  static const Set<String> _processingOnlyQuantityTokens = {
    '两', '枚', '个', '升', '合', '斤', '铢', '分', '钱', '片', '只', '具',
    '茎', '尺', '斗', '握', '把', '等分', '适量', '少许', '方寸匕', '钱匕',
  };

  /// Some source component `dosage` fields carry only a processing note (for
  /// example "熬" or "洗去腥"). Treat a value without any digit, CJK numeral or
  /// quantity unit as a processing note so the model never presents it as a
  /// dose. Generic detection only; no formula name is hardcoded.
  static bool _isProcessingNoteOnly(String dosage) {
    final value = dosage.trim();
    if (value.isEmpty) return false;
    if (RegExp(r'[0-9０-９]').hasMatch(value)) return false;
    if (RegExp(r'[一二三四五六七八九十百千万零半]').hasMatch(value)) {
      return false;
    }
    for (final token in _processingOnlyQuantityTokens) {
      if (value.contains(token)) return false;
    }
    return true;
  }

  /// Annotates processing-only component dosage values while preserving the
  /// original source text. Works for both the compact formula context and the
  /// generic JSON knowledge-entry context.
  static String normalizeNonDosageComponentNotes(
    String modelContextText,
    Object? components,
  ) {
    if (components is! List) return modelContextText;
    var text = modelContextText;
    for (final item in components) {
      if (item is! Map) continue;
      final raw = item['dosage'];
      if (raw is! String || !_isProcessingNoteOnly(raw)) continue;
      final dosage = raw.trim();
      final annotated = 'UNKNOWN（原载炮制说明：$dosage）';
      text = text
          .replaceAll('原载用量：$dosage', '原载用量：$annotated')
          .replaceAll(
            '"dosage":${jsonEncode(raw)}',
            '"dosage":${jsonEncode(annotated)}',
          );
    }
    return text;
  }

  /// Non-content diagnostics for a failed JSON parse. Never records the raw
  /// model reply or any segment text; only structural/parse metadata.
  static Map<String, Object?> invalidJsonDiagnostics(String raw) {
    final trimmed = raw.trim();
    final fenceStripped = _stripSurroundingFenceForDiagnostics(trimmed);
    int? parseOffset;
    Object? parseErrorKind;
    try {
      jsonDecode(fenceStripped);
    } on FormatException catch (error) {
      parseOffset = error.offset;
      parseErrorKind = error.message;
    } catch (error) {
      parseErrorKind = error.runtimeType.toString();
    }
    final lastChar = trimmed.isEmpty ? '' : trimmed[trimmed.length - 1];
    return {
      'rawLength': raw.length,
      'trimmedLength': trimmed.length,
      'hadCodeFence': fenceStripped != trimmed,
      'endsWithClosingBrace': lastChar == '}',
      'lastCharCategory': lastChar.isEmpty
          ? 'EMPTY'
          : lastChar == '}'
          ? 'CLOSING_BRACE'
          : lastChar == '"'
          ? 'QUOTE'
          : lastChar == ',' || lastChar == ':'
          ? 'JSON_DELIMITER'
          : 'OTHER',
      'parseOffset': parseOffset,
      'parseErrorKind': parseErrorKind,
      'likelyTruncated': lastChar != '}',
    };
  }

  static String _stripSurroundingFenceForDiagnostics(String text) {
    if (!text.startsWith('```') || !text.endsWith('```')) return text;
    final firstLineEnd = text.indexOf('\n');
    if (firstLineEnd < 0) return text;
    return text.substring(firstLineEnd + 1, text.length - 3).trim();
  }

  /// Decodes a structured conversation answer for any non-execution mode.
  ///
  /// Evidence-free ANSWER is allowed only when this request supplied no ranked
  /// evidence. Once evidence is supplied, every ANSWER must cite at least one
  /// request-local ranked ID. Capability-bearing requests are rejected here;
  /// tools mode must use the dedicated ACTION_PROPOSAL + consent + ledger path.
  static ReasoningKnowledgeAnswerResult decodeConversationAnswer({
    required String raw,
    required ReasoningRequest request,
    required AssistantKnowledgeContextResult knowledge,
  }) {
    if (request.mode == 'tools' || request.allowedCapabilityIds.isNotEmpty) {
      return _failure('REASONING_CONVERSATION_PATH_EXECUTION_MODE_FORBIDDEN');
    }
    return decodeAndResolve(
      raw: raw,
      request: request,
      knowledge: knowledge,
      requireEvidenceForAnswer: request.rankedEvidence.isNotEmpty,
    );
  }

  static ReasoningKnowledgeAnswerResult decodeAndResolve({
    required String raw,
    required ReasoningRequest request,
    required AssistantKnowledgeContextResult knowledge,
    bool requireEvidenceForAnswer = true,
  }) {
    final decoded = ReasoningResponseCodec.decode(
      raw: raw,
      expectedRequestId: request.requestId,
      rankedEvidenceIds: request.rankedEvidenceIds.toSet(),
      knownEvidenceIds: request.knownEvidenceIds.toSet(),
      // Learning knowledge answers never receive action capabilities.
      allowedCapabilityIds: const <String>{},
      expectedAttachmentType: request.attachmentType?.name,
    );
    final rawDiagnostics = !decoded.isUsable &&
            decoded.diagnostics.contains('REASONING_RESPONSE_INVALID_JSON')
        ? invalidJsonDiagnostics(raw)
        : const <String, Object?>{};
    if (rawDiagnostics.isNotEmpty) {
      debugPrint('[ReasoningResponse] invalid json diagnostics $rawDiagnostics');
    }
    return _resolveDecodedAndResolve(
      decoded: decoded,
      request: request,
      knowledge: knowledge,
      requireEvidenceForAnswer: requireEvidenceForAnswer,
      rawDiagnostics: rawDiagnostics,
    );
  }

  /// Resolves a Cloud Dispatcher result that has already passed the strict
  /// ReasoningResponseCodec through AiCloudReasoningResponseAdapter.
  ///
  /// This deliberately reuses the same App-owned evidence/source mapping and
  /// internal-provenance leak checks as the Native raw-response path. The
  /// method does not decode untrusted JSON or grant tool capabilities.
  static ReasoningKnowledgeAnswerResult resolveDecodedConversationAnswer({
    required ReasoningResponseDecodeResult decoded,
    required ReasoningRequest request,
    required AssistantKnowledgeContextResult knowledge,
    bool requireEvidenceForAnswer = true,
  }) {
    if (request.mode == 'tools' || request.allowedCapabilityIds.isNotEmpty) {
      return _failure('REASONING_CONVERSATION_PATH_EXECUTION_MODE_FORBIDDEN');
    }
    return _resolveDecodedAndResolve(
      decoded: decoded,
      request: request,
      knowledge: knowledge,
      requireEvidenceForAnswer: requireEvidenceForAnswer,
    );
  }

  static ReasoningKnowledgeAnswerResult _resolveDecodedAndResolve({
    required ReasoningResponseDecodeResult decoded,
    required ReasoningRequest request,
    required AssistantKnowledgeContextResult knowledge,
    required bool requireEvidenceForAnswer,
    Map<String, Object?> rawDiagnostics = const {},
  }) {
    final response = decoded.response;
    if (!decoded.isUsable || response == null) {
      return ReasoningKnowledgeAnswerResult(
        decodeResult: decoded,
        rawDiagnostics: rawDiagnostics,
      );
    }
    if (response.requestId != request.requestId ||
        response.status != decoded.status) {
      return _failure('REASONING_RESPONSE_DECODE_BINDING_MISMATCH');
    }
    if (response.referencedEvidenceIds.toSet().length !=
            response.referencedEvidenceIds.length ||
        response.referencedEvidenceIds.any(
          (id) => !request.rankedEvidenceIds.contains(id),
        ) ||
        response.omittedEvidenceIds.any(
          (id) => !request.knownEvidenceIds.contains(id),
        )) {
      return _failure('REASONING_RESPONSE_EVIDENCE_BINDING_INVALID');
    }
    if (response.actionProposal != null ||
        response.responseKind == ReasoningResponseKind.actionProposal) {
      return _failure('REASONING_KNOWLEDGE_PATH_ACTION_PROPOSAL_FORBIDDEN');
    }

    if (requireEvidenceForAnswer &&
        response.responseKind == ReasoningResponseKind.answer &&
        response.referencedEvidenceIds.isEmpty) {
      return _failure('REASONING_RESPONSE_ANSWER_WITHOUT_EVIDENCE');
    }

    final sourceIdByEvidenceId = <String, String>{
      for (final item in request.rankedEvidence) item.evidenceId: item.sourceId,
    };
    // A tool-result explanation must cite the App-supplied execution result
    // itself, not only unrelated retrieval evidence. Refuse an ANSWER that
    // ignores every tool-result evidenceId supplied for this request.
    if (request.executionResults.isNotEmpty &&
        response.responseKind == ReasoningResponseKind.answer) {
      final citesToolResult = response.referencedEvidenceIds.any((id) {
        final sourceId = sourceIdByEvidenceId[id];
        return sourceId != null &&
            sourceId.startsWith('assistant-tool-invocation:');
      });
      if (!citesToolResult) {
        return _failure('REASONING_RESPONSE_TOOL_RESULT_NOT_CITED');
      }
    }
    final sourceById = <String, AssistantKnowledgeSourceReference>{
      for (final source in knowledge.sources) source.sourceId: source,
    };
    final resolvedSourceIds = <String>[];
    final resolvedEvidenceIds = <String>[];
    for (final evidenceId in response.referencedEvidenceIds) {
      final sourceId = sourceIdByEvidenceId[evidenceId];
      if (sourceId == null || sourceId.trim().isEmpty) {
        return _failure('REASONING_RESPONSE_EVIDENCE_SOURCE_MAPPING_MISSING');
      }
      if (!sourceById.containsKey(sourceId)) {
        return _failure('REASONING_RESPONSE_SOURCE_NOT_RESOLVED');
      }
      if (!resolvedSourceIds.contains(sourceId)) {
        resolvedSourceIds.add(sourceId);
      }
      resolvedEvidenceIds.add(evidenceId);
    }

    final sections = <String>[
      if (response.attachmentResult?.attachmentType == 'image')
        '照片可直接观察到的内容：${response.attachmentResult!.observations.join('；')}',
      if (response.attachmentResult?.attachmentType == 'audio')
        '语音转写草稿（尚待用户核对，未作为用户确认事实）：\n${response.attachmentResult!.transcriptDraft}',
      ...response.segments
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty),
      if (response.unknowns.isNotEmpty) '待确认：${response.unknowns.join('；')}',
      if (response.conflicts.isNotEmpty) '存在冲突：${response.conflicts.join('；')}',
    ];
    final text = sections.join('\n\n');
    if (text.trim().isEmpty) {
      return _failure('REASONING_RESPONSE_EMPTY_RENDERED_ANSWER');
    }
    // Internal evidence/source identifiers and local locators remain App-side
    // metadata; reject a model segment that tries to surface any of them.
    final internalIds = <String>{
      ...resolvedSourceIds,
      ...resolvedEvidenceIds,
      ...request.knownEvidenceIds,
      ...request.rankedEvidenceIds,
      ...sourceById.keys,
    }.where((value) => value.length >= 5);
    final internalBacklinks = sourceById.values
        .map((source) => source.localBacklink.trim())
        .where((value) => value.isNotEmpty);
    final containsInternalId = internalIds.any(
      (value) =>
          RegExp('(^|[^A-Za-z0-9_])${RegExp.escape(value)}([^A-Za-z0-9_]|\$)')
              .hasMatch(text),
    );
    if (containsInternalId ||
        internalBacklinks.any((backlink) => text.contains(backlink)) ||
        RegExp(
          r'\b(?:sourceId|evidenceId)\s*[:=]',
          caseSensitive: false,
        ).hasMatch(text) ||
        RegExp(r'(^|\s)(?:assets/|/data/(?:user|data)/)\S+').hasMatch(text)) {
      return _failure('REASONING_RESPONSE_CONTAINS_INTERNAL_PROVENANCE');
    }
    return ReasoningKnowledgeAnswerResult(
      decodeResult: decoded,
      answerText: text,
      sourceIds: resolvedSourceIds,
    );
  }

  static ReasoningKnowledgeAnswerResult _failure(String code) =>
      ReasoningKnowledgeAnswerResult(
        decodeResult: ReasoningResponseDecodeResult(
          status: ReasoningResponseStatus.unknown,
          diagnostics: [code],
        ),
      );
}
