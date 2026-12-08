import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:nihaisha_app/data/ai_cloud_reasoning_consent_repository.dart';
import 'package:nihaisha_app/data/ai_model_config_repository.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/licensing/ai_model_access_platform.dart';
import 'package:nihaisha_app/models/ai_cloud_audio_request.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_cloud_audio_app_runtime.dart';
import 'package:nihaisha_app/services/ai_credential_vault.dart';
import 'package:nihaisha_app/services/ai_http_transport.dart';
import 'package:nihaisha_app/services/ai_openai_responses_audio_adapter.dart';
import 'package:nihaisha_app/services/ai_runtime_access_coordinator.dart';
import 'package:nihaisha_app/services/entitlement_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// Opt-in live Provider harness. It stays under tool/ so default Flutter
// regression never makes real network requests.
// ignore: invalid_use_of_visible_for_testing_member
class _LiveCredentialStorage implements AiCredentialVaultStorage {
  final Map<String, String> _values = <String, String>{};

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

/// Records only endpoint and method. It never logs request headers, bodies or secrets.
class _RecordingLiveHttpClient extends http.BaseClient {
  final http.Client _delegate = http.Client();
  final List<Uri> requestedUris = <Uri>[];
  final List<String> requestedMethods = <String>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    requestedUris.add(request.url);
    requestedMethods.add(request.method);
    return _delegate.send(request);
  }

  @override
  void close() => _delegate.close();
}

/// A short synthetic 16 kHz mono PCM WAV tone. No user recording or personal
/// audio is sent to the Provider during this live contract check.
List<int> _syntheticWave() {
  const sampleRate = 16000;
  const seconds = 1;
  final sampleCount = sampleRate * seconds;
  final data = <int>[];
  for (var index = 0; index < sampleCount; index++) {
    final sample = (math.sin(2 * math.pi * 440 * index / sampleRate) * 8192)
        .round();
    data
      ..add(sample & 0xff)
      ..add((sample >> 8) & 0xff);
  }
  final riffSize = 36 + data.length;
  return <int>[
    0x52, 0x49, 0x46, 0x46,
    riffSize & 0xff,
    (riffSize >> 8) & 0xff,
    (riffSize >> 16) & 0xff,
    (riffSize >> 24) & 0xff,
    0x57, 0x41, 0x56, 0x45,
    0x66, 0x6d, 0x74, 0x20,
    16, 0, 0, 0,
    1, 0, // PCM
    1, 0, // mono
    sampleRate & 0xff,
    (sampleRate >> 8) & 0xff,
    (sampleRate >> 16) & 0xff,
    (sampleRate >> 24) & 0xff,
    (sampleRate * 2) & 0xff,
    ((sampleRate * 2) >> 8) & 0xff,
    ((sampleRate * 2) >> 16) & 0xff,
    ((sampleRate * 2) >> 24) & 0xff,
    2, 0, // block align
    16, 0, // bits per sample
    0x64, 0x61, 0x74, 0x61,
    data.length & 0xff,
    (data.length >> 8) & 0xff,
    (data.length >> 16) & 0xff,
    (data.length >> 24) & 0xff,
    ...data,
  ];
}

