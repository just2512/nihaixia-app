import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nihaisha_app/services/ai_http_transport.dart';

class _StreamedResponseClient extends http.BaseClient {
  _StreamedResponseClient(this.handler);

  final Future<http.StreamedResponse> Function(http.BaseRequest) handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      handler(request);

  @override
  void close() {}
}

Matcher transportError(String code) =>
    isA<AiHttpTransportException>().having(
      (error) => error.code,
      'code',
      code,
    );

void main() {
  group('AiHttpTransport', () {
    test('rejects HTTP, URL user-info and URL fragments before sending', () async {
      var requests = 0;
      final client = MockClient((request) async {
        requests++;
        return http.Response('unexpected', 200);
      });
      final transport = AiHttpTransport(client: client);
      addTearDown(transport.close);

      for (final uri in [
        Uri.parse('http://api.example.test/v1/chat'),
        Uri.parse('https://user:password@api.example.test/v1/chat'),
        Uri.parse('https://api.example.test/v1/chat#fragment'),
      ]) {
        await expectLater(
          transport.post(uri: uri, headers: const {}, bodyBytes: [1]),
          throwsA(
            anyOf(
              transportError('AI_HTTP_HTTPS_REQUIRED'),
              transportError('AI_HTTP_URL_INVALID'),
            ),
          ),
        );
      }
      expect(requests, 0);
    });

    test('rejects oversized requests and header injection before sending', () async {
      var requests = 0;
      final client = MockClient((request) async {
        requests++;
        return http.Response('unexpected', 200);
      });
      final transport = AiHttpTransport(
        client: client,
        maxRequestBodyBytes: 2,
      );
      addTearDown(transport.close);

      await expectLater(
        transport.post(
          uri: Uri.https('api.example.test', '/v1/chat'),
          headers: const {},
          bodyBytes: [1, 2, 3],
        ),
        throwsA(transportError('AI_HTTP_REQUEST_BODY_TOO_LARGE')),
      );
      await expectLater(
        transport.post(
          uri: Uri.https('api.example.test', '/v1/chat'),
          headers: const {'Authorization': 'Bearer secret\r\nX-Injected: yes'},
          bodyBytes: [1],
        ),
        throwsA(transportError('AI_HTTP_HEADER_INVALID')),
      );
      await expectLater(
        transport.post(
          uri: Uri.https('api.example.test', '/v1/chat'),
          headers: const {'Host': 'attacker.example.test'},
          bodyBytes: [1],
        ),
        throwsA(transportError('AI_HTTP_HEADER_INVALID')),
      );
      expect(requests, 0);
    });

    test('sends only the caller-supplied HTTPS request and returns bounded bytes', () async {
      http.Request? captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response(
          '{"ok":true}',
          200,
          headers: const {'content-type': 'application/json'},
        );
      });
      final transport = AiHttpTransport(client: client);
      addTearDown(transport.close);

      final response = await transport.post(
        uri: Uri.https('api.example.test', '/v1/chat'),
        headers: const {'Authorization': 'Bearer transient-secret'},
        bodyBytes: '{"prompt":"hello"}'.codeUnits,
      );

      expect(captured, isNotNull);
      expect(captured!.method, 'POST');
      expect(captured!.followRedirects, isFalse);
      expect(captured!.maxRedirects, 0);
      expect(captured!.headers['authorization'], 'Bearer transient-secret');
      expect(response.statusCode, 200);
      expect(response.decodeBodyAsUtf8(), '{"ok":true}');
      expect(response.headers['content-type'], 'application/json');
      expect(response.bodyBytes, isA<List<int>>());
    });

    test('rejects redirects without following or retrying the request', () async {
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        return http.Response(
          '',
          307,
          headers: const {'location': 'http://other-origin.example.test/v1'},
        );
      });
      final transport = AiHttpTransport(client: client);
      addTearDown(transport.close);

      await expectLater(
        transport.post(
          uri: Uri.https('api.example.test', '/v1/chat'),
          headers: const {'authorization': 'Bearer do-not-forward'},
          bodyBytes: [1],
        ),
        throwsA(transportError('AI_HTTP_REDIRECT_REJECTED')),
      );
      expect(calls, 1);
    });

    test('rejects an oversized response body while streaming', () async {
      final client = MockClient((request) async => http.Response('12345', 200));
      final transport = AiHttpTransport(
        client: client,
        maxResponseBodyBytes: 4,
      );
      addTearDown(transport.close);

      await expectLater(
        transport.post(
          uri: Uri.https('api.example.test', '/v1/chat'),
          headers: const {},
          bodyBytes: [1],
        ),
        throwsA(transportError('AI_HTTP_RESPONSE_BODY_TOO_LARGE')),
      );
    });

    test('applies one total timeout to send plus response body and never retries', () async {
      final responseCompleter = Completer<http.Response>();
      var calls = 0;
      final client = MockClient((request) {
        calls++;
        return responseCompleter.future;
      });
      final transport = AiHttpTransport(
        client: client,
        requestTimeout: const Duration(milliseconds: 20),
      );
      addTearDown(transport.close);

      await expectLater(
        transport.post(
          uri: Uri.https('api.example.test', '/v1/chat'),
          headers: const {},
          bodyBytes: [1],
        ),
        throwsA(transportError('AI_HTTP_TIMEOUT')),
      );
      expect(calls, 1);
      responseCompleter.complete(http.Response('late', 200));
    });

    test('maps TLS failures to stable errors without retaining platform text', () async {
      final client = MockClient((request) async {
        throw const HandshakeException('sensitive platform detail');
      });
      final transport = AiHttpTransport(client: client);
      addTearDown(transport.close);

      try {
        await transport.post(
          uri: Uri.https('api.example.test', '/v1/chat'),
          headers: const {},
          bodyBytes: [1],
        );
        fail('Expected a TLS transport error');
      } on AiHttpTransportException catch (error) {
        expect(error.code, 'AI_HTTP_TLS_FAILED');
        expect(error.toString(), isNot(contains('sensitive platform detail')));
      }
    });


    test('bounds streamed response bytes and fails the consumer', () async {
      final client = _StreamedResponseClient((_) async => http.StreamedResponse(
            Stream<List<int>>.fromIterable([
              [1, 2, 3],
              [4, 5],
            ]),
            200,
          ));
      final transport = AiHttpTransport(
        client: client,
        maxResponseBodyBytes: 4,
      );
      addTearDown(transport.close);

      final response = await transport.postStream(
        uri: Uri.https('api.example.test', '/v1/chat'),
        headers: const {},
        bodyBytes: [1],
      );

      await expectLater(
        response.bodyStream.toList(),
        throwsA(transportError('AI_HTTP_RESPONSE_BODY_TOO_LARGE')),
      );
    });

    test('cancels upstream response before the body is listened to',
        () async {
      var upstreamCancelled = false;
      final upstream = StreamController<List<int>>(
        onCancel: () {
          upstreamCancelled = true;
        },
      );
      final transport = AiHttpTransport(
        client: _StreamedResponseClient((_) async => http.StreamedResponse(
              upstream.stream,
              200,
            )),
      );
      addTearDown(transport.close);

      final response = await transport.postStream(
        uri: Uri.https('api.example.test', '/v1/chat'),
        headers: const {},
        bodyBytes: [1],
      );

      await response.cancel();

      expect(upstreamCancelled, isTrue);
      await upstream.close();
    });
  });
}
