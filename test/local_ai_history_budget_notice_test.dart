import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/assistant_message_metadata.dart';
import 'package:nihaisha_app/services/local_ai_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.nihaisha.app/local_ai');
  const requestId = '0123456789abcdef0123456789abcdef';
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('parses the four Native history budget states and rejects unknown wire values', () {
    expect(
      LocalAiHistoryBudgetState.fromWire('FULL_HISTORY_KEPT'),
      LocalAiHistoryBudgetState.fullHistoryKept,
    );
    expect(
      LocalAiHistoryBudgetState.fromWire('PARTIAL_HISTORY_KEPT'),
      LocalAiHistoryBudgetState.partialHistoryKept,
    );
    expect(
      LocalAiHistoryBudgetState.fromWire('ALL_HISTORY_EVICTED'),
      LocalAiHistoryBudgetState.allHistoryEvicted,
    );
    expect(
      LocalAiHistoryBudgetState.fromWire('REQUEST_OVER_BUDGET'),
      LocalAiHistoryBudgetState.requestOverBudget,
    );
    expect(LocalAiHistoryBudgetState.fromWire('UNKNOWN_STATE'), isNull);
    expect(LocalAiHistoryBudgetState.fromWire(''), isNull);
    expect(LocalAiHistoryBudgetState.fromWire(null), isNull);
    expect(LocalAiHistoryBudgetState.fromWire(1), isNull);
  });

  test('builds concise boundary notices only for partial or full eviction', () {
    expect(
      localAiHistoryBudgetNotice(
        state: LocalAiHistoryBudgetState.allHistoryEvicted,
      ),
      '本轮此前的完整对话历史因本地模型输入预算未能带入，本次回答未参考这些历史轮次；'
      '历史记录仍完整保留在 App 中。',
    );
    expect(
      localAiHistoryBudgetNotice(
        state: LocalAiHistoryBudgetState.partialHistoryKept,
        keptTurns: 2,
      ),
      '本轮因本地模型输入预算，仅带入最近 2 轮完整对话历史，'
      '更早的轮次未参与本次回答；历史记录仍完整保留在 App 中。',
    );
    expect(
      localAiHistoryBudgetNotice(
        state: LocalAiHistoryBudgetState.partialHistoryKept,
      ),
      '本轮因本地模型输入预算，仅带入最近部分完整对话历史，'
      '更早的轮次未参与本次回答；历史记录仍完整保留在 App 中。',
    );
    expect(
      localAiHistoryBudgetNotice(
        state: LocalAiHistoryBudgetState.fullHistoryKept,
      ),
      isNull,
    );
    expect(
      localAiHistoryBudgetNotice(
        state: LocalAiHistoryBudgetState.requestOverBudget,
      ),
      isNull,
    );
    expect(localAiHistoryBudgetNotice(), isNull);
    // Notices never leak raw conversation content or tokenizer/model numbers.
    for (final state in LocalAiHistoryBudgetState.values) {
      final notice = localAiHistoryBudgetNotice(state: state, keptTurns: 2);
      if (notice == null) continue;
      expect(notice, isNot(contains('4096')));
      expect(notice, isNot(contains('token')));
    }
  });

  test('Native text reasoning reply carries the executed history budget outcome', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => <String, Object?>{
          'request_id': requestId,
          'reply': '{"schemaVersion":1}',
          'backend': 'cpu',
          'history_budget_state': 'ALL_HISTORY_EVICTED',
          'history_kept_turns': 0,
        });

    final result = await LocalAiService().sendReasoningMessage(
      '继续解释',
      conversationId: 17,
      requestId: requestId,
      context: '',
      reasoningContext: '',
    );

    expect(result.historyBudgetState, LocalAiHistoryBudgetState.allHistoryEvicted);
    expect(result.historyKeptTurns, 0);
  });

  test('Native attachment reasoning reply carries the executed history budget outcome', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => <String, Object?>{
          'request_id': requestId,
          'reply': '{"schemaVersion":1}',
          'backend': 'cpu',
          'history_budget_state': 'PARTIAL_HISTORY_KEPT',
          'history_kept_turns': 2,
        });

    final result = await LocalAiService().sendReasoningAttachmentMessage(
      '请描述照片中可直接观察到的信息',
      attachmentType: 'image',
      path: '/app/cache/tongue.jpg',
      conversationId: 17,
      requestId: requestId,
      context: '',
      reasoningContext: '',
    );

    expect(
      result.historyBudgetState,
      LocalAiHistoryBudgetState.partialHistoryKept,
    );
    expect(result.historyKeptTurns, 2);
  });

  test('missing or malformed history budget fields never fabricate a notice', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => <String, Object?>{
          'request_id': requestId,
          'reply': '{"schemaVersion":1}',
          'backend': 'cpu',
          'history_budget_state': 'UNEXPECTED_STATE',
          'history_kept_turns': -1,
        });

    final result = await LocalAiService().sendReasoningMessage(
      '继续解释',
      conversationId: 17,
      requestId: requestId,
      context: '',
      reasoningContext: '',
    );

    expect(result.historyBudgetState, isNull);
    expect(result.historyKeptTurns, isNull);
    expect(
      localAiHistoryBudgetNotice(
        state: result.historyBudgetState,
        keptTurns: result.historyKeptTurns,
      ),
      isNull,
    );
  });

  test('assistant message metadata round-trips the history budget notice state', () {
    const original = AssistantMessageMetadata(
      mode: 'learning',
      historyBudgetState: 'ALL_HISTORY_EVICTED',
      historyKeptTurns: 0,
    );

    final restored = AssistantMessageMetadata.decode(original.encode());
    expect(restored.historyBudgetState, 'ALL_HISTORY_EVICTED');
    expect(restored.historyKeptTurns, 0);

    final legacy = AssistantMessageMetadata.decode(
      '{"schemaVersion":1,"mode":"learning"}',
    );
    expect(legacy.historyBudgetState, isNull);
    expect(legacy.historyKeptTurns, isNull);
  });
}
