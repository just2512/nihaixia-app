import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// A transport failure with a stable code only. It never retains request
/// headers, credential values, response bodies, or platform exception text.
class AiHttpTransportException implements Exception {
  const AiHttpTransportException(this.code);

  final String code;

  @override
  String toString() => 'AiHttpTransportException($code)';
}

class AiHttpTransportResponse {
  AiHttpTransportResponse({
    required this.statusCode,
    required Map<String, String> headers,
    required List<int> bodyBytes,
  })  : headers = Map<String, String>.unmodifiable(headers),
        bodyBytes = List<int>.unmodifiable(bodyBytes);

  final int statusCode;
  final Map<String, String> headers;
  final List<int> bodyBytes;

  String decodeBodyAsUtf8() => utf8.decode(bodyBytes);
}

/// A bounded response stream. [cancel] aborts consumption of the underlying
/// HTTP response; no response body is retained by this object.
class AiHttpStreamingTransportResponse {
  AiHttpStreamingTransportResponse({
    required this.statusCode,
    required Map<String, String> headers,
    required this.bodyStream,
    required Future<void> Function() cancel,
  })  : headers = Map<String, String>.unmodifiable(headers),
        _cancel = cancel;

  final int statusCode;
  final Map<String, String> headers;
  final Stream<List<int>> bodyStream;
  final Future<void> Function() _cancel;

  Future<void> cancel() => _cancel();
}

/// Bounded HTTPS-only POST transport for explicitly registered task adapters.
///
/// It enforces the same origin, redirect, header, byte and total-deadline
/// boundaries for buffered and streaming requests. Streaming responses also
/// have an independent first-chunk/inter-chunk idle deadline. It does not retry,
/// probe, or fall back between providers.
class AiHttpTransport {
  AiHttpTransport({
    http.Client? client,
    this.requestTimeout = const Duration(seconds: 30),
    this.streamIdleTimeout = const Duration(seconds: 15),
    this.maxRequestBodyBytes = 8 * 1024 * 1024,
    this.maxResponseBodyBytes = 8 * 1024 * 1024,
  }) : _client = client ?? http.Client() {
    if (requestTimeout <= Duration.zero ||
        streamIdleTimeout <= Duration.zero ||
        maxRequestBodyBytes <= 0 ||
        maxResponseBodyBytes <= 0) {
      throw ArgumentError('AI_HTTP_TRANSPORT_LIMITS_INVALID');
    }
  }

  final http.Client _client;
  final Duration requestTimeout;
  final Duration streamIdleTimeout;
  final int maxRequestBodyBytes;
  final int maxResponseBodyBytes;

  static final RegExp _headerNamePattern =
      RegExp(r"^[A-Za-z0-9!#$%&'*+.^_|~-]+$");
  static const Set<String> _reservedHeaders = {
    'host',
    'content-length',
    'transfer-encoding',
    'connection',
    'proxy-authorization',
    'cookie',
    'set-cookie',
  };

  Future<AiHttpTransportResponse> post({
    required Uri uri,
    required Map<String, String> headers,
    required List<int> bodyBytes,
  }) async {
    final request = _buildRequest(
      uri: uri,
      headers: headers,
      bodyBytes: bodyBytes,
    );
    final stopwatch = Stopwatch()..start();
    try {
      final response = await _client.send(request).timeout(requestTimeout);
      final remaining = requestTimeout - stopwatch.elapsed;
      if (remaining <= Duration.zero) {
        await response.stream.listen((_) {}).cancel();
        throw const AiHttpTransportException('AI_HTTP_TIMEOUT');
      }
      if (response.statusCode >= 300 && response.statusCode < 400) {
        await response.stream.listen((_) {}).cancel();
        throw const AiHttpTransportException('AI_HTTP_REDIRECT_REJECTED');
      }
      final responseBytes =
          await _readBounded(response.stream).timeout(remaining);
      return AiHttpTransportResponse(
        statusCode: response.statusCode,
        headers: response.headers,
        bodyBytes: responseBytes,
      );
    } on AiHttpTransportException {
      rethrow;
    } on TimeoutException {
      throw const AiHttpTransportException('AI_HTTP_TIMEOUT');
    } on HandshakeException {
      throw const AiHttpTransportException('AI_HTTP_TLS_FAILED');
    } on SocketException {
      throw const AiHttpTransportException('AI_HTTP_NETWORK_FAILED');
    } on http.ClientException {
      throw const AiHttpTransportException('AI_HTTP_NETWORK_FAILED');
    } on Object {
      throw const AiHttpTransportException('AI_HTTP_REQUEST_FAILED');
    }
  }

