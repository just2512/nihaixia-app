import 'dart:async';
import 'dart:math';

import '../models/ai_evidence.dart';
import '../models/evidence_ranking_decision.dart';
import '../models/reasoning_request.dart';
import '../models/reasoning_response.dart';
import 'assistant_knowledge_context.dart';
import 'reasoning_knowledge_answer_adapter.dart';

/// Execution state is deliberately separate from UI/network exception labels.
enum AiTraceStatus {
  notStarted,
  succeeded,
  failed,
  unknown,
  notApplicable;

  String get wireValue => switch (this) {
        AiTraceStatus.notStarted => 'NOT_STARTED',
        AiTraceStatus.succeeded => 'SUCCEEDED',
        AiTraceStatus.failed => 'FAILED',
        AiTraceStatus.unknown => 'UNKNOWN',
        AiTraceStatus.notApplicable => 'NOT_APPLICABLE',
      };
}

enum AiTraceStage {
  input,
  dispatch,
  route,
  entityResolution,
  retrieval,
  contextAssembly,
  modelInput,
  modelOutput,
  nativeInference,
  toolExecution,
  argumentValidation,
  businessExecution,
  resultValidation,
  persistence,
  persistedState,
  presentation,
  finalRender;

  String get wireValue => name.replaceAllMapped(
        RegExp(r'[A-Z]'),
        (match) => '\u005f${match.group(0)!.toLowerCase()}',
      ).toUpperCase();
}

class AiTraceContext {
  const AiTraceContext._({
    required this.enabled,
    this.traceId,
    this.startedAt,
  });

  const AiTraceContext.disabled()
      : this._(enabled: false);

  const AiTraceContext.enabled({
    required String traceId,
    required DateTime startedAt,
  }) : this._(
          enabled: true,
          traceId: traceId,
          startedAt: startedAt,
        );

  final bool enabled;
  final String? traceId;
  final DateTime? startedAt;
}

/// One original retrieval candidate in its pre-ranking order.
class AiEvidenceCandidateTrace {
  const AiEvidenceCandidateTrace({
    required this.order,
    required this.evidenceId,
    required this.sourceId,
    this.chunkId,
    this.retrievalMethod,
  });

  final int order;
  final String evidenceId;
  final String sourceId;
  final String? chunkId;
  final String? retrievalMethod;
}

/// One App-owned evidenceId/sourceId pair in a fixed order.
class AiEvidenceReferenceTrace {
  const AiEvidenceReferenceTrace({
    required this.evidenceId,
    required this.sourceId,
  });

  final String evidenceId;
  final String sourceId;
}

class AiEvidenceRankingDecisionTrace {
  const AiEvidenceRankingDecisionTrace({
    required this.evidenceId,
    required this.disposition,
    required this.reasonCode,
    this.orderIndex,
  });

  final String evidenceId;
  final String disposition;
  final String reasonCode;
  final int? orderIndex;
}

class AiEvidenceRankingTrace {
  const AiEvidenceRankingTrace({
    required this.requestId,
    required this.strategyId,
    required this.strategyVersion,
    required this.status,
    required this.orderedEvidenceIds,
    required this.decisions,
    required this.diagnostics,
  });

  final String requestId;
  final String strategyId;
  final String strategyVersion;
  final String status;
  final List<String> orderedEvidenceIds;
  final List<AiEvidenceRankingDecisionTrace> decisions;
  final List<String> diagnostics;
}

class AiEvidenceBudgetTrace {
  const AiEvidenceBudgetTrace({
    required this.unit,
    required this.limit,
    required this.used,
    required this.applied,
    required this.omittedEvidenceIds,
    required this.truncatedEvidenceIds,
  });

  final String unit;
  final int? limit;
  final int? used;
  final bool applied;
  final List<String> omittedEvidenceIds;
  final List<String> truncatedEvidenceIds;
}

