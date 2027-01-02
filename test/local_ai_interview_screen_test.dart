import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/data/assistant_conversation_store.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/data/ai_model_config_repository.dart';
import 'package:nihaisha_app/data/formula_repository.dart';
import 'package:nihaisha_app/data/herb_repository.dart';
import 'package:nihaisha_app/engine/diagnostic_engine.dart';
import 'package:nihaisha_app/models/assistant_message_metadata.dart';
import 'package:nihaisha_app/models/ai_evidence.dart';
import 'package:nihaisha_app/models/ai_local_model_asset.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_cloud_image_request.dart';
import 'package:nihaisha_app/services/ai_openai_responses_image_adapter.dart' show AiCloudImageResponse;
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/models/reasoning_response.dart';
import 'package:nihaisha_app/models/assistant_tool_result.dart';
import 'package:nihaisha_app/models/bookmark.dart';
import 'package:nihaisha_app/models/diagnosis.dart';
import 'package:nihaisha_app/models/tcm_interview_task_state.dart';
import 'package:nihaisha_app/screens/local_ai_interview_screen.dart';
import 'package:nihaisha_app/screens/assistant_tool_router.dart';
import 'package:nihaisha_app/screens/markdown_doc_screen.dart';
import 'package:nihaisha_app/theme/app_colors.dart';
import 'package:nihaisha_app/services/classic_search_service.dart';
import 'package:nihaisha_app/services/local_ai_service.dart';
import 'package:nihaisha_app/services/session_state_snapshot_builder.dart';
import 'package:nihaisha_app/services/local_ai_transcript_restore_policy.dart';
import 'package:nihaisha_app/services/tcm_interview_conversation_controller.dart';
import 'package:nihaisha_app/services/ai_trace.dart';
import 'package:nihaisha_app/services/ai_cloud_embedding_app_retrieval.dart';
import 'package:nihaisha_app/services/ai_local_embedding_gateway_adapter.dart';
import 'package:nihaisha_app/services/ai_cloud_reranker_app_integration.dart';
import 'package:nihaisha_app/services/ai_cloud_reranker_adapter.dart';
import 'package:nihaisha_app/services/ai_cloud_embedding_adapter.dart';
import 'package:nihaisha_app/services/ai_cl100k_base_tokenizer.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';
import 'package:nihaisha_app/services/assistant_conversation_orchestrator.dart';
import 'package:nihaisha_app/services/tcm_interview_adapter.dart';
import 'package:nihaisha_app/services/xiaoliuren_tool_executor.dart';
import 'package:nihaisha_app/services/yunqi_tool_executor.dart';
import 'package:nihaisha_app/services/yijing_tool_executor.dart';
import 'package:nihaisha_app/services/dosage_tool_executor.dart';
import 'package:nihaisha_app/services/dosage_result_context_executor.dart';
import 'package:nihaisha_app/services/ai_context_resolver.dart';
import 'package:nihaisha_app/services/guansha_tool_executor.dart';
import 'package:nihaisha_app/services/shousheng_debt_tool_executor.dart';
import 'package:nihaisha_app/services/ziwuliuzhu_tool_executor.dart';
import 'package:nihaisha_app/services/local_ai_attachment_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _readyStatus = LocalAiModelStatus(
  installed: true,
  fileExists: true,
  ready: true,
  modelPath: '/app/ai_models/gemma-4-E4B-it.litertlm',
  sizeBytes: 3659530240,
  expectedSizeBytes: 3659530240,
  backend: 'cpu',
);

class _MemoryConversationStore implements AssistantConversationStore {
  int _nextConversationId = 1;
  int _nextMessageId = 1;
  int createConversationCalls = 0;
  int taskStateSaveCalls = 0;
  int? lastSessionStateMessageLimit;
  bool failNextMessageBatch = false;
  bool failNextSingleMessageSave = false;
  bool failNextTaskStateSave = false;
  Future<List<Map<String, Object?>>> Function()?
      sessionStateMessagesReadOverride;
  Future<TcmInterviewTaskState?> Function()?
      sessionStateTaskReadOverride;
  final Map<int, Map<String, Object?>> _conversations = {};
  final Map<int, List<Map<String, Object?>>> _messages = {};
  final Map<int, TcmInterviewTaskState> _taskStates = {};

  @override
  Future<int> createAssistantConversation({
    String title = '新对话',
    String mode = 'general',
  }) async {
    createConversationCalls += 1;
    final id = _nextConversationId++;
    final now = DateTime.now().toIso8601String();
    _conversations[id] = {
      'id': id,
      'title': title,
      'mode': mode,
      'created_at': now,
      'updated_at': now,
      'last_message_preview': '',
    };
    _messages[id] = [];
    return id;
  }

  @override
  Future<int> saveAssistantMessage({
    required int conversationId,
    required String role,
    required String content,
    String? metadata,
    String? invocationKey,
  }) async {
    if (invocationKey != null &&
        (_messages[conversationId] ?? const <Map<String, Object?>>[]).any(
          (row) => row['invocation_key'] == invocationKey,
        )) {
      throw StateError('DUPLICATE_TEST_INVOCATION_KEY');
    }
    if (failNextSingleMessageSave) {
      failNextSingleMessageSave = false;
      throw StateError('INJECTED_SINGLE_MESSAGE_SAVE_FAILURE');
    }
    final id = _nextMessageId++;
    _messages.putIfAbsent(conversationId, () => []).add({
      'id': id,
      'conversation_id': conversationId,
      'role': role,
      'content': content,
      'metadata': metadata,
      'invocation_key': invocationKey,
    });
    final conversation = _conversations[conversationId];
    if (conversation != null) {
      conversation['updated_at'] = DateTime.now().toIso8601String();
      conversation['last_message_preview'] = content;
    }
    return id;
  }

  @override
  Future<int> saveAssistantTurn({
    required int conversationId,
    String? userContent,
    String? userMetadata,
    required String assistantContent,
    String? assistantMetadata,
  }) async {
    if (userContent != null && userContent.trim().isNotEmpty) {
      await saveAssistantMessage(
        conversationId: conversationId,
        role: 'user',
        content: userContent,
        metadata: userMetadata,
      );
    }
    return saveAssistantMessage(
      conversationId: conversationId,
      role: 'assistant',
      content: assistantContent,
      metadata: assistantMetadata,
    );
  }

  @override
  Future<List<int>> saveAssistantMessagesAtomically({
    required int conversationId,
    required List<AssistantMessageDraft> messages,
  }) async {
    if (failNextMessageBatch) {
      failNextMessageBatch = false;
      throw StateError('INJECTED_MESSAGE_BATCH_FAILURE');
    }
    final ids = <int>[];
    for (final message in messages) {
      ids.add(await saveAssistantMessage(
        conversationId: conversationId,
        role: message.role,
        content: message.content,
        metadata: message.metadata,
      ));
    }
    return ids;
  }

  @override
  Future<List<Map<String, Object?>>> getAssistantConversations({
    int? limit,
  }) async {
    final rows = _conversations.values
        .where((row) => (_messages[row['id']] ?? const []).isNotEmpty)
        .toList()
      ..sort((a, b) =>
          (b['updated_at'] as String).compareTo(a['updated_at'] as String));
    return limit == null ? rows : rows.take(limit).toList();
  }

  @override
  Future<List<Map<String, Object?>>> getAssistantMessages({
    required int conversationId,
  }) async =>
      List<Map<String, Object?>>.from(_messages[conversationId] ?? const []);

  @override
  Future<List<Map<String, Object?>>> getAssistantMessagesForSessionState({
    required int conversationId,
    required int limit,
  }) async {
    lastSessionStateMessageLimit = limit;
    if (limit <= 0 ||
        limit > AssistantConversationStore.maxSessionStateReadRows) {
      throw ArgumentError.value(
        limit,
        'limit',
        'Must be between 1 and ${AssistantConversationStore.maxSessionStateReadRows}',
      );
    }
    final override = sessionStateMessagesReadOverride;
    if (override != null) return override();
    final visibleRows = (_messages[conversationId] ?? const [])
        .where((row) => row['role'] == 'user' || row['role'] == 'assistant')
        .toList()
      ..sort((left, right) =>
          (left['id'] as int).compareTo(right['id'] as int));
    final start = visibleRows.length > limit ? visibleRows.length - limit : 0;
    return visibleRows.sublist(start);
  }

  @override
  Future<void> saveTcmInterviewTaskState({
    required int conversationId,
    required TcmInterviewTaskState state,
  }) async {
    taskStateSaveCalls += 1;
    if (failNextTaskStateSave) {
      failNextTaskStateSave = false;
      throw StateError('INJECTED_TASK_STATE_FAILURE');
    }
    _taskStates[conversationId] = state;
  }

  @override
  Future<TcmInterviewTaskState?> getTcmInterviewTaskState({
    required int conversationId,
  }) async {
    final override = sessionStateTaskReadOverride;
    if (override != null) return override();
    return _taskStates[conversationId];
  }

  @override
  Future<void> deleteAssistantConversations(List<int> conversationIds) async {
    for (final id in conversationIds) {
      _conversations.remove(id);
      _messages.remove(id);
      _taskStates.remove(id);
    }
  }
}

_MemoryConversationStore _store = _MemoryConversationStore();

Finder _assistantMarkdown(String data) => find.byWidgetPredicate(
      (widget) => widget is MarkdownBody && widget.data == data,
    );

Future<TcmInterviewTaskState?> _waitForTcmInterviewTaskState(
  WidgetTester tester, {
  int? conversationId,
  String? expectedPendingPromptId,
  bool expectedPromptIdStartsWith = false,
}) async {
  // WidgetTester.pumpAndSettle only waits for scheduled frames; the screen's
  // persistence future may still be completing after the last frame. Poll for
  // the expected state, not merely a non-null snapshot that may be stale.
  TcmInterviewTaskState? latest;
  for (var attempt = 0; attempt < 30; attempt++) {
    final candidateIds = conversationId == null
        ? _store._conversations.keys.toList(growable: false).reversed
        : [conversationId];
    for (final id in candidateIds) {
      latest = await _store.getTcmInterviewTaskState(conversationId: id);
      final pendingId = latest?.pendingPromptId;
      final matchesExpected = expectedPendingPromptId == null ||
          (expectedPromptIdStartsWith
              ? pendingId?.startsWith(expectedPendingPromptId) == true
              : pendingId == expectedPendingPromptId);
      if (latest != null && matchesExpected) return latest;
    }
    await tester.pump(const Duration(milliseconds: 10));
  }
  return latest;
}

Future<void> _pumpUntilFound(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 30 && finder.evaluate().isEmpty; attempt++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(finder, findsOneWidget);
}

Future<void> _pumpUntilFoundWithIo(WidgetTester tester, Finder finder) async {
  // SQLite/plugin and temporary-file work runs on the real event loop;
  // WidgetTester.pump advances fake time only, so yield between frames.
  for (var attempt = 0; attempt < 100 && finder.evaluate().isEmpty; attempt++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  expect(finder, findsOneWidget);
}

class _EmptyLocalAiImagePicker implements LocalAiImagePicker {
  @override
  Future<String?> retrieveLostImagePath() async => null;

  @override
  Future<String?> pickCameraImagePath() async => null;

  @override
  Future<String?> pickGalleryImagePath() async => null;
}

class _RecoveredLocalAiImagePicker implements LocalAiImagePicker {
  _RecoveredLocalAiImagePicker(this.path);

  final String path;

  @override
  Future<String?> retrieveLostImagePath() async => path;

  @override
  Future<String?> pickCameraImagePath() async => null;

  @override
  Future<String?> pickGalleryImagePath() async => null;
}

class _DeferredLocalAiImagePicker implements LocalAiImagePicker {
  final retrieveResult = Completer<String?>();
  final pickResult = Completer<String?>();
  var retrieveCalls = 0;
  var pickCalls = 0;

  @override
  Future<String?> retrieveLostImagePath() {
    retrieveCalls += 1;
    return retrieveResult.future;
  }

  @override
  Future<String?> pickCameraImagePath() {
    pickCalls += 1;
    return pickResult.future;
  }

  @override
  Future<String?> pickGalleryImagePath() async => null;
}

class _DeferredModelControlService extends _TextSendService {
  final resetResult = Completer<LocalAiModelStatus>();
  final releaseResult = Completer<LocalAiModelStatus>();
  var resetCalls = 0;
  var releaseCalls = 0;

  @override
  Future<LocalAiModelStatus> resetConversation({required int conversationId}) {
    resetCalls += 1;
    return resetResult.future;
  }

  @override
  Future<LocalAiModelStatus> releaseModel() {
    releaseCalls += 1;
    return releaseResult.future;
  }
}

class _SourceTruncatedEmptySymptomsService extends _TextSendService {
  @override
  Future<LocalAiSymptomDraft> extractSymptoms({required int conversationId}) async {
    return const LocalAiSymptomDraft(sourceTruncated: true);
  }
}

class _SourceTruncatedSymptomsService extends _TextSendService {
  @override
  Future<LocalAiSymptomDraft> extractSymptoms({required int conversationId}) async {
    return const LocalAiSymptomDraft(
      mainComplaint: '间断头痛',
      sourceTruncated: true,
    );
  }
}

class _PageToolTraceService extends _TextSendService {
  final restoredTranscripts = <String>[];
  @override
  Future<LocalAiIntentResolution> resolveAssistantIntentWithTrace({
    required String query,
    required List<LocalAiIntentCandidate> candidates,
    required String traceId,
  }) async {
    intentQueries.add(query);
    intentCandidateIds.add(candidates.map((candidate) => candidate.id).toList());
    intentTraceIds.add(traceId);
    return intentResolution;
  }

  @override
  Future<void> restoreConversation({
    required int conversationId,
    required LocalAiTranscriptRestoreResult restore,
    required List<String> userMessages,
    required bool userMessagesTruncated,
  }) async {
    restoredTranscripts.add(restore.transcript);
  }
}

class _SequencedSymptomsTraceService extends _TextSendService {
  final List<LocalAiSymptomDraft> drafts;
  final extractedTraceIds = <String>[];

  _SequencedSymptomsTraceService(this.drafts);

  @override
  Future<LocalAiSymptomDraft> extractSymptomsWithTrace({
    required int conversationId,
    required String traceId,
  }) async {
    extractedTraceIds.add(traceId);
    return drafts.removeAt(0);
  }

  @override
  Future<LocalAiSymptomDraft> extractSymptomsWithQuestionSchema({
    required int conversationId,
    required String sourceText,
    required List<Map<String, Object?>> questionSchema,
  }) async => drafts.removeAt(0);

  @override
  Future<LocalAiSymptomDraft> extractSymptomsWithQuestionSchemaAndTrace({
    required int conversationId,
    required String traceId,
    required String sourceText,
    required List<Map<String, Object?>> questionSchema,
  }) async {
    extractedTraceIds.add(traceId);
    return drafts.removeAt(0);
  }
}

class _TextSendService extends LocalAiService {
  _TextSendService({
    this.intentResolution = const LocalAiIntentResolution(
      action: LocalAiIntentAction.clarify,
    ),
    this.baziSlotDraft,
    this.initialSymptomDraft,
    this.nativeInferenceFailure,
    this.responseBackend = 'cpu',
  });

  final LocalAiIntentResolution intentResolution;
  final LocalAiBaziSlotDraft? baziSlotDraft;
  final LocalAiSymptomDraft? initialSymptomDraft;
  final PlatformException? nativeInferenceFailure;
  final String responseBackend;
  final initialSymptomTexts = <String>[];
  final initialSymptomTraceIds = <String>[];
  final initialSymptomSchemas = <List<Map<String, Object?>> >[];
  int statusCalls = 0;
  final baziSlotQueries = <String>[];
  final baziSlotMissingKeys = <Set<String>>[];
  final baziSlotTraceIds = <String>[];
  final intentQueries = <String>[];
  final intentCandidateIds = <List<String>>[];
  final intentTraceIds = <String>[];
  final sentTexts = <String>[];
  final sentConversationIds = <int>[];
  final sentContexts = <String>[];
  final sentSessionStateContexts = <String?>[];
  final sentSessionStateConversationIds = <int?>[];
  final sentRequiredContexts = <bool>[];
  final sentTraceIds = <String>[];
  final sentAttachmentPaths = <String>[];
  final sentAttachmentTypes = <String>[];
  final restoredTranscripts = <String>[];
  final structuredReasoningContexts = <String>[];
  final finalizedReasoningAnswers = <String>[];
  final rejectedReasoningRequestIds = <String>[];
  final Map<String, String> _pendingReasoningReplies = {};
  String? responseTextOverride;
  LocalAiHistoryBudgetState? historyBudgetState;
  int? historyKeptTurns;
  bool failReasoningFinalize = false;
  bool failReasoningReject = false;
  bool omitReferencedEvidenceIds = false;

  Future<LocalAiReasoningPendingReply> _sendReasoningReply(
    String text, {
    required int conversationId,
    required String requestId,
    required String context,
    required String reasoningContext,
    String? traceId,
    String? attachmentType,
  }) async {
    final separator = reasoningContext.indexOf('\n');
    if (separator < 0) {
      throw StateError('测试结构化请求缺少元数据 JSON');
    }
    final envelope = jsonDecode(
      reasoningContext.substring(separator + 1),
    ) as Map<String, dynamic>;
    final mode = envelope['mode'] as String;
    final attachmentMetadata = envelope['attachment'];
    final requestAttachmentType = attachmentMetadata is Map
        ? attachmentMetadata['type'] as String?
        : attachmentType;
    final rankedEvidence = (envelope['rankedEvidence'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    // The fake model may cite any evidence actually supplied to this request.
    // Returning the full set keeps source-resolution coverage deterministic.
    final references = omitReferencedEvidenceIds
        ? const <String>[]
        : rankedEvidence
            .map((item) => item['evidenceId'] as String)
            .toList(growable: false);
    final hasEvidence = rankedEvidence.isNotEmpty;
    final canAnswerWithoutEvidence = const {
      'automatic',
      'consultation',
      'metaphysics',
    }.contains(mode);
    final isAnswer = hasEvidence || canAnswerWithoutEvidence;
    final reply = jsonEncode({
      'schemaVersion': 1,
      'requestId': requestId,
      'responseKind': isAnswer ? 'ANSWER' : 'INSUFFICIENT_EVIDENCE',
      'status': isAnswer ? 'COMPLETED' : 'INSUFFICIENT_EVIDENCE',
      'segments': [
        isAnswer
            ? responseTextOverride ?? '已收到你的描述：$text'
            : '本轮没有足够资料支持确定回答。',
      ],
      'referencedEvidenceIds': references,
      'unknowns': <String>[],
      'conflicts': <String>[],
      'omittedEvidenceIds': <String>[],
      if (requestAttachmentType == 'image')
        'attachmentResult': {
          'type': 'image',
          'observations': ['测试照片中可直接观察到的内容'],
        },
      if (requestAttachmentType == 'audio')
        'attachmentResult': {
          'type': 'audio',
          'transcriptDraft': '测试语音转写草稿，等待用户核对。',
        },
    });
    sentConversationIds.add(conversationId);
    sentTexts.add(text);
    if (traceId != null) sentTraceIds.add(traceId);
    sentContexts.add(context);
    structuredReasoningContexts.add(reasoningContext);
    final nativeFailure = nativeInferenceFailure;
    if (nativeFailure != null) throw nativeFailure;
    _pendingReasoningReplies[requestId] = reply;
    return LocalAiReasoningPendingReply(
      requestId: requestId,
      reply: reply,
      backend: responseBackend,
      traceId: traceId,
      historyBudgetState: historyBudgetState,
      historyKeptTurns: historyKeptTurns,
    );
  }

  @override
  Future<LocalAiReasoningPendingReply> sendReasoningMessage(
    String text, {
    required int conversationId,
    required String requestId,
    required String context,
    required String reasoningContext,
    String? sessionStateContext,
    int? sessionStateConversationId,
    bool requiredContext = false,
    bool allowActionProposal = false,
  }) {
    sentSessionStateContexts.add(sessionStateContext);
    sentSessionStateConversationIds.add(sessionStateConversationId);
    sentRequiredContexts.add(requiredContext);
    return _sendReasoningReply(
      text,
      conversationId: conversationId,
      requestId: requestId,
      context: context,
      reasoningContext: reasoningContext,
    );
  }

  @override
  Future<LocalAiReasoningPendingReply> sendReasoningMessageWithTrace(
    String text, {
    required int conversationId,
    required String requestId,
    required String context,
    required String reasoningContext,
    required String traceId,
    String? sessionStateContext,
    int? sessionStateConversationId,
    bool requiredContext = false,
    bool allowActionProposal = false,
  }) {
    sentSessionStateContexts.add(sessionStateContext);
    sentSessionStateConversationIds.add(sessionStateConversationId);
    sentRequiredContexts.add(requiredContext);
    return _sendReasoningReply(
      text,
      conversationId: conversationId,
      requestId: requestId,
      context: context,
      reasoningContext: reasoningContext,
      traceId: traceId,
    );
  }

  @override
  Future<LocalAiReasoningPendingReply> sendReasoningAttachmentMessage(
    String text, {
    required String attachmentType,
    required String path,
    required int conversationId,
    required String requestId,
    required String context,
    required String reasoningContext,
    String? sessionStateContext,
    int? sessionStateConversationId,
    bool allowActionProposal = false,
  }) {
    sentAttachmentPaths.add(path);
    sentAttachmentTypes.add(attachmentType);
    return _sendReasoningReply(
      text,
      conversationId: conversationId,
      requestId: requestId,
      context: context,
      reasoningContext: reasoningContext,
      attachmentType: attachmentType,
    );
  }

  @override
  Future<LocalAiReasoningPendingReply> sendReasoningAttachmentMessageWithTrace(
    String text, {
    required String attachmentType,
    required String path,
    required int conversationId,
    required String requestId,
    required String context,
    required String reasoningContext,
    required String traceId,
    String? sessionStateContext,
    int? sessionStateConversationId,
    bool allowActionProposal = false,
  }) {
    sentAttachmentPaths.add(path);
    sentAttachmentTypes.add(attachmentType);
    return _sendReasoningReply(
      text,
      conversationId: conversationId,
      requestId: requestId,
      context: context,
      reasoningContext: reasoningContext,
      traceId: traceId,
      attachmentType: attachmentType,
    );
  }

  @override
  Future<void> finalizeReasoningTurn({
    required int conversationId,
    required String requestId,
    required String validatedAnswer,
  }) async {
    if (!_pendingReasoningReplies.containsKey(requestId)) {
      throw PlatformException(
        code: 'REASONING_PENDING_TURN_MISSING',
        message: 'no matching fake pending turn',
      );
    }
    if (failReasoningFinalize) {
      throw PlatformException(
        code: 'REASONING_FINALIZE_ACK_UNKNOWN',
        message: 'simulated lost Native finalize acknowledgement',
      );
    }
    finalizedReasoningAnswers.add(validatedAnswer);
    _pendingReasoningReplies.remove(requestId);
  }

  @override
  Future<void> rejectReasoningTurn({
    required int conversationId,
    required String requestId,
  }) async {
    if (failReasoningReject) {
      throw PlatformException(
        code: 'REASONING_REJECT_ACK_UNKNOWN',
        message: 'simulated unknown Native reject acknowledgement',
      );
    }
    if (!_pendingReasoningReplies.containsKey(requestId)) {
      throw PlatformException(
        code: 'REASONING_PENDING_TURN_MISSING',
        message: 'no matching fake pending turn to reject',
      );
    }
    rejectedReasoningRequestIds.add(requestId);
    _pendingReasoningReplies.remove(requestId);
  }

  @override
  Future<LocalAiSymptomDraft> extractSymptoms({required int conversationId}) async =>
      const LocalAiSymptomDraft();

  @override
  Future<LocalAiSymptomDraft> extractSymptomsWithQuestionSchema({
    required int conversationId,
    required String sourceText,
    required List<Map<String, Object?>> questionSchema,
  }) =>
      extractSymptoms(conversationId: conversationId);

  @override
  Future<LocalAiSymptomDraft> extractSymptomsWithQuestionSchemaAndTrace({
    required int conversationId,
    required String traceId,
    required String sourceText,
    required List<Map<String, Object?>> questionSchema,
  }) =>
      extractSymptoms(conversationId: conversationId);

  @override
  Future<LocalAiSymptomDraft> extractSymptomsFromExplicitText({
    required int conversationId,
    required String sourceText,
    required List<Map<String, Object?>> questionSchema,
    bool sourceTruncated = false,
  }) async {
    initialSymptomTexts.add(sourceText);
    initialSymptomSchemas.add(questionSchema);
    return initialSymptomDraft ?? const LocalAiSymptomDraft();
  }

  @override
  Future<LocalAiSymptomDraft> extractSymptomsFromExplicitTextWithTrace({
    required int conversationId,
    required String traceId,
    required String sourceText,
    required List<Map<String, Object?>> questionSchema,
    bool sourceTruncated = false,
  }) async {
    initialSymptomTexts.add(sourceText);
    initialSymptomTraceIds.add(traceId);
    initialSymptomSchemas.add(questionSchema);
    return initialSymptomDraft ?? const LocalAiSymptomDraft();
  }

  @override
  Future<LocalAiBaziSlotDraft> extractBaziSlotsWithTrace({
    required String query,
    required Set<String> missingKeys,
    required String traceId,
  }) async {
    baziSlotQueries.add(query);
    baziSlotMissingKeys.add(Set<String>.unmodifiable(missingKeys));
    baziSlotTraceIds.add(traceId);
    return baziSlotDraft ?? const LocalAiBaziSlotDraft(values: {});
  }

  @override
  Future<LocalAiIntentResolution> resolveAssistantIntentWithTrace({
    required String query,
    required List<LocalAiIntentCandidate> candidates,
    required String traceId,
  }) async {
    intentQueries.add(query);
    intentCandidateIds.add(candidates.map((candidate) => candidate.id).toList());
    intentTraceIds.add(traceId);
    return intentResolution;
  }

  @override
  Future<void> restoreConversation({
    required int conversationId,
    required LocalAiTranscriptRestoreResult restore,
    required List<String> userMessages,
    required bool userMessagesTruncated,
  }) async {
    restoredTranscripts.add(restore.transcript);
  }

  @override
  Future<LocalAiModelStatus> getStatus() async {
    statusCalls += 1;
    return _readyStatus;
  }


}

class _NotReadyTextSendService extends _TextSendService {
  @override
  Future<LocalAiModelStatus> getStatus() async {
    statusCalls += 1;
    return const LocalAiModelStatus(
      installed: false,
      fileExists: false,
      ready: false,
      modelPath: '',
      sizeBytes: 0,
      expectedSizeBytes: 3659530240,
      backend: 'not_loaded',
    );
  }
}
class _ToolProposalRouteObserver extends NavigatorObserver {
  Route<dynamic>? toolScreenRoute;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    if (route.settings.name == 'tool-proposal-screen') {
      toolScreenRoute = route;
    }
  }
}

class _StructuredToolProposalService extends _TextSendService {
  _StructuredToolProposalService()
      : super(
          intentResolution: const LocalAiIntentResolution(
            action: LocalAiIntentAction.none,
          ),
        );

  int proposalCalls = 0;
  int resultExplanationCalls = 0;

  @override
  Future<LocalAiReasoningPendingReply> _sendReasoningReply(
    String text, {
    required int conversationId,
    required String requestId,
    required String context,
    required String reasoningContext,
    String? traceId,
    String? attachmentType,
  }) async {
    final separator = reasoningContext.indexOf('\n');
    if (separator < 0) throw StateError('missing reasoning envelope');
    final envelope = jsonDecode(
      reasoningContext.substring(separator + 1),
    ) as Map<String, dynamic>;
    final allowlist = (envelope['actionCapabilityAllowlist'] as List<dynamic>)
        .cast<String>();
    final rankedEvidence = (envelope['rankedEvidence'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    late final Map<String, Object?> payload;
    if (allowlist.isNotEmpty) {
      proposalCalls++;
      payload = {
        'schemaVersion': 1,
        'requestId': requestId,
        'responseKind': 'ACTION_PROPOSAL',
        'status': 'COMPLETED',
        // This untrusted proposal narrative must never be displayed or persisted.
        'segments': ['PRIVATE_MODEL_PROPOSAL_NARRATIVE_MUST_NOT_RENDER'],
        'referencedEvidenceIds': <String>[],
        'unknowns': <String>[],
        'conflicts': <String>[],
        'omittedEvidenceIds': <String>[],
        'actionProposal': {
          'proposalId': 'ui-proposal-001',
          'capabilityId': 'yuxiaji_omen',
          'arguments': <String, String>{},
        },
      };
    } else if (rankedEvidence.any(
      (item) => (item['evidenceId'] as String).startsWith('tool-result-'),
    )) {
      resultExplanationCalls++;
      final toolEvidence = rankedEvidence
          .map((item) => item['evidenceId'] as String)
          .where((id) => id.startsWith('tool-result-'))
          .single;
      payload = {
        'schemaVersion': 1,
        'requestId': requestId,
        'responseKind': 'ANSWER',
        'status': 'COMPLETED',
        'segments': ['基于 App 已验证结果的结构化解释。'],
        'referencedEvidenceIds': [toolEvidence],
        'unknowns': <String>[],
        'conflicts': <String>[],
        'omittedEvidenceIds': <String>[],
      };
    } else {
      return super._sendReasoningReply(
        text,
        conversationId: conversationId,
        requestId: requestId,
        context: context,
        reasoningContext: reasoningContext,
        traceId: traceId,
      );
    }
    final reply = jsonEncode(payload);
    sentConversationIds.add(conversationId);
    sentTexts.add(text);
    if (traceId != null) sentTraceIds.add(traceId);
    sentContexts.add(context);
    structuredReasoningContexts.add(reasoningContext);
    _pendingReasoningReplies[requestId] = reply;
    return LocalAiReasoningPendingReply(
      requestId: requestId,
      reply: reply,
      backend: 'cpu',
      traceId: traceId,
    );
  }
}

class _FailingIntentSelectionService extends _TextSendService {
  @override
  Future<LocalAiIntentResolution> resolveAssistantIntentWithTrace({
    required String query,
    required List<LocalAiIntentCandidate> candidates,
    required String traceId,
  }) async {
    intentQueries.add(query);
    intentCandidateIds.add(candidates.map((candidate) => candidate.id).toList());
    intentTraceIds.add(traceId);
    throw PlatformException(
      code: 'INTENT_CLASSIFICATION_FAILED',
      message: 'intent classification unavailable in test',
    );
  }
}

class _FailingTextSendService extends _TextSendService {
  @override
  Future<LocalAiReasoningPendingReply> _sendReasoningReply(
    String text, {
    required int conversationId,
    required String requestId,
    required String context,
    required String reasoningContext,
    String? traceId,
    String? attachmentType,
  }) async {
    sentTexts.add(text);
    throw PlatformException(
      code: 'NATIVE_SEND_FAILED',
      message: 'native send failed in test',
    );
  }
}

const _releasedStatus = LocalAiModelStatus(
  installed: true,
  fileExists: true,
  ready: false,
  modelPath: '/app/ai_models/gemma-4-E4B-it.litertlm',
  sizeBytes: 3659530240,
  expectedSizeBytes: 3659530240,
  backend: 'not_loaded',
);

class _ModelControlFailureService extends _TextSendService {
  var resetCalls = 0;
  var releaseCalls = 0;

  @override
  Future<LocalAiModelStatus> resetConversation({required int conversationId}) async {
    resetCalls += 1;
    throw PlatformException(
      code: 'RESET_FAILED',
      message: '模拟会话重置失败',
    );
  }

  @override
  Future<LocalAiModelStatus> releaseModel() async {
    releaseCalls += 1;
    throw PlatformException(
      code: 'RELEASE_FAILED',
      message: '模拟模型释放失败',
    );
  }
}

class _ModelControlTeardownFailureService extends _TextSendService {
  var resetCalls = 0;
  var releaseCalls = 0;
  var _status = _readyStatus;

  @override
  Future<LocalAiModelStatus> getStatus() async => _status;

  @override
  Future<LocalAiModelStatus> resetConversation({required int conversationId}) async {
    resetCalls += 1;
    _status = _releasedStatus;
    throw PlatformException(
      code: 'RESET_FAILED_AFTER_TEARDOWN',
      message: '模拟会话重置失败',
    );
  }

  @override
  Future<LocalAiModelStatus> releaseModel() async {
    releaseCalls += 1;
    _status = _releasedStatus;
    throw PlatformException(
      code: 'RELEASE_FAILED_AFTER_TEARDOWN',
      message: '模拟模型释放失败',
    );
  }
}

class _UnknownStatusAfterResetService extends _TextSendService {
  var resetCalls = 0;
  var statusCalls = 0;
  var _statusUnavailable = false;
  var _recoveredNotReady = false;

  @override
  Future<LocalAiModelStatus> getStatus() async {
    statusCalls += 1;
    if (_statusUnavailable) {
      throw StateError('模拟原生状态接口暂不可用');
    }
    return _recoveredNotReady ? _releasedStatus : _readyStatus;
  }

  @override
  Future<LocalAiModelStatus> resetConversation({required int conversationId}) async {
    resetCalls += 1;
    _statusUnavailable = true;
    throw PlatformException(
      code: 'RESET_FAILED_STATUS_UNKNOWN',
      message: '模拟会话重置失败',
    );
  }

  void recoverAsNotReady() {
    _statusUnavailable = false;
    _recoveredNotReady = true;
  }
}

class _PostSendStatusFailureService extends _TextSendService {
  _PostSendStatusFailureService({this.failSend = false});

  final bool failSend;
  var _statusUnavailable = false;

  @override
  Future<LocalAiModelStatus> getStatus() async {
    if (_statusUnavailable) {
      throw StateError('模拟推理后原生状态接口暂不可用');
    }
    return _readyStatus;
  }

  Future<LocalAiReasoningPendingReply> _sendStructured({
    required String text,
    required int conversationId,
    required String requestId,
    required String context,
    required String reasoningContext,
    String? traceId,
  }) async {
    if (failSend) {
      sentTexts.add(text);
      _statusUnavailable = true;
      throw PlatformException(
        code: 'INFERENCE_FAILED',
        message: '模拟本地推理失败',
      );
    }
    responseTextOverride = '本轮回复：$text';
    final pending = traceId == null
        ? await super.sendReasoningMessage(
            text,
            conversationId: conversationId,
            requestId: requestId,
            context: context,
            reasoningContext: reasoningContext,
          )
        : await super.sendReasoningMessageWithTrace(
            text,
            conversationId: conversationId,
            requestId: requestId,
            context: context,
            reasoningContext: reasoningContext,
            traceId: traceId,
          );
    _statusUnavailable = true;
    return pending;
  }

  @override
  Future<LocalAiReasoningPendingReply> sendReasoningMessage(
    String text, {
    required int conversationId,
    required String requestId,
    required String context,
    required String reasoningContext,
    String? sessionStateContext,
    int? sessionStateConversationId,
    bool requiredContext = false,
    bool allowActionProposal = false,
  }) => _sendStructured(
    text: text,
    conversationId: conversationId,
    requestId: requestId,
    context: context,
    reasoningContext: reasoningContext,
  );

  @override
  Future<LocalAiReasoningPendingReply> sendReasoningMessageWithTrace(
    String text, {
    required int conversationId,
    required String requestId,
    required String context,
    required String reasoningContext,
    required String traceId,
    String? sessionStateContext,
    int? sessionStateConversationId,
    bool requiredContext = false,
    bool allowActionProposal = false,
  }) => _sendStructured(
    text: text,
    conversationId: conversationId,
    requestId: requestId,
    context: context,
    reasoningContext: reasoningContext,
    traceId: traceId,
  );

  void recoverAsReady() {
    _statusUnavailable = false;
  }
}

class _PostSendNotReadyStatusService extends _TextSendService {
  _PostSendNotReadyStatusService({required this.failOnTrigger});

  final bool failOnTrigger;
  static const triggerText = '触发原生模型卸载的本轮输入';
  var _notReady = false;

  @override
  Future<LocalAiModelStatus> getStatus() async =>
      _notReady ? _releasedStatus : _readyStatus;

  @override
  Future<LocalAiModelStatus> loadModel() async {
    _notReady = false;
    return _readyStatus;
  }

  @override
  Future<LocalAiReasoningPendingReply> _sendReasoningReply(
    String text, {
    required int conversationId,
    required String requestId,
    required String context,
    required String reasoningContext,
    String? traceId,
    String? attachmentType,
  }) async {
    if (text == triggerText) {
      if (failOnTrigger) {
        sentTexts.add(text);
        _notReady = true;
        throw PlatformException(
          code: 'INFERENCE_FAILED_AFTER_TEARDOWN',
          message: '模拟模型卸载前推理失败',
        );
      }
      responseTextOverride = '模型卸载前生成的回复';
      final pending = await super._sendReasoningReply(
        text,
        conversationId: conversationId,
        requestId: requestId,
        context: context,
        reasoningContext: reasoningContext,
        traceId: traceId,
      );
      _notReady = true;
      return pending;
    }
    return super._sendReasoningReply(
      text,
      conversationId: conversationId,
      requestId: requestId,
      context: context,
      reasoningContext: reasoningContext,
      traceId: traceId,
    );
  }
}

class _ModelControlService extends _TextSendService {
  var resetCalls = 0;
  var releaseCalls = 0;

  @override
  Future<LocalAiModelStatus> resetConversation({required int conversationId}) async {
    resetCalls += 1;
    return _readyStatus;
  }

  @override
  Future<LocalAiModelStatus> releaseModel() async {
    releaseCalls += 1;
    return _releasedStatus;
  }
}

class _DraftTextService extends _TextSendService {
  var extractionCalls = 0;

  @override
  Future<LocalAiSymptomDraft> extractSymptoms({required int conversationId}) async {
    extractionCalls += 1;
    return const LocalAiSymptomDraft(
      mainComplaint: '饭后腹胀',
      duration: '约两周',
      unknowns: ['是否与某种食物有关'],
    );
  }
}

class _CandidateDraftTextService extends _DraftTextService {
  _CandidateDraftTextService(this.candidate);

  final LocalAiSymptomQuestionCandidate candidate;

  LocalAiSymptomDraft _candidateDraft({
    String sourceText = '我饭后腹胀，已经持续约两周。',
  }) => LocalAiSymptomDraft(
        mainComplaint: '饭后腹胀',
        duration: '约两周',
        unknowns: const ['是否与某种食物有关'],
        questionCandidates: [candidate],
        sourceText: sourceText,
      );

  @override
  Future<LocalAiSymptomDraft> extractSymptoms({required int conversationId}) async {
    extractionCalls += 1;
    return _candidateDraft();
  }

  @override
  Future<LocalAiSymptomDraft> extractSymptomsFromExplicitText({
    required int conversationId,
    required String sourceText,
    required List<Map<String, Object?>> questionSchema,
    bool sourceTruncated = false,
  }) async {
    extractionCalls += 1;
    return _candidateDraft();
  }

  @override
  Future<LocalAiSymptomDraft> extractSymptomsFromExplicitTextWithTrace({
    required int conversationId,
    required String traceId,
    required String sourceText,
    required List<Map<String, Object?>> questionSchema,
    bool sourceTruncated = false,
  }) async {
    extractionCalls += 1;
    return _candidateDraft();
  }
}

class _InterviewHandoffHost extends StatefulWidget {
  const _InterviewHandoffHost({required this.service});

  final LocalAiService service;

  @override
  State<_InterviewHandoffHost> createState() => _InterviewHandoffHostState();
}

class _InterviewHandoffHostState extends State<_InterviewHandoffHost> {
  String? returnedSummary;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          TextButton(
            onPressed: () async {
              final summary = await Navigator.of(context).push<String>(
                MaterialPageRoute(
                  builder: (_) => LocalAiInterviewScreen(conversationStore: _store, service: widget.service),
                ),
              );
              if (!mounted || summary == null) return;
              setState(() => returnedSummary = summary);
            },
            child: const Text('打开本地问诊'),
          ),
          if (returnedSummary != null)
            Text(returnedSummary!, key: const ValueKey('returned-summary')),
        ],
      ),
    );
  }
}

