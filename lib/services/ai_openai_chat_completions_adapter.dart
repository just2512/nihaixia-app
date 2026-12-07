import 'dart:convert';

import '../models/ai_cloud_text_request.dart';
import '../models/ai_cloud_text_response.dart';
import '../models/ai_model_config.dart';
import '../models/ai_provider_config.dart';
import '../models/ai_task_model_selection.dart';
import 'ai_http_transport.dart';
import 'ai_model_gateway.dart';
import 'ai_openai_sse_parser.dart';
import 'ai_task_model_resolver.dart';

/// Stable provider failure only. Never retains or renders prompt, credential,
/// response body, server message or platform exception text.
class AiOpenAiChatCompletionsException implements Exception {
  const AiOpenAiChatCompletionsException(this.code);

  final String code;

  @override
  String toString() => 'AiOpenAiChatCompletionsException($code)';
}

/// Provider-reported token usage. Missing fields remain null/UNKNOWN; no
/// character-based estimate is inferred when a provider omits usage.
class AiOpenAiChatCompletionsUsage implements AiCloudTextUsage {
  const AiOpenAiChatCompletionsUsage({
    this.promptTokens,
    this.completionTokens,
    this.totalTokens,
  });

  final int? promptTokens;
  final int? completionTokens;
  final int? totalTokens;
}

/// A validated text response plus optional provider-reported usage.
class AiOpenAiChatCompletionsResponse implements AiCloudTextCompletionResponse {
  const AiOpenAiChatCompletionsResponse({
    required this.content,
    this.usage,
  });

  final String content;
  final AiOpenAiChatCompletionsUsage? usage;
}

/// Provider-neutral text-only OpenAI Chat Completions protocol adapter.
///
/// The Gateway resolves the selected configuration and reads the Vault secret
/// immediately before invoking this adapter. This adapter stores neither.
class AiOpenAiChatCompletionsAdapter implements AiModelTaskAdapter {
  AiOpenAiChatCompletionsAdapter({
    required AiHttpTransport transport,
    AiOpenAiSseParser parser = const AiOpenAiSseParser(),
  })  : _transport = transport,
        _parser = parser;

  static const adapterIdentifier = 'openai-chat-completions';
  static const protocolIdentifier = 'openai-chat-completions-v1';
  static const _completionPath = '/chat/completions';

  final AiHttpTransport _transport;
  final AiOpenAiSseParser _parser;