/// Resolution outcome for one sourceId emitted by the retrieval context.
class AiEvidenceSourceResolutionTrace {
  const AiEvidenceSourceResolutionTrace({
    required this.sourceId,
    required this.resolved,
    this.failureCode,
  });

  final String sourceId;
  final bool resolved;
  final String? failureCode;
}

/// Character counts of already-built context sections. Token statistics are
/// not available in Dart and are deliberately not fabricated here.
class AiEvidenceContextStatistics {
  const AiEvidenceContextStatistics({
    required this.guardedContextCharacters,
    required this.supplementalContextCharacters,
    required this.sessionStateContextCharacters,
  });

  final int guardedContextCharacters;
  final int supplementalContextCharacters;
  final int sessionStateContextCharacters;
}

/// Bounded, allowlisted evidence-chain metadata attached to one existing
/// [AiTraceEvent]. It carries only App-owned identifiers, codes, counts, order
/// indices and booleans: no user text, model output text, evidence excerpts,
/// prompts, attachments, local file paths/backlinks or similarity scores.
class AiEvidenceTrace {
  const AiEvidenceTrace({
    required this.phase,
    this.embeddingRequestId,
    this.embeddingBatchRequestId,
    this.embeddingStatus,
    this.embeddingDiagnostics = const <String>[],
    this.embeddingCandidateCount,
    this.candidates = const <AiEvidenceCandidateTrace>[],
    this.candidateCount,
    this.ranking,
    this.budget,
    this.budgetKeptEvidenceIds = const <String>[],
    this.contextRankedEvidence = const <AiEvidenceReferenceTrace>[],
    this.sourceResolution = const <AiEvidenceSourceResolutionTrace>[],
    this.reasoningRequestId,
    this.modelInputEvidence,
    this.knownEvidenceCount,
    this.contextStatistics,
    this.decodeStatus,
    this.responseKind,
    this.referencedEvidenceState,
    this.referencedEvidenceIds = const <String>[],
    this.failureCode,
    this.failureCategory,
    this.resolvedSourceIds,
    this.resolvedEvidenceIds,
  });

  /// Upper bounds applied by [toJson]. Exceeding either bound truncates the
  /// value and records the field name in `truncated_fields`; it is never a
  /// silent drop.
  static const int maxListItems = 64;
  static const int maxStringLength = 256;

  final String phase;
  final String? embeddingRequestId;
  final String? embeddingBatchRequestId;
  final String? embeddingStatus;
  final List<String> embeddingDiagnostics;
  final int? embeddingCandidateCount;
  final List<AiEvidenceCandidateTrace> candidates;
  final int? candidateCount;
  final AiEvidenceRankingTrace? ranking;
  final AiEvidenceBudgetTrace? budget;
  final List<String> budgetKeptEvidenceIds;
  final List<AiEvidenceReferenceTrace> contextRankedEvidence;
  final List<AiEvidenceSourceResolutionTrace> sourceResolution;
  final String? reasoningRequestId;
  final List<AiEvidenceReferenceTrace>? modelInputEvidence;
  final int? knownEvidenceCount;
  final AiEvidenceContextStatistics? contextStatistics;
  final String? decodeStatus;
  final String? responseKind;
  final String? referencedEvidenceState;
  final List<String> referencedEvidenceIds;
  final String? failureCode;
  final String? failureCategory;
  final List<String>? resolvedSourceIds;
  final List<String>? resolvedEvidenceIds;

