import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/data/assistant_conversation_store.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/data/formula_repository.dart';
import 'package:nihaisha_app/models/assistant_message_metadata.dart';
import 'package:nihaisha_app/models/tcm_interview_task_state.dart';
import 'package:nihaisha_app/screens/assistant_tool_router.dart'
    show AssistantMode;
import 'package:nihaisha_app/screens/local_ai_interview_screen.dart';
import 'package:nihaisha_app/services/ai_context_resolver.dart';
import 'package:nihaisha_app/services/assistant_reasoning_turn_ledger.dart';
import 'package:nihaisha_app/services/local_ai_service.dart';
import 'package:nihaisha_app/services/local_ai_transcript_restore_policy.dart';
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

const _deepInterpretationPrompt =
    '请基于当前方剂条目深入解读：说明方剂定位与证候依据、整体组方结构、逐味药物在方中的具体角色、'
    '药物间配伍逻辑与关系、真实剂量及比例意义、条文/证候对应、适用边界与核心配伍总结；'
    '不要只复述页面字段或泛泛而谈。';

const _validGuizhiFirst =
    '桂枝汤为太阳中风解表剂，主治发热、汗出、恶风、脉缓。古籍原文：太阳中风，阳浮而阴弱，阳浮者热自发，'
    '阴弱者汗自出，啬啬恶寒，淅淅恶风，翕翕发热，鼻鸣干呕，桂枝汤主之。';
const _validGuizhiSecond =
    '桂枝三两壮心阳、发汗解肌，芍药三两敛阴和营，生姜三两温胃散寒，大枣十二枚补脾生津，炙甘草二两调和诸药，'
    '桂枝芍药等量相配、一散一收（AI归纳）。水七升微火煮取三升，温服一升。酒客、吐家及脉浮紧无汗者不可与。'
    '讲稿观点：白芍助静脉回流；加减未载（UNKNOWN）。';
const _ungroundedGuizhiFirst =
    '桂枝汤为太阳中风解表剂，主治发热、汗出、恶风、脉缓。古籍原文指出芍药让静脉回流加速，讲稿观点同此。';

class _WorkflowStore implements AssistantConversationStore {
  int _nextConversationId = 1;
  int _nextMessageId = 1;
  int createConversationCalls = 0;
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
      throw StateError('DUPLICATE_INVOCATION_KEY');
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
    _conversations[conversationId]?['updated_at'] = DateTime.now()
        .toIso8601String();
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
    final ids = <int>[];
    for (final message in messages) {
      ids.add(
        await saveAssistantMessage(
          conversationId: conversationId,
          role: message.role,
          content: message.content,
          metadata: message.metadata,
        ),
      );
    }
    return ids;
  }

  @override
  Future<List<Map<String, Object?>>> getAssistantConversations({
    int? limit,
  }) async {
    final rows =
        _conversations.values
            .where((row) => (_messages[row['id']] ?? const []).isNotEmpty)
            .toList()
          ..sort(
            (a, b) => (b['updated_at'] as String).compareTo(
              a['updated_at'] as String,
            ),
          );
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
    final visible =
        (_messages[conversationId] ?? const [])
            .where((row) => row['role'] == 'user' || row['role'] == 'assistant')
            .toList()
          ..sort((a, b) => (a['id'] as int).compareTo(b['id'] as int));
    final start = visible.length > limit ? visible.length - limit : 0;
    return visible.sublist(start);
  }

  @override
  Future<void> saveTcmInterviewTaskState({
    required int conversationId,
    required TcmInterviewTaskState state,
  }) async {
    _taskStates[conversationId] = state;
  }

  @override
  Future<TcmInterviewTaskState?> getTcmInterviewTaskState({
    required int conversationId,
  }) async => _taskStates[conversationId];

  @override
  Future<void> deleteAssistantConversations(List<int> conversationIds) async {
    for (final id in conversationIds) {
      _conversations.remove(id);
      _messages.remove(id);
      _taskStates.remove(id);
    }
  }

  List<Map<String, Object?>> visibleRows(int conversationId) =>
      (_messages[conversationId] ?? const [])
          .where((row) => row['role'] == 'user' || row['role'] == 'assistant')
          .toList(growable: false);

  List<Map<String, Object?>> toolRows(int conversationId) =>
      (_messages[conversationId] ?? const [])
          .where((row) => row['role'] == 'tool')
          .toList(growable: false);
}

