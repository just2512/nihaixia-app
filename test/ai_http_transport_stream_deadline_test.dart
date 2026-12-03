import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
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

Matcher _transportError(String code) =>
    isA<AiHttpTransportException>().having(
      (error) => error.code,
      'code',
      code,
    );

void main() {
  group('AiHttpTransport streamed response deadline', () {
    test(
      'uses one total deadline despite progress and cancels upstream',
      () async {
        final upstreamCancelled = Completer<void>();
        late final StreamController<List<int>> upstream;
        Timer? chunkTimer;
        var emittedChunks = 0;

        upstream = StreamController<List<int>>(
          onListen: () {
            chunkTimer = Timer.periodic(
              const Duration(milliseconds: 10),
              (_) {
                emittedChunks++;
                upstream.add([1]);
              },
            );
          },
          onCancel: () {
            chunkTimer?.cancel();
            if (!upstreamCancelled.isCompleted) {
              upstreamCancelled.complete();
            }
          },
        );

        final transport = AiHttpTransport(
          client: _StreamedResponseClient(
            (_) async => http.StreamedResponse(upstream.stream, 200),
          ),
          requestTimeout: const Duration(milliseconds: 80),
          maxResponseBodyBytes: 1024,
        );
        addTearDown(() {
          chunkTimer?.cancel();
          transport.close();
        });

        final response = await transport.postStream(
          uri: Uri.https('api.example.test', '/v1/embeddings'),
          headers: const {},
          bodyBytes: '[{"input":"bounded"}]'.codeUnits,
        );

        await expectLater(
          response.bodyStream.toList(),
          throwsA(_transportError('AI_HTTP_TIMEOUT')),
        );
        await upstreamCancelled.future.timeout(
          const Duration(seconds: 1),
        );

        expect(emittedChunks, greaterThan(0));
      },
    );
  });
}
