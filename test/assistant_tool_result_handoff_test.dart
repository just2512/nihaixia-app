import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/engine/yijing_engine.dart';
import 'package:nihaisha_app/data/assistant_conversation_store.dart';
import 'package:nihaisha_app/models/tcm_interview_task_state.dart';
import 'package:nihaisha_app/models/assistant_tool_result.dart';
import 'package:nihaisha_app/models/assistant_message_metadata.dart';
import 'package:nihaisha_app/screens/assistant_tool_router.dart';
import 'package:nihaisha_app/screens/yijing_result_screen.dart';
import 'package:nihaisha_app/screens/yijing_screen.dart';
import 'package:nihaisha_app/screens/local_ai_interview_screen.dart';
import 'package:nihaisha_app/screens/sanshan_lingqian_screen.dart';
import 'package:nihaisha_app/data/sanshan_lingqian_data.dart';
import 'package:nihaisha_app/data/saved_chart_repository.dart';
import 'package:nihaisha_app/services/sanshan_lingqian_tool_executor.dart';
import 'package:nihaisha_app/theme/app_colors.dart';
import 'package:nihaisha_app/screens/ziwuliuzhu_screen.dart';
import 'package:nihaisha_app/screens/dosage_converter_screen.dart';
import 'package:nihaisha_app/screens/yunqi_screen.dart';
import 'package:nihaisha_app/services/local_ai_service.dart';
import 'package:nihaisha_app/services/local_ai_transcript_restore_policy.dart';
import 'package:nihaisha_app/services/bazi_tool_executor.dart';
import 'package:nihaisha_app/services/ziwei_tool_executor.dart';
import 'package:nihaisha_app/services/yuxiaji_omen_tool_executor.dart';
import 'package:nihaisha_app/services/yunqi_tool_executor.dart';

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
  backend: 'litert',
);

class _NoLostImagePicker implements LocalAiImagePicker {
  @override
  Future<String?> pickCameraImagePath() async => null;

  @override
  Future<String?> pickGalleryImagePath() async => null;

  @override
  Future<String?> retrieveLostImagePath() async => null;
}

class _NoopAssistantConversationStore implements AssistantConversationStore {
  final savedMessages = <Map<String, Object?>>[];

  @override
  Future<int> createAssistantConversation({
    String title = '新对话',
    String mode = 'general',
  }) async => 1;

  @override
  Future<int> saveAssistantMessage({
    required int conversationId,
    required String role,
    required String content,
    String? metadata,
    String? invocationKey,
  }) async {
    if (invocationKey != null &&
        savedMessages.any((message) =>
            message['conversationId'] == conversationId &&
            message['invocation_key'] == invocationKey)) {
      throw StateError('Duplicate invocation key: $invocationKey');
    }
    savedMessages.add({
      'conversationId': conversationId,
      'role': role,
      'content': content,
      'metadata': metadata,
      'invocation_key': invocationKey,
    });
    return savedMessages.length;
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
  }) async => const [];

  @override
  Future<List<Map<String, Object?>>> getAssistantMessages({
    required int conversationId,
  }) async => savedMessages
      .where((message) => message['conversationId'] == conversationId)
      .map((message) => Map<String, Object?>.unmodifiable(message))
      .toList(growable: false);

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
    return const [];
  }

  @override
  Future<void> saveTcmInterviewTaskState({
    required int conversationId,
    required TcmInterviewTaskState state,
  }) async {}

  @override
  Future<TcmInterviewTaskState?> getTcmInterviewTaskState({
    required int conversationId,
  }) async => null;

  @override
  Future<void> deleteAssistantConversations(List<int> conversationIds) async {}
}

class _RecordingAssistantService extends LocalAiService {
  String? restoredTranscript;
  List<String> restoredUserMessages = const [];
  final sentTexts = <String>[];
  final sentContexts = <String>[];
  final sentEnvelopes = <Map<String, dynamic>>[];
  final _pendingReplies = <String, String>{};
  int modelCalls = 0;
  final intentQueries = <String>[];

  @override
  Future<LocalAiModelStatus> getStatus() async => _readyStatus;

  @override
  Future<LocalAiIntentResolution> resolveAssistantIntentWithTrace({
    required String query,
    required List<LocalAiIntentCandidate> candidates,
    required String traceId,
  }) async {
    intentQueries.add(query);
    return const LocalAiIntentResolution(action: LocalAiIntentAction.clarify);
  }

