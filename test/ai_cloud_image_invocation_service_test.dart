import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/ai_cloud_image_request.dart';
import 'package:nihaisha_app/models/ai_cloud_reasoning_consent.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_cloud_image_dispatch_request.dart';
import 'package:nihaisha_app/services/ai_cloud_image_invocation_service.dart';
import 'package:nihaisha_app/services/ai_model_gateway.dart';
import 'package:nihaisha_app/services/ai_openai_responses_image_adapter.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';

AiResolvedTaskModel _resolved({
  AiTaskKind modelTask = AiTaskKind.imageUnderstanding,
  AiRuntimeKind runtime = AiRuntimeKind.cloud,
  AiTaskModelSelectionMode selection =
      AiTaskModelSelectionMode.explicit,
}) {
  final provider = AiProviderConfig(
    providerId: 'provider-a',
    displayName: 'Provider A',
    protocolAdapterId: 'openai-responses',
    baseUrl: 'https://provider.example.test/v1',
  );
  final model = AiModelConfig(
    modelConfigId: 'model-a',
    displayName: 'Model A',
    taskKind: modelTask,
    runtimeKind: runtime,
    modelIdentifier: 'model-identifier',
    providerId: runtime == AiRuntimeKind.cloud ? provider.providerId : null,
    localAssetId: runtime == AiRuntimeKind.local ? 'local-asset' : null,
    apiProtocolId:
        runtime == AiRuntimeKind.cloud ? 'openai-responses-v1' : null,
    contextWindowTokens: 8192,
    maxOutputTokens: 512,
  );
  return AiResolvedTaskModel(
    requestedTaskKind: AiTaskKind.imageUnderstanding,
    selectionMode: selection,
    modelConfig: model,
    provider: runtime == AiRuntimeKind.cloud ? provider : null,
  );
}

AiCloudImageRequest _image() => AiCloudImageRequest(
      prompt: 'Describe image.',
      imageBytes: const [0xff, 0xd8, 0xff],
      mimeType: 'image/jpeg',
    );

AiCloudReasoningConsent _consent({
  bool text = true,
  bool image = false,
  String provider = 'provider-a',
}) =>
    AiCloudReasoningConsent(
      providerId: provider,
      confirmedProviderId: provider,
      allowUserText: text,
      allowSessionState: false,
      allowKnowledge: false,
      allowUserImage: image,
    );

