import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:nihaisha_app/data/ai_model_config_repository.dart';
import 'package:nihaisha_app/data/ai_cloud_reasoning_consent_repository.dart';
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

class _MemoryCredentialStorage implements AiCredentialVaultStorage {
  final Map<String, String> values = <String, String>{};

  @override
  Future<String?> read({required String key}) async => values[key];

  @override
  Future<void> write({required String key, required String value}) async {
    values[key] = value;
  }

  @override
  Future<void> delete({required String key}) async {
    values.remove(key);
  }
}

class _EnabledNativeAccessPlatform implements AiModelAccessPlatform {
  @override
  Future<void> setEnabled(bool enabled) async {}
}

class _RerankerResponseClient extends http.BaseClient {
  final List<Uri> requestedUris = <Uri>[];
  final List<String> requestedMethods = <String>[];
  Map<String, Object?>? requestBody;
  String? authorizationHeader;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request is! http.Request) {
      throw StateError('TEST_RERANKER_EXPECTED_BUFFERED_REQUEST');
    }
    requestedUris.add(request.url);
    requestedMethods.add(request.method);
    authorizationHeader = request.headers['authorization'];
    final decoded = jsonDecode(utf8.decode(request.bodyBytes));
    if (decoded is! Map<String, dynamic>) {
      throw StateError('TEST_RERANKER_REQUEST_BODY_INVALID');
    }
    requestBody = Map<String, Object?>.from(decoded);

    return http.StreamedResponse(
      Stream<List<int>>.value(
        utf8.encode(
          jsonEncode(<String, Object?>{
            'ordered_candidate_ids': <String>[
              'candidate-2',
              'candidate-1',
            ],
          }),
        ),
      ),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    );
  }

  @override
  void close() {}
}

