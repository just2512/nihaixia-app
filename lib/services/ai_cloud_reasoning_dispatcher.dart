import '../models/ai_cloud_text_request.dart';
import '../models/ai_cloud_text_response.dart';
import '../models/ai_model_config.dart';
import '../models/reasoning_request.dart';
import '../models/reasoning_response.dart';
import '../models/session_state_snapshot.dart';
import 'ai_cloud_reasoning_request_builder.dart';
import 'ai_cloud_reasoning_response_adapter.dart';
import 'ai_model_gateway.dart';
import 'ai_openai_chat_completions_adapter.dart';
import 'ai_openai_responses_adapter.dart';
import 'assistant_knowledge_context.dart';

typedef AiCloudReasoningGatewayInvoker = Future<Object?> Function({
  required AiTaskKind taskKind,
  required Object request,
  String? expectedProviderId,
  String? expectedModelConfigId,
});

/// Stable failure at the composed cloud reasoning boundary.
/// Never retains prompt, response, credential or provider exception text.
class AiCloudReasoningDispatchException implements Exception {
  const AiCloudReasoningDispatchException(this.code);

  final String code;

  @override
  String toString() => 'AiCloudReasoningDispatchException($code)';
}

/// One validated decode result and the provider's optional post-hoc usage.
class AiCloudReasoningDispatchResult {
  const AiCloudReasoningDispatchResult({
    required this.decoded,
    this.usage,
  });

  final ReasoningResponseDecodeResult decoded;
  final AiCloudTextUsage? usage;

  bool get isUsable => decoded.isUsable;
}

/// Explicit, text-only composition of the App request builder, unified
/// Gateway, Chat Completions adapter and strict ReasoningResponse decoder.
///
/// This class does not select a provider, collect consent, persist consent,
/// tokenize prompts, retry, fall back to Local, execute tools or perform
/// attachment handling. The caller must explicitly identify the selected
/// Provider/Model and pass the matching in-memory data-scope confirmation.
/// The Gateway remains the only dispatch boundary for entitlement, task
/// selection, credential access and fail-closed token-budget enforcement.
class AiCloudReasoningDispatcher {
  AiCloudReasoningDispatcher({
    required AiCloudReasoningGatewayInvoker invokeGateway,
    AiCloudReasoningResponseAdapter responseAdapter =
        const AiCloudReasoningResponseAdapter(),
  })  : _invokeGateway = invokeGateway,
        _responseAdapter = responseAdapter;

  factory AiCloudReasoningDispatcher.fromGateway(AiModelGateway gateway) =>
      AiCloudReasoningDispatcher(invokeGateway: gateway.invoke);

  final AiCloudReasoningGatewayInvoker _invokeGateway;
  final AiCloudReasoningResponseAdapter _responseAdapter;

  Future<AiCloudReasoningDispatchResult> dispatch({
    required String selectedProviderId,
    required String selectedModelConfigId,
    required AiCloudReasoningConsent consent,
    required ReasoningRequest reasoningRequest,
    required AssistantKnowledgeContextResult knowledge,
    required String roleContext,
    required SessionStateSnapshot? sessionState,
  }) async {
    final providerId = selectedProviderId.trim();
    final modelConfigId = selectedModelConfigId.trim();
    if (providerId.isEmpty || modelConfigId.isEmpty) {
      throw const AiCloudReasoningDispatchException(
        'AI_CLOUD_SELECTION_REQUIRED',
      );
    }

    final AiCloudTextRequest cloudRequest;
    try {
      cloudRequest = AiCloudReasoningRequestBuilder.build(
        selectedProviderId: providerId,
        consent: consent,
        reasoningRequest: reasoningRequest,
        knowledge: knowledge,
        roleContext: roleContext,
        sessionState: sessionState,
      );
    } on AiCloudReasoningRequestException catch (error) {
      throw AiCloudReasoningDispatchException(error.code);
    } on ArgumentError {
      throw const AiCloudReasoningDispatchException(
        'AI_CLOUD_REQUEST_INVALID',
      );
    }

    final Object? rawResult;
    try {
      rawResult = await _invokeGateway(
        taskKind: AiTaskKind.textReasoning,
        request: cloudRequest,
        expectedProviderId: providerId,
        expectedModelConfigId: modelConfigId,
      );
    } on AiModelGatewayException catch (error) {
      throw AiCloudReasoningDispatchException(error.code);
    } on AiOpenAiChatCompletionsException catch (error) {
      throw AiCloudReasoningDispatchException(error.code);
    } on AiOpenAiResponsesException catch (error) {
      throw AiCloudReasoningDispatchException(error.code);
    }

    if (rawResult is! AiCloudTextCompletionResponse) {
      throw const AiCloudReasoningDispatchException(
        'AI_CLOUD_REASONING_RESPONSE_TYPE_INVALID',
      );
    }

    return AiCloudReasoningDispatchResult(
      decoded: _responseAdapter.decode(
        completionContent: rawResult.content,
        request: reasoningRequest,
      ),
      usage: rawResult.usage,
    );
  }
}