void main() {
  group('AiCloudImageInvocationService', () {
    test('requires provider-bound image scope before dispatch', () async {
      var gatewayCalls = 0;
      final service = AiCloudImageInvocationService(
        resolveTask: (_) async => _resolved(),
        loadConsent: (_) async => _consent(),
        invokeGateway: ({
          required taskKind,
          required request,
          expectedProviderId,
          expectedModelConfigId,
        }) async {
          gatewayCalls++;
          return const AiCloudImageResponse(content: 'should-not-run');
        },
      );

      await expectLater(
        service.dispatchImage(_image()),
        throwsA(isA<AiCloudImageInvocationException>().having(
          (error) => error.code,
          'code',
          'AI_CLOUD_IMAGE_SCOPE_NOT_AUTHORIZED',
        )),
      );
      expect(gatewayCalls, 0);
    });

    test('text grant is also required; image scope alone is insufficient',
        () async {
      var gatewayCalls = 0;
      final service = AiCloudImageInvocationService(
        resolveTask: (_) async => _resolved(),
        loadConsent: (_) async => _consent(text: false, image: true),
        invokeGateway: ({
          required taskKind,
          required request,
          expectedProviderId,
          expectedModelConfigId,
        }) async {
          gatewayCalls++;
          return const AiCloudImageResponse(content: 'unexpected');
        },
      );

      await expectLater(
        service.dispatchImage(_image()),
        throwsA(isA<AiCloudImageInvocationException>().having(
          (error) => error.code,
          'code',
          'AI_CLOUD_CONSENT_NOT_AUTHORIZED',
        )),
      );
      expect(gatewayCalls, 0);
    });

    test('provider identity mismatch fails closed', () async {
      var gatewayCalls = 0;
      final service = AiCloudImageInvocationService(
        resolveTask: (_) async => _resolved(),
        loadConsent: (_) async => _consent(image: true, provider: 'other'),
        invokeGateway: ({
          required taskKind,
          required request,
          expectedProviderId,
          expectedModelConfigId,
        }) async {
          gatewayCalls++;
          return const AiCloudImageResponse(content: 'unexpected');
        },
      );

      await expectLater(
        service.dispatchImage(_image()),
        throwsA(isA<AiCloudImageInvocationException>().having(
          (error) => error.code,
          'code',
          'AI_CLOUD_CONSENT_NOT_AUTHORIZED',
        )),
      );
      expect(gatewayCalls, 0);
    });

    test('pins gateway dispatch to currently resolved provider and model',
        () async {
      final resolved = _resolved();
      String? pinnedProvider;
      String? pinnedModel;
      Object? sentRequest;
      AiTaskKind? sentTask;
      final service = AiCloudImageInvocationService(
        resolveTask: (_) async => resolved,
        loadConsent: (_) async => _consent(image: true),
        invokeGateway: ({
          required taskKind,
          required request,
          expectedProviderId,
          expectedModelConfigId,
        }) async {
          sentTask = taskKind;
          sentRequest = request;
          pinnedProvider = expectedProviderId;
          pinnedModel = expectedModelConfigId;
          return const AiCloudImageResponse(content: 'verified');
        },
      );

      final request = _image();
      final result = await service.dispatchImage(request);

      expect(result.content, 'verified');
      expect(sentTask, AiTaskKind.imageUnderstanding);
      expect(sentRequest, isA<AiCloudImageDispatchRequest>());
      expect(identical((sentRequest as AiCloudImageDispatchRequest).image, request), isTrue);
      expect(pinnedProvider, 'provider-a');
      expect(pinnedModel, 'model-a');
    });

    test('inherited Cloud text model remains the selected model', () async {
      final resolved = _resolved(
        modelTask: AiTaskKind.textReasoning,
        selection: AiTaskModelSelectionMode.inheritTextReasoning,
      );
      Object? sentRequest;
      String? sentModelId;
      final service = AiCloudImageInvocationService(
        resolveTask: (_) async => resolved,
        loadConsent: (_) async => _consent(image: true),
        invokeGateway: ({
          required taskKind,
          required request,
          expectedProviderId,
          expectedModelConfigId,
        }) async {
          sentRequest = request;
          sentModelId = expectedModelConfigId;
          return const AiCloudImageResponse(content: 'provider-accepted');
        },
      );

      final result = await service.dispatchImage(_image());

      expect(result.content, 'provider-accepted');
      expect(sentModelId, 'model-a');
      expect(sentRequest, isA<AiCloudImageDispatchRequest>());
      expect(
        (sentRequest as AiCloudImageDispatchRequest).modelSnapshot,
        resolved.modelConfig!.toDatabaseRow(),
      );
    });

    test('Local or unconfigured selection cannot enter Cloud image gateway',
        () async {
      var gatewayCalls = 0;
      final localService = AiCloudImageInvocationService(
        resolveTask: (_) async => _resolved(runtime: AiRuntimeKind.local),
        loadConsent: (_) async => _consent(image: true),
        invokeGateway: ({
          required taskKind,
          required request,
          expectedProviderId,
          expectedModelConfigId,
        }) async {
          gatewayCalls++;
          return const AiCloudImageResponse(content: 'unexpected');
        },
      );

      await expectLater(
        localService.dispatchImage(_image()),
        throwsA(isA<AiCloudImageInvocationException>().having(
          (error) => error.code,
          'code',
          'AI_CLOUD_IMAGE_SELECTED_RUNTIME_NOT_CLOUD',
        )),
      );
      expect(gatewayCalls, 0);

      final unconfiguredService = AiCloudImageInvocationService(
        resolveTask: (_) async => throw const AiTaskModelResolutionException(
          'AI_MODEL_NOT_CONFIGURED',
        ),
        loadConsent: (_) async => _consent(image: true),
        invokeGateway: ({
          required taskKind,
          required request,
          expectedProviderId,
          expectedModelConfigId,
        }) async {
          gatewayCalls++;
          return const AiCloudImageResponse(content: 'unexpected');
        },
      );
      await expectLater(
        unconfiguredService.dispatchImage(_image()),
        throwsA(isA<AiCloudImageInvocationException>().having(
          (error) => error.code,
          'code',
          'AI_MODEL_NOT_CONFIGURED',
        )),
      );
      expect(gatewayCalls, 0);
    });

    test('Gateway authorization failure surfaces stable code', () async {
      final service = AiCloudImageInvocationService(
        resolveTask: (_) async => _resolved(),
        loadConsent: (_) async => _consent(image: true),
        invokeGateway: ({
          required taskKind,
          required request,
          expectedProviderId,
          expectedModelConfigId,
        }) async =>
            throw const AiModelGatewayException('AI_ACCESS_REVOKED'),
      );

      await expectLater(
        service.dispatchImage(_image()),
        throwsA(isA<AiCloudImageInvocationException>().having(
          (error) => error.code,
          'code',
          'AI_ACCESS_REVOKED',
        )),
      );
    });

    test('post-dispatch transport ambiguity keeps an UNKNOWN-capable type',
        () async {
      for (final code in const [
        'AI_HTTP_TIMEOUT',
        'AI_HTTP_NETWORK_FAILED',
        'AI_HTTP_REQUEST_FAILED',
      ]) {
        final service = AiCloudImageInvocationService(
          resolveTask: (_) async => _resolved(),
          loadConsent: (_) async => _consent(image: true),
          invokeGateway: ({
            required taskKind,
            required request,
            expectedProviderId,
            expectedModelConfigId,
          }) async =>
              throw AiOpenAiResponsesImageException(code),
        );

        await expectLater(
          service.dispatchImage(_image()),
          throwsA(isA<AiCloudImageDispatchAmbiguousException>()
              .having((error) => error.code, 'code', code)),
        );
      }
    });

    test('explicit provider HTTP rejection stays a deterministic failure',
        () async {
      final service = AiCloudImageInvocationService(
        resolveTask: (_) async => _resolved(),
        loadConsent: (_) async => _consent(image: true),
        invokeGateway: ({
          required taskKind,
          required request,
          expectedProviderId,
          expectedModelConfigId,
        }) async =>
            throw const AiOpenAiResponsesImageException(
              'AI_OPENAI_RESPONSES_SERVER_ERROR',
            ),
      );

      await expectLater(
        service.dispatchImage(_image()),
        throwsA(isA<AiCloudImageInvocationException>().having(
          (error) => error.code,
          'code',
          'AI_OPENAI_RESPONSES_SERVER_ERROR',
        )),
      );
    });
  });
}
