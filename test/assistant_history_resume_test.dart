import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/data/assistant_conversation_store.dart';
import 'package:nihaisha_app/engine/diagnostic_engine.dart';
import 'package:nihaisha_app/models/diagnosis.dart';
import 'package:nihaisha_app/models/tcm_interview_task_state.dart';
import 'package:nihaisha_app/screens/local_ai_interview_screen.dart';
import 'package:nihaisha_app/services/local_ai_service.dart';
import 'package:nihaisha_app/services/local_ai_transcript_restore_policy.dart';
import 'package:nihaisha_app/services/assistant_reasoning_turn_ledger.dart';
import 'package:nihaisha_app/services/tcm_interview_conversation_controller.dart';
import 'package:nihaisha_app/models/assistant_message_metadata.dart';
import 'package:nihaisha_app/models/assistant_tool_result.dart';
import 'package:nihaisha_app/models/tool_execution_plan.dart';
import 'package:nihaisha_app/data/saved_chart_repository.dart';
import 'package:nihaisha_app/models/bookmark.dart';

Finder _assistantMarkdownContaining(Iterable<String> fragments) =>
    find.byWidgetPredicate(
      (widget) => widget is MarkdownBody &&
          fragments.every((fragment) => widget.data.contains(fragment)),
    );

const _readyStatus = LocalAiModelStatus(
  installed: true,
  fileExists: true,
  ready: true,
  modelPath: '/app/ai_models/gemma-4-E4B-it.litertlm',
  sizeBytes: 3659530240,
  expectedSizeBytes: 3659530240,
  backend: 'cpu',
);

class _NoLostImagePicker implements LocalAiImagePicker {
  @override
  Future<String?> pickCameraImagePath() async => null;

  @override
  Future<String?> pickGalleryImagePath() async => null;

  @override
  Future<String?> retrieveLostImagePath() async => null;
}

class _HistoryResumeService extends LocalAiService {
  String? restoredTranscript;
  int? restoredConversationId;
  List<String> restoredUserMessages = const [];
  final sentEnvelopes = <Map<String, dynamic>>[];

  @override
  Future<LocalAiModelStatus> getStatus() async => _readyStatus;

  @override
  Future<void> restoreConversation({
    required int conversationId,
    required LocalAiTranscriptRestoreResult restore,
    required List<String> userMessages,
    required bool userMessagesTruncated,
  }) async {
    restoredConversationId = conversationId;
    restoredTranscript = restore.transcript;
    restoredUserMessages = List<String>.from(userMessages);
  }

  Future<LocalAiReasoningPendingReply> _sendStructuredReply(
    String text, {
    required String requestId,
    required String reasoningContext,
    String? traceId,
  }) async {
    final envelopeStart = reasoningContext.lastIndexOf('\n');
    final envelope = jsonDecode(
      reasoningContext.substring(envelopeStart + 1),
    ) as Map<String, dynamic>;
    sentEnvelopes.add(envelope);
    final rankedEvidence = (envelope['rankedEvidence'] as List<dynamic>)
        .map((item) => (item as Map<String, dynamic>)['evidenceId'] as String)
        .toList(growable: false);
    return LocalAiReasoningPendingReply(
      requestId: requestId,
      backend: 'cpu',
      traceId: traceId,
      reply: jsonEncode({
        'schemaVersion': 1,
        'requestId': requestId,
        'responseKind': 'ANSWER',
        'status': 'COMPLETED',
        'segments': ['续聊成功：$text'],
        'referencedEvidenceIds': rankedEvidence,
        'unknowns': <String>[],
        'conflicts': <String>[],
        'omittedEvidenceIds': <String>[],
      }),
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
  }) => _sendStructuredReply(
    text,
    requestId: requestId,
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
  }) => _sendStructuredReply(
    text,
    requestId: requestId,
    reasoningContext: reasoningContext,
    traceId: traceId,
  );

  @override
  Future<void> finalizeReasoningTurn({
    required int conversationId,
    required String requestId,
    required String validatedAnswer,
  }) async {}

  @override
  Future<void> rejectReasoningTurn({
    required int conversationId,
    required String requestId,
  }) async {}
}

class _MemoryConversationStore implements AssistantConversationStore {
  int _nextId = 3;
  int _nextMessageId = 5;

