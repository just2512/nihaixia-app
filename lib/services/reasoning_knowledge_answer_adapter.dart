import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;

import '../data/formula_repository.dart';
import '../models/reasoning_request.dart';
import '../models/reasoning_response.dart';
import '../models/session_state_snapshot.dart';
import 'ai_context_prompt_builder.dart';
import 'ai_context_resolver.dart';
import 'assistant_knowledge_context.dart';
import 'formula_classic_mentions.dart';
import 'reasoning_response_codec.dart';

/// Validates one knowledge-only Core-3 turn and resolves citations back to
/// App-owned source records. It intentionally has no capability registry.
class ReasoningKnowledgeAnswerResult {
  ReasoningKnowledgeAnswerResult({
    required this.decodeResult,
    this.answerText = '',
    List<String> sourceIds = const [],
    List<String> resolvedEvidenceIds = const [],
    this.rawDiagnostics = const {},
    this.observedResponse,
    this.observedDecodeStatus,
  }) : sourceIds = List.unmodifiable(sourceIds),
       resolvedEvidenceIds = List.unmodifiable(resolvedEvidenceIds);

  final ReasoningResponseDecodeResult decodeResult;
  final String answerText;
  final List<String> sourceIds;

  /// Evidence IDs resolved from the model's structured references, in the
  /// model's cited order. Empty when the result was rejected.
  final List<String> resolvedEvidenceIds;

  /// Structured response observed before an App-side rejection (the JSON parse
  /// succeeded). Observability only: [isUsable] and [failureCode] ignore it.
  final ReasoningResponse? observedResponse;

  /// Decoder status observed before a post-parse rejection.
  final ReasoningResponseStatus? observedDecodeStatus;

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

/// Private provenance extension for the formula interpretation evidence. The
/// shared `FormulaInterpretationEvidence` DTO keeps its frozen shape; the
/// adapter only needs to know whether an attached classic clause has an
/// identifiable source book so a missing source is marked UNKNOWN rather than
/// silently invented.
class _FormulaInterpretationEvidenceWithSource
    extends FormulaInterpretationEvidence {
  _FormulaInterpretationEvidenceWithSource({
    required super.formulaName,
    required super.aliases,
    required super.components,
    required super.indication,
    required super.contraindication,
    required super.preparation,
    required super.explanation,
    required super.classicQuotes,
    required this.classicSourceUnknown,
  });

  final bool classicSourceUnknown;
}

class ReasoningKnowledgeAnswerAdapter {
  const ReasoningKnowledgeAnswerAdapter._();

  static const String truncatedAtOutputCapCode =
      ReasoningResponseCodec.truncatedAtOutputCapDiagnostic;
  static const String emptyModelResponseCode =
      ReasoningResponseCodec.emptyModelResponseDiagnostic;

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
      // Empty model output and truncation at the output cap are failures of
      // the model's unparseable reply, not App-side protocol binding.
      ReasoningResponseCodec.emptyModelResponseDiagnostic,
      ReasoningResponseCodec.truncatedAtOutputCapDiagnostic,
    };
    if (jsonParse.contains(code)) return ReasoningFailureCategory.jsonParse;

    const evidence = <String>{
      'REASONING_RESPONSE_ANSWER_WITHOUT_EVIDENCE',
      'REASONING_RESPONSE_EVIDENCE_BINDING_INVALID',
      'REASONING_RESPONSE_TOOL_RESULT_NOT_CITED',
      // Formula interpretation grounding gate: the reply asserts a claim,
      // unit or attribution the supplied evidence does not support. It is an
      // evidence-grounding rejection, not a structural schema violation.
      'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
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
      'REASONING_RESPONSE_FORMULA_INTERPRETATION_INCOMPLETE',
      'REASONING_RESPONSE_FORMULA_INTERPRETATION_SHALLOW',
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
    final formulaInterpretation = reference.moduleId == 'formula'
        ? _buildFormulaInterpretationEvidence(entry)
        : null;
    final normalizedContext = normalizeNonDosageComponentNotes(
      AiContextPromptBuilder.buildKnowledgeEntryModelContext(entry: entry),
      entry.content['components'],
    );
    final contextualModelContext = formulaInterpretation == null
        ? _appendContextualFieldAttribution(
            normalizedContext,
            reference.moduleId,
          )
        : _fitFormulaInterpretationContext(
            _enrichFormulaInterpretationContext(
              normalizedContext,
              formulaInterpretation,
            ),
          );
    return AssistantKnowledgeContextResult(
      text: contextualModelContext,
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
      formulaInterpretation: formulaInterpretation,
    );
  }

  /// Promotional wording that separates lecture-derived entry commentary from
  /// the classic original clause in the model-visible contextual surface.
  static const String _lectureCommentaryLabel = '讲稿整理观点（非古籍原文）：';

  /// Two-segment plan appended to the contextual formula context so the local
  /// model can produce an answer that satisfies the quality gate instead of
  /// restating only the formula positioning. Every requirement here maps to a
  /// gate check: structure coverage, evidence grounding, depth. The r18 E4B
  /// reply stopped after 105 characters (positioning + five herbs) even though
  /// the schema allowed 2 x 200 characters; naming the two segments and the
  /// exact items in each keeps the checklist followable without shrinking it.
  ///
  /// r19 device evidence: the 桂枝汤 reply ended mid-sentence ("...芍药") at
  /// exactly 200 characters in segment 2. The schema enforces a hard 200-char
  /// bound per segment, so the checklist names each segment and requires each
  /// to end on a complete sentence.
  ///
  /// r24 attribution contract: lecture commentary is no longer optional — when
  /// the entry supplies it the answer must label it 讲稿整理观点/讲稿观点, and
  /// when it does not the answer must disclose 讲稿观点：MISSING. Missing classic
  /// clauses, unconfirmed classic sources and AI-synthesised compatibility all
  /// carry explicit provenance labels; related formulas may only come from the
  /// attached App entries. See `_formulaSourceAttributionFailure` and
  /// `_formulaDepthFailure`.
  ///
  /// r26 device evidence: on a long entry (小柴胡汤, 7 components plus 2
  /// related formulas) the second segment hits the 200-character schema cap;
  /// while the lecture label was listed after the related-formula summary the
  /// model spent the whole allowance on related formulas and never emitted
  /// 讲稿观点 (probe lectureMarker=false, segments 151,199 / 152,200). Mandatory
  /// provenance labels now come before the optional related-formula summary,
  /// and the ratio clause repeats the original-unit requirement at the point
  /// of generation. No gate is relaxed by this checklist change.
  static const String _formulaCoverageChecklist =
      '【本轮必达要点】必须写两段，两段各不超过200字且句末收尾，不得写到一半被截断：\n'
      '第1段：方名/定位/证候/古籍原文（须标注）/煎服法/禁忌；无古籍原文标「古籍原文：MISSING」，出处不明标UNKNOWN。\n'
      '第2段：逐味药名+原载剂量+角色→「剂量比例」按原单位逐味说明→「配伍」/方义/君臣佐使须标（AI归纳）→必标「讲稿观点（非古籍原文）」引讲稿，无讲稿标「讲稿观点：MISSING」→余量内引已列方剂；加减标UNKNOWN/MISSING。\n'
      '古籍原文/App条目/讲稿观点/AI归纳分开，不混写不补造。';

  /// Shown when the resolver could not attach a classic clause; the model must
  /// not invent a source or quotation for the missing clause.
  static const String _missingClassicNote =
      '本条未附古籍原文，标「古籍原文：MISSING」；不得补造原文或出处。';

  static FormulaInterpretationEvidence? _buildFormulaInterpretationEvidence(
    AiResolvedKnowledgeEntry entry,
  ) {
    final content = entry.content;
    String stringField(String key) {
      final raw = content[key];
      return raw is String ? raw.trim() : '';
    }

    final components = <FormulaInterpretationComponent>[];
    final rawComponents = content['components'];
    if (rawComponents is List) {
      for (final item in rawComponents) {
        if (item is! Map) continue;
        final name = item['name'];
        if (name is! String || name.trim().isEmpty) continue;
        components.add(
          FormulaInterpretationComponent(
            name: name.trim(),
            dosage: item['dosage'] is String
                ? (item['dosage'] as String).trim()
                : '',
            role: item['role'] is String ? (item['role'] as String).trim() : '',
          ),
        );
      }
    }
    if (components.isEmpty) return null;

    final classicQuotes = <String>[];
    var classicSourceUnknown = false;
    var classicSourceCaptured = false;
    final clauses = content['relatedClassicClauses'];
    if (clauses is List) {
      for (final item in clauses) {
        if (item is! Map) continue;
        final quote = item['quote'];
        if (quote is String && quote.trim().isNotEmpty) {
          classicQuotes.add(quote.trim());
          if (!classicSourceCaptured) {
            final book = item['book'];
            classicSourceUnknown = book is! String || book.trim().isEmpty;
            classicSourceCaptured = true;
          }
        }
      }
    }

    final preparationParts = <String>{};
    for (final value in [stringField('dosage'), stringField('preparation')]) {
      if (value.isNotEmpty) preparationParts.add(value);
    }
    final formulaName = entry.title.trim().isNotEmpty
        ? entry.title.trim()
        : stringField('name');
    if (formulaName.isEmpty) return null;

    return _FormulaInterpretationEvidenceWithSource(
      formulaName: formulaName,
      aliases: stringField('alias')
          .split(',')
          .map((value) => value.trim())
          .where((value) => value.isNotEmpty)
          .toList(growable: false),
      components: components,
      indication: stringField('indication'),
      contraindication: stringField('contraindication'),
      preparation: preparationParts.join('。'),
      explanation: stringField('explanation'),
      classicQuotes: classicQuotes,
      classicSourceUnknown:
          classicSourceUnknown && classicQuotes.isNotEmpty,
    );
  }

