import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:nihaisha_app/data/ai_cloud_reasoning_consent_repository.dart';
import 'package:nihaisha_app/data/ai_model_config_repository.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/licensing/ai_model_access_platform.dart';
import 'package:nihaisha_app/models/ai_cloud_image_request.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_cloud_image_app_runtime.dart';
import 'package:nihaisha_app/services/ai_credential_vault.dart';
import 'package:nihaisha_app/services/ai_http_transport.dart';
import 'package:nihaisha_app/services/ai_openai_responses_image_adapter.dart';
import 'package:nihaisha_app/services/ai_runtime_access_coordinator.dart';
import 'package:nihaisha_app/services/entitlement_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// ignore: invalid_use_of_visible_for_testing_member
class _InMemoryCredentialStorage implements AiCredentialVaultStorage {
  final Map<String, String> _values = {};

  @override
  Future<String?> read({required String key}) async => _values[key];

  @override
  Future<void> write({required String key, required String value}) async {
    _values[key] = value;
  }

  @override
  Future<void> delete({required String key}) async {
    _values.remove(key);
  }
}

class _EnabledNativeAccessPlatform implements AiModelAccessPlatform {
  @override
  Future<void> setEnabled(bool enabled) async {}
}

/// Records request metadata only; image bytes, headers and credentials are never logged.
class _RecordingLiveHttpClient extends http.BaseClient {
  final http.Client _delegate = http.Client();
  final List<Uri> requestedUris = [];
  final List<String> requestedMethods = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    requestedUris.add(request.url);
    requestedMethods.add(request.method);
    return _delegate.send(request);
  }

  @override
  void close() => _delegate.close();
}

