/// Token usage reported after a Cloud text generation; never preflight evidence.
abstract interface class AiCloudTextUsage {
  int? get promptTokens;
  int? get completionTokens;
  int? get totalTokens;
}

/// Typed text-only result accepted by the shared Cloud reasoning decoder.
abstract interface class AiCloudTextCompletionResponse {
  String get content;
  AiCloudTextUsage? get usage;
}