CandidateEvidence _candidate({
  required String evidenceId,
  required String sourceId,
  required String title,
  required String excerpt,
  required String localBacklink,
}) =>
    CandidateEvidence(
      evidenceId: evidenceId,
      sourceId: sourceId,
      origin: CandidateEvidenceOrigin.system,
      materialKind: 'classic_text',
      title: title,
      excerpt: excerpt,
      queryId: 'current-query',
      retrievalMethod: 'test_fixture',
      matchBasis: 'exact_fixture',
      completeness: CandidateEvidenceCompleteness.complete,
      sourceKey: sourceId,
      sourceLabel: 'Synthetic local source',
      localBacklink: localBacklink,
      hasLocalBacklink: true,
      verificationStatus: 'UNKNOWN',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'routes one explicit Cloud Reranker turn through App, consent and Gateway',
    () async {
      sqfliteFfiInit();
      final directory =
          await Directory.systemTemp.createTemp('reranker-app-integration-');
      DatabaseHelper.configureTestDatabase(
        'reranker-app-integration.db',
        factory: databaseFactoryFfi,
        directoryPath: directory.path,
      );

      AiRuntimeAccessCoordinator? accessCoordinator;
      ValueNotifier<EntitlementSnapshot>? entitlement;
      ValueNotifier<bool>? aiEnabled;
      AiCloudRerankerAppIntegration? integration;
      AiHttpTransport? transport;
      try {
        final repository = AiModelConfigRepository();
        // ignore: invalid_use_of_visible_for_testing_member
        final vault = AiCredentialVault.forTesting(
          storage: _MemoryCredentialStorage(),
          platform: TargetPlatform.windows,
        );
        final credentialReference = await vault.createCredential('test-api-key');
        final provider = AiProviderConfig(
          providerId: 'integration-reranker-provider',
          displayName: 'Integration Reranker Provider',
          protocolAdapterId: AiOrderedCandidateIdsRerankerAdapter.adapterIdentity,
          baseUrl: 'https://reranker.example.test/v1',
          credentialRef: credentialReference,
        );
        await repository.saveProvider(provider);
        await repository.saveModelConfig(
          AiModelConfig(
            modelConfigId: 'integration-reranker-model',
            displayName: 'Integration Reranker Model',
            taskKind: AiTaskKind.reranking,
            runtimeKind: AiRuntimeKind.cloud,
            modelIdentifier: 'reranker-model-v1',
            providerId: provider.providerId,
            apiProtocolId:
                AiOrderedCandidateIdsRerankerAdapter.protocolIdentity,
            modelFingerprint: 'synthetic-reranker-fingerprint',
            tokenizerId: AiCl100kBaseTokenizer.tokenizerId,
            tokenizerRevision: AiCl100kBaseTokenizer.tokenizerRevision,
            maxInputTokens: 256,
            maxCandidates: 4,
            maxCandidateTokens: 96,
            outputProtocolId:
                AiOrderedCandidateIdsRerankerAdapter.protocolIdentity,
          ),
        );
        await repository.saveTaskSelection(
          AiTaskModelSelection(
            taskKind: AiTaskKind.reranking,
            selectionMode: AiTaskModelSelectionMode.explicit,
            modelConfigId: 'integration-reranker-model',
          ),
        );
        await AiCloudReasoningConsentRepository().saveForProvider(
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

        final client = _RerankerResponseClient();
        transport = AiHttpTransport(client: client);
        integration =
            await AiCloudRerankerAppIntegration.createIfConfigured(
          accessCoordinator: accessCoordinator,
          repository: repository,
          credentialVault: vault,
          httpTransport: transport,
        );
        expect(integration, isNotNull);
        final configuredIntegration = integration!;

        final first = _candidate(
          evidenceId: 'local-evidence-a',
          sourceId: 'local-source-a',
          title: 'Synthetic first source',
          excerpt: 'Synthetic passage alpha contains the first local marker.',
          localBacklink: 'knowledge://synthetic/first',
        );
        final second = _candidate(
          evidenceId: 'local-evidence-b',
          sourceId: 'local-source-b',
          title: 'Synthetic second source',
          excerpt: 'Synthetic passage beta contains the second local marker.',
          localBacklink: 'knowledge://synthetic/second',
        );
        final reranked = await configuredIntegration.rerankIfConfigured(
          query: 'Which synthetic passage best matches the current question?',
          candidates: <CandidateEvidence>[first, second],
        );

        expect(reranked, hasLength(2));
        expect(identical(reranked![0], second), isTrue);
        expect(identical(reranked[1], first), isTrue);
        expect(client.requestedUris, hasLength(1));
        expect(client.requestedMethods, <String>['POST']);
        expect(
          client.requestedUris.single.toString(),
          'https://reranker.example.test/v1/rerank',
        );
        expect(client.authorizationHeader, 'Bearer test-api-key');

        final body = client.requestBody!;
        expect(body.keys.toSet(), <String>{'model', 'query', 'candidates'});
        expect(body['model'], 'reranker-model-v1');
        final projected = body['candidates']! as List;
        expect(projected, hasLength(2));
        for (final candidate in projected) {
          expect(
            (candidate as Map).keys.toSet(),
            <String>{'id', 'title', 'text'},
          );
        }
        final serialized = jsonEncode(body);
        for (final privateField in [
          'local-source-a',
          'local-source-b',
          'local-evidence-a',
          'local-evidence-b',
          'knowledge://',
          'verificationStatus',
          'sessionId',
        ]) {
          expect(serialized, isNot(contains(privateField)));
        }

        // The screen may retain this App integration between turns. An
        // explicit user cancellation must return to the existing deterministic
        // ranking path instead of treating cancellation as a Provider failure.
        await repository.saveTaskSelection(
          AiTaskModelSelection(
            taskKind: AiTaskKind.reranking,
            selectionMode: AiTaskModelSelectionMode.deterministicUnconfigured,
          ),
        );
        final cancelled = await configuredIntegration.rerankIfConfigured(
          query: 'Which synthetic passage best matches the current question?',
          candidates: <CandidateEvidence>[first, second],
        );
        expect(cancelled, isNull);
        expect(client.requestedUris, hasLength(1));
        expect(client.requestedMethods, <String>['POST']);
      } finally {
        integration?.dispose();
        if (integration == null) transport?.close();
        accessCoordinator?.dispose();
        entitlement?.dispose();
        aiEnabled?.dispose();
        await DatabaseHelper.closeTestDatabase();
        if (await directory.exists()) {
          await directory.delete(recursive: true);
        }
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
