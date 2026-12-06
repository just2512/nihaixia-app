import '../models/ai_model_config.dart';

/// Source of a prompt-token count measured before a generative request.
enum AiTokenCountSource {
  /// An exact tokenizer pinned by ID and revision on the selected model.
  tokenizer,

  /// A provider preflight/count endpoint whose result is accepted as the
  /// selected model's input-token evidence by its protocol contract.
  providerPreflight,

  /// A provider-reported estimate without a documented upper-bound guarantee.
  ///
  /// Estimates must never be promoted to an accepted input-token count. The
  /// budget policy keeps this source UNKNOWN until a separate, validated
  /// conservative-bound contract exists.
  providerEstimate,

  /// The selected local model asset's runtime token-count API.
  localRuntime,

  /// No trustworthy preflight token count is available.
  unknown,
}

/// Evidence that binds a token count to one exact selected model.
///
/// Counts are not interchangeable across models, providers, tokenizers,
/// revisions or local assets. A caller must provide the identity fields that
/// correspond to [source]; mismatches make the policy return UNKNOWN.
class AiTokenCountEvidence {
  const AiTokenCountEvidence({
    required this.source,
    required this.modelConfigId,
    required this.modelIdentifier,
    required this.promptTokens,
    this.providerId,
    this.tokenizerId,
    this.tokenizerRevision,
    this.localAssetId,
    this.modelFingerprint,
  });

  final AiTokenCountSource source;
  final String modelConfigId;
  final String modelIdentifier;
  final int? promptTokens;
  final String? providerId;
  final String? tokenizerId;
  final String? tokenizerRevision;
  final String? localAssetId;
  final String? modelFingerprint;
}

enum AiTokenBudgetStatus {
  allowed,
  exceeded,
  unknown,
}

/// A deterministic preflight decision. It never counts text or estimates tokens.
class AiTokenBudgetDecision {
  const AiTokenBudgetDecision({
    required this.status,
    required this.countSource,
    required this.contextWindowTokens,
    required this.maxOutputTokens,
    required this.protocolOverheadTokens,
    required this.promptTokens,
    required this.availableInputTokens,
  });

  final AiTokenBudgetStatus status;
  final AiTokenCountSource countSource;
  final int? contextWindowTokens;
  final int? maxOutputTokens;
  final int? protocolOverheadTokens;
  final int? promptTokens;
  final int? availableInputTokens;

  bool get canDispatch => status == AiTokenBudgetStatus.allowed;

  String? get errorCode {
    switch (status) {
      case AiTokenBudgetStatus.allowed:
        return null;
      case AiTokenBudgetStatus.exceeded:
        return 'TOKEN_BUDGET_EXCEEDED';
      case AiTokenBudgetStatus.unknown:
        return 'TOKEN_BUDGET_UNKNOWN';
    }
  }
}

/// Applies the plan's fail-closed generation-token budget before dispatch.
///
/// The caller must supply token-count evidence bound to the exact selected
/// model and an explicitly known protocol-overhead count. This policy
/// deliberately does not tokenize, estimate from characters, truncate
/// content, mutate the request or issue network calls.
class AiTokenBudgetPolicy {
  const AiTokenBudgetPolicy();

  AiTokenBudgetDecision evaluate({
    required AiModelConfig model,
    required AiTokenCountEvidence? tokenEvidence,
    required int? protocolOverheadTokens,
  }) {
    if (!model.taskKind.isGenerative) {
      throw ArgumentError('AI_TOKEN_BUDGET_GENERATIVE_TASK_REQUIRED');
    }
    final promptTokens = tokenEvidence?.promptTokens;
    if (promptTokens != null && promptTokens < 0) {
      throw ArgumentError('AI_TOKEN_COUNT_INVALID');
    }
    if (protocolOverheadTokens != null && protocolOverheadTokens < 0) {
      throw ArgumentError('AI_TOKEN_PROTOCOL_OVERHEAD_INVALID');
    }

    final contextWindowTokens = model.contextWindowTokens;
    final maxOutputTokens = model.maxOutputTokens;
    final availableInputTokens =
        contextWindowTokens != null &&
                maxOutputTokens != null &&
                protocolOverheadTokens != null
            ? contextWindowTokens - maxOutputTokens - protocolOverheadTokens
            : null;

    final countSource = tokenEvidence?.source ?? AiTokenCountSource.unknown;
    final sourceIsVerifiable = tokenEvidence != null &&
        _evidenceMatchesModel(model: model, evidence: tokenEvidence);

    if (contextWindowTokens == null ||
        maxOutputTokens == null ||
        protocolOverheadTokens == null ||
        promptTokens == null ||
        countSource == AiTokenCountSource.unknown ||
        !sourceIsVerifiable) {
      return AiTokenBudgetDecision(
        status: AiTokenBudgetStatus.unknown,
        countSource: countSource,
        contextWindowTokens: contextWindowTokens,
        maxOutputTokens: maxOutputTokens,
        protocolOverheadTokens: protocolOverheadTokens,
        promptTokens: promptTokens,
        availableInputTokens: availableInputTokens,
      );
    }

    final status = availableInputTokens! < 0 ||
            promptTokens > availableInputTokens
        ? AiTokenBudgetStatus.exceeded
        : AiTokenBudgetStatus.allowed;

    return AiTokenBudgetDecision(
      status: status,
      countSource: countSource,
      contextWindowTokens: contextWindowTokens,
      maxOutputTokens: maxOutputTokens,
      protocolOverheadTokens: protocolOverheadTokens,
      promptTokens: promptTokens,
      availableInputTokens: availableInputTokens,
    );
  }

  bool _evidenceMatchesModel({
    required AiModelConfig model,
    required AiTokenCountEvidence evidence,
  }) {
    if (evidence.modelConfigId != model.modelConfigId ||
        evidence.modelIdentifier != model.modelIdentifier ||
        evidence.modelConfigId.trim().isEmpty ||
        evidence.modelIdentifier.trim().isEmpty) {
      return false;
    }

    switch (evidence.source) {
      case AiTokenCountSource.tokenizer:
        return model.tokenizerId != null &&
            model.tokenizerId!.trim().isNotEmpty &&
            model.tokenizerRevision != null &&
            model.tokenizerRevision!.trim().isNotEmpty &&
            evidence.tokenizerId == model.tokenizerId &&
            evidence.tokenizerRevision == model.tokenizerRevision;
      case AiTokenCountSource.providerPreflight:
        return model.runtimeKind == AiRuntimeKind.cloud &&
            model.providerId != null &&
            model.providerId!.trim().isNotEmpty &&
            evidence.providerId == model.providerId;
      case AiTokenCountSource.providerEstimate:
        return false;
      case AiTokenCountSource.localRuntime:
        return model.runtimeKind == AiRuntimeKind.local &&
            model.localAssetId != null &&
            model.localAssetId!.trim().isNotEmpty &&
            evidence.localAssetId == model.localAssetId &&
            (model.modelFingerprint == null ||
                evidence.modelFingerprint == model.modelFingerprint);
      case AiTokenCountSource.unknown:
        return false;
    }
  }
}
