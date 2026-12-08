import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:nihaisha_app/data/ai_cloud_reasoning_consent_repository.dart';
import 'package:nihaisha_app/data/ai_model_config_repository.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/licensing/ai_model_access_platform.dart';
import 'package:nihaisha_app/models/ai_embedding_index_generation.dart';
import 'package:nihaisha_app/models/ai_evidence.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_cloud_embedding_adapter.dart';
import 'package:nihaisha_app/services/ai_cloud_embedding_app_retrieval.dart';
import 'package:nihaisha_app/services/ai_cl100k_base_tokenizer.dart';
import 'package:nihaisha_app/services/ai_cl100k_embedding_token_counter.dart';
import 'package:nihaisha_app/services/ai_credential_vault.dart';
import 'package:nihaisha_app/services/ai_embedding_chunker.dart';
import 'package:nihaisha_app/services/ai_embedding_classic_source_catalog.dart';
import 'package:nihaisha_app/services/ai_embedding_index_build_service.dart';
import 'package:nihaisha_app/services/ai_http_transport.dart';
import 'package:nihaisha_app/services/ai_model_gateway.dart';
import 'package:nihaisha_app/services/ai_runtime_access_coordinator.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';
import 'package:nihaisha_app/services/ai_token_budget_policy.dart';
import 'package:nihaisha_app/services/ai_vector_index_store.dart';
import 'package:nihaisha_app/services/entitlement_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _LiveCredentialStorage implements AiCredentialVaultStorage {
// ignore: invalid_use_of_visible_for_testing_member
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

/// The source reader returns only synthetic fixtures. It never loads the
/// user's bundled or private knowledge base during a Provider E2E run.
class _SyntheticEmbeddingSourceCatalog extends AiEmbeddingClassicSourceCatalog {
  @override
  Future<List<AiEmbeddingSourceDocument>> load() async => [
        AiEmbeddingSourceDocument.create(
          sourceId:
              'synthetic-alpha:knowledge://synthetic-live-e2e/asset-alpha',
          sourceVersion: 'synthetic-source-v1',
          materialKind: 'synthetic_live_e2e',
          title: 'Synthetic passage alpha',
          sourceKey: 'synthetic-alpha',
          sourceLabel: 'Synthetic live Provider fixture',
          localBacklink: 'knowledge://synthetic-live-e2e/asset-alpha',
          hasLocalBacklink: true,
          contentCompleteness: 'complete',
          content:
              'Synthetic alpha passage: a blue ceramic vessel is placed beside a small river stone.',
          assetId: 'knowledge://synthetic-live-e2e/asset-alpha',
        ),
        AiEmbeddingSourceDocument.create(
          sourceId:
              'synthetic-beta:knowledge://synthetic-live-e2e/asset-beta',
          sourceVersion: 'synthetic-source-v1',
          materialKind: 'synthetic_live_e2e',
          title: 'Synthetic passage beta',
          sourceKey: 'synthetic-beta',
          sourceLabel: 'Synthetic live Provider fixture',
          localBacklink: 'knowledge://synthetic-live-e2e/asset-beta',
          hasLocalBacklink: true,
          contentCompleteness: 'complete',
          content:
              'Synthetic beta passage: a copper bell hangs beside a wooden garden gate.',
          assetId: 'knowledge://synthetic-live-e2e/asset-beta',
        ),
      ];
}