class _DelayedHistoryConversationStore extends _MemoryConversationStore {
  final Completer<void> firstReadGate = Completer<void>();

  @override
  Future<List<Map<String, Object?>>> getAssistantMessages({
    required int conversationId,
  }) async {
    if (conversationId == 1) await firstReadGate.future;
    return super.getAssistantMessages(conversationId: conversationId);
  }
}

class _FailOnceTextSendService extends _TextSendService {
  var sendAttempts = 0;

  @override
  Future<LocalAiModelStatus> getStatus() async => _readyStatus;

  @override
  Future<LocalAiReasoningPendingReply> _sendReasoningReply(
    String text, {
    required int conversationId,
    required String requestId,
    required String context,
    required String reasoningContext,
    String? traceId,
    String? attachmentType,
  }) async {
    sendAttempts += 1;
    if (sendAttempts == 1) {
      sentTexts.add(text);
      throw PlatformException(
        code: 'NATIVE_ERROR',
        message: '首次本地推理失败',
      );
    }
    responseTextOverride = '重试成功：$text';
    final pending = await super._sendReasoningReply(
      text,
      conversationId: conversationId,
      requestId: requestId,
      context: context,
      reasoningContext: reasoningContext,
      traceId: traceId,
    );
    responseTextOverride = null;
    return pending;
  }
}

class _TraceFailOnceTextSendService extends _FailOnceTextSendService {
  final attemptedTraceIds = <String>[];
  @override
  Future<LocalAiReasoningPendingReply> sendReasoningMessageWithTrace(
    String text, {
    required int conversationId,
    required String requestId,
    required String context,
    required String reasoningContext,
    required String traceId,
    String? sessionStateContext,
    int? sessionStateConversationId,
    bool requiredContext = false,
    bool allowActionProposal = false,
  }) {
    attemptedTraceIds.add(traceId);
    // The inherited fake records successful Native replies; this list records attempts.
    return super.sendReasoningMessageWithTrace(
      text,
      conversationId: conversationId,
      requestId: requestId,
      context: context,
      reasoningContext: reasoningContext,
      traceId: traceId,
      sessionStateContext: sessionStateContext,
      sessionStateConversationId: sessionStateConversationId,
      requiredContext: requiredContext,
    );
  }
}

class _UnexpectedStatusFailureService extends LocalAiService {
  @override
  Future<LocalAiModelStatus> getStatus() async {
    throw StateError('status response was malformed');
  }
}