  /// Sends one HTTPS POST and exposes its bounded response as a stream.
  ///
  /// A single timer covers request send plus the complete response stream;
  /// progress chunks do not extend the deadline. Cancelling the returned
  /// response cancels the underlying HTTP subscription.
  Future<AiHttpStreamingTransportResponse> postStream({
    required Uri uri,
    required Map<String, String> headers,
    required List<int> bodyBytes,
  }) async {
    final request = _buildRequest(
      uri: uri,
      headers: headers,
      bodyBytes: bodyBytes,
    );
    final stopwatch = Stopwatch()..start();
    final http.StreamedResponse response;
    try {
      response = await _client.send(request).timeout(requestTimeout);
    } on TimeoutException {
      throw const AiHttpTransportException('AI_HTTP_TIMEOUT');
    } on HandshakeException {
      throw const AiHttpTransportException('AI_HTTP_TLS_FAILED');
    } on SocketException {
      throw const AiHttpTransportException('AI_HTTP_NETWORK_FAILED');
    } on http.ClientException {
      throw const AiHttpTransportException('AI_HTTP_NETWORK_FAILED');
    } on Object {
      throw const AiHttpTransportException('AI_HTTP_REQUEST_FAILED');
    }

    if (response.statusCode >= 300 && response.statusCode < 400) {
      await response.stream.listen((_) {}).cancel();
      throw const AiHttpTransportException('AI_HTTP_REDIRECT_REJECTED');
    }

    final remaining = requestTimeout - stopwatch.elapsed;
    if (remaining <= Duration.zero) {
      await response.stream.listen((_) {}).cancel();
      throw const AiHttpTransportException('AI_HTTP_TIMEOUT');
    }

    final controller = StreamController<List<int>>();
    StreamSubscription<List<int>>? subscription;
    Timer? deadline;
    Timer? idleDeadline;
    var receivedBytes = 0;
    var terminated = false;

    void closeWithError(String code) {
      if (terminated) return;
      terminated = true;
      deadline?.cancel();
      idleDeadline?.cancel();
      final current = subscription;
      if (current != null) unawaited(current.cancel());
      if (!controller.isClosed) {
        controller.addError(AiHttpTransportException(code));
        unawaited(controller.close());
      }
    }

    void resetIdleDeadline() {
      idleDeadline?.cancel();
      if (!terminated) {
        idleDeadline = Timer(
          streamIdleTimeout,
          () => closeWithError('AI_HTTP_STREAM_IDLE_TIMEOUT'),
        );
      }
    }

    subscription = response.stream.listen(
      (chunk) {
        if (terminated) return;
        receivedBytes += chunk.length;
        if (receivedBytes > maxResponseBodyBytes) {
          closeWithError('AI_HTTP_RESPONSE_BODY_TOO_LARGE');
          return;
        }
        resetIdleDeadline();
        controller.add(List<int>.unmodifiable(chunk));
      },
      onError: (Object error, StackTrace stackTrace) {
        closeWithError(_streamFailureCode(error));
      },
      onDone: () {
        if (terminated) return;
        terminated = true;
        deadline?.cancel();
        idleDeadline?.cancel();
        unawaited(controller.close());
      },
      cancelOnError: true,
    );

    if (terminated) {
      unawaited(subscription.cancel());
    } else {
      deadline = Timer(
        remaining,
        () => closeWithError('AI_HTTP_TIMEOUT'),
      );
      resetIdleDeadline();
    }

    Future<void> cancel() async {
      if (terminated) return;
      terminated = true;
      deadline?.cancel();
      idleDeadline?.cancel();
      await subscription?.cancel();
      // The caller may cancel before ever listening to bodyStream (for
      // example, when the status code or Content-Type is rejected). Waiting
      // for StreamController.close() would then wait for an event that no
      // listener can consume. Abort the upstream response synchronously and
      // close the wrapper without making cancellation depend on a consumer.
      if (!controller.isClosed) unawaited(controller.close());
    }

    controller.onCancel = cancel;

    return AiHttpStreamingTransportResponse(
      statusCode: response.statusCode,
      headers: response.headers,
      bodyStream: controller.stream,
      cancel: cancel,
    );
  }

  http.Request _buildRequest({
    required Uri uri,
    required Map<String, String> headers,
    required List<int> bodyBytes,
  }) {
    _validateUri(uri);
    if (bodyBytes.length > maxRequestBodyBytes) {
      throw const AiHttpTransportException(
        'AI_HTTP_REQUEST_BODY_TOO_LARGE',
      );
    }

    final normalizedHeaders = <String, String>{};
    for (final entry in headers.entries) {
      final name = entry.key;
      final lowerName = name.toLowerCase();
      if (!_headerNamePattern.hasMatch(name) ||
          _reservedHeaders.contains(lowerName) ||
          normalizedHeaders.containsKey(lowerName) ||
          entry.value.contains('\r') ||
          entry.value.contains('\n')) {
        throw const AiHttpTransportException('AI_HTTP_HEADER_INVALID');
      }
      normalizedHeaders[lowerName] = entry.value;
    }
    normalizedHeaders.putIfAbsent('accept', () => 'application/json');
    normalizedHeaders.putIfAbsent('content-type', () => 'application/json');

    return http.Request('POST', uri)
      ..followRedirects = false
      ..maxRedirects = 0
      ..headers.addAll(normalizedHeaders)
      ..bodyBytes = List<int>.of(bodyBytes);
  }

  String _streamFailureCode(Object error) {
    if (error is AiHttpTransportException) return error.code;
    if (error is TimeoutException) return 'AI_HTTP_TIMEOUT';
    if (error is HandshakeException) return 'AI_HTTP_TLS_FAILED';
    if (error is SocketException || error is http.ClientException) {
      return 'AI_HTTP_NETWORK_FAILED';
    }
    return 'AI_HTTP_RESPONSE_STREAM_FAILED';
  }

  Future<List<int>> _readBounded(Stream<List<int>> stream) async {
    final builder = BytesBuilder(copy: false);
    var received = 0;
    await for (final chunk in stream) {
      received += chunk.length;
      if (received > maxResponseBodyBytes) {
        throw const AiHttpTransportException(
          'AI_HTTP_RESPONSE_BODY_TOO_LARGE',
        );
      }
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  void _validateUri(Uri uri) {
    if (uri.scheme.toLowerCase() != 'https' || uri.host.isEmpty) {
      throw const AiHttpTransportException('AI_HTTP_HTTPS_REQUIRED');
    }
    if (uri.userInfo.isNotEmpty || uri.hasFragment) {
      throw const AiHttpTransportException('AI_HTTP_URL_INVALID');
    }
  }

  void close() => _client.close();
}