  /// Retrieval-phase projection of already-computed retrieval/ranking objects.
  /// It performs no I/O, no re-tokenization and no evidence text copy.
  factory AiEvidenceTrace.retrieval({
    String? embeddingRequestId,
    CandidateEvidenceBatch? embeddingBatch,
    AssistantKnowledgeContextResult? result,
  }) {
    final rankedEvidenceSet = result?.rankedEvidenceSet;
    final ranking = rankedEvidenceSet == null
        ? null
        : AiEvidenceRankingTrace(
            requestId: rankedEvidenceSet.requestId,
            strategyId: rankedEvidenceSet.strategyId,
            strategyVersion: rankedEvidenceSet.strategyVersion,
            status: _rankingStatusWire(rankedEvidenceSet.status),
            orderedEvidenceIds: List<String>.unmodifiable(
              rankedEvidenceSet.orderedEvidenceIds,
            ),
            decisions: List<AiEvidenceRankingDecisionTrace>.unmodifiable([
              for (final decision in rankedEvidenceSet.decisions)
                AiEvidenceRankingDecisionTrace(
                  evidenceId: decision.evidenceId,
                  disposition:
                      decision.disposition == EvidenceDecisionDisposition.keep
                          ? 'KEEP'
                          : 'DROP',
                  reasonCode: decision.reasonCode,
                  orderIndex: decision.orderIndex,
                ),
            ]),
            diagnostics: List<String>.unmodifiable(rankedEvidenceSet.diagnostics),
          );
    final budget = rankedEvidenceSet == null
        ? null
        : AiEvidenceBudgetTrace(
            unit: _budgetUnitWire(rankedEvidenceSet.budget.unit),
            limit: rankedEvidenceSet.budget.limit,
            used: rankedEvidenceSet.budget.used,
            applied: rankedEvidenceSet.budget.applied,
            omittedEvidenceIds: List<String>.unmodifiable(
              rankedEvidenceSet.budget.omittedEvidenceIds,
            ),
            truncatedEvidenceIds: List<String>.unmodifiable(
              rankedEvidenceSet.budget.truncatedEvidenceIds,
            ),
          );
    final snapshot = result?.candidateSnapshot ??
        const <AssistantKnowledgeCandidateSnapshot>[];
    final rankedEvidence = result?.rankedEvidence ??
        const <AssistantKnowledgeEvidenceReference>[];
    final resolution = result?.sourceResolution ??
        const <AssistantKnowledgeSourceResolution>[];
    return AiEvidenceTrace(
      phase: 'retrieval',
      embeddingRequestId: embeddingRequestId,
      embeddingBatchRequestId: embeddingBatch?.requestId,
      embeddingStatus: embeddingBatch == null
          ? null
          : _embeddingStatusWire(embeddingBatch.status),
      embeddingDiagnostics: embeddingBatch == null
          ? const <String>[]
          : List<String>.unmodifiable(embeddingBatch.diagnostics),
      embeddingCandidateCount: embeddingBatch?.candidates.length,
      candidates: List<AiEvidenceCandidateTrace>.unmodifiable([
        for (var index = 0; index < snapshot.length; index++)
          AiEvidenceCandidateTrace(
            order: index,
            evidenceId: snapshot[index].evidenceId,
            sourceId: snapshot[index].sourceId,
            chunkId: snapshot[index].chunkId,
            retrievalMethod: snapshot[index].retrievalMethod,
          ),
      ]),
      candidateCount: result == null ? null : snapshot.length,
      ranking: ranking,
      budget: budget,
      budgetKeptEvidenceIds: List<String>.unmodifiable(
        result?.budgetKeptEvidenceIds ?? const <String>[],
      ),
      contextRankedEvidence: List<AiEvidenceReferenceTrace>.unmodifiable([
        for (final item in rankedEvidence)
          AiEvidenceReferenceTrace(
            evidenceId: item.evidenceId,
            sourceId: item.sourceId,
          ),
      ]),
      sourceResolution: List<AiEvidenceSourceResolutionTrace>.unmodifiable([
        for (final item in resolution)
          AiEvidenceSourceResolutionTrace(
            sourceId: item.sourceId,
            resolved: item.resolved,
            failureCode: item.failureCode,
          ),
      ]),
    );
  }

