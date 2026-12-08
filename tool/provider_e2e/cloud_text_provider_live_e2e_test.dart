import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:nihaisha_app/data/ai_cloud_reasoning_consent_repository.dart';
import 'package:nihaisha_app/data/ai_model_config_repository.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/licensing/ai_model_access_platform.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/models/reasoning_request.dart';
import 'package:nihaisha_app/services/ai_cloud_reasoning_app_runtime.dart';
import 'package:nihaisha_app/services/ai_credential_vault.dart';
import 'package:nihaisha_app/services/ai_http_transport.dart';
import 'package:nihaisha_app/services/ai_openai_responses_adapter.dart';
import 'package:nihaisha_app/services/ai_runtime_access_coordinator.dart';
import 'package:nihaisha_app/services/assistant_knowledge_context.dart';
import 'package:nihaisha_app/services/entitlement_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// Opt-in live Provider contract check. It is outside test/ and is never part
// of the default Flutter regression suite. Only a synthetic text challenge is
// sent; no user conversation or knowledge-base content is included.
// This opt-in harness deliberately uses an in-memory Vault backend so the
// Provider API key is never written to the runner's platform credential store.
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

/// Records endpoint and method only. Request headers, body, response body and
/// credentials are deliberately never retained or printed.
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

void main() {
  // This plain asynchronous integration test needs WidgetsBindingObserver
  // support from AiRuntimeAccessCoordinator, but must retain the real
  // dart:io HttpClient for the opt-in HTTPS Provider call. Use the production
  // WidgetsFlutterBinding rather than TestWidgetsFlutterBinding, which installs
  // a test HttpClient override that returns 400 for network requests.
  WidgetsFlutterBinding.ensureInitialized();

  test(
    'executes one real Responses token preflight and one structured text generation',
    () async {
      final environment = Platform.environment;

      String requiredEnvironment(String key) {
        final value = environment[key];
        if (value == null || value.trim().isEmpty) {
          throw StateError('LIVE_TEXT_PROVIDER_E2E_CONFIG_MISSING:$key');
        }
        return value.trim();
      }

      if (requiredEnvironment('YANJI_CLOUD_TEXT_E2E') != '1') {
        throw StateError('LIVE_TEXT_PROVIDER_E2E_EXPLICIT_OPT_IN_REQUIRED');
      }
      final baseUrl = requiredEnvironment('YANJI_CLOUD_TEXT_E2E_BASE_URL');
      final apiKey = requiredEnvironment('YANJI_CLOUD_TEXT_E2E_API_KEY');
      final modelIdentifier = requiredEnvironment('YANJI_CLOUD_TEXT_E2E_MODEL_ID');
      final contextWindowTokens = int.tryParse(
        requiredEnvironment('YANJI_CLOUD_TEXT_E2E_CONTEXT_WINDOW_TOKENS'),
      );
      if (contextWindowTokens == null || contextWindowTokens <= 1) {
        throw StateError('LIVE_TEXT_PROVIDER_E2E_CONTEXT_WINDOW_INVALID');
      }
      final baseUri = Uri.tryParse(baseUrl);
      if (baseUri == null ||
          baseUri.scheme.toLowerCase() != 'https' ||
          baseUri.host.isEmpty ||
          baseUri.userInfo.isNotEmpty ||
          baseUri.hasQuery ||
          baseUri.hasFragment) {
        throw StateError('LIVE_TEXT_PROVIDER_E2E_BASE_URL_INVALID');
      }

      sqfliteFfiInit();
      final databaseDirectory =
          await Directory.systemTemp.createTemp('yanji-live-text-e2e-');

      // ignore: invalid_use_of_visible_for_testing_member
      DatabaseHelper.configureTestDatabase(
        'yanji-live-text-e2e.db',
        factory: databaseFactoryFfi,
        directoryPath: databaseDirectory.path,
      );

      AiRuntimeAccessCoordinator? accessCoordinator;
      ValueNotifier<EntitlementSnapshot>? entitlement;
      ValueNotifier<bool>? aiEnabled;
      _RecordingLiveHttpClient? liveClient;
      AiHttpTransport? transport;
      AiCloudReasoningAppRuntime? runtime;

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
          providerId: 'yanji-stage3-live-text-provider',
          displayName: 'Stage 3 live text Provider E2E',
          protocolAdapterId: AiOpenAiResponsesAdapter.adapterIdentifier,
          baseUrl: baseUrl,
          credentialRef: credentialReference,
        );
        await repository.saveProvider(provider);
        await repository.saveModelConfig(
          AiModelConfig(
            modelConfigId: 'yanji-stage3-live-text-model',
            displayName: 'Stage 3 live text model',
            taskKind: AiTaskKind.textReasoning,
            runtimeKind: AiRuntimeKind.cloud,
            modelIdentifier: modelIdentifier,
            providerId: provider.providerId,
            apiProtocolId: AiOpenAiResponsesAdapter.protocolIdentifier,
            contextWindowTokens: contextWindowTokens,
            maxOutputTokens: contextWindowTokens > 256
                ? 256
                : contextWindowTokens - 1,
          ),
        );
        await repository.saveTaskSelection(
          AiTaskModelSelection(
            taskKind: AiTaskKind.textReasoning,
            selectionMode: AiTaskModelSelectionMode.explicit,
            modelConfigId: 'yanji-stage3-live-text-model',
          ),
        );
        await consentRepository.saveForProvider(
          provider,
          allowUserText: true,
          allowSessionState: false,
          allowKnowledge: false,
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
        runtime = await AiCloudReasoningAppRuntime.createIfCloudConfigured(
          accessCoordinator: accessCoordinator,
          repository: repository,
          consentRepository: consentRepository,
          credentialVault: vault,
          transport: transport,
        );
        if (runtime == null) {
          throw StateError('LIVE_TEXT_PROVIDER_E2E_RUNTIME_NOT_CREATED');
        }

        final challenge =
            'YANJI-LIVE-TEXT-${DateTime.now().toUtc().microsecondsSinceEpoch}';
        final requestId = 'live-text-${DateTime.now().toUtc().microsecondsSinceEpoch}';
        final request = ReasoningRequest(
          requestId: requestId,
          sessionId: 1,
          userText: '请将校验标记 $challenge 原样放入回复的第一个 segments 项。',
          mode: 'learning',
          responseSchemaVersion: 1,
        );
        final result = await runtime.dispatchText(
          reasoningRequest: request,
          knowledge: const AssistantKnowledgeContextResult(text: ''),
          roleContext: '本次仅做文本供应商连通性验证。必须遵守 JSON responseContract。',
          sessionState: null,
        );

        expect(result.decoded.isUsable, isTrue,
            reason: 'The Provider must return the App strict v1 response contract.');
        final segments = result.decoded.response?.segments ?? const <String>[];
        expect(segments, isNotEmpty);
        expect(segments.first, contains(challenge));

        final basePath = baseUri.path.replaceFirst(RegExp(r'/+$'), '');
        expect(
          liveClient.requestedUris.map((uri) => uri.path).toList(),
          <String>[
            '$basePath/responses/input_tokens',
            '$basePath/responses',
          ],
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
