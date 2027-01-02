/// Strict, immutable response contract for the local E4B reasoning layer.
///
/// This DTO is deliberately separate from Native Conversation and from the
/// deterministic business-execution pipeline. Decoding a proposal never
/// executes it; the registered capability gate remains authoritative.
enum ReasoningResponseKind {
  answer,
  clarification,
  actionProposal,
  refusal,
  insufficientEvidence,
}

enum ReasoningResponseStatus {
  completed,
  empty,
  parseFailed,
  insufficientEvidence,
  unknown,
}

class BusinessActionProposal {
  BusinessActionProposal({
    required this.proposalId,
    required this.capabilityId,
    required Map<String, String> arguments,
  }) : arguments = Map.unmodifiable(arguments);

  final String proposalId;
  final String capabilityId;
  final Map<String, String> arguments;
}

/// A model response after structural and request-local reference validation.
///
/// [referencedEvidenceIds] must refer only to evidence actually supplied to
/// the current reasoning request. Source truth and local source resolution are
/// still owned by the data layer and are not established by this response.
class ReasoningAttachmentResult {
  ReasoningAttachmentResult({
    required this.attachmentType,
    List<String> observations = const [],
    this.transcriptDraft,
  }) : observations = List.unmodifiable(observations);

  final String attachmentType;
  /// Directly observable image details; not a diagnosis or inferred pattern.
  final List<String> observations;
  /// Audio transcription is always a draft and must not be promoted to user fact.
  final String? transcriptDraft;
}

class ReasoningResponse {
  ReasoningResponse({
    required this.requestId,
    required this.responseKind,
    required this.status,
    required List<String> segments,
    required List<String> referencedEvidenceIds,
    required List<String> unknowns,
    required List<String> conflicts,
    required List<String> omittedEvidenceIds,
    this.actionProposal,
    this.attachmentResult,
  })  : segments = List.unmodifiable(segments),
        referencedEvidenceIds = List.unmodifiable(referencedEvidenceIds),
        unknowns = List.unmodifiable(unknowns),
        conflicts = List.unmodifiable(conflicts),
        omittedEvidenceIds = List.unmodifiable(omittedEvidenceIds);

  final String requestId;
  final ReasoningResponseKind responseKind;
  final ReasoningResponseStatus status;
  final List<String> segments;
  final List<String> referencedEvidenceIds;
  final List<String> unknowns;
  final List<String> conflicts;
  final List<String> omittedEvidenceIds;
  final BusinessActionProposal? actionProposal;
  final ReasoningAttachmentResult? attachmentResult;
}

/// Result of decoding an untrusted model payload.
///
/// EMPTY / PARSE_FAILED / UNKNOWN are produced by application code, never
/// accepted as model-declared success states.
class ReasoningResponseDecodeResult {
  ReasoningResponseDecodeResult({
    required this.status,
    required List<String> diagnostics,
    this.response,
  }) : diagnostics = List.unmodifiable(diagnostics);

  final ReasoningResponseStatus status;
  final ReasoningResponse? response;
  final List<String> diagnostics;

  bool get isUsable =>
      response != null &&
      (status == ReasoningResponseStatus.completed ||
          status == ReasoningResponseStatus.insufficientEvidence);
}

/// Native-reported generation boundary for one structured reply.
///
/// LiteRT-LM 0.20.1 exposes no finish/stop reason, so [finishReason] stays
/// `UNKNOWN` unless a transport reports a real value. [decodeAtCap] is derived
/// from BenchmarkInfo token counts and is the only reliable signal that
/// generation stopped at the configured output cap. Fields stay null when the
/// transport did not report them; callers must never infer a missing value.
class ReasoningGenerationBoundary {
  const ReasoningGenerationBoundary({
    this.decodeTokens,
    this.maxOutputTokens,
    this.decodeAtCap,
    this.finishReason,
  });

  final int? decodeTokens;
  final int? maxOutputTokens;
  final bool? decodeAtCap;
  final String? finishReason;
}
