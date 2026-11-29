import 'dart:convert';

import '../models/ai_cloud_text_request.dart';
import '../models/ai_model_config.dart';
import '../models/ai_provider_config.dart';
import '../models/ai_task_model_selection.dart';
import 'ai_http_transport.dart';
import 'ai_model_gateway.dart';
import 'ai_openai_sse_parser.dart';
import 'ai_task_model_resolver.dart';

/// Stable provider failure only. Never retains or renders prompt, credential,
/// response body, server message or platform exception text.
class AiTokenRouterChatException implements Exception {
  const AiTokenRouterChatException(this.code);

  final String code;

  @override
  String toString() => 'AiTokenRouterChatException($code)';
}

/// Stage 3 text-only TokenRouter adapter for the exact selected DeepSeek model.
///
/// The Gateway resolves the selected configuration and reads the Vault secret
/// immediately before invoking this adapter. This adapter stores neither.
class AiTokenRouterChatAdapter implements AiModelTaskAdapter {
  AiTokenRouterChatAdapter({
    required AiHttpTransport transport,
    AiOpenAiSseParser parser = const AiOpenAiSseParser(),
  })  : _transport = transport,
        _parser = parser;

  static const providerId = 'tokenrouter';
  static const protocolIdentifier = 'openai-chat-completions-v1';
  static const modelIdentifier =
      'deepseek/deepseek-v4.1-flash-1017-free';
  static const _expectedHost = 'api.tokenrouter.com';
  static const _expectedPath = '/v1/chat/completions';

  final AiHttpTransport _transport;
  final AiOpenAiSseParser _parser;

  @override
  String get adapterId => providerId;

  @override
  String get protocolId => protocolIdentifier;

  @override
  Set<AiTaskKind> get supportedTasks =>
      const {AiTaskKind.textReasoning};