  static String _enrichFormulaInterpretationContext(
    String modelContextText,
    FormulaInterpretationEvidence evidence,
  ) {
    var text = modelContextText;
    if (evidence.explanation.isNotEmpty) {
      // The entry explanation is lecture-derived commentary, not a classical
      // original text; label it before the model can quote it as fact.
      text = text.replaceFirst('App 条目解说：', _lectureCommentaryLabel);
    }
    if (evidence.classicQuotes.isNotEmpty) {
      text = text.replaceFirst(
        '经典原文摘录（出处 UNKNOWN）',
        '古籍原文（经典原文；出处 UNKNOWN）',
      );
      text = text.replaceFirst('经典原文摘录', '古籍原文（经典原文）');
    }
    if (text.contains(_formulaCoverageChecklist)) return text;
    final missingClassic = evidence.classicQuotes.isEmpty
        ? '\n$_missingClassicNote'
        : '';
    return '$text$missingClassic\n$_formulaCoverageChecklist';
  }

  /// Field-level source layers for the other contextual entry modules. The
  /// compact model context (`AiContextPromptBuilder.buildKnowledgeEntryModelContext`)
  /// only receives `module/title/content`; the module-specific builder that
  /// names lecture fields (`niNote`, `nishi`, herb commentary fields) is the
  /// legacy prefill path and is not used by contextual explanations. State the
  /// field provenance explicitly so lecture commentary is never presented as
  /// classical original text for six-meridian, herb, Neijing or case entries.
  static const Map<String, String> _contextualFieldAttributionByModule = {
    'herb':
        '【字段归属】original 为古代本草原文（引用时标“古籍原文”）；'
            'niNote、rongchuan、clinicalNotes、historicalNotes、herbComparisons '
            '为讲稿/历代注释整理观点（引用时须注明“讲稿观点”，不得写成古籍原文）；'
            '其余字段为 App 条目整理或归纳。',
    'meridian':
        '【字段归属】classicText 为 App 本地保存的《伤寒论》条文文字'
            '（本次未提供版本、卷次或页码，不得包装成已核验纸本原文或补造出处）；'
            'niNote 为 App 保存的倪师整理/解读文本（引用时须注明“讲稿观点”，'
            '不得改写成经典原文）；其余字段为 App 条目整理。',
    'neijing':
        '【字段归属】original 为经典原文（引用时标“古籍原文”）；'
            'source 为出处，缺失标 UNKNOWN；vernacular 为白话译解；'
            'nishi 为倪师解读（引用时须注明“讲稿观点”，保留其中【推断】标记，'
            '不得改写成经典原文）。',
    'neijing-entries':
        '【字段归属】original 为经典原文（引用时标“古籍原文”）；'
            'source 为出处，缺失标 UNKNOWN；vernacular 为白话译解；'
            'nishi 为倪师解读（引用时须注明“讲稿观点”，保留其中【推断】标记，'
            '不得改写成经典原文）。',
    'medical-cases':
        '【字段归属】date、patient、diagnosis、mechanism、western、formula、'
            'acupuncture、method、result、advice 为医案原始记录字段；'
            'view 为整理观点（须注明“整理观点”，不得改写成病例原始事实，'
            '也不得把个案泛化为普遍疗效）；missingFields 列出原记录缺失字段，不得补造。',
    'acupoint':
        '【字段归属】entry 内 needling（针刺）、moxibustion（灸法）、'
            'contraindication（禁忌）和 clinicalNotes（倪海厦临床心悟）均为 App 本地资料字段；'
            '须区分字段原文与整理内容，临床心悟属整理观点（标注“整理观点”），'
            '不代表经过独立临床证据验证。',
    'acupuncture':
        '【字段归属】entry 内 acupoints（穴位与方法）、notes、medicalCase 为 App 本地资料记录，'
            'source 标注资料来源（倪海厦经验或系统配方）；'
            '整理说明须与记录原文分开标注，不得补造未载穴位、机制或疗效。',
    'acupuncture-prescriptions':
        '【字段归属】entry 内 acupoints（穴位与方法）、notes、medicalCase 为 App 本地资料记录，'
            'source 标注资料来源（倪海厦经验或系统配方）；'
            '整理说明须与记录原文分开标注，不得补造未载穴位、机制或疗效。',
  };

  /// Hard device budget for a complete contextual formula model context. The
  /// local tokenizer is ~1 token per Chinese character and Find N2 proved that
  /// the fixed system/protocol/output reserve leaves roughly 900-1000 tokens
  /// for required evidence. The prompt builder already trims data to its own
  /// budget; this final guard covers post-processing growth such as processing
  /// note annotations and the coverage checklist. Related formulas are the
  /// last-priority material and are dropped from the end first, then optional
  /// lecture commentary is shortened, never the authoritative formula fields.
  static const int maxFormulaInterpretationContextCharacters = 1000;

  static String _fitFormulaInterpretationContext(String text) {
    const maxChars = maxFormulaInterpretationContextCharacters;
    if (text.length <= maxChars) return text;
    var result = text;
    const relatedMarker = '\n相关方剂（App条目）：\n';
    final relatedStart = result.indexOf(relatedMarker);
    if (relatedStart >= 0) {
      final tailStart = result.indexOf('\n【解读要求】', relatedStart);
      if (tailStart > relatedStart) {
        final head = result.substring(0, relatedStart);
        final tail = result.substring(tailStart);
        final block = result.substring(
          relatedStart + relatedMarker.length,
          tailStart,
        );
        final lines = block
            .split('\n')
            .map((line) => line.trim())
            .where((line) => line.isNotEmpty)
            .toList(growable: false);
        for (var keep = lines.length - 1; keep >= 1; keep--) {
          final candidate =
              '$head$relatedMarker${lines.take(keep).join('\n')}$tail';
          if (candidate.length <= maxChars) return candidate;
        }
        result = '$head$tail';
        if (result.length <= maxChars) return result;
      }
    }
    final commentPrefix = '\n$_lectureCommentaryLabel';
    final commentStart = result.indexOf(commentPrefix);
    if (commentStart >= 0) {
      final contentStart = commentStart + commentPrefix.length;
      final lineEnd = result.indexOf('\n', contentStart);
      if (lineEnd > contentStart) {
        final overflow = result.length - maxChars;
        final content = result.substring(contentStart, lineEnd);
        final keep = content.length - overflow - 1;
        if (keep > 0) {
          final shortened = '${content.substring(0, keep)}…';
          result =
              result.substring(0, contentStart) +
              shortened +
              result.substring(lineEnd);
          if (result.length <= maxChars) return result;
        }
        result = result.substring(0, commentStart) + result.substring(lineEnd);
      }
    }
    return result;
  }

