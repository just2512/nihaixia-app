import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:nihaisha_app/models/ai_cloud_text_request.dart';
import 'package:nihaisha_app/models/ai_cloud_reasoning_consent.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_http_transport.dart';
import 'package:nihaisha_app/services/ai_openai_responses_adapter.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';
import 'package:nihaisha_app/services/ai_token_budget_policy.dart';

class _Client extends http.BaseClient {
  _Client(this.handler);
  final Future<http.StreamedResponse> Function(http.BaseRequest) handler;
  final requests=<http.Request>[];
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request as http.Request);
    return handler(request);
  }
  @override
  void close() {}
}
http.StreamedResponse _reply(Map<String,Object?> body) => http.StreamedResponse(
  Stream.value(utf8.encode(jsonEncode(body))),200,
  headers:const {'content-type':'application/json; charset=utf-8'},
);
AiResolvedTaskModel _model({String adapter='openai-responses',String protocol='openai-responses-v1',int? contextWindowTokens=128000}) {
  final provider=AiProviderConfig(
    providerId:'provider-a',displayName:'OpenAI fixture',
    protocolAdapterId:adapter,baseUrl:'https://api.openai.com/v1',
    credentialRef:'aicred:v1:opaque',
  );
  final config=AiModelConfig(
    modelConfigId:'model-a',displayName:'Model',
    taskKind:AiTaskKind.textReasoning,runtimeKind:AiRuntimeKind.cloud,
    modelIdentifier:'gpt-6.2-astra',providerId:provider.providerId,
    apiProtocolId:protocol,contextWindowTokens:contextWindowTokens,maxOutputTokens:2048,
  );
  return AiResolvedTaskModel(
    requestedTaskKind:AiTaskKind.textReasoning,
    selectionMode:AiTaskModelSelectionMode.explicit,
    modelConfig:config,provider:provider,credentialRef:provider.credentialRef,
  );
}
const _consent = AiCloudReasoningConsent(
  providerId: 'provider-a',
  confirmedProviderId: 'provider-a',
  allowUserText: true,
  allowSessionState: false,
  allowKnowledge: false,
);

AiOpenAiResponsesAdapter _adapter(_Client client, {
  Future<AiCloudReasoningConsent?> Function(AiProviderConfig provider)? loadConsent,
}) => AiOpenAiResponsesAdapter(
  transport: AiHttpTransport(client: client),
  loadConsent: loadConsent ?? (_) async => _consent,
);