class _EmptyPicker implements LocalAiImagePicker {
  @override
  Future<String?> pickCameraImagePath() async => null;
  @override
  Future<String?> pickGalleryImagePath() async => null;
  @override
  Future<String?> retrieveLostImagePath() async => null;
}

class _WorkflowService extends LocalAiService {
  _WorkflowService({required this.replyBuilder, this.sendFailure});

  final String Function(Map<String, dynamic> envelope) replyBuilder;
  final PlatformException? sendFailure;
  final List<String> sentTexts = [];
  final List<String> sentContexts = [];
  final List<String> structuredContexts = [];
  final List<String> finalizedAnswers = [];
  final List<String> rejectedRequestIds = [];
  final List<String> restoredTranscripts = [];
  final Map<String, String> _pending = {};

  Map<String, dynamic> _envelope(String reasoningContext) {
    final separator = reasoningContext.indexOf('\n');
    if (separator < 0) {
      throw StateError('missing structured context envelope');
    }
    return jsonDecode(reasoningContext.substring(separator + 1))
        as Map<String, dynamic>;
  }

  Future<LocalAiReasoningPendingReply> _send(
    String text, {
    required int conversationId,
    required String requestId,
    required String context,
    required String reasoningContext,
    String? traceId,
  }) async {
    final envelope = _envelope(reasoningContext);
    sentTexts.add(text);
    sentContexts.add(context);
    structuredContexts.add(reasoningContext);
    final failure = sendFailure;
    if (failure != null) throw failure;
    final reply = replyBuilder(envelope);
    _pending[requestId] = reply;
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
  }) => _send(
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
  }) => _send(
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
    if (!_pending.containsKey(requestId)) {
      throw PlatformException(
        code: 'REASONING_PENDING_TURN_MISSING',
        message: 'no matching pending turn',
      );
    }
    finalizedAnswers.add(validatedAnswer);
    _pending.remove(requestId);
  }

  @override
  Future<void> rejectReasoningTurn({
    required int conversationId,
    required String requestId,
  }) async {
    if (!_pending.containsKey(requestId)) {
      throw PlatformException(
        code: 'REASONING_PENDING_TURN_MISSING',
        message: 'no matching pending turn to reject',
      );
    }
    rejectedRequestIds.add(requestId);
    _pending.remove(requestId);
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
  Future<LocalAiModelStatus> getStatus() async => _readyStatus;

  @override
  Future<LocalAiIntentResolution> resolveAssistantIntentWithTrace({
    required String query,
    required List<LocalAiIntentCandidate> candidates,
    required String traceId,
  }) async =>
      const LocalAiIntentResolution(action: LocalAiIntentAction.clarify);
}

