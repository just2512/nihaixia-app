import '../models/ai_model_config.dart';
import '../services/ai_task_model_resolver.dart';
import 'ai_cl100k_base_tokenizer.dart';
import 'ai_cloud_reranker_request_builder.dart';
import 'ai_tokenizer_model_binding.dart';

/// A fail-closed error raised while binding exact cl100k to one selected model.
class AiCl100kRerankerTokenCounterException implements Exception {
  const AiCl100kRerankerTokenCounterException(this.code);

  final String code;

  @override
  String toString() => 'AiCl100kRerankerTokenCounterException($code)';
}

/// Production request-builder counter backed by the pinned exact cl100k BPE.
///
/// No tokenizer inference or fallback is performed. The selected Cloud
/// Reranker ModelConfig must explicitly declare the exact tokenizer ID/revision.
class AiCl100kRerankerTokenCounter implements AiRerankerTokenCounter {
  AiCl100kRerankerTokenCounter._({
    required this.modelBinding,
    required AiCl100kBaseTokenizer tokenizer,
  }) : _tokenizer = tokenizer;

  /// Binds this counter to one explicit, enabled Cloud Reranker selection.
  factory AiCl100kRerankerTokenCounter.bind({
    required AiResolvedTaskModel resolvedModel,
    required AiCl100kBaseTokenizer tokenizer,
  }) {
    if (resolvedModel.requestedTaskKind != AiTaskKind.reranking) {
      throw const AiCl100kRerankerTokenCounterException(
        'AI_CL100K_RERANKER_TASK_KIND_MISMATCH',
      );
    }

    final AiTokenizerModelBinding binding;
    try {
      binding = AiTokenizerModelBinding.fromResolved(resolvedModel);
    } on Object {
      throw const AiCl100kRerankerTokenCounterException(
        'AI_CL100K_RERANKER_MODEL_BINDING_INVALID',
      );
    }

    if (binding.taskKind != AiTaskKind.reranking ||
        binding.runtimeKind != AiRuntimeKind.cloud) {
      throw const AiCl100kRerankerTokenCounterException(
        'AI_CL100K_RERANKER_CLOUD_SELECTION_REQUIRED',
      );
    }

    if (!tokenizer.isExact ||
        binding.tokenizerId != AiCl100kBaseTokenizer.tokenizerId ||
        binding.tokenizerRevision != AiCl100kBaseTokenizer.tokenizerRevision) {
      throw const AiCl100kRerankerTokenCounterException(
        'AI_CL100K_RERANKER_TOKENIZER_IDENTITY_MISMATCH',
      );
    }

    return AiCl100kRerankerTokenCounter._(
      modelBinding: binding,
      tokenizer: tokenizer,
    );
  }

  final AiCl100kBaseTokenizer _tokenizer;

  @override
  final AiTokenizerModelBinding modelBinding;

  @override
  String get tokenizerId => AiCl100kBaseTokenizer.tokenizerId;

  @override
  String get tokenizerRevision => AiCl100kBaseTokenizer.tokenizerRevision;

  @override
  Future<int> countTokens(String text) => _tokenizer.countTokens(text);
}
