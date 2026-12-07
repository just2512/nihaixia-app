import 'dart:convert';

import '../models/ai_cloud_text_request.dart';
import '../models/ai_cloud_reasoning_consent.dart' as consent_model;
import '../models/reasoning_request.dart';
import '../models/session_state_snapshot.dart';
import 'assistant_knowledge_context.dart';
import 'reasoning_knowledge_answer_adapter.dart';
import 'reasoning_request_prompt_formatter.dart';

/// Backward-compatible request-builder name for the shared consent model.
typedef AiCloudReasoningConsent = consent_model.AiCloudReasoningConsent;

class AiCloudReasoningRequestException implements Exception {
  const AiCloudReasoningRequestException(this.code);
  final String code;
  @override
  String toString() => 'AiCloudReasoningRequestException($code)';
}

/// Provider-neutral, text-only request assembly. This class performs no IO.
class AiCloudReasoningRequestBuilder {
  const AiCloudReasoningRequestBuilder._();

  static const String _responseContract =
      '你是 App 的语言推理层，只能解释本轮明确提供的信息。'
      '必须严格遵守后续 App 元数据中的 JSON responseContract：'
      '只返回一个 JSON 对象，不要使用 Markdown 代码围栏，不要输出 JSON 以外的文字。'
      'rankedEvidence 只是本轮来源追溯和引用范围，不代表资料真实性、权威性或事实正确性评分；'
      '只能引用本轮 rankedEvidence 中实际提供的 evidenceId；'
      '该列表为空时不得编造来源引用，但仍可解释本轮已获授权提供的知识正文。'
      '不得生成 sourceId、路径、书目版本或未提供的资料。'
      '不得提出工具动作，不得声称已执行、保存或核验任何操作。'
      '信息不足时返回 INSUFFICIENT_EVIDENCE，并明确 unknowns。';

