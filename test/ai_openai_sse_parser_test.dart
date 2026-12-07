import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/services/ai_openai_sse_parser.dart';

Stream<List<int>> _chunkBytes(List<int> bytes, List<int> sizes) async* {
  var offset = 0;
  var index = 0;
  while (offset < bytes.length) {
    final size = sizes[index % sizes.length];
    final end = (offset + size < bytes.length) ? offset + size : bytes.length;
    yield bytes.sublist(offset, end);
    offset = end;
    index++;
  }
}

void main() {
  group('AiOpenAiSseParser', () {
    const parser = AiOpenAiSseParser();

    test('strips a leading UTF-8 BOM even when split across chunks', () async {
      final bytes = utf8.encode('\uFEFFdata: first payload\r\n\r\n');
      final events = await parser
          .parse(_chunkBytes(bytes, List<int>.filled(bytes.length, 1)))
          .toList();

      expect(events, hasLength(1));
      expect(events.single.data, 'first payload');
    });

    test('parses LF events and ignores comments and unknown fields', () async {
      const body = ': keep-alive\n'
          'event: message\n'
          'id: ignored-id\n'
          'retry: 1000\n'
          'data: {"choices":[]}\n'
          '\n'
          'data: [DONE]\n'
          '\n';

      final events = await parser.parse(
        Stream<List<int>>.value(utf8.encode(body)),
      ).toList();

      expect(events, hasLength(2));
      expect(events[0].eventType, 'message');
      expect(events[0].data, '{"choices":[]}');
      expect(events[1].data, '[DONE]');
      expect(events[1].eventType, isNull);
    });

    test('parses CRLF and multiline data fields', () async {
      const body = 'event: message\r\n'
          'data: first\r\n'
          'data: second\r\n'
          '\r\n';

      final events = await parser.parse(
        Stream<List<int>>.value(utf8.encode(body)),
      ).toList();

      expect(events, hasLength(1));
      expect(events.single.data, 'first\nsecond');
    });

    test('survives arbitrary chunks including UTF-8 code-point splits', () async {
      const body = 'data: {"content":"中文🙂"}\r\n\r\n'
          'data: [DONE]\r\n\r\n';
      final bytes = utf8.encode(body);
      final events = await parser
          .parse(_chunkBytes(bytes, [1, 2, 1, 3, 5, 1, 4]))
          .toList();

      expect(events, hasLength(2));
      expect(events.first.data, '{"content":"中文🙂"}');
      expect(events.last.data, '[DONE]');
    });

    test('does not dispatch an event without the terminating blank line',
        () async {
      final events = await parser
          .parse(Stream<List<int>>.value(utf8.encode('data: [DONE]')))
          .toList();

      expect(events, isEmpty);
    });

    test('rejects a non-positive event limit at parse time', () async {
      const invalid = AiOpenAiSseParser(maxEventDataCharacters: 0);
      await expectLater(
        invalid.parse(const Stream<List<int>>.empty()).toList(),
        throwsA(
          isA<AiOpenAiSseParserException>().having(
            (error) => error.code,
            'code',
            'AI_SSE_EVENT_LIMIT_INVALID',
          ),
        ),
      );
    });

    test('accepts multiline data exactly at the configured character bound', () async {
      const limited = AiOpenAiSseParser(maxEventDataCharacters: 12);
      const body = 'data: 12345\n' 'data: 123456\n' '\n';
      final events = await limited
          .parse(Stream<List<int>>.value(utf8.encode(body)))
          .toList();

      expect(events, hasLength(1));
      expect(events.single.data, '12345\n123456');
    });

    test('counts the inserted multiline separator toward the event bound', () async {
      const limited = AiOpenAiSseParser(maxEventDataCharacters: 11);
      const body = 'data: 12345\n' 'data: 123456\n' '\n';

      await expectLater(
        limited.parse(Stream<List<int>>.value(utf8.encode(body))).toList(),
        throwsA(
          isA<AiOpenAiSseParserException>().having(
            (error) => error.code,
            'code',
            'AI_SSE_EVENT_TOO_LARGE',
          ),
        ),
      );
    });

    test('rejects an event above the configured character bound', () async {
      const limited = AiOpenAiSseParser(maxEventDataCharacters: 5);
      await expectLater(
        limited
            .parse(Stream<List<int>>.value(utf8.encode('data: 123456\n\n')))
            .toList(),
        throwsA(
          isA<AiOpenAiSseParserException>().having(
            (error) => error.code,
            'code',
            'AI_SSE_EVENT_TOO_LARGE',
          ),
        ),
      );
    });

    test('rejects malformed UTF-8 without echoing payload bytes', () async {
      await expectLater(
        parser.parse(Stream<List<int>>.value([0x64, 0x61, 0x74, 0x61, 0x3a, 0x20, 0xff, 0x0a, 0x0a])).toList(),
        throwsA(
          isA<AiOpenAiSseParserException>().having(
            (error) => error.code,
            'code',
            'AI_SSE_INVALID_UTF8',
          ),
        ),
      );
    });
  });
}