  /// Model-input projection of the exact request handed to the reasoning
  /// backend. [ReasoningRequest.rankedEvidence] is the allowlist the adapter
  /// validates model citations against.
  factory AiEvidenceTrace.modelInput({
    required String reasoningRequestId,
    required ReasoningRequest request,
    required AiEvidenceContextStatistics contextStatistics,
  }) =>
      AiEvidenceTrace(
        phase: 'model_input',
        reasoningRequestId: reasoningRequestId,
        modelInputEvidence: List<AiEvidenceReferenceTrace>.unmodifiable([
          for (final item in request.rankedEvidence)
            AiEvidenceReferenceTrace(
              evidenceId: item.evidenceId,
              sourceId: item.sourceId,
            ),
        ]),
        knownEvidenceCount: request.knownEvidenceIds.length,
        contextStatistics: contextStatistics,
      );

  /// Model-output projection of the structured parse observation. When no
  /// structured response was parsed the reference state is `UNKNOWN` and no
  /// referencedEvidenceIds list is emitted.
  factory AiEvidenceTrace.modelOutput({
    required String reasoningRequestId,
    required ReasoningKnowledgeAnswerResult result,
  }) {
    final response = result.decodeResult.response ?? result.observedResponse;
    final decodeStatus =
        result.observedDecodeStatus ?? result.decodeResult.status;
    if (response == null) {
      return AiEvidenceTrace(
        phase: 'model_output',
        reasoningRequestId: reasoningRequestId,
        decodeStatus: _decodeStatusWire(decodeStatus),
        referencedEvidenceState: 'UNKNOWN',
      );
    }
    final referenced = response.referencedEvidenceIds;
    return AiEvidenceTrace(
      phase: 'model_output',
      reasoningRequestId: reasoningRequestId,
      decodeStatus: _decodeStatusWire(decodeStatus),
      responseKind: _responseKindWire(response.responseKind),
      referencedEvidenceState:
          referenced.isEmpty ? 'OBSERVED_EMPTY' : 'OBSERVED',
      referencedEvidenceIds: List<String>.unmodifiable(referenced),
    );
  }

  /// Adapter-result projection: rejection code/category and the final
  /// resolved source/evidence IDs (empty when the reply was rejected).
  factory AiEvidenceTrace.adapterResult({
    required String reasoningRequestId,
    required ReasoningKnowledgeAnswerResult result,
  }) {
    final failureCode = result.failureCode;
    return AiEvidenceTrace(
      phase: 'adapter_result',
      reasoningRequestId: reasoningRequestId,
      failureCode: failureCode,
      failureCategory: failureCode == null
          ? null
          : _failureCategoryWire(
              ReasoningKnowledgeAnswerAdapter.failureCategory(failureCode),
            ),
      resolvedSourceIds: List<String>.unmodifiable(result.sourceIds),
      resolvedEvidenceIds:
          List<String>.unmodifiable(result.resolvedEvidenceIds),
    );
  }