  final Map<int, Map<String, Object?>> conversations = {
    1: {
      'id': 1,
      'title': '可继续的历史会话',
      'mode': 'consultation',
      'created_at': '2026-11-04T08:00:00.000',
      'updated_at': '2026-11-04T08:10:00.000',
      'last_message_preview': '口苦持续多久？夜间是否容易醒？',
    },
    2: {
      'id': 2,
      'title': '待执行工具会话',
      'mode': 'metaphysics',
      'created_at': '2026-11-04T08:05:00.000',
      'updated_at': '2026-11-04T08:15:00.000',
      'last_message_preview': '已识别到你要使用五运六气推算。',
    },
  };

  final Map<int, TcmInterviewTaskState> taskStates = {};

  final Map<int, List<Map<String, Object?>>> messages = {
    1: [
      {
        'id': 1,
        'conversation_id': 1,
        'role': 'user',
        'content': '我最近口苦，睡眠也不好',
        'metadata': 'selectedMode=consultation;mode=consultation',
      },
      {
        'id': 2,
        'conversation_id': 1,
        'role': 'assistant',
        'content': '口苦持续多久？夜间是否容易醒？',
        'metadata': 'selectedMode=consultation;mode=consultation',
      },
    ],
    2: [
      {
        'id': 3,
        'conversation_id': 2,
        'role': 'user',
        'content': '帮我推算五运六气',
        'metadata': 'selectedMode=automatic;mode=metaphysics;replayable=true',
      },
      {
        'id': 4,
        'conversation_id': 2,
        'role': 'assistant',
        'content': '已识别到你要使用「五运六气推算」。实际计算由 App 内置工具执行。',
        'metadata': 'mode=metaphysics;selectedMode=automatic;tool=yunqi',
      },
    ],
  };

  @override
  Future<int> createAssistantConversation({
    String title = '新对话',
    String mode = 'general',
  }) async {
    final id = _nextId++;
    conversations[id] = {
      'id': id,
      'title': title,
      'mode': mode,
      'created_at': '2026-11-04T08:20:00.000',
      'updated_at': '2026-11-04T08:20:00.000',
      'last_message_preview': '',
    };
    messages[id] = [];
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
        (messages[conversationId] ?? const <Map<String, Object?>>[]).any(
          (row) => row['invocation_key'] == invocationKey,
        )) {
      throw StateError('DUPLICATE_TEST_INVOCATION_KEY');
    }
    final row = <String, Object?>{
      'id': _nextMessageId++,
      'conversation_id': conversationId,
      'role': role,
      'content': content,
      'metadata': metadata,
      'invocation_key': invocationKey,
    };
    messages.putIfAbsent(conversationId, () => []).add(row);
    final conversation = conversations[conversationId]!;
    conversation['updated_at'] = '2026-11-04T08:30:00.000';
    conversation['last_message_preview'] = content;
    return row['id']! as int;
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
    final rows = conversations.values
        .where((row) => (messages[row['id']] ?? const []).isNotEmpty)
        .toList()
      ..sort((a, b) => (b['updated_at'] as String)
          .compareTo(a['updated_at'] as String));
    return limit == null ? rows : rows.take(limit).toList();
  }

  @override
  Future<List<Map<String, Object?>>> getAssistantMessages({
    required int conversationId,
  }) async =>
      List<Map<String, Object?>>.from(messages[conversationId] ?? const []);

  @override
  Future<List<Map<String, Object?>>> getAssistantMessagesForSessionState({
    required int conversationId,
    required int limit,
  }) async {
    if (limit <= 0 ||
        limit > AssistantConversationStore.maxSessionStateReadRows) {
      throw ArgumentError.value(
        limit,
        'limit',
        'Must be between 1 and ${AssistantConversationStore.maxSessionStateReadRows}',
      );
    }
    final visibleRows = (messages[conversationId] ?? const [])
        .where((row) => row['role'] == 'user' || row['role'] == 'assistant')
        .map((row) => Map<String, Object?>.from(row))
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
    taskStates[conversationId] = state;
  }

  @override
  Future<TcmInterviewTaskState?> getTcmInterviewTaskState({
    required int conversationId,
  }) async =>
      taskStates[conversationId];

  @override
  Future<void> deleteAssistantConversations(List<int> conversationIds) async {
    for (final id in conversationIds) {
      conversations.remove(id);
      messages.remove(id);
      taskStates.remove(id);
    }
  }
}