void main() {
  // This plain asynchronous integration test needs WidgetsBindingObserver
  // support from AiRuntimeAccessCoordinator, but must retain the real
  // dart:io HttpClient for the opt-in HTTPS Provider call. Use the production
  // WidgetsFlutterBinding rather than TestWidgetsFlutterBinding, which installs
  // a test HttpClient override that returns 400 for network requests.
  WidgetsFlutterBinding.ensureInitialized();

  test(
    'executes one real Provider-bound image preflight and generation call without context-window configuration',
    () async {
      final environment = Platform.environment;

      String requiredEnvironment(String key) {
        final value = environment[key];
        if (value == null || value.trim().isEmpty) {
          throw StateError('LIVE_PROVIDER_E2E_CONFIG_MISSING:$key');
        }
        return value.trim();
      }

      if (requiredEnvironment('YANJI_CLOUD_IMAGE_E2E_CONFIRM') != '1') {
        throw StateError('LIVE_PROVIDER_E2E_EXPLICIT_OPT_IN_REQUIRED');
      }
      final baseUrl = requiredEnvironment('YANJI_CLOUD_IMAGE_E2E_BASE_URL');
      final apiKey = requiredEnvironment('YANJI_CLOUD_IMAGE_E2E_API_KEY');
      final modelIdentifier = requiredEnvironment('YANJI_CLOUD_IMAGE_E2E_MODEL_ID');
      final baseUri = Uri.tryParse(baseUrl);
      if (baseUri == null ||
          baseUri.scheme.toLowerCase() != 'https' ||
          baseUri.host.isEmpty ||
          baseUri.userInfo.isNotEmpty ||
          baseUri.hasQuery ||
          baseUri.hasFragment) {
        throw StateError('LIVE_PROVIDER_E2E_BASE_URL_INVALID');
      }

      sqfliteFfiInit();
      final databaseDirectory =
          await Directory.systemTemp.createTemp('yanji-live-image-e2e-');

      // ignore: invalid_use_of_visible_for_testing_member
      DatabaseHelper.configureTestDatabase(
        'yanji-live-image-e2e.db',
        factory: databaseFactoryFfi,
        directoryPath: databaseDirectory.path,
      );

      AiRuntimeAccessCoordinator? accessCoordinator;
      ValueNotifier<EntitlementSnapshot>? entitlement;
      ValueNotifier<bool>? aiEnabled;
      _RecordingLiveHttpClient? liveClient;
      AiCloudImageAppRuntime? runtime;

      try {
        final repository = AiModelConfigRepository();
        final consentRepository = AiCloudReasoningConsentRepository();
        // ignore: invalid_use_of_visible_for_testing_member
        final vault = AiCredentialVault.forTesting(
          storage: _InMemoryCredentialStorage(),
          platform: TargetPlatform.windows,
        );
        final credentialReference = await vault.createCredential(apiKey);
        final provider = AiProviderConfig(
          providerId: 'yanji-stage4-live-image-provider',
          displayName: 'Stage 4 live image Provider E2E',
          protocolAdapterId: AiOpenAiResponsesImageAdapter.adapterIdentifier,
          baseUrl: baseUrl,
          credentialRef: credentialReference,
        );
        await repository.saveProvider(provider);
        await repository.saveModelConfig(
          AiModelConfig(
            modelConfigId: 'yanji-stage4-live-image-model',
            displayName: 'Stage 4 live image model',
            taskKind: AiTaskKind.imageUnderstanding,
            runtimeKind: AiRuntimeKind.cloud,
            modelIdentifier: modelIdentifier,
            providerId: provider.providerId,
            apiProtocolId: AiOpenAiResponsesImageAdapter.protocolIdentifier,
            contextWindowTokens: null,
            maxOutputTokens: 256,
          ),
        );
        await repository.saveTaskSelection(
          AiTaskModelSelection(
            taskKind: AiTaskKind.imageUnderstanding,
            selectionMode: AiTaskModelSelectionMode.explicit,
            modelConfigId: 'yanji-stage4-live-image-model',
          ),
        );
        await consentRepository.saveForProvider(
          provider,
          allowUserText: true,
          allowSessionState: false,
          allowKnowledge: false,
          allowUserImage: true,
        );

        entitlement = ValueNotifier<EntitlementSnapshot>(
          EntitlementSnapshot(
            status: EntitlementServiceStatus.active,
            aiAccess: true,
          ),
        );
        aiEnabled = ValueNotifier<bool>(true);
        accessCoordinator = AiRuntimeAccessCoordinator(
          entitlementListenable: entitlement,
          readEntitlement: () => entitlement!.value,
          settingsListenable: aiEnabled,
          readAiEnabled: () => aiEnabled!.value,
          nativeAccessPlatform: _EnabledNativeAccessPlatform(),
          refreshEntitlement: () async {},
        );
        await accessCoordinator.initialize();

        liveClient = _RecordingLiveHttpClient();
        final transport = AiHttpTransport(client: liveClient);
        runtime = await AiCloudImageAppRuntime.create(
          accessCoordinator: accessCoordinator,
          repository: repository,
          consentRepository: consentRepository,
          credentialVault: vault,
          transport: transport,
        );

        final imageBytes = base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/6x8AAAAASUVORK5CYII=',
        );
        final result = await runtime.dispatchImage(
          AiCloudImageRequest(
            prompt: 'Describe the visible content of this synthetic test image in one short sentence.',
            imageBytes: imageBytes,
            mimeType: 'image/png',
          ),
        );

        expect(result.content.trim(), isNotEmpty);
        final basePath = baseUri.path.replaceFirst(RegExp(r'/+$'), '');
        expect(
          liveClient.requestedUris.map((uri) => uri.path).toList(),
          ['$basePath/responses/input_tokens', '$basePath/responses'],
        );
        expect(liveClient.requestedUris, hasLength(2));
        expect(liveClient.requestedMethods, ['POST', 'POST']);
      } finally {
        runtime?.dispose();
        liveClient?.close();
        accessCoordinator?.dispose();
        entitlement?.dispose();
        aiEnabled?.dispose();
        // ignore: invalid_use_of_visible_for_testing_member
        await DatabaseHelper.closeTestDatabase();
        if (await databaseDirectory.exists()) {
          await databaseDirectory.delete(recursive: true);
        }
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
