import '../models/ai_cloud_text_request.dart';
import '../models/reasoning_request.dart';
import 'assistant_knowledge_context.dart';
import 'reasoning_knowledge_answer_adapter.dart';
import 'reasoning_request_prompt_formatter.dart';

/// Explicit, provider-bound permission to include data in one cloud request.
///
/// This is an in-memory boundary contract. It does not persist consent or claim
/// that the settings UI has collected it; production wiring must obtain these
/// values from the user's provider-specific settings before dispatch.
class AiCloudReasoningConsent {
  const AiCloudReasoningConsent({
    required this.providerId,
    required this.confirmedProviderId,
    required this.allowUserText,
    required this.allowSessionState,
    required this.allowKnowledge,
  });

  final String providerId;
  final String confirmedProviderId;
  final bool allowUserText;
  final bool allowSessionState;
  final bool allowKnowledge;
}

/// Stable failure from the cloud reasoning request assembly boundary.
class AiCloudReasoningRequestException implements Exception {
  const AiCloudReasoningRequestException(this.code);

  final String code;

  @override
  String toString() => 'AiCloudReasoningRequestException($code)';
}

/// Builds an OpenAI-compatible text request from App-owned reasoning inputs.
///
/// It never calls a provider. The caller must first resolve an explicitly
/// selected cloud text model through AiModelGateway and obtain provider-bound
/// consent. App source IDs and local backlinks are never placed in prompt text.
class AiCloudReasoningRequestBuilder {
  const AiCloudReasoningRequestBuilder._();

  static const String _responseContract =
      '你是 App 的语言推理层，只能解释本轮明确提供的信息。'
      '必须严格遵守后续 App 元数据中的 JSON responseContract：'
      '只返回一个 JSON 对象，不要使用 Markdown 代码围栏，不要输出 JSON 以外的文字。'
      '只能引用本轮 rankedEvidence 中实际提供的 evidenceId；'
      '不得生成 sourceId、路径、书目版本或未提供的资料。'
      '不得提出工具动作，不得声称已执行、保存或核验任何操作。'
      '信息不足时返回 INSUFFICIENT_EVIDENCE，并明确 unknowns。';

  static AiCloudTextRequest build({
    required String selectedProviderId,
    required AiCloudReasoningConsent consent,
    required ReasoningRequest reasoningRequest,
    required AssistantKnowledgeContextResult knowledge,
    required String roleContext,
    required String sessionStateContext,
  }) {
    final providerId = selectedProviderId.trim();
    if (providerId.isEmpty ||
        consent.providerId.trim().isEmpty ||
        consent.confirmedProviderId != providerId ||
        consent.providerId != providerId) {
      throw const AiCloudReasoningRequestException(
        'AI_CLOUD_PROVIDER_CONSENT_MISMATCH',
      );
    }
    if (!consent.allowUserText) {
      throw const AiCloudReasoningRequestException(
        'AI_CLOUD_USER_TEXT_SCOPE_NOT_AUTHORIZED',
      );
    }
    if (reasoningRequest.mode == 'tools' ||
        reasoningRequest.allowedCapabilityIds.isNotEmpty) {
      throw const AiCloudReasoningRequestException(
        'AI_CLOUD_TOOL_REASONING_NOT_SUPPORTED',
      );
    }
    if (reasoningRequest.attachmentType != null) {
      throw const AiCloudReasoningRequestException(
        'AI_CLOUD_ATTACHMENT_NOT_SUPPORTED',
      );
    }

    final ranked = reasoningRequest.rankedEvidence;
    if (ranked.isNotEmpty && !consent.allowKnowledge) {
      throw const AiCloudReasoningRequestException(
        'AI_CLOUD_KNOWLEDGE_SCOPE_NOT_AUTHORIZED',
      );
    }

    final sourceIds = knowledge.sources.map((source) => source.sourceId).toSet();
    if (ranked.any((item) => !sourceIds.contains(item.sourceId))) {
      throw const AiCloudReasoningRequestException(
        'AI_CLOUD_EVIDENCE_SOURCE_MAPPING_MISSING',
      );
    }

    final modelContext = consent.allowKnowledge
        ? knowledge.modelContextText.trim()
        : '';
    if (ranked.isNotEmpty && modelContext.isEmpty) {
      throw const AiCloudReasoningRequestException(
        'AI_CLOUD_KNOWLEDGE_CONTENT_MISSING',
      );
    }
    if (modelContext.isNotEmpty && ranked.isEmpty) {
      throw const AiCloudReasoningRequestException(
        'AI_CLOUD_KNOWLEDGE_WITHOUT_RANKED_EVIDENCE',
      );
    }

    // Rebuild the prompt metadata from a consent-filtered request projection.
    // When a scope is disabled, even its request-local IDs/status are omitted.
    final promptRequest = ReasoningRequest(
      requestId: reasoningRequest.requestId,
      sessionId: reasoningRequest.sessionId,
      userText: reasoningRequest.userText,
      mode: reasoningRequest.mode,
      responseSchemaVersion: reasoningRequest.responseSchemaVersion,
      sessionState: consent.allowSessionState
          ? reasoningRequest.sessionState
          : null,
      rankedEvidence: consent.allowKnowledge ? ranked : const [],
      knownEvidenceIds:
          consent.allowKnowledge ? reasoningRequest.knownEvidenceIds : const [],
    );
    final supplemental =
        ReasoningRequestPromptFormatter.formatSupplementalContext(promptRequest);
    final sessionState = consent.allowSessionState
        ? sessionStateContext.trim()
        : '';
    final evidenceIndex =
        consent.allowKnowledge
            ? ReasoningKnowledgeAnswerAdapter.evidenceIndexContext(promptRequest)
            : '';
    final normalizedRoleContext = roleContext.trim();
    if (normalizedRoleContext.isEmpty) {
      throw const AiCloudReasoningRequestException(
        'AI_CLOUD_ROLE_CONTEXT_REQUIRED',
      );
    }

    return AiCloudTextRequest(messages: [
      const AiCloudTextMessage(
        role: AiCloudTextRole.system,
        content: _responseContract,
      ),
      AiCloudTextMessage(
        role: AiCloudTextRole.system,
        content: normalizedRoleContext,
      ),
      AiCloudTextMessage(
        role: AiCloudTextRole.system,
        content: supplemental,
      ),
      if (sessionState.isNotEmpty)
        AiCloudTextMessage(
          role: AiCloudTextRole.system,
          content: sessionState,
        ),
      if (modelContext.isNotEmpty)
        AiCloudTextMessage(
          role: AiCloudTextRole.system,
          content: '【本轮允许使用的本地资料正文】\n$modelContext',
        ),
      if (evidenceIndex.isNotEmpty)
        AiCloudTextMessage(
          role: AiCloudTextRole.system,
          content: evidenceIndex,
        ),
      AiCloudTextMessage(
        role: AiCloudTextRole.user,
        content: reasoningRequest.userText,
      ),
    ]);
  }
}