void main() {
  // This plain asynchronous integration test needs WidgetsBindingObserver
  // support from AiRuntimeAccessCoordinator, but must retain the real
  // dart:io HttpClient for the opt-in HTTPS Provider call. Use the production
  // WidgetsFlutterBinding rather than TestWidgetsFlutterBinding, which installs
  // a test HttpClient override that returns 400 for network requests.
  WidgetsFlutterBinding.ensureInitialized();

  test(
    'executes one real Provider-bound WAV preflight and generation call',
    () async {
      final environment = Platform.environment;

      String requiredEnvironment(String key) {
        final value = environment[key];
        if (value == null || value.trim().isEmpty) {
          throw StateError('LIVE_AUDIO_PROVIDER_E2E_CONFIG_MISSING:$key');
        }
        return value.trim();
      }

      if (requiredEnvironment('YANJI_CLOUD_AUDIO_E2E') != '1') {
        throw StateError('LIVE_AUDIO_PROVIDER_E2E_EXPLICIT_OPT_IN_REQUIRED');
      }
      final baseUrl = requiredEnvironment('YANJI_CLOUD_AUDIO_E2E_BASE_URL');
      final apiKey = requiredEnvironment('YANJI_CLOUD_AUDIO_E2E_API_KEY');
      final modelIdentifier =
          requiredEnvironment('YANJI_CLOUD_AUDIO_E2E_MODEL_ID');
      final baseUri = Uri.tryParse(baseUrl);
      if (baseUri == null ||
          baseUri.scheme.toLowerCase() != 'https' ||
          baseUri.host.isEmpty ||
          baseUri.userInfo.isNotEmpty ||
          baseUri.hasQuery ||
          baseUri.hasFragment) {
        throw StateError('LIVE_AUDIO_PROVIDER_E2E_BASE_URL_INVALID');
      }

      sqfliteFfiInit();
      final databaseDirectory =
          await Directory.systemTemp.createTemp('yanji-live-audio-e2e-');
      // ignore: invalid_use_of_visible_for_testing_member
      DatabaseHelper.configureTestDatabase(
        'yanji-live-audio-e2e.db',
        factory: databaseFactoryFfi,
        directoryPath: databaseDirectory.path,
      );

      AiRuntimeAccessCoordinator? accessCoordinator;
      ValueNotifier<EntitlementSnapshot>? entitlement;
      ValueNotifier<bool>? aiEnabled;
      _RecordingLiveHttpClient? liveClient;
      AiHttpTransport? transport;
      AiCloudAudioAppRuntime? runtime;

      try {
        final repository = AiModelConfigRepository();
        final consentRepository = AiCloudReasoningConsentRepository();
        // ignore: invalid_use_of_visible_for_testing_member
        final vault = AiCredentialVault.forTesting(
          storage: _LiveCredentialStorage(),
          platform: TargetPlatform.windows,
        );
        final credentialReference = await vault.createCredential(apiKey);
        final provider = AiProviderConfig(
          providerId: 'yanji-stage4-live-audio-provider',
          displayName: 'Stage 4 live audio Provider',
          protocolAdapterId: AiOpenAiResponsesAudioAdapter.adapterIdentifier,
          baseUrl: baseUrl,
          credentialRef: credentialReference,
        );
        await repository.saveProvider(provider);
        await repository.saveModelConfig(
          AiModelConfig(
            modelConfigId: 'yanji-stage4-live-audio-model',
            displayName: 'Stage 4 live audio model',
            taskKind: AiTaskKind.audioUnderstanding,
            runtimeKind: AiRuntimeKind.cloud,
            modelIdentifier: modelIdentifier,
            providerId: provider.providerId,
            apiProtocolId: AiOpenAiResponsesAudioAdapter.protocolIdentifier,
            contextWindowTokens: null,
            maxOutputTokens: 256,
          ),
        );
        await repository.saveTaskSelection(
          AiTaskModelSelection(
            taskKind: AiTaskKind.audioUnderstanding,
            selectionMode: AiTaskModelSelectionMode.explicit,
            modelConfigId: 'yanji-stage4-live-audio-model',
          ),
        );
        await consentRepository.saveForProvider(
          provider,
          allowUserText: true,
          allowSessionState: false,
          allowKnowledge: false,
          allowUserAudio: true,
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
        transport = AiHttpTransport(client: liveClient);
        runtime = await AiCloudAudioAppRuntime.create(
          accessCoordinator: accessCoordinator,
          repository: repository,
          consentRepository: consentRepository,
          credentialVault: vault,
          transport: transport,
        );
        final response = await runtime.dispatchAudio(
          AiCloudAudioRequest(audioBytes: _syntheticWave()),
        );

        expect(response.content.trim(), isNotEmpty);
        final basePath = baseUri.path.replaceFirst(RegExp(r'/+$'), '');
        expect(
          liveClient.requestedUris.map((uri) => uri.path).toList(),
          <String>[
            '$basePath/responses/input_tokens',
            '$basePath/responses',
          ],
          reason:
              'The live call must finish matching Provider preflight before one generation POST.',
        );
        expect(liveClient.requestedUris, hasLength(2));
        expect(liveClient.requestedMethods, <String>['POST', 'POST']);
      } finally {
        runtime?.dispose();
        transport?.close();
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
