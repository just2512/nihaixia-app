import '../models/ai_model_config.dart';
import '../models/ai_provider_config.dart';
import '../models/ai_task_model_selection.dart';
import 'ai_task_model_resolver.dart';

/// Exact Cloud model/provider identity to which a production tokenizer is bound.
///
/// A tokenizer name alone is not sufficient: the same tokenizer label may be
/// configured for unrelated Providers, model revisions or protocol adapters.
class AiTokenizerModelBinding {
  const AiTokenizerModelBinding({
    required this.taskKind,
    required this.runtimeKind,
    required this.providerId,
    required this.providerBaseUrl,
    required this.providerProtocolAdapterId,
    required this.modelConfigId,
    required this.apiProtocolId,
    required this.modelIdentifier,
    required this.modelFingerprint,
    required this.tokenizerId,
    required this.tokenizerRevision,
  });

  final AiTaskKind taskKind;
  final AiRuntimeKind runtimeKind;
  final String providerId;
  final String providerBaseUrl;
  final String providerProtocolAdapterId;
  final String modelConfigId;
  final String apiProtocolId;
  final String modelIdentifier;
  final String modelFingerprint;
  final String tokenizerId;
  final String tokenizerRevision;

  factory AiTokenizerModelBinding.fromResolved(
    AiResolvedTaskModel resolved,
  ) {
    final model = resolved.modelConfig;
    final provider = resolved.provider;
    if (resolved.selectionMode != AiTaskModelSelectionMode.explicit ||
        model == null ||
        model.taskKind != resolved.requestedTaskKind ||
        model.runtimeKind != AiRuntimeKind.cloud ||
        !model.enabled ||
        provider == null ||
        !provider.enabled ||
        model.providerId != provider.providerId) {
      throw StateError('AI_TOKENIZER_MODEL_BINDING_SELECTION_INVALID');
    }

    return AiTokenizerModelBinding(
      taskKind: _requiredTaskValue(
        resolved.requestedTaskKind,
        'AI_TOKENIZER_MODEL_BINDING_TASK_UNKNOWN',
      ),
      runtimeKind: _requiredRuntimeValue(
        model.runtimeKind,
        'AI_TOKENIZER_MODEL_BINDING_RUNTIME_UNKNOWN',
      ),
      providerId: _requiredText(
        provider.providerId,
        'AI_TOKENIZER_MODEL_BINDING_PROVIDER_UNKNOWN',
      ),
      providerBaseUrl: _requiredText(
        provider.baseUrl,
        'AI_TOKENIZER_MODEL_BINDING_PROVIDER_URL_UNKNOWN',
      ),
      providerProtocolAdapterId: _requiredText(
        provider.protocolAdapterId,
        'AI_TOKENIZER_MODEL_BINDING_PROVIDER_ADAPTER_UNKNOWN',
      ),
      modelConfigId: _requiredText(
        model.modelConfigId,
        'AI_TOKENIZER_MODEL_BINDING_MODEL_CONFIG_UNKNOWN',
      ),
      apiProtocolId: _requiredText(
        model.apiProtocolId,
        'AI_TOKENIZER_MODEL_BINDING_API_PROTOCOL_UNKNOWN',
      ),
      modelIdentifier: _requiredText(
        model.modelIdentifier,
        'AI_TOKENIZER_MODEL_BINDING_MODEL_IDENTIFIER_UNKNOWN',
      ),
      modelFingerprint: _requiredKnownText(
        model.modelFingerprint,
        'AI_TOKENIZER_MODEL_BINDING_MODEL_FINGERPRINT_UNKNOWN',
      ),
      tokenizerId: _requiredKnownText(
        model.tokenizerId,
        'AI_TOKENIZER_MODEL_BINDING_TOKENIZER_ID_UNKNOWN',
      ),
      tokenizerRevision: _requiredKnownText(
        model.tokenizerRevision,
        'AI_TOKENIZER_MODEL_BINDING_TOKENIZER_REVISION_UNKNOWN',
      ),
    );
  }

  bool matchesResolved(AiResolvedTaskModel resolved) {
    try {
      return matchesBinding(AiTokenizerModelBinding.fromResolved(resolved));
    } on Object {
      return false;
    }
  }

  bool matchesBinding(AiTokenizerModelBinding other) =>
      taskKind == other.taskKind &&
      runtimeKind == other.runtimeKind &&
      providerId == other.providerId &&
      providerBaseUrl == other.providerBaseUrl &&
      providerProtocolAdapterId == other.providerProtocolAdapterId &&
      modelConfigId == other.modelConfigId &&
      apiProtocolId == other.apiProtocolId &&
      modelIdentifier == other.modelIdentifier &&
      modelFingerprint == other.modelFingerprint &&
      tokenizerId == other.tokenizerId &&
      tokenizerRevision == other.tokenizerRevision;
}

String _requiredText(String? value, String code) {
  if (value == null || value.trim().isEmpty || value != value.trim()) {
    throw StateError(code);
  }
  return value;
}

String _requiredKnownText(String? value, String code) {
  final result = _requiredText(value, code);
  if (result.toLowerCase() == 'unknown') throw StateError(code);
  return result;
}

AiTaskKind _requiredTaskValue(AiTaskKind value, String code) {
  if (!AiTaskKind.values.contains(value)) throw StateError(code);
  return value;
}

AiRuntimeKind _requiredRuntimeValue(AiRuntimeKind value, String code) {
  if (value != AiRuntimeKind.cloud) throw StateError(code);
  return value;
}