  Map<String, Object?> toJson() {
    final truncatedFields = <String>[];
    void markTruncated(String field) {
      if (!truncatedFields.contains(field)) truncatedFields.add(field);
    }

    String? bound(String field, String? value) {
      if (value == null) return null;
      if (value.length <= maxStringLength) return value;
      markTruncated(field);
      return value.substring(0, maxStringLength);
    }

    List<String> boundStrings(String field, List<String> values) {
      final capped = values.length > maxListItems
          ? values.sublist(0, maxListItems)
          : values;
      if (values.length > maxListItems) markTruncated(field);
      return <String>[for (final value in capped) bound(field, value)!];
    }

    List<T> boundItems<T>(String field, List<T> values) {
      if (values.length <= maxListItems) return values;
      markTruncated(field);
      return values.sublist(0, maxListItems);
    }

    Map<String, Object?> referenceJson(String field, AiEvidenceReferenceTrace item) =>
        <String, Object?>{
          'evidence_id': bound('$field.evidence_id', item.evidenceId),
          'source_id': bound('$field.source_id', item.sourceId),
        };

    final json = <String, Object?>{'phase': bound('phase', phase)};

    void putString(String key, String? value) {
      final bounded = bound(key, value);
      if (bounded != null) json[key] = bounded;
    }

    putString('reasoning_request_id', reasoningRequestId);
    putString('embedding_request_id', embeddingRequestId);
    putString('embedding_batch_request_id', embeddingBatchRequestId);
    putString('embedding_status', embeddingStatus);
    if (embeddingDiagnostics.isNotEmpty) {
      json['embedding_diagnostics'] =
          boundStrings('embedding_diagnostics', embeddingDiagnostics);
    }
    if (embeddingCandidateCount != null) {
      json['embedding_candidate_count'] = embeddingCandidateCount;
    }
    if (candidateCount != null) json['candidate_count'] = candidateCount;
    if (candidates.isNotEmpty) {
      json['candidates'] = <Map<String, Object?>>[
        for (final candidate in boundItems('candidates', candidates))
          <String, Object?>{
            'order': candidate.order,
            'evidence_id': bound('candidates.evidence_id', candidate.evidenceId),
            'source_id': bound('candidates.source_id', candidate.sourceId),
            'chunk_id': bound('candidates.chunk_id', candidate.chunkId),
            'retrieval_method':
                bound('candidates.retrieval_method', candidate.retrievalMethod),
          },
      ];
    }
    if (ranking != null) {
      final value = ranking!;
      json['ranking'] = <String, Object?>{
        'request_id': bound('ranking.request_id', value.requestId),
        'strategy_id': bound('ranking.strategy_id', value.strategyId),
        'strategy_version': bound('ranking.strategy_version', value.strategyVersion),
        'status': bound('ranking.status', value.status),
        'ordered_evidence_ids':
            boundStrings('ranking.ordered_evidence_ids', value.orderedEvidenceIds),
        'decisions': <Map<String, Object?>>[
          for (final decision in boundItems('ranking.decisions', value.decisions))
            <String, Object?>{
              'evidence_id':
                  bound('ranking.decisions.evidence_id', decision.evidenceId),
              'disposition':
                  bound('ranking.decisions.disposition', decision.disposition),
              'reason_code':
                  bound('ranking.decisions.reason_code', decision.reasonCode),
              if (decision.orderIndex != null)
                'order_index': decision.orderIndex,
            },
        ],
        'diagnostics': boundStrings('ranking.diagnostics', value.diagnostics),
      };
    }
    if (budget != null) {
      final value = budget!;
      json['budget'] = <String, Object?>{
        'unit': bound('budget.unit', value.unit),
        'limit': value.limit,
        'used': value.used,
        'applied': value.applied,
        'omitted_evidence_ids':
            boundStrings('budget.omitted_evidence_ids', value.omittedEvidenceIds),
        'truncated_evidence_ids': boundStrings(
          'budget.truncated_evidence_ids',
          value.truncatedEvidenceIds,
        ),
      };
    }
    if (budgetKeptEvidenceIds.isNotEmpty) {
      json['budget_kept_evidence_ids'] =
          boundStrings('budget_kept_evidence_ids', budgetKeptEvidenceIds);
    }
    if (contextRankedEvidence.isNotEmpty) {
      json['context_ranked_evidence'] = <Map<String, Object?>>[
        for (final item in boundItems('context_ranked_evidence', contextRankedEvidence))
          referenceJson('context_ranked_evidence', item),
      ];
    }
    if (sourceResolution.isNotEmpty) {
      json['source_resolution'] = <Map<String, Object?>>[
        for (final item in boundItems('source_resolution', sourceResolution))
          <String, Object?>{
            'source_id': bound('source_resolution.source_id', item.sourceId),
            'resolved': item.resolved,
            if (item.failureCode != null)
              'failure_code':
                  bound('source_resolution.failure_code', item.failureCode),
          },
      ];
    }
    final modelInput = modelInputEvidence;
    if (modelInput != null) {
      final references = <Map<String, Object?>>[
        for (final item in boundItems('reasoning_ranked_evidence', modelInput))
          referenceJson('reasoning_ranked_evidence', item),
      ];
      json['reasoning_ranked_evidence'] = references;
      json['model_input_evidence_ids'] =
          <Object?>[for (final item in references) item['evidence_id']];
      json['model_input_evidence_count'] = modelInput.length;
    }
    if (knownEvidenceCount != null) {
      json['known_evidence_count'] = knownEvidenceCount;
    }
    if (contextStatistics != null) {
      final value = contextStatistics!;
      json['context_characters'] = <String, Object?>{
        'guarded': value.guardedContextCharacters,
        'supplemental': value.supplementalContextCharacters,
        'session_state': value.sessionStateContextCharacters,
      };
    }
    putString('decode_status', decodeStatus);
    putString('response_kind', responseKind);
    if (referencedEvidenceState != null) {
      final state = bound('referenced_evidence_state', referencedEvidenceState);
      json['referenced_evidence_state'] = state;
      if (state != 'UNKNOWN') {
        json['referenced_evidence_ids'] =
            boundStrings('referenced_evidence_ids', referencedEvidenceIds);
        json['referenced_evidence_count'] = referencedEvidenceIds.length;
      }
    }
    putString('failure_code', failureCode);
    putString('failure_category', failureCategory);
    if (resolvedSourceIds != null) {
      json['resolved_source_ids'] =
          boundStrings('resolved_source_ids', resolvedSourceIds!);
    }
    if (resolvedEvidenceIds != null) {
      json['resolved_evidence_ids'] =
          boundStrings('resolved_evidence_ids', resolvedEvidenceIds!);
    }
    if (truncatedFields.isNotEmpty) {
      json['truncated'] = true;
      json['truncated_fields'] = List<String>.unmodifiable(truncatedFields);
    }
    return json;
  }
}

