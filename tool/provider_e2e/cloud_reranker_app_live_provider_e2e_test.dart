import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:nihaisha_app/data/ai_cloud_reasoning_consent_repository.dart';
import 'package:nihaisha_app/data/ai_model_config_repository.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/licensing/ai_model_access_platform.dart';
import 'package:nihaisha_app/models/ai_evidence.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_cloud_reranker_adapter.dart';
import 'package:nihaisha_app/services/ai_cloud_reranker_app_integration.dart';
import 'package:nihaisha_app/services/ai_cl100k_base_tokenizer.dart';
import 'package:nihaisha_app/services/ai_credential_vault.dart';
import 'package:nihaisha_app/services/ai_http_transport.dart';
import 'package:nihaisha_app/services/ai_runtime_access_coordinator.dart';
import 'package:nihaisha_app/services/entitlement_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// Opt-in App-level live test. It sends only two synthetic CandidateEvidence
// records through the existing Assistant App integration, shared Gateway,
// consent repository, Credential Vault and ordered-candidate-ID adapter.
// It is never part of ordinary PR/Push regression CI.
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

/// Records only endpoint and method metadata. It deliberately does not retain
/// or print request headers, bodies, response bodies or Provider credentials.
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

CandidateEvidence _syntheticCandidate({
  required String evidenceId,
  required String sourceId,
  required String title,
  required String excerpt,
}) =>
    CandidateEvidence(
      evidenceId: evidenceId,
      sourceId: sourceId,
      origin: CandidateEvidenceOrigin.system,
      materialKind: 'synthetic_live_e2e',
      title: title,
      excerpt: excerpt,
      queryId: 'synthetic-live-query',
      retrievalMethod: 'synthetic_fixture',
      matchBasis: 'synthetic_fixture',
      completeness: CandidateEvidenceCompleteness.complete,
      sourceKey: sourceId,
      sourceLabel: 'Synthetic live E2E source',
      localBacklink: 'knowledge://synthetic-live-e2e/$evidenceId',
      hasLocalBacklink: true,
      verificationStatus: 'UNKNOWN',
    );

