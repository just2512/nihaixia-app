import 'dart:io';

import 'package:flutter/foundation.dart';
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

// This opt-in harness stays outside test/ so default Flutter regression never
// sends a real Provider request. It therefore uses the existing test-only
// seams through narrowly scoped analyzer suppressions below.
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

/// Records only endpoint URIs and HTTP methods. It never logs request headers, bodies or secrets.
/// The delegate is a real dart:io-backed HTTP client, not a MockClient.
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
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'executes one real Provider-bound Responses preflight and generation call',
    () async {
      final environment = Platform.environment;

      String requiredEnvironment(String key) {
        final value = environment[key];
        if (value == null || value.trim().isEmpty) {
          throw StateError('LIVE_PROVIDER_E2E_CONFIG_MISSING:$key');
        }
        return value.trim();
      }

      if (requiredEnvironment('YANJI_CLOUD_TEXT_E2E') != '1') {
        throw StateError('LIVE_PROVIDER_E2E_EXPLICIT_OPT_IN_REQUIRED');
      }
      final baseUrl = requiredEnvironment('YANJI_CLOUD_TEXT_E2E_BASE_URL');
      final apiKey = requiredEnvironment('YANJI_CLOUD_TEXT_E2E_API_KEY');
      final modelIdentifier =
          requiredEnvironment('YANJI_CLOUD_TEXT_E2E_MODEL_ID');
      final contextWindowTokens = int.tryParse(
        requiredEnvironment('YANJI_CLOUD_TEXT_E2E_CONTEXT_WINDOW_TOKENS'),
      );
      if (contextWindowTokens == null || contextWindowTokens <= 1024) {
        throw StateError('LIVE_PROVIDER_E2E_CONTEXT_WINDOW_INVALID');
      }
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
          await Directory.systemTemp.createTemp('yanji-live-provider-e2e-');
      // ignore: invalid_use_of_visible_for_testing_member
      DatabaseHelper.configureTestDatabase(
        'yanji-live-provider-e2e.db',
        factory: databaseFactoryFfi,
        directoryPath: databaseDirectory.path,
      );

      AiRuntimeAccessCoordinator? accessCoordinator;
      ValueNotifier<EntitlementSnapshot>? entitlement;
      ValueNotifier<bool>? aiEnabled;
      _RecordingLiveHttpClient? liveClient;
      AiCloudReasoningAppRuntime? runtime;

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
          providerId: 'yanji-stage3-live-provider',
          displayName: 'Stage 3 live Provider E2E',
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
            maxOutputTokens: 256,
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
        final transport = AiHttpTransport(client: liveClient);
        runtime = await AiCloudReasoningAppRuntime.createIfCloudConfigured(
          accessCoordinator: accessCoordinator,
          repository: repository,
          consentRepository: consentRepository,
          credentialVault: vault,
          transport: transport,
        );
        if (runtime == null) {
          throw StateError('LIVE_PROVIDER_E2E_CLOUD_RUNTIME_NOT_CREATED');
        }

        final requestId =
            'yanji-live-provider-${DateTime.now().toUtc().microsecondsSinceEpoch}';
        final result = await runtime.dispatchText(
          reasoningRequest: ReasoningRequest(
            requestId: requestId,
            sessionId: 1,
            userText:
                'Explain in one short sentence what a real Cloud text E2E verifies. Do not cite sources or claim that any App tool ran.',
            mode: 'learning',
            responseSchemaVersion: 1,
          ),
          knowledge: const AssistantKnowledgeContextResult(text: ''),
          roleContext: 'You are a learning assistant. Explain only the information explicitly supplied in this turn.',
          sessionState: null,
        );

        expect(
          result.isUsable,
          isTrue,
          reason:
              'Strict response decode failed: ${result.decoded.diagnostics.join(',')}',
        );
        expect(result.decoded.response?.requestId, requestId);
        expect(result.decoded.response?.segments, isNotEmpty);

        final basePath = baseUri.path.replaceFirst(RegExp(r'/+$'), '');
        expect(
          liveClient.requestedUris.map((uri) => uri.path).toList(),
          [
            '$basePath/responses/input_tokens',
            '$basePath/responses',
          ],
          reason:
              'The live call must complete matching provider preflight before one generation dispatch.',
        );
        expect(liveClient.requestedUris, hasLength(2));
        expect(
          liveClient.requestedMethods,
          ['POST', 'POST'],
          reason:
              'Both provider-bound token preflight and generation must use POST.',
        );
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