String _validFormulaReply(Map<String, dynamic> envelope) {
  final requestId = envelope['requestId'] as String;
  final ranked = (envelope['rankedEvidence'] as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .map((item) => item['evidenceId'] as String)
      .toList(growable: false);
  return jsonEncode({
    'schemaVersion': 1,
    'requestId': requestId,
    'responseKind': 'ANSWER',
    'status': 'COMPLETED',
    'segments': [_validGuizhiFirst, _validGuizhiSecond],
    'referencedEvidenceIds': ranked,
    'unknowns': ['加减未载'],
    'conflicts': <String>[],
    'omittedEvidenceIds': <String>[],
  });
}

String _ungroundedFormulaReply(Map<String, dynamic> envelope) {
  final requestId = envelope['requestId'] as String;
  final ranked = (envelope['rankedEvidence'] as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .map((item) => item['evidenceId'] as String)
      .toList(growable: false);
  return jsonEncode({
    'schemaVersion': 1,
    'requestId': requestId,
    'responseKind': 'ANSWER',
    'status': 'COMPLETED',
    'segments': [_ungroundedGuizhiFirst, _validGuizhiSecond],
    'referencedEvidenceIds': ranked,
    'unknowns': ['加减未载'],
    'conflicts': <String>[],
    'omittedEvidenceIds': <String>[],
  });
}

String _brokenJsonReply(Map<String, dynamic> envelope) =>
    '{"schemaVersion":1,"requestId":"${envelope['requestId']}",'
    '"responseKind":"ANSWER","segments":["本轮回答在输出上限处被截断';

Map<String, String> _formulaContextRef() {
  final formula = FormulaRepository.getByName('桂枝汤');
  expect(formula, isNotNull, reason: 'Missing bundled formula 桂枝汤');
  return AiContextResolver.buildFormulaContextRef(formula!).toMetadata();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory databaseDirectory;

  setUpAll(() async {
    await FormulaRepository.load();
    sqfliteFfiInit();
    databaseDirectory = await Directory.systemTemp.createTemp(
      'r23-assistant-workflow-',
    );
    DatabaseHelper.configureTestDatabase(
      'r23-assistant-workflow.db',
      factory: databaseFactoryFfi,
      directoryPath: databaseDirectory.path,
    );
    await DatabaseHelper.instance.database;
  });

  tearDownAll(() async {
    await DatabaseHelper.closeTestDatabase();
    if (await databaseDirectory.exists()) {
      await databaseDirectory.delete(recursive: true);
    }
  });

  setUp(() {
    LocalAiInterviewScreen.testDefaultCloudTextSelection = false;
    LocalAiInterviewScreen.testDefaultCloudMediaTaskSelection = false;
  });

  tearDown(() {
    LocalAiInterviewScreen.testDefaultCloudTextSelection = null;
    LocalAiInterviewScreen.testDefaultCloudMediaTaskSelection = null;
  });

  Future<void> pumpContextualScreen(
    WidgetTester tester, {
    required _WorkflowStore store,
    required _WorkflowService service,
    required Map<String, String> contextRef,
    required String prompt,
    bool autoSend = true,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          conversationStore: store,
          service: service,
          imagePicker: _EmptyPicker(),
          initialMode: AssistantMode.learning,
          contextualExplanationOnly: true,
          resolveContextualKnowledgeEntry: true,
          contextRef: contextRef,
          initialUserMessage: prompt,
          autoSendInitialMessage: autoSend,
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (var attempt = 0; attempt < 100; attempt++) {
      if (autoSend && service.sentTexts.isNotEmpty) break;
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
    for (var attempt = 0; attempt < 100; attempt++) {
      final rows = store._messages.values.expand((rows) => rows).toList();
      if (rows.any((row) => row['role'] == 'assistant')) break;
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
  }

  testWidgets('端到端：新会话提问→检索/条目证据→结构化接受→Native 持久化→SQLite 与页面展示', (
    tester,
  ) async {
    final store = _WorkflowStore();
    final service = _WorkflowService(replyBuilder: _validFormulaReply);
    final contextRef = _formulaContextRef();

    await pumpContextualScreen(
      tester,
      store: store,
      service: service,
      contextRef: contextRef,
      prompt: _deepInterpretationPrompt,
    );

    expect(service.sentTexts, [_deepInterpretationPrompt]);
    expect(service.structuredContexts, hasLength(1));
    final envelope = jsonDecode(
      service.structuredContexts.single.split('\n').skip(1).join('\n'),
    ) as Map<String, dynamic>;
    expect(envelope['mode'], 'learning');
    final ranked = (envelope['rankedEvidence'] as List).cast<Map>();
    expect(ranked, isNotEmpty, reason: '方剂上下文条目应作为本轮 rankedEvidence');
    expect(service.sentContexts.single, contains('桂枝汤'));
    expect(service.sentContexts.single, isNot(contains('sourceId')));
    expect(service.sentContexts.single, isNot(contains('evidenceId')));

    expect(
      service.finalizedAnswers,
      hasLength(1),
      reason: '只有通过结构化协议、证据引用与方剂解读质量门后才提交 Native 历史',
    );
    expect(service.rejectedRequestIds, isEmpty);
    expect(service.restoredTranscripts, isEmpty);

    final conversationId = store._messages.keys.single;
    final visible = store.visibleRows(conversationId);
    expect(visible, hasLength(2));
    expect(visible.first['role'], 'user');
    expect(visible.first['content'], _deepInterpretationPrompt);
    expect(visible.last['role'], 'assistant');
    expect(visible.last['content'], contains('桂枝汤为太阳中风解表剂'));
    final metadata = AssistantMessageMetadata.decode(
      visible.last['metadata'] as String,
    );
    expect(metadata.reasoningRequestId, isNotNull);
    expect(metadata.sourceIds, contains('formula:guizhi_tang'));
    expect(metadata.knowledgeStatus, anyOf('RETRIEVED', 'CONTEXTUAL_ENTRY'));

    final toolContents = store
        .toolRows(conversationId)
        .map((row) => row['content'] as String)
        .toList(growable: false);
    expect(
      toolContents,
      containsAll(<String>[
        'REASONING_TURN_PENDING',
        'REASONING_TURN_FINALIZED',
      ]),
    );
    expect(toolContents, isNot(contains('REASONING_TURN_REJECTED')));
    expect(toolContents, isNot(contains('REASONING_TURN_UNKNOWN')));

    expect(find.textContaining('桂枝汤为太阳中风解表剂'), findsOneWidget);
    expect(find.textContaining('不符合结构化协议'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('端到端：证据接地失败→按证据类别拒绝与文案→不落成功历史→不提交 Native', (tester) async {
    final store = _WorkflowStore();
    final service = _WorkflowService(replyBuilder: _ungroundedFormulaReply);
    final contextRef = _formulaContextRef();

    await pumpContextualScreen(
      tester,
      store: store,
      service: service,
      contextRef: contextRef,
      prompt: _deepInterpretationPrompt,
    );

    expect(service.finalizedAnswers, isEmpty);
    expect(service.rejectedRequestIds, hasLength(1));
    final conversationId = store._messages.keys.single;
    expect(
      store.visibleRows(conversationId).where((r) => r['role'] == 'assistant'),
      isEmpty,
      reason: '证据接地失败不得写入成功历史',
    );
    final tools = store.toolRows(conversationId);
    final rejected = tools.singleWhere(
      (row) => row['content'] == 'REASONING_TURN_REJECTED',
    );
    final payload =
        jsonDecode(rejected['metadata'] as String) as Map<String, dynamic>;
    expect(
      payload['failureCode'],
      'REASONING_RESPONSE_UNSUPPORTED_EVIDENCE_CLAIM',
    );

    expect(
      find.textContaining('证据引用或证据支持不符合要求'),
      findsOneWidget,
      reason: '证据接地失败必须显示证据类别文案',
    );
    expect(
      find.textContaining('不符合结构化协议字段'),
      findsNothing,
      reason: '不得把证据接地失败误报为 schema 字段错误',
    );
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller?.text,
      _deepInterpretationPrompt,
      reason: '拒绝后保留用户输入，允许修改后重发',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('端到端：INVALID_JSON 拒绝→不落盘、不渲染成功答案、显示 JSON 文案', (tester) async {
    final store = _WorkflowStore();
    final service = _WorkflowService(replyBuilder: _brokenJsonReply);

    await tester.pumpWidget(
      MaterialApp(
        home: LocalAiInterviewScreen(
          conversationStore: store,
          service: service,
          imagePicker: _EmptyPicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '桔梗汤');
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pumpAndSettle();
    for (var attempt = 0; attempt < 100; attempt++) {
      if (service.rejectedRequestIds.isNotEmpty) break;
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();

    expect(service.sentTexts, ['桔梗汤']);
    expect(service.finalizedAnswers, isEmpty);
    expect(service.rejectedRequestIds, hasLength(1));
    final conversationId = store._messages.keys.single;
    expect(
      store.visibleRows(conversationId).where((r) => r['role'] == 'assistant'),
      isEmpty,
    );
    final rejected = store
        .toolRows(conversationId)
        .singleWhere((row) => row['content'] == 'REASONING_TURN_REJECTED');
    final payload =
        jsonDecode(rejected['metadata'] as String) as Map<String, dynamic>;
    expect(payload['failureCode'], 'REASONING_RESPONSE_INVALID_JSON');
    expect(find.textContaining('不是合法完整的 JSON'), findsOneWidget);
    expect(find.textContaining('桂枝汤'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    '端到端：Native Input token ids too long→归类预算 REJECTED、友好文案、不留 UNKNOWN/原始参数',
    (tester) async {
      final store = _WorkflowStore();
      final service = _WorkflowService(
        replyBuilder: _validFormulaReply,
        sendFailure: PlatformException(
          code: 'LOCAL_AI_ERROR',
          message:
              'INVALID_ARGUMENT: Input token ids are too long. '
              'Exceeding the maximum number of tokens allowed: 4242 >= 4096',
        ),
      );
      final contextRef = _formulaContextRef();

      await pumpContextualScreen(
        tester,
        store: store,
        service: service,
        contextRef: contextRef,
        prompt: _deepInterpretationPrompt,
      );

      expect(service.finalizedAnswers, isEmpty);
      expect(
        service.rejectedRequestIds,
        isEmpty,
        reason: '前置 prefill 拒绝不存在待处理 Native turn，不得轮询 reject',
      );
      final conversationId = store._messages.keys.single;
      final tools = store.toolRows(conversationId);
      expect(
        tools.where((row) => row['content'] == 'REASONING_TURN_UNKNOWN'),
        isEmpty,
        reason: '确定性 prefill 失败不得落执行状态 UNKNOWN',
      );
      final rejected = tools.singleWhere(
        (row) => row['content'] == 'REASONING_TURN_REJECTED',
      );
      final payload =
          jsonDecode(rejected['metadata'] as String) as Map<String, dynamic>;
      expect(payload['failureCode'], 'AI_INPUT_BUDGET_EXCEEDED');
      expect(store.visibleRows(conversationId), isEmpty);

      expect(find.textContaining('4096 token 预算'), findsOneWidget);
      expect(find.textContaining('INVALID_ARGUMENT'), findsNothing);
      expect(find.textContaining('4242'), findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller?.text,
        _deepInterpretationPrompt,
      );

      // Reopening the conversation must describe the pre-send budget stage,
      // not report a protocol-validation failure.
      await AssistantReasoningTurnLedger(store)
          .recoverAndReconcile(conversationId: conversationId);
      final recoveredAssistant = store
          .visibleRows(conversationId)
          .lastWhere((row) => row['role'] == 'assistant');
      final recoveredText = recoveredAssistant['content'] as String;
      expect(recoveredText, contains('4096 token 预算'));
      expect(recoveredText, isNot(contains('结构化回复未通过协议校验')));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('端到端：恢复会话只重建上下文，不重复调用模型、不重复落盘', (tester) async {
    final store = _WorkflowStore();
    final contextRef = _formulaContextRef();
    final conversationId = await store.createAssistantConversation(
      mode: 'unified',
    );
    const requestId = '0123456789abcdef0123456789abcdef';
    final metadata = AssistantMessageMetadata(
      mode: 'learning',
      selectedMode: 'learning',
      replayable: true,
      contextRef: contextRef,
      reasoningRequestId: requestId,
    ).encode();
    await store.saveAssistantMessage(
      conversationId: conversationId,
      role: 'user',
      content: _deepInterpretationPrompt,
      metadata: metadata,
    );
    await store.saveAssistantMessage(
      conversationId: conversationId,
      role: 'assistant',
      content: '历史已验收的桂枝汤解读回答。',
      metadata: AssistantMessageMetadata(
        mode: 'learning',
        selectedMode: 'learning',
        replayable: true,
        sourceIds: const ['formula:guizhi_tang'],
        contextRef: contextRef,
        reasoningRequestId: requestId,
        knowledgeStatus: 'RETRIEVED',
      ).encode(),
    );
    final service = _WorkflowService(replyBuilder: _validFormulaReply);

    await pumpContextualScreen(
      tester,
      store: store,
      service: service,
      contextRef: contextRef,
      prompt: '',
      autoSend: false,
    );

    expect(store.createConversationCalls, 1, reason: '应复用完整锚点一致的历史会话');
    expect(service.sentTexts, isEmpty, reason: '恢复历史不得触发模型重新回答');
    expect(service.restoredTranscripts, hasLength(1));
    expect(service.restoredTranscripts.single, contains('历史已验收的桂枝汤解读回答'));
    expect(
      store.visibleRows(conversationId),
      hasLength(2),
      reason: '恢复不得重复写入历史',
    );
    expect(find.textContaining('历史已验收的桂枝汤解读回答'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
