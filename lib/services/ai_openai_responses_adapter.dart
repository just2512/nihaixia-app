import 'dart:convert';
import '../models/ai_cloud_text_request.dart';
import '../models/ai_cloud_reasoning_consent.dart';
import '../models/ai_cloud_text_response.dart';
import '../models/ai_model_config.dart';
import '../models/ai_provider_config.dart';
import '../models/ai_task_model_selection.dart';
import 'ai_http_transport.dart';
import 'ai_model_gateway.dart';
import 'ai_task_model_resolver.dart';
import 'ai_token_budget_policy.dart';

class AiOpenAiResponsesException implements Exception {
  const AiOpenAiResponsesException(this.code);
  final String code;
  @override
  String toString() => 'AiOpenAiResponsesException($code)';
}

/// A sanitized failure from the remote Responses token-count exchange only.
/// Local contract, request, consent and credential errors are not Provider
/// preflight outcomes and must remain fail-closed at the Gateway boundary.
class AiOpenAiResponsesPreflightException
    extends AiOpenAiResponsesException
    implements AiTokenBudgetPreflightFailure {
  const AiOpenAiResponsesPreflightException(super.code);
}

/// Generation response usage is reporting only; preflight uses count endpoint.
class AiOpenAiResponsesUsage implements AiCloudTextUsage {
  const AiOpenAiResponsesUsage({this.promptTokens,this.completionTokens,this.totalTokens});
  @override
  final int? promptTokens;
  @override
  final int? completionTokens;
  @override
  final int? totalTokens;
}

class AiOpenAiResponsesResponse implements AiCloudTextCompletionResponse {
  const AiOpenAiResponsesResponse({required this.content,this.usage});
  @override
  final String content;
  @override
  final AiOpenAiResponsesUsage? usage;
}

/// Text-only explicit Responses protocol and matching exact input-token counter.
/// Register this instance as both Gateway adapter and token evidence provider.
class AiOpenAiResponsesAdapter implements AiModelTaskAdapter, AiTokenBudgetEvidenceProvider {
  AiOpenAiResponsesAdapter({
    required AiHttpTransport transport,
    required Future<AiCloudReasoningConsent?> Function(AiProviderConfig provider)
        loadConsent,
  }) : _transport = transport,
       _loadConsent = loadConsent;
  static const adapterIdentifier='openai-responses';
  static const protocolIdentifier='openai-responses-v1';
  static const _countPath='/responses/input_tokens';
  static const _responsePath='/responses';
  final AiHttpTransport _transport;
  final Future<AiCloudReasoningConsent?> Function(AiProviderConfig provider)
      _loadConsent;
  @override String get adapterId=>adapterIdentifier;
  @override String get protocolId=>protocolIdentifier;
  @override Set<AiTaskKind> get supportedTasks=>const {AiTaskKind.textReasoning};

  @override
  Future<AiTokenBudgetPreflight> preflight({required AiResolvedTaskModel model,required Object request,String? credential}) async {
    final selected = _validate(model);
    final cloudRequest = _request(request);
    await _requireCurrentConsent(selected.$2, cloudRequest);
    final token = _credential(credential);
    // Validate the local request contract before entering the remote
    // preflight error boundary. Local shape errors must remain ordinary
    // adapter errors and normalize to TOKEN_BUDGET_UNKNOWN at the Gateway.
    final payload = _payload(selected.$1, cloudRequest);
    final AiHttpTransportResponse response;
    final Map<String, Object?> body;
    final int count;
    try {
      response = await _post(
        _endpoint(selected.$2, _countPath),
        token,
        payload,
      );
      _success(response, phase: 'TOKEN_COUNT');
      body = _object(response, 'AI_OPENAI_RESPONSES_TOKEN_COUNT_INVALID');
      final rawCount = body['input_tokens'];
      if (body['object'] != 'response.input_tokens' ||
          rawCount is! int ||
          rawCount < 0) {
        throw const AiOpenAiResponsesException(
          'AI_OPENAI_RESPONSES_TOKEN_COUNT_INVALID',
        );
      }
      count = rawCount;
    } on AiOpenAiResponsesException catch (error) {
      throw AiOpenAiResponsesPreflightException(error.code);
    }
    return AiTokenBudgetPreflight(
      evidence:AiTokenCountEvidence(
        source:AiTokenCountSource.providerPreflight,
        modelConfigId:selected.$1.modelConfigId,
        modelIdentifier:selected.$1.modelIdentifier,
        providerId:selected.$2.providerId,
        promptTokens:count,
      ),
      protocolOverheadTokens:0,
    );
  }