void main() {
  // This plain asynchronous integration test needs WidgetsBindingObserver
  // support from AiRuntimeAccessCoordinator, but must retain the real
  // dart:io HttpClient for the opt-in HTTPS Provider call. Use the production
  // WidgetsFlutterBinding rather than TestWidgetsFlutterBinding, which installs
  // a test HttpClient override that returns 400 for network requests.
  WidgetsFlutterBinding.ensureInitialized();

  test(
    'executes one real Cloud Reranker request through the production App integration',
    () async {
      String requiredEnvironment(String key) {
        final value = Platform.environment[key];
        if (value == null || value.trim().isEmpty) {
          throw StateError('LIVE_RERANKER_APP_E2E_CONFIG_MISSING:$key');
        }
        return value.trim();
      }

      int positiveEnvironmentInt(String key) {
        final value = int.tryParse(requiredEnvironment(key));
        if (value == null || value <= 0) {
          throw StateError('LIVE_RERANKER_APP_E2E_CONFIG_INVALID:$key');
        }
        return value;
      }

      if (requiredEnvironment('YANJI_CLOUD_RERANKER_E2E_CONFIRM') != 'yes') {
        throw StateError('LIVE_RERANKER_APP_E2E_EXPLICIT_OPT_IN_REQUIRED');
      }
      final baseUrl =
          requiredEnvironment('YANJI_CLOUD_RERANKER_E2E_BASE_URL');
      final apiKey = requiredEnvironment('YANJI_CLOUD_RERANKER_E2E_API_KEY');
      final modelIdentifier =
          requiredEnvironment('YANJI_CLOUD_RERANKER_E2E_MODEL_ID');
      final modelFingerprint =
          requiredEnvironment('YANJI_CLOUD_RERANKER_E2E_MODEL_FINGERPRINT');
      final maxInputTokens =
          positiveEnvironmentInt('YANJI_CLOUD_RERANKER_E2E_MAX_INPUT_TOKENS');
      final maxCandidates =
          positiveEnvironmentInt('YANJI_CLOUD_RERANKER_E2E_MAX_CANDIDATES');
      final maxCandidateTokens = positiveEnvironmentInt(
        'YANJI_CLOUD_RERANKER_E2E_MAX_CANDIDATE_TOKENS',
      );
      if (maxCandidates < 2) {
        throw StateError('LIVE_RERANKER_APP_E2E_CANDIDATE_LIMIT_TOO_SMALL');
      }

      final baseUri = Uri.tryParse(baseUrl);
      if (baseUri == null ||
          baseUri.scheme.toLowerCase() != 'https' ||
          baseUri.host.isEmpty ||
          baseUri.userInfo.isNotEmpty ||
          baseUri.hasQuery ||
          baseUri.hasFragment) {
        throw StateError('LIVE_RERANKER_APP_E2E_BASE_URL_INVALID');
      }

      sqfliteFfiInit();
      final databaseDirectory =
          await Directory.systemTemp.createTemp('yanji-live-reranker-app-e2e-');
      // ignore: invalid_use_of_visible_for_testing_member
      DatabaseHelper.configureTestDatabase(
        'yanji-live-reranker-app-e2e.db',
        factory: databaseFactoryFfi,
        directoryPath: databaseDirectory.path,
      );

      AiRuntimeAccessCoordinator? accessCoordinator;
      ValueNotifier<EntitlementSnapshot>? entitlement;
      ValueNotifier<bool>? aiEnabled;
      _RecordingLiveHttpClient? liveClient;
      AiHttpTransport? transport;
      AiCloudRerankerAppIntegration? integration;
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
          providerId: 'yanji-stage9-live-reranker-provider',
          displayName: 'Stage 9 live Reranker Provider',
          protocolAdapterId: AiOrderedCandidateIdsRerankerAdapter.adapterIdentity,
          baseUrl: baseUrl,
          credentialRef: credentialReference,
        );
        await repository.saveProvider(provider);
        await repository.saveModelConfig(
          AiModelConfig(
            modelConfigId: 'yanji-stage9-live-reranker-model',
            displayName: 'Stage 9 live Reranker model',
            taskKind: AiTaskKind.reranking,
            runtimeKind: AiRuntimeKind.cloud,
            modelIdentifier: modelIdentifier,
            providerId: provider.providerId,
            apiProtocolId:
                AiOrderedCandidateIdsRerankerAdapter.protocolIdentity,
            modelFingerprint: modelFingerprint,
            tokenizerId: AiCl100kBaseTokenizer.tokenizerId,
            tokenizerRevision: AiCl100kBaseTokenizer.tokenizerRevision,
            maxInputTokens: maxInputTokens,
            maxCandidates: maxCandidates,
            maxCandidateTokens: maxCandidateTokens,
            outputProtocolId:
                AiOrderedCandidateIdsRerankerAdapter.protocolIdentity,
          ),
        );
        await repository.saveTaskSelection(
          AiTaskModelSelection(
            taskKind: AiTaskKind.reranking,
            selectionMode: AiTaskModelSelectionMode.explicit,
            modelConfigId: 'yanji-stage9-live-reranker-model',
          ),
        );
        await consentRepository.saveForProvider(
          provider,
          allowUserText: true,
          allowSessionState: false,
          allowKnowledge: true,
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
        integration =
            await AiCloudRerankerAppIntegration.createIfConfigured(
          accessCoordinator: accessCoordinator,
          repository: repository,
          credentialVault: vault,
          httpTransport: transport,
        );
        if (integration == null) {
          throw StateError('LIVE_RERANKER_APP_E2E_INTEGRATION_NOT_CREATED');
        }

        final candidateA = _syntheticCandidate(
          evidenceId: 'synthetic-evidence-a',
          sourceId: 'synthetic-source-a',
          title: 'Synthetic source alpha',
          excerpt:
              'This synthetic passage discusses a distinct sample subject and its context.',
        );
        final candidateB = _syntheticCandidate(
          evidenceId: 'synthetic-evidence-b',
          sourceId: 'synthetic-source-b',
          title: 'Synthetic source beta',
          excerpt:
              'This synthetic passage contains a separate sample fact for ranking.',
        );
        final result = await integration.rerankIfConfigured(
          query:
              'Which synthetic passage best matches the current sample question?',
          candidates: <CandidateEvidence>[candidateA, candidateB],
        );
        if (result == null || result.length != 2) {
          throw StateError('LIVE_RERANKER_APP_E2E_RESULT_INVALID');
        }
        // The App must return exactly the two original evidence objects,
        // once each, regardless of the order chosen by the Provider.
        expect(result.toSet(), <CandidateEvidence>{candidateA, candidateB});
        expect(result.toSet(), hasLength(2));
        expect(liveClient.requestedUris, hasLength(1));
        expect(liveClient.requestedMethods, <String>['POST']);
        final basePath = baseUri.path.replaceFirst(RegExp(r'/+$'), '');
        expect(
          liveClient.requestedUris.map((uri) => uri.path).toList(),
          <String>['$basePath/rerank'],
        );
      } finally {
        integration?.dispose();
        if (integration == null) transport?.close();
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
