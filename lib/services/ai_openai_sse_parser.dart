import 'dart:convert';

class AiOpenAiSseEvent {
  const AiOpenAiSseEvent({
    required this.data,
    this.eventType,
  });

  final String data;
  final String? eventType;
}

class AiOpenAiSseParserException implements Exception {
  const AiOpenAiSseParserException(this.code);

  final String code;

  @override
  String toString() => 'AiOpenAiSseParserException($code)';
}

/// Parses the SSE framing layer only. OpenAI JSON payload interpretation stays
/// in the provider adapter so framing errors and provider-contract errors remain
/// separately testable.
class AiOpenAiSseParser {
  const AiOpenAiSseParser({
    this.maxEventDataCharacters = 1024 * 1024,
  });

  final int maxEventDataCharacters;

  Stream<AiOpenAiSseEvent> parse(Stream<List<int>> byteChunks) async* {
    if (maxEventDataCharacters <= 0) {
      throw const AiOpenAiSseParserException('AI_SSE_EVENT_LIMIT_INVALID');
    }
    var dataLines = <String>[];
    var dataCharacters = 0;
    String? eventType;

    try {
      final lines = byteChunks
          .transform(utf8.decoder)
          .transform(const LineSplitter());
      var isFirstLine = true;
      await for (final line in lines) {
        var currentLine = line;
        if (isFirstLine) {
          isFirstLine = false;
          // The SSE stream may begin with one UTF-8 BOM. It is not part of
          // the first field name and must not make an initial data: line
          // disappear as an unknown extension field.
          if (currentLine.startsWith('\uFEFF')) {
            currentLine = currentLine.substring(1);
          }
        }
        if (currentLine.isEmpty) {
          if (dataLines.isNotEmpty) {
            yield AiOpenAiSseEvent(
              data: dataLines.join('\n'),
              eventType: eventType,
            );
          }
          dataLines = <String>[];
          dataCharacters = 0;
          eventType = null;
          continue;
        }

        // SSE comments are keep-alive hints and never form an event payload.
        if (currentLine.startsWith(':')) continue;

        final separator = currentLine.indexOf(':');
        final field = separator < 0 ? currentLine : currentLine.substring(0, separator);
        var value = separator < 0 ? '' : currentLine.substring(separator + 1);
        // The SSE grammar removes at most one leading space after ':'.
        if (value.startsWith(' ')) value = value.substring(1);

        switch (field) {
          case 'data':
            final nextLength = dataCharacters +
                value.length +
                (dataLines.isEmpty ? 0 : 1);
            if (nextLength > maxEventDataCharacters) {
              throw const AiOpenAiSseParserException(
                'AI_SSE_EVENT_TOO_LARGE',
              );
            }
            dataLines.add(value);
            dataCharacters = nextLength;
            break;
          case 'event':
            eventType = value;
            break;
          // id, retry and extension fields are not used by this request-scoped
          // adapter. In particular, an SSE id is not an invocation identity.
          default:
            break;
        }
      }
    } on FormatException {
      throw const AiOpenAiSseParserException('AI_SSE_INVALID_UTF8');
    }

    // An event without its terminating blank line is intentionally discarded,
    // as required by SSE dispatch semantics. The adapter will then detect the
    // missing [DONE] marker and report an incomplete stream.
  }
}