  @override
  Future<Object?> invoke({required AiResolvedTaskModel model,required Object request,String? credential}) async {
    final selected = _validate(model);
    final cloudRequest = _request(request);
    await _requireCurrentConsent(selected.$2, cloudRequest);
    final token = _credential(credential);
    final payload = _payload(selected.$1, cloudRequest)
      ..['max_output_tokens']=selected.$1.maxOutputTokens
      ..['store']=false;
    final response=await _post(_endpoint(selected.$2,_responsePath),token,payload);
    _success(response, phase: 'GENERATION');
    final body=_object(response,'AI_OPENAI_RESPONSES_RESPONSE_INVALID');
    if(body['object']!='response') throw const AiOpenAiResponsesException('AI_OPENAI_RESPONSES_RESPONSE_INVALID');
    if(body['error']!=null) throw const AiOpenAiResponsesException('AI_OPENAI_RESPONSES_PROVIDER_ERROR');
    if(body['status']!='completed') throw const AiOpenAiResponsesException('AI_OPENAI_RESPONSES_OUTPUT_INCOMPLETE');
    final text=_text(body['output']);
    if(text.trim().isEmpty) throw const AiOpenAiResponsesException('AI_OPENAI_RESPONSES_EMPTY_OUTPUT');
    return AiOpenAiResponsesResponse(content:text,usage:_usage(body['usage']));
  }

  (AiModelConfig,AiProviderConfig) _validate(AiResolvedTaskModel model) {
    final config=model.modelConfig, provider=model.provider;
    if(model.requestedTaskKind!=AiTaskKind.textReasoning||
      model.selectionMode!=AiTaskModelSelectionMode.explicit||
      config==null||provider==null||
      config.runtimeKind!=AiRuntimeKind.cloud||
      config.taskKind!=AiTaskKind.textReasoning||
      config.providerId!=provider.providerId||
      provider.protocolAdapterId!=adapterId||
      config.apiProtocolId!=protocolId) {
      throw const AiOpenAiResponsesException('AI_OPENAI_RESPONSES_MODEL_CONTRACT_MISMATCH');
    }
    if(config.contextWindowTokens==null||config.maxOutputTokens==null||
      config.maxOutputTokens!<16||config.contextWindowTokens!<=config.maxOutputTokens!) {
      throw const AiOpenAiResponsesException('AI_OPENAI_RESPONSES_TOKEN_LIMITS_NOT_CONFIGURED');
    }
    return (config,provider);
  }

  AiCloudTextRequest _request(Object value) {
    if(value is! AiCloudTextRequest) throw const AiOpenAiResponsesException('AI_OPENAI_RESPONSES_REQUEST_TYPE_INVALID');
    return value;
  }