String _embeddingStatusWire(CandidateEvidenceBatchStatus status) =>
    switch (status) {
      CandidateEvidenceBatchStatus.retrieved => 'RETRIEVED',
      CandidateEvidenceBatchStatus.missing => 'MISSING',
      CandidateEvidenceBatchStatus.failed => 'FAILED',
      CandidateEvidenceBatchStatus.unknown => 'UNKNOWN',
      CandidateEvidenceBatchStatus.partial => 'PARTIAL',
    };

String _rankingStatusWire(RankedEvidenceSetStatus status) => switch (status) {
      RankedEvidenceSetStatus.ranked => 'RANKED',
      RankedEvidenceSetStatus.noUsableEvidence => 'NO_USABLE_EVIDENCE',
      RankedEvidenceSetStatus.budgetTruncated => 'BUDGET_TRUNCATED',
      RankedEvidenceSetStatus.failed => 'FAILED',
    };

String _budgetUnitWire(EvidenceBudgetUnit unit) => switch (unit) {
      EvidenceBudgetUnit.characters => 'CHARACTERS',
      EvidenceBudgetUnit.tokens => 'TOKENS',
      EvidenceBudgetUnit.unknown => 'UNKNOWN',
    };

String _decodeStatusWire(ReasoningResponseStatus status) => switch (status) {
      ReasoningResponseStatus.completed => 'COMPLETED',
      ReasoningResponseStatus.empty => 'EMPTY',
      ReasoningResponseStatus.parseFailed => 'PARSE_FAILED',
      ReasoningResponseStatus.insufficientEvidence => 'INSUFFICIENT_EVIDENCE',
      ReasoningResponseStatus.unknown => 'UNKNOWN',
    };