  @override
  String get adapterId => adapterIdentifier;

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
        !config.enabled ||
        !provider.enabled ||
        config.providerId != provider.providerId ||
        provider.protocolAdapterId != adapterId ||
        config.apiProtocolId != protocolId) {
      throw const AiOpenAiChatCompletionsException(
        'AI_OPENAI_CHAT_MODEL_CONTRACT_MISMATCH',
      );
    }
    if (config.contextWindowTokens == null ||
        config.maxOutputTokens == null ||
        config.contextWindowTokens! <= config.maxOutputTokens! ||
        config.maxOutputTokens! <= 0) {
      throw const AiOpenAiChatCompletionsException(
        'AI_OPENAI_CHAT_TOKEN_LIMITS_NOT_CONFIGURED',
      );
    }
    if (credential == null ||
        credential.trim().isEmpty ||
        credential.contains('\r') ||
        credential.contains('\n')) {
      throw const AiOpenAiChatCompletionsException('AI_CREDENTIAL_INVALID');
    }
    if (request is! AiCloudTextRequest) {
      throw const AiOpenAiChatCompletionsException(
        'AI_OPENAI_CHAT_REQUEST_TYPE_INVALID',
      );
    }

    final uri = _endpoint(provider);
    final body = utf8.encode(jsonEncode({
      'model': config.modelIdentifier,
      'messages': request.toOpenAiMessages(),
      'stream': true,
      'n': 1,
      // Request post-hoc provider usage where supported. Missing or malformed
      // usage remains UNKNOWN; this never guesses from prompt characters.
      'stream_options': {'include_usage': true},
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
      throw AiOpenAiChatCompletionsException(error.code);
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      await response.cancel();
      throw AiOpenAiChatCompletionsException(_httpFailureCode(response.statusCode));
    }

    final contentType = _header(response.headers, 'content-type');
    if (contentType == null ||
        contentType.split(';').first.trim().toLowerCase() !=
            'text/event-stream') {
      await response.cancel();
      throw const AiOpenAiChatCompletionsException(
        'AI_OPENAI_CHAT_CONTENT_TYPE_UNSUPPORTED',
      );
    }

    final answer = StringBuffer();
    AiOpenAiChatCompletionsUsage? usage;
    var sawDone = false;
    var sawFinishReason = false;

    try {
      await for (final event in _parser.parse(response.bodyStream)) {
        if (event.eventType == 'error') {
          throw const AiOpenAiChatCompletionsException(
            'AI_OPENAI_CHAT_STREAM_ERROR_EVENT',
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
          throw const AiOpenAiChatCompletionsException(
            'AI_OPENAI_CHAT_STREAM_JSON_INVALID',
          );
        }
        if (decoded is! Map || decoded.keys.any((key) => key is! String)) {
          throw const AiOpenAiChatCompletionsException(
            'AI_OPENAI_CHAT_STREAM_EVENT_INVALID',
          );
        }
        final payload = Map<String, Object?>.from(decoded);
        if (payload.containsKey('usage')) {
          // A malformed final usage event invalidates provider statistics;
          // do not retain a stale count from an earlier chunk.
          usage = _parseUsage(payload['usage']);
        }
        if (payload['error'] != null) {
          throw const AiOpenAiChatCompletionsException(
            'AI_OPENAI_CHAT_PROVIDER_STREAM_ERROR',
          );
        }

        final rawChoices = payload['choices'];
        if (rawChoices is! List) {
          // Some OpenAI-compatible streams send one final usage-only event.
          if (payload.containsKey('usage')) continue;
          throw const AiOpenAiChatCompletionsException(
            'AI_OPENAI_CHAT_STREAM_CHOICES_MISSING',
          );
        }
        if (rawChoices.isEmpty && payload.containsKey('usage')) continue;
        if (rawChoices.length != 1 || rawChoices.single is! Map) {
          throw const AiOpenAiChatCompletionsException(
            'AI_OPENAI_CHAT_STREAM_CHOICE_COUNT_INVALID',
          );
        }

        final choice = Map<String, Object?>.from(rawChoices.single as Map);
        final index = choice['index'];
        if (index != null && index != 0) {
          throw const AiOpenAiChatCompletionsException(
            'AI_OPENAI_CHAT_STREAM_CHOICE_INDEX_INVALID',
          );
        }

        final rawDelta = choice['delta'];
        if (rawDelta != null && rawDelta is! Map) {
          throw const AiOpenAiChatCompletionsException(
            'AI_OPENAI_CHAT_STREAM_DELTA_INVALID',
          );
        }
        final delta = rawDelta == null
            ? const <String, Object?>{}
            : Map<String, Object?>.from(rawDelta as Map);

        if (delta['tool_calls'] != null || delta['function_call'] != null) {
          throw const AiOpenAiChatCompletionsException(
            'AI_OPENAI_CHAT_TOOL_CALL_UNSUPPORTED',
          );
        }
        if (delta['refusal'] != null) {
          throw const AiOpenAiChatCompletionsException(
            'AI_OPENAI_CHAT_REFUSAL_UNSUPPORTED',
          );
        }
        if (sawFinishReason && delta['content'] != null) {
          throw const AiOpenAiChatCompletionsException(
            'AI_OPENAI_CHAT_STREAM_CONTENT_AFTER_FINISH',
          );
        }

        final content = delta['content'];
        if (content != null) {
          if (content is! String) {
            throw const AiOpenAiChatCompletionsException(
              'AI_OPENAI_CHAT_STREAM_CONTENT_INVALID',
            );
          }
          answer.write(content);
        }

        final finishReason = choice['finish_reason'];
        if (finishReason != null) {
          if (finishReason is! String) {
            throw const AiOpenAiChatCompletionsException(
              'AI_OPENAI_CHAT_FINISH_REASON_INVALID',
            );
          }
          switch (finishReason) {
            case 'stop':
              sawFinishReason = true;
              break;
            case 'length':
              throw const AiOpenAiChatCompletionsException(
                'AI_OPENAI_CHAT_OUTPUT_TRUNCATED',
              );
            case 'tool_calls':
            case 'function_call':
              throw const AiOpenAiChatCompletionsException(
                'AI_OPENAI_CHAT_TOOL_CALL_UNSUPPORTED',
              );
            case 'content_filter':
              throw const AiOpenAiChatCompletionsException(
                'AI_OPENAI_CHAT_OUTPUT_FILTERED',
              );
            default:
              throw const AiOpenAiChatCompletionsException(
                'AI_OPENAI_CHAT_FINISH_REASON_UNSUPPORTED',
              );
          }
        }
      }
    } on AiOpenAiChatCompletionsException {
      rethrow;
    } on AiOpenAiSseParserException catch (error) {
      throw AiOpenAiChatCompletionsException(error.code);
    } on AiHttpTransportException catch (error) {
      throw AiOpenAiChatCompletionsException(error.code);
    } on Object {
      throw const AiOpenAiChatCompletionsException(
        'AI_OPENAI_CHAT_STREAM_READ_FAILED',
      );
    }

    if (!sawDone || !sawFinishReason) {
      throw const AiOpenAiChatCompletionsException(
        'AI_OPENAI_CHAT_STREAM_INCOMPLETE',
      );
    }
    final result = answer.toString();
    if (result.trim().isEmpty) {
      throw const AiOpenAiChatCompletionsException('AI_OPENAI_CHAT_EMPTY_RESPONSE');
    }
    return AiOpenAiChatCompletionsResponse(
      content: result,
      usage: usage,
    );
  }

  AiOpenAiChatCompletionsUsage? _parseUsage(Object? raw) {
    if (raw is! Map || raw.keys.any((key) => key is! String)) return null;
    final usage = Map<String, Object?>.from(raw);

    int? count(String key) {
      final value = usage[key];
      return value is int && value >= 0 ? value : null;
    }

    final promptTokens = count('prompt_tokens');
    final completionTokens = count('completion_tokens');
    final totalTokens = count('total_tokens');
    // Usage is an atomic provider-reported tuple. A partial or internally
    // inconsistent object is UNKNOWN; never expose misleading partial counts.
    if (promptTokens == null ||
        completionTokens == null ||
        totalTokens == null ||
        totalTokens < promptTokens ||
        totalTokens - promptTokens != completionTokens) {
      return null;
    }
    return AiOpenAiChatCompletionsUsage(
      promptTokens: promptTokens,
      completionTokens: completionTokens,
      totalTokens: totalTokens,
    );
  }

  Uri _endpoint(AiProviderConfig provider) {
    final base = Uri.tryParse(provider.baseUrl);
    if (base == null ||
        base.scheme.toLowerCase() != 'https' ||
        base.host.isEmpty ||
        base.userInfo.isNotEmpty ||
        base.hasQuery ||
        base.hasFragment) {
      throw const AiOpenAiChatCompletionsException(
        'AI_OPENAI_CHAT_BASE_URL_INVALID',
      );
    }
    final basePath = base.path.replaceFirst(RegExp(r'/+$'), '');
    final endpointPath = '$basePath$_completionPath';
    return base.replace(path: endpointPath);
  }

  String _httpFailureCode(int statusCode) {
    if (statusCode == 401) return 'AI_OPENAI_CHAT_AUTH_REJECTED';
    if (statusCode == 403) return 'AI_OPENAI_CHAT_ACCESS_FORBIDDEN';
    if (statusCode == 429) return 'AI_OPENAI_CHAT_RATE_LIMITED';
    if (statusCode >= 500) return 'AI_OPENAI_CHAT_SERVER_ERROR';
    return 'AI_OPENAI_CHAT_HTTP_REJECTED';
  }

  String? _header(Map<String, String> headers, String name) {
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == name.toLowerCase()) return entry.value;
    }
    return null;
  }
}