AiResolvedTaskModel _localEmbeddingResolved() {
  const fingerprint =
      '2d079ee2f6f066b1f368e8d7c819f55214eaef1d0513b312321901f30ab286fb';
  const revision = '8c9f652b5233a80313d5c848f3656e492cf0397f';
  final asset = AiLocalModelAsset(
    localAssetId: 'embeddinggemma2_text_270m_8c9f652',
    modelIdentifier: 'litert-community/embeddinggemma-2-text-270m-litert-lm',
    taskKind: AiTaskKind.embedding,
    assetSource: 'user_import',
    runtimeAdapterId: AiLocalEmbeddingGatewayAdapter.adapterIdentity,
    modelFormat: AiLocalEmbeddingGatewayAdapter.protocolIdentity,
    privateRelativePath: 'ai_models/embeddinggemma-2-text-270m.litertlm',
    byteLength: 164626432,
    sha256: fingerprint,
    manifestJson: '{}',
    installStatus: 'installed',
    modelRevision: revision,
    tokenizerId: 'embeddinggemma_sentencepiece',
    tokenizerRevision: revision,
    maxInputTokens: 512,
    embeddingDimension: 768,
    embeddingNormalization: 'l2',
    maxBatchItems: 1,
  );
  final model = AiModelConfig(
    modelConfigId: 'model_embeddinggemma2_text_270m_8c9f652',
    displayName: 'EmbeddingGemma 2 Text 270M',
    taskKind: AiTaskKind.embedding,
    runtimeKind: AiRuntimeKind.local,
    modelIdentifier: asset.modelIdentifier,
    localAssetId: asset.localAssetId,
    modelRevision: revision,
    modelFingerprint: fingerprint,
    tokenizerId: asset.tokenizerId,
    tokenizerRevision: revision,
    maxInputTokens: 512,
    embeddingDimension: 768,
    embeddingNormalization: 'l2',
    maxBatchItems: 1,
  );
  return AiResolvedTaskModel(
    requestedTaskKind: AiTaskKind.embedding,
    selectionMode: AiTaskModelSelectionMode.explicit,
    modelConfig: model,
    localAsset: asset,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory screenTestDatabaseDirectory;

  setUpAll(() async {
    sqfliteFfiInit();
    screenTestDatabaseDirectory =
        await Directory.systemTemp.createTemp('local-ai-interview-screen-');
    DatabaseHelper.configureTestDatabase(
      'local-ai-interview-screen.db',
      factory: databaseFactoryFfi,
      directoryPath: screenTestDatabaseDirectory.path,
    );
    // The production app opens its database before constructing the Assistant
    // screen. Prewarm the test database so widget pumpAndSettle measures screen
    // animations rather than the first SQLite schema initialization.
    await DatabaseHelper.instance.database;
  });

  tearDownAll(() async {
    await DatabaseHelper.closeTestDatabase();
    if (await screenTestDatabaseDirectory.exists()) {
      await screenTestDatabaseDirectory.delete(recursive: true);
    }
  });

  setUp(() {
    _store = _MemoryConversationStore();
    LocalAiInterviewScreen.testDefaultCloudTextSelection = false;
    LocalAiInterviewScreen.testDefaultCloudMediaTaskSelection = false;
  });
  const imagePickerChannel = MethodChannel('plugins.flutter.io/image_picker');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    messenger.setMockMethodCallHandler(imagePickerChannel, (_) async => null);
  });

  tearDown(() {
    LocalAiInterviewScreen.testDefaultCloudTextSelection = null;
    LocalAiInterviewScreen.testDefaultCloudMediaTaskSelection = null;
    messenger.setMockMethodCallHandler(imagePickerChannel, null);
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      null,
    );
  });

  testWidgets(
    'settles while the explicit text runtime selection is still being resolved',
    (tester) async {
      final service = _TextSendService();
      final selection = Completer<bool>();
      await tester.pumpWidget(
        MaterialApp(
          home: LocalAiInterviewScreen(
            conversationStore: _store,
            service: service,
            testResolveCloudTextSelection: () => selection.future,
          ),
        ),
      );

      // The persisted selection is deliberately held open. The screen must
      // remain visually stable and must not query Native before the runtime
      // choice is known.
      await tester.pumpAndSettle();
      expect(find.text('正在读取文本任务模型配置…'), findsOneWidget);
      expect(service.statusCalls, 0);

      selection.complete(false);
      await tester.pump();
      await tester.pumpAndSettle();

      expect(service.statusCalls, 1);
      expect(find.text('正在读取文本任务模型配置…'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'App knowledge-base EmbeddingGemma receives only the current user turn, not earlier conversation history',
    (tester) async {
      const previousTurn = '之前我们聊过天气和行程';
      const currentTurn = '中药柴胡的传统功用是什么？';
      final service = _TextSendService();
      final resolved = _localEmbeddingResolved();
      final receivedEmbeddingQueries = <String>[];
      final receivedOriginalQueries = <String>[];
      final retrieval = AiCloudEmbeddingAppRetrieval.forTesting(
        resolveIfConfigured: () async => resolved,
        retrieve: ({
          required requestId,
          required originalQuery,
          required embeddingQuery,
          required queryId,
          required topK,
        }) async {
          receivedEmbeddingQueries.add(embeddingQuery);
          receivedOriginalQueries.add(originalQuery);
          return CandidateEvidenceBatch(
            requestId: requestId,
            originalQuery: originalQuery,
            derivedQueries: [
              DerivedEvidenceQuery(
                queryId: queryId,
                query: embeddingQuery,
                reasons: const ['CURRENT_USER_TEXT'],
              ),
            ],
            status: CandidateEvidenceBatchStatus.missing,
            candidates: const [],
            diagnostics: const ['AI_EMBEDDING_VECTOR_NO_MATCHES'],
          );
        },
      );

      await tester.pumpWidget(MaterialApp(
        home: LocalAiInterviewScreen(
          conversationStore: _store,
          service: service,
          testCloudEmbeddingRetrieval: retrieval,
        ),
      ));
      await tester.pumpAndSettle();

      Future<void> send(String text) async {
        await tester.enterText(find.byType(TextField), text);
        await tester.pump();
        await tester.tap(find.byTooltip('发送'));
        await tester.pumpAndSettle();
      }

      await send(previousTurn);
      expect(service.sentTexts, [previousTurn]);
      await send(currentTurn);

      expect(service.sentTexts, [previousTurn, currentTurn]);
      expect(receivedEmbeddingQueries, [currentTurn]);
      expect(receivedEmbeddingQueries.single, isNot(contains(previousTurn)));
      expect(receivedOriginalQueries, hasLength(1));
      expect(receivedOriginalQueries.single, contains(currentTurn));
      expect(
        receivedOriginalQueries.single,
        currentTurn,
        reason: '?????????????????????? Embedding ??????????',
      );
    },
  );

  testWidgets(
    'sends a text interview turn and renders the local reply',
    (tester) async {
      const markdownReply = '这是 **重点内容**。';
      final service = _TextSendService()
        ..responseTextOverride = markdownReply;

      await tester.pumpWidget(
        MaterialApp(
          home: LocalAiInterviewScreen(conversationStore: _store, service: service),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('录制语音（最长 30 秒）'), findsNothing);
      expect(find.byTooltip('停止录音'), findsNothing);
      expect(find.text('正在录音，最长 30 秒…'), findsNothing);
      expect(find.textContaining('语音已录制'), findsNothing);

      await tester.enterText(
        find.byType(TextField),
        '我最近三天偶尔头痛，睡眠后会缓解。',
      );
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();

      expect(service.sentTexts, ['我最近三天偶尔头痛，睡眠后会缓解。']);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      await tester.drag(find.byType(ListView), const Offset(0, -800));
      await tester.pumpAndSettle();
      expect(_assistantMarkdown(markdownReply), findsOneWidget);
      final markdownWidget =
          tester.widget<MarkdownBody>(_assistantMarkdown(markdownReply));
      expect(markdownWidget.selectable, isTrue);
      final renderedSelectableText = tester
          .widgetList<SelectableText>(
            find.descendant(
              of: _assistantMarkdown(markdownReply),
              matching: find.byType(SelectableText),
            ),
          )
          .map((widget) => widget.textSpan?.toPlainText() ?? widget.data ?? '')
          .join();
      expect(renderedSelectableText, contains('重点内容'));
      expect(renderedSelectableText, isNot(contains('**')));
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      expect(find.byType(LinearProgressIndicator), findsNothing);
    },
  );

  testWidgets('自然语言诊断请求先确认自述候选，再调用同一规则问诊控制器', (tester) async {
    const query = '最近三天头痛，昨晚睡觉时醒了两次，帮我诊断一下什么问题？';
    const answer = '半夜1-3点醒';
    final service = _TextSendService(
      initialSymptomDraft: const LocalAiSymptomDraft(
        mainComplaint: '头痛',
        questionCandidates: [
          LocalAiSymptomQuestionCandidate(
            questionId: 'sleep',
            question: '【九问睡眠】晚上能一觉到天亮吗？几点醒？',
            answer: answer,
            evidence: '醒了两次',
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          conversationStore: _store,
          service: service,
          imagePicker: _EmptyLocalAiImagePicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), query);
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(find.text('先核对你刚才的描述'), findsOneWidget);
    expect(service.initialSymptomTexts, [query]);
    expect(
      service.initialSymptomSchemas.single.any(
        (item) =>
            item['id'] == 'sleep' &&
            (item['options'] as List).contains(answer),
      ),
      isTrue,
      reason: 'Native 提取必须使用 App 当前 DiagnosticEngine 的题目和原选项',
    );

    final reviewChecks = find.byType(CheckboxListTile);
    expect(reviewChecks, findsNWidgets(2));
    await tester.tap(reviewChecks.first);
    await tester.pumpAndSettle();
    await tester.tap(reviewChecks.last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认并开始规则问诊'));
    await tester.pumpAndSettle();

    final saved = await _waitForTcmInterviewTaskState(
      tester,
      expectedPendingPromptId: 'temperature',
    );
    expect(saved, isNotNull);
    expect(saved!.pendingConfirmedTenAnswers, {'sleep': answer});
    expect(
      saved.snapshot.answers.containsKey('sleep'),
      isFalse,
      reason: '用户虽确认了候选，但在规则引擎轮到该题前不能提前写入答案',
    );
    expect(
      saved.transcript.any((message) => message.text.contains(query)),
      isTrue,
    );
  });

  testWidgets('规则辨证问题和答案留在统一助手时间线并持久化', (tester) async {
    final service = _TextSendService();
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: _store,
          service: service,
          imagePicker: _EmptyLocalAiImagePicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '开始规则问诊');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    final state = await _waitForTcmInterviewTaskState(
      tester,
      expectedPendingPromptId: 'temperature',
    );
    expect(state, isNotNull, reason: '规则问诊启动后必须持久化任务快照；created=${_store._conversations.keys.toList()}，createCalls=${_store.createConversationCalls}，taskWrites=${_store.taskStateSaveCalls}，stateIds=${_store._taskStates.keys.toList()}');
    final savedState = state!;
    expect(savedState.status, 'in_progress');
    expect(savedState.pendingPromptId, 'temperature');
    expect(savedState.pendingPromptText, contains('寒热感觉'));
    expect(find.textContaining('辨病辨证由 App 现有规则执行'), findsOneWidget);
    expect(
      savedState.transcript.any((message) => message.text.contains('开始规则问诊')),
      isTrue,
    );
    expect(service.sentTexts, isEmpty);

    await tester.drag(find.byType(ListView).last, const Offset(0, -700));
    await tester.pumpAndSettle();
    await tester.tap(find.text(savedState.pendingOptions.first).last);
    await tester.pumpAndSettle();

    final afterTemperature = await _waitForTcmInterviewTaskState(
      tester,
      expectedPendingPromptId: 'tongue_pulse',
    );
    expect(afterTemperature, isNotNull, reason: '寒热答案提交后必须持久化任务快照');
    final savedAfterTemperature = afterTemperature!;
    expect(savedAfterTemperature.pendingPromptId, 'tongue_pulse');
    expect(savedAfterTemperature.pendingPromptText, contains('舌象和脉象'));

    await tester.drag(find.byType(ListView).last, const Offset(0, -700));
    await tester.pumpAndSettle();
    await tester.tap(find.text('跳过，直接问诊').last);
    await tester.pumpAndSettle();

    final afterSkip = await _waitForTcmInterviewTaskState(
      tester,
      expectedPendingPromptId: 'ten:',
      expectedPromptIdStartsWith: true,
    );
    expect(afterSkip, isNotNull, reason: '跳过舌脉后必须持久化问诊进度');
    final savedAfterSkip = afterSkip!;
    expect(savedAfterSkip.pendingPromptId, startsWith('ten:'));
    expect(service.sentTexts, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('规则引擎完成且消息与任务快照持久化后自动由 AI 解释结果',
      (tester) async {
    final adapter = TcmInterviewAdapter();
    adapter.answerTemperature('fever_chills');
    adapter.answerTonguePulse(
      tongueCoating: '薄白',
      tongueShape: '淡白',
      primaryPulse: '数',
    );
    adapter.answerFollowUp('pulse_cross_drink', '口渴，喜热饮');
    adapter.answerFollowUp('pulse_cross_urine', '清长色淡');
    final pending = adapter.pulseTongueCrossChecks.singleWhere(
      (prompt) => prompt.id == 'pulse_cross_limbs',
    );

    const taskId = 'verified-diagnosis-auto-interpretation';
    final taskState = TcmInterviewTaskState(
      taskId: taskId,
      snapshot: adapter.createSnapshot(),
      status: 'in_progress',
      pendingPromptId: 'followup:${pending.id}',
      pendingPromptText: pending.question,
      pendingOptions: pending.options,
      transcript: [
        const TcmInterviewTaskMessage(
          text: '开始规则问诊',
          isUser: true,
        ),
        TcmInterviewTaskMessage(
          text: pending.question,
          isUser: false,
        ),
      ],
      updatedAt: DateTime.now().toUtc(),
    );
    final store = _MemoryConversationStore();
    final conversationId = await store.createAssistantConversation(
      title: '待完成的规则问诊',
      mode: 'unified',
    );
    await store.saveAssistantMessage(
      conversationId: conversationId,
      role: 'user',
      content: '开始规则问诊',
      metadata: const AssistantMessageMetadata(
        mode: 'consultation',
        tcmTaskId: taskId,
        replayable: true,
      ).encode(),
    );
    await store.saveAssistantMessage(
      conversationId: conversationId,
      role: 'assistant',
      content: pending.question,
      metadata: const AssistantMessageMetadata(
        mode: 'consultation',
        tcmTaskId: taskId,
        replayable: false,
      ).encode(),
    );
    await store.saveTcmInterviewTaskState(
      conversationId: conversationId,
      state: taskState,
    );

    final service = _TextSendService();
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: store,
          service: service,
          imagePicker: _EmptyLocalAiImagePicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('历史对话'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('待完成的规则问诊'));
    await tester.pumpAndSettle();

    expect(service.sentTexts, isEmpty,
        reason: '恢复未完成问诊不应把尚未完成的内容交给 AI 作为诊断结果');
    final finalAnswer = find.text('偏冷').last;
    await tester.ensureVisible(finalAnswer);
    await tester.tap(finalAnswer);
    await tester.pumpAndSettle();

    final completedState = await store.getTcmInterviewTaskState(
      conversationId: conversationId,
    );
    expect(completedState?.status, 'completed');
    expect(
      completedState?.completedDiagnosis,
      isNotNull,
      reason: '解释触发前必须先得到 DiagnosticEngine 的真实结构化结果',
    );
    expect(service.sentTexts, hasLength(1));
    expect(service.sentTexts.single, contains('完整解释'));
    expect(service.sentTexts.single, contains('六经'));
    expect(service.sentTexts.single, contains('每个诊断性陈述都必须能够对应本轮 App 规则结果'));
    expect(service.sentContexts.single, contains('当前角色：问诊助手'));
    expect(
      find.textContaining('已收到你的描述：'),
      findsOneWidget,
    );

    final savedMessages = await store.getAssistantMessages(
      conversationId: conversationId,
    );
    final interpretation = AssistantMessageMetadata.decode(
      savedMessages.last['metadata'] as String,
    );
    expect(savedMessages.last['role'], 'assistant');
    expect(interpretation.toolId, 'structured_diagnosis');
    expect(interpretation.toolStatus, 'SUCCEEDED');
    expect(
      interpretation.sourceIds,
      contains('local-engine:diagnostic-engine'),
    );
    expect(interpretation.traceId, isNull,
        reason: 'TRACE 默认关闭时不生成 trace_id');
    expect(tester.takeException(), isNull);
  });

  testWidgets('结构化问诊批量消息保存失败时不留半轮并标记 persistence FAILED',
      (tester) async {
    const traceId = '61616161616161616161616161616161';
    final events = <AiTraceEvent>[];
    final recorder = AiTraceRecorder(
      enabled: true,
      writer: (event) async => events.add(event),
      idFactory: () => traceId,
      clock: () => DateTime(2026, 11, 12, 15),
    );
    _store.failNextMessageBatch = true;
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: _store,
          service: _TextSendService(),
          imagePicker: _EmptyLocalAiImagePicker(),
          traceRecorder: recorder,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '开始规则问诊');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    final conversationId = _store._conversations.keys.single;
    expect(_store._messages[conversationId], isEmpty);
    expect(_store._taskStates[conversationId]?.pendingPromptId, 'temperature');
    expect(
      find.text('规则问诊消息未能完整保存，当前页面仍保留内容；历史记录可能不完整，请核实后再继续。'),
      findsOneWidget,
    );
    final persistence = events
        .where((event) =>
            event.traceId == traceId &&
            event.stage == AiTraceStage.persistence)
        .single;
    expect(persistence.status, AiTraceStatus.failed);
    expect(persistence.errorCode, 'PERSISTENCE_FAILED');
    final persistedState = events
        .where((event) =>
            event.traceId == traceId &&
            event.stage == AiTraceStage.persistedState)
        .single;
    expect(persistedState.status, AiTraceStatus.succeeded);
    expect(
      events
          .where((event) =>
              event.traceId == traceId &&
              event.stage == AiTraceStage.finalRender)
          .single
          .status,
      AiTraceStatus.succeeded,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('结构化问诊消息已保存但任务快照失败时分别标记 persistence 和 persistedState',
      (tester) async {
    const traceId = '62626262626262626262626262626262';
    final events = <AiTraceEvent>[];
    final recorder = AiTraceRecorder(
      enabled: true,
      writer: (event) async => events.add(event),
      idFactory: () => traceId,
      clock: () => DateTime(2026, 11, 12, 16),
    );
    _store.failNextTaskStateSave = true;
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: _store,
          service: _TextSendService(),
          imagePicker: _EmptyLocalAiImagePicker(),
          traceRecorder: recorder,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '开始规则问诊');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    final conversationId = _store._conversations.keys.single;
    expect(_store._messages[conversationId], isNotEmpty);
    expect(_store._messages[conversationId]!.first['content'], '开始规则问诊');
    expect(_store._taskStates[conversationId], isNull);
    expect(
      find.text('问诊消息已保存，但进度快照保存失败；重新进入历史记录时可能无法恢复到当前步骤，请核实后再继续。'),
      findsOneWidget,
    );

    final persistence = events
        .where((event) =>
            event.traceId == traceId &&
            event.stage == AiTraceStage.persistence)
        .single;
    expect(persistence.status, AiTraceStatus.succeeded);
    expect(persistence.errorCode, isNull);

    final persistedState = events
        .where((event) =>
            event.traceId == traceId &&
            event.stage == AiTraceStage.persistedState)
        .single;
    expect(persistedState.status, AiTraceStatus.failed);
    expect(persistedState.errorCode, 'TASK_STATE_PERSISTENCE_FAILED');
    expect(
      events
          .where((event) =>
              event.traceId == traceId &&
              event.stage == AiTraceStage.finalRender)
          .single
          .status,
      AiTraceStatus.succeeded,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('结构化问诊启动与每次选项回答分别关联 TRACE 和消息 metadata',
      (tester) async {
    const startTraceId = '11111111111111111111111111111111';
    const answerTraceId = '22222222222222222222222222222222';
    final traceIds = [startTraceId, answerTraceId];
    final events = <AiTraceEvent>[];
    final recorder = AiTraceRecorder(
      enabled: true,
      writer: (event) async => events.add(event),
      idFactory: () => traceIds.removeAt(0),
      clock: () => DateTime(2026, 11, 12, 15),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: _store,
          service: _TextSendService(),
          imagePicker: _EmptyLocalAiImagePicker(),
          traceRecorder: recorder,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '开始规则问诊');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    final initial = await _waitForTcmInterviewTaskState(
      tester,
      expectedPendingPromptId: 'temperature',
    );
    expect(initial, isNotNull);
    final conversation = (await _store.getAssistantConversations()).single;
    final initialMessages = await _store.getAssistantMessages(
      conversationId: conversation['id'] as int,
    );
    expect(initialMessages, isNotEmpty);
    expect(
      initialMessages.every(
        (message) =>
            AssistantMessageMetadata.decode(
              message['metadata'] as String,
            ).traceId ==
            startTraceId,
      ),
      isTrue,
    );

    await tester.tap(find.text('发热 + 怕冷').last);
    await tester.pumpAndSettle();
    final afterAnswer = await _waitForTcmInterviewTaskState(
      tester,
      conversationId: conversation['id'] as int,
      expectedPendingPromptId: 'tongue_pulse',
    );
    expect(afterAnswer, isNotNull);

    final allMessages = await _store.getAssistantMessages(
      conversationId: conversation['id'] as int,
    );
    expect(
      allMessages.skip(initialMessages.length).every(
        (message) =>
            AssistantMessageMetadata.decode(
              message['metadata'] as String,
            ).traceId ==
            answerTraceId,
      ),
      isTrue,
    );
    for (final traceId in [startTraceId, answerTraceId]) {
      final stages = events
          .where((event) => event.traceId == traceId)
          .map((event) => event.stage);
      expect(stages, containsAll([
        AiTraceStage.input,
        AiTraceStage.route,
        AiTraceStage.dispatch,
        AiTraceStage.businessExecution,
        AiTraceStage.persistence,
        AiTraceStage.persistedState,
        AiTraceStage.presentation,
        AiTraceStage.finalRender,
      ]));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('问诊进行中可独立查看只读脏腑证据，不等待辨证结果', (tester) async {
    final service = _TextSendService();
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: _store,
          service: service,
          imagePicker: _EmptyLocalAiImagePicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '开始规则问诊');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    final initialState = await _waitForTcmInterviewTaskState(
      tester,
      expectedPendingPromptId: 'temperature',
    );
    expect(initialState, isNotNull);
    await tester.tap(find.text('发热 + 怕冷').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('问诊证据'));
    await tester.pumpAndSettle();

    expect(find.text('脏腑证据（只读）'), findsOneWidget);
    expect(find.text('寒热辨经'), findsOneWidget);
    expect(find.text('发热 + 怕冷'), findsWidgets);
    expect(find.textContaining('脏腑归属：MISSING'), findsOneWidget);
    expect(
      find.textContaining('不进行脏腑归属、诊断或方剂计算'),
      findsOneWidget,
    );
    expect(find.text('辨证结果'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('统一对话舌脉输入将主脉与兼脉写入引擎快照', (tester) async {
    final service = _TextSendService();
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: _store,
          service: service,
          imagePicker: _EmptyLocalAiImagePicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '开始规则问诊');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    final initialState = await _waitForTcmInterviewTaskState(
      tester,
      expectedPendingPromptId: 'temperature',
    );
    expect(initialState, isNotNull, reason: '舌脉 UI 测试未找到初始快照；created=${_store._conversations.keys.toList()}，createCalls=${_store.createConversationCalls}，taskWrites=${_store.taskStateSaveCalls}，stateIds=${_store._taskStates.keys.toList()}');
    await tester.drag(find.byType(ListView).last, const Offset(0, -700));
    await tester.pumpAndSettle();
    await tester.tap(find.text(initialState!.pendingOptions.first).last);
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView).last, const Offset(0, -700));
    await tester.pumpAndSettle();
    await tester.tap(find.text('选择舌诊脉诊').last);
    await tester.pumpAndSettle();

    // 主脉浮不与薄白/淡白舌象触发该冲突；由兼脉数单独触发，
    // 用于验证 UI → SQLite 快照 → DiagnosticEngine 的真实输入链。
    await tester.tap(find.text('薄白').last);
    await tester.tap(find.text('淡白').last);
    await tester.tap(find.widgetWithText(FilterChip, '浮').first);
    await tester.pumpAndSettle();
    final secondaryPulseChip = find.widgetWithText(FilterChip, '数').last;
    await tester.tap(secondaryPulseChip);
    await tester.pumpAndSettle();
    expect(tester.widget<FilterChip>(secondaryPulseChip).selected, isTrue);
    await tester.tap(find.text('确认').last);
    await tester.pumpAndSettle();

    final savedState = await _waitForTcmInterviewTaskState(
      tester,
      expectedPendingPromptId: 'ten:',
      expectedPromptIdStartsWith: true,
    );
    expect(savedState, isNotNull);
    expect(savedState!.snapshot.tongueCoating, '薄白');
    expect(savedState.snapshot.tongueShape, '淡白');
    expect(savedState.snapshot.pulseType, '浮');
    expect(savedState.snapshot.pulseTypeSecondary, '数');

    final restoredEngine = DiagnosticEngine()
      ..restoreSnapshot(savedState.snapshot);
    final engineFollowUpKeys = restoredEngine
        .getPulseTongueFollowUpQuestions()
        .map((question) => question.key)
        .toSet();
    expect(
      engineFollowUpKeys,
      containsAll(['pulse_cross_drink', 'pulse_cross_urine', 'pulse_cross_limbs']),
      reason: '兼脉数应从统一对话 UI 经持久化快照进入引擎交叉核验',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('统一问诊完成十问后仍会追问尚未核实的脉舌少阳冲突', (tester) async {
    final service = _TextSendService();
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: _store,
          service: service,
          imagePicker: _EmptyLocalAiImagePicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> tapOption(String option) async {
      final lists = find.byType(ListView);
      if (lists.evaluate().isNotEmpty) {
        await tester.drag(lists.last, const Offset(0, -700));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
    }

    Future<TcmInterviewTaskState?> waitForPromptChange(
      String previousPromptId,
    ) async {
      for (var attempt = 0; attempt < 40; attempt++) {
        final ids = _store._conversations.keys.toList(growable: false).reversed;
        for (final id in ids) {
          final candidate =
              await _store.getTcmInterviewTaskState(conversationId: id);
          if (candidate != null &&
              candidate.pendingPromptId != previousPromptId) {
            return candidate;
          }
        }
        await tester.pump(const Duration(milliseconds: 10));
      }
      return null;
    }

    await tester.enterText(find.byType(TextField), '开始规则问诊');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    final initial = await _waitForTcmInterviewTaskState(
      tester,
      expectedPendingPromptId: 'temperature',
    );
    expect(initial, isNotNull);
    await tapOption('发热 + 怕冷');

    final tonguePrompt = await _waitForTcmInterviewTaskState(
      tester,
      expectedPendingPromptId: 'tongue_pulse',
    );
    expect(tonguePrompt, isNotNull);
    await tapOption('选择舌诊脉诊');
    await tester.tap(find.text('白厚').last);
    await tester.tap(find.text('淡白').last);
    await tester.tap(find.widgetWithText(FilterChip, '弦').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认').last);
    await tester.pumpAndSettle();

    var state = await _waitForTcmInterviewTaskState(
      tester,
      expectedPendingPromptId: 'ten:',
      expectedPromptIdStartsWith: true,
    );
    expect(state, isNotNull);
    var answeredTenQuestions = 0;
    while (state!.pendingPromptId?.startsWith('ten:') == true) {
      final promptId = state.pendingPromptId!;
      final questionId = promptId.substring('ten:'.length);
      final option = switch (questionId) {
        'gender' => '男',
        'temperature' => '手脚冰冷（阴·阳虚）',
        'pulse' => '没摸过/不清楚',
        _ => state.pendingOptions.first,
      };
      expect(state.pendingOptions, contains(option), reason: promptId);
      await tapOption(option);
      final next = await waitForPromptChange(promptId);
      expect(next, isNotNull, reason: '问诊没有离开 $promptId');
      state = next;
      answeredTenQuestions += 1;
      expect(answeredTenQuestions, lessThanOrEqualTo(12));
    }

    expect(state.pendingPromptId, 'zhenjia');
    await tapOption('没有/跳过');

    final conflictPrompt = await _waitForTcmInterviewTaskState(
      tester,
      expectedPendingPromptId: 'followup:pulse_cross_shaoyang',
    );
    expect(conflictPrompt, isNotNull);
    expect(
      conflictPrompt!.transcript.any(
        (message) => message.text.contains('少阳相关问诊线索'),
      ),
      isTrue,
    );

    await tapOption('不清楚');
    TcmInterviewTaskState? completed;
    for (var attempt = 0; attempt < 40; attempt++) {
      for (final id in _store._conversations.keys.toList(growable: false)) {
        final candidate =
            await _store.getTcmInterviewTaskState(conversationId: id);
        if (candidate?.status == 'completed') {
          completed = candidate;
          break;
        }
      }
      if (completed != null) break;
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(completed, isNotNull);
    expect(
      completed!.snapshot.answers['pulse_cross_shaoyang_answered'],
      isTrue,
    );
    expect(completed.snapshot.answers['dry_throat'], isNull);
    expect(completed.completedDiagnosis, isNotNull);
    expect(service.sentTexts, hasLength(1));
    expect(service.sentTexts.single, contains('完整解释'));
    expect(service.sentTexts.single, contains('不重新执行辨证'));
    expect(
      service.sentContexts.single,
      contains('当前角色：问诊助手'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('问诊助手把本地中医知识作为参考上下文传给模型', (tester) async {
    final service = _TextSendService();
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: _store,
          service: service,
          imagePicker: _EmptyLocalAiImagePicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '我最近三天口苦，胸闷');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(service.sentTexts, ['我最近三天口苦，胸闷']);
    expect(service.sentConversationIds, hasLength(1));
    final sentConversationId = service.sentConversationIds.single;
    expect(sentConversationId, greaterThan(0));
    expect(
      _store._conversations,
      contains(sentConversationId),
      reason: 'Native 发送必须绑定本轮实际创建的持久化会话',
    );
    expect(service.sentContexts, hasLength(1));
    expect(service.sentContexts.single, contains('当前角色：问诊助手'));
    expect(service.sentContexts.single, contains('App 本地知识库'));
    expect(service.sentContexts.single, contains('诊断性陈述必须能追溯到 App 本地知识库条目'));
    expect(service.sentContexts.single, contains('不得向用户输出 sourceId、evidenceId、路径或内部编号'));
    expect(service.sentContexts.single, contains('结合本轮本地知识库实际命中的条目解释规则结果'));
    expect(service.sentContexts.single, contains('必须区分 App 规则结果、检索资料和 AI 解释'));
    expect(service.structuredReasoningContexts, hasLength(1));
    final consultationRequest = jsonDecode(
      service.structuredReasoningContexts.single.split('\n').skip(1).join('\n'),
    ) as Map<String, dynamic>;
    expect(consultationRequest['mode'], 'consultation');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'warns the user when symptom source history was truncated',
    (tester) async {
      final service = _SourceTruncatedSymptomsService();

      await tester.pumpWidget(
        MaterialApp(home: LocalAiInterviewScreen(conversationStore: _store, service: service)),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '我较早的头痛描述');
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('整理本次症状'));
      await tester.pumpAndSettle();

      expect(find.text('记录范围不完整：较早或超长的输入可能未包含在本次整理中。请补充遗漏内容并逐项核对，不要把未显示的信息理解为你没有相关症状。'), findsOneWidget);
      expect(find.text('确认这份整理'), findsOneWidget);
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认这份整理'));
      await tester.pumpAndSettle();

      expect(find.text('已核对的用户自述'), findsOneWidget);
      expect(find.text('记录范围不完整：较早或超长的输入可能未包含在本次整理中。请补充遗漏内容并逐项核对，不要把未显示的信息理解为你没有相关症状。'), findsOneWidget);
    },
  );
  testWidgets(
    'explains missing draft when the source history was truncated',
    (tester) async {
      final service = _SourceTruncatedEmptySymptomsService();

      await tester.pumpWidget(
        MaterialApp(home: LocalAiInterviewScreen(conversationStore: _store, service: service)),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '此前描述过的症状');
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('整理本次症状'));
      await tester.pumpAndSettle();

      expect(
        find.text('原始输入记录曾被裁剪，但本次未提取到可核对内容。请补充遗漏描述后重新整理。'),
        findsOneWidget,
      );
      expect(find.text('核对症状整理'), findsNothing);
    },
  );
  testWidgets(
    'reset conversation clears prior turns and keeps the model loaded',
    (tester) async {
      final service = _ModelControlService();
      const userText = '上一轮问诊内容';

      await tester.pumpWidget(
        MaterialApp(home: LocalAiInterviewScreen(conversationStore: _store, service: service)),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), userText);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();

      expect(
        _assistantMarkdown('已收到你的描述：$userText'),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('重新开始对话'));
      await tester.pumpAndSettle();

      expect(service.resetCalls, 1);
      expect(
        find.byWidgetPredicate(
          (widget) => widget is SelectableText && widget.data == userText,
        ),
        findsNothing,
      );
      expect(
        _assistantMarkdown('已收到你的描述：$userText'),
        findsNothing,
      );
      expect(
        _assistantMarkdown('我们重新开始。先说说这次最想了解的身体情况。'),
        findsOneWidget,
      );
      expect(find.byTooltip('释放模型内存'), findsOneWidget);
    },
  );

  testWidgets(
    'all history budget eviction shows a context boundary notice and persists the state',
    (tester) async {
      final service = _TextSendService()
        ..historyBudgetState = LocalAiHistoryBudgetState.allHistoryEvicted
        ..historyKeptTurns = 0;
      const userText = '上一轮问诊内容';

      await tester.pumpWidget(
        MaterialApp(home: LocalAiInterviewScreen(conversationStore: _store, service: service)),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), userText);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();

      expect(_assistantMarkdown('已收到你的描述：$userText'), findsOneWidget);
      expect(
        find.text(
          '本轮此前的完整对话历史因本地模型输入预算未能带入，本次回答未参考这些历史轮次；'
          '历史记录仍完整保留在 App 中。',
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('assistant-context-boundary-notice')),
        findsOneWidget,
      );
      final conversationId = _store._conversations.keys.single;
      final assistantRow = _store._messages[conversationId]!
          .firstWhere((row) => row['role'] == 'assistant');
      final metadata = AssistantMessageMetadata.decode(
        assistantRow['metadata'] as String,
      );
      expect(metadata.historyBudgetState, 'ALL_HISTORY_EVICTED');
      expect(metadata.historyKeptTurns, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'partial history budget eviction names the retained turn count without leaking content',
    (tester) async {
      final service = _TextSendService()
        ..historyBudgetState = LocalAiHistoryBudgetState.partialHistoryKept
        ..historyKeptTurns = 2;
      const userText = '上一轮问诊内容';

      await tester.pumpWidget(
        MaterialApp(home: LocalAiInterviewScreen(conversationStore: _store, service: service)),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), userText);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          '本轮因本地模型输入预算，仅带入最近 2 轮完整对话历史，'
          '更早的轮次未参与本次回答；历史记录仍完整保留在 App 中。',
        ),
        findsOneWidget,
      );
      final conversationId = _store._conversations.keys.single;
      final assistantRow = _store._messages[conversationId]!
          .firstWhere((row) => row['role'] == 'assistant');
      final metadata = AssistantMessageMetadata.decode(
        assistantRow['metadata'] as String,
      );
      expect(metadata.historyBudgetState, 'PARTIAL_HISTORY_KEPT');
      expect(metadata.historyKeptTurns, 2);
    },
  );

  testWidgets(
    'full history retention and missing Native state show no boundary notice',
    (tester) async {
      final service = _TextSendService()
        ..historyBudgetState = LocalAiHistoryBudgetState.fullHistoryKept
        ..historyKeptTurns = 3;
      const userText = '上一轮问诊内容';

      await tester.pumpWidget(
        MaterialApp(home: LocalAiInterviewScreen(conversationStore: _store, service: service)),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), userText);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();

      expect(_assistantMarkdown('已收到你的描述：$userText'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('assistant-context-boundary-notice')),
        findsNothing,
      );
    },
  );

  testWidgets('rechecks Native status when a retained assistant screen becomes active', (tester) async {
    final service = _TextSendService();
    var isActive = false;

    await tester.pumpWidget(MaterialApp(
      home: StatefulBuilder(
        builder: (context, setState) => Scaffold(
          body: Column(
            children: [
              Expanded(
                child: LocalAiInterviewScreen(
                  isActive: isActive,
                  conversationStore: _store,
                  service: service,
                ),
              ),
              TextButton(
                onPressed: () => setState(() => isActive = true),
                child: const Text('activate assistant'),
              ),
            ],
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final initialStatusReads = service.statusCalls;
    expect(initialStatusReads, greaterThan(0));

    await tester.tap(find.text('activate assistant'));
    await tester.pumpAndSettle();

    expect(service.statusCalls, greaterThan(initialStatusReads));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'release model clears prior turns and returns the UI to the unloaded state',
    (tester) async {
      final service = _ModelControlService();
      const userText = '本轮不再保留的内容';

      await tester.pumpWidget(
        MaterialApp(home: LocalAiInterviewScreen(conversationStore: _store, service: service)),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), userText);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('释放模型内存'));
      await tester.pumpAndSettle();

      expect(service.releaseCalls, 1);
      expect(
        find.byWidgetPredicate(
          (widget) => widget is SelectableText && widget.data == userText,
        ),
        findsNothing,
      );
      expect(
        _assistantMarkdown('模型已释放，设备内存已归还。再次使用时可重新加载。'),
        findsOneWidget,
      );
      expect(find.textContaining('Gemma 4 E4B 已导入'), findsOneWidget);
      // The 'imported but not running' banner must stay recoverable without a
      // restart, which would unload E4B again and repeat the stale state.
      expect(
        find.byKey(const ValueKey('recheck-local-model-status')),
        findsOneWidget,
      );
      expect(find.byTooltip('释放模型内存'), findsNothing);
    },
  );

  testWidgets(
    'keeps the active conversation when reset fails and reports the error',
    (tester) async {
      final service = _ModelControlFailureService();
      const userText = '重置失败时应保留的对话';

      await tester.pumpWidget(
        MaterialApp(home: LocalAiInterviewScreen(conversationStore: _store, service: service)),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), userText);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('重新开始对话'));
      await tester.pumpAndSettle();

      expect(service.resetCalls, 1);
      expect(find.text('模拟会话重置失败'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) => widget is SelectableText && widget.data == userText,
        ),
        findsOneWidget,
      );
      expect(find.byTooltip('重新开始对话'), findsOneWidget);
    },
  );

  testWidgets(
    'keeps the active model state when release fails and reports the error',
    (tester) async {
      final service = _ModelControlFailureService();
      const userText = '释放失败时应保留的对话';

      await tester.pumpWidget(
        MaterialApp(home: LocalAiInterviewScreen(conversationStore: _store, service: service)),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), userText);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('释放模型内存'));
      await tester.pumpAndSettle();

      expect(service.releaseCalls, 1);
      expect(find.text('模拟模型释放失败'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) => widget is SelectableText && widget.data == userText,
        ),
        findsOneWidget,
      );
      expect(find.byTooltip('释放模型内存'), findsOneWidget);
    },
  );

  testWidgets(
    'clears stale conversation when reset fails after native teardown',
    (tester) async {
      final service = _ModelControlTeardownFailureService();
      const userText = '原生会话失效后不应继续显示的历史';

      await tester.pumpWidget(
        MaterialApp(home: LocalAiInterviewScreen(conversationStore: _store, service: service)),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), userText);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
      expect(find.textContaining(userText), findsWidgets);

      await tester.tap(find.byTooltip('重新开始对话'));
      await tester.pumpAndSettle();

      expect(service.resetCalls, 1);
      expect(find.text('模拟会话重置失败'), findsOneWidget);
      expect(find.textContaining(userText), findsNothing);
      expect(
        find.text('会话重置失败，原生会话已关闭。请重新加载模型后重新开始。'),
        findsOneWidget,
      );
      expect(find.byTooltip('重新开始对话'), findsNothing);
      expect(find.byTooltip('释放模型内存'), findsNothing);
    },
  );

  testWidgets(
    'clears stale conversation when release fails after native teardown',
    (tester) async {
      final service = _ModelControlTeardownFailureService();
      const userText = '模型释放后不应继续显示的历史';

      await tester.pumpWidget(
        MaterialApp(home: LocalAiInterviewScreen(conversationStore: _store, service: service)),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), userText);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
      expect(find.textContaining(userText), findsWidgets);

      await tester.tap(find.byTooltip('释放模型内存'));
      await tester.pumpAndSettle();

      expect(service.releaseCalls, 1);
      expect(find.text('模拟模型释放失败'), findsOneWidget);
      expect(find.textContaining(userText), findsNothing);
      expect(
        find.text('释放操作发生错误，但原生模型运行态已清空。重新加载后可继续使用。'),
        findsOneWidget,
      );
      expect(find.byTooltip('释放模型内存'), findsNothing);
    },
  );
  testWidgets(
    'disables local AI actions when native status cannot be verified',
    (tester) async {
      final service = _UnknownStatusAfterResetService();
      const userText = '状态未知时必须保留但不能继续使用的历史';

      await tester.pumpWidget(
        MaterialApp(
          home: LocalAiInterviewScreen(conversationStore: _store,
            service: service,
            imagePicker: _EmptyLocalAiImagePicker(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // 首次模型状态查询是异步的；必须等到 ready UI 出现后再发送，
      // 否则测试可能只触发“模型未加载”的提示，根本没有执行 sendMessage。
      for (var attempt = 0;
          attempt < 50 && find.byTooltip('释放模型内存').evaluate().isEmpty;
          attempt++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(find.byTooltip('释放模型内存'), findsOneWidget);
      await tester.enterText(find.byType(TextField), userText);
      await tester.pump();
      final sendButton = find.ancestor(
        of: find.byTooltip('发送'),
        matching: find.byType(IconButton),
      );
      expect(tester.widget<IconButton>(sendButton).onPressed, isNotNull);
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
      // 等待本轮推理、持久化和发送后的原生状态回读完成，避免在异步窗口内
      // 点击被忙碌锁禁用的重置按钮。
      for (var attempt = 0;
          attempt < 50 &&
              (!service.sentTexts.contains(userText) || service.statusCalls < 2);
          attempt++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(service.sentTexts, contains(userText));
      expect(service.statusCalls, greaterThanOrEqualTo(2));

      await tester.tap(find.byTooltip('重新开始对话'));
      await tester.pumpAndSettle();

      expect(service.resetCalls, 1);
      expect(find.text('无法确认本地模型状态'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) => widget is SelectableText && widget.data == userText,
        ),
        findsOneWidget,
      );
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
      expect(find.text('选择并导入模型文件'), findsNothing);
      expect(find.text('重新检查状态'), findsOneWidget);

      service.recoverAsNotReady();
      await tester.tap(find.text('重新检查状态'));
      await tester.pumpAndSettle();

      expect(find.text('无法确认本地模型状态'), findsNothing);
      expect(find.textContaining(userText), findsNothing);
      expect(
        find.text('已确认原生模型当前未就绪。此前会话已结束，重新加载模型后可开始新对话。'),
        findsOneWidget,
      );
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
    },
  );

  group('post-send native status readback', () {
    testWidgets(
      'blocks follow-up messages when status readback fails after a successful reply',
      (tester) async {
        final service = _PostSendStatusFailureService();
        const userText = '推理成功后状态回读失败时应保留的输入';
        const replyText = '本轮回复：$userText';

        await tester.pumpWidget(
          MaterialApp(home: LocalAiInterviewScreen(conversationStore: _store, service: service)),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), userText);
        await tester.pump();
        await tester.tap(find.byTooltip('发送'));
        await tester.pumpAndSettle();

        expect(service.sentTexts, [userText]);
        expect(find.text('无法确认本地模型状态'), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (widget) => widget is SelectableText && widget.data == userText,
          ),
          findsOneWidget,
        );
        expect(
          _assistantMarkdown(replyText),
          findsOneWidget,
        );
        expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
        expect(find.text('选择并导入模型文件'), findsNothing);

        service.recoverAsReady();
        await tester.tap(find.text('重新检查状态'));
        await tester.pumpAndSettle();

        expect(find.text('无法确认本地模型状态'), findsNothing);
        expect(tester.widget<TextField>(find.byType(TextField)).enabled, isTrue);
        expect(
          _assistantMarkdown(replyText),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'keeps failed input editable after status readback fails',
      (tester) async {
        final service = _PostSendStatusFailureService(failSend: true);
        const userText = '推理失败后需要保留供重试的输入';

        await tester.pumpWidget(
          MaterialApp(home: LocalAiInterviewScreen(conversationStore: _store, service: service)),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), userText);
        await tester.pump();
        await tester.tap(find.byTooltip('发送'));
        await tester.pumpAndSettle();

        expect(service.sentTexts, [userText]);
        expect(find.text('无法确认本地模型状态'), findsOneWidget);
        expect(find.textContaining('模拟本地推理失败'), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (widget) => widget is SelectableText && widget.data == userText,
          ),
          findsNothing,
        );
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          userText,
        );
        expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);

        service.recoverAsReady();
        await tester.tap(find.text('重新检查状态'));
        await tester.pumpAndSettle();

        expect(find.text('无法确认本地模型状态'), findsNothing);
        expect(tester.widget<TextField>(find.byType(TextField)).enabled, isTrue);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          userText,
        );
      },
    );
  });

  group('post-send native model teardown', () {
    testWidgets(
      'keeps only the completed reply when status confirms model unloaded',
      (tester) async {
        final service = _PostSendNotReadyStatusService(failOnTrigger: false);
        const oldText = '此前会话中的旧输入';

        await tester.pumpWidget(
          MaterialApp(home: LocalAiInterviewScreen(conversationStore: _store, service: service)),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), oldText);
        await tester.pump();
        await tester.tap(find.byTooltip('发送'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byType(TextField),
          _PostSendNotReadyStatusService.triggerText,
        );
        await tester.pump();
        await tester.tap(find.byTooltip('发送'));
        await tester.pumpAndSettle();

        expect(
          find.text(
            '本轮回复已生成，但原生模型已变为未加载状态。旧会话已结束；以下回复仅供查看，重新加载后请开始新对话。',
          ),
          findsOneWidget,
        );
        expect(find.text('模型卸载前生成的回复'), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (widget) => widget is SelectableText && widget.data == oldText,
          ),
          findsNothing,
        );
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is SelectableText &&
                widget.data == _PostSendNotReadyStatusService.triggerText,
          ),
          findsNothing,
        );
        expect(
          tester.widget<TextField>(find.byType(TextField)).enabled,
          isFalse,
        );

        expect(find.text('加载本地模型'), findsNothing);
        expect(find.text('加载 Gemma 4 E4B'), findsNothing);

        expect(
          tester.widget<TextField>(find.byType(TextField)).enabled,
          isFalse,
        );
        expect(find.text(oldText), findsNothing);
        expect(find.text('模型卸载前生成的回复'), findsOneWidget);
      },
    );

    testWidgets(
      'clears old chat but preserves failed input when status confirms model unloaded',
      (tester) async {
        final service = _PostSendNotReadyStatusService(failOnTrigger: true);
        const oldText = '失败前的历史会话';

        await tester.pumpWidget(
          MaterialApp(home: LocalAiInterviewScreen(conversationStore: _store, service: service)),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), oldText);
        await tester.pump();
        await tester.tap(find.byTooltip('发送'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byType(TextField),
          _PostSendNotReadyStatusService.triggerText,
        );
        await tester.pump();
        await tester.tap(find.byTooltip('发送'));
        await tester.pumpAndSettle();

        expect(find.textContaining('Gemma 4 E4B 已导入'), findsOneWidget);
        expect(
          find.text(
            '本地模型已变为未加载状态，旧会话已结束。编辑框中的内容和附件仍保留；重新加载后可重新发送。',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('模拟模型卸载前推理失败'), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (widget) => widget is SelectableText && widget.data == oldText,
          ),
          findsNothing,
        );
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is SelectableText &&
                widget.data == _PostSendNotReadyStatusService.triggerText,
          ),
          findsNothing,
        );
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          _PostSendNotReadyStatusService.triggerText,
        );
        expect(
          tester.widget<TextField>(find.byType(TextField)).enabled,
          isFalse,
        );

        expect(find.text('加载本地模型'), findsNothing);
        expect(find.text('加载 Gemma 4 E4B'), findsNothing);

        expect(
          tester.widget<TextField>(find.byType(TextField)).enabled,
          isFalse,
        );
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          _PostSendNotReadyStatusService.triggerText,
        );
        expect(find.text(oldText), findsNothing);
      },
    );
  });

  testWidgets(
    'returns symptom summary and user-confirmed question candidates to rule interview',
    (tester) async {
      final question = TcmInterviewConversationController().symptomQuestionSchema.first;
      final questionId = question['id']! as String;
      final questionLabel = question['question']! as String;
      final answer = (question['options']! as List).first as String;
      final candidate = LocalAiSymptomQuestionCandidate(
        questionId: questionId,
        question: questionLabel,
        answer: answer,
        evidence: '饭后腹胀',
      );
      final service = _CandidateDraftTextService(candidate);

      await tester.pumpWidget(
        MaterialApp(home: _InterviewHandoffHost(service: service)),
      );

      await tester.tap(find.text('打开本地问诊'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '我饭后腹胀，已经持续约两周。');
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();

      expect(service.sentTexts, ['我饭后腹胀，已经持续约两周。']);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      expect(find.text('整理本次症状'), findsOneWidget);
      await tester.tap(find.text('整理本次症状'));
      await tester.pumpAndSettle();

      expect(service.extractionCalls, 1);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Text &&
              widget.data == '目前没有提取到明确的自述信息，请补充描述后再整理。',
        ),
        findsNothing,
      );
      expect(find.text('核对症状整理'), findsOneWidget);
      expect(find.text('确认这份整理'), findsOneWidget);
      expect(find.text(questionLabel + '：' + answer), findsOneWidget);
      expect(find.text('原文证据：饭后腹胀'), findsOneWidget);
      final confirmationTiles = find.byType(CheckboxListTile);
      expect(confirmationTiles, findsNWidgets(2));
      await tester.tap(confirmationTiles.first); // accept this explicit candidate
      await tester.pump();
      await tester.tap(confirmationTiles.last); // confirm the summary
      await tester.pump();
      await tester.tap(find.text('确认这份整理'));
      await tester.pumpAndSettle();

      expect(find.text('已核对的用户自述'), findsOneWidget);
      await tester.tap(find.text('继续规则辨证'));
      await tester.pumpAndSettle();

      // 模型候选先显示原文证据，由用户逐项确认；只有确认项进入引擎，其他项仍待追问。
      expect(find.byType(LocalAiInterviewScreen), findsOneWidget);
      final taskState = await _waitForTcmInterviewTaskState(
        tester,
        expectedPendingPromptId: 'temperature',
      );
      expect(taskState, isNotNull, reason: '确认症状后启动规则问诊必须持久化任务');
      final savedTaskState = taskState!;
      expect(savedTaskState.pendingPromptId, 'temperature');
      expect(savedTaskState.pendingPromptText, contains('寒热感觉'));
      expect(savedTaskState.pendingConfirmedTenAnswers, {questionId: answer});
      expect(
        savedTaskState.transcript.any(
          (message) => message.text.contains('主要不适：饭后腹胀'),
        ),
        isTrue,
      );
      expect(
        savedTaskState.transcript.any(
          (message) => message.text == '我饭后腹胀，已经持续约两周。',
        ),
        isTrue,
      );
    },
  );

  testWidgets('快速切换历史会话时较早的异步读取不能覆盖较新的选择', (tester) async {
    final store = _DelayedHistoryConversationStore();
    final firstId = await store.createAssistantConversation(title: '较早会话');
    final secondId = await store.createAssistantConversation(title: '较新会话');
    await store.saveAssistantMessage(conversationId: firstId, role: 'user', content: 'FIRST_HISTORY_MARKER');
    await store.saveAssistantMessage(conversationId: secondId, role: 'user', content: 'SECOND_HISTORY_MARKER');

    await tester.pumpWidget(MaterialApp(
      home: LocalAiInterviewScreen(conversationStore: store,
        service: _TextSendService(),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('历史对话'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('较早会话'));
    await tester.pump();

    await tester.tap(find.byTooltip('历史对话'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('较新会话'));
    await tester.pumpAndSettle();
    expect(find.text('SECOND_HISTORY_MARKER'), findsOneWidget);

    store.firstReadGate.complete();
    await tester.pumpAndSettle();
    expect(find.text('SECOND_HISTORY_MARKER'), findsOneWidget);
    expect(find.text('FIRST_HISTORY_MARKER'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'keeps failed text editable and retries without duplicate chat bubbles',
    (tester) async {
      final service = _TraceFailOnceTextSendService();
      // This test exercises transport retry, not symptom routing.
      const userText = '你好';
      const failedTraceId = '44444444444444444444444444444444';
      const retryTraceId = '55555555555555555555555555555555';
      final traceIds = [failedTraceId, retryTraceId];
      final traceEvents = <AiTraceEvent>[];
      final traceRecorder = AiTraceRecorder(
        enabled: true,
        writer: (event) async => traceEvents.add(event),
        idFactory: () => traceIds.removeAt(0),
        clock: () => DateTime(2026, 11, 12, 15),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: LocalAiInterviewScreen(conversationStore: _store,
            service: service,
            traceRecorder: traceRecorder,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), userText);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();

      expect(service.sendAttempts, 1);
      expect(service.attemptedTraceIds, [failedTraceId]);
      final failedEvents =
          traceEvents.where((event) => event.traceId == failedTraceId).toList();
      expect(
        failedEvents.any(
          (event) =>
              event.stage == AiTraceStage.nativeInference &&
              event.status == AiTraceStatus.unknown,
        ),
        isTrue,
      );
      final failedPersistence = failedEvents.singleWhere(
        (event) => event.stage == AiTraceStage.persistence,
      );
      expect(failedPersistence.status, AiTraceStatus.notStarted);
      expect(failedPersistence.conversationId, isNotNull);
      expect(failedPersistence.errorCode, 'NATIVE_TURN_NOT_PERSISTED');
      expect(find.textContaining('首次本地推理失败'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) => widget is SelectableText && widget.data == userText,
        ),
        findsNothing,
      );
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        userText,
      );

      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();

      expect(service.sendAttempts, 2);
      expect(service.attemptedTraceIds, [failedTraceId, retryTraceId]);
      final retryEvents =
          traceEvents.where((event) => event.traceId == retryTraceId).toList();
      expect(
        retryEvents.any(
          (event) =>
              event.stage == AiTraceStage.resultValidation &&
              event.status == AiTraceStatus.succeeded,
        ),
        isTrue,
      );
      expect(
        retryEvents.any(
          (event) =>
              event.stage == AiTraceStage.persistence &&
              event.status == AiTraceStatus.succeeded,
        ),
        isTrue,
      );
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      await tester.drag(find.byType(ListView), const Offset(0, -800));
      await tester.pumpAndSettle();
      expect(
        _assistantMarkdown('重试成功：$userText'),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (widget) => widget is SelectableText && widget.data == userText,
        ),
        findsOneWidget,
      );
      expect(find.textContaining('首次本地推理失败'), findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
    },
  );

  testWidgets(
    'records original Native PlatformException code and message in NATIVE_INFERENCE TRACE',
    (tester) async {
      const traceId = 'a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1';
      const userText = '你好';
      const nativeMessage =
          'LiteRT-LM native inference failed: GPU delegate execution error';
      final events = <AiTraceEvent>[];
      final recorder = AiTraceRecorder(
        enabled: true,
        writer: (event) async => events.add(event),
        idFactory: () => traceId,
        clock: () => DateTime(2026, 12, 12, 14),
      );
      final service = _TextSendService(
        nativeInferenceFailure: PlatformException(
          code: 'LOCAL_AI_ERROR',
          message: nativeMessage,
        ),
      );
      final store = _MemoryConversationStore();

      await tester.pumpWidget(
        MaterialApp(
          home: LocalAiInterviewScreen(
            conversationStore: store,
            service: service,
            traceRecorder: recorder,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), userText);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();

      final inference = events.singleWhere(
        (event) =>
            event.traceId == traceId &&
            event.stage == AiTraceStage.nativeInference,
      );
      expect(inference.status, AiTraceStatus.unknown);
      expect(inference.errorCode, 'NATIVE_CALL_FAILED');
      expect(inference.nativeErrorCode, 'LOCAL_AI_ERROR');
      expect(inference.nativeErrorMessage, nativeMessage);
      expect(inference.toJson()['native_error_code'], 'LOCAL_AI_ERROR');
      expect(inference.toJson()['native_error_message'], nativeMessage);
      expect(inference.toJson().containsKey('user_text'), isFalse);
      expect(inference.toJson().containsKey('prompt'), isFalse);
      expect(inference.toJson().containsKey('response'), isFalse);
      expect(events.every((event) => event.traceId == traceId), isTrue);
      expect(service.sentTexts, contains(userText));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'clears the initial status check and reports unexpected status errors',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: LocalAiInterviewScreen(conversationStore: _store,
            service: _UnexpectedStatusFailureService(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.textContaining('读取本地模型状态失败'), findsOneWidget);
      expect(find.textContaining('status response was malformed'), findsOneWidget);
    },
  );

  testWidgets('Native 结构化推理记录 channel 往返耗时与真实 backend', (tester) async {
    const traceId = '63636363636363636363636363636363';
    final events = <AiTraceEvent>[];
    final recorder = AiTraceRecorder(
      enabled: true,
      writer: (event) async => events.add(event),
      idFactory: () => traceId,
      clock: () => DateTime(2026, 12, 15, 10),
    );
    final service = _TextSendService(responseBackend: 'gpu');
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          conversationStore: _store,
          service: service,
          imagePicker: _EmptyLocalAiImagePicker(),
          traceRecorder: recorder,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '桂枝汤的组成有哪些？');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    List<AiTraceEvent> channelEvents() => events
        .where((event) =>
            event.traceId == traceId &&
            event.stage == AiTraceStage.dispatch &&
            event.route == 'native_reasoning_channel')
        .toList(growable: false);
    // The turn crosses SQLite + temporary files on the real event loop. Wait
    // for the TRACE event itself rather than a rendered Markdown widget.
    for (var attempt = 0;
        attempt < 300 && channelEvents().isEmpty;
        attempt++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }

    expect(service.sentTexts, contains('桂枝汤的组成有哪些？'),
        reason: '本轮必须真实执行 Native 结构化推理通道');
    expect(channelEvents(), hasLength(1),
        reason: 'Native 推理通道每次实际调用必须且只能记录一次');
    final event = channelEvents().single;
    expect(event.status, AiTraceStatus.succeeded);
    expect(event.durationMs, isNotNull);
    expect(event.durationMs, greaterThanOrEqualTo(0));
    expect(event.backend, 'gpu');
    expect(tester.takeException(), isNull);
  });

  group('local AI photo picker lifecycle', () {
    testWidgets(
      'locks attachment-sensitive actions during lost-result recovery and camera selection',
      (tester) async {
        final service = _TextSendService();
        final picker = _DeferredLocalAiImagePicker();
        IconButton iconButton(String tooltip) =>
            tester.widgetList<IconButton>(find.byType(IconButton)).firstWhere(
              (button) => button.tooltip == tooltip,
            );

        await tester.pumpWidget(
          MaterialApp(
            home: LocalAiInterviewScreen(conversationStore: _store,
              service: service,
              imagePicker: picker,
            ),
          ),
        );
        // Let native status finish while lost-result recovery remains pending.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1));

        expect(picker.retrieveCalls, 1);
        expect(find.byTooltip('释放模型内存'), findsOneWidget);
        expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
        expect(iconButton('拍摄舌象').onPressed, isNull);
        expect(find.byTooltip('录制语音（最长 30 秒）'), findsNothing);
        expect(iconButton('重新开始对话').onPressed, isNull);
        expect(iconButton('释放模型内存').onPressed, isNull);

        picker.retrieveResult.complete(null);
        await tester.pumpAndSettle();

        expect(tester.widget<TextField>(find.byType(TextField)).enabled, isTrue);
        await tester.enterText(find.byType(TextField), '等待拍照期间必须保留的文字');
        await tester.pump();
        await tester.tap(find.byTooltip('拍摄舌象'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('拍照'));
        await tester.pump();

        expect(picker.pickCalls, 1);
        expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
        expect(iconButton('重新开始对话').onPressed, isNull);
        expect(iconButton('释放模型内存').onPressed, isNull);
        expect(find.byTooltip('录制语音（最长 30 秒）'), findsNothing);
        expect(iconButton('发送').onPressed, isNull);

        // Repeated taps cannot launch a second platform picker operation.
        await tester.tap(find.byTooltip('拍摄舌象'), warnIfMissed: false);
        await tester.pump();
        expect(picker.pickCalls, 1);

        picker.pickResult.complete(null);
        await tester.pumpAndSettle();

        expect(tester.widget<TextField>(find.byType(TextField)).enabled, isTrue);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          '等待拍照期间必须保留的文字',
        );
        expect(iconButton('重新开始对话').onPressed, isNotNull);
        expect(iconButton('释放模型内存').onPressed, isNotNull);
        expect(iconButton('发送').onPressed, isNotNull);
        expect(service.sentTexts, isEmpty);
      },
    );
  });

  group('local AI model control serialization', () {
    testWidgets(
      'makes reset exclusive and blocks session actions until it completes',
      (tester) async {
        final service = _DeferredModelControlService();
        IconButton button(String tooltip) =>
            tester.widgetList<IconButton>(find.byType(IconButton)).firstWhere(
              (item) => item.tooltip == tooltip,
            );

        await tester.pumpWidget(
          MaterialApp(home: LocalAiInterviewScreen(conversationStore: _store, service: service)),
        );
        await tester.pumpAndSettle();

        final reset = button('重新开始对话').onPressed!;
        final release = button('释放模型内存').onPressed!;
        reset();
        reset();
        release();
        await tester.pump();

        expect(service.resetCalls, 1);
        expect(service.releaseCalls, 0);
        expect(button('重新开始对话').onPressed, isNull);
        expect(button('释放模型内存').onPressed, isNull);
        expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
        expect(button('拍摄舌象').onPressed, isNull);
        expect(find.byTooltip('录制语音（最长 30 秒）'), findsNothing);
        expect(button('发送').onPressed, isNull);

        service.resetResult.complete(_readyStatus);
        await tester.pumpAndSettle();

        expect(button('重新开始对话').onPressed, isNotNull);
        expect(button('释放模型内存').onPressed, isNotNull);
        expect(tester.widget<TextField>(find.byType(TextField)).enabled, isTrue);
      },
    );

    testWidgets(
      'makes model release exclusive and blocks session actions until it completes',
      (tester) async {
        final service = _DeferredModelControlService();
        IconButton button(String tooltip) =>
            tester.widgetList<IconButton>(find.byType(IconButton)).firstWhere(
              (item) => item.tooltip == tooltip,
            );

        await tester.pumpWidget(
          MaterialApp(home: LocalAiInterviewScreen(conversationStore: _store, service: service)),
        );
        await tester.pumpAndSettle();

        final release = button('释放模型内存').onPressed!;
        final reset = button('重新开始对话').onPressed!;
        release();
        release();
        reset();
        await tester.pump();

        expect(service.releaseCalls, 1);
        expect(service.resetCalls, 0);
        expect(button('重新开始对话').onPressed, isNull);
        expect(button('释放模型内存').onPressed, isNull);
        expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
        expect(button('拍摄舌象').onPressed, isNull);
        expect(find.byTooltip('录制语音（最长 30 秒）'), findsNothing);
        expect(button('发送').onPressed, isNull);

        service.releaseResult.complete(_releasedStatus);
        await tester.pumpAndSettle();

        expect(find.byTooltip('重新开始对话'), findsNothing);
        expect(find.byTooltip('释放模型内存'), findsNothing);
        expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
      },
    );
  });

  group('local AI model controls live in settings', () {
    testWidgets('assistant does not expose duplicate E4B import or load controls',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: LocalAiInterviewScreen(conversationStore: _store)),
      );
      // The assistant can keep an indeterminate status indicator active while
      // Native model readiness is being resolved. This test only verifies that
      // model management controls are not duplicated in the assistant surface.
      await _pumpUntilFoundWithIo(tester, find.byType(TextField));

      expect(find.text('加载本地模型'), findsNothing);
      expect(find.text('加载 Gemma 4 E4B'), findsNothing);
      expect(find.text('选择并导入模型文件'), findsNothing);
      expect(find.textContaining('请前往设置'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('unified assistant starts in automatic dispatch mode', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: LocalAiInterviewScreen(conversationStore: _store, service: _TextSendService())),
    );
    await tester.pumpAndSettle();

    expect(find.text('自动调度'), findsOneWidget);
    expect(
      find.textContaining('身体情况、询问中医知识'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('知识详情传入的初始问题预填统一助手但不会自动发送', (tester) async {
    const prompt = '请介绍太阳病的核心脉证，并标记缺失出处。';
    final service = _TextSendService();

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(initialPrompt: prompt,
          conversationStore: _store,
          service: service,
          imagePicker: _EmptyLocalAiImagePicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final input = tester.widget<TextField>(find.byType(TextField));
    expect(input.controller?.text, prompt);
    expect(service.sentTexts, isEmpty);
    expect(_store.createConversationCalls, 1);
  });

  testWidgets('情境助手仅复用完整锚点一致的历史会话，并将追问继续绑定同一锚点', (tester) async {
    const contextRef = {
      'kind': 'toolResult',
      'moduleId': 'ziwei',
      'anchorId': 'ziwei:result:snapshot-a',
      'anchorVersion': 'snapshot-a',
      'snapshotId': 'snapshot-a',
      'ruleVersion': 'ziwei_core@0.13.0',
      'sourceId': 'local-engine:ziwei-core@0.13.0',
    };
    final metadata = AssistantMessageMetadata(
      mode: 'metaphysics',
      selectedMode: 'metaphysics',
      contextRef: contextRef,
    ).encode();
    final conversationId = await _store.createAssistantConversation(
      title: '紫微排盘快照A的情境会话',
      mode: 'unified',
    );
    await _store.saveAssistantMessage(
      conversationId: conversationId,
      role: 'user',
      content: '请解释当前排盘结果中的命宫。',
      metadata: metadata,
    );
    await _store.saveAssistantMessage(
      conversationId: conversationId,
      role: 'assistant',
      content: '历史情境回答：当前快照的命宫信息。',
      metadata: metadata,
    );
    final service = _TextSendService();

    await tester.pumpWidget(MaterialApp(
      home: LocalAiInterviewScreen(
        initialPrompt: '继续解释当前快照中的命宫与身宫关系。',
        contextRef: contextRef,
        contextualExplanationOnly: true,
        conversationStore: _store,
        service: service,
        imagePicker: _EmptyLocalAiImagePicker(),
      ),
    ));
    await tester.pumpAndSettle();
    for (var attempt = 0;
        attempt < 50 && service.restoredTranscripts.isEmpty;
        attempt++) {
      await tester.pump(const Duration(milliseconds: 20));
    }

    expect(_store.createConversationCalls, 1,
        reason: '完整 contextRef 一致时应复用历史会话，不新建会话');
    expect(service.restoredTranscripts, hasLength(1));
    expect(service.restoredTranscripts.single, contains('请解释当前排盘结果中的命宫。'));
    expect(service.restoredTranscripts.single, contains('历史情境回答：当前快照的命宫信息。'));
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller?.text,
      '',
    );

    const followUp = '请基于当前快照重新排盘并核对命宫。';
    await tester.enterText(find.byType(TextField).first, followUp);
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();
    for (var attempt = 0; attempt < 50; attempt++) {
      final rows = await _store.getAssistantMessages(
        conversationId: conversationId,
      );
      final visibleRows = rows
          .where((row) => row['role'] == 'user' || row['role'] == 'assistant')
          .toList(growable: false);
      if (visibleRows.length >= 4) break;
      await tester.pump(const Duration(milliseconds: 20));
    }

    final rows = (await _store.getAssistantMessages(
      conversationId: conversationId,
    ))
        .where((row) => row['role'] == 'user' || row['role'] == 'assistant')
        .toList(growable: false);
    expect(rows, hasLength(4));
    expect(service.sentTexts, [followUp]);
    expect(service.intentQueries, isEmpty,
        reason: '解释专用会话不得再进入工具意图分发');
    for (final row in rows.skip(2)) {
      final savedRef = AssistantMessageMetadata.decode(
        row['metadata'] as String? ?? '',
      ).contextRef;
      expect(savedRef, contextRef,
          reason: '追问的 user/assistant 两条记录都必须保留原始情境锚点');
    }
  });

  testWidgets('情境助手遇到不同结果快照时新建会话，不恢复旧快照历史', (tester) async {
    const oldContextRef = {
      'kind': 'toolResult',
      'moduleId': 'ziwei',
      'anchorId': 'ziwei:result:snapshot-a',
      'anchorVersion': 'snapshot-a',
      'snapshotId': 'snapshot-a',
      'ruleVersion': 'ziwei_core@0.13.0',
      'sourceId': 'local-engine:ziwei-core@0.13.0',
    };
    const newContextRef = {
      'kind': 'toolResult',
      'moduleId': 'ziwei',
      'anchorId': 'ziwei:result:snapshot-b',
      'anchorVersion': 'snapshot-b',
      'snapshotId': 'snapshot-b',
      'ruleVersion': 'ziwei_core@0.13.0',
      'sourceId': 'local-engine:ziwei-core@0.13.0',
    };
    final oldMetadata = AssistantMessageMetadata(
      mode: 'metaphysics',
      selectedMode: 'metaphysics',
      contextRef: oldContextRef,
    ).encode();
    final oldConversationId = await _store.createAssistantConversation(
      title: '旧紫微排盘快照',
      mode: 'unified',
    );
    await _store.saveAssistantMessage(
      conversationId: oldConversationId,
      role: 'user',
      content: '解释旧排盘结果。',
      metadata: oldMetadata,
    );
    await _store.saveAssistantMessage(
      conversationId: oldConversationId,
      role: 'assistant',
      content: '旧快照专属历史回答，不应进入新会话。',
      metadata: oldMetadata,
    );
    final service = _TextSendService();

    await tester.pumpWidget(MaterialApp(
      home: LocalAiInterviewScreen(
        initialPrompt: '解释刚刚重新计算的新排盘结果。',
        contextRef: newContextRef,
        contextualExplanationOnly: true,
        conversationStore: _store,
        service: service,
        imagePicker: _EmptyLocalAiImagePicker(),
      ),
    ));
    await tester.pumpAndSettle();
    for (var attempt = 0;
        attempt < 50 && _store.createConversationCalls < 2;
        attempt++) {
      await tester.pump(const Duration(milliseconds: 20));
    }

    expect(_store.createConversationCalls, 2,
        reason: 'snapshotId 不同必须新建会话，不能复用旧结果历史');
    expect(service.restoredTranscripts, isEmpty);
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller?.text,
      '解释刚刚重新计算的新排盘结果。',
    );
    expect(
      _assistantMarkdown('旧快照专属历史回答，不应进入新会话。'),
      findsNothing,
    );
  });

  testWidgets('同一经典条文内更换选中文字时不复用旧选区会话', (tester) async {
    const oldContextRef = {
      'kind': 'classic',
      'moduleId': 'shanghan',
      'anchorId': 'shanghan:clause:002',
      'anchorVersion': 'sha256:passage-v1',
      'sourceId': 'shanghan:assets/shanghan/clause_001.md',
      'title': '伤寒论条文2',
      'selectedText': '发热，汗出',
    };
    const newContextRef = {
      'kind': 'classic',
      'moduleId': 'shanghan',
      'anchorId': 'shanghan:clause:002',
      'anchorVersion': 'sha256:passage-v1',
      'sourceId': 'shanghan:assets/shanghan/clause_001.md',
      'title': '伤寒论条文2',
      'selectedText': '脉缓',
    };
    final oldMetadata = AssistantMessageMetadata(
      mode: 'learning',
      selectedMode: 'learning',
      contextRef: oldContextRef,
    ).encode();
    final oldConversationId = await _store.createAssistantConversation(
      title: '伤寒论条文2：发热汗出',
      mode: 'unified',
    );
    await _store.saveAssistantMessage(
      conversationId: oldConversationId,
      role: 'user',
      content: '请解释发热、汗出。',
      metadata: oldMetadata,
    );
    await _store.saveAssistantMessage(
      conversationId: oldConversationId,
      role: 'assistant',
      content: '旧选区专属解释，不应进入新选区。',
      metadata: oldMetadata,
    );
    final service = _TextSendService();

    await tester.pumpWidget(MaterialApp(
      home: LocalAiInterviewScreen(
        initialPrompt: '请解释脉缓在本条文中的意义。',
        contextRef: newContextRef,
        contextualExplanationOnly: true,
        conversationStore: _store,
        service: service,
        imagePicker: _EmptyLocalAiImagePicker(),
      ),
    ));
    await tester.pumpAndSettle();
    for (var attempt = 0;
        attempt < 50 && _store.createConversationCalls < 2;
        attempt++) {
      await tester.pump(const Duration(milliseconds: 20));
    }

    expect(_store.createConversationCalls, 2,
        reason: 'selectedText 不同，即使 passageId 和版本相同，也必须创建隔离会话');
    expect(service.restoredTranscripts, isEmpty);
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller?.text,
      '请解释脉缓在本条文中的意义。',
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is SelectableText &&
            widget.data == '旧选区专属解释，不应进入新选区。',
      ),
      findsNothing,
    );
  });

  testWidgets('统一助手恢复结构化诊断结果后保留收藏、分享和复制处方操作', (tester) async {
    final store = _MemoryConversationStore();
    const resultText = '辨证结果\n【六经】少阳\n【证型】少阳证\n【方剂】小柴胡汤';
    final diagnosis = DiagnosisResult(
      meridian: '少阳',
      pattern: '少阳证',
      formula: '小柴胡汤',
      prescription: const FormulaPrescription(
        formulaName: '小柴胡汤',
        components: [
          PrescriptionComponent(name: '柴胡', dosage: '24g'),
          PrescriptionComponent(name: '黄芩', dosage: '9g'),
        ],
      ),
    );
    final conversationId = await store.createAssistantConversation(
      title: '已完成的结构化辨证',
      mode: 'unified',
    );
    await store.saveAssistantMessage(
      conversationId: conversationId,
      role: 'assistant',
      content: resultText,
    );
    await store.saveTcmInterviewTaskState(
      conversationId: conversationId,
      state: TcmInterviewTaskState(
        taskId: 'completed-diagnosis-actions',
        snapshot: DiagnosticEngine().createSnapshot(),
        status: 'completed',
        transcript: const [
          TcmInterviewTaskMessage(
            text: resultText,
            isUser: false,
            isResult: true,
          ),
        ],
        updatedAt: DateTime.now().toUtc(),
        completedDiagnosis: diagnosis,
      ),
    );

    final bookmarks = <Bookmark>[];
    final sharedTexts = <String>[];
    final copiedTexts = <String>[];
    const traceId = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
    final traceEvents = <AiTraceEvent>[];
    final traceRecorder = AiTraceRecorder(
      enabled: true,
      writer: (event) async => traceEvents.add(event),
      idFactory: () => traceId,
      clock: () => DateTime(2026, 11, 12, 14),
    );
    final service = _TextSendService();
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(service: service,
          conversationStore: store,
          imagePicker: _EmptyLocalAiImagePicker(),
          traceRecorder: traceRecorder,
          bookmarkWriter: (bookmark) async {
            bookmarks.add(bookmark);
            return 1;
          },
          shareDiagnosisText: sharedTexts.add,
          copyPrescriptionText: (text) async {
            copiedTexts.add(text);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('历史对话'));
    await tester.pumpAndSettle();
    expect(find.text('已完成的结构化辨证'), findsOneWidget);
    await tester.tap(find.text('已完成的结构化辨证'));
    await tester.pumpAndSettle();

    expect(service.restoredTranscripts, isNotEmpty);
    expect(service.restoredTranscripts.last, contains('【六经】少阳'));
    expect(service.restoredTranscripts.last, contains('【证型】少阳证'));
    expect(service.restoredTranscripts.last, contains('【方剂】小柴胡汤'));
    expect(find.text('AI解读辨证结果'), findsOneWidget);

    Future<void> tapAction(String label) async {
      final target = find.text(label).last;
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    expect(find.text('收藏辨证结果'), findsOneWidget);
    expect(find.text('分享辨证结果'), findsOneWidget);
    expect(find.text('复制处方'), findsOneWidget);

    await tapAction('收藏辨证结果');
    expect(bookmarks, hasLength(1));
    expect(bookmarks.single.category, '辨证结果');
    expect(bookmarks.single.source, 'chat_diagnosis');
    expect(bookmarks.single.content, contains('小柴胡汤'));

    await tapAction('分享辨证结果');
    expect(sharedTexts, hasLength(1));
    expect(sharedTexts.single, contains('少阳证'));
    expect(sharedTexts.single, contains('柴胡'));

    await tapAction('复制处方');
    expect(copiedTexts, hasLength(1));
    expect(copiedTexts.single, contains('处方: 小柴胡汤'));
    expect(copiedTexts.single, contains('柴胡24g'));

    await tapAction('AI解读辨证结果');
    expect(service.sentTexts.last, contains('完整解释'));
    expect(service.sentTexts.last, contains('少阳证'));
    expect(service.sentTexts.last, contains('本地知识库实际检索到的条目说明诊断依据'));
    expect(service.sentTexts.last, contains('方剂组成与配伍、针灸选穴思路'));
    expect(service.sentTexts.last, isNot(contains('仅用于模拟学习')));
    expect(service.sentContexts.last, contains('当前角色：问诊助手'));
    expect(service.restoredTranscripts.last, contains('【方剂】小柴胡汤'));

    final persistedMessages = await store.getAssistantMessages(
      conversationId: conversationId,
    );
    final interpretationMetadata = AssistantMessageMetadata.decode(
      persistedMessages.last['metadata'] as String,
    );
    expect(interpretationMetadata.toolId, 'structured_diagnosis');
    expect(interpretationMetadata.toolStatus, 'SUCCEEDED');
    expect(
      interpretationMetadata.sourceIds,
      contains('local-engine:diagnostic-engine'),
    );
    expect(
      interpretationMetadata.sourceIds.any(
        (sourceId) => sourceId.startsWith('neijing:'),
      ),
      isTrue,
      reason: '保留本轮实际检索到的知识来源，不能只留下引擎来源',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('五运六气未提供日期时由 App 使用设备本地日期在对话内执行',
      (tester) async {
    final now = DateTime.now();
    final expectedDate = '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    final executedArguments = <Map<String, String>>[];
    var pageOpened = false;
    final service = _TextSendService();

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          conversationStore: _store,
          service: service,
          testToolRouteBuilder: (_, __) {
            pageOpened = true;
            return const SizedBox.shrink();
          },
          testHeadlessToolExecutor: (arguments) {
            executedArguments.add(Map<String, String>.unmodifiable(arguments));
            return YunQiToolExecutor.execute(arguments);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '帮我推算五运六气');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(executedArguments, [
      {'date': expectedDate},
    ]);
    expect(service.sentTexts, hasLength(1));
    expect(find.textContaining('推算日期：$expectedDate'), findsOneWidget);
    expect(find.textContaining('五运六气推算执行结果'), findsNothing);
    expect(find.text('打开五运六气推算'), findsNothing);
    expect(pageOpened, isFalse);

    final conversations = await _store.getAssistantConversations();
    expect(conversations, hasLength(1));
    final messages = await _store.getAssistantMessages(
      conversationId: conversations.single['id'] as int,
    );
    final resultMessage = messages.firstWhere(
      (message) =>
          message['role'] == 'assistant' &&
          (message['content'] as String).contains('推算日期：$expectedDate'),
    );
    final metadata = AssistantMessageMetadata.decode(
      resultMessage['metadata'] as String,
    );
    expect(metadata.toolId, 'yunqi');
    expect(metadata.toolStatus, 'SUCCEEDED');
    expect(metadata.toolArguments, {'date': expectedDate});
    expect(metadata.sourceIds, const ['local-engine:yunqi']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('五运六气通过 Headless 执行器直接计算并持久化真实参数与来源',
      (tester) async {
    const traceId = 'fedcba9876543210fedcba9876543210';
    final events = <AiTraceEvent>[];
    final recorder = AiTraceRecorder(
      enabled: true,
      writer: (event) async => events.add(event),
      idFactory: () => traceId,
      clock: () => DateTime(2026, 11, 12, 14),
    );
    final service = _TextSendService();
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: _store,
          service: service,
          traceRecorder: recorder,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField),
      '帮我推算五运六气 2026-11-12',
    );
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(service.sentTexts, hasLength(1));
    expect(service.sentTexts.single, contains('直接解释实际输入、关键输出、字段含义'));
    expect(find.textContaining('五运六气推算执行结果'), findsNothing);
    expect(find.textContaining('推算日期：2026-11-12'), findsOneWidget);
    expect(find.textContaining('丙午年'), findsOneWidget);
    expect(find.text('打开五运六气推算'), findsNothing);

    final conversations = await _store.getAssistantConversations();
    expect(conversations, hasLength(1));
    final messages = (await _store.getAssistantMessages(
      conversationId: conversations.single['id'] as int,
    ))
        .where((message) =>
            message['role'] == 'user' || message['role'] == 'assistant')
        .toList(growable: false);
    expect(messages, hasLength(3));
    final resultMessage = messages.firstWhere(
      (message) =>
          message['role'] == 'assistant' &&
          (message['content'] as String).contains('推算日期：2026-11-12'),
    );
    final metadata = AssistantMessageMetadata.decode(
      resultMessage['metadata'] as String,
    );
    expect(metadata.toolId, 'yunqi');
    expect(metadata.toolStatus, 'SUCCEEDED');
    expect(metadata.toolArguments, const {'date': '2026-11-12'});
    expect(metadata.sourceIds, const ['local-engine:yunqi']);
    expect(metadata.traceId, traceId);
    expect(messages.last['role'], 'assistant');
    expect(messages.last['content'], contains('已收到你的描述'));
    expect(events.map((event) => event.stage), containsAll([
      AiTraceStage.input,
      AiTraceStage.route,
      AiTraceStage.dispatch,
      AiTraceStage.argumentValidation,
      AiTraceStage.businessExecution,
      AiTraceStage.resultValidation,
      AiTraceStage.persistence,
      AiTraceStage.finalRender,
    ]));
    expect(
      events.where((event) => event.stage == AiTraceStage.businessExecution)
          .single.status,
      AiTraceStatus.succeeded,
    );
    final persistenceEvents = events
        .where((event) => event.stage == AiTraceStage.persistence)
        .toList(growable: false);
    expect(persistenceEvents, hasLength(2));
    expect(
      persistenceEvents.map((event) => event.status),
      everyElement(AiTraceStatus.succeeded),
    );
    final finalRenderEvents = events
        .where((event) => event.stage == AiTraceStage.finalRender)
        .toList(growable: false);
    expect(finalRenderEvents, hasLength(2));
    expect(
      finalRenderEvents.map((event) => event.status),
      everyElement(AiTraceStatus.succeeded),
    );
  });

  testWidgets('E4B 只补充有逐字证据的八字自然语言参数，再交给 App 校验执行',
      (tester) async {
    const traceId = 'abcdef0123456789abcdef0123456789';
    const query = '我在上海市出生，1990年1月2日早上八点半，男性，帮我排八字';
    final slotDraft = LocalAiBaziSlotDraft.fromModelText(
      '{"birth_date":{"value":null,"evidence":null},'
      '"birth_time":{"value":"08:30","evidence":"早上八点半"},'
      '"gender":{"value":null,"evidence":null},'
      '"birthplace":{"value":"上海市","evidence":"在上海市出生"}}',
      userText: query,
      requestedKeys: const {'birth_time', 'birthplace'},
      backend: 'cpu',
    );
    final service = _TextSendService(baziSlotDraft: slotDraft);
    final store = _MemoryConversationStore();
    final events = <AiTraceEvent>[];
    final recorder = AiTraceRecorder(
      enabled: true,
      writer: (event) async => events.add(event),
      idFactory: () => traceId,
      clock: () => DateTime(2026, 11, 13, 12),
    );
    Map<String, String>? executedArguments;
    var pageOpened = false;

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: store,
          service: service,
          traceRecorder: recorder,
          testToolRouteBuilder: (_, __) {
            pageOpened = true;
            return const SizedBox.shrink();
          },
          testHeadlessToolExecutor: (arguments) async {
            executedArguments = Map<String, String>.unmodifiable(arguments);
            return AssistantToolResult(
              toolId: 'bazi',
              title: '八字排盘',
              values: const {'完整排盘结果': '四柱：庚午、己丑、甲子、戊辰'},
              arguments: Map<String, String>.unmodifiable(arguments),
              sourceIds: const ['local-engine:bazi'],
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump();
    expect(service.statusCalls, greaterThan(0));
    expect(
      AssistantConversationOrchestrator.shouldUseBaziSlotModel(
        query,
        const {'birth_time', 'birthplace'},
      ),
      isTrue,
    );

    await tester.enterText(find.byType(TextField).first, query);
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(service.baziSlotQueries, [query]);
    expect(service.baziSlotMissingKeys, [const {'birth_time', 'birthplace'}]);
    expect(service.baziSlotTraceIds, [traceId]);
    expect(executedArguments, const {
      'birth_date': '1990-01-02',
      'birth_time': '08:30',
      'gender': 'male',
      'birthplace': '上海市',
    });
    expect(find.textContaining('四柱：庚午、己丑、甲子、戊辰'), findsOneWidget);
    expect(pageOpened, isFalse);
    expect(
      events.where((event) => event.route == 'bazi_slot_extraction').length,
      greaterThanOrEqualTo(2),
    );
    expect(
      events.any((event) =>
          event.stage == AiTraceStage.resultValidation &&
          event.route == 'bazi_slot_evidence_validation' &&
          event.status == AiTraceStatus.succeeded),
      isTrue,
    );
    expect(
      events.where((event) => event.route == 'bazi_slot_extraction')
          .where((event) => event.status == AiTraceStatus.succeeded)
          .every((event) => event.backend == 'cpu'),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('八字助手在对话中分轮补齐参数并后台执行，不打开排盘页面',
      (tester) async {
    final service = _TextSendService();
    final store = _MemoryConversationStore();
    var pageOpened = false;
    const sourceIds = [
      'local-engine:bazi',
      'local-data:city-locations',
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: store,
          service: service,
          testToolRouteBuilder: (_, __) {
            pageOpened = true;
            return const SizedBox.shrink();
          },
          testHeadlessToolExecutor: (arguments) => AssistantToolResult(
            toolId: 'bazi',
            title: '八字排盘',
            values: const {
              '完整排盘结果': '四柱：庚午、己丑、甲子、戊辰',
            },
            arguments: Map<String, String>.unmodifiable(arguments),
            sourceIds: sourceIds,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> send(String text) async {
      await tester.enterText(find.byType(TextField).first, text);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
    }

    await send('帮我排八字');
    expect(find.textContaining('出生日期（公历'), findsWidgets);
    expect(find.text('打开八字排盘'), findsNothing);
    expect(pageOpened, isFalse);
    expect(service.sentTexts, isEmpty);
    expect(
      service.baziSlotQueries,
      isEmpty,
      reason: '没有任何出生资料线索时，不调用 E4B 猜测参数',
    );

    await send('出生日期：1990年1月2日');
    expect(find.textContaining('出生日期（公历'), findsWidgets);
    expect(pageOpened, isFalse);

    final conversationsAfterDate = await store.getAssistantConversations();
    final messagesAfterDate = await store.getAssistantMessages(
      conversationId: conversationsAfterDate.single['id'] as int,
    );
    final latestClarification =
        messagesAfterDate.last['content'] as String;
    expect(
      latestClarification,
      contains('已识别的信息：出生日期（公历）：1990-01-02'),
    );
    expect(latestClarification, contains('目前还缺少：出生时间'));
    expect(latestClarification, isNot(contains('目前还缺少：出生时间、')));
    expect(
      latestClarification,
      isNot(contains('目前还缺少：出生日期（公历）')),
    );

    await send('出生时间：08:30；性别：男；出生地：上海市');
    expect(find.textContaining('四柱：庚午、己丑、甲子、戊辰'), findsOneWidget);
    expect(find.text('打开八字排盘'), findsNothing);
    expect(pageOpened, isFalse);
    expect(
      find.text('AI总结解读'),
      findsNothing,
      reason: '模型已就绪且排盘结果通过来源/参数契约后，应由助手自动解释',
    );
    expect(
      service.sentTexts.where((value) => value.contains('总结并解释刚才由 App 本地引擎返回的八字排盘结果')),
      hasLength(1),
    );

    final conversations = await store.getAssistantConversations();
    expect(conversations, hasLength(1));
    final messages = await store.getAssistantMessages(
      conversationId: conversations.single['id'] as int,
    );
    expect(messages.length, greaterThanOrEqualTo(7));
    final resultMessage = messages.firstWhere(
      (message) => (message['content'] as String).contains('完整排盘结果'),
    );
    final metadata = AssistantMessageMetadata.decode(
      resultMessage['metadata'] as String,
    );
    expect(metadata.toolId, 'bazi');
    expect(metadata.toolStatus, 'SUCCEEDED');
    expect(metadata.toolArguments, const {
      'birth_date': '1990-01-02',
      'birth_time': '08:30',
      'gender': 'male',
      'birthplace': '上海市',
    });
    expect(metadata.sourceIds, sourceIds);
    expect(
      messages.where((message) =>
          message['role'] == 'user' &&
          (message['content'] as String).contains(
              '总结并解释刚才由 App 本地引擎返回的八字排盘结果')),
      isEmpty,
      reason: '自动解释指令是内部调度内容，不得伪装成用户发言持久化',
    );
    expect(
      messages.where((message) =>
          message['role'] == 'assistant' &&
          (message['content'] as String).contains('已收到')),
      hasLength(1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('紫微助手在对话中分轮补齐参数并后台执行，不打开排盘页面',
      (tester) async {
    final service = _TextSendService();
    final store = _MemoryConversationStore();
    var pageOpened = false;
    const sourceIds = [
      'local-engine:ziwei',
      'local-data:city-locations',
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: store,
          service: service,
          testToolRouteBuilder: (_, __) {
            pageOpened = true;
            return const SizedBox.shrink();
          },
          testHeadlessToolExecutor: (arguments) => AssistantToolResult(
            toolId: 'ziwei',
            title: '紫微斗数排盘',
            values: const {
              '出生地坐标': '东经 121.4737，北纬 31.2304',
              '完整排盘结果': '出生资料：1990-01-02 08:30；十二宫星曜：命宫 ...',
            },
            arguments: Map<String, String>.unmodifiable(arguments),
            sourceIds: sourceIds,
            disclaimer: '传统术数文化参考。',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> send(String text) async {
      await tester.enterText(find.byType(TextField).first, text);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
    }

    await send('帮我排一个紫微斗数命盘');
    expect(find.textContaining('出生日期（公历'), findsWidgets);
    expect(find.text('打开紫微斗数排盘'), findsNothing);
    expect(pageOpened, isFalse);
    expect(service.sentTexts, isEmpty);

    await send('出生日期：1990年1月2日');
    final conversationsAfterDate = await store.getAssistantConversations();
    final messagesAfterDate = await store.getAssistantMessages(
      conversationId: conversationsAfterDate.single['id'] as int,
    );
    final latestClarification =
        messagesAfterDate.last['content'] as String;
    expect(
      latestClarification,
      contains('已识别的信息：出生日期（公历）：1990-01-02'),
    );
    expect(latestClarification, contains('目前还缺少：出生时间'));
    expect(latestClarification, isNot(contains('目前还缺少：出生时间、')));
    expect(pageOpened, isFalse);
    expect(service.sentTexts, isEmpty);

    await send('出生时间：08:30；性别：男；出生地：上海市');
    expect(find.textContaining('十二宫星曜：命宫'), findsOneWidget);
    expect(find.text('打开紫微斗数排盘'), findsNothing);
    expect(pageOpened, isFalse);
    expect(
      service.sentTexts,
      hasLength(1),
      reason: '确定性排盘结果通过来源和参数契约后，模型只负责自动解释',
    );
    expect(service.sentTexts.single, contains('直接解释实际输入、关键输出、字段含义'));
    expect(service.sentTexts.single, isNot(contains('紫微斗数排盘')));
    expect(service.sentContexts.single, contains('当前角色：玄学大师'));

    final conversations = await store.getAssistantConversations();
    expect(conversations, hasLength(1));
    final messages = await store.getAssistantMessages(
      conversationId: conversations.single['id'] as int,
    );
    final resultMessage = messages.firstWhere(
      (message) =>
          (message['content'] as String).contains('完整排盘结果'),
    );
    final metadata = AssistantMessageMetadata.decode(
      resultMessage['metadata'] as String,
    );
    expect(resultMessage['role'], 'assistant');
    expect(metadata.toolId, 'ziwei');
    expect(metadata.toolStatus, 'SUCCEEDED');
    expect(metadata.toolArguments, const {
      'birth_date': '1990-01-02',
      'birth_time': '08:30',
      'gender': 'male',
      'birthplace': '上海市',
    });
    expect(metadata.sourceIds, sourceIds);
    expect(
      messages.where((message) =>
          message['role'] == 'user' &&
          (message['content'] as String).contains('直接解释实际输入')),
      isEmpty,
      reason: '自动解释是内部调度指令，不得伪装成用户发言持久化',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('节气查询留在助手对话，返回校验结果后自动解释知识资产',
      (tester) async {
    final service = _TextSendService();
    final store = _MemoryConversationStore();
    var pageOpened = false;
    final executedArguments = <Map<String, String>>[];
    const sources = [
      'local-engine:solar-term-service',
      'local-asset:solar-term-knowledge',
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: store,
          service: service,
          testToolRouteBuilder: (_, __) {
            pageOpened = true;
            return const Scaffold(body: Text('不应打开节气养生页面'));
          },
          testHeadlessToolExecutor: (arguments) {
            executedArguments.add(Map<String, String>.unmodifiable(arguments));
            final term = arguments['term'] ?? 'App 当前节气';
            return AssistantToolResult(
              toolId: 'solar_terms',
              title: '节气养生',
              values: {
                '目标节气': term,
                '通用养生常识': '现有节气知识资产中的原始内容',
                '倪师讲座相关整理': '【推断】现有资料中的整理内容',
                '节气三候': '一候原文；二候原文；三候原文',
                '起居调摄': '【推断】资料中的起居信息',
                '食疗资料': '现有资产中的食疗信息',
              },
              arguments: Map<String, String>.unmodifiable(arguments),
              sourceIds: sources,
              disclaimer: '只解释 App 已有节气资料，不生成个体诊断或用药建议。',
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> send(String value) async {
      await tester.enterText(find.byType(TextField).first, value);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
    }

    await send('查询立春养生');
    expect(executedArguments, hasLength(1));
    expect(executedArguments.first, const {'term': '立春'});
    expect(find.textContaining('一候原文；二候原文；三候原文'), findsOneWidget);
    expect(find.textContaining('现有资产中的食疗信息'), findsOneWidget);
    expect(pageOpened, isFalse);
    expect(service.sentTexts, hasLength(1));
    expect(service.sentTexts.single, contains('直接解释实际输入'));
    expect(service.sentContexts.single, contains('当前角色：工具助手'));

    await send('查询当前节气');
    expect(executedArguments, hasLength(2));
    expect(executedArguments.last, isEmpty,
        reason: '没有指定节气时由 App 服务读取当前真实节气，不要求模型补算');
    expect(find.textContaining('App 当前节气'), findsOneWidget);
    expect(pageOpened, isFalse);
    expect(service.sentTexts, hasLength(2));

    final conversations = await store.getAssistantConversations();
    expect(conversations, hasLength(1));
    final messages = await store.getAssistantMessages(
      conversationId: conversations.single['id'] as int,
    );
    final resultMessages = messages.where(
      (message) =>
          message['role'] == 'assistant' &&
          (message['content'] as String).contains('现有节气知识资产中的原始内容'),
    ).toList(growable: false);
    expect(resultMessages, hasLength(2));
    final specifiedMetadata = AssistantMessageMetadata.decode(
      resultMessages.first['metadata'] as String,
    );
    expect(specifiedMetadata.toolId, 'solar_terms');
    expect(specifiedMetadata.toolStatus, 'SUCCEEDED');
    expect(specifiedMetadata.toolArguments, const {'term': '立春'});
    expect(specifiedMetadata.sourceIds, sources);
    final currentMetadata = AssistantMessageMetadata.decode(
      resultMessages.last['metadata'] as String,
    );
    expect(currentMetadata.toolId, 'solar_terms');
    expect(currentMetadata.toolStatus, 'SUCCEEDED');
    expect(currentMetadata.toolArguments, isEmpty);
    expect(currentMetadata.sourceIds, sources);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Headless 结果契约失败时记录失败终态且不持久化', (tester) async {
    const traceId = 'abcdef0123456789abcdef0123456789';
    final events = <AiTraceEvent>[];
    final recorder = AiTraceRecorder(
      enabled: true,
      writer: (event) async => events.add(event),
      idFactory: () => traceId,
      clock: () => DateTime(2026, 11, 12, 14),
    );
    final service = _TextSendService();
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: _store,
          service: service,
          traceRecorder: recorder,
          testHeadlessToolExecutor: (arguments) => AssistantToolResult(
            toolId: 'wrong-tool-id',
            title: '无效测试结果',
            values: const {'结果': '不应进入会话'},
            arguments: arguments,
            sourceIds: const ['local-engine:test'],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField),
      '帮我推算五运六气 2026-11-12',
    );
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Headless 工具结果未通过契约校验'), findsOneWidget);
    expect(find.textContaining('不应进入会话'), findsNothing);
    expect(service.sentTexts, isEmpty);
    final conversations = await _store.getAssistantConversations();
    expect(conversations, isEmpty);
    expect(
      events.where((event) => event.stage == AiTraceStage.resultValidation)
          .single.status,
      AiTraceStatus.failed,
    );
    expect(
      events.where((event) => event.stage == AiTraceStage.resultValidation)
          .single.errorCode,
      'RESULT_CONTRACT_INVALID',
    );
    expect(
      events.where((event) => event.stage == AiTraceStage.persistence)
          .single.status,
      AiTraceStatus.notStarted,
    );
    expect(
      events.where((event) => event.stage == AiTraceStage.persistence)
          .single.errorCode,
      'RESULT_CONTRACT_INVALID',
    );
    expect(
      events.where((event) => event.stage == AiTraceStage.finalRender)
          .single.status,
      AiTraceStatus.succeeded,
    );
    expect(
      events.where((event) => event.stage == AiTraceStage.finalRender)
          .single.errorCode,
      'RESULT_CONTRACT_INVALID',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Native 发送失败后记录 finalRender 失败提示终态', (tester) async {
    const traceId = '50505050505050505050505050505050';
    final events = <AiTraceEvent>[];
    final recorder = AiTraceRecorder(
      enabled: true,
      writer: (event) async => events.add(event),
      idFactory: () => traceId,
      clock: () => DateTime(2026, 11, 12, 20),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: _store,
          service: _FailingTextSendService(),
          traceRecorder: recorder,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '你好');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(find.textContaining('native send failed in test'), findsOneWidget);
    final finalRender = events
        .where((event) =>
            event.traceId == traceId &&
            event.stage == AiTraceStage.finalRender)
        .single;
    expect(finalRender.status, AiTraceStatus.succeeded);
    expect(finalRender.errorCode, 'NATIVE_SEND_FAILED');
    expect(tester.takeException(), isNull);
  });

  testWidgets('症状整理空结果和用户确认路径都记录 finalRender 终态',
      (tester) async {
    const sendTraceId = '10101010101010101010101010101010';
    const emptyTraceId = '20202020202020202020202020202020';
    const confirmedTraceId = '30303030303030303030303030303030';
    final nextTraceIds = [sendTraceId, emptyTraceId, confirmedTraceId];
    final events = <AiTraceEvent>[];
    final recorder = AiTraceRecorder(
      enabled: true,
      writer: (event) async => events.add(event),
      idFactory: () => nextTraceIds.removeAt(0),
      clock: () => DateTime(2026, 11, 12, 20),
    );
    final service = _SequencedSymptomsTraceService([
      const LocalAiSymptomDraft(sourceTruncated: true),
      const LocalAiSymptomDraft(
        mainComplaint: '间断头痛',
        duration: '三天',
      ),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: _store,
          service: service,
          traceRecorder: recorder,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '我间断头痛三天');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('整理本次症状'));
    await tester.pumpAndSettle();
    expect(
      find.text('原始输入记录曾被裁剪，但本次未提取到可核对内容。请补充遗漏描述后重新整理。'),
      findsOneWidget,
    );
    final emptyFinalRender = events
        .where((event) =>
            event.traceId == emptyTraceId &&
            event.stage == AiTraceStage.finalRender)
        .single;
    expect(emptyFinalRender.status, AiTraceStatus.succeeded);
    expect(emptyFinalRender.errorCode, 'EMPTY_SYMPTOM_DRAFT');

    await tester.tap(find.text('整理本次症状'));
    await tester.pumpAndSettle();
    expect(find.text('核对症状整理'), findsOneWidget);
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认这份整理'));
    await tester.pumpAndSettle();

    final confirmedFinalRender = events
        .where((event) =>
            event.traceId == confirmedTraceId &&
            event.stage == AiTraceStage.finalRender)
        .single;
    expect(confirmedFinalRender.status, AiTraceStatus.succeeded);
    expect(confirmedFinalRender.errorCode, isNull);
    expect(service.extractedTraceIds, [emptyTraceId, confirmedTraceId]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Page Tool 结果复用请求 TRACE ID 并记录执行、校验、持久化与恢复终态',
      (tester) async {
    const traceId = 'abcdefabcdefabcdefabcdefabcdefab';
    final events = <AiTraceEvent>[];
    final recorder = AiTraceRecorder(
      enabled: true,
      writer: (event) async => events.add(event),
      idFactory: () => traceId,
      clock: () => DateTime(2026, 11, 12, 20),
    );
    final service = _PageToolTraceService();
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: _store,
          service: service,
          traceRecorder: recorder,
          testToolRouteBuilder: (tool, arguments) => Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  key: const ValueKey('complete-page-tool'),
                  onPressed: () => Navigator.of(context).pop(
                    AssistantToolResult(
                      toolId: tool.id,
                      title: tool.title,
                      values: const {'结果': '页面结果已回传'},
                      arguments: arguments.values,
                      sourceIds: const ['local-engine:page-tool-test'],
                    ),
                  ),
                  child: const Text('完成页面工具'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '打开五运六气推算页面');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();
    expect(find.text('打开五运六气推算'), findsNothing);
    expect(find.byKey(const ValueKey('complete-page-tool')), findsOneWidget);
    expect(find.text('完成页面工具'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('complete-page-tool')));
    await tester.pumpAndSettle();

    expect(find.textContaining('页面结果已回传'), findsOneWidget);
    expect(service.restoredTranscripts, hasLength(1));
    final conversations = await _store.getAssistantConversations();
    expect(conversations, hasLength(1));
    final messages = (await _store.getAssistantMessages(
      conversationId: conversations.single['id'] as int,
    ))
        .where((message) =>
            message['role'] == 'user' || message['role'] == 'assistant')
        .toList(growable: false);
    expect(messages, hasLength(3));
    final pageResultMessage = messages.firstWhere(
      (message) =>
          (message['content'] as String).contains('页面结果已回传'),
    );
    final resultMetadata = AssistantMessageMetadata.decode(
      pageResultMessage['metadata'] as String,
    );
    expect(resultMetadata.toolId, 'yunqi');
    expect(resultMetadata.toolStatus, 'SUCCEEDED');
    expect(resultMetadata.sourceIds, const ['local-engine:page-tool-test']);
    expect(resultMetadata.traceId, traceId);
    expect(messages.last['role'], 'assistant');
    expect(messages.last['content'], contains('已收到你的描述'));

    final toolExecutionEvents = events
        .where((event) => event.stage == AiTraceStage.toolExecution)
        .toList(growable: false);
    expect(toolExecutionEvents.map((event) => event.status), containsAll([
      AiTraceStatus.notStarted,
      AiTraceStatus.succeeded,
    ]));
    expect(
      events.where((event) => event.stage == AiTraceStage.businessExecution)
          .single.status,
      AiTraceStatus.succeeded,
    );
    expect(
      events.where((event) => event.stage == AiTraceStage.resultValidation)
          .map((event) => event.status),
      containsAll([AiTraceStatus.succeeded, AiTraceStatus.succeeded]),
    );
    expect(
      events.where((event) => event.stage == AiTraceStage.persistence)
          .last.status,
      AiTraceStatus.succeeded,
    );
    expect(
      events.where((event) => event.stage == AiTraceStage.persistedState)
          .single.status,
      AiTraceStatus.succeeded,
    );
    expect(
      events.where((event) => event.stage == AiTraceStage.finalRender)
          .last.status,
      AiTraceStatus.succeeded,
    );
    expect(events.every((event) => event.traceId == traceId), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Page Tool 结果持久化状态未知时显示告警且不自动重跑工具',
      (tester) async {
    const traceId = 'fedcba9876543210fedcba9876543210';
    final events = <AiTraceEvent>[];
    final recorder = AiTraceRecorder(
      enabled: true,
      writer: (event) async => events.add(event),
      idFactory: () => traceId,
      clock: () => DateTime(2026, 11, 13, 18),
    );
    final store = _MemoryConversationStore();
    final service = _PageToolTraceService();
    var pageResultReturned = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: store,
          service: service,
          traceRecorder: recorder,
          testToolRouteBuilder: (tool, arguments) => Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  key: const ValueKey('complete-page-tool-persistence-failure'),
                  onPressed: () {
                    pageResultReturned += 1;
                    Navigator.of(context).pop(
                      AssistantToolResult(
                        toolId: tool.id,
                        title: tool.title,
                        values: const {'结果': '页面结果已回传'},
                        arguments: arguments.values,
                        sourceIds: const ['local-engine:page-tool-test'],
                      ),
                    );
                  },
                  child: const Text('完成页面工具'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '打开五运六气推算页面');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('complete-page-tool-persistence-failure')),
        findsOneWidget);
    expect(find.text('完成页面工具'), findsOneWidget);

    // Fail only the tool-result row; the initial request has already been saved.
    store.failNextSingleMessageSave = true;
    await tester.tap(
      find.byKey(const ValueKey('complete-page-tool-persistence-failure')),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('页面结果已回传'), findsOneWidget);
    expect(
      find.textContaining('历史保存状态未知'),
      findsOneWidget,
    );
    expect(find.textContaining('未自动重跑'), findsOneWidget);
    expect(pageResultReturned, 1);

    final conversations = await store.getAssistantConversations();
    expect(conversations, hasLength(1));
    final persisted = await store.getAssistantMessages(
      conversationId: conversations.single['id'] as int,
    );
    expect(
      persisted.any((message) =>
          (message['content'] as String).contains('页面结果已回传')),
      isFalse,
      reason: '故障注入必须真实命中工具结果写入失败，不能假装历史已保存',
    );

    final persistenceFailure = events.singleWhere(
      (event) =>
          event.stage == AiTraceStage.persistence &&
          event.errorCode == 'TOOL_RESULT_PERSISTENCE_UNKNOWN',
    );
    expect(persistenceFailure.status, AiTraceStatus.unknown);
    final persistedStateFailure = events.singleWhere(
      (event) =>
          event.stage == AiTraceStage.persistedState &&
          event.errorCode == 'TOOL_RESULT_PERSISTENCE_UNKNOWN',
    );
    expect(persistedStateFailure.status, AiTraceStatus.unknown);
    expect(tester.takeException(), isNull);
  });

  testWidgets('TRACE 开启时同一轮 ID 贯穿 Native 调用与 user/assistant metadata',
      (tester) async {
    const traceId = '0123456789abcdef0123456789abcdef';
    final events = <AiTraceEvent>[];
    final recorder = AiTraceRecorder(
      enabled: true,
      writer: (event) async {
        events.add(event);
      },
      idFactory: () => traceId,
      clock: () => DateTime(2026, 11, 12, 12),
    );
    final service = _TextSendService();

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(service: service,
          conversationStore: _store,
          traceRecorder: recorder,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '你好');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(service.sentTraceIds, [traceId]);
    final conversations = await _store.getAssistantConversations();
    expect(conversations, hasLength(1));
    final conversationId = conversations.single['id'] as int;
    final messages = (await _store.getAssistantMessages(
      conversationId: conversationId,
    ))
        .where((message) =>
            message['role'] == 'user' || message['role'] == 'assistant')
        .toList(growable: false);
    expect(messages, hasLength(2));
    final userMetadata = AssistantMessageMetadata.decode(
      messages[0]['metadata'] as String,
    );
    final assistantMetadata = AssistantMessageMetadata.decode(
      messages[1]['metadata'] as String,
    );
    expect(userMetadata.traceId, traceId);
    expect(assistantMetadata.traceId, traceId);
    expect(events.map((event) => event.stage), containsAll([
      AiTraceStage.input,
      AiTraceStage.retrieval,
      AiTraceStage.contextAssembly,
      AiTraceStage.modelInput,
      AiTraceStage.nativeInference,
      AiTraceStage.modelOutput,
      AiTraceStage.persistence,
      AiTraceStage.finalRender,
    ]));
    expect(events.where((event) => event.stage == AiTraceStage.retrieval)
        .every((event) => event.sourceIds.isEmpty), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('E4B 意图判别失败时退回确定性澄清，不执行任一工具', (tester) async {
    final service = _FailingIntentSelectionService();
    const traceId = 'fedcba9876543210fedcba9876543210';
    final recorder = AiTraceRecorder(
      enabled: true,
      writer: (_) async {},
      idFactory: () => traceId,
      clock: () => DateTime(2026, 11, 13, 14),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(service: service,
          conversationStore: _store,
          traceRecorder: recorder,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('切换助手角色'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('玄学大师').last);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField),
      '推算五运六气，并查询黄历',
    );
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(service.intentQueries, ['推算五运六气，并查询黄历']);
    expect(service.intentCandidateIds, [
      ['yunqi', 'almanac'],
    ]);
    expect(find.textContaining('多个工具'), findsOneWidget);
    expect(find.text('打开八字排盘'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('含个人症状的歧义请求不把健康文本送入工具意图模型', (tester) async {
    final service = _TextSendService(
      intentResolution: const LocalAiIntentResolution(
        action: LocalAiIntentAction.select,
        toolId: 'bazi',
        backend: 'cpu',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(service: service,
          conversationStore: _store,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField),
      '我最近三天口苦，帮我排个盘',
    );
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(service.intentQueries, isEmpty);
    expect(service.sentTexts, ['我最近三天口苦，帮我排个盘']);
    expect(service.sentContexts, hasLength(1));
    expect(service.sentContexts.single, contains('当前角色：问诊助手'));
    expect(find.text('打开八字排盘'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('E4B 只从 Headless 候选中选择，并在当前对话回传真实工具结果', (tester) async {
    const traceId = '0123456789abcdef0123456789abcdef';
    final events = <AiTraceEvent>[];
    final recorder = AiTraceRecorder(
      enabled: true,
      writer: (event) async => events.add(event),
      idFactory: () => traceId,
      clock: () => DateTime(2026, 11, 13, 13),
    );
    final service = _TextSendService(
      intentResolution: const LocalAiIntentResolution(
        action: LocalAiIntentAction.select,
        toolId: 'almanac',
        backend: 'cpu',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(service: service,
          conversationStore: _store,
          traceRecorder: recorder,
          testHeadlessToolExecutor: (arguments) async => AssistantToolResult(
            toolId: 'almanac',
            title: '每日黄历',
            values: const {'宜': '测试事项'},
            arguments: Map<String, String>.unmodifiable(arguments),
            sourceIds: const ['test:almanac'],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('切换助手角色'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('玄学大师').last);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField),
      '推算五运六气，并查询黄历',
    );
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(service.intentQueries, ['推算五运六气，并查询黄历']);
    expect(service.intentCandidateIds, [
      ['yunqi', 'almanac'],
    ]);
    expect(service.intentTraceIds, [traceId]);
    expect(find.textContaining('每日黄历'), findsNothing);
    expect(find.textContaining('宜：测试事项'), findsOneWidget);
    expect(find.text('打开每日黄历'), findsNothing);
    expect(events.map((event) => event.stage), containsAll([
      AiTraceStage.nativeInference,
      AiTraceStage.modelOutput,
      AiTraceStage.resultValidation,
      AiTraceStage.route,
      AiTraceStage.dispatch,
    ]));
    expect(tester.takeException(), isNull);
  });

  testWidgets('玄学模式普通文本也使用同一轮 TRACE ID 和上下文阶段', (tester) async {
    const traceId = 'abcdef0123456789abcdef0123456789';
    final events = <AiTraceEvent>[];
    final recorder = AiTraceRecorder(
      enabled: true,
      writer: (event) async => events.add(event),
      idFactory: () => traceId,
      clock: () => DateTime(2026, 11, 12, 13),
    );
    final service = _TextSendService();

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(service: service,
          conversationStore: _store,
          traceRecorder: recorder,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('切换助手角色'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('玄学大师').last);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '介绍传统术数文化的历史背景');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(service.sentTraceIds, [traceId]);
    final metaphysicsRequest = jsonDecode(
      service.structuredReasoningContexts.single.split('\n').skip(1).join('\n'),
    ) as Map<String, dynamic>;
    expect(metaphysicsRequest['mode'], 'metaphysics');
    expect(events.map((event) => event.stage), containsAll([
      AiTraceStage.input,
      AiTraceStage.contextAssembly,
      AiTraceStage.modelInput,
      AiTraceStage.nativeInference,
      AiTraceStage.modelOutput,
      AiTraceStage.persistence,
      AiTraceStage.finalRender,
    ]));
    expect(tester.takeException(), isNull);
  });

  testWidgets('玄学模式普通文本调用也必须透传本轮 TRACE ID', (tester) async {
    const traceId = 'abcdef0123456789abcdef0123456789';
    final events = <AiTraceEvent>[];
    final recorder = AiTraceRecorder(
      enabled: true,
      writer: (event) async => events.add(event),
      idFactory: () => traceId,
      clock: () => DateTime(2026, 11, 12, 12),
    );
    final service = _TextSendService();

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(service: service,
          conversationStore: _store,
          traceRecorder: recorder,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('切换助手角色'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('玄学大师').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '介绍紫微斗数的文化背景');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(service.sentTraceIds, [traceId]);
    expect(service.sentContexts.single, contains('玄学大师'));
    final metaphysicsRequest = jsonDecode(
      service.structuredReasoningContexts.single.split('\n').skip(1).join('\n'),
    ) as Map<String, dynamic>;
    expect(metaphysicsRequest['mode'], 'metaphysics');
    expect(events.map((event) => event.stage), containsAll([
      AiTraceStage.input,
      AiTraceStage.nativeInference,
      AiTraceStage.modelOutput,
      AiTraceStage.persistence,
      AiTraceStage.finalRender,
    ]));
    expect(tester.takeException(), isNull);
  });

  testWidgets('梅花数字起卦在助手对话内执行并自动解释真实结果', (tester) async {
    final store = _MemoryConversationStore();
    final service = _TextSendService();
    final events = <AiTraceEvent>[];
    var pageOpened = false;
    Map<String, String>? executedArguments;
    var executionCount = 0;
    var traceSequence = 0;
    final traceIds = [
      '11111111111111111111111111111111',
      '22222222222222222222222222222222',
    ];
    final recorder = AiTraceRecorder(
      enabled: true,
      writer: (event) async => events.add(event),
      idFactory: () => traceIds[traceSequence++],
      clock: () => DateTime(2026, 11, 13, 12),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: store,
          service: service,
          traceRecorder: recorder,
          testToolRouteBuilder: (_, __) {
            pageOpened = true;
            return const Scaffold(body: Text('不应打开梅花页面'));
          },
          testHeadlessToolExecutor: (arguments) {
            executionCount += 1;
            executedArguments = Map<String, String>.unmodifiable(arguments);
            return AssistantToolResult(
              toolId: 'meihua',
              title: '梅花易数数字起卦',
              values: const {
                '第一数（上卦）': '3',
                '第二数（下卦）': '7',
                '主卦': '第17卦 泽雷随',
                '互卦': '第53卦 风山渐',
                '变卦': '第25卦 天雷无妄',
                '推算过程': '数字起卦结果由 App 原有算法返回',
              },
              arguments: Map<String, String>.unmodifiable(arguments),
              sourceIds: const [
                'local-engine:meihua',
                'local-data:yijing-hexagrams',
              ],
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField).first,
      '梅花易数起卦，用 3 和 7，公历日期 2026-11-13',
    );
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(executionCount, 1);
    expect(executedArguments, const {
      'method': 'number',
      'first': '3',
      'second': '7',
      'date': '2026-11-13',
    });
    expect(find.textContaining('第17卦 泽雷随'), findsOneWidget);
    expect(find.textContaining('第53卦 风山渐'), findsOneWidget);
    expect(pageOpened, isFalse);
    expect(service.sentTexts, hasLength(1));
    expect(
      service.sentTexts.single,
      contains('直接解释实际输入、关键输出、字段含义'),
    );

    final conversations = await store.getAssistantConversations();
    expect(conversations, hasLength(1));
    final messages = await store.getAssistantMessages(
      conversationId: conversations.single['id'] as int,
    );
    final resultMessage = messages.firstWhere(
      (message) =>
          (message['content'] as String).contains('第17卦 泽雷随'),
    );
    final metadata = AssistantMessageMetadata.decode(
      resultMessage['metadata'] as String,
    );
    expect(metadata.toolId, 'meihua');
    expect(metadata.toolStatus, 'SUCCEEDED');
    expect(metadata.toolArguments, const {
      'method': 'number',
      'first': '3',
      'second': '7',
      'date': '2026-11-13',
    });
    expect(metadata.sourceIds, const [
      'local-engine:meihua',
      'local-data:yijing-hexagrams',
    ]);
    expect(events.map((event) => event.stage), containsAll([
      AiTraceStage.argumentValidation,
      AiTraceStage.businessExecution,
      AiTraceStage.resultValidation,
      AiTraceStage.persistence,
      AiTraceStage.finalRender,
    ]));
    expect(
      events.any((event) =>
          event.stage == AiTraceStage.businessExecution &&
          event.toolId == 'meihua' &&
          event.status == AiTraceStatus.succeeded),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('小六壬助手只追问缺失参数并在对话中执行真实规则结果',
      (tester) async {
    final store = _MemoryConversationStore();
    final service = _TextSendService();
    final executedArguments = <Map<String, String>>[];
    var pageOpened = false;

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: store,
          service: service,
          testToolRouteBuilder: (_, __) {
            pageOpened = true;
            return const Scaffold(body: Text('不应打开小六壬页面'));
          },
          testHeadlessToolExecutor: (arguments) async {
            executedArguments.add(Map<String, String>.unmodifiable(arguments));
            return XiaoliurenToolExecutor.execute(arguments);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> send(String value) async {
      await tester.enterText(find.byType(TextField).first, value);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
    }

    await send('帮我用小六壬起课');
    expect(find.textContaining('目前还缺少：公历日期'), findsOneWidget);
    expect(find.textContaining('目前还缺少：公历日期、'), findsNothing);
    expect(executedArguments, isEmpty);
    expect(service.sentTexts, isEmpty);
    expect(pageOpened, isFalse);

    await send('公历日期：2026-11-14');
    expect(
      find.textContaining('已识别的信息：公历日期：2026-11-14'),
      findsOneWidget,
    );
    expect(find.textContaining('目前还缺少：时辰'), findsOneWidget);
    expect(find.textContaining('目前还缺少：时辰、'), findsNothing);
    expect(executedArguments, isEmpty);
    expect(service.sentTexts, isEmpty);

    final conversationsBeforeExecute = await store.getAssistantConversations();
    final pendingMessages = await store.getAssistantMessages(
      conversationId: conversationsBeforeExecute.single['id'] as int,
    );
    final pendingMetadata = AssistantMessageMetadata.decode(
      pendingMessages.last['metadata'] as String,
    );
    expect(pendingMetadata.toolId, 'xiaoliuren');
    expect(pendingMetadata.toolStatus, 'AWAITING_PARAMETERS');
    expect(pendingMetadata.toolArguments, const {'date': '2026-11-14'});

    await send('午时，通行掌诀');
    expect(executedArguments, hasLength(1));
    expect(executedArguments.single, const {
      'date': '2026-11-14',
      'hour': '午时',
      'rule': 'common',
    });
    expect(find.textContaining('时辰：午时'), findsOneWidget);
    expect(find.textContaining('【小六壬起课执行结果】'), findsNothing);
    expect(find.text('打开小六壬起课'), findsNothing);
    expect(pageOpened, isFalse);
    expect(service.sentTexts, hasLength(1));
    expect(service.sentTexts.single, contains('直接解释实际输入'));
    expect(service.sentTexts.single, isNot(contains('小六壬起课')));
    expect(service.sentContexts.single, contains('当前角色：玄学大师'));

    final conversations = await store.getAssistantConversations();
    final messages = await store.getAssistantMessages(
      conversationId: conversations.single['id'] as int,
    );
    final resultMessage = messages.firstWhere((message) {
      final metadata = AssistantMessageMetadata.decode(
        message['metadata'] as String? ?? '',
      );
      return message['role'] == 'assistant' &&
          metadata.toolId == 'xiaoliuren' &&
          metadata.toolStatus == 'SUCCEEDED' &&
          metadata.replayable == false;
    });
    final metadata = AssistantMessageMetadata.decode(
      resultMessage['metadata'] as String,
    );
    expect(resultMessage['role'], 'assistant');
    expect(metadata.toolId, 'xiaoliuren');
    expect(metadata.toolStatus, 'SUCCEEDED');
    expect(metadata.toolArguments, const {
      'date': '2026-11-14',
      'hour': '午时',
      'rule': 'common',
    });
    expect(metadata.sourceIds, const [
      'local-engine:xiaoliuren',
      'local-data:xiaoliuren-rule-data',
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('易经数字起卦在对话中分轮追问、执行并持久化来源', (tester) async {
    final store = _MemoryConversationStore();
    final service = _TextSendService();
    final executedArguments = <Map<String, String>>[];
    var pageOpened = false;

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: store,
          service: service,
          testToolRouteBuilder: (_, __) {
            pageOpened = true;
            return const Scaffold(body: Text('不应打开易经页面'));
          },
          testHeadlessToolExecutor: (arguments) async {
            executedArguments.add(Map<String, String>.unmodifiable(arguments));
            return YiJingToolExecutor.execute(arguments);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> send(String value) async {
      await tester.enterText(find.byType(TextField).first, value);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
    }

    await send('帮我用易经数字起卦');
    expect(find.textContaining('目前还缺少：第一数'), findsOneWidget);
    expect(find.textContaining('目前还缺少：第一数、'), findsNothing);
    expect(executedArguments, isEmpty);
    expect(service.sentTexts, isEmpty);
    expect(pageOpened, isFalse);

    await send('第一数：3');
    expect(find.textContaining('目前还缺少：第二数'), findsOneWidget);
    expect(executedArguments, isEmpty);

    final conversationsBeforeExecution = await store.getAssistantConversations();
    final pendingRows = await store.getAssistantMessages(
      conversationId: conversationsBeforeExecution.single['id'] as int,
    );
    final pendingMetadata = AssistantMessageMetadata.decode(
      pendingRows.last['metadata'] as String,
    );
    expect(pendingMetadata.toolId, 'yijing');
    expect(pendingMetadata.toolStatus, 'AWAITING_PARAMETERS');
    expect(pendingMetadata.toolArguments, const {
      'method': 'number',
      'first': '3',
    });

    await send('第二数：7');
    expect(executedArguments, hasLength(1));
    expect(executedArguments.single, const {
      'method': 'number',
      'first': '3',
      'second': '7',
    });
    expect(find.textContaining('本卦：'), findsOneWidget);
    expect(find.textContaining('【易经起卦执行结果】'), findsNothing);
    expect(pageOpened, isFalse);
    expect(service.sentTexts, hasLength(1));
    expect(service.sentTexts.single, contains('直接解释实际输入'));

    final conversations = await store.getAssistantConversations();
    final rows = await store.getAssistantMessages(
      conversationId: conversations.single['id'] as int,
    );
    final resultRow = rows.firstWhere((row) {
      final metadata =
          AssistantMessageMetadata.decode(row['metadata'] as String? ?? '');
      return metadata.toolId == 'yijing' && metadata.replayable == false;
    });
    final metadata = AssistantMessageMetadata.decode(
      resultRow['metadata'] as String,
    );
    expect(metadata.toolId, 'yijing');
    expect(metadata.toolStatus, 'SUCCEEDED');
    expect(metadata.toolArguments, const {
      'method': 'number',
      'first': '3',
      'second': '7',
    });
    expect(metadata.sourceIds, const [
      'local-engine:yijing',
      'local-data:yijing-hexagrams',
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('易经手动选卦支持分轮补充上下卦和静卦参数', (tester) async {
    final store = _MemoryConversationStore();
    final service = _TextSendService();
    final executedArguments = <Map<String, String>>[];

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: store,
          service: service,
          testHeadlessToolExecutor: (arguments) async {
            executedArguments.add(Map<String, String>.unmodifiable(arguments));
            return YiJingToolExecutor.execute(arguments);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> send(String value) async {
      await tester.enterText(find.byType(TextField).first, value);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
    }

    await send('帮我用易经手动选卦');
    expect(find.textContaining('目前还缺少：上卦'), findsOneWidget);
    expect(find.textContaining('目前还缺少：上卦、'), findsNothing);
    expect(executedArguments, isEmpty);

    await send('上卦乾');
    expect(find.textContaining('目前还缺少：下卦'), findsOneWidget);
    expect(find.textContaining('目前还缺少：下卦、'), findsNothing);
    await send('下卦坤，静卦');
    expect(executedArguments, hasLength(1));
    expect(executedArguments.single, const {
      'method': 'manual',
      'upper': '1',
      'lower': '8',
      'moving': '0',
    });
    expect(find.textContaining('本卦：'), findsOneWidget);
    expect(find.textContaining('【易经起卦执行结果】'), findsNothing);
    expect(service.sentTexts, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('易经当前时间和铜钱模式只使用 App 注入并保存实际执行值',
      (tester) async {
    final store = _MemoryConversationStore();
    final service = _TextSendService();
    final executedArguments = <Map<String, String>>[];

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: store,
          service: service,
          testHeadlessToolExecutor: (arguments) async {
            executedArguments.add(Map<String, String>.unmodifiable(arguments));
            return YiJingToolExecutor.execute(arguments);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> send(String value) async {
      await tester.enterText(find.byType(TextField).first, value);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
    }

    await send('帮我按当前时间用易经起卦');
    expect(executedArguments, hasLength(1));
    expect(executedArguments.first['method'], 'time');
    final actualAt = DateTime.tryParse(executedArguments.first['at'] ?? '');
    expect(actualAt, isNotNull);
    expect(actualAt!.toIso8601String(), executedArguments.first['at']);

    await send('帮我用易经铜钱摇卦');
    expect(executedArguments, hasLength(2));
    expect(executedArguments.last['method'], 'coins');
    final coinValues = executedArguments.last['coins']!
        .split(',')
        .map(int.parse)
        .toList(growable: false);
    expect(coinValues, hasLength(6));
    expect(coinValues.every(const {6, 7, 8, 9}.contains), isTrue);
    expect(service.sentTexts, hasLength(2));

    final conversations = await store.getAssistantConversations();
    final rows = await store.getAssistantMessages(
      conversationId: conversations.single['id'] as int,
    );
    final persistedToolRows = rows.where((row) {
      final metadata = AssistantMessageMetadata.decode(row['metadata'] as String? ?? '');
      return metadata.toolId == 'yijing' &&
          metadata.toolStatus == 'SUCCEEDED' &&
          metadata.replayable == false;
    }).toList(growable: false);
    expect(persistedToolRows, hasLength(2));
    final timeMetadata = AssistantMessageMetadata.decode(
      persistedToolRows.first['metadata'] as String,
    );
    final coinsMetadata = AssistantMessageMetadata.decode(
      persistedToolRows.last['metadata'] as String,
    );
    expect(timeMetadata.toolArguments['at'], executedArguments.first['at']);
    expect(coinsMetadata.toolArguments['coins'], executedArguments.last['coins']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('梅花数字起卦在对话中分轮追问并恢复已提供参数，不打开页面',
      (tester) async {
    final store = _MemoryConversationStore();
    final service = _TextSendService();
    final executedArguments = <Map<String, String>>[];
    var pageOpened = false;

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: store,
          service: service,
          testToolRouteBuilder: (_, __) {
            pageOpened = true;
            return const Scaffold(body: Text('不应打开梅花页面'));
          },
          testHeadlessToolExecutor: (arguments) {
            executedArguments.add(Map<String, String>.unmodifiable(arguments));
            return AssistantToolResult(
              toolId: 'meihua',
              title: '梅花易数数字起卦',
              values: const {
                '第一数（上卦）': '3',
                '第二数（下卦）': '7',
                '主卦': '第17卦 泽雷随',
              },
              arguments: Map<String, String>.unmodifiable(arguments),
              sourceIds: const [
                'local-engine:meihua',
                'local-data:yijing-hexagrams',
              ],
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> send(String value) async {
      await tester.enterText(find.byType(TextField).first, value);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
    }

    await send('梅花易数数字起卦');
    expect(find.textContaining('目前还缺少：第一数（上卦）'), findsOneWidget);
    expect(find.textContaining('目前还缺少：第一数（上卦）、'), findsNothing);
    expect(executedArguments, isEmpty);
    expect(pageOpened, isFalse);

    await send('第一数：3');
    expect(find.textContaining('目前还缺少：第二数（下卦）'), findsOneWidget);
    expect(find.textContaining('第一数（上卦）：3'), findsOneWidget);
    expect(executedArguments, isEmpty);
    expect(pageOpened, isFalse);

    await send('7');
    expect(executedArguments, hasLength(1));
    expect(executedArguments.single['method'], 'number');
    expect(executedArguments.single['first'], '3');
    expect(executedArguments.single['second'], '7');
    expect(executedArguments.single['date'], isNotEmpty);
    expect(find.textContaining('第17卦 泽雷随'), findsOneWidget);
    expect(pageOpened, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('梅花起卦方式在对话中追问、执行并返回校验结果，不打开页面',
      (tester) async {
    final service = _TextSendService();
    final executedArguments = <Map<String, String>>[];
    var pageOpened = false;

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: _MemoryConversationStore(),
          service: service,
          testToolRouteBuilder: (_, __) {
            pageOpened = true;
            return const Scaffold(body: Text('不应打开梅花页面'));
          },
          testHeadlessToolExecutor: (arguments) {
            executedArguments.add(Map<String, String>.unmodifiable(arguments));
            final methodLabel = switch (arguments['method']) {
              'number' => '数字起卦',
              'time' => '时间起卦',
              'random' => '随机起卦',
              _ => '未知方式',
            };
            return AssistantToolResult(
              toolId: 'meihua',
              title: '梅花易数起卦',
              values: {
                '起卦方式': methodLabel,
                '公历日期': arguments['date'] ?? 'MISSING',
                '主卦': '第17卦 泽雷随',
                '推算过程': 'App 原有算法返回的实际执行结果',
              },
              arguments: Map<String, String>.unmodifiable(arguments),
              sourceIds: const [
                'local-engine:meihua',
                'local-data:yijing-hexagrams',
              ],
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> send(String value) async {
      await tester.enterText(find.byType(TextField).first, value);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
    }

    // Ambiguous method stays in the conversation and asks one targeted question.
    await send('梅花易数起卦，申时');
    expect(find.textContaining('请先选择：数字起卦、时间起卦或随机起卦'), findsOneWidget);
    expect(executedArguments, isEmpty);

    // The follow-up method and inputs are merged with the pending conversation.
    await send('时间起卦，公历日期 2026-11-13');
    expect(executedArguments, hasLength(1));
    expect(executedArguments.single, const {
      'method': 'time',
      'date': '2026-11-13',
      'hour_branch': '申',
    });
    expect(find.textContaining('时间起卦'), findsWidgets);

    await send('梅花易数随机起卦，公历日期 2026-11-13');
    expect(executedArguments, hasLength(2));
    expect(executedArguments.last, const {
      'method': 'random',
      'date': '2026-11-13',
    });

    await send('梅花易数数字起卦，用 3 和 7，公历日期 2026-11-13');
    expect(executedArguments, hasLength(3));
    expect(executedArguments.last, const {
      'method': 'number',
      'first': '3',
      'second': '7',
      'date': '2026-11-13',
    });
    expect(pageOpened, isFalse);
    expect(find.textContaining('第17卦 泽雷随'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('梅花时间起卦后天不静默回退到今天，日期由执行参数带入',
      (tester) async {
    final service = _TextSendService();
    final executedArguments = <Map<String, String>>[];

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: _MemoryConversationStore(),
          service: service,
          testHeadlessToolExecutor: (arguments) {
            executedArguments.add(Map<String, String>.unmodifiable(arguments));
            return AssistantToolResult(
              toolId: 'meihua',
              title: '梅花易数时间起卦',
              values: {
                '起卦方式': '时间起卦',
                '公历日期': arguments['date'] ?? 'MISSING',
                '主卦': '第17卦 泽雷随',
              },
              arguments: Map<String, String>.unmodifiable(arguments),
              sourceIds: const [
                'local-engine:meihua',
                'local-data:yijing-hexagrams',
              ],
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final now = DateTime.now();
    final expected = DateTime(now.year, now.month, now.day + 2);
    final expectedDate = '${expected.year.toString().padLeft(4, '0')}-'
        '${expected.month.toString().padLeft(2, '0')}-'
        '${expected.day.toString().padLeft(2, '0')}';

    await tester.enterText(find.byType(TextField).first, '梅花易数时间起卦，后天');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(executedArguments, hasLength(1));
    expect(executedArguments.single['method'], 'time');
    expect(executedArguments.single['date'], expectedDate);
    expect(
      executedArguments.single['date'] ==
          '${now.year.toString().padLeft(4, '0')}-'
          '${now.month.toString().padLeft(2, '0')}-'
          '${now.day.toString().padLeft(2, '0')}',
      isFalse,
      reason: '后天 must not silently fall back to today',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('称骨助手在当前对话分轮收集出生资料、后台执行并解释，不打开页面',
      (tester) async {
    final service = _TextSendService();
    final store = _MemoryConversationStore();
    final executedArguments = <Map<String, String>>[];
    var pageOpened = false;

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: store,
          service: service,
          testToolRouteBuilder: (_, __) {
            pageOpened = true;
            return const Scaffold(body: Text('不应打开称骨页面'));
          },
          testHeadlessToolExecutor: (arguments) {
            executedArguments.add(Map<String, String>.unmodifiable(arguments));
            return AssistantToolResult(
              toolId: 'chenggu',
              title: '袁天罡称骨',
              values: const {
                '出生公历': '1990-01-02 08:30',
                '总骨重': '4两2钱（42钱）',
                '称骨歌诀': '传统歌诀示例文本',
              },
              arguments: Map<String, String>.unmodifiable(arguments),
              sourceIds: const [
                'local-engine:chenggu',
                'local-data:chenggu-bone-weight',
              ],
              disclaimer: '仅供传统民俗文化学习参考。',
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> send(String value) async {
      await tester.enterText(find.byType(TextField).first, value);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
    }

    await send('帮我称骨');
    expect(find.textContaining('目前还缺少：出生日期（公历）'), findsOneWidget);
    expect(find.textContaining('出生时间（当地钟表时间）'), findsNothing);
    expect(executedArguments, isEmpty);
    expect(service.sentTexts, isEmpty,
        reason: '缺少简单参数时直接由确定性代码追问，不调用 E4B');
    expect(pageOpened, isFalse);

    await send('出生日期：1990年1月2日');
    expect(executedArguments, isEmpty);
    expect(find.textContaining('出生时间（当地钟表时间）').last, findsOneWidget);
    expect(pageOpened, isFalse);
    expect(service.sentTexts, isEmpty);

    await send('出生时间：08:30');
    expect(executedArguments, hasLength(1));
    expect(executedArguments.single, const {
      'birth_date': '1990-01-02',
      'birth_time': '08:30',
    });
    expect(find.textContaining('4两2钱（42钱）'), findsOneWidget);
    expect(pageOpened, isFalse);
    expect(
      service.sentTexts.any((value) =>
          value.contains('直接解释实际输入、关键输出、字段含义') &&
          value.contains('袁天罡称骨')),
      isFalse,
      reason: '解释请求不得复述工具名，且只在真实结果通过校验后发送',
    );
    expect(
      service.sentTexts.any((value) => value.contains('直接解释实际输入')),
      isTrue,
      reason: '只有真实执行结果通过来源和参数校验后才进入 AI 解释',
    );

    final conversations = await store.getAssistantConversations();
    final messages = await store.getAssistantMessages(
      conversationId: conversations.single['id'] as int,
    );
    final resultMessage = messages.firstWhere(
      (message) => (message['content'] as String).contains('4两2钱'),
    );
    final metadata = AssistantMessageMetadata.decode(
      resultMessage['metadata'] as String,
    );
    expect(metadata.toolId, 'chenggu');
    expect(metadata.toolStatus, 'SUCCEEDED');
    expect(metadata.toolArguments, const {
      'birth_date': '1990-01-02',
      'birth_time': '08:30',
    });
    expect(metadata.sourceIds, contains('local-engine:chenggu'));
    expect(metadata.sourceIds, contains('local-data:chenggu-bone-weight'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('黄帝四季歌在当前助手对话分轮追问、执行本地结果并解释，不打开页面',
      (tester) async {
    final service = _TextSendService();
    final store = _MemoryConversationStore();
    final executedArguments = <Map<String, String>>[];
    var pageOpened = false;

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: store,
          service: service,
          testToolRouteBuilder: (_, __) {
            pageOpened = true;
            return const Scaffold(body: Text('不应打开黄帝四季歌页面'));
          },
          testHeadlessToolExecutor: (arguments) {
            executedArguments.add(Map<String, String>.unmodifiable(arguments));
            return AssistantToolResult(
              toolId: 'huangdi_siji',
              title: '轩辕黄帝四季歌',
              values: const {
                '农历月份': '十二月',
                '季节口径': '冬',
                '出生时辰': '戌时',
                '对应部位': '腰',
                '命格标题': '冬月戌时',
                '部位诗': '本地四季歌表返回的诗句',
                '现有释义': 'App 本地数据返回的原有释义',
              },
              arguments: Map<String, String>.unmodifiable(arguments),
              sourceIds: const [
                'local-engine:huangdi-siji',
                'local-data:huangdi-siji-ge',
              ],
              disclaimer: '传统民俗文化资料，仅供文化学习参考。',
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> send(String value) async {
      await tester.enterText(find.byType(TextField).first, value);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
    }

    await send('查询黄帝四季歌');
    expect(find.textContaining('目前还缺少：出生日期（公历）'), findsOneWidget);
    expect(find.textContaining('出生时间（当地钟表时间）'), findsNothing);
    expect(executedArguments, isEmpty);
    expect(service.sentTexts, isEmpty,
        reason: '缺少简单参数时由确定性代码追问，不调用 E4B');
    expect(pageOpened, isFalse);

    await send('出生日期：1990年1月2日');
    expect(executedArguments, isEmpty);
    expect(find.textContaining('目前还缺少：出生时间（当地钟表时间）'), findsOneWidget);
    expect(service.sentTexts, isEmpty);
    expect(pageOpened, isFalse);

    await send('不要取消，出生时间：晚上8:30');
    expect(executedArguments, hasLength(1));
    expect(executedArguments.single, const {
      'birth_date': '1990-01-02',
      'birth_time': '20:30',
    });
    expect(find.textContaining('本地四季歌表返回的诗句'), findsOneWidget);
    expect(find.textContaining('冬月戌时'), findsOneWidget);
    expect(pageOpened, isFalse);
    expect(
      service.sentTexts.any((value) => value.contains('轩辕黄帝四季歌')),
      isFalse,
    );
    expect(
      service.sentTexts.any((value) => value.contains('直接解释实际输入')),
      isTrue,
      reason: '只有 Headless 真实结果通过来源/参数校验后才触发 AI 解释',
    );

    final conversations = await store.getAssistantConversations();
    final messages = await store.getAssistantMessages(
      conversationId: conversations.single['id'] as int,
    );
    final resultMessage = messages.firstWhere(
      (message) => (message['content'] as String).contains('本地四季歌表返回的诗句'),
    );
    final metadata = AssistantMessageMetadata.decode(
      resultMessage['metadata'] as String,
    );
    expect(metadata.toolId, 'huangdi_siji');
    expect(metadata.toolStatus, 'SUCCEEDED');
    expect(metadata.toolArguments, const {
      'birth_date': '1990-01-02',
      'birth_time': '20:30',
    });
    expect(metadata.sourceIds, contains('local-engine:huangdi-siji'));
    expect(metadata.sourceIds, contains('local-data:huangdi-siji-ge'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Core-5：20 轮知识追问与一次工具执行保持跨层身份和记忆隔离', (tester) async {
    await tester.runAsync(() => FormulaRepository.load());
    final store = _MemoryConversationStore();
    final service = _StructuredToolProposalService();
    var executionCalls = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          conversationStore: store,
          service: service,
          testHeadlessToolExecutor: (arguments) async {
            executionCalls++;
            return AssistantToolResult(
              toolId: 'yuxiaji_omen',
              title: '玉匣灵兆',
              values: const {
                '签文': '第七签',
                '解读': '仅供文化参考',
              },
              sourceIds: const ['local-engine:yuxiaji-omen:v1'],
              arguments: arguments,
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> sendAndWait(
      String value, {
      required int expectedNativeCalls,
      required int expectedVisibleMessages,
    }) async {
      await tester.enterText(find.byType(TextField).first, value);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        for (var attempt = 0; attempt < 200; attempt++) {
          final conversations = await store.getAssistantConversations();
          if (conversations.isNotEmpty) {
            final rows = await store.getAssistantMessages(
              conversationId: conversations.single['id'] as int,
            );
            final visibleCount = rows
                .where((row) =>
                    row['role'] == 'user' || row['role'] == 'assistant')
                .length;
            if (service.sentTexts.length >= expectedNativeCalls &&
                visibleCount >= expectedVisibleMessages) {
              return;
            }
          }
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      await tester.pumpAndSettle();
      expect(service.sentTexts, hasLength(expectedNativeCalls));
    }

    for (var turn = 1; turn <= 20; turn++) {
      final prompt = turn == 1
          ? '桔梗汤'
          : '桔梗汤第$turn轮追问：请继续解释方剂组成、配伍关系和方义。';
      await sendAndWait(
        prompt,
        expectedNativeCalls: turn,
        expectedVisibleMessages: turn * 2,
      );
    }

    expect(service.proposalCalls, 0);
    expect(service.resultExplanationCalls, 0);
    expect(service.structuredReasoningContexts, hasLength(20));
    final conversations = await store.getAssistantConversations();
    expect(conversations, hasLength(1));
    final conversationId = conversations.single['id'] as int;
    final firstTwentyEnvelopes = service.structuredReasoningContexts
        .map((context) => jsonDecode(
              context.split('\n').skip(1).join('\n'),
            ) as Map<String, dynamic>)
        .toList(growable: false);
    final firstTwentyRequestIds = firstTwentyEnvelopes
        .map((envelope) => envelope['requestId'] as String)
        .toSet();
    expect(firstTwentyRequestIds, hasLength(20));
    expect(
      firstTwentyEnvelopes.every(
        (envelope) => envelope['sessionId'] == conversationId,
      ),
      isTrue,
    );
    expect(firstTwentyEnvelopes.first['rankedEvidence'], isNotEmpty,
        reason: '首轮桔梗汤查询必须命中真实知识证据，而不是只验证空上下文');
    expect(
      service.sentSessionStateConversationIds
          .take(20)
          .every((id) => id == conversationId),
      isTrue,
    );
    expect(
      service.sentSessionStateContexts
          .take(20)
          .every((context) =>
              context == null ||
              (!context.contains('REASONING_TURN_PENDING') &&
                  !context.contains('TOOL_INVOCATION_CLAIMED'))),
      isTrue,
      reason: '持久化的 Native 推理 Ledger 和工具执行 Ledger 不得进入会话记忆',
    );
    expect(
      service.sentSessionStateContexts[19],
      contains('桔梗汤'),
      reason: '第 20 轮应能读取此前知识追问形成的会话记忆',
    );

    // The screen hides the mode selector while MediaQuery.viewInsets reports
    // a visible keyboard. Hide the fake IME and reset the test view inset so
    // the widget tree matches the post-keyboard state before switching modes.
    tester.testTextInput.hide();
    tester.view.viewInsets = const FakeViewPadding();
    await tester.pumpAndSettle();
    // The conversation ListView lazily builds its children. After 20 sends
    // it is positioned at the latest turn, so the mode selector at the top
    // does not exist in the widget tree until the list is scrolled back.
    await tester.drag(find.byType(ListView).first, const Offset(0, 5000));
    await tester.pumpAndSettle();
    expect(find.byTooltip('切换助手角色'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('切换助手角色'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('切换助手角色'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('工具助手').last);
    await tester.pumpAndSettle();
    await sendAndWait(
      '请按 App 当前时刻生成一个随机文化参考结果，并说明它的含义。',
      expectedNativeCalls: 21,
      expectedVisibleMessages: 40,
    );
    await tester.runAsync(() async {
      for (var attempt = 0; attempt < 200 && service.proposalCalls == 0; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await _pumpUntilFound(tester, find.byType(AlertDialog));
    expect(service.proposalCalls, 1);
    expect(executionCalls, 0,
        reason: 'ACTION_PROPOSAL 只形成候选，不得绕过用户确认');
    await tester.tap(find.text('确认执行'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      for (var attempt = 0;
          attempt < 200 && service.resultExplanationCalls == 0;
          attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      for (var attempt = 0; attempt < 200; attempt++) {
        final conversations = await store.getAssistantConversations();
        if (conversations.isNotEmpty) {
          final rows = await store.getAssistantMessages(
            conversationId: conversations.single['id'] as int,
          );
          final visibleCount = rows
              .where((row) =>
                  row['role'] == 'user' || row['role'] == 'assistant')
              .length;
          if (visibleCount >= 42) return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await tester.pumpAndSettle();

    expect(executionCalls, 1);
    expect(service.resultExplanationCalls, 1);
    expect(service.sentTexts, hasLength(22));
    expect(service.structuredReasoningContexts, hasLength(22));
    expect(service.rejectedReasoningRequestIds, hasLength(1));
    expect(
      service.finalizedReasoningAnswers,
      contains('基于 App 已验证结果的结构化解释。'),
    );
    expect(find.textContaining('基于 App 已验证结果的结构化解释。'), findsOneWidget);

    // Tool output is intentionally not duplicated into model-authored chat
    // text. Verify the App-owned source link opens the durable Ledger result.
    // Several earlier knowledge turns expose the same source-section label;
    // the final assistant reply is the one carrying the tool-result source.
    await tester.tap(find.text('本轮检索资料').last);
    await tester.pumpAndSettle();
    expect(find.text('App 工具执行结果'), findsOneWidget);
    await tester.tap(find.text('App 工具执行结果'));
    await tester.pumpAndSettle();
    expect(find.text('工具执行记录：玉匣灵兆'), findsOneWidget);
    expect(find.textContaining('第七签'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();

    final envelopes = service.structuredReasoningContexts
        .map((context) => jsonDecode(
              context.split('\n').skip(1).join('\n'),
            ) as Map<String, dynamic>)
        .toList(growable: false);
    final proposalEnvelope = envelopes.singleWhere(
      (envelope) =>
          (envelope['actionCapabilityAllowlist'] as List).isNotEmpty,
    );
    final resultEnvelope = envelopes.singleWhere(
      (envelope) => (envelope['executionResults'] as List).isNotEmpty,
    );
    expect(proposalEnvelope['sessionId'], conversationId);
    expect(resultEnvelope['sessionId'], conversationId);
    expect(proposalEnvelope['requestId'], isNot(resultEnvelope['requestId']));
    expect(resultEnvelope['actionCapabilityAllowlist'], isEmpty);
    expect(resultEnvelope['executionResults'], hasLength(1));
    expect(
      (resultEnvelope['executionResults'] as List).single['status'],
      'SUCCEEDED',
    );
    expect(
      (resultEnvelope['executionResults'] as List).single['resultValues'],
      containsPair('签文', '第七签'),
    );
    expect(
      service.sentContexts.last,
      isNot(contains('第七签')),
      reason: '真实工具结果只通过 executionResults 进入 Native；不得再次拼入自由文本上下文',
    );

    final rows = await store.getAssistantMessages(
      conversationId: conversationId,
    );
    final visibleRows = rows
        .where((row) => row['role'] == 'user' || row['role'] == 'assistant')
        .toList(growable: false);
    final reasoningRows = rows
        .where((row) =>
            row['role'] == 'tool' &&
            (row['content'] as String).startsWith('REASONING_TURN_'))
        .toList(growable: false);
    final businessLedgerRows = rows.where((row) {
      final key = row['invocation_key'];
      return key is String &&
          !key.startsWith('reasoning:') &&
          (key.endsWith(':claim') || key.endsWith(':terminal'));
    }).toList(growable: false);
    expect(visibleRows, hasLength(42));
    expect(reasoningRows, hasLength(44));
    expect(businessLedgerRows, hasLength(2));
    final ledgerRequestIds = reasoningRows
        .map((row) =>
            (jsonDecode(row['metadata'] as String) as Map<String, dynamic>)['requestId']
                as String)
        .toSet();
    final allRequestIds = envelopes
        .map((envelope) => envelope['requestId'] as String)
        .toSet();
    expect(ledgerRequestIds, allRequestIds);
    for (final row in businessLedgerRows) {
      final payload = jsonDecode(row['metadata'] as String) as Map<String, dynamic>;
      expect(payload['conversationId'], conversationId);
      expect(payload['requestId'], proposalEnvelope['requestId']);
    }
    final finalAssistant = visibleRows.lastWhere(
      (row) => row['role'] == 'assistant',
    );
    final finalMetadata = AssistantMessageMetadata.decode(
      finalAssistant['metadata'] as String,
    );
    expect(finalMetadata.reasoningRequestId, resultEnvelope['requestId']);
    expect(finalMetadata.toolId, 'yuxiaji_omen');
    expect(finalMetadata.toolStatus, 'SUCCEEDED');
    expect(
      store.lastSessionStateMessageLimit,
      SessionStateSnapshotBuilder.maxSessionMessages + 1,
      reason: '每轮推理只应读取有界的最近可见会话消息',
    );
    expect(
      service.sentSessionStateConversationIds.every(
        (id) => id == conversationId,
      ),
      isTrue,
    );
    expect(
      service.sentSessionStateContexts.every(
        (context) =>
            context == null ||
            (!context.contains('REASONING_TURN_PENDING') &&
                !context.contains('TOOL_INVOCATION_CLAIMED')),
      ),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });


  testWidgets('工具助手动作提案必须显式确认，并将 Ledger 回读结果作为只读下一轮输入', (tester) async {
    final store = _MemoryConversationStore();
    final service = _StructuredToolProposalService();
    var executionCalls = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          initialMode: AssistantMode.tools,
          conversationStore: store,
          service: service,
          testHeadlessToolExecutor: (arguments) async {
            executionCalls++;
            return AssistantToolResult(
              toolId: 'yuxiaji_omen',
              title: '玉匣灵兆',
              values: const {
                '签文': '第七签',
                '解读': '仅供文化参考',
              },
              sourceIds: const ['local-engine:yuxiaji-omen:v1'],
              arguments: arguments,
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField).first,
      '请按 App 当前时刻生成一个随机文化参考结果，并说明它的含义。',
    );
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      for (var attempt = 0; attempt < 200 && service.proposalCalls == 0; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    expect(service.proposalCalls, 1);
    await _pumpUntilFound(tester, find.byType(AlertDialog));
    await tester.pumpAndSettle();

    expect(service.proposalCalls, 1);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.textContaining('PRIVATE_MODEL_PROPOSAL_NARRATIVE_MUST_NOT_RENDER'), findsNothing);
    expect(executionCalls, 0, reason: '解析出 ACTION_PROPOSAL 不能直接调用工具');
    expect(store._messages.values.single.where((row) {
          final key = row['invocation_key'];
          return key is String &&
              !key.startsWith('reasoning:') &&
              (key.endsWith(':claim') || key.endsWith(':terminal'));
        }), isEmpty);

    await tester.tap(find.text('确认执行'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      for (var attempt = 0;
          attempt < 100 && service.resultExplanationCalls == 0;
          attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await tester.pumpAndSettle();

    expect(executionCalls, 1);
    expect(service.resultExplanationCalls, 1);
    expect(service.sentTexts, hasLength(2));
    final firstEnvelope = jsonDecode(
      service.structuredReasoningContexts.first.split('\n').last,
    ) as Map<String, dynamic>;
    final secondEnvelope = jsonDecode(
      service.structuredReasoningContexts.last.split('\n').last,
    ) as Map<String, dynamic>;
    expect(firstEnvelope['actionCapabilityAllowlist'], isNotEmpty);
    expect(secondEnvelope['actionCapabilityAllowlist'], isEmpty);
    expect(secondEnvelope['executionResults'], hasLength(1));
    expect(
      (secondEnvelope['executionResults'] as List).single['status'],
      'SUCCEEDED',
    );
    expect(
      (secondEnvelope['executionResults'] as List).single['resultValues'],
      containsPair('签文', '第七签'),
    );
    expect(
      (secondEnvelope['rankedEvidence'] as List)
          .any((item) => (item as Map)['evidenceId'].toString().startsWith('tool-result-')),
      isTrue,
    );
    expect(service.rejectedReasoningRequestIds, hasLength(1));
    expect(
      service.finalizedReasoningAnswers,
      contains('基于 App 已验证结果的结构化解释。'),
    );
    expect(find.textContaining('PRIVATE_MODEL_PROPOSAL_NARRATIVE_MUST_NOT_RENDER'), findsNothing);
    expect(find.textContaining('基于 App 已验证结果的结构化解释。'), findsOneWidget);
    expect(find.text('本轮检索资料'), findsOneWidget);
    await tester.tap(find.text('本轮检索资料'));
    await tester.pumpAndSettle();
    expect(find.text('App 工具执行结果'), findsOneWidget);
    await tester.tap(find.text('App 工具执行结果'));
    await tester.pumpAndSettle();
    expect(find.text('工具执行记录：玉匣灵兆'), findsOneWidget);
    expect(find.textContaining('第七签'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();

    final ledgerRows = store._messages.values.single
        .where((row) {
          final key = row['invocation_key'];
          return key is String &&
              !key.startsWith('reasoning:') &&
              (key.endsWith(':claim') || key.endsWith(':terminal'));
        })
        .toList(growable: false);
    expect(ledgerRows, hasLength(2));
    expect(ledgerRows.map((row) => row['content']), containsAll([
      'TOOL_INVOCATION_CLAIMED',
      'TOOL_INVOCATION_TERMINAL',
    ]));
    expect(tester.takeException(), isNull);
  });

  testWidgets('取消工具助手动作提案不创建 claim 也不调用执行器', (tester) async {
    final store = _MemoryConversationStore();
    final service = _StructuredToolProposalService();
    var executionCalls = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          initialMode: AssistantMode.tools,
          conversationStore: store,
          service: service,
          testHeadlessToolExecutor: (arguments) async {
            executionCalls++;
            return AssistantToolResult(
              toolId: 'yuxiaji_omen',
              title: '玉匣灵兆',
              values: const {
                '签文': '第七签',
                '解读': '仅供文化参考',
              },
              sourceIds: const ['local-engine:yuxiaji-omen:v1'],
              arguments: arguments,
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField).first,
      '请按 App 当前时刻生成一个随机文化参考结果，并说明它的含义。',
    );
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      for (var attempt = 0; attempt < 200 && service.proposalCalls == 0; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    expect(service.proposalCalls, 1);
    await _pumpUntilFound(tester, find.byType(AlertDialog));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();

    expect(executionCalls, 0);
    expect(service.sentTexts, hasLength(1));
    expect(service.finalizedReasoningAnswers.single, contains('已取消本次工具动作'));
    expect(service.rejectedReasoningRequestIds, isEmpty);
    expect(store._messages.values.single.where((row) {
          final key = row['invocation_key'];
          return key is String &&
              !key.startsWith('reasoning:') &&
              (key.endsWith(':claim') || key.endsWith(':terminal'));
        }), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('确认面板期间页面被卸载时拒绝动作提案且不执行工具', (tester) async {
    final store = _MemoryConversationStore();
    final service = _StructuredToolProposalService();
    final routeObserver = _ToolProposalRouteObserver();
    var executionCalls = 0;

    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [routeObserver],
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () {
                Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    settings: const RouteSettings(name: 'tool-proposal-screen'),
                    builder: (_) => LocalAiInterviewScreen(
                      initialMode: AssistantMode.tools,
                              conversationStore: store,
                      service: service,
                      testHeadlessToolExecutor: (arguments) async {
                        executionCalls++;
                        return AssistantToolResult(
                          toolId: 'yuxiaji_omen',
                          title: '玉匣灵兆',
                          values: const {'签文': '第七签'},
                          sourceIds: const ['local-engine:yuxiaji-omen:v1'],
                          arguments: arguments,
                        );
                      },
                    ),
                  ),
                );
              },
              child: const Text('打开工具助手测试页'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开工具助手测试页'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField).first,
      '请按 App 当前时刻生成一个随机文化参考结果，并说明它的含义。',
    );
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      for (var attempt = 0; attempt < 100 && service.proposalCalls == 0; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await tester.pumpAndSettle();

    expect(service.proposalCalls, 1);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(routeObserver.toolScreenRoute, isNotNull);

    // Remove only the screen route; keep the root Navigator/dialog alive so
    // the pending confirmation future completes after its owner is disposed.
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.removeRoute(routeObserver.toolScreenRoute!);
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('确认执行'));
    await tester.pumpAndSettle();

    expect(executionCalls, 0);
    expect(service.rejectedReasoningRequestIds, hasLength(1));
    expect(
      store._messages.values.single.where((row) {
          final key = row['invocation_key'];
          return key is String &&
              !key.startsWith('reasoning:') &&
              (key.endsWith(':claim') || key.endsWith(':terminal'));
        }),
      isEmpty,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('经方单位换算在助手对话内追问制式、执行并交由 AI 解释', (tester) async {
    // Mirror main.dart's startup preload before the widget retrieves formulas.
    await tester.runAsync(() => FormulaRepository.load());
    final store = _MemoryConversationStore();
    final service = _TextSendService();
    final executedArguments = <Map<String, String>>[];
    var pageOpened = false;

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: store,
          service: service,
          testToolRouteBuilder: (_, __) {
            pageOpened = true;
            return const Scaffold(body: Text('不应打开经方换算页面'));
          },
          testHeadlessToolExecutor: (arguments) async {
            executedArguments.add(Map<String, String>.unmodifiable(arguments));
            return DosageToolExecutor.execute(arguments);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('切换助手角色'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('工具助手').last);
    await tester.pumpAndSettle();

    Future<void> send(String value) async {
      await tester.enterText(find.byType(TextField).first, value);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
    }

    Future<void> waitForModelCalls(int expected) async {
      // The classic index is loaded through real async I/O. WidgetTester.pump
      // advances fake time but does not complete that I/O Future.
      await tester.runAsync(() async {
        for (var attempt = 0;
            attempt < 150 && service.sentTexts.length < expected;
            attempt++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      await tester.pumpAndSettle();
    }

    await send('把桂枝汤里的1.5两换算成克');
    expect(find.textContaining('目前还缺少：度量标准'), findsOneWidget);
    expect(executedArguments, isEmpty);
    expect(service.sentTexts, isEmpty,
        reason: '确定性参数缺失只做澄清，不调用 E4B');
    expect(pageOpened, isFalse);

    final pendingConversations = await store.getAssistantConversations();
    final pendingRows = await store.getAssistantMessages(
      conversationId: pendingConversations.single['id'] as int,
    );
    final pendingMetadata = AssistantMessageMetadata.decode(
      pendingRows.last['metadata'] as String,
    );
    expect(pendingMetadata.toolId, 'dosage');
    expect(pendingMetadata.toolStatus, 'AWAITING_PARAMETERS');
    expect(pendingMetadata.toolArguments, const {
      'value': '1.5',
      'unit': '两',
    });

    await send('汉制');
    await waitForModelCalls(1);
    expect(executedArguments, hasLength(1));
    expect(executedArguments.single, const {
      'value': '1.5',
      'unit': '两',
      'standard': 'han',
    });
    expect(find.textContaining('23.438'), findsOneWidget);
    expect(find.textContaining('仅单位换算；不计算药物处方剂量'), findsOneWidget);
    expect(pageOpened, isFalse);
    expect(service.sentTexts, hasLength(1),
        reason: '只有 App 计算并通过 sourceIds/arguments 校验后才交给模型解释');
    expect(service.sentContexts, hasLength(1));
    expect(
      service.sentContexts.single,
      contains('方名：桂枝汤'),
      reason: '经方换算结果解释应同时引用已命中的本地知识条目',
    );

    // The same tool-mode conversation must retrieve knowledge on an ordinary
    // follow-up question, without requiring a new tool invocation.
    await send('桂枝汤的组成有哪些？');
    await waitForModelCalls(2);
    expect(service.sentTexts, hasLength(2));
    expect(service.sentContexts, hasLength(2));
    expect(service.sentContexts.last, contains('方名：桂枝汤'));

    // Elliptical follow-ups reuse the last verified App result and its entity.
    await send('那它的禁忌呢？');
    await waitForModelCalls(3);
    expect(service.sentTexts, hasLength(3));
    expect(service.sentContexts, hasLength(3));
    expect(service.sentContexts.last, contains('方名：桂枝汤'));

    // Generic chat in Tools mode must not inject a NO_RESULTS retrieval block.
    await send('谢谢');
    await waitForModelCalls(4);
    expect(service.sentTexts, hasLength(4));
    expect(service.sentContexts, hasLength(4));
    expect(service.sentContexts.last, isNot(contains('本轮本地知识库未命中可引用条目')));
    expect(service.sentContexts.last, isNot(contains('App方剂库')));

    final conversations = await store.getAssistantConversations();
    final rows = await store.getAssistantMessages(
      conversationId: conversations.single['id'] as int,
    );
    final resultRow = rows.firstWhere((row) {
      final metadata =
          AssistantMessageMetadata.decode(row['metadata'] as String? ?? '');
      return metadata.toolId == 'dosage' && metadata.replayable == false;
    });
    final metadata = AssistantMessageMetadata.decode(
      resultRow['metadata'] as String,
    );
    expect(metadata.toolId, 'dosage');
    expect(metadata.toolStatus, 'SUCCEEDED');
    expect(metadata.toolArguments, const {
      'value': '1.5',
      'unit': '两',
      'standard': 'han',
    });
    expect(metadata.sourceIds, const [
      DosageToolExecutor.sourceId,
      DosageToolExecutor.factorsSourceId,
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('子午流注在助手对话中追问时刻、执行四法并解释真实结果',
      (tester) async {
    final store = _MemoryConversationStore();
    final service = _TextSendService();
    final executedArguments = <Map<String, String>>[];
    var pageOpened = false;

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: store,
          service: service,
          testToolRouteBuilder: (_, __) {
            pageOpened = true;
            return const Scaffold(body: Text('不应打开子午流注页面'));
          },
          testHeadlessToolExecutor: (arguments) async {
            executedArguments.add(Map<String, String>.unmodifiable(arguments));
            return ZiWuLiuZhuToolExecutor.execute(arguments);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> send(String value) async {
      await tester.enterText(find.byType(TextField).first, value);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
    }

    Future<void> waitForModelCalls(int expected) async {
      // The classic index is loaded through real async I/O. WidgetTester.pump
      // advances fake time but does not complete that I/O Future.
      await tester.runAsync(() async {
        for (var attempt = 0;
            attempt < 150 && service.sentTexts.length < expected;
            attempt++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      await tester.pumpAndSettle();
    }

    await send('帮我计算2026-11-14子午流注开穴');
    expect(find.textContaining('目前还缺少：具体时刻（HH:mm）'), findsOneWidget);
    expect(executedArguments, isEmpty);
    expect(service.sentTexts, isEmpty,
        reason: '缺少计算时刻时只在对话澄清，不调用 E4B 或业务引擎');
    expect(pageOpened, isFalse);

    final pendingConversations = await store.getAssistantConversations();
    final pendingRows = await store.getAssistantMessages(
      conversationId: pendingConversations.single['id'] as int,
    );
    final pendingMetadata = AssistantMessageMetadata.decode(
      pendingRows.last['metadata'] as String,
    );
    expect(pendingMetadata.toolId, 'ziwu_liuzhu');
    expect(pendingMetadata.toolStatus, 'AWAITING_PARAMETERS');
    expect(pendingMetadata.toolArguments, const {'date': '2026-11-14'});

    await send('10:30');
    await waitForModelCalls(1);
    expect(executedArguments, hasLength(1));
    expect(executedArguments.single, const {
      'date': '2026-11-14',
      'time': '10:30',
      'at': '2026-11-14T10:30',
    });
    expect(find.textContaining('灵龟八法'), findsWidgets);
    expect(find.textContaining('纳甲法'), findsWidgets);
    expect(find.textContaining('飞腾八法'), findsWidgets);
    expect(pageOpened, isFalse);
    expect(service.sentTexts, hasLength(1),
        reason: '只有 App 执行并通过 sourceIds/arguments 校验后才进入 AI 解释');

    final conversations = await store.getAssistantConversations();
    final rows = await store.getAssistantMessages(
      conversationId: conversations.single['id'] as int,
    );
    final resultRow = rows.firstWhere((row) {
      final metadata = AssistantMessageMetadata.decode(
        row['metadata'] as String? ?? '',
      );
      return metadata.toolId == 'ziwu_liuzhu' &&
          metadata.toolStatus == 'SUCCEEDED' &&
          metadata.sourceIds.contains(ZiWuLiuZhuToolExecutor.sourceId);
    });
    final metadata = AssistantMessageMetadata.decode(
      resultRow['metadata'] as String,
    );
    expect(metadata.toolId, 'ziwu_liuzhu');
    expect(metadata.toolStatus, 'SUCCEEDED');
    expect(metadata.toolArguments, const {
      'date': '2026-11-14',
      'time': '10:30',
      'at': '2026-11-14T10:30',
    });
    expect(metadata.sourceIds, const [
      ZiWuLiuZhuToolExecutor.sourceId,
      ZiWuLiuZhuToolExecutor.referenceSourceId,
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('周公解梦在对话中追问缺参、处理候选并接收补充情节', (tester) async {
    final service = _TextSendService();
    final store = _MemoryConversationStore();
    final executedArguments = <Map<String, String>>[];
    var executionCount = 0;
    var pageOpened = false;

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: store,
          service: service,
          testToolRouteBuilder: (_, __) {
            pageOpened = true;
            return const Scaffold(body: Text('不应打开解梦页面'));
          },
          testHeadlessToolExecutor: (arguments) {
            executedArguments.add(Map<String, String>.unmodifiable(arguments));
            executionCount += 1;
            final ambiguous = executionCount == 1;
            return AssistantToolResult(
              toolId: 'dream',
              title: '周公解梦',
              values: {
                '检索状态': ambiguous
                    ? 'CANDIDATES_REQUIRE_CLARIFICATION'
                    : 'SINGLE_MATCH',
                if (ambiguous)
                  '候选列表': '蛇；蛇咬；蛇缠身；很多蛇',
                if (!ambiguous)
                  '梦境词条': '梦见蛇咬',
                if (!ambiguous)
                  '词条释义原文': '本地数据集中的原文释义',
              },
              arguments: Map<String, String>.unmodifiable(arguments),
              sourceIds: const ['local-data:dream-dataset-412'],
              disclaimer: '传统民俗文本，不是现实预测。',
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> send(String value) async {
      await tester.enterText(find.byType(TextField).first, value);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
    }

    await send('帮我解梦');
    expect(executedArguments, isEmpty,
        reason: '缺少梦境内容时只追问，不调用本地检索或模型');
    expect(find.textContaining('还不足以检索'), findsOneWidget);
    expect(service.sentTexts, isEmpty);

    await send('昨晚梦见蛇');
    expect(executedArguments, hasLength(1));
    expect(executedArguments.single['dream_text'], '昨晚梦见蛇');
    expect(service.sentTexts, hasLength(1));
    expect(service.sentTexts.single, contains('不得替用户挑选或排序'));
    expect(pageOpened, isFalse);

    final conversations = await store.getAssistantConversations();
    final firstResultMessages = await store.getAssistantMessages(
      conversationId: conversations.single['id'] as int,
    );
    final candidateMessage = firstResultMessages.firstWhere(
      (message) =>
          message['role'] == 'assistant' &&
          (message['content'] as String).contains('CANDIDATES_REQUIRE_CLARIFICATION'),
    );
    final candidateMetadata = AssistantMessageMetadata.decode(
      candidateMessage['metadata'] as String,
    );
    expect(candidateMetadata.toolId, 'dream');
    expect(candidateMetadata.toolStatus, 'AWAITING_PARAMETERS');
    expect(candidateMetadata.sourceIds, const ['local-data:dream-dataset-412']);

    await send('是被蛇咬了');
    expect(executedArguments, hasLength(2));
    expect(executedArguments.last['dream_text'], contains('是被蛇咬了'));
    expect(service.sentTexts, hasLength(2));
    expect(service.sentTexts.last, contains('App 本地梦境民俗数据集'));
    expect(service.sentTexts.last, contains('SINGLE_MATCH'));
    expect(pageOpened, isFalse);

    final finalMessages = await store.getAssistantMessages(
      conversationId: conversations.single['id'] as int,
    );
    final finalResult = finalMessages.firstWhere((message) {
      if (message['role'] != 'assistant' ||
          !(message['content'] as String).contains('SINGLE_MATCH')) {
        return false;
      }
      final metadata = AssistantMessageMetadata.decode(
        message['metadata'] as String,
      );
      return metadata.toolId == 'dream' &&
          metadata.toolStatus == 'SUCCEEDED';
    });
    final finalMetadata = AssistantMessageMetadata.decode(
      finalResult['metadata'] as String,
    );
    expect(finalMetadata.toolId, 'dream');
    expect(finalMetadata.toolStatus, 'SUCCEEDED');
    expect(
      finalMetadata.toolArguments['dream_text'],
      contains('是被蛇咬了'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('受生债在当前助手对话逐轮补齐参数，执行原表格并解释已校验结果',
      (tester) async {
    final service = _TextSendService();
    final store = _MemoryConversationStore();
    final executedArguments = <Map<String, String>>[];
    var pageOpened = false;
    const sourceIds = [
      ShoushengDebtToolExecutor.sourceId,
      ShoushengDebtToolExecutor.lukuDataSourceId,
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: store,
          service: service,
          testToolRouteBuilder: (_, __) {
            pageOpened = true;
            return const SizedBox.shrink();
          },
          testHeadlessToolExecutor: (arguments) {
            executedArguments.add(Map<String, String>.unmodifiable(arguments));
            return AssistantToolResult(
              toolId: 'shousheng_debt',
              title: '受生债查询',
              values: const {
                '出生公历': '1990-01-02 20:30',
                '查询体系': '禄库受生经',
                '年支': '巳',
                '日干': '己',
                '时支': '戌',
                '禄库曹官数据': '{"ku_no": 3}',
                '本命元辰数据': '{"yuanchen": "己巳"}',
              },
              arguments: Map<String, String>.unmodifiable(arguments),
              sourceIds: sourceIds,
              disclaimer: '传统道教文献与民俗表格参考，不代表现实债务或财务义务。',
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> send(String value) async {
      await tester.enterText(find.byType(TextField).first, value);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
    }

    await send('查询受生债');
    expect(find.textContaining('目前还缺少：出生日期（公历）'), findsOneWidget);
    expect(executedArguments, isEmpty);
    expect(service.sentTexts, isEmpty);
    expect(pageOpened, isFalse);

    await send('公历出生日期：1990-01-02，出生时间：晚上8点半');
    expect(find.textContaining('目前还缺少：查询体系'), findsOneWidget);
    expect(executedArguments, isEmpty,
        reason: '未明确选禄库或五斗时，不能执行页面默认体系');
    expect(service.sentTexts, isEmpty);

    await send('我选择禄库受生经');
    expect(pageOpened, isFalse);
    expect(executedArguments, hasLength(1));
    expect(executedArguments.single, const {
      'birth_date': '1990-01-02',
      'birth_time': '20:30',
      'method': 'luku',
    });
    expect(find.textContaining('查询体系：禄库受生经'), findsOneWidget);
    expect(find.textContaining('【受生债查询执行结果】'), findsNothing);
    expect(service.sentTexts, hasLength(1));
    expect(service.sentTexts.single, contains('不代表现实中存在需要偿还的债务'));
    expect(service.sentTexts.single, contains('禄库受生经'));

    final conversations = await store.getAssistantConversations();
    final rows = await store.getAssistantMessages(
      conversationId: conversations.single['id'] as int,
    );
    final resultRow = rows.cast<Map<String, Object?>>().firstWhere((row) {
      final metadata =
          AssistantMessageMetadata.decode(row['metadata'] as String? ?? '');
      return metadata.toolId == 'shousheng_debt' &&
          metadata.replayable == false;
    });
    final resultMetadata = AssistantMessageMetadata.decode(
      resultRow['metadata'] as String,
    );
    expect(resultMetadata.toolId, 'shousheng_debt');
    expect(resultMetadata.toolStatus, 'SUCCEEDED');
    expect(resultMetadata.sourceIds, sourceIds);
    expect(resultMetadata.toolArguments, executedArguments.single);
    expect(tester.takeException(), isNull);
  });

  testWidgets('受生债缺参可在当前助手对话取消，不执行表格也不调用模型',
      (tester) async {
    final service = _TextSendService();
    final store = _MemoryConversationStore();
    var executionCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: store,
          service: service,
          testHeadlessToolExecutor: (_) {
            executionCount += 1;
            throw StateError('取消前不应调用受生债执行器');
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> send(String value) async {
      await tester.enterText(find.byType(TextField).first, value);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
    }

    await send('查询受生债');
    expect(executionCount, 0);
    await send('取消受生债查询');
    expect(find.text('已取消本次受生债查询；尚未执行查询。'), findsOneWidget);
    expect(executionCount, 0);
    expect(service.sentTexts, isEmpty);

    final conversations = await store.getAssistantConversations();
    final rows = await store.getAssistantMessages(
      conversationId: conversations.single['id'] as int,
    );
    final cancelled = AssistantMessageMetadata.decode(
      rows.last['metadata'] as String,
    );
    expect(cancelled.toolId, 'shousheng_debt');
    expect(cancelled.toolStatus, 'CANCELLED');
    expect(cancelled.sourceIds, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('小儿关煞助手在当前对话逐轮补齐参数、调用本地规则并解释真实结果',
      (tester) async {
    final service = _TextSendService();
    final store = _MemoryConversationStore();
    final executedArguments = <Map<String, String>>[];
    var pageOpened = false;
    const sourceIds = [
      GuanshaToolExecutor.sourceId,
      GuanshaToolExecutor.dataSourceId,
      GuanshaToolExecutor.locationSourceId,
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: store,
          service: service,
          testToolRouteBuilder: (_, __) {
            pageOpened = true;
            return const SizedBox.shrink();
          },
          testHeadlessToolExecutor: (arguments) {
            executedArguments.add(Map<String, String>.unmodifiable(arguments));
            return AssistantToolResult(
              toolId: 'guansha',
              title: '小儿关煞',
              values: const {
                '四柱': '庚午、己丑、甲子、戊辰',
                '关煞命中数量': '0',
                '本地规则结果': '未命中本地规则库收录的关煞。',
              },
              arguments: Map<String, String>.unmodifiable(arguments),
              sourceIds: sourceIds,
              disclaimer: '传统民俗文化参考，非医学诊断、健康风险判断或治疗建议。',
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> send(String value) async {
      await tester.enterText(find.byType(TextField).first, value);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
    }

    await send('帮我测算小儿关煞');
    expect(find.textContaining('目前还缺少：出生日期（公历）'), findsOneWidget);
    expect(find.textContaining('目前还缺少：出生日期（公历）、'), findsNothing);
    expect(executedArguments, isEmpty);
    expect(service.sentTexts, isEmpty,
        reason: '参数缺失由确定性代码追问，不让 E4B 猜测出生资料');
    expect(pageOpened, isFalse);

    var conversations = await store.getAssistantConversations();
    var rows = await store.getAssistantMessages(
      conversationId: conversations.single['id'] as int,
    );
    var pending = AssistantMessageMetadata.decode(rows.last['metadata'] as String);
    expect(pending.toolId, 'guansha');
    expect(pending.toolStatus, 'AWAITING_PARAMETERS');
    expect(pending.toolArguments, isEmpty);

    await send('出生日期：1990年1月2日');
    expect(find.textContaining('目前还缺少：出生时间（当地钟表时间）'), findsOneWidget);
    expect(find.textContaining('目前还缺少：出生时间（当地钟表时间）、'), findsNothing);
    expect(find.textContaining('已识别的信息：出生日期（公历）：1990-01-02'), findsOneWidget);
    expect(executedArguments, isEmpty);
    expect(service.sentTexts, isEmpty);
    expect(pageOpened, isFalse);

    conversations = await store.getAssistantConversations();
    rows = await store.getAssistantMessages(
      conversationId: conversations.single['id'] as int,
    );
    pending = AssistantMessageMetadata.decode(rows.last['metadata'] as String);
    expect(pending.toolId, 'guansha');
    expect(pending.toolStatus, 'AWAITING_PARAMETERS');
    expect(pending.toolArguments, const {'birth_date': '1990-01-02'});

    await send('出生时间：08:30；性别：男；出生地点：上海市');
    expect(executedArguments, hasLength(1));
    expect(executedArguments.single, const {
      'birth_date': '1990-01-02',
      'birth_time': '08:30',
      'gender': 'male',
      'birthplace': '上海市',
    });
    expect(find.textContaining('【小儿关煞执行结果】'), findsNothing);
    expect(find.textContaining('四柱：庚午、己丑、甲子、戊辰'), findsOneWidget);
    expect(find.textContaining('未命中本地规则库收录的关煞'), findsOneWidget);
    expect(pageOpened, isFalse);
    expect(service.sentTexts, hasLength(1),
        reason: 'App 本地规则执行并通过结果契约后，才交给模型解释');
    expect(
      service.sentTexts.single,
      contains('请只解释 App 本地关煞引擎返回的结构化字段和数据集原文'),
    );
    expect(
      service.sentTexts.single,
      contains('不得把关煞名称、儿童身体部位'),
    );

    conversations = await store.getAssistantConversations();
    rows = await store.getAssistantMessages(
      conversationId: conversations.single['id'] as int,
    );
    final resultRow = rows.firstWhere((row) {
      final metadata =
          AssistantMessageMetadata.decode(row['metadata'] as String? ?? '');
      return metadata.toolId == 'guansha' && metadata.replayable == false;
    });
    final resultMetadata =
        AssistantMessageMetadata.decode(resultRow['metadata'] as String);
    expect(resultMetadata.toolId, 'guansha');
    expect(resultMetadata.toolStatus, 'SUCCEEDED');
    expect(resultMetadata.toolArguments, const {
      'birth_date': '1990-01-02',
      'birth_time': '08:30',
      'gender': 'male',
      'birthplace': '上海市',
    });
    expect(resultMetadata.sourceIds, sourceIds);

    // A fresh request can be cancelled before the App rule engine is invoked.
    await send('帮我测算小儿关煞');
    conversations = await store.getAssistantConversations();
    rows = await store.getAssistantMessages(
      conversationId: conversations.single['id'] as int,
    );
    final awaitingCancellation =
        AssistantMessageMetadata.decode(rows.last['metadata'] as String);
    expect(awaitingCancellation.toolStatus, 'AWAITING_PARAMETERS');
    await send('取消关煞');
    expect(find.text('已取消本次小儿关煞测算；尚未执行任何计算。'), findsOneWidget);
    expect(executedArguments, hasLength(1));
    expect(service.sentTexts, hasLength(1),
        reason: '取消未执行的工具请求不应调用 E4B 解释');

    rows = await store.getAssistantMessages(
      conversationId: conversations.single['id'] as int,
    );
    final cancelled = AssistantMessageMetadata.decode(rows.last['metadata'] as String);
    expect(cancelled.toolId, 'guansha');
    expect(cancelled.toolStatus, 'CANCELLED');
    expect(cancelled.sourceIds, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('小儿关煞自然语言出生资料仅提取有逐字证据的缺失槽位', (tester) async {
    const traceId = 'dddddddddddddddddddddddddddddddd';
    const query = '我在上海市出生，1990年1月2日早上八点半，男性，帮我测算小儿关煞';
    final slotDraft = LocalAiBaziSlotDraft.fromModelText(
      '{"birth_date":{"value":null,"evidence":null},'
      '"birth_time":{"value":"08:30","evidence":"早上八点半"},'
      '"gender":{"value":null,"evidence":null},'
      '"birthplace":{"value":"上海市","evidence":"在上海市出生"}}',
      userText: query,
      requestedKeys: const {'birth_time', 'birthplace'},
      backend: 'cpu',
    );
    final service = _TextSendService(baziSlotDraft: slotDraft);
    final store = _MemoryConversationStore();
    final events = <AiTraceEvent>[];
    final recorder = AiTraceRecorder(
      enabled: true,
      writer: (event) async => events.add(event),
      idFactory: () => traceId,
      clock: () => DateTime(2026, 11, 14, 12),
    );
    Map<String, String>? executedArguments;
    var pageOpened = false;
    const sourceIds = [
      GuanshaToolExecutor.sourceId,
      GuanshaToolExecutor.dataSourceId,
      GuanshaToolExecutor.locationSourceId,
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(conversationStore: store,
          service: service,
          traceRecorder: recorder,
          testToolRouteBuilder: (_, __) {
            pageOpened = true;
            return const SizedBox.shrink();
          },
          testHeadlessToolExecutor: (arguments) {
            executedArguments = Map<String, String>.unmodifiable(arguments);
            return AssistantToolResult(
              toolId: 'guansha',
              title: '小儿关煞',
              values: const {
                '四柱': '庚午、己丑、甲子、戊辰',
                '关煞命中数量': '0',
                '本地规则结果': '未命中本地规则库收录的关煞。',
              },
              arguments: Map<String, String>.unmodifiable(arguments),
              sourceIds: sourceIds,
              disclaimer: '传统民俗文化参考，非医学诊断。',
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, query);
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(service.baziSlotQueries, [query]);
    expect(service.baziSlotMissingKeys, [const {'birth_time', 'birthplace'}]);
    expect(service.baziSlotTraceIds, [traceId]);
    expect(executedArguments, const {
      'birth_date': '1990-01-02',
      'birth_time': '08:30',
      'gender': 'male',
      'birthplace': '上海市',
    });
    expect(find.textContaining('未命中本地规则库收录的关煞'), findsOneWidget);
    expect(pageOpened, isFalse);
    expect(service.sentTexts, hasLength(1),
        reason: '只在 App 本地执行、结果契约与来源校验后调用 AI 解释');
    expect(
      events.any((event) =>
          event.stage == AiTraceStage.resultValidation &&
          event.route == 'bazi_slot_evidence_validation' &&
          event.toolId == 'guansha' &&
          event.status == AiTraceStatus.succeeded),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });


testWidgets('点击助手历史中的伤寒论 sourceId 打开精确本地条文资产',
      (tester) async {
    const sourceId = 'shanghan:assets/shanghan/clause_001.md';
    const contextRef = {
      'kind': 'classic',
      'moduleId': 'shanghan',
      'anchorId': 'shanghan:clause:002',
      'anchorVersion': 'sha256:clause-002-version',
      'sourceId': sourceId,
      'title': '伤寒论条文2',
      'selectedText': '发热，汗出，恶风，脉缓',
    };

    final nullableHit = await ClassicSearchService.findBySourceId(sourceId);
    expect(nullableHit, isNotNull);
    final indexedHit = nullableHit!;
    expect(indexedHit.asset, 'assets/shanghan/clause_001.md');

    final conversationId = await _store.createAssistantConversation(
      title: '伤寒论条文2情境会话',
      mode: 'unified',
    );
    await _store.saveAssistantMessage(
      conversationId: conversationId,
      role: 'user',
      content: '请解释发热、汗出、恶风、脉缓。',
      metadata: const AssistantMessageMetadata(
        mode: 'learning',
        selectedMode: 'learning',
        contextRef: contextRef,
      ).encode(),
    );
    await _store.saveAssistantMessage(
      conversationId: conversationId,
      role: 'assistant',
      content: '这些表现应结合本条文上下文理解。',
      metadata: const AssistantMessageMetadata(
        mode: 'learning',
        selectedMode: 'learning',
        sourceIds: [sourceId],
        knowledgeStatus: 'RETRIEVED',
        contextRef: contextRef,
      ).encode(),
    );

    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(extensions: [AppColors.light]),
      home: LocalAiInterviewScreen(
        initialPrompt: '继续解释本条文。',
        contextRef: contextRef,
        contextualExplanationOnly: true,
        conversationStore: _store,
        service: _TextSendService(),
        imagePicker: _EmptyLocalAiImagePicker(),
      ),
    ));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('知识检索：'),
      findsNothing,
      reason: '检索状态只保留在消息审计元数据，不进入正常对话气泡',
    );
    expect(find.text('本轮检索资料'), findsOneWidget);
    await tester.tap(find.text('本轮检索资料'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('本轮引用的知识库条目'),
      findsNothing,
      reason: '检索来源不得伪装成模型已实际引用的资料',
    );

    const chipLabel = '《伤寒论》学习资料';
    final sourceChip = find.widgetWithText(ActionChip, chipLabel);
    for (var attempt = 0;
        attempt < 50 && sourceChip.evaluate().isEmpty;
        attempt++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(sourceChip, findsOneWidget);

    await tester.tap(sourceChip);
    await tester.pumpAndSettle();

    final openedDocument = tester.widget<MarkdownDocScreen>(
      find.byType(MarkdownDocScreen),
    );
    expect(openedDocument.title, indexedHit.title);
    expect(openedDocument.asset, indexedHit.asset,
        reason: '来源回链必须打开索引精确匹配的 Markdown asset');
    expect(
      find.textContaining('手指轻轻碰到就摸到脉', findRichText: true),
      findsOneWidget,
      reason: '目标资产正文必须实际加载，而不只是创建了一个同名页面',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('自动模式普通寒暄也走结构化推理且不注入 NO_RESULTS 资料块', (tester) async {
    final store = _MemoryConversationStore();
    final service = _TextSendService();

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          conversationStore: store,
          service: service,
          imagePicker: _EmptyLocalAiImagePicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '你好');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(service.sentTexts, ['你好']);
    expect(service.structuredReasoningContexts, hasLength(1));
    expect(service.finalizedReasoningAnswers, hasLength(1));
    final request = jsonDecode(
      service.structuredReasoningContexts.single.split('\n').skip(1).join('\n'),
    ) as Map<String, dynamic>;
    expect(request['mode'], 'automatic');
    expect(request['rankedEvidence'], isEmpty);
    expect(request['actionCapabilityAllowlist'], isEmpty);
    expect(service.sentContexts.single, contains('当前角色：通用助手'));
    expect(service.sentContexts.single, isNot(contains('NO_RESULTS')));
    expect(service.sentContexts.single, isNot(contains('本轮知识检索状态')));
    expect(tester.takeException(), isNull);
  });

  testWidgets('自动模式 Native finalize 确认未知时不持久化成功轮次也不重放', (tester) async {
    final store = _MemoryConversationStore();
    final service = _TextSendService()
      ..failReasoningFinalize = true
      ..failReasoningReject = true;

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          conversationStore: store,
          service: service,
          imagePicker: _EmptyLocalAiImagePicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '你好');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(service.structuredReasoningContexts, hasLength(1));
    expect(service.sentTexts, ['你好']);
    expect(service.finalizedReasoningAnswers, isEmpty);
    expect(service.rejectedReasoningRequestIds, isEmpty);
    expect(
      store._messages.values.single.where((row) => row['role'] == 'assistant'),
      isEmpty,
      reason: 'Native finalize 与 reject 回执都未知时，不得将该轮写成成功历史',
    );
    expect(find.textContaining('Native 提交确认状态未知'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('本地输入预算前置拒绝写入 REJECTED 而不轮询 Native 待处理轮次', (tester) async {
    final store = _MemoryConversationStore();
    final service = _TextSendService(
      nativeInferenceFailure: PlatformException(
        code: 'AI_INPUT_BUDGET_EXCEEDED',
        message: '本轮输入超出本地模型 4096 token 预算；未调用本地模型。',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          conversationStore: store,
          service: service,
          imagePicker: _EmptyLocalAiImagePicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '你好');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    // The Native budget gate rejects before a pending turn exists: no reject
    // acknowledgement may be polled and nothing may be finalized.
    expect(service.rejectedReasoningRequestIds, isEmpty);
    expect(service.finalizedReasoningAnswers, isEmpty);
    final toolRows = store._messages.values
        .expand((rows) => rows)
        .where((row) => row['role'] == 'tool')
        .toList(growable: false);
    expect(
      toolRows.where((row) => row['content'] == 'REASONING_TURN_UNKNOWN'),
      isEmpty,
      reason: '前置预算拒绝不是执行状态未知，不得落 UNKNOWN',
    );
    final terminal = toolRows
        .singleWhere((row) => row['content'] == 'REASONING_TURN_REJECTED');
    final metadata =
        jsonDecode(terminal['metadata'] as String) as Map<String, dynamic>;
    expect(metadata['status'], 'REJECTED');
    expect(metadata['failureCode'], 'AI_INPUT_BUDGET_EXCEEDED');
    expect(
      store._messages.values.expand((rows) => rows).where(
            (row) => row['role'] == 'assistant',
          ),
      isEmpty,
      reason: '预算拒绝不得写入成功历史',
    );
    expect(find.textContaining('4096 token 预算'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('非预算 Native 失败且拒绝回执未知时仍保留 UNKNOWN 状态', (tester) async {
    final store = _MemoryConversationStore();
    final service = _TextSendService(
      nativeInferenceFailure: PlatformException(
        code: 'LOCAL_AI_ERROR',
        message: '本地模型推理失败，完成状态未确认。',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          conversationStore: store,
          service: service,
          imagePicker: _EmptyLocalAiImagePicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '你好');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    final toolRows = store._messages.values
        .expand((rows) => rows)
        .where((row) => row['role'] == 'tool')
        .toList(growable: false);
    expect(
      toolRows.where((row) => row['content'] == 'REASONING_TURN_REJECTED'),
      isEmpty,
      reason: '非预算 Native 失败不满足确定性前置拒绝，不得伪装成 REJECTED',
    );
    final unknown = toolRows.singleWhere(
      (row) => row['content'] == 'REASONING_TURN_UNKNOWN',
    );
    final metadata =
        jsonDecode(unknown['metadata'] as String) as Map<String, dynamic>;
    expect(metadata['failureCode'], 'NATIVE_COMPLETION_ACK_UNKNOWN');
    expect(tester.takeException(), isNull);
  });

  testWidgets('自动模式将已命中的方剂实体与可回查资料共同路由为学习助手', (tester) async {
    final store = _MemoryConversationStore();
    final service = _TextSendService();

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          conversationStore: store,
          service: service,
          imagePicker: _EmptyLocalAiImagePicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '桔梗汤');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(service.sentTexts, ['桔梗汤']);
    expect(service.sentContexts, hasLength(1));
    expect(service.structuredReasoningContexts, hasLength(1));
    expect(service.finalizedReasoningAnswers, hasLength(1),
        reason: '只有通过结构化协议与证据校验后才提交 Native 成功历史');
    final reasoningMetadata = jsonDecode(
      service.structuredReasoningContexts.single.split('\n').skip(1).join('\n'),
    ) as Map<String, dynamic>;
    expect(reasoningMetadata['requestId'], isA<String>());
    expect(reasoningMetadata['rankedEvidence'], isNotEmpty);
    final modelContext = service.sentContexts.single;
    expect(modelContext, contains('当前角色：学习助手'));
    expect(modelContext, contains('方名：桔梗汤'));
    expect(modelContext, isNot(contains('sourceId')));
    expect(modelContext, isNot(contains('evidenceId')));
    expect(modelContext, isNot(contains('localBacklink')));
    expect(modelContext, isNot(contains('assets/data/')));
    expect(modelContext, isNot(contains('KEEP')));
    expect(modelContext, isNot(contains('DROP')));

    final conversations = await store.getAssistantConversations();
    expect(conversations, hasLength(1));
    final rows = await store.getAssistantMessages(
      conversationId: conversations.single['id'] as int,
    );
    final assistantRow = rows.lastWhere(
      (row) => row['role'] == 'assistant',
    );
    final metadata = AssistantMessageMetadata.decode(
      assistantRow['metadata'] as String,
    );
    expect(metadata.sourceIds, isNotEmpty,
        reason: '来源 ID 保留在 App 消息审计元数据中');
    expect(
      metadata.knowledgeStatus,
      anyOf('RETRIEVED', 'PARTIAL'),
      reason: '只有来源成功反查后，检索状态才进入 App 消息审计元数据',
    );
    expect(
      metadata.sourceIds.where((id) => id.startsWith('medical_case:')),
      isEmpty,
      reason: '普通方剂实体查询不得自动召回医案',
    );
    expect(find.textContaining('知识检索：'), findsNothing,
        reason: '内部检索状态不得显示在正常聊天气泡');
    expect(find.text('本轮检索资料'), findsOneWidget,
        reason: '用户仍可按需展开来源入口');
    expect(find.textContaining('sourceId'), findsNothing);
    expect(find.textContaining('evidenceId'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Native finalize 回执未知时不持久化结构化学习答案也不重放', (tester) async {
    final store = _MemoryConversationStore();
    final service = _TextSendService()
      ..failReasoningFinalize = true
      ..failReasoningReject = true;

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          conversationStore: store,
          service: service,
          imagePicker: _EmptyLocalAiImagePicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '桔梗汤');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(service.sentTexts, ['桔梗汤']);
    expect(service.finalizedReasoningAnswers, isEmpty);
    expect(service.rejectedReasoningRequestIds, isEmpty);
    expect(
      find.textContaining('Native 提交确认状态未知'),
      findsOneWidget,
    );

    final conversations = await store.getAssistantConversations();
    if (conversations.isNotEmpty) {
      final rows = await store.getAssistantMessages(
        conversationId: conversations.single['id'] as int,
      );
      expect(
        rows.where((row) => row['role'] == 'assistant'),
        isEmpty,
        reason: 'UNKNOWN finalize 状态不能作为成功助手回复写入持久化历史',
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Stage 7 App EmbeddingGemma sends only the current authored turn, not history',
    (tester) async {
      final store = _MemoryConversationStore();
      final service = _TextSendService();
      final resolvedModel = _localEmbeddingResolved();
      final originalQueries = <String>[];
      final embeddingQueries = <String>[];
      final cloudRetrieval = AiCloudEmbeddingAppRetrieval.forTesting(
        resolveIfConfigured: () async => resolvedModel,
        retrieve: ({
          required String requestId,
          required String originalQuery,
          required String embeddingQuery,
          required String queryId,
          required int topK,
        }) async {
          originalQueries.add(originalQuery);
          embeddingQueries.add(embeddingQuery);
          return CandidateEvidenceBatch(
            requestId: requestId,
            originalQuery: originalQuery,
            derivedQueries: [
              DerivedEvidenceQuery(
                queryId: queryId,
                query: embeddingQuery,
                reasons: const ['CURRENT_USER_TEXT'],
              ),
            ],
            status: CandidateEvidenceBatchStatus.missing,
            candidates: const [],
            diagnostics: const ['AI_EMBEDDING_VECTOR_NO_MATCHES'],
          );
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: LocalAiInterviewScreen(
            conversationStore: store,
            service: service,
            imagePicker: _EmptyLocalAiImagePicker(),
            testCloudEmbeddingRetrieval: cloudRetrieval,
          ),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> send(String text) async {
        await tester.enterText(find.byType(TextField).first, text);
        await tester.pump();
        await tester.tap(find.byTooltip('发送'));
        await tester.pumpAndSettle();
      }

      const firstTurn = '中药柴胡的传统功用是什么？';
      const followUpTurn = '那它的性味归经呢？';
      await send(firstTurn);
      await send(followUpTurn);

      expect(originalQueries, hasLength(2));
      expect(embeddingQueries, hasLength(2));
      expect(embeddingQueries.first, firstTurn);
      expect(originalQueries.last, contains(firstTurn));
      expect(originalQueries.last, contains(followUpTurn));
      expect(embeddingQueries.last, followUpTurn);
      expect(embeddingQueries.last, isNot(contains('柴胡')));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'configured Embedding failure stops the answer instead of silently falling back',
    (tester) async {
      final store = _MemoryConversationStore();
      final service = _TextSendService();
      final provider = AiProviderConfig(
        providerId: 'failed-embedding-provider',
        displayName: 'Failed Embedding Provider',
        protocolAdapterId: AiOpenAiEmbeddingAdapter.adapterIdentity,
        baseUrl: 'https://embedding.example.test/v1',
      );
      final model = AiModelConfig(
        modelConfigId: 'failed-embedding-model',
        displayName: 'Failed Cloud Embedding',
        taskKind: AiTaskKind.embedding,
        runtimeKind: AiRuntimeKind.cloud,
        modelIdentifier: 'embedding-model',
        providerId: provider.providerId,
        apiProtocolId: AiOpenAiEmbeddingAdapter.protocolIdentity,
        modelFingerprint: 'failed-embedding-fingerprint',
        tokenizerId: AiCl100kBaseTokenizer.tokenizerId,
        tokenizerRevision: AiCl100kBaseTokenizer.tokenizerRevision,
        maxInputTokens: 8192,
        embeddingDimension: 3,
        embeddingNormalization: 'l2',
        maxBatchItems: 16,
      );
      final resolvedModel = AiResolvedTaskModel(
        requestedTaskKind: AiTaskKind.embedding,
        selectionMode: AiTaskModelSelectionMode.explicit,
        modelConfig: model,
        provider: provider,
      );
      final cloudRetrieval = AiCloudEmbeddingAppRetrieval.forTesting(
        resolveIfConfigured: () async => resolvedModel,
        retrieve: ({
          required String requestId,
          required String originalQuery,
          required String embeddingQuery,
          required String queryId,
          required int topK,
        }) async {
          throw const AiCloudEmbeddingAppRetrievalException(
            'AI_CLOUD_EMBEDDING_TRANSPORT_FAILED',
          );
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: LocalAiInterviewScreen(
            conversationStore: store,
            service: service,
            imagePicker: _EmptyLocalAiImagePicker(),
            testCloudEmbeddingRetrieval: cloudRetrieval,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, '桂枝汤的组成有哪些？');
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();

      expect(
        service.sentTexts,
        isEmpty,
        reason: '配置的 Embedding 失败后，不得调用生成模型或退回旧检索。',
      );
      expect(find.textContaining('Embedding 知识检索未能完成'), findsOneWidget);
      expect(find.textContaining('未自动切换到其他检索方式或模型'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '已执行工具结果在补充知识检索失败时仍进入解释，不丢失工具结果',
    (tester) async {
      final store = _MemoryConversationStore();
      final service = _TextSendService();
      final provider = AiProviderConfig(
        providerId: 'failed-embedding-provider',
        displayName: 'Failed Embedding Provider',
        protocolAdapterId: AiOpenAiEmbeddingAdapter.adapterIdentity,
        baseUrl: 'https://embedding.example.test/v1',
      );
      final model = AiModelConfig(
        modelConfigId: 'failed-embedding-model',
        displayName: 'Failed Cloud Embedding',
        taskKind: AiTaskKind.embedding,
        runtimeKind: AiRuntimeKind.cloud,
        modelIdentifier: 'embedding-model',
        providerId: provider.providerId,
        apiProtocolId: AiOpenAiEmbeddingAdapter.protocolIdentity,
        modelFingerprint: 'failed-embedding-fingerprint',
        tokenizerId: AiCl100kBaseTokenizer.tokenizerId,
        tokenizerRevision: AiCl100kBaseTokenizer.tokenizerRevision,
        maxInputTokens: 8192,
        embeddingDimension: 3,
        embeddingNormalization: 'l2',
        maxBatchItems: 16,
      );
      final resolvedModel = AiResolvedTaskModel(
        requestedTaskKind: AiTaskKind.embedding,
        selectionMode: AiTaskModelSelectionMode.explicit,
        modelConfig: model,
        provider: provider,
      );
      final cloudRetrieval = AiCloudEmbeddingAppRetrieval.forTesting(
        resolveIfConfigured: () async => resolvedModel,
        retrieve: ({
          required String requestId,
          required String originalQuery,
          required String embeddingQuery,
          required String queryId,
          required int topK,
        }) async {
          throw const AiCloudEmbeddingAppRetrievalException(
            'AI_CLOUD_EMBEDDING_TRANSPORT_FAILED',
          );
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: LocalAiInterviewScreen(
            conversationStore: store,
            service: service,
            imagePicker: _EmptyLocalAiImagePicker(),
            testCloudEmbeddingRetrieval: cloudRetrieval,
            testHeadlessToolExecutor: (arguments) => AssistantToolResult(
              toolId: 'yunqi',
              title: '五运六气推算',
              values: const {'推算日期': '2026-11-06', '岁运': '水运太过'},
              arguments: Map<String, String>.unmodifiable(arguments),
              sourceIds: const ['local-engine:yunqi'],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextField).first,
        '帮我推算五运六气，日期 2026-11-06',
      );
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();

      expect(
        service.sentTexts,
        hasLength(1),
        reason: '补充知识检索失败不得丢弃已执行并通过校验的工具结果',
      );
      expect(find.textContaining('Embedding 知识检索未能完成'), findsNothing);
      expect(find.textContaining('水运太过'), findsOneWidget);
      expect(find.textContaining('已收到你的描述'), findsOneWidget);
      final envelope = jsonDecode(
        service.structuredReasoningContexts.single.split('\n').last,
      ) as Map<String, dynamic>;
      expect(envelope['executionResults'], hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Cloud Reranker receives only the current authored turn, not history-enriched retrieval text',
    (tester) async {
      final store = _MemoryConversationStore();
      final service = _TextSendService();
      final rerankerQueries = <String>[];
      final reranker = AiCloudRerankerAppIntegration.forTesting(
        rerank: ({required query, required candidates}) async {
          rerankerQueries.add(query);
          return candidates;
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: LocalAiInterviewScreen(
            conversationStore: store,
            service: service,
            imagePicker: _EmptyLocalAiImagePicker(),
            testCloudRerankerAppIntegration: reranker,
          ),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> send(String text) async {
        await tester.enterText(find.byType(TextField).first, text);
        await tester.pump();
        await tester.tap(find.byTooltip('发送'));
        await tester.pumpAndSettle();
      }

      const firstTurn = '中药柴胡的传统功用是什么？';
      const followUpTurn = '那它的性味归经呢？';
      await send(firstTurn);
      await send(followUpTurn);

      expect(rerankerQueries, [firstTurn, followUpTurn]);
      expect(rerankerQueries.last, isNot(contains(firstTurn)));
      expect(rerankerQueries.last, followUpTurn);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ignores a legacy Cloud Reranker selection and keeps deterministic ranking',
    (tester) async {
      const providerId = 'screen-reranker-no-coordinator-provider';
      const modelConfigId = 'screen-reranker-no-coordinator-model';
      final repository = AiModelConfigRepository();
      final service = _TextSendService();

      Future<void> configureExplicitCloudSelection() async {
        await tester.runAsync(() async {
          final database = await DatabaseHelper.instance.database;
          // Isolate the single Reranker task slot and use a unique model identity.
          await database.delete(
            'ai_task_model_selections',
            where: 'task_key = ?',
            whereArgs: [AiTaskKind.reranking.key],
          );
          await database.delete(
            'ai_model_configs',
            where: 'model_config_id = ?',
            whereArgs: [modelConfigId],
          );
          await database.delete(
            'ai_provider_configs',
            where: 'provider_id = ?',
            whereArgs: [providerId],
          );
          final provider = AiProviderConfig(
            providerId: providerId,
            displayName: 'Screen Reranker Missing Coordinator',
            protocolAdapterId:
                AiOrderedCandidateIdsRerankerAdapter.adapterIdentity,
            baseUrl: 'https://reranker.example.test/v1',
            enabled: true,
          );
          await repository.saveProvider(provider);
          await repository.saveModelConfig(
            AiModelConfig(
              modelConfigId: modelConfigId,
              displayName: 'Screen Reranker Missing Coordinator',
              taskKind: AiTaskKind.reranking,
              runtimeKind: AiRuntimeKind.cloud,
              modelIdentifier: 'reranker-model',
              providerId: providerId,
              apiProtocolId:
                  AiOrderedCandidateIdsRerankerAdapter.protocolIdentity,
              modelFingerprint: 'screen-reranker-fingerprint',
              tokenizerId: AiCl100kBaseTokenizer.tokenizerId,
              tokenizerRevision: AiCl100kBaseTokenizer.tokenizerRevision,
              maxInputTokens: 8192,
              maxCandidates: 8,
              maxCandidateTokens: 1024,
              outputProtocolId:
                  AiOrderedCandidateIdsRerankerAdapter.protocolIdentity,
            ),
          );
          await repository.saveTaskSelection(
            AiTaskModelSelection(
              taskKind: AiTaskKind.reranking,
              selectionMode: AiTaskModelSelectionMode.explicit,
              modelConfigId: modelConfigId,
            ),
          );
        });
      }

      Future<void> removeExplicitCloudSelection() async {
        await tester.runAsync(() async {
          final database = await DatabaseHelper.instance.database;
          await database.delete(
            'ai_task_model_selections',
            where: 'task_key = ?',
            whereArgs: [AiTaskKind.reranking.key],
          );
          await database.delete(
            'ai_model_configs',
            where: 'model_config_id = ?',
            whereArgs: [modelConfigId],
          );
          await database.delete(
            'ai_provider_configs',
            where: 'provider_id = ?',
            whereArgs: [providerId],
          );
        });
      }

      try {
        LocalAiInterviewScreen.testDefaultRerankerTaskUnconfigured = false;
        await configureExplicitCloudSelection();

        // The legacy selection remains in SQLite, but production must not
        // construct a Cloud Reranker or require its runtime access coordinator.
        await tester.pumpWidget(
          MaterialApp(
            home: LocalAiInterviewScreen(
              conversationStore: _MemoryConversationStore(),
              service: service,
              imagePicker: _EmptyLocalAiImagePicker(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byType(TextField).first,
          '桂枝汤的组成有哪些？',
        );
        await tester.pump();
        await tester.tap(find.byTooltip('发送'));
        await _pumpUntilFoundWithIo(
          tester,
          find.textContaining('已收到你的描述：桂枝汤的组成有哪些？'),
        );

        expect(
          service.sentTexts,
          contains('桂枝汤的组成有哪些？'),
          reason: '旧数据库中的 Cloud Reranker 选择必须被忽略，知识排序继续使用 App 确定性逻辑。',
        );
        expect(find.textContaining('Reranker 排序未能完成'), findsNothing);
        expect(tester.takeException(), isNull);
      } finally {
        LocalAiInterviewScreen.testDefaultRerankerTaskUnconfigured = true;
        await removeExplicitCloudSelection();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
    },
  );

  testWidgets(
    'configured Cloud Reranker failure stops the answer instead of falling back to deterministic ranking',
    (tester) async {
      final store = _MemoryConversationStore();
      final service = _TextSendService();
      final reranker = AiCloudRerankerAppIntegration.forTesting(
        rerank: ({required query, required candidates}) async {
          throw const AiCloudRerankerAppIntegrationException(
            'AI_CLOUD_RERANKER_TRANSPORT_FAILED',
          );
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: LocalAiInterviewScreen(
            conversationStore: store,
            service: service,
            imagePicker: _EmptyLocalAiImagePicker(),
            testCloudRerankerAppIntegration: reranker,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, '桂枝汤的组成有哪些？');
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();

      expect(
        service.sentTexts,
        isEmpty,
        reason: '显式配置的 Cloud Reranker 失败后，不得继续生成回答或回退为原排序成功。',
      );
      expect(find.textContaining('Reranker 排序未能完成'), findsOneWidget);
      expect(find.textContaining('未自动切换到其他排序方式或模型'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );


  testWidgets(
    'explicit Cloud text selection dispatches without Native status or inference',
    (tester) async {
      final service = _TextSendService();
      var cloudDispatchCalls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: LocalAiInterviewScreen(
            conversationStore: _store,
            service: service,
            testCloudTextSelection: true,
            testCloudTextReasoningDispatcher: ({
              required request,
              required knowledge,
              required roleContext,
              required sessionState,
            }) async {
              cloudDispatchCalls++;
              final evidenceIds = request.rankedEvidence
                  .map((item) => item.evidenceId)
                  .toList();
              return ReasoningResponseDecodeResult(
                status: ReasoningResponseStatus.completed,
                diagnostics: const [],
                response: ReasoningResponse(
                  requestId: request.requestId,
                  responseKind: ReasoningResponseKind.answer,
                  status: ReasoningResponseStatus.completed,
                  segments: const ['Cloud test answer'],
                  referencedEvidenceIds: evidenceIds,
                  unknowns: const [],
                  conflicts: const [],
                  omittedEvidenceIds: const [],
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(service.statusCalls, 0);
      await tester.enterText(find.byType(TextField).first, 'Explain how the solar system formed.');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.arrow_upward));
      await tester.pumpAndSettle();
      expect(cloudDispatchCalls, 1);
      expect(service.statusCalls, 0);
      expect(service.sentTexts, isEmpty);
      expect(find.text('Cloud test answer'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'explicit Cloud text selection retains a recovered image and blocks text-only send',
    (tester) async {
      final store = _MemoryConversationStore();
      final service = _TextSendService();
      final attachmentDirectory = await tester.runAsync(
        () => Directory.systemTemp.createTemp('cloud-text-image-boundary-'),
      );
      if (attachmentDirectory == null) {
        throw StateError('TEST_ATTACHMENT_DIRECTORY_CREATE_FAILED');
      }
      final attachmentStore = LocalAiAttachmentStore(
        directoryProvider: () async => attachmentDirectory,
      );
      final fixturePath = attachmentDirectory.path + '/picked-image.png';
      var cloudDispatchCalls = 0;

      try {
        final fixtureBytes = await tester.runAsync(() async {
          final recorder = ui.PictureRecorder();
          final canvas = ui.Canvas(
            recorder,
            const ui.Rect.fromLTWH(0, 0, 480, 480),
          );
          canvas.drawRect(
            const ui.Rect.fromLTWH(0, 0, 480, 480),
            ui.Paint()..color = const ui.Color(0xFF808080),
          );
          final picture = recorder.endRecording();
          try {
            final image = await picture.toImage(480, 480);
            try {
              final imageData = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              if (imageData == null) {
                throw StateError('TEST_IMAGE_ENCODING_FAILED');
              }
              return imageData.buffer.asUint8List();
            } finally {
              image.dispose();
            }
          } finally {
            picture.dispose();
          }
        });
        if (fixtureBytes == null) {
          throw StateError('TEST_IMAGE_ENCODING_DID_NOT_COMPLETE');
        }
        await tester.runAsync(
          () => File(fixturePath).writeAsBytes(fixtureBytes),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: LocalAiInterviewScreen(
              conversationStore: store,
              service: service,
              imagePicker: _RecoveredLocalAiImagePicker(fixturePath),
              attachmentStore: attachmentStore,
              testCloudTextSelection: true,
              testCloudTextReasoningDispatcher: ({
                required request,
                required knowledge,
                required roleContext,
                required sessionState,
              }) async {
                cloudDispatchCalls++;
                throw StateError('UNEXPECTED_CLOUD_TEXT_DISPATCH');
              },
            ),
          ),
        );
        var recoveredFiles = <File>[];
        for (var attempt = 0;
            attempt < 100 &&
                (recoveredFiles.isEmpty ||
                    find.byTooltip('移除照片').evaluate().isEmpty);
            attempt++) {
          // Allow image-codec/file IO to complete in the real async zone, then
          // pump the widget test's fake-async zone so recovery continuations run.
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump();
          recoveredFiles =
              await tester.runAsync(attachmentStore.listOwnedFiles) ?? <File>[];
        }
        expect(
          recoveredFiles,
          hasLength(1),
          reason:
              'Lost image recovery must finish and persist the App-owned copy.',
        );
        await tester.pump();
        await _pumpUntilFound(tester, find.byTooltip('\u79fb\u9664\u7167\u7247'));

        expect(
          find.text(
            '\u820c\u8c61\u7167\u7247\u5df2\u9009\u3002\u8bf7\u786e\u8ba4\u5149\u7ebf\u81ea\u7136\u3001\u5bf9\u7126\u6e05\u6670\u3001\u65e0\u6ee4\u955c\u3002',
          ),
          findsOneWidget,
        );
        expect(
          tester.widget<TextField>(find.byType(TextField).first).enabled,
          isFalse,
          reason: 'Stage 3 text-only Cloud must not accept an image attachment.',
        );
        expect(
          tester
              .widgetList<IconButton>(find.byType(IconButton))
              .firstWhere((button) => button.tooltip == '\u53d1\u9001')
              .onPressed,
          isNull,
        );
        expect(recoveredFiles, hasLength(1));
        expect(service.statusCalls, 0);
        expect(service.sentTexts, isEmpty);
        expect(service.sentAttachmentPaths, isEmpty);
        expect(cloudDispatchCalls, 0);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(() async {
          await attachmentStore.clearAll();
          if (await attachmentDirectory.exists()) {
            await attachmentDirectory.delete(recursive: true);
          }
        });
      }
    },
  );

  testWidgets(
    'explicit Cloud Image task sends the selected image bytes through the media runtime',
    (tester) async {
      final store = _MemoryConversationStore();
      final service = _NotReadyTextSendService();
      final attachmentDirectory = await tester.runAsync(
        () => Directory.systemTemp.createTemp('cloud-image-callsite-'),
      );
      if (attachmentDirectory == null) {
        throw StateError('TEST_ATTACHMENT_DIRECTORY_CREATE_FAILED');
      }
      final attachmentStore = LocalAiAttachmentStore(
        directoryProvider: () async => attachmentDirectory,
      );
      final fixturePath = attachmentDirectory.path + '/picked-image.png';
      AiCloudImageRequest? receivedRequest;
      final selectedTasks = <AiTaskKind>[];

      try {
        final fixtureBytes = await tester.runAsync(() async {
          final recorder = ui.PictureRecorder();
          final canvas = ui.Canvas(
            recorder,
            const ui.Rect.fromLTWH(0, 0, 480, 480),
          );
          canvas.drawRect(
            const ui.Rect.fromLTWH(0, 0, 480, 480),
            ui.Paint()..color = const ui.Color(0xFF808080),
          );
          final picture = recorder.endRecording();
          try {
            final image = await picture.toImage(480, 480);
            try {
              final data = await image.toByteData(format: ui.ImageByteFormat.png);
              if (data == null) throw StateError('TEST_PNG_ENCODE_FAILED');
              return data.buffer.asUint8List();
            } finally {
              image.dispose();
            }
          } finally {
            picture.dispose();
          }
        });
        if (fixtureBytes == null) throw StateError('TEST_PNG_FIXTURE_FAILED');
        await tester.runAsync(() => File(fixturePath).writeAsBytes(fixtureBytes));

        await tester.pumpWidget(MaterialApp(
          home: LocalAiInterviewScreen(
            conversationStore: store,
            service: service,
              imagePicker: _RecoveredLocalAiImagePicker(fixturePath),
            attachmentStore: attachmentStore,
            testCloudTextSelection: false,
            testCloudMediaTaskSelection: (taskKind) async {
              selectedTasks.add(taskKind);
              return taskKind == AiTaskKind.imageUnderstanding;
            },
            testCloudImageAttachmentDispatcher: (request) async {
              receivedRequest = request;
              return const AiCloudImageResponse(content: '云端照片描述结果');
            },
          ),
        ));
        await tester.pumpAndSettle();
        for (var attempt = 0;
            attempt < 10 && selectedTasks.toSet().length < 2;
            attempt++) {
          await tester.pump();
        }
        expect(
          selectedTasks.toSet(),
          containsAll({
            AiTaskKind.imageUnderstanding,
          }),
        );

        var recoveredFiles = <File>[];
        for (var attempt = 0;
            attempt < 100 &&
                (recoveredFiles.isEmpty ||
                    find.byTooltip('移除照片').evaluate().isEmpty);
            attempt++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump();
          recoveredFiles = await tester.runAsync(attachmentStore.listOwnedFiles) ?? <File>[];
        }
        await _pumpUntilFound(tester, find.byTooltip('移除照片'));
        await tester.enterText(
          find.byType(TextField).first,
          '请描述照片中可见的内容',
        );
        await tester.pump();
        expect(
          tester.widget<TextField>(find.byType(TextField).first).enabled,
          isTrue,
        );
        expect(
          tester
              .widget<IconButton>(
                find.ancestor(
                  of: find.byTooltip('发送'),
                  matching: find.byType(IconButton),
                ),
              )
              .onPressed,
          isNotNull,
        );
        await tester.tap(find.byTooltip('发送'));
        // pumpAndSettle waits for frames, not the attachment file read and
        // dispatch futures. Wait for the user-visible completion of this turn.
        await _pumpUntilFoundWithIo(tester, find.text('云端照片描述结果'));

        expect(selectedTasks, contains(AiTaskKind.imageUnderstanding));
        expect(selectedTasks, isNot(contains(AiTaskKind.audioUnderstanding)));
        expect(service.statusCalls, greaterThan(0));
        expect(selectedTasks.length, greaterThanOrEqualTo(2),
            reason: 'the send path re-reads the explicit Image task selection');
        expect(receivedRequest, isNotNull);
        expect(receivedRequest!.prompt, '请描述照片中可见的内容');
        expect(receivedRequest!.mimeType, 'image/png');
        expect(receivedRequest!.bytes, fixtureBytes);
        expect(service.sentTexts, isEmpty);
        expect(service.sentAttachmentPaths, isEmpty);
        expect(find.text('云端照片描述结果'), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(() async {
          await attachmentStore.clearAll();
          if (await attachmentDirectory.exists()) {
            await attachmentDirectory.delete(recursive: true);
          }
        });
      }
    },
  );
  testWidgets(
    'session-state transcript timeout is traced and the answer continues',
    (tester) async {
      const traceId = 'abababababababababababababababab';
      const query = '方剂桂枝汤的组成是什么？';
      final events = <AiTraceEvent>[];
      final recorder = AiTraceRecorder(
        enabled: true,
        writer: (event) async => events.add(event),
        idFactory: () => traceId,
        clock: () => DateTime(2026, 12, 12, 11),
      );
      final store = _MemoryConversationStore();
      final blockedRead = Completer<List<Map<String, Object?>>>();
      store.sessionStateMessagesReadOverride = () => blockedRead.future;
      final service = _TextSendService();

      await tester.pumpWidget(
        MaterialApp(
          home: LocalAiInterviewScreen(
            initialMode: AssistantMode.consultation,
            conversationStore: store,
            service: service,
            traceRecorder: recorder,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, query);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pump();
      // Advance fake time to the bounded eight-second session-state read limit.
      await tester.pump(const Duration(seconds: 8));
      await tester.pumpAndSettle();

      // Release the simulated store future after the timeout wrapper has moved
      // on; its late completion must not change the UNKNOWN snapshot already used.
      blockedRead.complete(const []);
      expect(service.sentTexts, contains(query));
      expect(find.textContaining('已收到你的描述：'), findsOneWidget);

      final timeoutEvent = events.singleWhere(
        (event) =>
            event.traceId == traceId &&
            event.route == 'route_dependency:session_state_transcript:timeout',
      );
      expect(timeoutEvent.stage, AiTraceStage.route);
      expect(timeoutEvent.status, AiTraceStatus.failed);
      expect(timeoutEvent.errorCode, 'AI_ROUTE_DEPENDENCY_TIMEOUT');
      expect(
        events.any(
          (event) =>
              event.traceId == traceId &&
              event.route == 'knowledge_retrieval:entered',
        ),
        isTrue,
        reason: '超时回退 UNKNOWN 快照后仍应进入既有检索流程',
      );
      expect(
        events.any(
          (event) =>
              event.traceId == traceId &&
              event.stage == AiTraceStage.retrieval,
        ),
        isTrue,
      );
      expect(
        events.every(
          (event) =>
              event.route?.contains(query) != true &&
              event.errorCode?.contains(query) != true,
        ),
        isTrue,
        reason: '诊断 TRACE 不得写入用户原文',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'session-state task timeout is traced as partial and the answer continues',
    (tester) async {
      const traceId = 'cdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcd';
      const query = '方剂桂枝汤的组成是什么？';
      final events = <AiTraceEvent>[];
      final recorder = AiTraceRecorder(
        enabled: true,
        writer: (event) async => events.add(event),
        idFactory: () => traceId,
        clock: () => DateTime(2026, 12, 12, 11, 1),
      );
      final store = _MemoryConversationStore();
      final blockedRead = Completer<TcmInterviewTaskState?>();
      store.sessionStateTaskReadOverride = () => blockedRead.future;
      final service = _TextSendService();

      await tester.pumpWidget(
        MaterialApp(
          home: LocalAiInterviewScreen(
            initialMode: AssistantMode.consultation,
            conversationStore: store,
            service: service,
            traceRecorder: recorder,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, query);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 8));
      await tester.pumpAndSettle();

      blockedRead.complete(null);
      expect(service.sentTexts, contains(query));
      expect(find.textContaining('已收到你的描述：'), findsOneWidget);
      final timeoutEvent = events.singleWhere(
        (event) =>
            event.traceId == traceId &&
            event.route == 'route_dependency:session_state_task:timeout',
      );
      expect(timeoutEvent.stage, AiTraceStage.route);
      expect(timeoutEvent.status, AiTraceStatus.failed);
      expect(timeoutEvent.errorCode, 'AI_ROUTE_DEPENDENCY_TIMEOUT');
      expect(
        events.any(
          (event) =>
              event.traceId == traceId &&
              event.route == 'knowledge_retrieval:entered',
        ),
        isTrue,
      );
      final snapshotEvent = events.firstWhere(
        (event) =>
            event.traceId == traceId &&
            event.route == 'route_dependency:session_state_task:timeout',
      );
      expect(snapshotEvent.durationMs, greaterThanOrEqualTo(0));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'keeps background knowledge index status out of the assistant UI',
    (tester) async {
      final service = _TextSendService();
      await tester.pumpWidget(
        MaterialApp(
          home: LocalAiInterviewScreen(
            conversationStore: _store,
            service: service,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '请解释阴阳的基本关系。');
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();

      expect(find.textContaining('本地知识索引'), findsNothing);
      expect(find.textContaining('剩余时间'), findsNothing);
      expect(find.byKey(const ValueKey('embedding-index-progress')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );


  testWidgets(
    '工具模式不显示整理本次症状，角色切换后旧快捷操作消失且不泄漏内部角色文案',
    (tester) async {
      final service = _TextSendService();
      await tester.pumpWidget(
        MaterialApp(
          home: LocalAiInterviewScreen(
            conversationStore: _store,
            service: service,
            imagePicker: _EmptyLocalAiImagePicker(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '我饭后腹胀，已经持续约两周。');
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();

      // 通用/问诊角色保留既有整理入口，但用户界面不展示内部角色/模型文案。
      expect(find.text('整理本次症状'), findsOneWidget);
      expect(find.textContaining('当前角色：'), findsNothing);
      expect(find.textContaining('模型负责对话与整理'), findsNothing);

      await tester.tap(find.byTooltip('切换助手角色'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('工具助手').last);
      await tester.pumpAndSettle();

      expect(find.text('整理本次症状'), findsNothing);
      expect(find.textContaining('当前角色：'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '规则问诊快捷选项在切换到工具角色后清除且不会劫持工具角色输入',
    (tester) async {
      final service = _TextSendService();
      await tester.pumpWidget(
        MaterialApp(
          home: LocalAiInterviewScreen(
            conversationStore: _store,
            service: service,
            imagePicker: _EmptyLocalAiImagePicker(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '开始规则问诊');
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
      final state = await _waitForTcmInterviewTaskState(
        tester,
        expectedPendingPromptId: 'temperature',
      );
      expect(state, isNotNull);
      final option = state!.pendingOptions.first;
      expect(find.text(option), findsWidgets);

      await tester.drag(find.byType(ListView).first, const Offset(0, 5000));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('切换助手角色'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('工具助手').last);
      await tester.pumpAndSettle();

      // 切换角色后旧问诊选项不再显示，旧控制器不再接管下一轮输入。
      expect(find.text(option), findsNothing);
      expect(find.text('整理本次症状'), findsNothing);
      await tester.enterText(
        find.byType(TextField),
        '帮我换算五运六气 2026-11-12',
      );
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('当前步骤需要使用下方 App 结构化控件'),
        findsNothing,
      );
      expect(find.textContaining('当前角色：'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('S3 经方度量衡上下文以 executionResults 提交而不是整段快照 userText', (
    tester,
  ) async {
    final store = _MemoryConversationStore();
    final service = _TextSendService();
    final execution = DosageResultContextExecutor.executeWithSnapshot(
      arguments: const {'value': '1', 'unit': '两', 'standard': 'han'},
    );
    expect(execution.succeeded, isTrue);
    final snapshotId =
        execution.structuredSnapshot!['snapshotId']! as String;
    final contextRef = AiContextResolver.buildDosageResultContextRef(
      structuredSnapshot: execution.structuredSnapshot!,
    ).toMetadata();
    const shortQuestion = '请解释当前经方度量衡换算结果：说明实际输入、换算结果、字段含义与适用边界；'
        '不要重新换算，不得把单位换算结果说成推荐剂量。';

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          conversationStore: store,
          service: service,
          imagePicker: _EmptyLocalAiImagePicker(),
          initialMode: AssistantMode.tools,
          contextualExplanationOnly: true,
          contextRef: contextRef,
          initialUserMessage: shortQuestion,
          autoSendInitialMessage: true,
          contextualToolResult: execution.result,
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (var attempt = 0; attempt < 100 && service.sentTexts.isEmpty; attempt++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();

    expect(service.sentTexts, hasLength(1));
    final sentText = service.sentTexts.single;
    expect(sentText, shortQuestion);
    expect(sentText.length, lessThan(200));
    expect(sentText, isNot(contains('【当前工具结果情境】')));
    expect(sentText, isNot(contains('15.625')));
    expect(sentText, isNot(contains(snapshotId)));

    final envelope = jsonDecode(
      service.structuredReasoningContexts.single
          .split('\n')
          .skip(1)
          .join('\n'),
    ) as Map<String, dynamic>;
    expect(envelope['mode'], 'tools');
    expect(envelope['actionCapabilityAllowlist'], isEmpty);
    final executionResults =
        (envelope['executionResults'] as List).cast<Map<String, dynamic>>();
    expect(executionResults, hasLength(1));
    expect(executionResults.single['capabilityId'], 'dosage');
    expect(executionResults.single['status'], 'SUCCEEDED');
    expect(executionResults.single['actualArguments'], const {
      'value': '1',
      'unit': '两',
      'standard': 'han',
    });
    final resultValues =
        executionResults.single['resultValues'] as Map<String, dynamic>;
    expect(resultValues['换算结果'], '15.625');
    expect(resultValues['目标单位'], '克');
    final evidenceId = 'tool-result-contextual-$snapshotId';
    final rankedEvidence =
        (envelope['rankedEvidence'] as List).cast<Map<String, dynamic>>();
    expect(
      rankedEvidence.map((item) => item['evidenceId']),
      contains(evidenceId),
    );
    expect(envelope['knownEvidenceIds'], contains(evidenceId));

    expect(service.finalizedReasoningAnswers, hasLength(1));
    expect(service.rejectedReasoningRequestIds, isEmpty);
    final visibleRows = store._messages.values
        .expand((rows) => rows)
        .where((row) => row['role'] == 'user' || row['role'] == 'assistant')
        .toList(growable: false);
    expect(
      visibleRows.where((row) => row['role'] == 'user').single['content'],
      shortQuestion,
    );
    expect(visibleRows.where((row) => row['role'] == 'assistant'), hasLength(1));
    final toolRows = store._messages.values
        .expand((rows) => rows)
        .where((row) => row['role'] == 'tool')
        .map((row) => row['content'] as String)
        .toList(growable: false);
    expect(toolRows, containsAll(<String>[
      'REASONING_TURN_PENDING',
      'REASONING_TURN_FINALIZED',
    ]));
    expect(toolRows, isNot(contains('REASONING_TURN_UNKNOWN')));
    expect(toolRows, isNot(contains('REASONING_TURN_REJECTED')));
    expect(tester.takeException(), isNull);
  });

  testWidgets('S3 工具结果状态非成功时 fail-closed 不发送 Native', (tester) async {
    final store = _MemoryConversationStore();
    final service = _TextSendService();
    final execution = DosageResultContextExecutor.executeWithSnapshot(
      arguments: const {'value': '1', 'unit': '两', 'standard': 'han'},
    );
    final contextRef = AiContextResolver.buildDosageResultContextRef(
      structuredSnapshot: execution.structuredSnapshot!,
    ).toMetadata();
    final failedResult = AssistantToolResult(
      toolId: 'dosage',
      title: execution.result.title,
      values: execution.result.values,
      sourceIds: execution.result.sourceIds,
      arguments: execution.result.arguments,
      status: AssistantToolExecutionStatus.unknown,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          conversationStore: store,
          service: service,
          imagePicker: _EmptyLocalAiImagePicker(),
          initialMode: AssistantMode.tools,
          contextualExplanationOnly: true,
          contextRef: contextRef,
          initialUserMessage: '请解释当前经方度量衡换算结果。',
          autoSendInitialMessage: true,
          contextualToolResult: failedResult,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 300));

    expect(service.sentTexts, isEmpty);
    expect(service.structuredReasoningContexts, isEmpty);
    expect(
      find.textContaining('工具结果状态不是成功或缺少来源标识'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('S3 工具结果解释被 Native 明确拒绝时账本写 REJECTED 且不伪造 FINALIZED', (
    tester,
  ) async {
    final store = _MemoryConversationStore();
    final service = _InvalidToolReplyService();
    final execution = DosageResultContextExecutor.executeWithSnapshot(
      arguments: const {'value': '1', 'unit': '两', 'standard': 'han'},
    );
    final contextRef = AiContextResolver.buildDosageResultContextRef(
      structuredSnapshot: execution.structuredSnapshot!,
    ).toMetadata();

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          conversationStore: store,
          service: service,
          imagePicker: _EmptyLocalAiImagePicker(),
          initialMode: AssistantMode.tools,
          contextualExplanationOnly: true,
          contextRef: contextRef,
          initialUserMessage: '请解释当前经方度量衡换算结果。',
          autoSendInitialMessage: true,
          contextualToolResult: execution.result,
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (var attempt = 0;
        attempt < 100 && service.structuredReasoningContexts.isEmpty;
        attempt++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();

    expect(service.sentTexts, hasLength(1));
    expect(service.finalizedReasoningAnswers, isEmpty);
    expect(service.rejectedReasoningRequestIds, hasLength(1));
    final toolRows = store._messages.values
        .expand((rows) => rows)
        .where((row) => row['role'] == 'tool')
        .toList(growable: false);
    expect(
      toolRows.where((row) => row['content'] == 'REASONING_TURN_FINALIZED'),
      isEmpty,
    );
    expect(
      toolRows.where((row) => row['content'] == 'REASONING_TURN_UNKNOWN'),
      isEmpty,
    );
    final rejected = toolRows
        .singleWhere((row) => row['content'] == 'REASONING_TURN_REJECTED');
    final metadata =
        jsonDecode(rejected['metadata'] as String) as Map<String, dynamic>;
    expect(metadata['status'], 'REJECTED');
    expect(metadata['failureCode'], 'REASONING_RESPONSE_INVALID_JSON');
    expect(
      store._messages.values
          .expand((rows) => rows)
          .where((row) => row['role'] == 'assistant'),
      isEmpty,
      reason: '结构化拒绝不得写入成功历史',
    );
    expect(find.textContaining('不是合法完整的 JSON'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Q5 Evidence Trace：同一 traceId 下可还原检索、模型输入、模型输出与 adapter 结果',
      (tester) async {
    await tester.runAsync(() async {
      await FormulaRepository.load();
      await HerbRepository.load();
    });
    const traceId = 'abababababababababababababababab';
    final events = <AiTraceEvent>[];
    final recorder = AiTraceRecorder(
      enabled: true,
      writer: (event) async => events.add(event),
      idFactory: () => traceId,
      clock: () => DateTime(2026, 12, 31, 10),
    );
    final store = _MemoryConversationStore();
    final service = _TextSendService();
    final resolvedModel = _localEmbeddingResolved();
    final retrieval = AiCloudEmbeddingAppRetrieval.forTesting(
      resolveIfConfigured: () async => resolvedModel,
      retrieve: ({
        required requestId,
        required originalQuery,
        required embeddingQuery,
        required queryId,
        required topK,
      }) async {
        return CandidateEvidenceBatch(
          requestId: requestId,
          originalQuery: originalQuery,
          derivedQueries: [
            DerivedEvidenceQuery(
              queryId: queryId,
              query: embeddingQuery,
              reasons: const ['CURRENT_USER_TEXT'],
            ),
          ],
          status: CandidateEvidenceBatchStatus.retrieved,
          candidates: [
            CandidateEvidence(
              evidenceId: 'embedding:herb:chaihu:chunk-1',
              sourceId: 'herb:柴胡',
              origin: CandidateEvidenceOrigin.appData,
              materialKind: 'herb',
              title: '柴胡',
              excerpt: '向量索引保留的柴胡本草条目摘录。',
              queryId: queryId,
              retrievalMethod: 'AI_EMBEDDING_VECTOR',
              matchBasis: 'EMBEDDING_SIMILARITY',
              completeness: CandidateEvidenceCompleteness.complete,
              sourceKey: 'herb',
              sourceLabel: 'App本草库',
              localBacklink: 'assets/data/herbs.json#name=柴胡',
              hasLocalBacklink: true,
              chunkId: 'herb:chaihu:chunk-1',
              sourceVersion: 'source-version-1',
              verificationStatus: 'UNKNOWN',
            ),
          ],
          diagnostics: const ['AI_EMBEDDING_CANDIDATE_ORDER_PRESERVED'],
        );
      },
    );
    await tester.pumpWidget(MaterialApp(
      home: LocalAiInterviewScreen(
        conversationStore: store,
        service: service,
        imagePicker: _EmptyLocalAiImagePicker(),
        traceRecorder: recorder,
        testCloudEmbeddingRetrieval: retrieval,
      ),
    ));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '柴胡的本草资料');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    final envelope = jsonDecode(
      service.structuredReasoningContexts.single.split('\n').skip(1).join('\n'),
    ) as Map<String, dynamic>;
    final requestEvidence =
        (envelope['rankedEvidence'] as List).cast<Map<String, dynamic>>();
    expect(requestEvidence, isNotEmpty,
        reason: 'Q5 复验必须有真实进入模型输入的证据');

    final traceEvents =
        events.where((event) => event.traceId == traceId).toList();
    AiTraceEvent evidenceEvent(AiTraceStage stage) => traceEvents
        .where((event) => event.stage == stage && event.evidenceTrace != null)
        .single;
    final retrievalJson =
        evidenceEvent(AiTraceStage.retrieval).toJson()['evidence_trace']
            as Map<String, Object?>;
    final modelInputJson =
        evidenceEvent(AiTraceStage.modelInput).toJson()['evidence_trace']
            as Map<String, Object?>;
    final modelOutputJson =
        evidenceEvent(AiTraceStage.modelOutput).toJson()['evidence_trace']
            as Map<String, Object?>;
    final adapterJson =
        evidenceEvent(AiTraceStage.resultValidation).toJson()['evidence_trace']
            as Map<String, Object?>;

    final embeddingRequestId =
        retrievalJson['embedding_request_id'] as String;
    expect(embeddingRequestId, startsWith('embedding-'));
    expect(embeddingRequestId, isNot(traceId));
    expect(retrievalJson['embedding_batch_request_id'], embeddingRequestId);
    expect(retrievalJson['embedding_status'], 'RETRIEVED');
    final candidates =
        (retrievalJson['candidates'] as List).cast<Map<String, Object?>>();
    expect(candidates, isNotEmpty);
    for (var index = 0; index < candidates.length; index++) {
      expect(candidates[index]['order'], index);
    }
    final embeddingCandidate = candidates.singleWhere(
      (candidate) => candidate['chunk_id'] == 'herb:chaihu:chunk-1',
    );
    expect(
      (embeddingCandidate['evidence_id'] as String)
          .endsWith('embedding:herb:chaihu:chunk-1'),
      isTrue,
    );
    expect(embeddingCandidate['source_id'], 'herb:柴胡');
    expect(embeddingCandidate['retrieval_method'], 'AI_EMBEDDING_VECTOR');
    final ranking = retrievalJson['ranking'] as Map<String, Object?>;
    expect(
      (ranking['ordered_evidence_ids'] as List).cast<String>(),
      isNotEmpty,
    );
    final budget = retrievalJson['budget'] as Map<String, Object?>;
    expect(budget['unit'], 'CHARACTERS');
    expect(budget['applied'], isTrue);
    expect(retrievalJson['source_resolution'], isNotEmpty);

    expect(modelInputJson['reasoning_request_id'], traceId);
    final rankedPairs = (modelInputJson['reasoning_ranked_evidence'] as List)
        .cast<Map<String, Object?>>();
    expect(
      rankedPairs.map((item) => item['evidence_id']).toList(),
      requestEvidence.map((item) => item['evidenceId']).toList(),
    );
    expect(
      rankedPairs.every((item) =>
          item['source_id'] is String &&
          (item['source_id']! as String).isNotEmpty),
      isTrue,
      reason: 'sourceId 映射只保留在 App 侧 TRACE，模型可见信封只含 evidenceId',
    );
    expect(
      modelInputJson['model_input_evidence_ids'],
      requestEvidence.map((item) => item['evidenceId']).toList(),
    );
    expect(
      modelInputJson['model_input_evidence_count'],
      requestEvidence.length,
    );
    final contextCharacters =
        modelInputJson['context_characters'] as Map<String, Object?>;
    expect(contextCharacters['guarded'], greaterThan(0));
    expect(contextCharacters['supplemental'], greaterThan(0));

    expect(modelOutputJson['reasoning_request_id'], traceId);
    expect(modelOutputJson['decode_status'], 'COMPLETED');
    expect(modelOutputJson['response_kind'], 'ANSWER');
    expect(modelOutputJson['referenced_evidence_state'], 'OBSERVED');
    expect(
      modelOutputJson['referenced_evidence_ids'],
      modelInputJson['model_input_evidence_ids'],
    );

    expect(adapterJson['reasoning_request_id'], traceId);
    expect(adapterJson.containsKey('failure_code'), isFalse);
    final resolvedSourceIds =
        (adapterJson['resolved_source_ids'] as List).cast<String>();
    expect(resolvedSourceIds, isNotEmpty);
    expect(
      evidenceEvent(AiTraceStage.retrieval).sourceIds.toSet(),
      containsAll(resolvedSourceIds),
    );
    expect(
      adapterJson['resolved_evidence_ids'],
      modelInputJson['model_input_evidence_ids'],
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Q5 Evidence Trace：ANSWER_WITHOUT_EVIDENCE 关联 OBSERVED_EMPTY 与结构化引用',
      (tester) async {
    await tester.runAsync(() async {
      await FormulaRepository.load();
      await HerbRepository.load();
    });
    const traceId = 'cdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcd';
    final events = <AiTraceEvent>[];
    final recorder = AiTraceRecorder(
      enabled: true,
      writer: (event) async => events.add(event),
      idFactory: () => traceId,
      clock: () => DateTime(2026, 12, 31, 11),
    );
    final store = _MemoryConversationStore();
    final service = _EmptyCitationReplyService();
    await tester.pumpWidget(MaterialApp(
      home: LocalAiInterviewScreen(
        conversationStore: store,
        service: service,
        imagePicker: _EmptyLocalAiImagePicker(),
        traceRecorder: recorder,
      ),
    ));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '柴胡的本草资料');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(service.sentTexts, ['柴胡的本草资料']);
    expect(find.textContaining('证据引用或证据支持不符合要求'), findsOneWidget);
    final envelope = jsonDecode(
      service.structuredReasoningContexts.single.split('\n').skip(1).join('\n'),
    ) as Map<String, dynamic>;
    final requestEvidence =
        (envelope['rankedEvidence'] as List).cast<Map<String, dynamic>>();
    expect(requestEvidence, isNotEmpty);

    final traceEvents =
        events.where((event) => event.traceId == traceId).toList();
    AiTraceEvent evidenceEvent(AiTraceStage stage) => traceEvents
        .where((event) => event.stage == stage && event.evidenceTrace != null)
        .single;
    final modelInputJson =
        evidenceEvent(AiTraceStage.modelInput).toJson()['evidence_trace']
            as Map<String, Object?>;
    final modelOutputJson =
        evidenceEvent(AiTraceStage.modelOutput).toJson()['evidence_trace']
            as Map<String, Object?>;
    final resultValidationEvent = evidenceEvent(AiTraceStage.resultValidation);
    final adapterJson =
        resultValidationEvent.toJson()['evidence_trace']
            as Map<String, Object?>;

    expect(
      modelInputJson['model_input_evidence_ids'],
      requestEvidence.map((item) => item['evidenceId']).toList(),
      reason: '拒绝前必须证明证据确实进入了模型输入',
    );
    expect(modelOutputJson['reasoning_request_id'], traceId);
    expect(modelOutputJson['response_kind'], 'ANSWER');
    expect(modelOutputJson['decode_status'], 'COMPLETED');
    expect(modelOutputJson['referenced_evidence_state'], 'OBSERVED_EMPTY');
    expect(modelOutputJson['referenced_evidence_ids'], isEmpty);
    expect(modelOutputJson['referenced_evidence_count'], 0);

    expect(resultValidationEvent.status, AiTraceStatus.failed);
    expect(
      resultValidationEvent.errorCode,
      'REASONING_RESPONSE_ANSWER_WITHOUT_EVIDENCE',
    );
    expect(adapterJson['reasoning_request_id'], traceId);
    expect(
      adapterJson['failure_code'],
      'REASONING_RESPONSE_ANSWER_WITHOUT_EVIDENCE',
    );
    expect(adapterJson['failure_category'], 'EVIDENCE');
    expect(adapterJson['resolved_source_ids'], isEmpty);
    expect(adapterJson['resolved_evidence_ids'], isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Q5 Evidence Trace：TRACE 默认关闭时不写入任何事件', (tester) async {
    final events = <AiTraceEvent>[];
    final recorder =
        AiTraceRecorder(writer: (event) async => events.add(event));
    final store = _MemoryConversationStore();
    final service = _TextSendService();
    await tester.pumpWidget(MaterialApp(
      home: LocalAiInterviewScreen(
        conversationStore: store,
        service: service,
        imagePicker: _EmptyLocalAiImagePicker(),
        traceRecorder: recorder,
      ),
    ));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '你好');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(service.sentTexts, ['你好']);
    expect(events, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Q5 Evidence Trace：TRACE 写入异常不影响正常问答', (tester) async {
    final recorder = AiTraceRecorder(
      enabled: true,
      writer: (_) async => throw StateError('trace storage unavailable'),
      idFactory: () => 'efefefefefefefefefefefefefefefef',
      clock: () => DateTime(2026, 12, 31, 12),
    );
    final store = _MemoryConversationStore();
    final service = _TextSendService();
    await tester.pumpWidget(MaterialApp(
      home: LocalAiInterviewScreen(
        conversationStore: store,
        service: service,
        imagePicker: _EmptyLocalAiImagePicker(),
        traceRecorder: recorder,
      ),
    ));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '你好');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(service.sentTexts, ['你好']);
    expect(service.finalizedReasoningAnswers, hasLength(1));
    expect(find.textContaining('已收到你的描述'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('截断 JSON（decodeAtCap=true）→ 独立截断分类与恢复提示', (tester) async {
    final store = _MemoryConversationStore();
    final service = _TruncatedAtCapReplyService();
    await tester.pumpWidget(MaterialApp(
      home: LocalAiInterviewScreen(
        conversationStore: store,
        service: service,
        imagePicker: _EmptyLocalAiImagePicker(),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '解读小柴胡汤');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();
    for (var attempt = 0;
        attempt < 100 && service.rejectedReasoningRequestIds.isEmpty;
        attempt++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();

    expect(service.sentTexts, ['解读小柴胡汤']);
    expect(service.finalizedReasoningAnswers, isEmpty);
    expect(service.rejectedReasoningRequestIds, hasLength(1));
    final toolRows = store._messages.values
        .expand((rows) => rows)
        .where((row) => row['role'] == 'tool')
        .toList(growable: false);
    final rejected = toolRows
        .singleWhere((row) => row['content'] == 'REASONING_TURN_REJECTED');
    final metadata =
        jsonDecode(rejected['metadata'] as String) as Map<String, dynamic>;
    expect(metadata['status'], 'REJECTED');
    expect(
      metadata['failureCode'],
      'REASONING_RESPONSE_TRUNCATED_AT_OUTPUT_CAP',
    );
    expect(
      store._messages.values
          .expand((rows) => rows)
          .where((row) => row['role'] == 'assistant'),
      isEmpty,
      reason: '截断结果不得修补为成功回答或写入成功历史',
    );
    expect(find.textContaining('输出上限处被截断'), findsOneWidget);
    expect(find.textContaining('缩短问题'), findsOneWidget);
    expect(find.textContaining('不是合法完整的 JSON'), findsNothing);
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller?.text,
      '解读小柴胡汤',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('模型空输出 → EMPTY_MODEL_RESPONSE 可恢复拒绝提示', (tester) async {
    final store = _MemoryConversationStore();
    final service = _EmptyModelReplyService();
    await tester.pumpWidget(MaterialApp(
      home: LocalAiInterviewScreen(
        conversationStore: store,
        service: service,
        imagePicker: _EmptyLocalAiImagePicker(),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '解读桂枝汤');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();
    for (var attempt = 0;
        attempt < 100 && service.rejectedReasoningRequestIds.isEmpty;
        attempt++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();

    expect(service.finalizedReasoningAnswers, isEmpty);
    final toolRows = store._messages.values
        .expand((rows) => rows)
        .where((row) => row['role'] == 'tool')
        .toList(growable: false);
    final rejected = toolRows
        .singleWhere((row) => row['content'] == 'REASONING_TURN_REJECTED');
    final metadata =
        jsonDecode(rejected['metadata'] as String) as Map<String, dynamic>;
    expect(metadata['failureCode'], 'EMPTY_MODEL_RESPONSE');
    expect(find.textContaining('没有返回可解析的结构化内容'), findsOneWidget);
    expect(find.textContaining('内部协议绑定'), findsNothing);
    expect(find.textContaining('重启应用'), findsNothing);
    expect(tester.takeException(), isNull);
  });

}


/// Registers a real pending turn on the fake but returns an at-cap truncated
/// JSON reply so the adapter classifies it as
/// REASONING_RESPONSE_TRUNCATED_AT_OUTPUT_CAP.
class _TruncatedAtCapReplyService extends _TextSendService {
  @override
  Future<LocalAiReasoningPendingReply> _sendReasoningReply(
    String text, {
    required int conversationId,
    required String requestId,
    required String context,
    required String reasoningContext,
    String? traceId,
    String? attachmentType,
  }) async {
    final pending = await super._sendReasoningReply(
      text,
      conversationId: conversationId,
      requestId: requestId,
      context: context,
      reasoningContext: reasoningContext,
      traceId: traceId,
      attachmentType: attachmentType,
    );
    return LocalAiReasoningPendingReply(
      requestId: pending.requestId,
      reply:
          '{"schemaVersion":1,"requestId":"${pending.requestId}",'
          '"segments":["未完成的方剂回答${' ' * 60}',
      backend: pending.backend,
      traceId: pending.traceId,
      generationBoundary: const ReasoningGenerationBoundary(
        decodeTokens: 1024,
        maxOutputTokens: 1024,
        decodeAtCap: true,
        finishReason: 'UNKNOWN',
      ),
    );
  }
}

/// Returns a whitespace-only reply while reporting decode at the cap, like an
/// abnormal model termination that never produced JSON content.
class _EmptyModelReplyService extends _TextSendService {
  @override
  Future<LocalAiReasoningPendingReply> _sendReasoningReply(
    String text, {
    required int conversationId,
    required String requestId,
    required String context,
    required String reasoningContext,
    String? traceId,
    String? attachmentType,
  }) async {
    final pending = await super._sendReasoningReply(
      text,
      conversationId: conversationId,
      requestId: requestId,
      context: context,
      reasoningContext: reasoningContext,
      traceId: traceId,
      attachmentType: attachmentType,
    );
    return LocalAiReasoningPendingReply(
      requestId: pending.requestId,
      reply: '  \n\t ',
      backend: pending.backend,
      traceId: pending.traceId,
      generationBoundary: const ReasoningGenerationBoundary(
        decodeTokens: 1024,
        maxOutputTokens: 1024,
        decodeAtCap: true,
        finishReason: 'UNKNOWN',
      ),
    );
  }
}

/// Registers a real pending turn on the fake but returns a truncated JSON
/// reply, so the adapter rejects it as REASONING_RESPONSE_INVALID_JSON.
class _InvalidToolReplyService extends _TextSendService {
  @override
  Future<LocalAiReasoningPendingReply> _sendReasoningReply(
    String text, {
    required int conversationId,
    required String requestId,
    required String context,
    required String reasoningContext,
    String? traceId,
    String? attachmentType,
  }) async {
    final pending = await super._sendReasoningReply(
      text,
      conversationId: conversationId,
      requestId: requestId,
      context: context,
      reasoningContext: reasoningContext,
      traceId: traceId,
      attachmentType: attachmentType,
    );
    return LocalAiReasoningPendingReply(
      requestId: pending.requestId,
      reply: '{"schemaVersion":1,"requestId":"$requestId"',
      backend: pending.backend,
      traceId: pending.traceId,
    );
  }
}

/// Returns a structurally valid ANSWER that cites no evidence while the
/// request supplied ranked evidence, reproducing the Q5 rejection path.
class _EmptyCitationReplyService extends _TextSendService {
  _EmptyCitationReplyService() {
    omitReferencedEvidenceIds = true;
  }
}