  Future<LocalAiReasoningPendingReply> _sendStructuredReply(
    String text, {
    required int conversationId,
    required String requestId,
    required String context,
    required String reasoningContext,
    String? traceId,
  }) async {
    final separator = reasoningContext.indexOf('\n');
    if (separator < 0) {
      throw StateError('测试结构化请求缺少元数据 JSON');
    }
    final envelope = jsonDecode(
      reasoningContext.substring(separator + 1),
    ) as Map<String, dynamic>;
    final mode = envelope['mode'] as String;
    final rankedEvidence = (envelope['rankedEvidence'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    final references = rankedEvidence
        .map((item) => item['evidenceId'] as String)
        .toList(growable: false);
    final canAnswerWithoutEvidence = const {
      'automatic',
      'consultation',
      'metaphysics',
    }.contains(mode);
    final isAnswer = references.isNotEmpty || canAnswerWithoutEvidence;
    final reply = jsonEncode({
      'schemaVersion': 1,
      'requestId': requestId,
      'responseKind': isAnswer ? 'ANSWER' : 'INSUFFICIENT_EVIDENCE',
      'status': isAnswer ? 'COMPLETED' : 'INSUFFICIENT_EVIDENCE',
      'segments': [
        isAnswer ? '已收到：$text' : '本轮没有足够资料支持确定回答。',
      ],
      'referencedEvidenceIds': references,
      'unknowns': <String>[],
      'conflicts': <String>[],
      'omittedEvidenceIds': <String>[],
    });
    modelCalls++;
    sentTexts.add(text);
    sentContexts.add(context);
    sentEnvelopes.add(envelope);
    _pendingReplies[requestId] = reply;
    return LocalAiReasoningPendingReply(
      requestId: requestId,
      reply: reply,
      backend: 'cpu',
      traceId: traceId,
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
  }) => _sendStructuredReply(
    text,
    conversationId: conversationId,
    requestId: requestId,
    context: context,
    reasoningContext: reasoningContext,
    traceId: traceId,
  );

  @override
  Future<void> finalizeReasoningTurn({
    required int conversationId,
    required String requestId,
    required String validatedAnswer,
  }) async {
    if (_pendingReplies.remove(requestId) == null) {
      throw StateError('测试服务没有对应的待提交推理轮次');
    }
  }

  @override
  Future<void> rejectReasoningTurn({
    required int conversationId,
    required String requestId,
  }) async {
    if (_pendingReplies.remove(requestId) == null) {
      throw StateError('测试服务没有对应的待拒绝推理轮次');
    }
  }

  @override
  Future<void> restoreConversation({
    required int conversationId,
    required LocalAiTranscriptRestoreResult restore,
    required List<String> userMessages,
    required bool userMessagesTruncated,
  }) async {
    restoredTranscript = restore.transcript;
    restoredUserMessages = List<String>.from(userMessages);
  }
}

void main() {
  setUp(() {
    // Tool handoff fixtures exercise the Native Local Assistant path.
    LocalAiInterviewScreen.testDefaultCloudTextSelection = false;
  });

  tearDown(() {
    LocalAiInterviewScreen.testDefaultCloudTextSelection = null;
  });

  testWidgets('旧页面字符串只显示为 UNKNOWN，不作为业务来源或模型上下文', (tester) async {
    final service = _RecordingAssistantService();
    final store = _NoopAssistantConversationStore();
    String? openedToolId;
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: store,
          imagePicker: _NoLostImagePicker(),
          testToolRouteBuilder: (tool, _) {
            openedToolId = tool.id;
            return Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(context).pop('旧页面未结构化文本：未校验计算结果'),
                  child: const Text('返回旧页面文本'),
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('切换助手角色'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('工具助手').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('调用 App 工具'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('诊断历史趋势').last);
    await tester.pumpAndSettle();
    expect(openedToolId, 'diagnosis_history');
    expect(find.text('返回旧页面文本'), findsOneWidget);
    await tester.tap(find.text('返回旧页面文本'));
    await tester.pumpAndSettle();

    final resultText = _assistantMarkdownContaining(
      const ['旧页面未结构化文本', '仅保留查看，不交给 AI 解读'],
    );
    expect(resultText, findsOneWidget);
    expect(
      _assistantMarkdownContaining(const ['执行状态：UNKNOWN']),
      findsNothing,
    );
    expect(
      _assistantMarkdownContaining(const ['来源标识：MISSING']),
      findsNothing,
    );
    expect(
      _assistantMarkdownContaining(const ['执行参数：MISSING']),
      findsNothing,
    );
    expect(find.text('AI总结解读'), findsNothing);
    expect(service.modelCalls, 0);
    expect(service.restoredTranscript, isNot(contains('旧页面未结构化文本')));
    expect(service.restoredTranscript, isNot(contains('local-page-tool:')));

    final storedResult = store.savedMessages.firstWhere(
      (message) =>
          message['role'] == 'assistant' &&
          (message['content'] as String).contains('旧页面未结构化文本'),
    );
    final metadata = AssistantMessageMetadata.decode(
      storedResult['metadata'] as String,
    );
    expect(metadata.toolId, 'diagnosis_history');
    expect(metadata.toolStatus, 'UNKNOWN');
    expect(metadata.sourceIds, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('五运六气工具可把实际推算结果返回统一助手', (tester) async {
    Object? returned;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                returned = await Navigator.push<Object?>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const YunQiScreen(returnResultOnComplete: true),
                  ),
                );
              },
              child: const Text('打开五运六气'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开五运六气'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('将本次推算结果带回助手对话'),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('将本次推算结果带回助手对话'), findsOneWidget);

    await tester.tap(find.text('将本次推算结果带回助手对话'));
    await tester.pumpAndSettle();

    expect(returned, isA<AssistantToolResult>());
    final result = returned! as AssistantToolResult;
    expect(result.toolId, 'yunqi');
    expect(result.title, '五运六气推算');
    expect(result.values['推算日期'], isNotEmpty);
    expect(result.values['岁运'], isNotEmpty);
    expect(result.values['司天'], isNotEmpty);
    expect(result.values['在泉'], isNotEmpty);
    expect(result.disclaimer, contains('仅供理论学习'));
    expect(result.toConversationText().split('\n').length, greaterThan(2));
    expect(result.toConversationText(), isNot(contains(r'\n')));
    expect(tester.takeException(), isNull);
  });

  test('r23 五运六气结构化快照 displaySummary 不含执行状态、参数或来源 dump', () {
    final snapshot = YunQiToolExecutor.createStructuredSnapshot(
      DateTime(2026, 11, 18),
    );
    final displaySummary = snapshot['displaySummary']! as String;
    expect(displaySummary, contains('推算日期：2026-11-18'));
    expect(displaySummary, contains('司天：'));
    for (final internal in const [
      '工具：',
      '执行状态',
      'SUCCEEDED',
      '执行参数',
      '来源标识',
      'local-engine:yunqi',
      'ruleVersion',
      'snapshotId',
    ]) {
      expect(displaySummary, isNot(contains(internal)), reason: internal);
    }
  });


  testWidgets('五运六气结果回到统一时间线并同步进本地模型上下文', (tester) async {
    final service = _RecordingAssistantService();
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: _NoopAssistantConversationStore(),
          imagePicker: _NoLostImagePicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '打开五运六气推算页面');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();
    // Explicit open requests dispatch directly: no intermediate explanation or
    // second confirmation button.
    expect(find.text('打开五运六气推算'), findsNothing);
    expect(find.byType(YunQiScreen), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('将本次推算结果带回助手对话'),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('将本次推算结果带回助手对话'));
    await tester.pumpAndSettle();

    final returnedToolResult = _assistantMarkdownContaining(
      const ['司天：', '在泉：'],
    );
    expect(returnedToolResult, findsOneWidget);
    final resultEnvelope = service.sentEnvelopes.single;
    final executionResults = (resultEnvelope['executionResults'] as List)
        .cast<Map<String, dynamic>>();
    expect(executionResults, hasLength(1));
    expect(executionResults.single['status'], 'SUCCEEDED');
    expect(executionResults.single['capabilityId'], 'yunqi');
    final resultValues =
        executionResults.single['resultValues'] as Map<String, dynamic>;
    expect(resultValues['司天'], isNotEmpty);
    expect(resultValues['在泉'], isNotEmpty);
    expect(service.restoredUserMessages, contains('打开五运六气推算页面'));
    // The result is carried once as executionResults, never duplicated as a
    // replayable hidden assistant message.
    expect(service.restoredTranscript, isNot(contains('司天：')));
    expect(service.restoredTranscript, isNot(contains('在泉：')));
    expect(service.restoredUserMessages, isNot(contains('司天：')));
    expect(tester.takeException(), isNull);
  });

  testWidgets('统一助手对用户指定日期直接执行五运六气并持久化已校验参数', (tester) async {
    final service = _RecordingAssistantService();
    final store = _NoopAssistantConversationStore();
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: store,
          imagePicker: _NoLostImagePicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField),
      '帮我推算五运六气，日期 2026-11-06',
    );
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(find.text('打开五运六气推算'), findsNothing);
    final resultMessage = store.savedMessages.where((message) =>
        message['role'] == 'assistant' &&
        (message['content'] as String).contains('推算日期：2026-11-06'));
    expect(resultMessage, hasLength(1));
    expect(resultMessage.single['content'], contains('岁运：'));
    expect(resultMessage.single['content'], isNot(contains('工具：')));
    expect(resultMessage.single['content'], isNot(contains('执行状态：')));
    expect(resultMessage.single['content'], isNot(contains('来源标识：')));

    final metadata = AssistantMessageMetadata.decode(
      resultMessage.single['metadata'] as String,
    );
    expect(metadata.toolId, 'yunqi');
    expect(metadata.toolStatus, 'SUCCEEDED');
    expect(metadata.toolArguments, const {'date': '2026-11-06'});
    expect(metadata.sourceIds, const ['local-engine:yunqi']);
    expect(metadata.replayable, isFalse);
    expect(service.modelCalls, 1);
    final followup = service.sentEnvelopes.single;
    final executionResults =
        (followup['executionResults'] as List).cast<Map<String, dynamic>>();
    expect(executionResults, hasLength(1));
    expect(executionResults.single['capabilityId'], 'yunqi');
    expect(executionResults.single['status'], 'SUCCEEDED');
    expect(
      (executionResults.single['actualArguments'] as Map)['date'],
      '2026-11-06',
    );
    final resultValues =
        executionResults.single['resultValues'] as Map<String, dynamic>;
    expect(resultValues['岁运'], isNotEmpty);
    expect(resultValues['推算日期'], '2026-11-06');
    expect(service.restoredTranscript, isNot(contains('岁运：')));
    expect(
      store.savedMessages.where((message) =>
          message['role'] == 'user' &&
          (message['content'] as String).contains('总结并解释')),
      isEmpty,
    );
    expect(
      store.savedMessages.any((message) =>
          message['role'] == 'assistant' &&
          (message['content'] as String).contains('已收到：')),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('从普通工具入口打开时不显示助手专用返回操作', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: YunQiScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.text('将本次推算结果带回助手对话'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('易经起卦结果可以返回统一助手', (tester) async {
    final cast = YiJingEngine.castByNumbers(3, 7);
    Object? returnedResult;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                returnedResult = await Navigator.push<Object?>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => YiJingResultScreen(
                      cast: cast,
                      executionArguments: const {
                        'method': 'number',
                        'first': '3',
                        'second': '7',
                      },
                      returnResultOnComplete: true,
                    ),
                  ),
                );
              },
              child: const Text('打开易经结果'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开易经结果'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('返回 AI 助手'), findsOneWidget);

    await tester.tap(find.byTooltip('返回 AI 助手'));
    await tester.pumpAndSettle();

    expect(returnedResult, isA<AssistantToolResult>());
    final result = returnedResult! as AssistantToolResult;
    expect(result.toolId, 'yijing');
    expect(result.status, AssistantToolExecutionStatus.succeeded);
    expect(result.values['本卦'], contains(cast.primary.name));
    expect(result.values['起卦方式'], isNotEmpty);
    expect(result.arguments, const {
      'method': 'number',
      'first': '3',
      'second': '7',
    });
    expect(result.sourceIds, contains('local-engine:yijing'));
  });


  testWidgets('易经结果页返回时会继续退出工具页并回到统一助手', (tester) async {
    Object? returnedResult;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                returnedResult = await Navigator.push<Object?>(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        const YiJingScreen(returnResultOnComplete: true),
                  ),
                );
              },
              child: const Text('打开易经工具'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开易经工具'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '起卦').first);
    await tester.pumpAndSettle();

    expect(find.byTooltip('返回 AI 助手'), findsOneWidget);
    await tester.tap(find.byTooltip('返回 AI 助手'));
    await tester.pumpAndSettle();

    expect(returnedResult, isA<AssistantToolResult>());
    expect(
      (returnedResult! as AssistantToolResult).values['本卦'],
      isNotEmpty,
    );
    expect(tester.takeException(), isNull);
  });



  testWidgets('退出统一助手工具页回传 CANCELLED，不与 NO_RESULT 混淆', (tester) async {
    final service = _RecordingAssistantService();
    final store = _NoopAssistantConversationStore();
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: store,
          imagePicker: _NoLostImagePicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '打开五运六气推算页面');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();
    expect(find.byType(YunQiScreen), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    final cancelledResult = _assistantMarkdownContaining(
      const ['用户退出工具页面，未提交执行结果。'],
    );
    expect(cancelledResult, findsOneWidget);
    expect(find.text('AI总结解读'), findsNothing);
    expect(service.modelCalls, 0);
    // Cancellation remains visible and persisted, but an unexecuted tool
    // outcome must not be replayed to the model as a business fact.
    expect(service.restoredTranscript, isNot(contains('执行状态：CANCELLED')));
    expect(service.restoredTranscript, isNot(contains('执行状态：NO_RESULT')));
    final savedCancellation = store.savedMessages.singleWhere(
      (message) =>
          message['role'] == 'assistant' &&
          (message['content'] as String).contains('用户退出工具页面'),
    );
    final metadata = AssistantMessageMetadata.decode(
      savedCancellation['metadata'] as String,
    );
    expect(metadata.toolStatus, 'CANCELLED');
    expect(metadata.sourceIds, isEmpty);
    expect(metadata.replayable, isFalse);
    expect(tester.takeException(), isNull);
  });


  testWidgets('每日黄历在统一助手中本地执行并保存日期、结果和来源', (tester) async {
    final service = _RecordingAssistantService();
    final store = _NoopAssistantConversationStore();
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: store,
          imagePicker: _NoLostImagePicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '帮我查询今日黄历');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(service.modelCalls, 1);
    expect(find.text('AI总结解读'), findsNothing);
    final resultMessages = store.savedMessages.where((message) =>
        message['role'] == 'assistant' &&
        (message['content'] as String).contains('公历：'));
    expect(resultMessages, hasLength(1));
    expect(
      store.savedMessages.any((message) =>
          message['role'] == 'assistant' &&
          (message['content'] as String).contains('已收到：')),
      isTrue,
      reason: '已校验的黄历结果应由助手自动归纳',
    );

    final content = resultMessages.single['content'] as String;
    final metadata = AssistantMessageMetadata.decode(
      resultMessages.single['metadata'] as String,
    );
    final now = DateTime.now();
    final expectedDate =
        '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    expect(content, contains('公历：$expectedDate'));
    expect(content, isNot(contains('工具：')));
    expect(content, isNot(contains('执行状态：')));
    expect(content, isNot(contains('来源标识：')));
    expect(content, isNot(contains('执行参数：')));
    expect(find.textContaining('工具：每日黄历'), findsNothing);
    final almanacExecution = (service.sentEnvelopes.single['executionResults']
            as List)
        .cast<Map<String, dynamic>>()
        .single;
    expect(almanacExecution['capabilityId'], 'almanac');
    expect(almanacExecution['status'], 'SUCCEEDED');
    expect(
      (almanacExecution['resultValues'] as Map)['公历'],
      expectedDate,
    );
    expect(
      almanacExecution['safetyMessage'],
      contains('传统民俗文化参考'),
      reason: '安全边界随执行结果交给模型，不重复写入用户可见结果',
    );
    expect(metadata.toolId, 'almanac');
    expect(metadata.toolStatus, 'SUCCEEDED');
    expect(metadata.toolArguments, {'date': expectedDate});
    expect(metadata.sourceIds, const ['local-engine:almanac']);
    expect(tester.takeException(), isNull);
  });


  testWidgets('玉匣灵兆在助手对话中按 App 本机时辰查询并只解释民俗资料',
      (tester) async {
    final service = _RecordingAssistantService();
    final store = _NoopAssistantConversationStore();
    final fixedTime = DateTime(2026, 11, 16, 0, 30);
    var pageOpened = false;
    Map<String, String>? executedArguments;
    AssistantToolResult? executedResult;

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: store,
          imagePicker: _NoLostImagePicker(),
          testToolRouteBuilder: (tool, _) {
            if (tool.id == 'yuxiaji_omen') pageOpened = true;
            return const SizedBox.shrink();
          },
          testHeadlessToolExecutor: (arguments) {
            executedArguments = Map<String, String>.from(arguments);
            executedResult = YuxiajiOmenToolExecutor.execute(
              arguments,
              clock: () => fixedTime,
            );
            return executedResult!;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('切换助手角色'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('玄学大师').last);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '查询玉匣灵兆');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(pageOpened, isFalse, reason: '常规当前时辰查询应留在助手对话中');
    expect(executedArguments, isEmpty);
    expect(executedResult?.status, AssistantToolExecutionStatus.succeeded);
    expect(executedResult?.validateFor('yuxiaji_omen'), isEmpty);
    expect(executedResult?.sourceIds, ['local-data:yuxiaji-omen']);
    expect(executedResult?.values['当前时辰'], '子时 23:00–00:59');
    expect(service.modelCalls, 1);
    expect(
      service.sentTexts.any((text) => text.contains('不是医学诊断')),
      isTrue,
      reason: '民俗结果的解释提示必须显式排除医学诊断',
    );
    final savedResult = store.savedMessages.singleWhere(
      (message) =>
          message['role'] == 'assistant' &&
          (message['content'] as String).contains('当前时辰：子时 23:00–00:59'),
    );
    expect(savedResult['content'], contains('当前时辰：子时 23:00–00:59'));
    expect(savedResult['content'], isNot(contains('工具：')));
    expect(savedResult['content'], isNot(contains('执行状态：')));
    expect(savedResult['content'], isNot(contains('来源标识：')));
    final yuxiajiExecution = (service.sentEnvelopes.single['executionResults']
            as List)
        .cast<Map<String, dynamic>>()
        .single;
    expect(yuxiajiExecution['capabilityId'], 'yuxiaji_omen');
    expect(
      (yuxiajiExecution['resultValues'] as Map)['当前时辰'],
      '子时 23:00–00:59',
    );
    expect(yuxiajiExecution['safetyMessage'], contains('不是医学诊断'));
    final metadata = AssistantMessageMetadata.decode(
      savedResult['metadata'] as String,
    );
    expect(metadata.toolId, 'yuxiaji_omen');
    expect(metadata.toolStatus, 'SUCCEEDED');
    expect(metadata.toolArguments, isEmpty);
    expect(metadata.sourceIds, ['local-data:yuxiaji-omen']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('玉匣灵兆的方向与灯花占法保留原页面，不猜测用户观察输入',
      (tester) async {
    final service = _RecordingAssistantService();
    final store = _NoopAssistantConversationStore();
    var pageOpened = false;
    var executorCalled = false;

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: store,
          imagePicker: _NoLostImagePicker(),
          testToolRouteBuilder: (tool, _) {
            if (tool.id == 'yuxiaji_omen') pageOpened = true;
            return const SizedBox.shrink();
          },
          testHeadlessToolExecutor: (arguments) {
            executorCalled = true;
            return YuxiajiOmenToolExecutor.execute(arguments);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('切换助手角色'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('玄学大师').last);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '查询鸦鸣鹊噪方向');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(executorCalled, isFalse,
        reason: '方向占需要用户观察到的来向，不应由本机时间查询代替');
    expect(pageOpened, isTrue, reason: '明确要求打开工具页面时应直接打开，不再要求二次点击');
    expect(find.text('打开玉匣灵兆'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('八字助手在当前对话后台调用本地引擎并把完整结果交给 AI 解读',
      (tester) async {
    final service = _RecordingAssistantService();
    final store = _NoopAssistantConversationStore();
    const expectedArguments = <String, String>{
      'birth_date': '1995-08-16',
      'birth_time': '12:00',
      'gender': 'male',
      'birthplace': '上海市',
    };
    // Run the resource-backed deterministic engine before mounting the widget.
    // This keeps the engine's rootBundle IO out of the widget's fake-async zone.
    String? enginePreparationError;
    final preparedResult = await tester.runAsync(() async {
      try {
        return await BaziToolExecutor.execute(expectedArguments);
      } catch (error, stackTrace) {
        enginePreparationError = '$error\\n$stackTrace';
        rethrow;
      }
    });
    expect(
      preparedResult?.status,
      AssistantToolExecutionStatus.succeeded,
      reason: '本地八字引擎准备真实结果失败：$enginePreparationError',
    );
    var pageOpened = false;
    Map<String, String>? executedArguments;
    AssistantToolResult? executedResult;
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: store,
          imagePicker: _NoLostImagePicker(),
          testToolRouteBuilder: (tool, _) {
            pageOpened = true;
            return const SizedBox.shrink();
          },
          testHeadlessToolExecutor: (arguments) {
            executedArguments = Map<String, String>.from(arguments);
            executedResult = preparedResult;
            return preparedResult!;
          },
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
      '帮我排八字；出生日期：1995-08-16；出生时间：12:00；性别：男；出生地：上海市',
    );
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(pageOpened, isFalse);
    expect(find.text('打开八字排盘'), findsNothing);
    expect(
      executedArguments,
      expectedArguments,
      reason: '后台执行必须收到从用户原话提取并校验的完整出生参数',
    );
    expect(
      executedResult?.status,
      AssistantToolExecutionStatus.succeeded,
      reason: '助手必须把独立执行并验证过的真实本地排盘结果交给会话；失败原因：${executedResult?.values['未执行原因']}',
    );
    expect(executedResult?.validateFor('bazi'), isEmpty);
    expect(
      executedResult?.validateArgumentsMatch(executedArguments!),
      isEmpty,
    );
    expect(find.text('AI总结解读'), findsNothing);
    expect(service.modelCalls, 1);
    final baziExecution = (service.sentEnvelopes.single['executionResults']
            as List)
        .cast<Map<String, dynamic>>()
        .single;
    expect(baziExecution['capabilityId'], 'bazi');
    expect(baziExecution['status'], 'SUCCEEDED');
    expect(baziExecution['actualArguments'], expectedArguments);
    final baziValues = (baziExecution['resultValues'] as Map)
        .values
        .join('\n');
    expect(baziValues, contains('【八字排盘完整结果】'));
    expect(baziValues, contains('出生时间：1995-08-16 12:00'));
    expect(baziValues, contains('日主强弱：'));
    expect(baziValues, contains('格局说明：'));
    expect(baziValues, contains('五行分布状态：'));
    expect(baziValues, contains('用神：'));
    expect(baziValues, contains('忌神：'));
    expect(baziValues, contains('【大运】'));
    // The result reaches the model once through executionResults; it is not
    // duplicated into the replayable transcript.
    expect(service.restoredTranscript, isNot(contains('【八字排盘完整结果】')));
    expect(service.restoredTranscript, isNot(contains('日主强弱：')));
    expect(
      service.sentTexts.any((text) => text.contains('总结并解释刚才由 App 本地引擎返回的八字排盘结果')),
      isTrue,
    );
    final savedBaziResult = store.savedMessages.singleWhere(
      (message) =>
          message['role'] == 'assistant' &&
          (message['content'] as String).contains('日主强弱：'),
    );
    expect(savedBaziResult['content'], isNot(contains('工具：')));
    expect(savedBaziResult['content'], isNot(contains('执行状态：')));
    expect(savedBaziResult['content'], isNot(contains('来源标识：')));
    expect(
      AssistantMessageMetadata.decode(
        savedBaziResult['metadata'] as String,
      ).replayable,
      isFalse,
    );
    expect(
      store.savedMessages.where((message) =>
          message['role'] == 'user' &&
          (message['content'] as String).contains(
              '总结并解释刚才由 App 本地引擎返回的八字排盘结果')),
      isEmpty,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('紫微助手在对话中调用本地引擎并把完整十二宫结果交给 AI 解读',
      (tester) async {
    final service = _RecordingAssistantService();
    final store = _NoopAssistantConversationStore();
    const expectedArguments = <String, String>{
      'birth_date': '1990-06-15',
      'birth_time': '10:00',
      'gender': 'male',
      'birthplace': '上海市',
    };
    String? enginePreparationError;
    final preparedResult = await tester.runAsync(() async {
      try {
        return await ZiweiToolExecutor.execute(expectedArguments);
      } catch (error, stackTrace) {
        enginePreparationError = '$error\\n$stackTrace';
        rethrow;
      }
    });
    expect(
      preparedResult?.status,
      AssistantToolExecutionStatus.succeeded,
      reason: '本地紫微引擎准备真实结果失败：$enginePreparationError',
    );
    var pageOpened = false;
    Map<String, String>? executedArguments;
    AssistantToolResult? executedResult;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          colorScheme: AppColors.colorSchemeFor(Brightness.light),
          useMaterial3: true,
          extensions: [AppColors.light],
        ),
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: store,
          imagePicker: _NoLostImagePicker(),
          testToolRouteBuilder: (tool, _) {
            if (tool.id == 'ziwei') pageOpened = true;
            return const SizedBox.shrink();
          },
          testHeadlessToolExecutor: (arguments) {
            executedArguments = Map<String, String>.from(arguments);
            executedResult = preparedResult;
            return preparedResult!;
          },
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
      '帮我排紫微斗数；出生日期：1990-06-15；出生时间：10:00；性别：男；出生地：上海市',
    );
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(pageOpened, isFalse);
    expect(find.text('打开紫微斗数排盘'), findsNothing);
    expect(executedArguments, expectedArguments);
    expect(
      executedResult?.status,
      AssistantToolExecutionStatus.succeeded,
      reason: '必须只把本地紫微引擎的有效结果交给助手；失败原因：${executedResult?.values['未执行原因']}',
    );
    expect(executedResult?.validateFor('ziwei'), isEmpty);
    expect(
      executedResult?.validateArgumentsMatch(executedArguments!),
      isEmpty,
    );
    expect(service.modelCalls, 1);
    final ziweiExecution = (service.sentEnvelopes.single['executionResults']
            as List)
        .cast<Map<String, dynamic>>()
        .single;
    expect(ziweiExecution['capabilityId'], 'ziwei');
    expect(ziweiExecution['status'], 'SUCCEEDED');
    expect(ziweiExecution['actualArguments'], expectedArguments);
    final ziweiValues = (ziweiExecution['resultValues'] as Map)
        .values
        .join('\n');
    expect(ziweiValues, contains('【紫微斗数排盘完整结果】'));
    expect(ziweiValues, contains('【十二宫星曜】'));
    expect(ziweiValues, contains('整体运势：'));
    expect(ziweiValues, contains('大限解读：'));
    expect(ziweiValues, contains('生年四化：'));
    expect(ziweiValues, contains('出生时间：1990-06-15 10:00'));
    expect(service.restoredTranscript, isNot(contains('【紫微斗数排盘完整结果】')));
    expect(service.restoredTranscript, isNot(contains('整体运势：')));
    expect(
      service.sentTexts.single,
      contains('直接解释实际输入、关键输出、字段含义'),
    );
    final resultMessage = store.savedMessages.firstWhere(
      (message) =>
          message['role'] == 'assistant' &&
          (message['content'] as String).contains('【紫微斗数排盘完整结果】'),
    );
    expect(resultMessage['content'], isNot(contains('工具：')));
    expect(resultMessage['content'], isNot(contains('执行状态：')));
    expect(resultMessage['content'], isNot(contains('来源标识：')));
    final metadata = AssistantMessageMetadata.decode(
      resultMessage['metadata'] as String,
    );
    expect(metadata.toolId, 'ziwei');
    expect(metadata.toolStatus, 'SUCCEEDED');
    expect(metadata.toolArguments, expectedArguments);
    expect(metadata.sourceIds, const [
      'local-engine:ziwei',
      'local-data:city-locations',
    ]);
    expect(
      metadata.sourceIds,
      isNot(contains('local-page-tool:ziwei')),
    );
    expect(
      store.savedMessages.where((message) =>
          message['role'] == 'user' &&
          (message['content'] as String).contains('总结并解释刚才由 App 本地引擎返回')),
      isEmpty,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('三山国王抽签在当前助手对话调用本地签谱；打开签谱仍进入浏览页面', (tester) async {
    final service = _RecordingAssistantService();
    final store = _NoopAssistantConversationStore();
    final expectedSign = kSanShanLingqian.first;
    final expectedResult = SanshanLingqianToolExecutor.resultForSign(expectedSign);
    var pageOpened = false;
    Map<String, String>? executedArguments;

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: store,
          imagePicker: _NoLostImagePicker(),
          testToolRouteBuilder: (tool, _) {
            if (tool.id == 'sanshan_lingqian') {
              pageOpened = true;
              return const SanshanLingqianScreen(returnResultOnComplete: true);
            }
            return const SizedBox.shrink();
          },
          testHeadlessToolExecutor: (arguments) {
            executedArguments = Map<String, String>.unmodifiable(arguments);
            return expectedResult;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '帮我抽签三山国王灵签');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(pageOpened, isFalse, reason: '抽签应在当前对话调用 App 本地签谱，不跳转页面');
    expect(executedArguments, isEmpty);
    expect(service.modelCalls, 1);
    final sanshanExecution = (service.sentEnvelopes.single['executionResults']
            as List)
        .cast<Map<String, dynamic>>()
        .single;
    expect(sanshanExecution['capabilityId'], 'sanshan_lingqian');
    expect(sanshanExecution['status'], 'SUCCEEDED');
    final sanshanValues =
        sanshanExecution['resultValues'] as Map<String, dynamic>;
    expect(sanshanValues['签号'], '1');
    expect(sanshanValues['签题'], expectedSign.title);
    expect(sanshanValues['签诗'], expectedSign.verse);
    expect(sanshanValues['签级'], expectedSign.luck.label);
    expect(sanshanExecution['safetyMessage'], contains('不是现实吉凶保证'));
    expect(service.restoredTranscript, isNot(contains(expectedSign.verse)));
    expect(service.sentTexts.single, contains('不是科学预测'));
    expect(service.sentTexts.single, contains('不鼓励用户据此作重大决定'));

    final resultMessage = store.savedMessages.firstWhere(
      (message) =>
          message['role'] == 'assistant' &&
          (message['content'] as String).contains(expectedSign.verse),
    );
    expect(resultMessage['content'], isNot(contains('工具：')));
    expect(resultMessage['content'], isNot(contains('执行状态：')));
    expect(resultMessage['content'], isNot(contains('来源标识：')));
    final metadata = AssistantMessageMetadata.decode(
      resultMessage['metadata'] as String,
    );
    expect(metadata.toolId, 'sanshan_lingqian');
    expect(metadata.toolStatus, 'SUCCEEDED');
    expect(metadata.sourceIds, const ['local-data:sanshan-lingqian:1']);
    expect(metadata.toolArguments, isEmpty);

    await tester.enterText(find.byType(TextField).first, '打开三山国王灵签');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();
    expect(pageOpened, isTrue, reason: '仅查阅签谱时仍保留原页面浏览路径');
    expect(find.text('打开三山国王灵签'), findsNothing);
    expect(find.text('签谱'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('已保存命盘在聊天中先选记录再选排盘类型，并由 App 执行后交给 AI 解读', (tester) async {
    final service = _RecordingAssistantService();
    final store = _NoopAssistantConversationStore();
    final charts = [
      SavedChart(
        id: 41,
        name: '命盘 1990-01-02 男',
        isMale: true,
        solarIso: DateTime(1990, 1, 2, 8, 30).toIso8601String(),
        lng: 121.47,
        lat: 31.23,
        cityName: '上海市',
        createdAt: 200,
      ),
      SavedChart(
        id: 42,
        name: '命盘 1988-06-07 女',
        isMale: false,
        solarIso: DateTime(1988, 6, 7, 12, 0).toIso8601String(),
        createdAt: 100,
      ),
    ];
    Map<String, String>? executedArguments;
    var pageOpened = false;

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: store,
          imagePicker: _NoLostImagePicker(),
          testSavedChartsLoader: () async => charts,
          testToolRouteBuilder: (tool, _) {
            if (tool.id == 'saved_charts') {
              pageOpened = true;
              return const SizedBox.shrink();
            }
            return const SizedBox.shrink();
          },
          testHeadlessToolExecutor: (arguments) {
            executedArguments = Map<String, String>.unmodifiable(arguments);
            return AssistantToolResult(
              toolId: 'saved_charts',
              title: '我的命盘库',
              values: const {
                '保存记录 ID': '42',
                '保存记录名称': '个人命盘 B',
                '排盘类型': '八字',
                '出生时间': '1988-06-07T12:00:00.000',
                '出生地点': '保存记录未存地点坐标；App 原引擎按默认东经120°、北纬30°计算',
                '完整排盘结果': '【八字排盘完整结果】\n四柱：戊辰、戊午、甲寅、庚午',
              },
              sourceIds: const [
                'local-data:saved-chart:42',
                'local-engine:bazi',
              ],
              arguments: Map<String, String>.unmodifiable(arguments),
              disclaimer: '本次使用 App 原有确定性八字引擎重新计算；传统命理不是科学预测。',
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '查看我的命盘库');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(pageOpened, isFalse, reason: '命盘库请求应留在当前助手对话');
    expect(executedArguments, isNull, reason: '尚未选择记录和类型，不得执行重算');
    expect(service.modelCalls, 0, reason: '参数澄清不需要调用模型');
    expect(find.textContaining('ID 41'), findsOneWidget);
    expect(find.textContaining('ID 42'), findsOneWidget);
    expect(find.textContaining('1990-01-02'), findsNothing,
        reason: '保存命盘默认名称含出生日期，选择前不得进入对话');
    expect(find.textContaining('1988-06-07'), findsNothing,
        reason: '未选择的第二条记录出生日期不得进入对话');
    expect(find.textContaining('命盘 1990-01-02 男'), findsNothing);

    final waitingForRecord = store.savedMessages.lastWhere(
      (message) =>
          message['role'] == 'assistant' &&
          (message['content'] as String).contains('请回复列表中的记录 ID'),
    );
    var waitingMetadata = AssistantMessageMetadata.decode(
      waitingForRecord['metadata'] as String,
    );
    expect(waitingMetadata.toolId, 'saved_charts');
    expect(waitingMetadata.toolStatus, 'AWAITING_PARAMETERS');
    expect(waitingMetadata.toolArguments, isEmpty);

    await tester.enterText(find.byType(TextField).first, 'ID 42');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(executedArguments, isNull, reason: '仍未选择八字或紫微');
    expect(service.modelCalls, 0);
    expect(store.savedMessages.last['content'] as String, contains('请明确选择排盘类型'));
    waitingMetadata = AssistantMessageMetadata.decode(
      store.savedMessages.last['metadata'] as String,
    );
    expect(waitingMetadata.toolStatus, 'AWAITING_PARAMETERS');
    expect(waitingMetadata.toolArguments, const {'saved_chart_id': '42'});

    await tester.enterText(find.byType(TextField).first, '八字');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(pageOpened, isFalse);
    expect(executedArguments, const {
      'saved_chart_id': '42',
      'chart_type': 'bazi',
    });
    expect(service.modelCalls, 1, reason: '只有 App 返回真实排盘结果后才调用 E4B 解读');
    final savedChartExecution = (service.sentEnvelopes.single['executionResults']
            as List)
        .cast<Map<String, dynamic>>()
        .single;
    expect(savedChartExecution['capabilityId'], 'saved_charts');
    expect(savedChartExecution['status'], 'SUCCEEDED');
    expect(savedChartExecution['actualArguments'], const {
      'saved_chart_id': '42',
      'chart_type': 'bazi',
    });
    final savedChartValues = savedChartExecution['resultValues'] as Map;
    expect(
      (savedChartValues['完整排盘结果'] as String),
      contains('四柱：戊辰、戊午、甲寅、庚午'),
    );
    expect(service.restoredTranscript, isNot(contains('四柱：戊辰、戊午、甲寅、庚午')));
    expect(service.restoredTranscript, isNot(contains('local-data:saved-chart:42')));
    expect(service.sentTexts.single, contains('不是科学预测'));
    expect(service.sentTexts.single, contains('不得描述为用户实际出生地'));

    final resultMessage = store.savedMessages.firstWhere(
      (message) =>
          message['role'] == 'assistant' &&
          (message['content'] as String).contains('四柱：戊辰、戊午、甲寅、庚午'),
    );
    expect(resultMessage['content'], isNot(contains('工具：')));
    expect(resultMessage['content'], isNot(contains('执行状态：')));
    expect(resultMessage['content'], isNot(contains('来源标识：')));
    final metadata = AssistantMessageMetadata.decode(
      resultMessage['metadata'] as String,
    );
    expect(metadata.toolId, 'saved_charts');
    expect(metadata.toolStatus, 'SUCCEEDED');
    expect(metadata.toolArguments, const {
      'saved_chart_id': '42',
      'chart_type': 'bazi',
    });
    expect(metadata.sourceIds, const [
      'local-data:saved-chart:42',
      'local-engine:bazi',
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('已保存命盘未执行时可以在聊天中取消', (tester) async {
    final service = _RecordingAssistantService();
    final store = _NoopAssistantConversationStore();
    final charts = [
      SavedChart(
        id: 7,
        name: '待选命盘',
        isMale: true,
        solarIso: DateTime(1990, 1, 2, 8, 30).toIso8601String(),
        createdAt: 1,
      ),
    ];
    var executorCalled = false;

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: store,
          imagePicker: _NoLostImagePicker(),
          testSavedChartsLoader: () async => charts,
          testHeadlessToolExecutor: (arguments) {
            executorCalled = true;
            throw StateError('取消后不应执行');
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '查看我的命盘库');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();
    expect(executorCalled, isFalse);

    await tester.enterText(find.byType(TextField).first, '取消命盘查询');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(executorCalled, isFalse);
    expect(service.modelCalls, 0);
    expect(store.savedMessages.last['content'] as String, contains('已取消本次命盘查询'));
    final metadata = AssistantMessageMetadata.decode(
      store.savedMessages.last['metadata'] as String,
    );
    expect(metadata.toolId, 'saved_charts');
    expect(metadata.toolStatus, 'CANCELLED');
    expect(tester.takeException(), isNull);
  });

  testWidgets('明确打开工具时直接进入 Page Tool，不调用模型也不追问参数', (tester) async {
    final service = _RecordingAssistantService();
    final store = _NoopAssistantConversationStore();
    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: store,
          imagePicker: _NoLostImagePicker(),
          testToolRouteBuilder: (tool, arguments) {
            opened.add(tool.id);
            return Scaffold(body: Text('PAGE:${tool.id}'));
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> sendAndOpen(String text, String toolId) async {
      await tester.enterText(find.byType(TextField).first, text);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
      expect(opened.last, toolId, reason: text);
      expect(find.text('PAGE:$toolId'), findsOneWidget);
      expect(find.textContaining('目前还缺少'), findsNothing, reason: text);
      expect(service.modelCalls, 0, reason: '$text 不得先调用模型解释');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    await sendAndOpen('打开经方剂量换算器', 'dosage');
    await sendAndOpen('打开换算器', 'dosage');
    await sendAndOpen('打开八字排盘', 'bazi');
    await sendAndOpen('打开五运六气', 'yunqi');
    await sendAndOpen('打开五运六气推算', 'yunqi');
    await sendAndOpen('进入时辰开穴', 'ziwu_liuzhu');
    await sendAndOpen('打开开穴', 'ziwu_liuzhu');
    await sendAndOpen('打开命盘库', 'saved_charts');
    expect(tester.takeException(), isNull);
  });

  testWidgets('类别口语与具体工具加解释的输入均不调用模型：歧义只问一个问题，具体工具直接缺参追问',
      (tester) async {
    final service = _RecordingAssistantService();
    final store = _NoopAssistantConversationStore();
    final opened = <String>[];
    final executed = <Map<String, String>>[];
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: store,
          imagePicker: _NoLostImagePicker(),
          testToolRouteBuilder: (tool, arguments) {
            opened.add(tool.id);
            return Scaffold(body: Text('PAGE:${tool.id}'));
          },
          testHeadlessToolExecutor: (arguments) {
            executed.add(Map<String, String>.unmodifiable(arguments));
            return AssistantToolResult(
              toolId: 'bazi',
              title: '八字排盘',
              values: const {'四柱': '庚午、己丑、甲子、戊辰'},
              arguments: Map<String, String>.unmodifiable(arguments),
              sourceIds: const ['local-engine:bazi'],
            );
          },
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

    await send('帮我排盘并解释');
    expect(opened, isEmpty);
    expect(executed, isEmpty);
    expect(service.modelCalls, 0);
    expect(service.intentQueries, isEmpty);
    expect(find.textContaining('紫微斗数'), findsOneWidget);
    expect(find.textContaining('八字四柱'), findsOneWidget);
    expect(find.textContaining('目前还缺少'), findsNothing);

    await send('帮我排一个盘');
    expect(opened, isEmpty);
    expect(executed, isEmpty);
    expect(service.modelCalls, 0);
    expect(service.intentQueries, isEmpty);
    expect(find.textContaining('紫微斗数'), findsWidgets);
    expect(find.textContaining('八字四柱'), findsWidgets);
    expect(find.textContaining('目前还缺少'), findsNothing);

    await send('八字');
    expect(opened, isEmpty);
    expect(service.modelCalls, 0);
    expect(find.textContaining('目前还缺少：出生日期（公历）'), findsOneWidget);
    expect(find.textContaining('目前还缺少：出生日期（公历）、'), findsNothing);

    await send('帮我排八字并解释；出生日期：1990-01-02；出生时间：08:30；性别：男；出生地：上海市');
    expect(opened, isEmpty);
    expect(executed, hasLength(1));
    expect(executed.single['birth_date'], '1990-01-02');
    expect(service.modelCalls, 1);
    expect(
      _assistantMarkdownContaining(const ['庚午、己丑、甲子、戊辰']),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('问诊和工具模式下显式打开工具同样直接进入 Page Tool，不调用模型', (tester) async {
    for (final item in const [
      (mode: AssistantMode.consultation, text: '打开五运六气推算', id: 'yunqi'),
      (mode: AssistantMode.tools, text: '打开八字排盘', id: 'bazi'),
    ]) {
      final service = _RecordingAssistantService();
      final store = _NoopAssistantConversationStore();
      final opened = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: LocalAiInterviewScreen(
            initialMode: item.mode,
            service: service,
            conversationStore: store,
            imagePicker: _NoLostImagePicker(),
            testToolRouteBuilder: (tool, arguments) {
              opened.add(tool.id);
              return Scaffold(body: Text('PAGE:${tool.id}'));
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, item.text);
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();

      expect(opened, [item.id], reason: item.text);
      expect(find.text('PAGE:${item.id}'), findsOneWidget, reason: item.text);
      expect(find.textContaining('目前还缺少'), findsNothing, reason: item.text);
      expect(service.modelCalls, 0, reason: item.text);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Headless 工具在参数齐全时直接执行并只投影一次结果', (tester) async {
    final service = _RecordingAssistantService();
    final store = _NoopAssistantConversationStore();
    final executed = <Map<String, String>>[];
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: store,
          imagePicker: _NoLostImagePicker(),
          testHeadlessToolExecutor: (arguments) {
            executed.add(Map<String, String>.unmodifiable(arguments));
            return AssistantToolResult(
              toolId: 'yunqi',
              title: '五运六气推算',
              values: const {
                '推算日期': '2026-11-06',
                '岁运': '水运太过',
              },
              arguments: Map<String, String>.unmodifiable(arguments),
              sourceIds: const ['local-engine:yunqi'],
              disclaimer: '仅供理论学习参考。',
            );
          },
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

    expect(executed, [
      {'date': '2026-11-06'},
    ]);
    expect(find.textContaining('目前还缺少'), findsNothing);
    expect(find.textContaining('AI总结解读'), findsNothing);
    expect(
      _assistantMarkdownContaining(const ['推算日期：2026-11-06', '岁运：水运太过']),
      findsOneWidget,
    );
    expect(service.modelCalls, 1);
    final envelope = service.sentEnvelopes.single;
    final executionResults =
        (envelope['executionResults'] as List).cast<Map<String, dynamic>>();
    expect(executionResults, hasLength(1));
    expect(executionResults.single['status'], 'SUCCEEDED');
    expect(executionResults.single['capabilityId'], 'yunqi');
    expect(
      service.sentContexts.last,
      isNot(contains('水运太过')),
      reason: '工具结果只通过 executionResults 进入 Native',
    );
    expect(
      service.sentContexts.last,
      isNot(contains('五运六气推算')),
      reason: '结果解释请求不得重复工具名称',
    );
    expect(
      service.sentContexts.last,
      isNot(contains('SUCCEEDED')),
      reason: '结果解释上下文不得重复状态枚举',
    );
    expect(
      service.sentContexts.last,
      isNot(contains('capabilityId')),
    );
    expect(
      service.sentContexts.last,
      contains('不是执行流程汇报'),
      reason: '结果解释只要求解释结果本身，不复述执行过程',
    );
    expect(service.restoredTranscript, isNot(contains('水运太过')));
    expect(tester.takeException(), isNull);
  });

  testWidgets('工具执行失败时不调用模型，用户可见文本不含内部状态、参数或来源', (tester) async {
    final service = _RecordingAssistantService();
    final store = _NoopAssistantConversationStore();
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: store,
          imagePicker: _NoLostImagePicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField).first,
      '帮我推算五运六气，日期 2026-02-30',
    );
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(service.modelCalls, 0, reason: '参数校验失败不得交给模型解释或猜算');
    expect(find.text('AI总结解读'), findsNothing);
    expect(
      _assistantMarkdownContaining(const ['参数错误：', '本次没有执行工具']),
      findsOneWidget,
    );
    for (final internal in const [
      '执行状态',
      'SUCCEEDED',
      'FAILED',
      '执行参数',
      '来源标识',
      'local-engine:yunqi',
    ]) {
      expect(find.textContaining(internal), findsNothing, reason: internal);
    }
    final failed = store.savedMessages.singleWhere(
      (message) =>
          message['role'] == 'assistant' &&
          (message['content'] as String).contains('参数错误'),
    );
    final metadata = AssistantMessageMetadata.decode(
      failed['metadata'] as String,
    );
    expect(metadata.toolId, 'yunqi');
    expect(metadata.toolStatus, 'FAILED');
    expect(metadata.sourceIds, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('自然语言工具请求在自动、工具和问诊模式均直接执行并只投影一次结果', (tester) async {
    for (final mode in const [
      AssistantMode.automatic,
      AssistantMode.tools,
      AssistantMode.consultation,
    ]) {
      final service = _RecordingAssistantService();
      final store = _NoopAssistantConversationStore();
      final executed = <Map<String, String>>[];
      await tester.pumpWidget(
        MaterialApp(
          home: LocalAiInterviewScreen(
            initialMode: mode,
            service: service,
            conversationStore: store,
            imagePicker: _NoLostImagePicker(),
            testHeadlessToolExecutor: (arguments) {
              executed.add(Map<String, String>.unmodifiable(arguments));
              return AssistantToolResult(
                toolId: 'dosage',
                title: '经方度量衡单位换算',
                values: const {'换算结果': '23.438 克'},
                arguments: Map<String, String>.unmodifiable(arguments),
                sourceIds: const ['local-engine:dosage'],
                disclaimer: '仅单位换算；不计算药物处方剂量。',
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextField).first,
        '把 1.5 两换算成克，汉制',
      );
      await tester.pump();
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();

      expect(
        executed,
        [
          const {'value': '1.5', 'unit': '两', 'standard': 'han'},
        ],
        reason: mode.name,
      );
      expect(find.textContaining('目前还缺少'), findsNothing, reason: mode.name);
      expect(service.modelCalls, 1, reason: mode.name);
      final envelope = service.sentEnvelopes.single;
      final executionResults =
          (envelope['executionResults'] as List).cast<Map<String, dynamic>>();
      expect(executionResults, hasLength(1), reason: mode.name);
      expect(executionResults.single['status'], 'SUCCEEDED', reason: mode.name);
      expect(executionResults.single['capabilityId'], 'dosage', reason: mode.name);
      final rankedEvidence =
          (envelope['rankedEvidence'] as List).cast<Map<String, dynamic>>();
      expect(
        rankedEvidence.any(
          (item) => item['evidenceId'].toString().startsWith('tool-result-'),
        ),
        isTrue,
        reason: '工具结果解释必须收到可引用的 tool-result evidenceId',
      );
      expect(
        service.sentContexts.last,
        isNot(contains('23.438')),
        reason: '工具结果只通过 executionResults 进入 Native',
      );

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('缺参时只追问最关键缺项，补齐后一次执行', (tester) async {
    final service = _RecordingAssistantService();
    final store = _NoopAssistantConversationStore();
    final executed = <Map<String, String>>[];
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: store,
          imagePicker: _NoLostImagePicker(),
          testHeadlessToolExecutor: (arguments) {
            executed.add(Map<String, String>.unmodifiable(arguments));
            return AssistantToolResult(
              toolId: 'bazi',
              title: '八字排盘',
              values: const {'四柱': '四柱：庚午、己丑、甲子、戊辰'},
              arguments: Map<String, String>.unmodifiable(arguments),
              sourceIds: const ['local-engine:bazi'],
            );
          },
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
    expect(find.textContaining('目前还缺少：出生日期（公历）'), findsOneWidget);
    expect(find.textContaining('目前还缺少：出生日期（公历）、'), findsNothing);
    expect(executed, isEmpty);
    expect(service.modelCalls, 0);

    await send('出生日期：1990年1月2日');
    expect(find.textContaining('目前还缺少：出生时间'), findsOneWidget);
    expect(find.textContaining('目前还缺少：出生时间、'), findsNothing);
    expect(executed, isEmpty);
    expect(service.modelCalls, 0);

    await send('出生时间：08:30；性别：男；出生地：上海市');
    expect(executed, hasLength(1));
    expect(executed.single, const {
      'birth_date': '1990-01-02',
      'birth_time': '08:30',
      'gender': 'male',
      'birthplace': '上海市',
    });
    expect(service.modelCalls, 1);
    expect(find.textContaining('四柱：庚午、己丑、甲子、戊辰'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('进入排盘工具走确定性澄清，不调用模型且不猜测具体工具', (tester) async {
    final service = _RecordingAssistantService();
    final store = _NoopAssistantConversationStore();
    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: store,
          imagePicker: _NoLostImagePicker(),
          testToolRouteBuilder: (tool, arguments) {
            opened.add(tool.id);
            return Scaffold(body: Text('PAGE:${tool.id}'));
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '进入排盘工具');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(opened, isEmpty);
    expect(service.modelCalls, 0);
    expect(
      service.intentQueries,
      isEmpty,
      reason: '类别澄清必须确定性追问，不得调用意图模型猜测具体工具',
    );
    expect(find.textContaining('紫微斗数'), findsOneWidget);
    expect(find.textContaining('八字'), findsOneWidget);
    expect(find.textContaining('请先选择'), findsWidgets);

    await tester.enterText(find.byType(TextField).first, '八字');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(opened, isEmpty);
    expect(service.modelCalls, 0);
    expect(service.intentQueries, isEmpty);
    expect(find.textContaining('目前还缺少：出生日期（公历）'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('工具执行状态为 UNKNOWN 时 fail-closed：不调用模型且不暴露内部状态', (tester) async {
    final service = _RecordingAssistantService();
    final store = _NoopAssistantConversationStore();
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: store,
          imagePicker: _NoLostImagePicker(),
          testHeadlessToolExecutor: (arguments) => AssistantToolResult(
            toolId: 'yunqi',
            title: '五运六气推算',
            status: AssistantToolExecutionStatus.unknown,
            values: const {'说明': '未确认工具是否完成'},
            arguments: Map<String, String>.unmodifiable(arguments),
            sourceIds: const ['local-engine:yunqi'],
            disclaimer: '执行状态未知，不会自动重试。',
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

    expect(service.modelCalls, 0);
    expect(find.text('AI总结解读'), findsNothing);
    for (final internal in const [
      '执行状态：',
      'UNKNOWN',
      '执行参数',
      '来源标识',
      'local-engine:yunqi',
    ]) {
      expect(find.textContaining(internal), findsNothing, reason: internal);
    }
    final unknown = store.savedMessages.singleWhere(
      (message) =>
          message['role'] == 'assistant' &&
          (message['content'] as String).contains('执行状态未知'),
    );
    final metadata = AssistantMessageMetadata.decode(
      unknown['metadata'] as String,
    );
    expect(metadata.toolId, 'yunqi');
    expect(metadata.toolStatus, 'UNKNOWN');
    expect(metadata.sourceIds, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('页面工具失败结果即使带来源标识也 fail-closed：不调用模型且不展示来源', (tester) async {
    final service = _RecordingAssistantService();
    final store = _NoopAssistantConversationStore();
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: store,
          imagePicker: _NoLostImagePicker(),
          testToolRouteBuilder: (tool, arguments) => Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).pop(
                  AssistantToolResult(
                    toolId: tool.id,
                    title: tool.title,
                    status: AssistantToolExecutionStatus.failed,
                    values: const {'错误': '参数无效'},
                    arguments: Map<String, String>.unmodifiable(arguments.values),
                    sourceIds: const ['local-engine:fake'],
                    disclaimer: '本次没有执行工具。',
                  ),
                ),
                child: const Text('返回失败结果'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '打开五运六气推算');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('返回失败结果'));
    await tester.pumpAndSettle();

    expect(service.modelCalls, 0);
    expect(find.text('AI总结解读'), findsNothing);
    for (final internal in const [
      '执行状态',
      'FAILED',
      '执行参数',
      '来源标识',
      'local-engine:fake',
    ]) {
      expect(find.textContaining(internal), findsNothing, reason: internal);
    }
    expect(find.textContaining('参数无效'), findsOneWidget);
    final stored = store.savedMessages.singleWhere(
      (message) =>
          message['role'] == 'assistant' &&
          (message['content'] as String).contains('参数无效'),
    );
    final metadata = AssistantMessageMetadata.decode(
      stored['metadata'] as String,
    );
    expect(metadata.toolId, 'yunqi');
    expect(metadata.toolStatus, 'FAILED');
    expect(metadata.sourceIds, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('页面工具未返回结果时按 NO_RESULT 展示，不调用模型也不携带来源', (tester) async {
    final service = _RecordingAssistantService();
    final store = _NoopAssistantConversationStore();
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: store,
          imagePicker: _NoLostImagePicker(),
          testToolRouteBuilder: (tool, arguments) => Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).pop(
                  AssistantToolResult(
                    toolId: tool.id,
                    title: tool.title,
                    status: AssistantToolExecutionStatus.noResult,
                    values: const {'返回内容': 'MISSING'},
                    arguments: Map<String, String>.unmodifiable(arguments.values),
                    sourceIds: const ['local-engine:stale'],
                    disclaimer: '工具页面退出时未返回结构化结果。',
                  ),
                ),
                child: const Text('直接退出'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '打开五运六气推算');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('直接退出'));
    await tester.pumpAndSettle();

    expect(service.modelCalls, 0);
    expect(find.text('AI总结解读'), findsNothing);
    expect(find.textContaining('返回内容：MISSING'), findsOneWidget);
    for (final internal in const ['来源标识', 'local-engine:stale']) {
      expect(find.textContaining(internal), findsNothing, reason: internal);
    }
    final stored = store.savedMessages.singleWhere(
      (message) =>
          message['role'] == 'assistant' &&
          (message['content'] as String).contains('返回内容：MISSING'),
    );
    final metadata = AssistantMessageMetadata.decode(
      stored['metadata'] as String,
    );
    expect(metadata.toolId, 'yunqi');
    expect(metadata.toolStatus, 'NO_RESULT');
    expect(metadata.sourceIds, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('裸“剂量换算”只追问当前缺失参数，纯数值与单位可逐轮补齐后执行', (tester) async {
    final service = _RecordingAssistantService();
    final store = _NoopAssistantConversationStore();
    final executed = <Map<String, String>>[];
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: store,
          imagePicker: _NoLostImagePicker(),
          testHeadlessToolExecutor: (arguments) {
            executed.add(Map<String, String>.unmodifiable(arguments));
            return AssistantToolResult(
              toolId: 'dosage',
              title: '经方度量衡单位换算',
              values: const {'换算结果': '23.438 克'},
              arguments: Map<String, String>.unmodifiable(arguments),
              sourceIds: const ['local-engine:dosage'],
              disclaimer: '仅单位换算；不计算药物处方剂量。',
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

    await send('剂量换算');
    expect(find.textContaining('目前还缺少：换算数值'), findsOneWidget);
    expect(find.textContaining('目前还缺少：换算数值、'), findsNothing);
    expect(executed, isEmpty);
    expect(service.modelCalls, 0);

    await send('1.5');
    expect(find.textContaining('目前还缺少：原始单位'), findsOneWidget);
    expect(executed, isEmpty);
    expect(service.modelCalls, 0);

    await send('两');
    expect(find.textContaining('目前还缺少：度量标准'), findsOneWidget);
    expect(executed, isEmpty);
    expect(service.modelCalls, 0);

    await send('汉制');
    expect(executed, const [
      {'value': '1.5', 'unit': '两', 'standard': 'han'},
    ]);
    expect(service.modelCalls, 1);
    expect(find.textContaining('23.438'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('八字缺参支持按单字段逐轮补齐，裸性别与城市短答也能识别', (tester) async {
    final service = _RecordingAssistantService();
    final store = _NoopAssistantConversationStore();
    final executed = <Map<String, String>>[];
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: store,
          imagePicker: _NoLostImagePicker(),
          testHeadlessToolExecutor: (arguments) {
            executed.add(Map<String, String>.unmodifiable(arguments));
            return AssistantToolResult(
              toolId: 'bazi',
              title: '八字排盘',
              values: const {'四柱': '庚午、己丑、甲子、戊辰'},
              arguments: Map<String, String>.unmodifiable(arguments),
              sourceIds: const ['local-engine:bazi'],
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

    await send('帮我排八字');
    expect(find.textContaining('目前还缺少：出生日期（公历）'), findsOneWidget);
    await send('出生日期：1990年1月2日');
    expect(find.textContaining('目前还缺少：出生时间'), findsOneWidget);
    await send('出生时间：08:30');
    expect(find.textContaining('目前还缺少：性别'), findsOneWidget);
    await send('男');
    expect(find.textContaining('目前还缺少：出生地点'), findsOneWidget);
    expect(executed, isEmpty);
    expect(service.modelCalls, 0);

    await send('上海市');
    expect(executed, const [
      {
        'birth_date': '1990-01-02',
        'birth_time': '08:30',
        'gender': 'male',
        'birthplace': '上海市',
      },
    ]);
    expect(service.modelCalls, 1);
    expect(find.textContaining('四柱：庚午、己丑、甲子、戊辰'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('r23 五运六气完整工作流：打开→真实结果→AI只收必要字段→展示无内部信息',
      (tester) async {
    final service = _RecordingAssistantService();
    final store = _NoopAssistantConversationStore();
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: store,
          imagePicker: _NoLostImagePicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '打开五运六气 2026-11-06');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(find.byType(YunQiScreen), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('将本次推算结果带回助手对话'),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('将本次推算结果带回助手对话'));
    await tester.pumpAndSettle();

    expect(service.modelCalls, 1);
    final executionResults =
        (service.sentEnvelopes.single['executionResults'] as List)
            .cast<Map<String, dynamic>>();
    expect(executionResults, hasLength(1));
    expect(executionResults.single['capabilityId'], 'yunqi');
    expect(executionResults.single['status'], 'SUCCEEDED');
    expect(
      (executionResults.single['actualArguments'] as Map)['date'],
      '2026-11-06',
    );
    final resultValues =
        executionResults.single['resultValues'] as Map<String, dynamic>;
    expect(resultValues['推算日期'], '2026-11-06');
    expect(resultValues['司天'], isNotEmpty);
    expect(resultValues['在泉'], isNotEmpty);

    // The visible timeline carries the real result but no internal status,
    // source identifiers, rule versions or argument dumps.
    final visibleResultFinder = _assistantMarkdownContaining(
      const ['推算日期：2026-11-06', '司天：', '在泉：'],
    );
    expect(visibleResultFinder, findsOneWidget);
    final visibleResult = tester.widget<MarkdownBody>(visibleResultFinder).data;
    for (final internal in const [
      '执行状态',
      'SUCCEEDED',
      '执行参数',
      '来源标识',
      'local-engine:yunqi',
      'ruleVersion',
      'snapshotId',
      '旧式页面返回文本',
    ]) {
      expect(visibleResult, isNot(contains(internal)), reason: internal);
    }
    // Result body travels only through executionResults, not as duplicate context.
    expect(service.sentContexts.last, isNot(contains('推算日期：2026-11-06')));
    expect(service.sentContexts.last, isNot(contains('SUCCEEDED')));
    expect(service.sentContexts.last, isNot(contains('local-engine:yunqi')));

    final stored = store.savedMessages.singleWhere((message) =>
        message['role'] == 'assistant' &&
        (message['content'] as String).contains('推算日期：2026-11-06'));
    final metadata =
        AssistantMessageMetadata.decode(stored['metadata'] as String);
    expect(metadata.toolId, 'yunqi');
    expect(metadata.toolStatus, 'SUCCEEDED');
    expect(metadata.toolArguments, const {'date': '2026-11-06'});
    expect(metadata.sourceIds, contains('local-engine:yunqi'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('r23 子午流注完整工作流：打开页→真实开穴结果→结构化→AI解释', (tester) async {
    final service = _RecordingAssistantService();
    final store = _NoopAssistantConversationStore();
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: store,
          imagePicker: _NoLostImagePicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '打开子午流注开穴');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(find.byType(ZiWuLiuZhuScreen), findsOneWidget);
    expect(service.modelCalls, 0, reason: '打开工具页不得先调用模型解释');
    await tester.tap(find.byTooltip('返回 AI 助手'));
    await tester.pumpAndSettle();

    expect(service.modelCalls, 1);
    final executionResults =
        (service.sentEnvelopes.single['executionResults'] as List)
            .cast<Map<String, dynamic>>();
    expect(executionResults, hasLength(1));
    expect(executionResults.single['capabilityId'], 'ziwu_liuzhu');
    expect(executionResults.single['status'], 'SUCCEEDED');
    final actualArguments =
        executionResults.single['actualArguments'] as Map<String, dynamic>;
    expect(actualArguments['at'], isA<String>());
    expect(actualArguments['at'], isNotEmpty);
    final resultValues =
        executionResults.single['resultValues'] as Map<String, dynamic>;
    expect(resultValues['计算时间'], contains('（设备本地时间）'));
    expect(resultValues['日干支'], isNotEmpty);
    expect(resultValues['纳子法本穴'], isNotEmpty);
    expect(resultValues['灵龟主穴'], isNotEmpty);
    expect(resultValues['飞腾八法'], isNotEmpty);

    final visibleResultFinder = _assistantMarkdownContaining(
      const ['计算时间：', '纳子法本穴：', '灵龟八法：'],
    );
    expect(visibleResultFinder, findsOneWidget);
    final visibleResult = tester.widget<MarkdownBody>(visibleResultFinder).data;
    for (final internal in const [
      '旧式页面返回文本',
      '执行状态',
      'SUCCEEDED',
      '执行参数',
      '来源标识',
      'local-engine:ziwuliuzhu',
      'local-data:ziwuliuzhu-reference-tables',
      'ruleVersion',
      'snapshotId',
    ]) {
      expect(visibleResult, isNot(contains(internal)), reason: internal);
    }
    expect(service.sentContexts.last, isNot(contains('纳子法本穴：')));
    expect(service.sentContexts.last, isNot(contains('SUCCEEDED')));
    expect(service.sentContexts.last, isNot(contains('local-engine:ziwuliuzhu')));

    final stored = store.savedMessages.singleWhere((message) =>
        message['role'] == 'assistant' &&
        (message['content'] as String).contains('纳子法本穴'));
    final metadata =
        AssistantMessageMetadata.decode(stored['metadata'] as String);
    expect(metadata.toolId, 'ziwu_liuzhu');
    expect(metadata.toolStatus, 'SUCCEEDED');
    expect(metadata.toolArguments['at'], isA<String>());
    expect(metadata.sourceIds, contains('local-engine:ziwuliuzhu'));
    expect(
      store.savedMessages.where((message) =>
          message['role'] == 'assistant' &&
          (message['content'] as String).contains('已收到：')),
      isNotEmpty,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('r23 经方剂量换算完整工作流：打开页→真实换算→结构化→AI解释', (tester) async {
    final service = _RecordingAssistantService();
    final store = _NoopAssistantConversationStore();
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: AppColors.colorSchemeFor(Brightness.light),
          extensions: [AppColors.light],
        ),
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: store,
          imagePicker: _NoLostImagePicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '打开经方剂量换算器');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();

    expect(find.byType(DosageConverterScreen), findsOneWidget);
    expect(service.modelCalls, 0, reason: '打开工具页不得先调用模型解释');
    await tester.tap(find.byTooltip('返回 AI 助手'));
    await tester.pumpAndSettle();

    expect(service.modelCalls, 1);
    final executionResults =
        (service.sentEnvelopes.single['executionResults'] as List)
            .cast<Map<String, dynamic>>();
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
    expect(resultValues['度量标准'], '汉制');

    final visibleResultFinder = _assistantMarkdownContaining(
      const ['换算结果：15.625', '目标单位：克'],
    );
    expect(visibleResultFinder, findsOneWidget);
    final visibleResult = tester.widget<MarkdownBody>(visibleResultFinder).data;
    for (final internal in const [
      '旧式页面返回文本',
      '执行状态',
      'SUCCEEDED',
      '执行参数',
      '来源标识',
      'local-engine:dosage-conversion',
      'local-data:dosage-conversion-factors',
      'ruleVersion',
      'snapshotId',
    ]) {
      expect(visibleResult, isNot(contains(internal)), reason: internal);
    }
    final stored = store.savedMessages.singleWhere((message) =>
        message['role'] == 'assistant' &&
        (message['content'] as String).contains('换算结果：15.625'));
    final metadata =
        AssistantMessageMetadata.decode(stored['metadata'] as String);
    expect(metadata.toolId, 'dosage');
    expect(metadata.toolStatus, 'SUCCEEDED');
    expect(metadata.toolArguments, const {
      'value': '1',
      'unit': '两',
      'standard': 'han',
    });
    expect(metadata.sourceIds, contains('local-engine:dosage-conversion'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('r23 剂量换算失败时展示真实失败原因，不调用模型也不伪造未收到结果',
      (tester) async {
    final service = _RecordingAssistantService();
    final store = _NoopAssistantConversationStore();
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: AppColors.colorSchemeFor(Brightness.light),
          extensions: [AppColors.light],
        ),
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: store,
          imagePicker: _NoLostImagePicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '打开经方剂量换算器');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();
    expect(find.byType(DosageConverterScreen), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, '');
    await tester.pump();
    await tester.tap(find.byTooltip('返回 AI 助手'));
    await tester.pumpAndSettle();

    expect(service.modelCalls, 0, reason: '失败结果不得交给模型猜测或解释');
    final visibleResultFinder = _assistantMarkdownContaining(
      const ['未执行原因：缺少换算数值'],
    );
    expect(visibleResultFinder, findsOneWidget);
    final visibleResult = tester.widget<MarkdownBody>(visibleResultFinder).data;
    expect(visibleResult, isNot(contains('未收到结果')));
    expect(visibleResult, isNot(contains('旧式页面返回文本')));
    for (final internal in const [
      '执行状态',
      'FAILED',
      '执行参数',
      '来源标识',
      'local-engine:dosage-conversion',
    ]) {
      expect(visibleResult, isNot(contains(internal)), reason: internal);
    }
    final stored = store.savedMessages.singleWhere((message) =>
        message['role'] == 'assistant' &&
        (message['content'] as String).contains('缺少换算数值'));
    final metadata =
        AssistantMessageMetadata.decode(stored['metadata'] as String);
    expect(metadata.toolId, 'dosage');
    expect(metadata.toolStatus, 'FAILED');
    expect(metadata.sourceIds, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('r23 结果解释失败时报告真实失败原因，结果仍保留且不伪造未收到结果',
      (tester) async {
    final service = _ThrowingInterpretationService();
    final store = _NoopAssistantConversationStore();
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: AppColors.colorSchemeFor(Brightness.light),
          extensions: [AppColors.light],
        ),
        home: LocalAiInterviewScreen(
          service: service,
          conversationStore: store,
          imagePicker: _NoLostImagePicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '打开经方剂量换算器');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('返回 AI 助手'));
    await tester.pumpAndSettle();

    expect(find.textContaining('换算结果：15.625'), findsOneWidget);
    final visibleTexts = tester
        .widgetList<Text>(find.byType(Text))
        .map((text) => text.data ?? '')
        .where((text) => text.isNotEmpty)
        .toList(growable: false);
    expect(
      visibleTexts.any((text) =>
          text.contains('AI 结果解释未完成') &&
          text.contains('INTERPRETATION_BACKEND_DOWN')),
      isTrue,
      reason: visibleTexts.join(' || '),
    );
    expect(find.textContaining('未收到结果'), findsNothing);
    expect(tester.takeException(), isNull);
  });

}

class _ThrowingInterpretationService extends _RecordingAssistantService {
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
  }) async {
    throw StateError('INTERPRETATION_BACKEND_DOWN');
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
  }) async {
    throw StateError('INTERPRETATION_BACKEND_DOWN');
  }

  @override
  Future<void> rejectReasoningTurn({
    required int conversationId,
    required String requestId,
  }) async {}
}