  Future<void> _requireCurrentConsent(
    AiProviderConfig provider,
    AiCloudTextRequest request,
  ) async {
    final scope = request.authorization;
    if (scope == null ||
        scope.providerId != provider.providerId ||
        !scope.allowUserText) {
      throw const AiOpenAiResponsesException(
        'AI_CLOUD_REQUEST_AUTHORIZATION_INVALID',
      );
    }

    final AiCloudReasoningConsent? consent;
    try {
      consent = await _loadConsent(provider);
    } on Object {
      throw const AiOpenAiResponsesException(
        'AI_CLOUD_CONSENT_STATUS_UNKNOWN',
      );
    }
    if (consent == null) {
      throw const AiOpenAiResponsesException('AI_CLOUD_CONSENT_REQUIRED');
    }
    if (consent.providerId != provider.providerId ||
        consent.confirmedProviderId != provider.providerId) {
      throw const AiOpenAiResponsesException(
        'AI_CLOUD_PROVIDER_CONSENT_MISMATCH',
      );
    }
    if (!consent.allowUserText) {
      throw const AiOpenAiResponsesException(
        'AI_CLOUD_USER_TEXT_SCOPE_NOT_AUTHORIZED',
      );
    }
    if (scope.allowSessionState && !consent.allowSessionState) {
      throw const AiOpenAiResponsesException(
        'AI_CLOUD_SESSION_STATE_SCOPE_NOT_AUTHORIZED',
      );
    }
    if (scope.allowKnowledge && !consent.allowKnowledge) {
      throw const AiOpenAiResponsesException(
        'AI_CLOUD_KNOWLEDGE_SCOPE_NOT_AUTHORIZED',
      );
    }
  }

  String _credential(String? value) {
    if (value == null ||
        value.trim().isEmpty ||
        value.contains('\r') ||
        value.contains('\n')) {
      throw const AiOpenAiResponsesException('AI_CREDENTIAL_INVALID');
    }
    return value;
  }

  Map<String,Object?> _payload(AiModelConfig config,AiCloudTextRequest request) {
    final instructions=<String>[], input=<Map<String,Object?>>[];
    var sawInput=false;
    for(final message in request.messages) {
      switch(message.role) {
        case AiCloudTextRole.system:
          if(sawInput) throw const AiOpenAiResponsesException('AI_OPENAI_RESPONSES_SYSTEM_MESSAGE_POSITION_UNSUPPORTED');
          instructions.add(message.content);
          break;
        case AiCloudTextRole.user:
          sawInput=true;
          input.add({'role':'user','content':message.content});
          break;
        case AiCloudTextRole.assistant:
          throw const AiOpenAiResponsesException('AI_OPENAI_RESPONSES_ASSISTANT_HISTORY_UNSUPPORTED');
      }
    }
    if(input.isEmpty) throw const AiOpenAiResponsesException('AI_OPENAI_RESPONSES_USER_INPUT_REQUIRED');
    final result=<String,Object?>{'model':config.modelIdentifier,'input':input};
    if(instructions.isNotEmpty) result['instructions']=instructions.join('\\n\\n');
    return result;
  }

  Future<AiHttpTransportResponse> _post(Uri uri,String credential,Map<String,Object?> payload) async {
    try {
      return await _transport.post(
        uri:uri,
        headers:{'authorization':'Bearer $credential','accept':'application/json','content-type':'application/json'},
        bodyBytes:utf8.encode(jsonEncode(payload)),
      );
    } on AiHttpTransportException catch(error) {
      throw AiOpenAiResponsesException(error.code);
    }
  }

  Uri _endpoint(AiProviderConfig provider,String path) {
    final base=Uri.tryParse(provider.baseUrl);
    if(base==null||base.scheme.toLowerCase()!='https'||base.host.isEmpty||
      base.userInfo.isNotEmpty||base.hasQuery||base.hasFragment) {
      throw const AiOpenAiResponsesException('AI_OPENAI_RESPONSES_BASE_URL_INVALID');
    }
    final basePath=base.path.replaceFirst(RegExp(r'/+$'),'');
    return base.replace(path:'$basePath$path');
  }