/// Records only endpoint and method metadata. It never retains or prints
/// request headers, body bytes, response body bytes or Provider credentials.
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
  // AiRuntimeAccessCoordinator requires WidgetsBindingObserver support.
  // A normal Widgets binding preserves the real dart:io HttpClient; the
  // TestWidgets binding used by widget tests installs a fake HTTP override.
  WidgetsFlutterBinding.ensureInitialized();

  test(
    'builds a synthetic Cloud Embedding index and retrieves it through App composition',
    () async {
      String requiredEnvironment(String key) {
        final value = Platform.environment[key];
        if (value == null || value.trim().isEmpty) {
          throw StateError('CLOUD_EMBEDDING_APP_E2E_CONFIG_MISSING:$key');
        }
        return value.trim();
      }

      int positiveEnvironmentInt(String key) {
        final value = int.tryParse(requiredEnvironment(key));
        if (value == null || value <= 0) {
          throw StateError('CLOUD_EMBEDDING_APP_E2E_CONFIG_INVALID:$key');
        }
        return value;
      }

      if (requiredEnvironment('YANJI_CLOUD_EMBEDDING_E2E_CONFIRM') != 'yes') {
        throw StateError('CLOUD_EMBEDDING_APP_E2E_EXPLICIT_OPT_IN_REQUIRED');
      }
      final baseUrl = requiredEnvironment('YANJI_CLOUD_EMBEDDING_E2E_BASE_URL');
      final apiKey = requiredEnvironment('YANJI_CLOUD_EMBEDDING_E2E_API_KEY');
      final modelIdentifier =
          requiredEnvironment('YANJI_CLOUD_EMBEDDING_E2E_MODEL_ID');
      final modelFingerprint =
          requiredEnvironment('YANJI_CLOUD_EMBEDDING_E2E_MODEL_FINGERPRINT');
      final dimension =
          positiveEnvironmentInt('YANJI_CLOUD_EMBEDDING_E2E_DIMENSION');
      final maxInputTokens = positiveEnvironmentInt(
        'YANJI_CLOUD_EMBEDDING_E2E_MAX_INPUT_TOKENS',
      );
      final maxBatchItems = positiveEnvironmentInt(
        'YANJI_CLOUD_EMBEDDING_E2E_MAX_BATCH_ITEMS',
      );
      if (maxBatchItems < 2) {
        throw StateError('CLOUD_EMBEDDING_APP_E2E_BATCH_LIMIT_TOO_SMALL');
      }

      final baseUri = Uri.tryParse(baseUrl);
      if (baseUri == null ||
          baseUri.scheme.toLowerCase() != 'https' ||
          baseUri.host.isEmpty ||
          baseUri.userInfo.isNotEmpty ||
          baseUri.hasQuery ||
          baseUri.hasFragment) {
        throw StateError('CLOUD_EMBEDDING_APP_E2E_BASE_URL_INVALID');
      }

      sqfliteFfiInit();
      final databaseDirectory = await Directory.systemTemp.createTemp(
        'yanji-live-cloud-embedding-app-e2e-',
      );
      // ignore: invalid_use_of_visible_for_testing_member
      DatabaseHelper.configureTestDatabase(
        'yanji-live-cloud-embedding-app-e2e.db',
        factory: databaseFactoryFfi,
        directoryPath: databaseDirectory.path,
      );

      AiRuntimeAccessCoordinator? accessCoordinator;
      ValueNotifier<EntitlementSnapshot>? entitlement;
      ValueNotifier<bool>? aiEnabled;
      AiHttpTransport? transport;
      AiCloudEmbeddingAppRetrieval? appRetrieval;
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
          providerId: 'yanji-live-cloud-embedding-provider',
          displayName: 'Live Cloud Embedding Provider',
          protocolAdapterId: AiOpenAiEmbeddingAdapter.adapterIdentity,
          baseUrl: baseUrl,
          credentialRef: credentialReference,
        );
        await repository.saveProvider(provider);
        await repository.saveModelConfig(
          AiModelConfig(
            modelConfigId: 'yanji-live-cloud-embedding-model',
            displayName: 'Live Cloud Embedding model',
            taskKind: AiTaskKind.embedding,
            runtimeKind: AiRuntimeKind.cloud,
            modelIdentifier: modelIdentifier,
            providerId: provider.providerId,
            apiProtocolId: AiOpenAiEmbeddingAdapter.protocolIdentity,
            modelFingerprint: modelFingerprint,
            tokenizerId: AiCl100kBaseTokenizer.tokenizerId,
            tokenizerRevision: AiCl100kBaseTokenizer.tokenizerRevision,
            maxInputTokens: maxInputTokens,
            embeddingDimension: dimension,
            embeddingNormalization: 'l2',
            maxBatchItems: maxBatchItems,
          ),
        );
        await repository.saveTaskSelection(
          AiTaskModelSelection(
            taskKind: AiTaskKind.embedding,
            selectionMode: AiTaskModelSelectionMode.explicit,
            modelConfigId: 'yanji-live-cloud-embedding-model',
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

        final liveClient = _RecordingLiveHttpClient();
        transport = AiHttpTransport(client: liveClient);
        final resolver = AiTaskModelResolver(
          repository: repository,
          credentialVault: vault,
        );
        final tokenizer = await AiCl100kBaseTokenizer.load();
        final tokenCounter = AiCl100kEmbeddingTokenCounter(tokenizer);
        final vectorStore = AiVectorIndexStore();
        final sourceCatalog = _SyntheticEmbeddingSourceCatalog();

        final gateway = AiModelGateway(
          accessCoordinator: accessCoordinator,
          taskModelResolver: resolver,
          credentialVault: vault,
          adapterRegistry: AiModelTaskAdapterRegistry([
            AiOpenAiEmbeddingAdapter(
              transport: transport,
              loadConsent: consentRepository.loadForProvider,
            ),
          ]),
          tokenBudgetPolicy: const AiTokenBudgetPolicy(),
        );
        final invocationService = AiCloudEmbeddingInvocationService.fromDependencies(
          taskModelResolver: resolver,
          consentRepository: consentRepository,
          gateway: gateway,
        );
        final indexBuilder = AiEmbeddingIndexBuildService.fromCloudInvocation(
          store: vectorStore,
          taskModelResolver: resolver,
          invocationService: invocationService,
          tokenCounter: tokenCounter,
          chunker: const AiEmbeddingChunker(),
        );
        final sources = await sourceCatalog.load();
        final buildResult = await indexBuilder.build(
          generationId: 'cloud-embedding-live-e2e',
          sources: sources,
        );
        expect(
          buildResult.generation.status,
          AiEmbeddingIndexGenerationStatus.active,
        );
        expect(buildResult.sourceCount, 2);
        expect(buildResult.chunkCount, 2);
        expect(buildResult.batchCount, 1);

        appRetrieval = await AiCloudEmbeddingAppRetrieval.createIfConfigured(
          accessCoordinator: accessCoordinator,
          repository: repository,
          credentialVault: vault,
          httpTransport: transport,
          sourceCatalog: sourceCatalog,
        );
        if (appRetrieval == null) {
          throw StateError('CLOUD_EMBEDDING_APP_E2E_RETRIEVAL_NOT_CREATED');
        }

        final result = await appRetrieval.retrieveIfConfigured(
          requestId: 'cloud-embedding-live-e2e-request',
          originalQuery: 'Which synthetic passage describes the blue vessel?',
          embeddingQuery: 'blue vessel near a river stone',
          queryId: 'cloud-embedding-live-e2e-query',
          topK: 2,
        );
        if (result == null) {
          throw StateError('CLOUD_EMBEDDING_APP_E2E_RESULT_NOT_CONFIGURED');
        }
        expect(result.status, CandidateEvidenceBatchStatus.retrieved);
        expect(result.requestId, 'cloud-embedding-live-e2e-request');
        expect(result.originalQuery, 'Which synthetic passage describes the blue vessel?');
        expect(result.candidates, hasLength(2));
        expect(
          result.candidates.map((candidate) => candidate.sourceId).toSet(),
          {
            'synthetic-alpha:knowledge://synthetic-live-e2e/asset-alpha',
            'synthetic-beta:knowledge://synthetic-live-e2e/asset-beta',
          },
        );
        for (final candidate in result.candidates) {
          expect(candidate.origin, CandidateEvidenceOrigin.appData);
          expect(candidate.retrievalMethod, 'AI_EMBEDDING_VECTOR');
          expect(candidate.verificationStatus, 'UNKNOWN');
          expect(candidate.localBacklink, startsWith('knowledge://synthetic-live-e2e/'));
        }

        final basePath = baseUri.path.replaceFirst(RegExp(r'/+$'), '');
        expect(liveClient.requestedUris, hasLength(2));
        expect(liveClient.requestedMethods, <String>['POST', 'POST']);
        expect(
          liveClient.requestedUris.map((uri) => uri.path).toList(),
          <String>['$basePath/embeddings', '$basePath/embeddings'],
        );
      } finally {
        appRetrieval?.dispose();
        if (appRetrieval == null) transport?.close();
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
  );
}
