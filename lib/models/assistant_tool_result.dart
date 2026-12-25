/// Execution state of a tool invocation. NO_RESULT is distinct from success.
enum AssistantToolExecutionStatus { succeeded, noResult, failed, cancelled, unknown }

/// Typed result returned by an in-app tool to the unified assistant timeline.
class AssistantToolResult {
  const AssistantToolResult({
    required this.toolId,
    required this.title,
    required this.values,
    this.disclaimer,
    this.sourceIds = const [],
    this.arguments = const {},
    this.status = AssistantToolExecutionStatus.succeeded,
  });

  final String toolId;
  final String title;
  final Map<String, String> values;
  final String? disclaimer;
  final AssistantToolExecutionStatus status;
  /// Stable local/source references used to trace the execution result.
  /// Empty means the tool did not provide a source identifier (MISSING).
  final List<String> sourceIds;
  /// Exact, validated arguments used to execute this tool invocation.
  final Map<String, String> arguments;

  AssistantToolResult withArguments(Map<String, String> fallback) {
    return AssistantToolResult(
      toolId: toolId,
      title: title,
      values: values,
      disclaimer: disclaimer,
      sourceIds: sourceIds,
      // Request arguments are not evidence of the values the page actually used.
      // Preserve missing provenance and mark the invocation UNKNOWN.
      arguments: arguments,
      status: arguments.isEmpty && fallback.isNotEmpty
          ? AssistantToolExecutionStatus.unknown
          : status,
    );
  }

  String get statusLabel => switch (status) {
        AssistantToolExecutionStatus.succeeded => 'SUCCEEDED',
        AssistantToolExecutionStatus.noResult => 'NO_RESULT',
        AssistantToolExecutionStatus.failed => 'FAILED',
        AssistantToolExecutionStatus.cancelled => 'CANCELLED',
        AssistantToolExecutionStatus.unknown => 'UNKNOWN',
      };

  List<String> validateArgumentsMatch(Map<String, String> expectedArguments) {
    if (expectedArguments.isNotEmpty && arguments.isEmpty) {
      return const ['工具结果缺少可验证的实际执行参数'];
    }
    if (_sameArguments(arguments, expectedArguments)) return const [];
    return const ['工具结果参数与实际调用参数不一致'];
  }

  bool _sameArguments(
    Map<String, String> actual,
    Map<String, String> expected,
  ) {
    if (actual.length != expected.length) return false;
    return expected.entries.every((entry) => actual[entry.key] == entry.value);
  }

  List<String> validateFor(String expectedToolId) {
    final errors = <String>[];
    if (toolId != expectedToolId) {
      errors.add('工具结果标识不匹配：$toolId != $expectedToolId');
    }
    if (title.trim().isEmpty) errors.add('工具结果缺少标题');
    if (status == AssistantToolExecutionStatus.succeeded && values.isEmpty) {
      errors.add('成功的工具结果缺少结构化输出字段');
    }
    if (status == AssistantToolExecutionStatus.succeeded && sourceIds.isEmpty) {
      errors.add('成功的工具结果缺少可验证的业务来源或引擎标识');
    }
    if (sourceIds.any((id) => id.trim().isEmpty)) {
      errors.add('工具结果包含空来源标识');
    }
    if (sourceIds.any((id) => id.startsWith('local-page-tool:'))) {
      errors.add('页面路由标识不能作为业务结果来源');
    }
    if (arguments.keys.any((key) => key.trim().isEmpty)) {
      errors.add('工具结果包含空参数名称');
    }
    return List.unmodifiable(errors);
  }

  String toConversationText() {
    final lines = <String>[
      '工具：$title',
      '执行状态：' + statusLabel,
      '执行参数：' + (arguments.isEmpty
          ? 'MISSING'
          : arguments.entries.map((entry) => '${entry.key}=${entry.value}').join('；')),
      for (final entry in values.entries)
        '${entry.key}：${entry.value.isEmpty ? 'MISSING' : entry.value}',
      '来源标识：${sourceIds.isEmpty ? 'MISSING' : sourceIds.join('、')}',
      if (disclaimer != null && disclaimer!.trim().isNotEmpty)
        '说明：${disclaimer!.trim()}',
    ];
    return lines.join('\n');
  }

  /// User-visible result text: show actual output directly without internal
  /// status labels, parameters, source identifiers, ledger data or repeated
  /// tool names. Failure/cancel/unknown states keep only actionable guidance.
  String toUserVisibleText() {
    final dataLines = <String>[
      for (final entry in values.entries)
        '${entry.key}：${entry.value.isEmpty ? 'MISSING' : entry.value}',
    ];
    final notice = disclaimer?.trim() ?? '';
    switch (status) {
      case AssistantToolExecutionStatus.succeeded:
        if (dataLines.isNotEmpty) return dataLines.join('\n');
        return notice.isNotEmpty ? notice : '已完成。';
      case AssistantToolExecutionStatus.cancelled:
        return notice.isNotEmpty ? notice : '已取消，未执行。';
      case AssistantToolExecutionStatus.failed:
      case AssistantToolExecutionStatus.noResult:
      case AssistantToolExecutionStatus.unknown:
        final lines = <String>[
          ...dataLines,
          if (notice.isNotEmpty) notice,
        ];
        if (lines.isNotEmpty) return lines.join('\n');
        return switch (status) {
          AssistantToolExecutionStatus.failed => '执行未完成，请检查输入后重试。',
          AssistantToolExecutionStatus.noResult => '未返回可用结果。',
          AssistantToolExecutionStatus.unknown => '执行状态未知，不会自动重试。',
          AssistantToolExecutionStatus.cancelled => '已取消，未执行。',
          AssistantToolExecutionStatus.succeeded => '已完成。',
        };
    }
  }
}