  void _success(AiHttpTransportResponse response, {required String phase}) {
    final status=response.statusCode;
    if(status>=200&&status<300) return;
    if(status==401) throw const AiOpenAiResponsesException('AI_OPENAI_RESPONSES_AUTH_REJECTED');
    if(status==403) throw const AiOpenAiResponsesException('AI_OPENAI_RESPONSES_ACCESS_FORBIDDEN');
    if(status==429) throw const AiOpenAiResponsesException('AI_OPENAI_RESPONSES_RATE_LIMITED');
    if(status>=500) throw const AiOpenAiResponsesException('AI_OPENAI_RESPONSES_SERVER_ERROR');
    // Keep only the operation phase and numeric HTTP status. Never include the
    // provider response body, headers, request payload or credential.
    throw AiOpenAiResponsesException(
      'AI_OPENAI_RESPONSES_${phase}_HTTP_REJECTED_$status',
    );
  }

  Map<String,Object?> _object(AiHttpTransportResponse response,String code) {
    final type=_header(response.headers,'content-type');
    if(type==null||type.split(';').first.trim().toLowerCase()!='application/json') {
      throw AiOpenAiResponsesException(code);
    }
    final Object? value;
    try { value=jsonDecode(response.decodeBodyAsUtf8()); }
    on FormatException { throw AiOpenAiResponsesException(code); }
    if(value is! Map||value.keys.any((key)=>key is! String)) throw AiOpenAiResponsesException(code);
    return Map<String,Object?>.from(value);
  }

  String _text(Object? raw) {
    if(raw is! List) throw const AiOpenAiResponsesException('AI_OPENAI_RESPONSES_OUTPUT_INVALID');
    final messages=<Map<String,Object?>>[];
    for(final value in raw) {
      if(value is! Map||value.keys.any((key)=>key is! String)) throw const AiOpenAiResponsesException('AI_OPENAI_RESPONSES_OUTPUT_INVALID');
      final item=Map<String,Object?>.from(value);
      if(item['type']=='reasoning') continue;
      if(item['type']!='message') throw const AiOpenAiResponsesException('AI_OPENAI_RESPONSES_NON_TEXT_OUTPUT_UNSUPPORTED');
      messages.add(item);
    }
    if(messages.length!=1) throw const AiOpenAiResponsesException('AI_OPENAI_RESPONSES_OUTPUT_INVALID');
    final message=messages.single, parts=message['content'];
    if(message['role']!='assistant'||message['status']!='completed'||parts is! List||parts.isEmpty) {
      throw const AiOpenAiResponsesException('AI_OPENAI_RESPONSES_OUTPUT_INVALID');
    }
    final output=StringBuffer();
    for(final value in parts) {
      if(value is! Map||value.keys.any((key)=>key is! String)) throw const AiOpenAiResponsesException('AI_OPENAI_RESPONSES_OUTPUT_INVALID');
      final part=Map<String,Object?>.from(value);
      if(part['type']=='refusal') throw const AiOpenAiResponsesException('AI_OPENAI_RESPONSES_REFUSAL');
      if(part['type']!='output_text'||part['text'] is! String) throw const AiOpenAiResponsesException('AI_OPENAI_RESPONSES_NON_TEXT_OUTPUT_UNSUPPORTED');
      output.write(part['text'] as String);
    }
    return output.toString();
  }

  AiOpenAiResponsesUsage? _usage(Object? raw) {
    if(raw is! Map||raw.keys.any((key)=>key is! String)) return null;
    final map=Map<String,Object?>.from(raw);
    int? count(String key) { final value=map[key]; return value is int&&value>=0?value:null; }
    final input=count('input_tokens'), output=count('output_tokens'), total=count('total_tokens');
    if(input==null||output==null||total!=input+output) return null;
    return AiOpenAiResponsesUsage(promptTokens:input,completionTokens:output,totalTokens:total);
  }

  String? _header(Map<String,String> headers,String name) {
    for(final entry in headers.entries) { if(entry.key.toLowerCase()==name.toLowerCase()) return entry.value; }
    return null;
  }
}