AiCloudTextRequest _request()=>AiCloudTextRequest(
  authorization: const AiCloudTextRequestAuthorization(
    providerId: 'provider-a',
    allowUserText: true,
  ),
  messages:const [
  AiCloudTextMessage(role:AiCloudTextRole.system,content:'Only return App JSON.'),
  AiCloudTextMessage(role:AiCloudTextRole.user,content:'解释阴阳。'),
]);
void main() {
  group('AiOpenAiResponsesAdapter',() {
    test('uses the exact input_tokens endpoint and binds count to model',() async {
      final client=_Client((_) async=>_reply({'object':'response.input_tokens','input_tokens':37}));
      final adapter=_adapter(client);
      final result=await adapter.preflight(model:_model(),request:_request(),credential:'secret');
      final sent=client.requests.single;
      final body=jsonDecode(sent.body) as Map<String,Object?>;
      expect(sent.url.path,'/v1/responses/input_tokens');
      expect(sent.headers['authorization'],'Bearer secret');
      expect(body['model'],'gpt-6.2-astra');
      expect(body['instructions'],'Only return App JSON.');
      expect(body['input'],[{'role':'user','content':'解释阴阳。'}]);
      expect(body.containsKey('max_output_tokens'),isFalse);
      expect(result.evidence?.source,AiTokenCountSource.providerPreflight);
      expect(result.evidence?.providerId,'provider-a');
      expect(result.evidence?.modelConfigId,'model-a');
      expect(result.evidence?.promptTokens,37);
      expect(result.protocolOverheadTokens,0);
    });
    test('preflight and generation send the same counted input payload',() async {
      final bodies=<Map<String,Object?>>[], paths=<String>[];
      final client=_Client((request) async {
        final req=request as http.Request;
        bodies.add(jsonDecode(req.body) as Map<String,Object?>);
        paths.add(req.url.path);
        if(req.url.path.endsWith('/input_tokens')) return _reply({'object':'response.input_tokens','input_tokens':37});
        return _reply({
          'object':'response','status':'completed',
          'output':[{'type':'message','role':'assistant','status':'completed','content':[{'type':'output_text','text':'{"ok":true}'}]}],
          'usage':{'input_tokens':37,'output_tokens':8,'total_tokens':45},
        });
      });
      final adapter=_adapter(client);
      final model=_model(), request=_request();
      final counted=await adapter.preflight(model:model,request:request,credential:'secret');
      final result=await adapter.invoke(model:model,request:request,credential:'secret') as AiOpenAiResponsesResponse;
      final generated=Map<String,Object?>.from(bodies.last)..remove('max_output_tokens')..remove('store');
      expect(bodies.first,generated);
      expect(paths,['/v1/responses/input_tokens','/v1/responses']);
      expect(counted.evidence?.promptTokens,37);
      expect(result.content,'{"ok":true}');
      expect(result.usage?.totalTokens,45);
    });
    test('rejects credentials containing actual CR or LF before network', () async {
      final client = _Client(
        (_) async => _reply({
          'object': 'response.input_tokens',
          'input_tokens': 37,
        }),
      );
      final adapter = _adapter(client);
      const invalidCredentials = <String?>[
        null,
        '',
        '   ',
        'secret\rforged',
        'secret\nforged',
      ];

      for (final credential in invalidCredentials) {
        await expectLater(
          adapter.preflight(
            model: _model(),
            request: _request(),
            credential: credential,
          ),
          throwsA(
            isA<AiOpenAiResponsesException>().having(
              (error) => error.code,
              'code',
              'AI_CREDENTIAL_INVALID',
            ),
          ),
        );
        await expectLater(
          adapter.invoke(
            model: _model(),
            request: _request(),
            credential: credential,
          ),
          throwsA(
            isA<AiOpenAiResponsesException>().having(
              (error) => error.code,
              'code',
              'AI_CREDENTIAL_INVALID',
            ),
          ),
        );
      }

      expect(client.requests, isEmpty);
      client.close();
    });

    test('rejects Chat Completions selection without HTTP request',() async {
      final client=_Client((_) async=>_reply({'object':'response.input_tokens','input_tokens':37}));
      final adapter=_adapter(client);
      await expectLater(adapter.preflight(
        model:_model(adapter:'openai-chat-completions',protocol:'openai-chat-completions-v1'),
        request:_request(),credential:'secret',
      ),throwsA(isA<AiOpenAiResponsesException>().having((e)=>e.code,'code','AI_OPENAI_RESPONSES_MODEL_CONTRACT_MISMATCH')));
      expect(client.requests,isEmpty);
    });
    test('malformed count does not become evidence',() async {
      final client=_Client((_) async=>_reply({'object':'response.input_tokens','input_tokens':'37'}));
      final adapter=_adapter(client);
      await expectLater(adapter.preflight(model:_model(),request:_request(),credential:'secret'),
        throwsA(isA<AiOpenAiResponsesException>().having((e)=>e.code,'code','AI_OPENAI_RESPONSES_TOKEN_COUNT_INVALID')));
    });
    test('unsupported assistant history fails before network',() async {
      final client=_Client((_) async=>_reply({'object':'response.input_tokens','input_tokens':37}));
      final adapter=_adapter(client);
      final request = AiCloudTextRequest(
        authorization: const AiCloudTextRequestAuthorization(
          providerId: 'provider-a',
          allowUserText: true,
        ),
        messages: const [
          AiCloudTextMessage(role: AiCloudTextRole.user, content: 'first'),
          AiCloudTextMessage(role: AiCloudTextRole.assistant, content: 'prior'),
          AiCloudTextMessage(role: AiCloudTextRole.user, content: 'second'),
        ],
      );
      await expectLater(adapter.preflight(model:_model(),request:request,credential:'secret'),
        throwsA(isA<AiOpenAiResponsesException>().having((e)=>e.code,'code','AI_OPENAI_RESPONSES_ASSISTANT_HISTORY_UNSUPPORTED')));
      expect(client.requests,isEmpty);
    });
    test('tool output is rejected rather than executed',() async {
      final client=_Client((_) async=>_reply({'object':'response','status':'completed','output':[{'type':'function_call','name':'unsafe'}]}));
      final adapter=_adapter(client);
      await expectLater(adapter.invoke(model:_model(),request:_request(),credential:'secret'),
        throwsA(isA<AiOpenAiResponsesException>().having((e)=>e.code,'code','AI_OPENAI_RESPONSES_NON_TEXT_OUTPUT_UNSUPPORTED')));
    });
    test('preflight HTTP rejection exposes phase and status without provider body',() async {
      const providerBody = 'provider-response-secret';
      final client = _Client((_) async => http.StreamedResponse(
        Stream.value(utf8.encode(providerBody)),
        400,
        headers: const {'content-type': 'text/plain'},
      ));
      final adapter = _adapter(client);
      late AiOpenAiResponsesPreflightException failure;
      try {
        await adapter.preflight(
          model: _model(),
          request: _request(),
          credential: 'secret',
        );
        fail('Expected preflight HTTP rejection');
      } on AiOpenAiResponsesPreflightException catch (error) {
        failure = error;
      }
      expect(failure.code, 'AI_OPENAI_RESPONSES_TOKEN_COUNT_HTTP_REJECTED_400');
      expect(failure.toString(), isNot(contains(providerBody)));
      expect(client.requests, hasLength(1));
    });
    test('generation HTTP rejection exposes phase and status without provider body',() async {
      const providerBody = 'provider-response-secret';
      final client = _Client((_) async => http.StreamedResponse(
        Stream.value(utf8.encode(providerBody)),
        400,
        headers: const {'content-type': 'text/plain'},
      ));
      final adapter = _adapter(client);
      late AiOpenAiResponsesException failure;
      try {
        await adapter.invoke(
          model: _model(),
          request: _request(),
          credential: 'secret',
        );
        fail('Expected generation HTTP rejection');
      } on AiOpenAiResponsesException catch (error) {
        failure = error;
      }
      expect(
        failure.code,
        'AI_OPENAI_RESPONSES_GENERATION_HTTP_REJECTED_400',
      );
      expect(failure.toString(), isNot(contains(providerBody)));
      expect(client.requests, hasLength(1));
    });
    test('incomplete output fails closed',() async {
      final client=_Client((_) async=>_reply({'object':'response','status':'incomplete','output':[]}));
      final adapter=_adapter(client);
      await expectLater(adapter.invoke(model:_model(),request:_request(),credential:'secret'),
        throwsA(isA<AiOpenAiResponsesException>().having((e)=>e.code,'code','AI_OPENAI_RESPONSES_OUTPUT_INCOMPLETE')));
    });
    test('preflights and generates when Cloud context window is not configured',() async {
      final bodies=<Map<String,Object?>>[];
      final client=_Client((request) async {
        final req=request as http.Request;
        bodies.add(jsonDecode(req.body) as Map<String,Object?>);
        if(req.url.path.endsWith('/input_tokens')) {
          return _reply({'object':'response.input_tokens','input_tokens':37});
        }
        return _reply({
          'object':'response','status':'completed',
          'output':[{'type':'message','role':'assistant','status':'completed','content':[{'type':'output_text','text':'{"ok":true}'}]}],
        });
      });
      final adapter=_adapter(client);
      final model=_model(contextWindowTokens:null);
      final counted=await adapter.preflight(model:model,request:_request(),credential:'secret');
      final result=await adapter.invoke(model:model,request:_request(),credential:'secret') as AiOpenAiResponsesResponse;
      expect(counted.evidence?.promptTokens,37);
      expect(result.content,'{"ok":true}');
      expect(bodies, hasLength(2));
      expect(bodies.first['model'], 'gpt-6.2-astra');
      expect(bodies.last['max_output_tokens'], 2048);
    });
    test('joins multiple system instructions with real newlines',() async {
      final bodies=<Map<String,Object?>>[];
      final client=_Client((request) async {
        bodies.add(jsonDecode((request as http.Request).body) as Map<String,Object?>);
        return _reply({'object':'response.input_tokens','input_tokens':37});
      });
      final adapter=_adapter(client);
      final request = AiCloudTextRequest(
        authorization: const AiCloudTextRequestAuthorization(
          providerId: 'provider-a',
          allowUserText: true,
        ),
        messages: const [
          AiCloudTextMessage(role: AiCloudTextRole.system, content: 'first'),
          AiCloudTextMessage(role: AiCloudTextRole.system, content: 'second'),
          AiCloudTextMessage(role: AiCloudTextRole.user, content: 'question'),
        ],
      );
      await adapter.preflight(
        model: _model(),
        request: request,
        credential: 'secret',
      );
      expect(bodies.single['instructions'], 'first\n\nsecond');
    });
  });
}
