import 'dart:convert';

import '../models/ai_cloud_image_request.dart';
import '../models/ai_cloud_reasoning_consent.dart';
import '../models/ai_cloud_text_response.dart';
import '../models/ai_model_config.dart';
import '../models/ai_provider_config.dart';
import '../models/ai_task_model_selection.dart';
import 'ai_cloud_image_dispatch_request.dart';
import 'ai_http_transport.dart';
import 'ai_model_gateway.dart';
import 'ai_task_model_resolver.dart';
import 'ai_token_budget_policy.dart';

class AiOpenAiResponsesImageException extends AiModelGatewayException {
  const AiOpenAiResponsesImageException(String code) : super(code);

  @override
  String toString() => 'AiOpenAiResponsesImageException($code)';
}

class AiOpenAiResponsesImageUsage implements AiCloudTextUsage {
  const AiOpenAiResponsesImageUsage({
    this.promptTokens,
    this.completionTokens,
    this.totalTokens,
  });

  @override
  final int? promptTokens;
  @override
  final int? completionTokens;
  @override
  final int? totalTokens;
}

class AiCloudImageResponse {
  const AiCloudImageResponse({required this.content, this.usage});

  final String content;
  final AiOpenAiResponsesImageUsage? usage;
}

/// Protocol-specific image input adapter for OpenAI Responses v1.
/// Inherited text selection uses the exact configured model/provider/protocol;
/// no capability probe, model-name heuristic, provider switch or fallback occurs.
/// Any unsupported-media response is surfaced through a sanitized error code.
class AiOpenAiResponsesImageAdapter
    implements AiModelTaskAdapter, AiTokenBudgetEvidenceProvider {
  AiOpenAiResponsesImageAdapter({
    required AiHttpTransport transport,
    required Future<AiCloudReasoningConsent?> Function(AiProviderConfig provider)
        loadConsent,
  })  : _transport = transport,
        _loadConsent = loadConsent;

  static const String adapterIdentifier = 'openai-responses';
  static const String protocolIdentifier = 'openai-responses-v1';
  static const String _countPath = '/responses/input_tokens';
  static const String _responsePath = '/responses';

  final AiHttpTransport _transport;
  final Future<AiCloudReasoningConsent?> Function(AiProviderConfig provider)
      _loadConsent;

  @override
  String get adapterId => adapterIdentifier;

  @override
  String get protocolId => protocolIdentifier;

  @override
  Set<AiTaskKind> get supportedTasks =>
      const {AiTaskKind.imageUnderstanding};

  @override
  Future<AiTokenBudgetPreflight> preflight({
    required AiResolvedTaskModel model,
    required Object request,
    String? credential,
  }) async {
    final selected = _validate(model, request);
    await _requireCurrentImageConsent(selected.provider);
    final response = await _post(
      _endpoint(selected.provider, _countPath),
      _credential(credential),
      _payload(selected.model, selected.request),
    );
    _success(response);
    final body = _object(response);
    final count = body['input_tokens'];
    if (body['object'] != 'response.input_tokens' ||
        count is! int ||
        count < 0) {
      throw const AiOpenAiResponsesImageException(
        'AI_OPENAI_RESPONSES_IMAGE_TOKEN_COUNT_INVALID',
      );
    }
    return AiTokenBudgetPreflight(
      evidence: AiTokenCountEvidence(
        source: AiTokenCountSource.providerPreflight,
        modelConfigId: selected.model.modelConfigId,
        modelIdentifier: selected.model.modelIdentifier,
        providerId: selected.provider.providerId,
        promptTokens: count,
      ),
      protocolOverheadTokens: 0,
    );
  }

  @override
  Future<Object?> invoke({
    required AiResolvedTaskModel model,
    required Object request,
    String? credential,
  }) async {
    final selected = _validate(model, request);
    await _requireCurrentImageConsent(selected.provider);
    final payload = _payload(selected.model, selected.request)
      ..['max_output_tokens'] = selected.model.maxOutputTokens
      ..['store'] = false;
    final response = await _post(
      _endpoint(selected.provider, _responsePath),
      _credential(credential),
      payload,
    );
    _success(response);
    final body = _object(response);
    if (body['object'] != 'response') {
      throw const AiOpenAiResponsesImageException(
        'AI_OPENAI_RESPONSES_IMAGE_RESPONSE_INVALID',
      );
    }
    if (body['error'] != null) {
      throw const AiOpenAiResponsesImageException(
        'AI_OPENAI_RESPONSES_IMAGE_PROVIDER_ERROR',
      );
    }
    if (body['status'] != 'completed') {
      throw const AiOpenAiResponsesImageException(
        'AI_OPENAI_RESPONSES_IMAGE_OUTPUT_INCOMPLETE',
      );
    }
    final content = _text(body['output']);
    if (content.trim().isEmpty) {
      throw const AiOpenAiResponsesImageException(
        'AI_OPENAI_RESPONSES_IMAGE_EMPTY_OUTPUT',
      );
    }
    return AiCloudImageResponse(
      content: content,
      usage: _usage(body['usage']),
    );
  }

  Future<void> _requireCurrentImageConsent(
    AiProviderConfig provider,
  ) async {
    final AiCloudReasoningConsent? consent;
    try {
      consent = await _loadConsent(provider);
    } on Object {
      throw const AiOpenAiResponsesImageException(
        'AI_CLOUD_CONSENT_STATUS_UNKNOWN',
      );
    }
    if (consent == null ||
        consent.providerId != provider.providerId ||
        consent.confirmedProviderId != provider.providerId ||
        !consent.allowUserText ||
        !consent.allowUserImage) {
      throw const AiOpenAiResponsesImageException(
        'AI_CLOUD_IMAGE_SCOPE_NOT_AUTHORIZED',
      );
    }
  }

  _SelectedImageRequest _validate(
    AiResolvedTaskModel resolved,
    Object value,
  ) {
    if (value is! AiCloudImageDispatchRequest ||
        resolved.requestedTaskKind != AiTaskKind.imageUnderstanding) {
      throw const AiOpenAiResponsesImageException(
        'AI_OPENAI_RESPONSES_IMAGE_REQUEST_TASK_MISMATCH',
      );
    }
    if (!value.matches(resolved)) {
      throw const AiOpenAiResponsesImageException(
        'AI_PROVIDER_SELECTION_CHANGED',
      );
    }

    final config = resolved.modelConfig;
    final provider = resolved.provider;
    final explicitImageSelection =
        resolved.selectionMode == AiTaskModelSelectionMode.explicit &&
            config?.taskKind == AiTaskKind.imageUnderstanding;
    final inheritedTextSelection =
        resolved.selectionMode ==
                AiTaskModelSelectionMode.inheritTextReasoning &&
            config?.taskKind == AiTaskKind.textReasoning;
    if ((!explicitImageSelection && !inheritedTextSelection) ||
        config == null ||
        provider == null ||
        config.runtimeKind != AiRuntimeKind.cloud ||
        config.providerId != provider.providerId ||
        provider.protocolAdapterId != adapterId ||
        config.apiProtocolId != protocolId) {
      throw const AiOpenAiResponsesImageException(
        'AI_OPENAI_RESPONSES_IMAGE_MODEL_CONTRACT_MISMATCH',
      );
    }
    if (config.maxOutputTokens == null || config.maxOutputTokens! < 16) {
      throw const AiOpenAiResponsesImageException(
        'AI_OPENAI_RESPONSES_IMAGE_TOKEN_LIMITS_NOT_CONFIGURED',
      );
    }
    return _SelectedImageRequest(
      model: config,
      provider: provider,
      request: value.image,
    );
  }

  String _credential(String? value) {
    if (value == null ||
        value.trim().isEmpty ||
        value.contains('\r') ||
        value.contains('\n')) {
      throw const AiOpenAiResponsesImageException(
        'AI_CREDENTIAL_INVALID',
      );
    }
    return value;
  }

  Map<String, Object?> _payload(
    AiModelConfig model,
    AiCloudImageRequest request,
  ) {
    final content = <Map<String, Object?>>[
      {'type': 'input_text', 'text': request.prompt},
      {
        'type': 'input_image',
        'image_url':
            'data:' + request.mimeType + ';base64,' + base64Encode(request.bytes),
        'detail': 'auto',
      },
    ];
    return {
      'model': model.modelIdentifier,
      'input': [
        {'role': 'user', 'content': content},
      ],
    };
  }

  Uri _endpoint(AiProviderConfig provider, String path) {
    final base = Uri.tryParse(provider.baseUrl);
    if (base == null ||
        base.scheme.toLowerCase() != 'https' ||
        base.host.isEmpty ||
        base.userInfo.isNotEmpty ||
        base.hasQuery ||
        base.hasFragment) {
      throw const AiOpenAiResponsesImageException(
        'AI_OPENAI_RESPONSES_BASE_URL_INVALID',
      );
    }
    final basePath = base.path.replaceFirst(RegExp(r'/+$'), '');
    return base.replace(path: '$basePath$path');
  }

  Future<AiHttpTransportResponse> _post(
    Uri uri,
    String credential,
    Map<String, Object?> payload,
  ) async {
    try {
      return await _transport.post(
        uri: uri,
        headers: {
          'authorization': 'Bearer $credential',
          'accept': 'application/json',
          'content-type': 'application/json',
        },
        bodyBytes: utf8.encode(jsonEncode(payload)),
      );
    } on AiHttpTransportException catch (error) {
      throw AiOpenAiResponsesImageException(error.code);
    }
  }

  void _success(AiHttpTransportResponse response) {
    final status = response.statusCode;
    if (status >= 200 && status < 300) return;
    if (status == 401) {
      throw const AiOpenAiResponsesImageException(
        'AI_OPENAI_RESPONSES_AUTH_REJECTED',
      );
    }
    if (status == 403) {
      throw const AiOpenAiResponsesImageException(
        'AI_OPENAI_RESPONSES_ACCESS_FORBIDDEN',
      );
    }
    if (status == 429) {
      throw const AiOpenAiResponsesImageException(
        'AI_OPENAI_RESPONSES_RATE_LIMITED',
      );
    }
    if (status >= 500) {
      throw const AiOpenAiResponsesImageException(
        'AI_OPENAI_RESPONSES_SERVER_ERROR',
      );
    }
    final providerCode = _safeProviderErrorIdentifier(response);
    if (providerCode != null) {
      throw AiOpenAiResponsesImageException(
        'AI_OPENAI_RESPONSES_PROVIDER_REJECTED_$providerCode',
      );
    }
    throw const AiOpenAiResponsesImageException(
      'AI_OPENAI_RESPONSES_HTTP_REJECTED',
    );
  }

  String? _safeProviderErrorIdentifier(AiHttpTransportResponse response) {
    final contentType = _header(response.headers, 'content-type');
    if (contentType == null ||
        contentType.split(';').first.trim().toLowerCase() !=
            'application/json') {
      return null;
    }
    try {
      final decoded = jsonDecode(response.decodeBodyAsUtf8());
      if (decoded is! Map || decoded['error'] is! Map) return null;
      final error = decoded['error'] as Map;
      final raw = error['code'] is String && (error['code'] as String).isNotEmpty
          ? error['code'] as String
          : error['type'] is String
              ? error['type'] as String
              : null;
      if (raw == null ||
          !RegExp(r'^[A-Za-z0-9_.-]{1,64}$').hasMatch(raw)) {
        return null;
      }
      return raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]+'), '_');
    } on Object {
      return null;
    }
  }

  Map<String, Object?> _object(AiHttpTransportResponse response) {
    final type = _header(response.headers, 'content-type');
    if (type == null ||
        type.split(';').first.trim().toLowerCase() != 'application/json') {
      throw const AiOpenAiResponsesImageException(
        'AI_OPENAI_RESPONSES_IMAGE_RESPONSE_INVALID',
      );
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(response.decodeBodyAsUtf8());
    } on FormatException {
      throw const AiOpenAiResponsesImageException(
        'AI_OPENAI_RESPONSES_IMAGE_RESPONSE_INVALID',
      );
    }
    if (decoded is! Map || decoded.keys.any((key) => key is! String)) {
      throw const AiOpenAiResponsesImageException(
        'AI_OPENAI_RESPONSES_IMAGE_RESPONSE_INVALID',
      );
    }
    return Map<String, Object?>.from(decoded);
  }

  String _text(Object? raw) {
    if (raw is! List) {
      throw const AiOpenAiResponsesImageException(
        'AI_OPENAI_RESPONSES_IMAGE_OUTPUT_INVALID',
      );
    }
    final messages = <Map<String, Object?>>[];
    for (final value in raw) {
      if (value is! Map || value.keys.any((key) => key is! String)) {
        throw const AiOpenAiResponsesImageException(
          'AI_OPENAI_RESPONSES_IMAGE_OUTPUT_INVALID',
        );
      }
      final item = Map<String, Object?>.from(value);
      if (item['type'] == 'reasoning') continue;
      if (item['type'] != 'message') {
        throw const AiOpenAiResponsesImageException(
          'AI_OPENAI_RESPONSES_IMAGE_NON_TEXT_OUTPUT_UNSUPPORTED',
        );
      }
      messages.add(item);
    }
    if (messages.length != 1) {
      throw const AiOpenAiResponsesImageException(
        'AI_OPENAI_RESPONSES_IMAGE_OUTPUT_INVALID',
      );
    }
    final message = messages.single;
    final parts = message['content'];
    if (message['role'] != 'assistant' ||
        message['status'] != 'completed' ||
        parts is! List ||
        parts.isEmpty) {
      throw const AiOpenAiResponsesImageException(
        'AI_OPENAI_RESPONSES_IMAGE_OUTPUT_INVALID',
      );
    }
    final output = StringBuffer();
    for (final value in parts) {
      if (value is! Map || value.keys.any((key) => key is! String)) {
        throw const AiOpenAiResponsesImageException(
          'AI_OPENAI_RESPONSES_IMAGE_OUTPUT_INVALID',
        );
      }
      final part = Map<String, Object?>.from(value);
      if (part['type'] == 'refusal') {
        throw const AiOpenAiResponsesImageException(
          'AI_OPENAI_RESPONSES_REFUSAL',
        );
      }
      if (part['type'] != 'output_text' || part['text'] is! String) {
        throw const AiOpenAiResponsesImageException(
          'AI_OPENAI_RESPONSES_IMAGE_NON_TEXT_OUTPUT_UNSUPPORTED',
        );
      }
      output.write(part['text'] as String);
    }
    return output.toString();
  }

  AiOpenAiResponsesImageUsage? _usage(Object? raw) {
    if (raw is! Map || raw.keys.any((key) => key is! String)) return null;
    final map = Map<String, Object?>.from(raw);
    int? count(String key) {
      final value = map[key];
      return value is int && value >= 0 ? value : null;
    }

    final input = count('input_tokens');
    final output = count('output_tokens');
    final total = count('total_tokens');
    if (input == null || output == null || total != input + output) {
      return null;
    }
    return AiOpenAiResponsesImageUsage(
      promptTokens: input,
      completionTokens: output,
      totalTokens: total,
    );
  }

  String? _header(Map<String, String> headers, String name) {
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == name.toLowerCase()) return entry.value;
    }
    return null;
  }
}

class _SelectedImageRequest {
  const _SelectedImageRequest({
    required this.model,
    required this.provider,
    required this.request,
  });

  final AiModelConfig model;
  final AiProviderConfig provider;
  final AiCloudImageRequest request;
}