  @override
  Future<Object?> invoke({
    required AiResolvedTaskModel model,
    required Object request,
    String? credential,
  }) async {
    final config = model.modelConfig;
    final provider = model.provider;
    if (model.requestedTaskKind != AiTaskKind.textReasoning ||
        model.selectionMode != AiTaskModelSelectionMode.explicit ||
        config == null ||
        provider == null ||
        config.runtimeKind != AiRuntimeKind.cloud ||
        config.taskKind != AiTaskKind.textReasoning ||
        provider.providerId != providerId ||
        provider.protocolAdapterId != adapterId ||
        config.apiProtocolId != protocolId) {
      throw const AiTokenRouterChatException(
        'AI_TOKENROUTER_MODEL_CONTRACT_MISMATCH',
      );
    }
    if (config.modelIdentifier != modelIdentifier) {
      throw const AiTokenRouterChatException(
        'AI_TOKENROUTER_MODEL_UNSUPPORTED',
      );
    }
    if (config.contextWindowTokens == null ||
        config.maxOutputTokens == null ||
        config.contextWindowTokens! <= config.maxOutputTokens! ||
        config.maxOutputTokens! <= 0) {
      throw const AiTokenRouterChatException(
        'AI_TOKENROUTER_TOKEN_LIMITS_NOT_CONFIGURED',
      );
    }
    if (credential == null ||
        credential.trim().isEmpty ||
        credential.contains('\r') ||
        credential.contains('\n')) {
      throw const AiTokenRouterChatException('AI_CREDENTIAL_INVALID');
    }
    if (request is! AiCloudTextRequest) {
      throw const AiTokenRouterChatException(
        'AI_TOKENROUTER_REQUEST_TYPE_INVALID',
      );
    }

    final uri = _endpoint(provider);
    final body = utf8.encode(jsonEncode({
      'model': config.modelIdentifier,
      'messages': request.toOpenAiMessages(),
      'stream': true,
      // Use the explicit per-model output reservation. No character-to-token
      // estimate is made; exact input tokenization remains a separate contract.
      'max_tokens': config.maxOutputTokens,
    }));

    final AiHttpStreamingTransportResponse response;
    try {
      response = await _transport.postStream(
        uri: uri,
        headers: {
          'authorization': 'Bearer $credential',
          'accept': 'text/event-stream',
          'content-type': 'application/json',
        },
        bodyBytes: body,
      );
    } on AiHttpTransportException catch (error) {
      throw AiTokenRouterChatException(error.code);
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      await response.cancel();
      throw AiTokenRouterChatException(_httpFailureCode(response.statusCode));
    }

    final contentType = _header(response.headers, 'content-type');
    if (contentType == null ||
        contentType.split(';').first.trim().toLowerCase() !=
            'text/event-stream') {
      await response.cancel();
      throw const AiTokenRouterChatException(
        'AI_TOKENROUTER_CONTENT_TYPE_UNSUPPORTED',
      );
    }

    final answer = StringBuffer();
    var sawDone = false;
    var sawFinishReason = false;

    try {
      await for (final event in _parser.parse(response.bodyStream)) {
        if (event.eventType == 'error') {
          throw const AiTokenRouterChatException(
            'AI_TOKENROUTER_STREAM_ERROR_EVENT',
          );
        }
        final data = event.data.trim();
        if (data.isEmpty) continue;
        if (data == '[DONE]') {
          sawDone = true;
          break;
        }

        final Object? decoded;
        try {
          decoded = jsonDecode(data);
        } on FormatException {
          throw const AiTokenRouterChatException(
            'AI_TOKENROUTER_STREAM_JSON_INVALID',
          );
        }
        if (decoded is! Map || decoded.keys.any((key) => key is! String)) {
          throw const AiTokenRouterChatException(
            'AI_TOKENROUTER_STREAM_EVENT_INVALID',
          );
        }
        final payload = Map<String, Object?>.from(decoded);
        if (payload['error'] != null) {
          throw const AiTokenRouterChatException(
            'AI_TOKENROUTER_PROVIDER_STREAM_ERROR',
          );
        }

        final rawChoices = payload['choices'];
        if (rawChoices is! List) {
          // Some OpenAI-compatible streams send one final usage-only event.
          if (payload.containsKey('usage')) continue;
          throw const AiTokenRouterChatException(
            'AI_TOKENROUTER_STREAM_CHOICES_MISSING',
          );
        }
        if (rawChoices.isEmpty && payload.containsKey('usage')) continue;
        if (rawChoices.length != 1 || rawChoices.single is! Map) {
          throw const AiTokenRouterChatException(
            'AI_TOKENROUTER_STREAM_CHOICE_COUNT_INVALID',
          );
        }

        final choice = Map<String, Object?>.from(rawChoices.single as Map);
        final index = choice['index'];
        if (index != null && index != 0) {
          throw const AiTokenRouterChatException(
            'AI_TOKENROUTER_STREAM_CHOICE_INDEX_INVALID',
          );
        }

        final rawDelta = choice['delta'];
        if (rawDelta != null && rawDelta is! Map) {
          throw const AiTokenRouterChatException(
            'AI_TOKENROUTER_STREAM_DELTA_INVALID',
          );
        }
        final delta = rawDelta == null
            ? const <String, Object?>{}
            : Map<String, Object?>.from(rawDelta as Map);

        if (delta['tool_calls'] != null || delta['function_call'] != null) {
          throw const AiTokenRouterChatException(
            'AI_TOKENROUTER_TOOL_CALL_UNSUPPORTED',
          );
        }
        if (delta['refusal'] != null) {
          throw const AiTokenRouterChatException(
            'AI_TOKENROUTER_REFUSAL_UNSUPPORTED',
          );
        }
        if (sawFinishReason && delta['content'] != null) {
          throw const AiTokenRouterChatException(
            'AI_TOKENROUTER_STREAM_CONTENT_AFTER_FINISH',
          );
        }

        final content = delta['content'];
        if (content != null) {
          if (content is! String) {
            throw const AiTokenRouterChatException(
              'AI_TOKENROUTER_STREAM_CONTENT_INVALID',
            );
          }
          answer.write(content);
        }

        final finishReason = choice['finish_reason'];
        if (finishReason != null) {
          if (finishReason is! String) {
            throw const AiTokenRouterChatException(
              'AI_TOKENROUTER_FINISH_REASON_INVALID',
            );
          }
          switch (finishReason) {
            case 'stop':
              sawFinishReason = true;
              break;
            case 'length':
              throw const AiTokenRouterChatException(
                'AI_TOKENROUTER_OUTPUT_TRUNCATED',
              );
            case 'tool_calls':
            case 'function_call':
              throw const AiTokenRouterChatException(
                'AI_TOKENROUTER_TOOL_CALL_UNSUPPORTED',
              );
            case 'content_filter':
              throw const AiTokenRouterChatException(
                'AI_TOKENROUTER_OUTPUT_FILTERED',
              );
            default:
              throw const AiTokenRouterChatException(
                'AI_TOKENROUTER_FINISH_REASON_UNSUPPORTED',
              );
          }
        }
      }
    } on AiTokenRouterChatException {
      rethrow;
    } on AiOpenAiSseParserException catch (error) {
      throw AiTokenRouterChatException(error.code);
    } on AiHttpTransportException catch (error) {
      throw AiTokenRouterChatException(error.code);
    } on Object {
      throw const AiTokenRouterChatException(
        'AI_TOKENROUTER_STREAM_READ_FAILED',
      );
    }

    if (!sawDone || !sawFinishReason) {
      throw const AiTokenRouterChatException(
        'AI_TOKENROUTER_STREAM_INCOMPLETE',
      );
    }
    final result = answer.toString();
    if (result.trim().isEmpty) {
      throw const AiTokenRouterChatException('AI_TOKENROUTER_EMPTY_RESPONSE');
    }
    return result;
  }

  Uri _endpoint(AiProviderConfig provider) {
    final base = Uri.tryParse(provider.baseUrl);
    if (base == null ||
        base.scheme.toLowerCase() != 'https' ||
        base.host.toLowerCase() != _expectedHost ||
        (base.port != 443) ||
        base.userInfo.isNotEmpty ||
        base.hasQuery ||
        base.hasFragment ||
        base.path.replaceFirst(RegExp(r'/+$'), '') != '/v1') {
      throw const AiTokenRouterChatException(
        'AI_TOKENROUTER_BASE_URL_INVALID',
      );
    }
    return Uri(
      scheme: 'https',
      host: _expectedHost,
      path: _expectedPath,
    );
  }

  String _httpFailureCode(int statusCode) {
    if (statusCode == 401) return 'AI_TOKENROUTER_AUTH_REJECTED';
    if (statusCode == 403) return 'AI_TOKENROUTER_ACCESS_FORBIDDEN';
    if (statusCode == 429) return 'AI_TOKENROUTER_RATE_LIMITED';
    if (statusCode >= 500) return 'AI_TOKENROUTER_SERVER_ERROR';
    return 'AI_TOKENROUTER_HTTP_REJECTED';
  }

  String? _header(Map<String, String> headers, String name) {
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == name.toLowerCase()) return entry.value;
    }
    return null;
  }
}