String _responseKindWire(ReasoningResponseKind kind) => switch (kind) {
      ReasoningResponseKind.answer => 'ANSWER',
      ReasoningResponseKind.clarification => 'CLARIFICATION',
      ReasoningResponseKind.actionProposal => 'ACTION_PROPOSAL',
      ReasoningResponseKind.refusal => 'REFUSAL',
      ReasoningResponseKind.insufficientEvidence => 'INSUFFICIENT_EVIDENCE',
    };

String _failureCategoryWire(ReasoningFailureCategory category) =>
    switch (category) {
      ReasoningFailureCategory.jsonParse => 'JSON_PARSE',
      ReasoningFailureCategory.schema => 'SCHEMA',
      ReasoningFailureCategory.evidence => 'EVIDENCE',
      ReasoningFailureCategory.internalProtocolBinding =>
        'INTERNAL_PROTOCOL_BINDING',
    };

/// Allowlisted metadata only. This type intentionally has no user-text,
/// prompt, response, symptom, attachment, OCR/ASR, birth-data or identity field.
class AiTraceEvent {
  const AiTraceEvent({
    required this.traceId,
    required this.stage,
    required this.status,
    required this.occurredAt,
    this.durationMs,
    this.conversationId,
    this.messageId,
    this.route,
    this.mode,
    this.toolId,
    this.backend,
    this.modelVersion,
    this.sourceIds = const <String>[],
    this.errorCode,
    this.nativeErrorCode,
    this.nativeErrorMessage,
    this.evidenceTrace,
  });

  final String traceId;
  final AiTraceStage stage;
  final AiTraceStatus status;
  final DateTime occurredAt;
  final int? durationMs;
  final int? conversationId;
  final int? messageId;
  final String? route;
  final String? mode;
  final String? toolId;
  final String? backend;
  final String? modelVersion;
  final List<String> sourceIds;
  final String? errorCode;

  /// Original MethodChannel PlatformException metadata for a Native failure.
  /// The message is local-only, whitespace-normalized and capped when serialized.
  final String? nativeErrorCode;
  final String? nativeErrorMessage;

  /// Optional bounded, allowlisted evidence-chain metadata for this stage event.
  /// Additive to schema_version 1; absent for events that do not carry it.
  final AiEvidenceTrace? evidenceTrace;

  Map<String, Object?> toJson() {
    final nativeMessage = _boundedNativeErrorMessage(nativeErrorMessage);
    final evidenceTraceJson = evidenceTrace?.toJson();
    final json = <String, Object?>{
      'schema_version': 1,
      'trace_id': traceId,
      'stage': stage.wireValue,
      'status': status.wireValue,
      'occurred_at': occurredAt.toUtc().toIso8601String(),
      if (durationMs != null) 'duration_ms': durationMs,
      if (conversationId != null) 'conversation_id': conversationId,
      if (messageId != null) 'message_id': messageId,
      if (route != null) 'route': route,
      if (mode != null) 'mode': mode,
      if (toolId != null) 'tool_id': toolId,
      if (backend != null) 'backend': backend,
      if (modelVersion != null) 'model_version': modelVersion,
      if (sourceIds.isNotEmpty) 'source_ids': List<String>.unmodifiable(sourceIds),
      if (errorCode != null) 'error_code': errorCode,
      if (nativeErrorCode != null) 'native_error_code': nativeErrorCode,
      if (nativeMessage != null) 'native_error_message': nativeMessage,
    };
    if (evidenceTraceJson != null) json['evidence_trace'] = evidenceTraceJson;
    return json;
  }
}

