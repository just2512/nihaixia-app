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

/// Bounded HTTPS-only POST transport for future explicitly registered task
/// adapters. It does not implement provider protocols, SSE, retries, probes,
/// automatic redirects, or model fallback.
class AiHttpTransport {
  AiHttpTransport({
    http.Client? client,
    this.requestTimeout = const Duration(seconds: 30),
    this.maxRequestBodyBytes = 8 * 1024 * 1024,
    this.maxResponseBodyBytes = 8 * 1024 * 1024,
  }) : _client = client ?? http.Client() {
    if (requestTimeout <= Duration.zero ||
        maxRequestBodyBytes <= 0 ||
        maxResponseBodyBytes <= 0) {
      throw ArgumentError('AI_HTTP_TRANSPORT_LIMITS_INVALID');
    }
  }

  final http.Client _client;
  final Duration requestTimeout;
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

    final request = http.Request('POST', uri)
      ..followRedirects = false
      ..maxRedirects = 0
      ..headers.addAll(normalizedHeaders)
      ..bodyBytes = List<int>.of(bodyBytes);

    final stopwatch = Stopwatch()..start();
    try {
      final response = await _client
          .send(request)
          .timeout(requestTimeout);
      final remaining = requestTimeout - stopwatch.elapsed;
      if (remaining <= Duration.zero) {
        throw const AiHttpTransportException('AI_HTTP_TIMEOUT');
      }
      final responseBytes = await _readBounded(response.stream)
          .timeout(remaining);

      // Reject every redirect rather than following even same-origin
      // redirects. This guarantees that no caller-supplied credential header
      // can be forwarded to a different origin or downgraded endpoint.
      if (response.statusCode >= 300 && response.statusCode < 400) {
        throw const AiHttpTransportException('AI_HTTP_REDIRECT_REJECTED');
      }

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
