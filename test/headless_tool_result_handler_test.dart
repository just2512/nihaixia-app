import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/assistant_tool_result.dart';
import 'package:nihaisha_app/services/headless_tool_result_handler.dart';

void main() {
  group('HeadlessToolResultHandler', () {
    test('normalizes a successful page result and keeps persistence outside the handler', () {
      const arguments = {'date': '2026-11-23'};
      final result = AssistantToolResult(
        toolId: 'yunqi',
        title: '五运六气推算',
        values: const {'结果': '页面返回的本地计算结果'},
        arguments: arguments,
        sourceIds: const ['local-engine:yunqi'],
      );

      final presentation = HeadlessToolResultHandler.handlePage(
        toolId: 'yunqi',
        toolTitle: '五运六气推算',
        rawResult: result,
        expectedArguments: arguments,
        aiReady: true,
      );

      expect(presentation.resultContractErrors, isEmpty);
      expect(presentation.argumentErrors, isEmpty);
      expect(presentation.responseText, '结果：页面返回的本地计算结果');
      expect(presentation.responseText, isNot(contains('工具：')));
      expect(presentation.responseText, isNot(contains('执行状态：')));
      expect(presentation.responseText, isNot(contains('来源标识：')));
      expect(presentation.responseText, isNot(contains('执行参数：')));
      expect(presentation.canInterpret, isTrue);
      expect(presentation.autoInterpret, isTrue);
      expect(presentation.canRetry, isFalse);
      expect(presentation.result.arguments, arguments);
    });

    test('keeps legacy page text visible but not eligible for AI interpretation', () {
      final presentation = HeadlessToolResultHandler.handlePage(
        toolId: 'yunqi',
        toolTitle: '五运六气推算',
        rawResult: '旧页面返回的文本',
        expectedArguments: const {'date': '2026-11-23'},
        aiReady: true,
      );

      expect(presentation.resultContractErrors, isEmpty);
      expect(presentation.responseText, contains('旧页面返回的文本'));
      expect(presentation.result.status, AssistantToolExecutionStatus.unknown);
      expect(presentation.canInterpret, isFalse);
      expect(presentation.autoInterpret, isFalse);
    });

    test('represents a page exit without a result as no-result, not success', () {
      final presentation = HeadlessToolResultHandler.handlePage(
        toolId: 'yunqi',
        toolTitle: '五运六气推算',
        rawResult: null,
        expectedArguments: const {'date': '2026-11-23'},
        aiReady: true,
      );

      expect(presentation.result.status, AssistantToolExecutionStatus.unknown);
      expect(presentation.responseText, contains('返回内容：MISSING'));
      expect(presentation.responseText, isNot(contains('执行结果】')));
      expect(presentation.responseText, isNot(contains('工具：')));
      expect(presentation.responseText, isNot(contains('来源标识：')));
      expect(presentation.canInterpret, isFalse);
      expect(presentation.autoInterpret, isFalse);
    });

    test('rejects mismatched result identity and arguments before presentation', () {
      final result = AssistantToolResult(
        toolId: 'bazi',
        title: '八字排盘',
        values: const {'结果': '不应展示'},
        arguments: const {'birth_date': '1990-01-01'},
        sourceIds: const ['local-engine:bazi'],
      );

      final presentation = HeadlessToolResultHandler.handle(
        userText: '帮我排盘',
        toolId: 'yunqi',
        toolTitle: '五运六气推算',
        expectedArguments: const {'date': '2026-11-23'},
        result: result,
        aiReady: true,
      );

      expect(presentation.contractErrors, isNotEmpty);
      expect(presentation.responseText, isEmpty);
      expect(presentation.canInterpret, isFalse);
      expect(presentation.autoInterpret, isFalse);
    });

    test('builds a validated result presentation without auto-interpreting when AI is unavailable', () {
      const arguments = {'date': '2026-11-23'};
      final result = AssistantToolResult(
        toolId: 'yunqi',
        title: '五运六气推算',
        values: const {'结果': '已由 App 本地引擎计算'},
        arguments: arguments,
        sourceIds: const ['local-engine:yunqi'],
      );

      final presentation = HeadlessToolResultHandler.handle(
        userText: '推算今天的五运六气',
        toolId: 'yunqi',
        toolTitle: '五运六气推算',
        expectedArguments: arguments,
        result: result,
        aiReady: false,
      );

      expect(presentation.contractErrors, isEmpty);
      expect(presentation.responseText, '结果：已由 App 本地引擎计算');
      expect(presentation.responseText, isNot(contains('五运六气推算')));
      expect(presentation.responseText, isNot(contains('执行结果】')));
      expect(presentation.canInterpret, isTrue);
      expect(presentation.autoInterpret, isFalse);
      expect(presentation.toolStatusForPersistence, result.statusLabel);
      expect(presentation.argumentsForPersistence, arguments);
      expect(presentation.sourceIds, result.sourceIds);
    });

    test('allows automatic interpretation only when the model is ready', () {
      const arguments = {'date': '2026-11-23'};
      final result = AssistantToolResult(
        toolId: 'yunqi',
        title: '五运六气推算',
        values: const {'结果': '已计算'},
        arguments: arguments,
        sourceIds: const ['local-engine:yunqi'],
      );

      final presentation = HeadlessToolResultHandler.handle(
        userText: '解释一下',
        toolId: 'yunqi',
        toolTitle: '五运六气推算',
        expectedArguments: arguments,
        result: result,
        aiReady: true,
      );

      expect(presentation.canInterpret, isTrue);
      expect(presentation.autoInterpret, isTrue);
      expect(presentation.interpretationPrompt, contains('确定性计算/数据'));
    });

    test('presents UNKNOWN executor outcomes without AI interpretation', () {
      const arguments = {'date': '2026-11-23'};
      const result = AssistantToolResult(
        toolId: 'yunqi',
        title: 'untrusted-executor-title',
        status: AssistantToolExecutionStatus.unknown,
        values: {'执行状态': 'UNKNOWN'},
        arguments: arguments,
        disclaimer: '执行器未返回可验证结果，不会自动重放。',
      );

      final presentation = HeadlessToolResultHandler.handle(
        userText: '推算今天的五运六气',
        toolId: 'yunqi',
        toolTitle: '五运六气推算',
        expectedArguments: arguments,
        result: result,
        aiReady: true,
      );

      expect(presentation.contractErrors, isEmpty);
      expect(presentation.responseText, isNot(contains('工具：五运六气推算')));
      expect(presentation.responseText, isNot(contains('untrusted-executor-title')));
      expect(presentation.responseText, isNot(contains('来源标识：')));
      expect(presentation.responseText, isNot(contains('执行参数：')));
      expect(presentation.responseText, contains('UNKNOWN'));
      expect(presentation.responseText, contains('不会自动重放'));
      expect(presentation.canInterpret, isFalse);
      expect(presentation.autoInterpret, isFalse);
      expect(presentation.toolStatusForPersistence, 'UNKNOWN');
    });

    test('returns a dream clarification intent without claiming a completed match', () {
      const arguments = {'dream': '梦见河水'};
      final result = AssistantToolResult(
        toolId: 'dream',
        title: '梦境民俗检索',
        status: AssistantToolExecutionStatus.noResult,
        values: const {
          '检索状态': 'CANDIDATES_REQUIRE_CLARIFICATION',
          '候选': '河水；洪水',
        },
        arguments: arguments,
        sourceIds: const ['local-knowledge:dream'],
      );

      final presentation = HeadlessToolResultHandler.handle(
        userText: '我梦见河水',
        toolId: 'dream',
        toolTitle: '梦境民俗检索',
        expectedArguments: arguments,
        result: result,
        aiReady: true,
      );

      expect(presentation.needsDreamFollowUp, isTrue);
      expect(presentation.needsBirthplaceFollowUp, isFalse);
      expect(
        presentation.followUp?.kind,
        HeadlessToolFollowUpKind.dreamClarification,
      );
      expect(presentation.toolStatusForPersistence, 'AWAITING_PARAMETERS');
      expect(presentation.canInterpret, isFalse);
      expect(presentation.interpretationPrompt, contains('只向用户追问一个'));
    });

    test('returns a structured birthplace clarification intent and retains the original arguments', () {
      const arguments = {
        'birth_date': '1990-01-01',
        'birth_time': '12:00',
        'birthplace': '未知城市',
      };
      final result = AssistantToolResult(
        toolId: 'bazi',
        title: '八字排盘',
        status: AssistantToolExecutionStatus.failed,
        values: const {'未执行原因': '无法唯一识别出生地点'},
        arguments: arguments,
      );

      final presentation = HeadlessToolResultHandler.handle(
        userText: '帮我排八字',
        toolId: 'bazi',
        toolTitle: '八字排盘',
        expectedArguments: arguments,
        result: result,
        aiReady: true,
      );

      expect(presentation.needsBirthplaceFollowUp, isTrue);
      expect(
        presentation.followUp?.kind,
        HeadlessToolFollowUpKind.birthplaceClarification,
      );
      expect(presentation.responseText, contains('补充省/州和城市/区县'));
      expect(presentation.toolStatusForPersistence, 'AWAITING_PARAMETERS');
      expect(presentation.argumentsForPersistence, arguments);
      expect(presentation.canInterpret, isFalse);
    });

    test('页面结果契约或参数不一致时禁止 AI 解读，即使状态为 SUCCEEDED', () {
      const arguments = {'date': '2026-11-23'};
      final mismatched = AssistantToolResult(
        toolId: 'bazi',
        title: '八字排盘',
        values: const {'结果': '错误工具返回'},
        arguments: arguments,
        sourceIds: const ['local-engine:bazi'],
      );
      final identityErrors = HeadlessToolResultHandler.handlePage(
        toolId: 'yunqi',
        toolTitle: '五运六气推算',
        rawResult: mismatched,
        expectedArguments: arguments,
        aiReady: true,
        pageOwnsInput: true,
      );
      expect(identityErrors.resultContractErrors, isNotEmpty);
      expect(identityErrors.canInterpret, isFalse);
      expect(identityErrors.autoInterpret, isFalse);

      final valid = AssistantToolResult(
        toolId: 'yunqi',
        title: '五运六气推算',
        values: const {'结果': '真实计算'},
        arguments: const {'date': '2026-11-24'},
        sourceIds: const ['local-engine:yunqi'],
      );
      final argumentMismatch = HeadlessToolResultHandler.handlePage(
        toolId: 'yunqi',
        toolTitle: '五运六气推算',
        rawResult: valid,
        expectedArguments: arguments,
        aiReady: true,
      );
      expect(argumentMismatch.argumentErrors, isNotEmpty);
      expect(argumentMismatch.canInterpret, isFalse);
      expect(argumentMismatch.autoInterpret, isFalse);
    });

    test('成功的工具结果没有任何实际输出时 fail-closed，不当作成功解释', () {
      for (final values in const [
        {'字段': ''},
        {'字段': 'MISSING'},
        {'字段一': '   ', '字段二': 'MISSING'},
      ]) {
        final emptySucceeded = AssistantToolResult(
          toolId: 'yunqi',
          title: '五运六气推算',
          values: values,
          arguments: const {'date': '2026-11-23'},
          sourceIds: const ['local-engine:yunqi'],
        );
        final headless = HeadlessToolResultHandler.handle(
          userText: '帮我推算五运六气',
          toolId: 'yunqi',
          toolTitle: '五运六气推算',
          expectedArguments: const {'date': '2026-11-23'},
          result: emptySucceeded,
          aiReady: true,
        );
        expect(headless.contractErrors, isNotEmpty, reason: '$values');
        expect(headless.canInterpret, isFalse, reason: '$values');
        expect(headless.autoInterpret, isFalse, reason: '$values');

        final page = HeadlessToolResultHandler.handlePage(
          toolId: 'yunqi',
          toolTitle: '五运六气推算',
          rawResult: emptySucceeded,
          expectedArguments: const {'date': '2026-11-23'},
          aiReady: true,
        );
        expect(page.resultContractErrors, isNotEmpty, reason: '$values');
        expect(page.canInterpret, isFalse, reason: '$values');
        expect(page.autoInterpret, isFalse, reason: '$values');
      }
    });

    test('非成功结果不向调用方暴露可引用来源标识', () {
      const failedWithSource = AssistantToolResult(
        toolId: 'yunqi',
        title: '五运六气推算',
        status: AssistantToolExecutionStatus.failed,
        values: {'错误': '参数无效'},
        arguments: {'date': '2026-11-23'},
        sourceIds: ['local-engine:yunqi'],
        disclaimer: '本次没有执行工具。',
      );
      final presentation = HeadlessToolResultHandler.handle(
        userText: '帮我推算五运六气',
        toolId: 'yunqi',
        toolTitle: '五运六气推算',
        expectedArguments: const {'date': '2026-11-23'},
        result: failedWithSource,
        aiReady: true,
      );
      expect(presentation.contractErrors, isEmpty);
      expect(presentation.canInterpret, isFalse);
      expect(presentation.sourceIds, isEmpty);
      expect(presentation.responseText, isNot(contains('local-engine:yunqi')));
    });

    test('结果解释提示禁止复述工具名称、状态、内部参数键名、来源与执行过程', () {
      const expectedArguments = {'date': '2026-11-23'};
      const result = AssistantToolResult(
        toolId: 'yunqi',
        title: '五运六气推算',
        values: {'岁运': '水运太过'},
        arguments: expectedArguments,
        sourceIds: ['local-engine:yunqi'],
      );
      final headless = HeadlessToolResultHandler.handle(
        userText: '帮我推算五运六气',
        toolId: 'yunqi',
        toolTitle: '五运六气推算',
        expectedArguments: expectedArguments,
        result: result,
        aiReady: true,
      );
      for (final prompt in [
        headless.interpretationPrompt,
        HeadlessToolResultHandler.handlePage(
          toolId: 'yunqi',
          toolTitle: '五运六气推算',
          rawResult: result,
          expectedArguments: expectedArguments,
          aiReady: true,
        ).interpretationPrompt,
      ]) {
        expect(prompt, contains('内部参数键名'));
        expect(prompt, contains('执行过程'));
        expect(prompt, contains('直接解释'));
        expect(prompt, isNot(contains('五运六气推算')));
      }
    });
  });
}