String? _boundedNativeErrorMessage(String? message) {
  if (message == null) return null;
  final normalized = message
      .replaceAll(RegExp(r'[\u0000-\u001F\u007F]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (normalized.isEmpty) return null;
  const maxCharacters = 512;
  return normalized.length <= maxCharacters
      ? normalized
      : normalized.substring(0, maxCharacters);
}

typedef AiTraceEventWriter = Future<void> Function(AiTraceEvent event);
typedef AiTraceIdFactory = String Function();
typedef AiTraceClock = DateTime Function();

/// Default-off, best-effort metadata recorder. A missing writer or disabled
/// flag means no ID generation and no writes. Writer failures never propagate
/// into the AI business flow.
class AiTraceRecorder {
  AiTraceRecorder({
    bool enabled = false,
    AiTraceEventWriter? writer,
    AiTraceIdFactory? idFactory,
    AiTraceClock? clock,
  })  : _enabled = enabled && writer != null,
        _writer = writer,
        _idFactory = idFactory ?? _secureTraceId,
        _clock = clock ?? DateTime.now;

  bool _enabled;
  Future<void> _pendingWrites = Future<void>.value();

  bool get isEnabled => _enabled;

  /// Re-enables recording after a controlled data-clear operation.
  /// A recorder without a writer can never be enabled.
  void enable() {
    if (_writer != null) _enabled = true;
  }

  /// Stops accepting new events and waits for every already-enqueued write.
  Future<bool> disableAndFlush() async {
    final wasEnabled = _enabled;
    _enabled = false;
    await _pendingWrites;
    return wasEnabled;
  }
  final AiTraceEventWriter? _writer;
  final AiTraceIdFactory _idFactory;
  final AiTraceClock _clock;

  AiTraceContext start({
    required AiTraceStage stage,
    String? route,
    String? mode,
  }) {
    if (!_enabled) return AiTraceContext.disabled();
    try {
      final startedAt = _clock();
      final traceId = _idFactory();
      if (traceId.trim().isEmpty) return AiTraceContext.disabled();
      final context = AiTraceContext.enabled(
        traceId: traceId,
        startedAt: startedAt,
      );
      unawaited(_writeSafely(AiTraceEvent(
        traceId: traceId,
        stage: stage,
        status: AiTraceStatus.notStarted,
        occurredAt: startedAt,
        route: route,
        mode: mode,
      )));
      return context;
    } catch (_) {
      // Failure to create an audit identifier must not block the user request.
      return AiTraceContext.disabled();
    }
  }

  Future<void> record(
    AiTraceContext context, {
    required AiTraceStage stage,
    required AiTraceStatus status,
    int? durationMs,
    int? conversationId,
    int? messageId,
    String? route,
    String? mode,
    String? toolId,
    String? backend,
    String? modelVersion,
    List<String> sourceIds = const <String>[],
    String? errorCode,
    String? nativeErrorCode,
    String? nativeErrorMessage,
    AiEvidenceTrace? evidenceTrace,
  }) async {
    final traceId = context.traceId;
    if (!_enabled || !context.enabled || traceId == null || traceId.isEmpty) {
      return;
    }
    try {
      await _writeSafely(AiTraceEvent(
        traceId: traceId,
        stage: stage,
        status: status,
        occurredAt: _clock(),
        durationMs: durationMs == null ? null : (durationMs < 0 ? 0 : durationMs),
        conversationId: conversationId,
        messageId: messageId,
        route: route,
        mode: mode,
        toolId: toolId,
        backend: backend,
        modelVersion: modelVersion,
        sourceIds: List<String>.unmodifiable(sourceIds),
        errorCode: errorCode,
        nativeErrorCode: nativeErrorCode,
        nativeErrorMessage: _boundedNativeErrorMessage(nativeErrorMessage),
        evidenceTrace: evidenceTrace,
      ));
    } catch (_) {
      // Clock/metadata failures must not escape into the AI business flow.
    }
  }

  Future<void> _writeSafely(AiTraceEvent event) {
    final next = _pendingWrites.then((_) async {
      try {
        await _writer?.call(event);
      } catch (_) {
        // Observability is best-effort and must never block AI execution.
      }
    });
    _pendingWrites = next;
    return next;
  }

  static String _secureTraceId() {
    final random = Random.secure();
    return List<int>.generate(16, (_) => random.nextInt(256))
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
  }
}