void main() {
  setUp(() {
    // This suite verifies Native Local history restoration. The production
    // path resolves the persisted task selection asynchronously; pin Local
    // explicitly so the fixture exercises the intended runtime contract.
    LocalAiInterviewScreen.testDefaultCloudTextSelection = false;
  });

  tearDown(() {
    LocalAiInterviewScreen.testDefaultCloudTextSelection = null;
  });

  testWidgets('恢复历史会话时保留尚未执行的工具操作入口', (tester) async {
    final store = _MemoryConversationStore();
    final service = _HistoryResumeService();
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          imagePicker: _NoLostImagePicker(),
          conversationStore: store,
        ),
      ),
    );
    await _pumpFrames(tester);

    final orderedConversations = await store.getAssistantConversations();
    expect(orderedConversations, hasLength(2));
    expect(orderedConversations.first['id'], 2);

    await tester.tap(find.byTooltip('历史对话'));
    await tester.pumpAndSettle();
    await _pumpFrames(tester, frames: 24);
    expect(find.text('历史对话'), findsOneWidget);
    expect(find.byType(ListTile), findsNWidgets(2));
    // The newest session (id 2) is the first row by updated_at ordering.
    await tester.tap(find.byType(ListTile).first);
    await _pumpFrames(tester);

    expect(find.text('打开五运六气推算'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('恢复等待参数的保存命盘后可在对话中继续确认并执行', (tester) async {
    final store = _MemoryConversationStore();
    store.messages[2]![1]['content'] = '请回复列表中的记录 ID。';
    store.messages[2]![1]['metadata'] = AssistantMessageMetadata(
      mode: 'metaphysics',
      selectedMode: 'automatic',
      toolId: 'saved_charts',
      toolStatus: 'AWAITING_PARAMETERS',
      invocationOrigin: InvocationOrigin.aiDispatch.name,
      toolArguments: const {'saved_chart_id': '42'},
    ).encode();

    final service = _HistoryResumeService();
    final charts = [
      SavedChart(
        id: 42,
        name: '命盘 1988-06-07 女',
        isMale: false,
        solarIso: DateTime(1988, 6, 7, 12, 0).toIso8601String(),
        createdAt: 100,
      ),
    ];
    Map<String, String>? executedArguments;

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          imagePicker: _NoLostImagePicker(),
          conversationStore: store,
          testSavedChartsLoader: () async => charts,
          testHeadlessToolExecutor: (arguments) {
            executedArguments = Map<String, String>.from(arguments);
            return AssistantToolResult(
              toolId: 'saved_charts',
              title: '我的命盘库',
              values: const {
                '保存记录 ID': '42',
                '排盘类型': '八字',
                '完整排盘结果': '【八字排盘完整结果】四柱：戊辰、戊午、甲寅、庚午',
              },
              sourceIds: const [
                'local-data:saved-chart:42',
                'local-engine:bazi',
              ],
              arguments: Map<String, String>.unmodifiable(arguments),
            );
          },
        ),
      ),
    );
    await _pumpFrames(tester);

    await tester.tap(find.byTooltip('历史对话'));
    await _pumpFrames(tester);
    await tester.tap(find.byType(ListTile).first);
    await _pumpFrames(tester);

    expect(service.restoredTranscript, contains('请回复列表中的记录 ID'));
    expect(find.textContaining('1988-06-07'), findsNothing);
    await tester.enterText(find.byType(TextField).first, '八字');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await _pumpFrames(tester);

    expect(executedArguments, const {
      'saved_chart_id': '42',
      'chart_type': 'bazi',
    });
    final resumedExecution = (service.sentEnvelopes.single['executionResults']
            as List)
        .cast<Map<String, dynamic>>()
        .single;
    expect(resumedExecution['capabilityId'], 'saved_charts');
    expect(resumedExecution['status'], 'SUCCEEDED');
    expect(resumedExecution['actualArguments'], const {
      'saved_chart_id': '42',
      'chart_type': 'bazi',
    });
    final resumedValues = resumedExecution['resultValues'] as Map;
    expect(
      resumedValues['完整排盘结果'],
      contains('四柱：戊辰、戊午、甲寅、庚午'),
    );
    expect(service.restoredTranscript, isNot(contains('四柱：戊辰、戊午、甲寅、庚午')));
    expect(service.restoredTranscript, isNot(contains('local-data:saved-chart:42')));
    expect(tester.takeException(), isNull);
  });

  testWidgets('恢复 FAILED 工具结果时显示重试入口并保留原始参数', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(402, 850);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = _MemoryConversationStore();
    // Remove the fixture's earlier pending tool action so this test isolates
    // the FAILED result rather than asserting against another message.
    store.messages[2]![1]['metadata'] = AssistantMessageMetadata(
      mode: 'metaphysics',
      selectedMode: 'automatic',
    ).encode();
    store.messages[2]!.add({
      'id': 5,
      'conversation_id': 2,
      'role': 'assistant',
      'content': '【五运六气推算执行结果】\\n执行状态：FAILED\\n执行参数：date=2026-11-07',
      'metadata': AssistantMessageMetadata(
        mode: 'metaphysics',
        selectedMode: 'automatic',
        toolId: 'yunqi',
        toolStatus: 'FAILED',
        toolArguments: const {'date': '2026-11-07'},
      ).encode(),
    });
    final service = _HistoryResumeService();
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          imagePicker: _NoLostImagePicker(),
          conversationStore: store,
        ),
      ),
    );
    await _pumpFrames(tester);

    await tester.tap(find.byTooltip('历史对话'));
    await _pumpFrames(tester);
    await tester.tap(find.byType(ListTile).first);
    await _pumpFrames(tester);

    expect(find.text('重试五运六气推算'), findsOneWidget);
    final visibleFailedResult = _assistantMarkdownContaining(
      const ['执行状态：FAILED', '执行参数：date=2026-11-07'],
    );
    expect(visibleFailedResult, findsOneWidget);
    expect(service.restoredTranscript, contains('帮我推算五运六气'));
    expect(service.restoredTranscript, isNot(contains('执行状态：FAILED')));
    expect(service.restoredTranscript, isNot(contains('执行参数：date=2026-11-07')));
    final failedMessage = store.messages[2]!.last;
    final failedMetadata = AssistantMessageMetadata.decode(
      failedMessage['metadata']! as String,
    );
    expect(failedMetadata.toolArguments, {'date': '2026-11-07'});

    // The preserved retry action still resolves the original App arguments.
    await tester.tap(find.text('重试五运六气推算'));
    await _pumpFrames(tester);
    expect(find.text('五运六气推算'), findsWidgets);
    expect(find.text('2026-11-07'), findsWidgets);
    expect(tester.takeException(), isNull);
  });


  testWidgets('恢复历史消息时将检索来源保留为独立导航而非对话审计文本', (tester) async {
    final store = _MemoryConversationStore();
    store.messages[1]!.add({
      'id': 5,
      'conversation_id': 1,
      'role': 'assistant',
      'content': '检索到相关学习资料。',
      'metadata': AssistantMessageMetadata(
        mode: 'learning',
        selectedMode: 'automatic',
        sourceIds: const ['shanghan:assets/shanghan/clause_001.md'],
        knowledgeStatus: 'PARTIAL:PROTOCOL_REJECTED',
      ).encode(),
    });
    final service = _HistoryResumeService();
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          imagePicker: _NoLostImagePicker(),
          conversationStore: store,
        ),
      ),
    );
    await _pumpFrames(tester);

    await tester.tap(find.byTooltip('历史对话'));
    await _pumpFrames(tester);
    await tester.tap(find.text('可继续的历史会话'));
    await _pumpFrames(tester);

    // Retrieval status/protocol diagnostics remain in persisted metadata,
    // not in the normal dialogue bubble.
    expect(find.textContaining('知识检索：'), findsNothing);
    expect(find.textContaining('结构化协议校验：'), findsNothing);
    expect(find.text('本轮检索资料'), findsOneWidget);
    final restoredMetadata = AssistantMessageMetadata.decode(
      store.messages[1]!.last['metadata']! as String,
    );
    expect(restoredMetadata.knowledgeStatus, 'PARTIAL:PROTOCOL_REJECTED');

    await tester.tap(find.text('本轮检索资料'));
    await _pumpFrames(tester);
    expect(find.text('《伤寒论》学习资料'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('退出工具页会以 CANCELLED 状态写回统一会话', (tester) async {
    final store = _MemoryConversationStore();
    final service = _HistoryResumeService();
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          imagePicker: _NoLostImagePicker(),
          conversationStore: store,
        ),
      ),
    );
    await _pumpFrames(tester);

    await tester.tap(find.byTooltip('历史对话'));
    await _pumpFrames(tester);
    await tester.tap(find.byType(ListTile).first);
    await _pumpFrames(tester);

    await tester.tap(find.text('打开五运六气推算'));
    await _pumpFrames(tester);
    await tester.binding.handlePopRoute();
    await _pumpFrames(tester);

    final messages = await store.getAssistantMessages(conversationId: 2);
    final resultMessage = messages.last;
    expect(resultMessage['role'], 'assistant');
    expect(resultMessage['content'], contains('用户退出工具页面，未提交执行结果。'));
    expect(resultMessage['content'], isNot(contains('执行状态：')));
    expect(resultMessage['content'], isNot(contains('来源标识：')));
    final metadata = AssistantMessageMetadata.decode(
      resultMessage['metadata']! as String,
    );
    expect(metadata.toolId, 'yunqi');
    expect(metadata.toolStatus, 'CANCELLED');
    expect(metadata.replayable, isFalse);
    // The cancelled execution remains persisted and visible, but is not a
    // validated business result and therefore must not enter model context.
    expect(
      service.restoredTranscript,
      isNot(contains('用户退出工具页面')),
    );
    expect(service.restoredTranscript, isNot(contains('执行状态：CANCELLED')));
    expect(service.restoredTranscript, contains('帮我推算五运六气'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('打开历史会话后继续发送，消息仍写入原会话', (tester) async {
    final store = _MemoryConversationStore();
    final service = _HistoryResumeService();
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          imagePicker: _NoLostImagePicker(),
          conversationStore: store,
        ),
      ),
    );
    await _pumpFrames(tester);

    await tester.tap(find.byTooltip('历史对话'));
    await _pumpFrames(tester);
    expect(find.text('可继续的历史会话'), findsOneWidget);

    await tester.tap(find.text('可继续的历史会话'));
    await _pumpFrames(tester);

    expect(service.restoredTranscript, contains('我最近口苦，睡眠也不好'));
    expect(service.restoredConversationId, 1);
    expect(service.restoredTranscript, contains('口苦持续多久？'));
    expect(
      service.restoredUserMessages,
      contains('我最近口苦，睡眠也不好'),
    );

    await tester.enterText(find.byType(TextField), '继续补充：舌苔薄白');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await _pumpFrames(tester);

    final messages = await store.getAssistantMessages(conversationId: 1);
    final visibleMessages = messages
        .where((message) => message['role'] == 'user' || message['role'] == 'assistant')
        .toList(growable: false);
    final reasoningLedgerRows =
        messages.where((message) => message['role'] == 'tool').toList();
    expect(visibleMessages, hasLength(4));
    expect(visibleMessages[2]['role'], 'user');
    expect(visibleMessages[2]['content'], '继续补充：舌苔薄白');
    expect(visibleMessages[3]['role'], 'assistant');
    expect(visibleMessages[3]['content'], '续聊成功：继续补充：舌苔薄白');
    expect(reasoningLedgerRows, hasLength(2));
    expect(reasoningLedgerRows.first['content'], 'REASONING_TURN_PENDING');
    expect(reasoningLedgerRows.last['content'], 'REASONING_TURN_FINALIZED');

    final conversations = await store.getAssistantConversations();
    expect(conversations, hasLength(2));
    expect(conversations.first['id'], 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('进程恢复将未确认推理请求标为 UNKNOWN 且不回放', (tester) async {
    final store = _MemoryConversationStore();
    final conversationId = await store.createAssistantConversation(
      title: '可恢复会话',
      mode: 'consultation',
    );
    await store.saveAssistantTurn(
      conversationId: conversationId,
      userContent: '已经完成的上一轮问题',
      assistantContent: '已经完成的上一轮回答',
    );
    const requestId = 'abcdef0123456789abcdef0123456789';
    await AssistantReasoningTurnLedger(store).begin(
      conversationId: conversationId,
      requestId: requestId,
      mode: 'consultation',
      userText: '尚未确认的请求原文',
    );

    final service = _HistoryResumeService();
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          imagePicker: _NoLostImagePicker(),
          conversationStore: store,
        ),
      ),
    );
    await _pumpFrames(tester);

    await tester.tap(find.byTooltip('历史对话'));
    await _pumpFrames(tester);
    await tester.tap(find.text('可恢复会话'));
    await _pumpFrames(tester);

    expect(find.text('尚未确认的请求原文'), findsOneWidget);
    expect(find.textContaining('UNKNOWN'), findsOneWidget);
    expect(service.restoredTranscript, contains('已经完成的上一轮问题'));
    expect(service.restoredTranscript, isNot(contains('尚未确认的请求原文')));
    expect(service.restoredUserMessages, contains('已经完成的上一轮问题'));
    expect(service.restoredUserMessages, isNot(contains('尚未确认的请求原文')));

    final rows = await store.getAssistantMessages(conversationId: conversationId);
    final visible = rows
        .where((row) => row['role'] == 'user' || row['role'] == 'assistant')
        .toList(growable: false);
    expect(visible, hasLength(4));
    final recoveredUser = visible[2];
    final recoveredAssistant = visible[3];
    expect(recoveredUser['content'], '尚未确认的请求原文');
    expect(
      AssistantMessageMetadata.decode(recoveredUser['metadata'] as String).replayable,
      isFalse,
    );
    expect(
      AssistantMessageMetadata.decode(recoveredAssistant['metadata'] as String)
          .reasoningRequestId,
      requestId,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('恢复历史结构化问诊后可以继续当前问题并写回原会话', (tester) async {
    final store = _MemoryConversationStore();
    final controller = TcmInterviewConversationController(
      defaultGender: '男',
    );
    controller.start(initialUserMessage: '开始规则问诊');
    final taskState = controller.createTaskState();
    final pendingPrompt = taskState.pendingPromptText!;

    store.taskStates[1] = taskState;
    store.messages[1] = [
      {
        'id': 1,
        'conversation_id': 1,
        'role': 'user',
        'content': '开始规则问诊',
        'metadata': 'selectedMode=automatic;mode=consultation',
      },
      {
        'id': 2,
        'conversation_id': 1,
        'role': 'assistant',
        'content': pendingPrompt,
        'metadata': 'mode=consultation',
      },
    ];

    final service = _HistoryResumeService();
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          imagePicker: _NoLostImagePicker(),
          conversationStore: store,
        ),
      ),
    );
    await _pumpFrames(tester);

    await tester.tap(find.byTooltip('历史对话'));
    await _pumpFrames(tester);
    await tester.tap(find.text('可继续的历史会话'));
    await _pumpFrames(tester);

    expect(find.text(pendingPrompt), findsOneWidget);
    expect(find.widgetWithText(ActionChip, taskState.pendingOptions.first),
        findsOneWidget);

    final selectedOption = taskState.pendingOptions.first;
    await tester.tap(find.widgetWithText(ActionChip, selectedOption));
    await _pumpFrames(tester);

    final resumedState = store.taskStates[1]!;
    expect(resumedState.pendingPromptId, 'tongue_pulse');
    final messages = await store.getAssistantMessages(conversationId: 1);
    expect(messages, hasLength(4));
    expect(messages[2]['role'], 'user');
    expect(messages[2]['content'], selectedOption);
    expect(messages[3]['role'], 'assistant');
    expect(messages[3]['content'], resumedState.pendingPromptText);
    expect(service.restoredTranscript, contains('开始规则问诊'));
    expect(service.restoredConversationId, 1);
    expect(tester.takeException(), isNull);
  });


  testWidgets('恢复 CANCELLED 工具结果时保留终态且不显示重试入口', (tester) async {
    final store = _MemoryConversationStore();
    // The base fixture also contains a separate unfinished tool request.
    // Remove that action so this test checks only the CANCELLED terminal row.
    store.messages[2]![1]['metadata'] = AssistantMessageMetadata(
      mode: 'metaphysics',
      selectedMode: 'automatic',
    ).encode();
    store.messages[2]!.add({
      'id': 5,
      'conversation_id': 2,
      'role': 'assistant',
      'content': '【五运六气推算执行结果】\\n执行状态：CANCELLED',
      'metadata': AssistantMessageMetadata(
        mode: 'metaphysics',
        selectedMode: 'automatic',
        toolId: 'yunqi',
        toolStatus: 'CANCELLED',
        toolArguments: const {'date': '2026-11-07'},
        replayable: true,
      ).encode(),
    });
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: _HistoryResumeService(),
          imagePicker: _NoLostImagePicker(),
          conversationStore: store,
        ),
      ),
    );
    await _pumpFrames(tester);

    await tester.tap(find.byTooltip('历史对话'));
    await _pumpFrames(tester);
    await tester.tap(find.byType(ListTile).first);
    await _pumpFrames(tester);

    expect(find.text('重试五运六气推算'), findsNothing);
    expect(find.text('打开五运六气推算'), findsNothing);
    expect(find.textContaining('执行状态：CANCELLED'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('恢复已完成的结构化辨证历史并提供收藏分享和复制处方操作', (tester) async {
    final store = _MemoryConversationStore();
    const resultText = '辨证结果\n【六经】少阳病\n【证型】少阳证\n【方剂】小柴胡汤';
    final diagnosis = DiagnosisResult(
      meridian: '少阳',
      pattern: '少阳证',
      patternDetail: '往来寒热，胸胁苦满。',
      formula: '小柴胡汤',
      recommendedFormulas: const ['小柴胡汤'],
      explanation: '结构化历史快照。',
      confidence: 0.8,
      matchedSymptoms: const ['口苦'],
      followUpQuestions: const [],
      answers: const {'bitter_mouth': true},
      prescription: const FormulaPrescription(
        formulaName: '小柴胡汤',
        components: [
          PrescriptionComponent(name: '柴胡', dosage: '24g', role: '君药'),
          PrescriptionComponent(name: '黄芩', dosage: '9g', role: '臣药'),
        ],
        dosage: '水煎服',
        preparation: '先煮柴胡',
        contraindication: '须由执业中医师核实',
      ),
    );
    store.taskStates[1] = TcmInterviewTaskState(
      taskId: 'completed-diagnosis-history',
      status: 'completed',
      snapshot: DiagnosticEngine().createSnapshot(),
      transcript: const [
        TcmInterviewTaskMessage(
          text: resultText,
          isUser: false,
          isResult: true,
        ),
      ],
      completedDiagnosis: diagnosis,
    );
    store.messages[1] = [
      {
        'id': 1,
        'conversation_id': 1,
        'role': 'user',
        'content': '开始规则问诊',
        'metadata': 'selectedMode=automatic;mode=consultation',
      },
      {
        'id': 2,
        'conversation_id': 1,
        'role': 'assistant',
        'content': resultText,
        'metadata': 'mode=consultation;selectedMode=automatic',
      },
    ];

    String? copiedText;
    String? sharedText;
    Bookmark? savedBookmark;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copiedText = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    const shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
    messenger.setMockMethodCallHandler(shareChannel, (call) async {
      if (call.method == 'share') {
        sharedText = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      messenger.setMockMethodCallHandler(shareChannel, null);
    });

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: _HistoryResumeService(),
          imagePicker: _NoLostImagePicker(),
          conversationStore: store,
          bookmarkWriter: (bookmark) async {
            savedBookmark = bookmark;
            return 1;
          },
        ),
      ),
    );
    await _pumpFrames(tester);
    await tester.tap(find.byTooltip('历史对话'));
    await _pumpFrames(tester);
    await tester.tap(find.text('可继续的历史会话'));
    await _pumpFrames(tester);

    expect(find.text(resultText), findsOneWidget);
    expect(find.text('收藏辨证结果'), findsOneWidget);
    expect(find.text('分享辨证结果'), findsOneWidget);
    expect(find.text('复制处方'), findsOneWidget);

    await tester.tap(find.text('收藏辨证结果'));
    await _pumpFrames(tester);
    expect(savedBookmark, isNotNull);
    expect(savedBookmark!.title, contains('少阳证'));
    expect(savedBookmark!.category, '辨证结果');
    expect(savedBookmark!.source, 'chat_diagnosis');
    expect(savedBookmark!.content, contains('小柴胡汤'));
    expect(find.text('已添加到收藏'), findsOneWidget);

    await tester.tap(find.text('分享辨证结果'));
    await _pumpFrames(tester);
    expect(sharedText, contains('【研纪辨证结果】'));
    expect(sharedText, contains('少阳证'));
    expect(sharedText, contains('小柴胡汤'));

    await tester.tap(find.text('复制处方'));
    await _pumpFrames(tester);
    expect(copiedText, contains('小柴胡汤'));
    expect(copiedText, contains('柴胡'));
    expect(tester.takeException(), isNull);
  });
}

Future<void> _pumpFrames(WidgetTester tester, {int frames = 12}) async {
  for (var frame = 0; frame < frames; frame++) {
    await tester.pump(const Duration(milliseconds: 80));
  }



}