  static String _appendContextualFieldAttribution(
    String modelContextText,
    String moduleId,
  ) {
    final attribution = _contextualFieldAttributionByModule[moduleId];
    if (attribution == null || modelContextText.contains(attribution)) {
      return modelContextText;
    }
    return '$modelContextText\n$attribution';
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
    '两',
    '枚',
    '个',
    '升',
    '合',
    '斤',
    '铢',
    '分',
    '钱',
    '片',
    '只',
    '具',
    '茎',
    '尺',
    '斗',
    '握',
    '把',
    '等分',
    '适量',
    '少许',
    '方寸匕',
    '钱匕',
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
          .replaceAll('（$dosage）', '（$annotated）')
          .replaceAll('（$dosage；', '（$annotated；')
          .replaceAll(
            '"dosage":${jsonEncode(raw)}',
            '"dosage":${jsonEncode(annotated)}',
          );
    }
    return text;
  }

  /// Non-content diagnostics for a failed JSON parse or empty model reply.
  /// Never records the raw model reply or any segment text; only structural,
  /// parse and generation-boundary metadata from Native.
  static Map<String, Object?> invalidJsonDiagnostics(
    String raw, {
    String? requestId,
    ReasoningGenerationBoundary? generationBoundary,
  }) {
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
    final leadingWhitespace = raw.length - raw.trimLeft().length;
    final trailingWhitespace = raw.length - raw.trimRight().length;
    final decodeAtCap = generationBoundary?.decodeAtCap;
    final emptyOutput = trimmed.isEmpty;
    // Only Native's benchmark-derived decode token count can prove the cap
    // was reached. LiteRT-LM 0.20.1 exposes no finish/stop reason, so that
    // field stays UNKNOWN instead of being guessed.
    final truncationAssessment = decodeAtCap == null
        ? 'UNKNOWN'
        : decodeAtCap
        ? (emptyOutput ? 'EMPTY_AT_OUTPUT_CAP' : 'TRUNCATED_AT_OUTPUT_CAP')
        : 'NOT_AT_OUTPUT_CAP';
    final diagnostics =
        <String, Object?>{
          if (requestId != null && requestId.isNotEmpty)
            'requestId': requestId,
          'rawLength': raw.length,
          'trimmedLength': trimmed.length,
          // r18 9ec2e9c3 had rawLength 2170 vs trimmedLength 448: 1722 code units
          // were whitespace. Recording where they sit separates a leading padding
          // spam from a trailing whitespace loop without logging model text.
          'leadingWhitespaceLength': leadingWhitespace,
          'trailingWhitespaceLength': trailingWhitespace,
          'whitespaceCharacterCount': raw.length - trimmed.length,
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
          // Preserve the unconditional parse-failure classification alongside
          // any narrower truncation/empty classification.
          'originalFailureCode': emptyOutput
              ? ReasoningResponseCodec.emptyModelResponseDiagnostic
              : ReasoningResponseCodec.invalidJsonDiagnostic,
          'finishReason': generationBoundary?.finishReason ?? 'UNKNOWN',
          'truncationAssessment': truncationAssessment,
          'truncationHint': emptyOutput
              ? 'EMPTY_OUTPUT'
              : lastChar == '}'
              ? 'CLOSING_BRACE_PRESENT'
              : 'NON_CLOSING_LAST_CHARACTER',
          'likelyTruncated': !emptyOutput && lastChar != '}',
        };
    final decodeTokens = generationBoundary?.decodeTokens;
    if (decodeTokens != null) diagnostics['decodeTokens'] = decodeTokens;
    final maxOutputTokens = generationBoundary?.maxOutputTokens;
    if (maxOutputTokens != null) {
      diagnostics['maxOutputTokens'] = maxOutputTokens;
    }
    if (decodeAtCap != null) diagnostics['decodeAtCap'] = decodeAtCap;
    return diagnostics;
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
    ReasoningGenerationBoundary? generationBoundary,
  }) {
    if (request.mode == 'tools' || request.allowedCapabilityIds.isNotEmpty) {
      return _failure('REASONING_CONVERSATION_PATH_EXECUTION_MODE_FORBIDDEN');
    }
    return decodeAndResolve(
      raw: raw,
      request: request,
      knowledge: knowledge,
      requireEvidenceForAnswer: request.rankedEvidence.isNotEmpty,
      generationBoundary: generationBoundary,
    );
  }

  static ReasoningKnowledgeAnswerResult decodeAndResolve({
    required String raw,
    required ReasoningRequest request,
    required AssistantKnowledgeContextResult knowledge,
    bool requireEvidenceForAnswer = true,
    ReasoningGenerationBoundary? generationBoundary,
  }) {
    final decoded = ReasoningResponseCodec.classifyParseFailure(
      decoded: ReasoningResponseCodec.decode(
        raw: raw,
        expectedRequestId: request.requestId,
        rankedEvidenceIds: request.rankedEvidenceIds.toSet(),
        knownEvidenceIds: request.knownEvidenceIds.toSet(),
        // Learning knowledge answers never receive action capabilities.
        allowedCapabilityIds: const <String>{},
        expectedAttachmentType: request.attachmentType?.name,
      ),
      generationBoundary: generationBoundary,
    );
    final parseFailed = !decoded.isUsable &&
        (decoded.diagnostics.contains(
              ReasoningResponseCodec.invalidJsonDiagnostic,
            ) ||
            decoded.diagnostics.contains(
              ReasoningResponseCodec.emptyModelResponseDiagnostic,
            ));
    final rawDiagnostics = parseFailed
        ? invalidJsonDiagnostics(
            raw,
            requestId: request.requestId,
            generationBoundary: generationBoundary,
          )
        : const <String, Object?>{};
    if (rawDiagnostics.isNotEmpty) {
      debugPrint(
        '[ReasoningResponse] invalid json diagnostics $rawDiagnostics',
      );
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
    // Post-parse rejections keep the observed structured response for
    // observability only; the rejection contract itself is unchanged.
    ReasoningKnowledgeAnswerResult reject(String code) =>
        ReasoningKnowledgeAnswerResult(
          decodeResult: ReasoningResponseDecodeResult(
            status: ReasoningResponseStatus.unknown,
            diagnostics: [code],
          ),
          observedResponse: response,
          observedDecodeStatus: decoded.status,
        );
    if (response.requestId != request.requestId ||
        response.status != decoded.status) {
      return reject('REASONING_RESPONSE_DECODE_BINDING_MISMATCH');
    }
    if (response.referencedEvidenceIds.toSet().length !=
            response.referencedEvidenceIds.length ||
        response.referencedEvidenceIds.any(
          (id) => !request.rankedEvidenceIds.contains(id),
        ) ||
        response.omittedEvidenceIds.any(
          (id) => !request.knownEvidenceIds.contains(id),
        )) {
      return reject('REASONING_RESPONSE_EVIDENCE_BINDING_INVALID');
    }
    if (response.actionProposal != null ||
        response.responseKind == ReasoningResponseKind.actionProposal) {
      return reject('REASONING_KNOWLEDGE_PATH_ACTION_PROPOSAL_FORBIDDEN');
    }

    if (requireEvidenceForAnswer &&
        response.responseKind == ReasoningResponseKind.answer &&
        response.referencedEvidenceIds.isEmpty) {
      return reject('REASONING_RESPONSE_ANSWER_WITHOUT_EVIDENCE');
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
        return reject('REASONING_RESPONSE_TOOL_RESULT_NOT_CITED');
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
        return reject('REASONING_RESPONSE_EVIDENCE_SOURCE_MAPPING_MISSING');
      }
      if (!sourceById.containsKey(sourceId)) {
        return reject('REASONING_RESPONSE_SOURCE_NOT_RESOLVED');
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
      return reject('REASONING_RESPONSE_EMPTY_RENDERED_ANSWER');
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
      return reject('REASONING_RESPONSE_CONTAINS_INTERNAL_PROVENANCE');
    }
    final formulaEvidence = knowledge.formulaInterpretation;
    if (formulaEvidence != null &&
        response.responseKind == ReasoningResponseKind.answer) {
      final qualityFailure = _validateFormulaInterpretationAnswer(
        evidence: formulaEvidence,
        segments: response.segments,
        unknowns: response.unknowns,
        userText: request.userText,
      );
      if (qualityFailure != null) {
        return reject(qualityFailure);
      }
    }
    return ReasoningKnowledgeAnswerResult(
      decodeResult: decoded,
      answerText: text,
      sourceIds: resolvedSourceIds,
      resolvedEvidenceIds: resolvedEvidenceIds,
    );
  }

  // ---------------------------------------------------------------------------
  // Contextual formula interpretation quality gate.
  //
  // The local E4B model tends to restate only the formula positioning and a
  // generic compatibility phrase while dropping the evidence-backed dosages,
  // decoction method, contraindications and classic clause, and sometimes
  // presents lecture-derived mechanism claims as established fact. This gate
  // is generic (no formula names or canned answers) and fails closed.
  //
  // The gate separates three dimensions so a schema-valid restatement is not
  // mistaken for a qualified interpretation:
  //  - structure completeness  -> ..._INCOMPLETE (evidence-backed fields)
  //  - evidence grounding      -> UNSUPPORTED_EVIDENCE_CLAIM (claims/units)
  //  - content depth           -> ..._SHALLOW (compatibility, ratio meaning,
  //                              explicit uncertainty for unprovided aspects)
  //
  // Grounding always applies to a contextual formula turn. Structure and depth
  // apply only when the user asks for a whole-entry interpretation; narrower
  // follow-up questions ("禁忌是什么") must not be rejected for omitting
  // unrelated fields.
  // ---------------------------------------------------------------------------

  static const String _incompleteFormulaCode =
      'REASONING_RESPONSE_FORMULA_INTERPRETATION_INCOMPLETE';
  static const String _shallowFormulaCode =
      'REASONING_RESPONSE_FORMULA_INTERPRETATION_SHALLOW';
  static const String _unsupportedClaimCode =
      'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM';

  static const Set<String> _wholeInterpretationMarkers = {
    '深入解读',
    '全面解读',
    '完整解读',
    '系统解读',
    '整体解读',
  };

  /// Markers unique to the whole-entry interpretation intent. A narrow
  /// follow-up that merely contains "深入解读" (for example "深入解读一下
  /// 桂枝汤的禁忌") must stay on evidence grounding only.
  static const Set<String> _wholeInterpretationScopeMarkers = {
    '方剂定位',
    '整体组方',
    '逐味',
    '每味药',
    '配伍逻辑',
    '比例意义',
    '条文/证候',
    '适用边界',
    '核心配伍',
  };

  static const Set<String> _lectureAttributionMarkers = {
    '讲稿',
    '条目解说',
    '倪师',
    '倪海厦',
    '讲义',
    '整理观点',
    '讲稿观点',
    '相关方剂',
  };

  /// Modern/physiological explanation derived from the entry commentary may
  /// also be marked as such instead of "讲稿观点", but never as a classic text.
  static const Set<String> _modernAttributionMarkers = {
    ..._lectureAttributionMarkers,
    '现代解释',
    '现代药理',
  };

  static const Set<String> _classicAttributionMarkers = {
    '原文',
    '经典',
    '古籍',
    '条文',
    '主之',
    '记载',
    '伤寒论',
    '金匮',
    '内经',
    '本经',
  };

  /// Explicit lecture-viewpoint attribution for a whole formula
  /// interpretation. The shortest requested label is 讲稿观点; the context
  /// field label (讲稿整理观点（非古籍原文）) and source-carrying synonyms such
  /// as 倪师/讲义/条目解说 are accepted too so a rounded paraphrase is not
  /// falsely rejected. "相关方剂" alone is not sufficient.
  static const List<String> _explicitLectureAttributionMarkers = [
    '讲稿整理观点',
    '讲稿观点',
    '整理观点',
    '讲稿',
    '讲义',
    '倪师',
    '倪海厦',
    '条目解说',
  ];

  /// The model must not declare the lecture viewpoint missing/unknown when the
  /// App supplied one. Only a direct label such as "讲稿观点：MISSING" matches;
  /// "讲稿观点：加减未载（UNKNOWN）" is a legitimate partial-unknown statement.
  static final RegExp _lectureMarkedMissingPattern = RegExp(
    r'讲稿(?:整理)?观点\s*[：:]?\s*(?:MISSING|UNKNOWN)',
  );

  /// Required explicit disclosure when the entry carries no lecture
  /// commentary at all.
  static final RegExp _lectureMissingDisclosurePattern = RegExp(
    r'讲稿(?:整理)?观点\s*[：:]\s*MISSING',
  );

  /// Explicit disclosure that no classic original clause is attached, or that
  /// an attached clause has no confirmable source. Accepts the existing
  /// UNKNOWN/MISSING/未载 wording so legacy positives remain valid.
  static final RegExp _missingClassicDisclosurePattern = RegExp(
    r'(?:未附|未载|未提供|未收载|缺少?|无)古籍原文|'
    r'古籍原文[^。；;\n]{0,12}(?:MISSING|UNKNOWN|未附|未载|未提供|未收载|缺失|不详|无法确认)',
  );

  /// Explicit disclosure that an attached classic clause has no confirmable
  /// source book (must be tied to 出处/来源/古籍原文, not any unrelated UNKNOWN).
  static final RegExp _classicSourceUnknownDisclosurePattern = RegExp(
    r'出处[^。；;\n]{0,8}(?:UNKNOWN|无法确认|未注明|不详)|'
    r'来源[^。；;\n]{0,8}(?:UNKNOWN|无法确认|未注明|不详)|'
    r'(?:UNKNOWN|无法确认|未注明)[^。；;\n]{0,8}(?:出处|来源)|'
    r'古籍原文[^。；;\n]{0,12}(?:出处\s*)?(?:UNKNOWN|无法确认|未注明)',
  );

  /// Explicit AI-synthesis attribution for compatibility / 君臣佐使 / 方义.
  /// Accepts short explicit variants (AI归纳 / AI 归纳 / AI分析 / 归纳 / 推断 /
  /// 推论) so a valid attribution is not rejected over wording alone.
  static final RegExp _aiSynthesisAttributionPattern = RegExp(
    r'AI\s*(?:归纳|分析|推断|总结|综合|推导)|归纳|推断|推论',
    caseSensitive: false,
  );

  /// Compatibility / 君臣佐使 / 方义 terms that must carry AI-synthesis
  /// attribution when the model introduces them. Narrower than
  /// `_relationMarkers` (no single characters such as 配/伍 or incidental
  /// 共同/同用) and evidence-aware: a marker that is already part of the
  /// supplied lecture commentary (for example 麻黄附子细辛汤's "三药合力，
  /// 表里双解") is evidence-grounded lecture wording, so quoting it under an
  /// explicit 讲稿 attribution must not additionally demand an AI 归纳 label.
  /// Analytic wording the lecture does not supply still fails closed.
  static const List<String> _aiSynthesisMarkers = [
    '配伍',
    '方义',
    '君臣佐使',
    '君臣',
    '君药',
    '臣药',
    '佐药',
    '使药',
    '为君',
    '为臣',
    '为佐',
    '为使',
    '主药',
    '辅药',
    '相配',
    '相须',
    '相使',
    '相畏',
    '相恶',
    '相反',
    '相杀',
    '协同',
    '相辅相成',
    '制约',
    '相制',
    '相济',
    '监制',
    '共奏',
    '合力',
    '合为',
    '共为',
    '兼顾',
    '表里双解',
    '一散一收',
    '一收一散',
    '互为',
  ];

  /// AI-synthesis markers the answer uses that the supplied lecture commentary
  /// does NOT contain. Only these are analytic wording the model introduced on
  /// its own, so only these require an AI 归纳 label.
  static bool _hasNonLectureAiSynthesisMarker({
    required FormulaInterpretationEvidence evidence,
    required String answerClean,
  }) {
    final lectureClean = _stripForFormulaMatch(evidence.explanation);
    return _aiSynthesisMarkers.any((marker) {
      final clean = _stripForFormulaMatch(marker);
      return clean.isNotEmpty &&
          answerClean.contains(clean) &&
          !lectureClean.contains(clean);
    });
  }

  /// AI-synthesis markers the answer shares verbatim with the supplied lecture
  /// commentary (for example 麻黄附子细辛汤's "三药合力，表里双解"). Reported
  /// in the content-free probe so a device log can distinguish a lecture quote
  /// from model-added analysis. Does not by itself trigger the AI gate.
  static bool _hasLectureAiSynthesisMarker({
    required FormulaInterpretationEvidence evidence,
    required String answerClean,
  }) {
    final lectureClean = _stripForFormulaMatch(evidence.explanation);
    return _aiSynthesisMarkers.any((marker) {
      final clean = _stripForFormulaMatch(marker);
      return clean.isNotEmpty &&
          answerClean.contains(clean) &&
          lectureClean.contains(clean);
    });
  }

  /// Classic works that must not be asserted as a source when the attached
  /// clause has no confirmable source book (unless the supplied entry text
  /// itself mentions that work).
  static const List<String> _classicSourceBookNames = [
    '伤寒论',
    '金匮要略',
    '金匮',
    '黄帝内经',
    '内经',
    '神农本草经',
    '本经',
    '难经',
  ];

  /// Modern/physiological mechanism wording that the local lecture-derived
  /// entry explanation carries; when used it must be attributed to lecture
  /// commentary and never presented as a classical original statement.
  static const List<String> _derivativeMechanismTerms = [
    '静脉',
    '动脉',
    '血液循环',
    '免疫',
    '病毒',
    '细菌',
    '炎症',
    '肠胃',
    '胃肠蠕动',
    '刺激肠胃',
    '解百毒',
    '受体',
    '药理',
    '代谢',
    '激素',
    '细胞',
    '神经',
    '酶',
    '血管',
    '血流',
    '循环',
    '扩张',
    '收缩',
    '平滑肌',
    '分泌',
    '吸收',
    '抗菌',
    '抗炎',
    '抗病毒',
    '镇痛',
    '镇静',
    '利尿',
    '解热',
    '退热',
    '体温',
  ];

  /// An analytic claim (compatibility / 君臣佐使 / 方义) is AI synthesis, not a
  /// classical statement; it must never be attributed to 原文/古籍/经典/条文.
  static final RegExp _analyticClassicAttributionPattern = RegExp(
    r'(?:古籍|原文|经典|条文)[^。；;，,]{0,6}(?:君臣佐使|君臣|君药|臣药|佐药|使药|方义|配伍|现代|归纳)',
  );

  /// Clause-level markers that express a relationship between at least two
  /// named components (compatibility / 方义 / 君臣佐使), not a bare role list.
  static const List<String> _relationMarkers = [
    '配伍',
    '方义',
    '君臣佐使',
    '君臣',
    '君药',
    '臣药',
    '佐药',
    '使药',
    '为君',
    '为臣',
    '为佐',
    '为使',
    '主药',
    '辅药',
    '相配',
    '配以',
    '配',
    '伍',
    '辅以',
    '佐以',
    '佐助',
    '使以',
    '配合',
    '相须',
    '相使',
    '相畏',
    '相恶',
    '相反',
    '相杀',
    '协同',
    '相辅相成',
    '制约',
    '相制',
    '相济',
    '监制',
    '共奏',
    '合力',
    // Evidence-grounded collective relationship wording (for example the
    // 桂枝汤 lecture "五味药调和营卫"). Kept out of `_aiSynthesisMarkers`:
    // this is the entry's own lecture statement, not an AI synthesis that
    // would require an extra AI attribution label. "调和诸药" is a single-herb
    // role and is deliberately not a relationship marker.
    '调和营卫',
    '调和阴阳',
    '调和气血',
    '调和脏腑',
    '调和脾胃',
    '调和寒热',
    '调和表里',
    '调和肝脾',
    '调和肠胃',
    '营卫调和',
    '营卫和调',
    '和营卫',
    '共同',
    '同用',
    '合用',
    '并用',
    '合为',
    '共为',
    '兼顾',
    '表里双解',
    '一散一收',
    '一收一散',
    '互为',
    '主导',
    '为主',
    '为辅',
    '配比',
    '相合',
    '相协',
    '相伍',
    '伍用',
    '搭配',
  ];

  /// Sentence-level markers that explain what the original dosage ratio means
  /// (equal amounts, relative weight, chief/deputy role) rather than merely
  /// repeating numbers.
  static const List<String> _ratioMarkers = [
    '等量',
    '相等',
    '相同',
    '同量',
    '等分',
    '比例',
    '相对',
    '倍',
    '多于',
    '少于',
    '重于',
    '轻于',
    '为主',
    '为君',
    '为臣',
    '为佐',
    '为使',
    '各',
    '均',
    '用量',
    '等份',
    '均等',
    '同等',
    '配比',
    '剂量比',
    '比例关系',
  ];

  /// Explicit acknowledgement of aspects the entry does not provide (for
  /// example 加减法 or modern dose conversion).
  static const List<String> _uncertaintyMarkers = [
    'UNKNOWN',
    'MISSING',
    '未载',
    '未提供',
    '未给出',
    '未注明',
    '未说明',
    '未记载',
    '未收载',
    '未列',
    '不详',
    '无法确认',
    '待确认',
    '缺载',
    '条目未',
  ];

  static const Set<String> _missingEvidenceMarkers = {
    'MISSING',
    'UNKNOWN',
    '未知',
    '未载',
    '未提供',
  };

  /// Narrow follow-up questions that explicitly ask for a differential (鉴别)
  /// or modification (加减) answer. When the App supplied related formulas for
  /// the current entry, the answer must actually use at least one of them (or
  /// acknowledge the gap) instead of answering with generic wording.
  static const List<String> _differentialQuestionMarkers = [
    '鉴别',
    '区别',
    '异同',
    '不同',
    '对比',
    '比较',
    '区分',
    '相比',
  ];

  /// Comparison wording that is explicit even without another formula name;
  /// "区别/不同" alone may describe syndrome-level questions that do not ask
  /// for a formula differential.
  static const List<String> _explicitDifferentialQuestionMarkers = [
    '鉴别',
    '异同',
    '对比',
    '比较',
    '区分',
    '相比',
  ];

  static const List<String> _modificationQuestionMarkers = [
    '加减',
    '化裁',
    '变方',
    '衍生',
    '类方',
    '加味',
    '减味',
  ];

  static final RegExp _quantityTokenPattern = RegExp(
    r'[0-9０-９一二三四五六七八九十百千半]+(?:两|枚|个|升|合|钱|铢|斤|克|片|只|具|株|斗)',
  );

  static final RegExp _modernUnitPattern = RegExp(
    r'[0-9０-９]+\s*(?:克|g|mg|ml|毫升)',
    caseSensitive: false,
  );

  static String _stripForFormulaMatch(String input) =>
      input.replaceAll(RegExp(r'[^A-Za-z0-9\u4e00-\u9fff]'), '');

  static Set<String> _formulaTrigrams(String cleaned) {
    if (cleaned.isEmpty) return const <String>{};
    if (cleaned.length <= 2) return {cleaned};
    return {
      for (var i = 0; i + 2 < cleaned.length; i++) cleaned.substring(i, i + 3),
    };
  }

  static Set<String> _distinctiveFormulaTrigrams(
    String fieldClean,
    String primaryClean,
  ) {
    final all = _formulaTrigrams(fieldClean);
    final distinctive = all
        .where((trigram) => !primaryClean.contains(trigram))
        .toSet();
    return distinctive.isEmpty ? all : distinctive;
  }

  static bool _requiresWholeFormulaInterpretation(String userText) =>
      _wholeInterpretationMarkers.any(userText.contains) &&
      _wholeInterpretationScopeMarkers.any(userText.contains);

  static bool _componentRoleCovered(String role, String answerClean) {
    for (final part in role.split(RegExp(r'[，,、；;。\s]'))) {
      final cleaned = _stripForFormulaMatch(part);
      if (cleaned.length < 2) continue;
      if (cleaned.length <= 2) {
        if (answerClean.contains(cleaned)) return true;
        continue;
      }
      // Require a three-character match to count a role as covered; a bare
      // two-character bigram such as "发汗" is too easy to hit by keyword
      // stuffing without stating the component's actual role.
      for (var i = 0; i + 3 <= cleaned.length; i++) {
        if (answerClean.contains(cleaned.substring(i, i + 3))) return true;
      }
    }
    return false;
  }

  /// Debug-only, content-free diagnostics for the contextual formula gates.
  /// Emits a stable gate/failure/sub-reason triple so a device logcat can
  /// pinpoint which requirement failed without ever logging answer or user
  /// text. Logging never changes the returned failure code.
  static String _formulaGateFailure(String gate, String code, String sub) {
    assert(() {
      final shortCode = code == _incompleteFormulaCode
          ? 'INCOMPLETE'
          : code == _shallowFormulaCode
          ? 'SHALLOW'
          : code == _unsupportedClaimCode
          ? 'UNSUPPORTED'
          : code;
      debugPrint('[FormulaGate] gate=$gate code=$shortCode sub=$sub');
      return true;
    }());
    return code;
  }

  static String? _validateFormulaInterpretationAnswer({
    required FormulaInterpretationEvidence evidence,
    required List<String> segments,
    required List<String> unknowns,
    required String userText,
  }) {
    final segmentTexts = segments
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
    if (segmentTexts.isEmpty) {
      return _formulaGateFailure('coverage', _incompleteFormulaCode, 'empty');
    }
    final answerText = segmentTexts.join('\n');
    final answerClean = _stripForFormulaMatch(answerText);
    final related = FormulaRelatedContextService.relatedForName(
      evidence.formulaName,
    );
    assert(() {
      final hasLecture = evidence.explanation.trim().isNotEmpty;
      final hasLectureMarker = _explicitLectureAttributionMarkers.any(
        (marker) => answerClean.contains(_stripForFormulaMatch(marker)),
      );
      final hasLectureQuote = _hasLectureAiSynthesisMarker(
        evidence: evidence,
        answerClean: answerClean,
      );
      final hasSynthesis = _hasNonLectureAiSynthesisMarker(
        evidence: evidence,
        answerClean: answerClean,
      );
      final hasAiAttribution = _aiSynthesisAttributionPattern.hasMatch(
        answerText,
      );
      final hasRelation = _relationMarkers.any(
        (marker) => answerClean.contains(_stripForFormulaMatch(marker)),
      );
      final hasRatio = _ratioMarkers.any(
        (marker) => answerClean.contains(_stripForFormulaMatch(marker)),
      );
      final segLengths = segmentTexts.map((item) => item.length).join(',');
      debugPrint(
        '[FormulaGate] gate=probe code=OK sub=segments '
        'segCount=${segmentTexts.length} segLengths=$segLengths '
        'lecturePresent=$hasLecture lectureMarker=$hasLectureMarker '
        'aiSynthesis=$hasSynthesis aiLectureQuote=$hasLectureQuote '
        'aiAttribution=$hasAiAttribution '
        'relation=$hasRelation ratio=$hasRatio '
        'classicPresent=${evidence.classicQuotes.isNotEmpty} '
        'relatedCount=${related.length}',
      );
      return true;
    }());
    // The rendered related-formula context only carries the name, component
    // names and indication; keep the grounding allowlist aligned with what the
    // model actually sees (related explanations still participate in the
    // lecture-attribution check below).
    final relatedStructuredRaw = related
        .map(
          (reference) => [
            reference.formula.name,
            ...reference.formula.components.map((component) => component.name),
            reference.formula.indication,
          ].join('。'),
        )
        .join('。');

    final nonQuotePrimaryRaw = <String>[
      evidence.formulaName,
      ...evidence.aliases,
      evidence.indication,
      ...evidence.components.map(
        (component) => '${component.name}${component.role}',
      ),
      ...evidence.components.map(
        (component) => '${component.name}${component.dosage}',
      ),
      if (relatedStructuredRaw.isNotEmpty) relatedStructuredRaw,
    ].join('。');
    final primaryRaw = <String>[
      nonQuotePrimaryRaw,
      ...evidence.classicQuotes,
    ].join('。');
    final nonQuotePrimaryClean = _stripForFormulaMatch(nonQuotePrimaryRaw);
    final primaryClean = _stripForFormulaMatch(primaryRaw);
    final evidenceClean = _stripForFormulaMatch(
      [
        primaryRaw,
        evidence.contraindication,
        evidence.preparation,
        evidence.explanation,
      ].join('。'),
    );

    final attributionFailure = _formulaAttributionFailure(
      evidence: evidence,
      related: related,
      segmentTexts: segmentTexts,
      primaryClean: primaryClean,
      answerClean: answerClean,
      evidenceClean: evidenceClean,
    );
    if (attributionFailure != null) return attributionFailure;

    final quantityFailure = _formulaUnsupportedQuantityFailure(
      answerText: answerText,
      answerClean: answerClean,
      evidenceClean: evidenceClean,
    );
    if (quantityFailure != null) return quantityFailure;

    final doseClaimFailure = _formulaDoseUnitClaimFailure(
      evidence: evidence,
      answerText: answerText,
    );
    if (doseClaimFailure != null) return doseClaimFailure;

    final otherFormulaFailure = _formulaUnsupportedFormulaNameFailure(
      evidence: evidence,
      answerClean: answerClean,
      evidenceClean: evidenceClean,
    );
    if (otherFormulaFailure != null) return otherFormulaFailure;

    final relatedFollowUpFailure = _formulaRelatedFollowUpFailure(
      evidence: evidence,
      related: related,
      answerText: answerText,
      answerClean: answerClean,
      userText: userText,
    );
    if (relatedFollowUpFailure != null) return relatedFollowUpFailure;

    if (!_requiresWholeFormulaInterpretation(userText)) {
      return null;
    }

    final structureFailure = _formulaCoverageFailure(
      evidence: evidence,
      answerClean: answerClean,
      answerText: answerText,
      primaryClean: primaryClean,
      nonQuotePrimaryClean: nonQuotePrimaryClean,
    );
    if (structureFailure != null) return structureFailure;

    final depthFailure = _formulaDepthFailure(
      evidence: evidence,
      answerText: answerText,
      unknowns: unknowns,
    );
    if (depthFailure != null) return depthFailure;

    return _formulaSourceAttributionFailure(
      evidence: evidence,
      answerText: answerText,
      answerClean: answerClean,
    );
  }

  static bool _classicSourceUnknown(FormulaInterpretationEvidence evidence) =>
      evidence is _FormulaInterpretationEvidenceWithSource &&
      evidence.classicSourceUnknown &&
      evidence.classicQuotes.isNotEmpty;

  /// Whole-interpretation source provenance contract:
  ///  - lecture commentary present -> must be explicitly labelled as
  ///    讲稿观点/讲稿整理观点 (non-classic), and must not be declared missing;
  ///  - no lecture commentary -> must disclose "讲稿观点：MISSING";
  ///  - any compatibility / 君臣佐使 / 方义 synthesis the model adds beyond the
  ///    supplied lecture must be attributed as AI 归纳 (never a classical
  ///    original). Wording the lecture itself supplies is covered by the
  ///    explicit lecture label above and does not additionally require AI 归纳.
  static String? _formulaSourceAttributionFailure({
    required FormulaInterpretationEvidence evidence,
    required String answerText,
    required String answerClean,
  }) {
    final hasLectureCommentary = evidence.explanation.trim().isNotEmpty;
    if (hasLectureCommentary) {
      final hasAttribution = _explicitLectureAttributionMarkers.any(
        (marker) => answerClean.contains(_stripForFormulaMatch(marker)),
      );
      if (!hasAttribution) {
        return _formulaGateFailure(
          'source_attribution',
          _unsupportedClaimCode,
          'lecture_attribution_missing',
        );
      }
      if (_lectureMarkedMissingPattern.hasMatch(answerText)) {
        return _formulaGateFailure(
          'source_attribution',
          _unsupportedClaimCode,
          'lecture_marked_missing',
        );
      }
    } else if (!_lectureMissingDisclosurePattern.hasMatch(answerText)) {
      return _formulaGateFailure(
        'source_attribution',
        _incompleteFormulaCode,
        'lecture_missing_disclosure',
      );
    }
    final hasSynthesis = _hasNonLectureAiSynthesisMarker(
      evidence: evidence,
      answerClean: answerClean,
    );
    if (hasSynthesis && !_aiSynthesisAttributionPattern.hasMatch(answerText)) {
      return _formulaGateFailure(
        'source_attribution',
        _unsupportedClaimCode,
        'ai_synthesis_missing',
      );
    }
    return null;
  }

  static String? _formulaAttributionFailure({
    required FormulaInterpretationEvidence evidence,
    required List<FormulaRelatedReference> related,
    required List<String> segmentTexts,
    required String primaryClean,
    required String answerClean,
    required String evidenceClean,
  }) {
    // A classic clause whose source book cannot be confirmed must not be
    // attributed to a specific classic work that the supplied evidence never
    // names. Do not fabricate 原典出处.
    if (_classicSourceUnknown(evidence)) {
      for (final book in _classicSourceBookNames) {
        final cleanBook = _stripForFormulaMatch(book);
        if (cleanBook.isEmpty || !answerClean.contains(cleanBook)) continue;
        if (evidenceClean.contains(cleanBook)) continue;
        return _formulaGateFailure(
          'attribution',
          _unsupportedClaimCode,
          'classic_source_fabricated',
        );
      }
    }
    // Lecture-only wording reused by the answer needs an explicit source
    // attribution somewhere in the answer; modern mechanism terms need a
    // same-segment attribution and must not be attributed to a classic text.
    // Related formulas' explanations are lecture-derived as well.
    final explanationClean = _stripForFormulaMatch(
      [
        evidence.explanation,
        ...related.map((reference) => reference.formula.explanation),
      ].join('。'),
    );
    final lectureOnlyTrigrams = _formulaTrigrams(explanationClean)
        .where((trigram) => !primaryClean.contains(trigram))
        .toSet();
    final hasAnyAttribution = _lectureAttributionMarkers.any(
      (marker) => answerClean.contains(_stripForFormulaMatch(marker)),
    );
    final reusedLectureTrigrams = lectureOnlyTrigrams
        .where(answerClean.contains)
        .length;
    // A single incidental shared phrase is tolerated; substantive reuse of
    // lecture-only wording requires an explicit source attribution.
    if (!hasAnyAttribution && reusedLectureTrigrams >= 2) {
      return _formulaGateFailure(
        'attribution',
        _unsupportedClaimCode,
        'lecture_reuse_unattributed',
      );
    }
    for (final segment in segmentTexts) {
      final clean = _stripForFormulaMatch(segment);
      final segmentHasAttribution = _modernAttributionMarkers.any(
        (marker) => clean.contains(_stripForFormulaMatch(marker)),
      );
      for (final term in _derivativeMechanismTerms) {
        final cleanTerm = _stripForFormulaMatch(term);
        if (cleanTerm.isEmpty || !clean.contains(cleanTerm)) continue;
        if (primaryClean.contains(cleanTerm)) continue;
        if (!segmentHasAttribution) {
          return _formulaGateFailure(
            'attribution',
            _unsupportedClaimCode,
            'modern_term_unattributed',
          );
        }
        if (_attributesTermToClassic(segment, term)) {
          return _formulaGateFailure(
            'attribution',
            _unsupportedClaimCode,
            'modern_term_classic_attribution',
          );
        }
      }
      // 配伍/方义/君臣佐使 is AI synthesis, never a classical statement.
      final analyticMatch = _analyticClassicAttributionPattern.firstMatch(
        segment,
      );
      if (analyticMatch != null) {
        final matched = analyticMatch.group(0)!;
        // Allow the wording only when it is literally part of an App-supplied
        // classic quote.
        final isSuppliedQuote = evidence.classicQuotes.any(
          (quote) => quote.contains(matched),
        );
        if (!isSuppliedQuote) {
          return _formulaGateFailure(
            'attribution',
            _unsupportedClaimCode,
            'analytic_classic_attribution',
          );
        }
      }
    }
    return null;
  }

  static bool _attributesTermToClassic(String segment, String term) {
    var searchFrom = 0;
    while (true) {
      final index = segment.indexOf(term, searchFrom);
      if (index < 0) return false;
      final start = index - 16 < 0 ? 0 : index - 16;
      final prefix = segment.substring(start, index);
      if (const ['原文', '古籍', '经典', '条文'].any(prefix.contains)) {
        return true;
      }
      searchFrom = index + term.length;
    }
  }

  static String? _formulaUnsupportedQuantityFailure({
    required String answerText,
    required String answerClean,
    required String evidenceClean,
  }) {
    if (_modernUnitPattern.hasMatch(answerText)) {
      final match = _modernUnitPattern.firstMatch(answerText)!.group(0)!;
      if (!evidenceClean.contains(_stripForFormulaMatch(match))) {
        // Evidence never carries modern-unit conversions; fail closed.
        return _formulaGateFailure(
          'quantity',
          _unsupportedClaimCode,
          'modern_unit_unsupported',
        );
      }
    }
    final evidenceUnits = <String>{};
    for (final match in _quantityTokenPattern.allMatches(evidenceClean)) {
      final token = match.group(0)!;
      if (token.isNotEmpty) evidenceUnits.add(token[token.length - 1]);
    }
    for (final match in _quantityTokenPattern.allMatches(answerClean)) {
      final token = match.group(0)!;
      if (token.isEmpty) continue;
      final unit = token[token.length - 1];
      if (!evidenceUnits.contains(unit)) {
        // A dosage unit the evidence never uses (for example the stripped
        // clinical 钱 column or modern 克) is an unsupported addition.
        if (unit == '钱' || unit == '克') {
          return _formulaGateFailure(
            'quantity',
            _unsupportedClaimCode,
            'unsupported_unit',
          );
        }
        continue;
      }
      if (!evidenceClean.contains(token)) {
        return _formulaGateFailure(
          'quantity',
          _unsupportedClaimCode,
          'fabricated_quantity',
        );
      }
    }
    return null;
  }

  /// Aggregate unit statements that the per-token quantity check cannot see.
  ///
  /// Real r24-int3 device output for 小柴胡汤 ended with
  /// "柴胡、黄芩、人参、半夏、生姜、炙甘草的用量均以“两”为单位" while the
  /// entry's original component units are mixed (柴胡半斤、半夏半升、大枣十二枚…).
  /// The token gate only validates numeral+unit tokens, so a unit-only
  /// generalization passed although 半夏 is 半升. This gate binds the claimed
  /// unit (or a shared "各/均 + 数量" claim) back to the named components'
  /// original entry doses and fails closed on any contradiction.
  static final RegExp _uniformUnitClaimPattern = RegExp(
    r'''(?:均|都|全|全部|一律|统一|皆|悉|俱|诸药|各药|全方|所有药|全部药)\s*(?:以|用|按|为|作|是)\s*[「『“"'‘]?\s*(两|枚|个|升|合|斤|钱|克|铢|分|斗|片|只|具|株)\s*[」』”"'’]?\s*(?:(?:为|作|计)\s*)?(?:单位|计量|计)''',
  );

  static final RegExp _aggregateQuantityClaimPattern = RegExp(
    r'(?:各|均|都|皆|俱|悉)\s*(?:为|用|作|是|以)?\s*'
    r'([0-9０-９一二三四五六七八九十百千半]+(?:两|枚|个|升|合|钱|铢|斤|克|片|只|具|株|斗))',
  );

  static String _maskClassicQuoteText(
    String answerText,
    List<String> classicQuotes,
  ) {
    var text = answerText;
    for (final quote in classicQuotes) {
      final trimmed = quote.trim();
      if (trimmed.isEmpty) continue;
      final variants = <String>{
        trimmed,
        trimmed.replaceAll(RegExp(r'''[「」『』“”"'‘’]'''), ''),
      };
      for (final variant in variants) {
        if (variant.isEmpty) continue;
        text = text.replaceAll(variant, ' ');
      }
    }
    return text;
  }

  static int _lastQuantityClauseBoundary(String text, int end) {
    for (var i = end - 1; i >= 0; i--) {
      final ch = text[i];
      if (ch == '，' ||
          ch == ',' ||
          ch == '：' ||
          ch == ':' ||
          ch == '；' ||
          ch == ';' ||
          ch == '。' ||
          ch == '！' ||
          ch == '？') {
        return i + 1;
      }
    }
    return 0;
  }

  static List<FormulaInterpretationComponent> _componentsNamedIn(
    String text,
    List<FormulaInterpretationComponent> components,
  ) {
    final cleaned = _stripForFormulaMatch(text);
    return components
        .where((component) {
          final name = _stripForFormulaMatch(component.name);
          return name.isNotEmpty && cleaned.contains(name);
        })
        .toList(growable: false);
  }

  static Set<String> _evidenceDosageUnits(
    List<FormulaInterpretationComponent> components,
  ) {
    final units = <String>{};
    for (final component in components) {
      final dosage = component.dosage.trim();
      if (dosage.isEmpty ||
          dosage.contains('MISSING') ||
          dosage.contains('UNKNOWN')) {
        continue;
      }
      for (final match in _quantityTokenPattern.allMatches(
        _stripForFormulaMatch(dosage),
      )) {
        final token = match.group(0)!;
        if (token.isNotEmpty) units.add(token[token.length - 1]);
      }
    }
    return units;
  }

  static bool _dosageMissing(String dosage) {
    final trimmed = dosage.trim();
    return trimmed.isEmpty ||
        trimmed.contains('MISSING') ||
        trimmed.contains('UNKNOWN');
  }

  static int _firstRestMarkerIndex(String text) {
    var best = -1;
    for (final marker in const ['其余', '其他', '余药', '余下', '剩余', '剩下']) {
      final index = text.indexOf(marker);
      if (index >= 0 && (best < 0 || index < best)) best = index;
    }
    return best;
  }

  /// Components explicitly excluded by "除…外" or listed before "其余/其他…".
  static List<FormulaInterpretationComponent> _excludedComponentsIn(
    String sentence,
    List<FormulaInterpretationComponent> components,
  ) {
    final excludedNames = <String>{};
    for (final match in RegExp(r'除([^，。；]*)外').allMatches(sentence)) {
      for (final component in _componentsNamedIn(match.group(1)!, components)) {
        excludedNames.add(_stripForFormulaMatch(component.name));
      }
    }
    final restIndex = _firstRestMarkerIndex(sentence);
    if (restIndex > 0) {
      for (final component in _componentsNamedIn(
        sentence.substring(0, restIndex),
        components,
      )) {
        excludedNames.add(_stripForFormulaMatch(component.name));
      }
    }
    return components
        .where(
          (component) =>
              excludedNames.contains(_stripForFormulaMatch(component.name)),
        )
        .toList(growable: false);
  }

  /// Components that a unit/quantity claim actually refers to.
  ///
  /// A rest/complement clause ("除半夏半升、大枣十二枚外，其余各药均以两为
  /// 单位" or "半夏半升、大枣十二枚，其余药物均以两为单位") excludes the named
  /// herbs before the marker; those excluded herbs must not be bound to the
  /// claimed unit. When the claim names no included herb, the caller checks the
  /// remaining (non-excluded) components as a whole.
  static List<FormulaInterpretationComponent> _claimTargetComponents({
    required String sentence,
    required String subject,
    required List<FormulaInterpretationComponent> components,
    required List<FormulaInterpretationComponent> excluded,
  }) {
    final excludedNames = excluded
        .map((component) => _stripForFormulaMatch(component.name))
        .toSet();
    final restIndex = _firstRestMarkerIndex(subject);
    final targetText = restIndex >= 0 ? subject.substring(restIndex) : subject;
    final inTarget = _componentsNamedIn(targetText, components)
        .where(
          (component) =>
              !excludedNames.contains(_stripForFormulaMatch(component.name)),
        )
        .toList(growable: false);
    if (inTarget.isNotEmpty || excluded.isNotEmpty || restIndex >= 0) {
      return inTarget;
    }
    // Plain claim without an exclusion marker: resolve names from the whole
    // sentence when the clause itself does not repeat them.
    return _componentsNamedIn(sentence, components);
  }

  static String? _formulaDoseUnitClaimFailure({
    required FormulaInterpretationEvidence evidence,
    required String answerText,
  }) {
    final components = evidence.components;
    if (components.isEmpty) return null;
    final masked = _maskClassicQuoteText(answerText, evidence.classicQuotes);
    final otherFormulaNames = FormulaRepository.getAll()
        .map((formula) => formula.name.trim())
        .where(
          (name) =>
              name.length >= 3 &&
              name != evidence.formulaName &&
              !evidence.aliases.contains(name),
        )
        .toList(growable: false)
      ..sort((a, b) => b.length.compareTo(a.length));
    final sentences = masked.split(RegExp(r'[。！？；;\n]'));
    for (final sentence in sentences) {
      final trimmed = sentence.trim();
      if (trimmed.isEmpty) continue;
      // Related formulas carry their own component doses; do not bind their
      // statements to the current entry's doses.
      if (otherFormulaNames.any(trimmed.contains)) continue;
      // Classic-quote fragments may carry historical doses that differ from
      // the entry field; quote coverage validates them separately.
      if (trimmed.contains('「') || trimmed.contains('」')) continue;
      final excluded = _excludedComponentsIn(trimmed, components);
      final excludedNames = excluded
          .map((component) => _stripForFormulaMatch(component.name))
          .toSet();
      final effectiveComponents = components
          .where(
            (component) =>
                !excludedNames.contains(_stripForFormulaMatch(component.name)),
          )
          .toList(growable: false);
      final unitClaim = _uniformUnitClaimPattern.firstMatch(trimmed);
      if (unitClaim != null) {
        final unit = unitClaim.group(1)!;
        final subject = trimmed.substring(0, unitClaim.start);
        final included = _claimTargetComponents(
          sentence: trimmed,
          subject: subject,
          components: components,
          excluded: excluded,
        );
        final targets = included.isNotEmpty
            ? included
            : effectiveComponents;
        if (targets.isNotEmpty) {
          for (final component in targets) {
            if (_dosageMissing(component.dosage)) continue;
            if (!_stripForFormulaMatch(component.dosage).contains(unit)) {
              return _formulaGateFailure(
                'quantity',
                _unsupportedClaimCode,
                'unsupported_unit_claim',
              );
            }
          }
        } else {
          final units = _evidenceDosageUnits(components);
          if (units.length > 1 ||
              (units.isNotEmpty && !units.contains(unit))) {
            return _formulaGateFailure(
              'quantity',
              _unsupportedClaimCode,
              'unsupported_unit_claim',
            );
          }
        }
      }
      for (final claim in _aggregateQuantityClaimPattern.allMatches(trimmed)) {
        final token = claim.group(1)!;
        final clauseStart = _lastQuantityClauseBoundary(trimmed, claim.start);
        final subject = trimmed.substring(clauseStart, claim.start);
        final included = _claimTargetComponents(
          sentence: trimmed,
          subject: subject,
          components: components,
          excluded: excluded,
        );
        if (included.length < 2) {
          // A complement claim ("其余各药各三两") still applies to the
          // remaining components even when none of them are re-named.
          if (excluded.isEmpty &&
              _firstRestMarkerIndex(subject) < 0) {
            continue;
          }
          for (final component in effectiveComponents) {
            if (_dosageMissing(component.dosage)) continue;
            final dosageClean = _stripForFormulaMatch(component.dosage);
            if (dosageClean != token && !dosageClean.contains(token)) {
              return _formulaGateFailure(
                'quantity',
                _unsupportedClaimCode,
                'unsupported_quantity_claim',
              );
            }
          }
          continue;
        }
        for (final component in included) {
          if (_dosageMissing(component.dosage)) continue;
          final dosageClean = _stripForFormulaMatch(component.dosage);
          if (dosageClean != token && !dosageClean.contains(token)) {
            return _formulaGateFailure(
              'quantity',
              _unsupportedClaimCode,
              'unsupported_quantity_claim',
            );
          }
        }
      }
    }
    return null;
  }

  static String? _formulaUnsupportedFormulaNameFailure({
    required FormulaInterpretationEvidence evidence,
    required String answerClean,
    required String evidenceClean,
  }) {
    for (final formula in FormulaRepository.getAll()) {
      final name = formula.name.trim();
      if (name.length < 3) continue;
      if (name == evidence.formulaName || evidence.aliases.contains(name)) {
        continue;
      }
      if (!answerClean.contains(name)) continue;
      if (evidenceClean.contains(name)) continue;
      return _formulaGateFailure(
        'formula_name',
        _unsupportedClaimCode,
        'unsupported_formula_name',
      );
    }
    return null;
  }

  static bool _hasUncertaintyMarker(String text) {
    final upper = text.toUpperCase();
    return _uncertaintyMarkers.any(upper.contains);
  }

  static String? _formulaRelatedFollowUpFailure({
    required FormulaInterpretationEvidence evidence,
    required List<FormulaRelatedReference> related,
    required String answerText,
    required String answerClean,
    required String userText,
  }) {
    if (_requiresWholeFormulaInterpretation(userText)) return null;
    final otherFormulaNamed = FormulaRepository.getAll().any((formula) {
      final name = formula.name.trim();
      return name.length >= 3 &&
          name != evidence.formulaName &&
          !evidence.aliases.contains(name) &&
          userText.contains(name);
    });
    final asksModification = _modificationQuestionMarkers.any(
      userText.contains,
    );
    final asksDifference =
        _explicitDifferentialQuestionMarkers.any(userText.contains) ||
        (_differentialQuestionMarkers.any(userText.contains) &&
            otherFormulaNamed);
    if (!asksDifference && !asksModification) return null;

    if (related.isEmpty) {
      return _hasUncertaintyMarker(answerText)
          ? null
          : _formulaGateFailure(
              'related_followup',
              _incompleteFormulaCode,
              'related_empty_missing_disclosure',
            );
    }

    final mentionedRelated = related.any(
      (reference) => answerClean.contains(
        _stripForFormulaMatch(reference.formula.name),
      ),
    );
    if (asksModification) {
      if (mentionedRelated) return null;
      if (related.any((reference) => reference.isModification)) {
        return _formulaGateFailure(
          'related_followup',
          _incompleteFormulaCode,
          'modification_not_mentioned',
        );
      }
      return _hasUncertaintyMarker(answerText)
          ? null
          : _formulaGateFailure(
              'related_followup',
              _incompleteFormulaCode,
              'modification_missing_disclosure',
            );
    }
    if (mentionedRelated) return null;
    // The user asked to compare against a formula that the App did not attach:
    // an explicit unknown boundary is acceptable; silently using generic
    // wording or inventing the comparison is not.
    final suppliedNames = <String>{
      evidence.formulaName,
      ...evidence.aliases,
      ...related.map((reference) => reference.formula.name),
    };
    final namesUnsuppliedFormula = FormulaRepository.getAll().any((formula) {
      final name = formula.name.trim();
      return name.length >= 3 &&
          !suppliedNames.contains(name) &&
          userText.contains(name);
    });
    if (namesUnsuppliedFormula && _hasUncertaintyMarker(answerText)) {
      return null;
    }
    return _formulaGateFailure(
      'related_followup',
      _incompleteFormulaCode,
      namesUnsuppliedFormula
          ? 'differential_unsupplied_formula_missing_disclosure'
          : 'differential_not_mentioned',
    );
  }

  static String? _formulaCoverageFailure({
    required FormulaInterpretationEvidence evidence,
    required String answerClean,
    required String answerText,
    required String primaryClean,
    required String nonQuotePrimaryClean,
  }) {
    final nameForms = [
      evidence.formulaName,
      ...evidence.aliases,
    ].map(_stripForFormulaMatch).where((value) => value.isNotEmpty);
    if (nameForms.isNotEmpty && !nameForms.any(answerClean.contains)) {
      return _formulaGateFailure(
        'coverage',
        _incompleteFormulaCode,
        'coverage_missing:formula_name',
      );
    }

    final indicationClean = _stripForFormulaMatch(evidence.indication);
    if (indicationClean.length >= 2) {
      final indicationTokens = _formulaTrigrams(indicationClean);
      if (indicationTokens.isNotEmpty &&
          !indicationTokens.any(answerClean.contains)) {
        return _formulaGateFailure(
          'coverage',
          _incompleteFormulaCode,
          'coverage_missing:indication',
        );
      }
    }

    final components = evidence.components;
    if (components.isNotEmpty) {
      final missingNames = components.where(
        (component) =>
            !answerClean.contains(_stripForFormulaMatch(component.name)),
      );
      if (missingNames.isNotEmpty) {
        return _formulaGateFailure(
          'coverage',
          _incompleteFormulaCode,
          'coverage_missing:component_name',
        );
      }
      final requiredRoles = components.length <= 8 ? components.length : 4;
      var coveredRoles = 0;
      for (final component in components) {
        if (_componentRoleCovered(component.role, answerClean)) {
          coveredRoles++;
        }
      }
      if (coveredRoles < requiredRoles) {
        return _formulaGateFailure(
          'coverage',
          _incompleteFormulaCode,
          'coverage_missing:component_role',
        );
      }
    }

    final dosages = <String>{};
    final dosageCounts = <String, int>{};
    final dosageOrder = <String>[];
    for (final component in components) {
      final dosage = component.dosage.trim();
      if (dosage.isEmpty ||
          dosage.contains('MISSING') ||
          dosage.contains('UNKNOWN') ||
          _isProcessingNoteOnly(dosage)) {
        continue;
      }
      final cleaned = _stripForFormulaMatch(dosage);
      if (cleaned.isEmpty) continue;
      dosages.add(cleaned);
      dosageCounts[cleaned] = (dosageCounts[cleaned] ?? 0) + 1;
      if (!dosageOrder.contains(cleaned)) dosageOrder.add(cleaned);
    }
    if (dosages.isNotEmpty) {
      // Small formulas must present every distinct original dose (Guizhi Tang
      // has three); larger formulas need the two decisive doses so the 400-char
      // answer allowance stays reachable.
      final requiredDosages = components.length <= 5
          ? dosages.length.clamp(1, 3)
          : ((dosages.length + 1) ~/ 2).clamp(1, 2);
      final coveredDosages = dosages.where(answerClean.contains).length;
      if (coveredDosages < requiredDosages) {
        return _formulaGateFailure(
          'coverage',
          _incompleteFormulaCode,
          'coverage_missing:dosage',
        );
      }
      // A dose shared by multiple components carries the formula's relative
      // dosage structure; omitting it drops the ratio meaning.
      String? sharedDosage;
      for (final dosage in dosageOrder) {
        if ((dosageCounts[dosage] ?? 0) >= 2) {
          sharedDosage = dosage;
          break;
        }
      }
      if (sharedDosage != null && !answerClean.contains(sharedDosage)) {
        return _formulaGateFailure(
          'coverage',
          _incompleteFormulaCode,
          'coverage_missing:shared_dosage',
        );
      }
    }

    final preparationClean = _stripForFormulaMatch(evidence.preparation);
    if (preparationClean.length >= 2) {
      final required = _distinctiveFormulaTrigrams(
        preparationClean,
        primaryClean,
      );
      if (required.isNotEmpty) {
        final matched = required.where(answerClean.contains).length;
        final requiredMatches = required.length >= 2 ? 2 : 1;
        if (matched < requiredMatches) {
          return _formulaGateFailure(
            'coverage',
            _incompleteFormulaCode,
            'coverage_missing:preparation',
          );
        }
      }
    } else if (!_missingEvidenceMarkers.any(answerText.contains)) {
      return _formulaGateFailure(
        'coverage',
        _incompleteFormulaCode,
        'coverage_missing:preparation',
      );
    }

    final contraindicationClean = _stripForFormulaMatch(
      evidence.contraindication,
    );
    if (contraindicationClean.length >= 2) {
      final required = _distinctiveFormulaTrigrams(
        contraindicationClean,
        primaryClean,
      );
      if (required.isNotEmpty && !required.any(answerClean.contains)) {
        return _formulaGateFailure(
          'coverage',
          _incompleteFormulaCode,
          'coverage_missing:contraindication',
        );
      }
    } else if (!_missingEvidenceMarkers.any(answerText.contains)) {
      return _formulaGateFailure(
        'coverage',
        _incompleteFormulaCode,
        'coverage_missing:contraindication',
      );
    }

    final quotesClean = _stripForFormulaMatch(evidence.classicQuotes.join('。'));
    if (quotesClean.length >= 2) {
      // Quote distinctiveness is measured against the entry fields only: the
      // quote itself is part of primaryClean, which would otherwise hide every
      // trigram. Requiring three distinctive trigrams plus a classic marker
      // prevents a bare "桂枝汤主之" from counting as quoting the clause.
      final quoteTokens = _distinctiveFormulaTrigrams(
        quotesClean,
        nonQuotePrimaryClean,
      );
      final hasClassicAttribution = _classicAttributionMarkers.any(
        (marker) => answerClean.contains(_stripForFormulaMatch(marker)),
      );
      final matched = quoteTokens.where(answerClean.contains).length;
      final requiredMatches = quoteTokens.length >= 3 ? 3 : quoteTokens.length;
      if (matched < requiredMatches) {
        return _formulaGateFailure(
          'coverage',
          _incompleteFormulaCode,
          'coverage_missing:classic_quote',
        );
      }
      if (!hasClassicAttribution) {
        return _formulaGateFailure(
          'coverage',
          _incompleteFormulaCode,
          'coverage_missing:classic_attribution',
        );
      }
    }
    return null;
  }

  /// Depth is distinct from field coverage: the answer must explain how the
  /// supplied drugs relate, what the original dose ratio means, and explicitly
  /// acknowledge aspects the evidence does not supply. Only applies when the
  /// evidence has the corresponding structure (multi-drug formulas, real
  /// doses, missing core fields).
  ///
  /// r19 device replies showed two false rejections for a complete answer:
  ///  - the compatibility wording named each drug in its own comma clause
  ///    ("配伍逻辑上，桂枝发汗解表，芍药敛阴和营，生姜温胃散寒，三者协同")
  ///    so a single-clause two-name requirement missed it; evaluate the whole
  ///    answer instead (a bare role/dose list still has no relation marker);
  ///  - evidence already carries indication, doses, preparation,
  ///    contraindication and the classic clause, so the model was not required
  ///    to invent an "UNKNOWN" sentence for optional 加减/现代剂量. Require an
  ///    explicit uncertainty marker only when the evidence itself has a gap.
  static String? _formulaDepthFailure({
    required FormulaInterpretationEvidence evidence,
    required String answerText,
    required List<String> unknowns,
  }) {
    final components = evidence.components;
    if (components.length >= 2) {
      final componentNames = components
          .map((component) => _stripForFormulaMatch(component.name))
          .where((name) => name.isNotEmpty)
          .toSet()
          .toList(growable: false);
      final answerClean = _stripForFormulaMatch(answerText);
      final namedComponents = componentNames
          .where((name) => answerClean.contains(name))
          .length;
      final hasRelationship = namedComponents >= 2 &&
          _relationMarkers.any(
            (marker) => answerClean.contains(_stripForFormulaMatch(marker)),
          );
      if (!hasRelationship) {
        return _formulaGateFailure(
          'depth',
          _shallowFormulaCode,
          'relationship_missing',
        );
      }

      final componentDosages = components
          .map((component) => component.dosage.trim())
          .where(
            (dosage) =>
                dosage.isNotEmpty &&
                !dosage.contains('MISSING') &&
                !dosage.contains('UNKNOWN') &&
                !_isProcessingNoteOnly(dosage),
          )
          .map(_stripForFormulaMatch)
          .where((dosage) => dosage.isNotEmpty)
          .toSet();
      if (componentDosages.length >= 2) {
        // The ratio wording may legitimately sit in a neighbouring clause from
        // the doses it explains ("桂枝、芍药、生姜各三两" or "配伍上等量相
        // 配"), so check the answer body rather than one punctuation-bounded
        // sentence.
        final hasRatioMeaning = _ratioMarkers.any(
          (marker) => answerClean.contains(_stripForFormulaMatch(marker)),
        );
        if (!hasRatioMeaning) {
          return _formulaGateFailure(
            'depth',
            _shallowFormulaCode,
            'ratio_missing',
          );
        }
      }
    }

    if (_evidenceHasMissingCoreFields(evidence)) {
      final uncertaintyText = '$answerText\n${unknowns.join('；')}'.toUpperCase();
      if (!_uncertaintyMarkers.any(uncertaintyText.contains)) {
        return _formulaGateFailure(
          'depth',
          _shallowFormulaCode,
          'uncertainty_missing',
        );
      }
    }
    if (evidence.classicQuotes.isEmpty &&
        !_missingClassicDisclosurePattern.hasMatch(answerText)) {
      // The entry has no attached classic clause: the answer must explicitly
      // disclose 古籍原文：MISSING/UNKNOWN instead of silently omitting it.
      return _formulaGateFailure(
        'depth',
        _shallowFormulaCode,
        'classic_missing_disclosure',
      );
    }
    if (_classicSourceUnknown(evidence)) {
      final disclosure = '$answerText\n${unknowns.join('；')}';
      if (!_classicSourceUnknownDisclosurePattern.hasMatch(disclosure)) {
        // The clause exists but its source book cannot be confirmed; the
        // answer must keep that uncertainty visible as UNKNOWN.
        return _formulaGateFailure(
          'depth',
          _shallowFormulaCode,
          'classic_source_unknown_disclosure',
        );
      }
    }
    return null;
  }

  /// True when the entry omits a core field the user asked about, so the answer
  /// must say UNKNOWN/MISSING instead of silently skipping it. Evidence that
  /// already supplies every core field does not force an artificial UNKNOWN for
  /// optional aspects (for example 加减 or modern dose conversion).
  static bool _evidenceHasMissingCoreFields(
    FormulaInterpretationEvidence evidence,
  ) {
    if (evidence.indication.trim().isEmpty ||
        evidence.contraindication.trim().isEmpty ||
        evidence.preparation.trim().isEmpty ||
        evidence.classicQuotes.isEmpty) {
      return true;
    }
    for (final component in evidence.components) {
      final dosage = component.dosage.trim();
      if (dosage.isEmpty ||
          dosage.contains('MISSING') ||
          dosage.contains('UNKNOWN') ||
          _isProcessingNoteOnly(dosage)) {
        return true;
      }
    }
    return false;
  }

  static ReasoningKnowledgeAnswerResult _failure(String code) =>
      ReasoningKnowledgeAnswerResult(
        decodeResult: ReasoningResponseDecodeResult(
          status: ReasoningResponseStatus.unknown,
          diagnostics: [code],
        ),
      );
}
