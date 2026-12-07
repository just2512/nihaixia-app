import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:nihaisha_app/services/ai_http_transport.dart';

Matcher transportError(String code) =>
    isA<AiHttpTransportException>().having(
      (error) => error.code,
      'code',
      code,
    );

class _StreamResponseClient extends http.BaseClient {
  _StreamResponseClient(this.handler);

  final Future<http.StreamedResponse> Function(http.BaseRequest request)
      handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      handler(request);

  @override
  void close() {}
}

void main() {
  group('AiHttpTransport streaming', () {
    test('sends a caller-bounded HTTPS POST and exposes response chunks', () async {
      http.BaseRequest? captured;
      final client = _StreamResponseClient((request) async {
        captured = request;
        return http.StreamedResponse(
          Stream<List<int>>.fromIterable([
            [1, 2],
            [3, 4],
          ]),
          200,
          headers: const {'content-type': 'text/event-stream'},
        );
      });
      final transport = AiHttpTransport(client: client);
      addTearDown(transport.close);

      final response = await transport.postStream(
        uri: Uri.https('api.example.test', '/v1/chat/completions'),
        headers: const {
          'authorization': 'Bearer call-scoped-secret',
          'accept': 'text/event-stream',
        },
        bodyBytes: [9, 8],
      );

      expect(captured, isA<http.Request>());
      final request = captured! as http.Request;
      expect(request.method, 'POST');
      expect(request.followRedirects, isFalse);
      expect(request.maxRedirects, 0);
      expect(request.headers['authorization'], 'Bearer call-scoped-secret');
      expect(request.headers['accept'], 'text/event-stream');
      expect(await response.bodyStream.expand((chunk) => chunk).toList(),
          [1, 2, 3, 4]);
    });

    test('rejects redirects before exposing a stream and never retries', () async {
      var calls = 0;
      var cancelled = false;
      final source = StreamController<List<int>>(
        onCancel: () => cancelled = true,
      );
      final client = _StreamResponseClient((request) async {
        calls++;
        return http.StreamedResponse(
          source.stream,
          307,
          headers: const {'location': 'http://other-origin.example.test/v1'},
        );
      });
      final transport = AiHttpTransport(client: client);
      addTearDown(transport.close);

      await expectLater(
        transport.postStream(
          uri: Uri.https('api.example.test', '/v1/chat'),
          headers: const {'authorization': 'Bearer do-not-forward'},
          bodyBytes: [1],
        ),
        throwsA(transportError('AI_HTTP_REDIRECT_REJECTED')),
      );
      expect(calls, 1);
      expect(cancelled, isTrue);
    });

    test('enforces the response byte cap while the stream is consumed', () async {
      final client = _StreamResponseClient((request) async =>
          http.StreamedResponse(
            Stream<List<int>>.fromIterable([
              [1, 2],
              [3],
            ]),
            200,
            headers: const {'content-type': 'text/event-stream'},
          ));
      final transport = AiHttpTransport(
        client: client,
        maxResponseBodyBytes: 2,
      );
      addTearDown(transport.close);

      final response = await transport.postStream(
        uri: Uri.https('api.example.test', '/v1/chat'),
        headers: const {},
        bodyBytes: [1],
      );
      await expectLater(
        response.bodyStream.expand((chunk) => chunk).toList(),
        throwsA(transportError('AI_HTTP_RESPONSE_BODY_TOO_LARGE')),
      );
    });

    test('stream idle deadline cancels a stalled first-token response', () async {
      var cancelled = false;
      final source = StreamController<List<int>>(
        onCancel: () => cancelled = true,
      );
      final client = _StreamResponseClient((request) async =>
          http.StreamedResponse(
            source.stream,
            200,
            headers: const {'content-type': 'text/event-stream'},
          ));
      final transport = AiHttpTransport(
        client: client,
        requestTimeout: const Duration(seconds: 2),
        streamIdleTimeout: const Duration(milliseconds: 25),
      );
      addTearDown(() async {
        transport.close();
        if (!source.isClosed) await source.close();
      });

      final response = await transport.postStream(
        uri: Uri.https('api.example.test', '/v1/chat'),
        headers: const {},
        bodyBytes: [1],
      );
      await expectLater(
        response.bodyStream.toList(),
        throwsA(transportError('AI_HTTP_STREAM_IDLE_TIMEOUT')),
      );

      expect(cancelled, isTrue);
    });

    test('stream idle deadline resets after each response chunk', () async {
      var cancelled = false;
      final source = StreamController<List<int>>(
        onCancel: () => cancelled = true,
      );
      final client = _StreamResponseClient((request) async =>
          http.StreamedResponse(
            source.stream,
            200,
            headers: const {'content-type': 'text/event-stream'},
          ));
      final transport = AiHttpTransport(
        client: client,
        requestTimeout: const Duration(seconds: 2),
        streamIdleTimeout: const Duration(milliseconds: 80),
      );
      addTearDown(() async {
        transport.close();
        if (!source.isClosed) await source.close();
      });

      final response = await transport.postStream(
        uri: Uri.https('api.example.test', '/v1/chat'),
        headers: const {},
        bodyBytes: [1],
      );
      final consumed = expectLater(
        response.bodyStream.toList(),
        throwsA(transportError('AI_HTTP_STREAM_IDLE_TIMEOUT')),
      );
      source.add([1]);
      await Future<void>.delayed(const Duration(milliseconds: 35));
      source.add([2]);
      await consumed;

      expect(cancelled, isTrue);
    });

    test('one total deadline expires a stalled response stream', () async {
      final source = StreamController<List<int>>();
      final client = _StreamResponseClient((request) async =>
          http.StreamedResponse(
            source.stream,
            200,
            headers: const {'content-type': 'text/event-stream'},
          ));
      final transport = AiHttpTransport(
        client: client,
        requestTimeout: const Duration(milliseconds: 25),
      );
      addTearDown(() async {
        transport.close();
        if (!source.isClosed) await source.close();
      });

      final response = await transport.postStream(
        uri: Uri.https('api.example.test', '/v1/chat'),
        headers: const {},
        bodyBytes: [1],
      );
      await expectLater(
        response.bodyStream.toList(),
        throwsA(transportError('AI_HTTP_TIMEOUT')),
      );
    });

    test('direct cancellation completes before bodyStream has a listener', () async {
      var cancelled = false;
      final source = StreamController<List<int>>(
        onCancel: () => cancelled = true,
      );
      final client = _StreamResponseClient((request) async =>
          http.StreamedResponse(
            source.stream,
            200,
            headers: const {'content-type': 'application/json'},
          ));
      final transport = AiHttpTransport(client: client);
      addTearDown(() async {
        transport.close();
        if (!source.isClosed) await source.close();
      });

      final response = await transport.postStream(
        uri: Uri.https('api.example.test', '/v1/chat'),
        headers: const {},
        bodyBytes: [1],
      );

      await response.cancel();

      expect(cancelled, isTrue);
    });

    test('cancelling the consumer cancels the underlying response', () async {
      var cancelled = false;
      final source = StreamController<List<int>>(
        onCancel: () => cancelled = true,
      );
      final client = _StreamResponseClient((request) async =>
          http.StreamedResponse(
            source.stream,
            200,
            headers: const {'content-type': 'text/event-stream'},
          ));
      final transport = AiHttpTransport(client: client);
      addTearDown(transport.close);

      final response = await transport.postStream(
        uri: Uri.https('api.example.test', '/v1/chat'),
        headers: const {},
        bodyBytes: [1],
      );
      final subscription = response.bodyStream.listen((_) {});
      await subscription.cancel();

      expect(cancelled, isTrue);
    });

    test('maps streaming TLS and socket failures to stable errors', () async {
      final tlsClient = _StreamResponseClient((request) async {
        return http.StreamedResponse(
          Stream<List<int>>.error(
            const HandshakeException('private platform detail'),
          ),
          200,
          headers: const {'content-type': 'text/event-stream'},
        );
      });
      final tlsTransport = AiHttpTransport(client: tlsClient);
      addTearDown(tlsTransport.close);

      final tlsResponse = await tlsTransport.postStream(
        uri: Uri.https('api.example.test', '/v1/chat'),
        headers: const {},
        bodyBytes: [1],
      );
      await expectLater(
        tlsResponse.bodyStream.toList(),
        throwsA(transportError('AI_HTTP_TLS_FAILED')),
      );
    });
  });
}