  static AiCloudTextRequest build({
    required String selectedProviderId,
    required AiCloudReasoningConsent consent,
    required ReasoningRequest reasoningRequest,
    required AssistantKnowledgeContextResult knowledge,
    required String roleContext,
    required SessionStateSnapshot? sessionState,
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
    if (consent.allowSessionState &&
        sessionState != null &&
        (sessionState.sessionId != reasoningRequest.sessionId ||
            reasoningRequest.sessionId <= 0)) {
      throw const AiCloudReasoningRequestException(
        'AI_CLOUD_SESSION_STATE_SESSION_MISMATCH',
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
    final knowledgeSourceByEvidenceId = {
      for (final item in knowledge.rankedEvidence)
        item.evidenceId: item.sourceId,
    };
    if (ranked.any(
      (item) => knowledgeSourceByEvidenceId[item.evidenceId] != item.sourceId,
    )) {
      throw const AiCloudReasoningRequestException(
        'AI_CLOUD_EVIDENCE_REQUEST_MAPPING_MISMATCH',
      );
    }
    final knowledgeEvidenceIds = knowledge.knownEvidenceIds.toSet();
    if (reasoningRequest.knownEvidenceIds.any(
      (evidenceId) => !knowledgeEvidenceIds.contains(evidenceId),
    )) {
      throw const AiCloudReasoningRequestException(
        'AI_CLOUD_KNOWN_EVIDENCE_CANDIDATE_UNKNOWN',
      );
    }

    final retrievedModelContext = knowledge.modelContextText.trim();
    final modelContext =
        consent.allowKnowledge ? retrievedModelContext : '';
    if (ranked.isNotEmpty && modelContext.isEmpty) {
      throw const AiCloudReasoningRequestException(
        'AI_CLOUD_KNOWLEDGE_CONTENT_MISSING',
      );
    }

    // roleContext is intended for role instructions only. A caller must not
    // smuggle the retrieved knowledge block through this separate field when
    // the optional Knowledge scope is disabled. This catches the existing
    // Local screen's legacy prompt composition, where the same sanitized
    // retrieval text is appended to its role context.
    final normalizedRoleContext = roleContext.trim();
    if (normalizedRoleContext.isEmpty) {
      throw const AiCloudReasoningRequestException(
        'AI_CLOUD_ROLE_CONTEXT_REQUIRED',
      );
    }
    if (!consent.allowKnowledge &&
        retrievedModelContext.isNotEmpty &&
        normalizedRoleContext.contains(retrievedModelContext)) {
      throw const AiCloudReasoningRequestException(
        'AI_CLOUD_KNOWLEDGE_SCOPE_NOT_AUTHORIZED',
      );
    }

    final promptRequest = ReasoningRequest(
      requestId: reasoningRequest.requestId,
      sessionId: reasoningRequest.sessionId,
      userText: reasoningRequest.userText,
      mode: reasoningRequest.mode,
      responseSchemaVersion: reasoningRequest.responseSchemaVersion,
      sessionState: null,
      rankedEvidence: consent.allowKnowledge ? ranked : const [],
      knownEvidenceIds:
          consent.allowKnowledge ? reasoningRequest.knownEvidenceIds : const [],
    );
    final supplemental = _formatCloudRequestMetadata(promptRequest);
    final sessionStateText = consent.allowSessionState
        ? _formatCloudSessionState(
            sessionState,
            expectedSessionId: reasoningRequest.sessionId,
          )
        : '';
    final evidenceIndex = consent.allowKnowledge
        ? ReasoningKnowledgeAnswerAdapter.evidenceIndexContext(promptRequest)
        : '';

    return AiCloudTextRequest(
      authorization: AiCloudTextRequestAuthorization(
        providerId: providerId,
        allowUserText: true,
        // Pin the scope snapshot that was used to assemble this prompt.
        allowSessionState: consent.allowSessionState,
        allowKnowledge: consent.allowKnowledge,
      ),
      messages: [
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
        if (sessionStateText.isNotEmpty)
          AiCloudTextMessage(
            role: AiCloudTextRole.system,
            content: sessionStateText,
          ),
        if (modelContext.isNotEmpty)
          AiCloudTextMessage(
            role: AiCloudTextRole.system,
            content: '【本轮允许使用的本地资料正文】\\n$modelContext',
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
      ],
    );
  }

  static String _formatCloudRequestMetadata(ReasoningRequest request) {
    final nativeFormatted =
        ReasoningRequestPromptFormatter.formatSupplementalContext(request);
    final separator = nativeFormatted.indexOf('\n');
    if (separator < 0) {
      throw const AiCloudReasoningRequestException(
        'AI_CLOUD_REQUEST_METADATA_INVALID',
      );
    }
    final decoded = jsonDecode(nativeFormatted.substring(separator + 1));
    if (decoded is! Map) {
      throw const AiCloudReasoningRequestException(
        'AI_CLOUD_REQUEST_METADATA_INVALID',
      );
    }
    final metadata = <String, Object?>{
      for (final entry in decoded.entries)
        if (entry.key is String) entry.key as String: entry.value,
    }
      ..remove('sessionId')
      ..remove('sessionStateMetadata');
    return [
      ReasoningRequestPromptFormatter.header,
      jsonEncode(metadata),
    ].join('\n');
  }

  static String _formatCloudSessionState(
    SessionStateSnapshot? snapshot, {
    required int expectedSessionId,
  }) {
    if (snapshot == null) return '';
    if (snapshot.sessionId != expectedSessionId || expectedSessionId <= 0) {
      throw const AiCloudReasoningRequestException(
        'AI_CLOUD_SESSION_STATE_SESSION_MISMATCH',
      );
    }

    final status = switch (snapshot.status) {
      SessionStateStatus.restored => 'RESTORED',
      SessionStateStatus.partial => 'PARTIAL',
      SessionStateStatus.sessionMismatch => 'SESSION_MISMATCH',
      SessionStateStatus.unknown => 'UNKNOWN',
    };
    final canExposeFacts = snapshot.status == SessionStateStatus.restored ||
        snapshot.status == SessionStateStatus.partial;
    final facts = canExposeFacts
        ? snapshot.facts
            .where((fact) =>
                fact.provenance != SessionFactProvenance.sourceReference)
            .map((fact) => <String, Object?>{
                  'key': fact.key,
                  'provenance': _provenanceName(fact.provenance),
                  'value': fact.value,
                })
            .toList(growable: false)
        : const <Map<String, Object?>>[];

    final lines = <String>[
      '【App 本会话结构化事实 v1】',
      'status=$status',
      if (snapshot.status == SessionStateStatus.partial)
        '当前为 PARTIAL；未列出的字段不能被解释为不存在。',
      if (snapshot.status == SessionStateStatus.unknown ||
          snapshot.status == SessionStateStatus.sessionMismatch)
        '当前会话事实不可用；不得推断未提供的历史信息。',
      if (snapshot.omittedUserMessageCount > 0)
        '较早用户原始消息省略数量=${snapshot.omittedUserMessageCount}；不能据此断言用户未提及相关信息。',
      'facts=${jsonEncode(facts)}',
    ];
    return lines.join('\n');
  }

  static String _provenanceName(SessionFactProvenance provenance) =>
      switch (provenance) {
        SessionFactProvenance.userOriginal => 'USER_ORIGINAL',
        SessionFactProvenance.userConfirmed => 'USER_CONFIRMED',
        SessionFactProvenance.modelInferred => 'MODEL_INFERRED',
        SessionFactProvenance.appResult => 'APP_RESULT',
        SessionFactProvenance.sourceReference => 'SOURCE_REFERENCE',
      };
}
