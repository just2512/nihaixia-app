import '../models/ai_model_config.dart';

/// Provenance of a prompt-token count measured before a generative request.
enum AiTokenCountSource {
  /// A tokenizer whose ID and revision are pinned in the model config.
  tokenizer,

  /// An explicit provider preflight/counting endpoint for this exact model.
  providerPreflight,

  /// The selected local runtime's own token-count API.
  localRuntime,

  /// No trustworthy preflight token count is available.
  unknown,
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
/// The caller must supply a trustworthy prompt-token count and an explicitly
/// known protocol-overhead count. This class deliberately does not tokenize,
/// estimate from characters, truncate content, or mutate the request.
class AiTokenBudgetPolicy {
  const AiTokenBudgetPolicy();

  AiTokenBudgetDecision evaluate({
    required AiModelConfig model,
    required int? promptTokens,
    required AiTokenCountSource countSource,
    required int? protocolOverheadTokens,
  }) {
    if (!model.taskKind.isGenerative) {
      throw ArgumentError('AI_TOKEN_BUDGET_GENERATIVE_TASK_REQUIRED');
    }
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

    final sourceIsVerifiable = switch (countSource) {
      AiTokenCountSource.tokenizer =>
        model.tokenizerId != null &&
            model.tokenizerId!.trim().isNotEmpty &&
            model.tokenizerRevision != null &&
            model.tokenizerRevision!.trim().isNotEmpty,
      AiTokenCountSource.providerPreflight =>
        model.runtimeKind == AiRuntimeKind.cloud,
      AiTokenCountSource.localRuntime =>
        model.runtimeKind == AiRuntimeKind.local,
      AiTokenCountSource.unknown => false,
    };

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
}
