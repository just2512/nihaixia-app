import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:nihaisha_app/data/ai_cloud_reasoning_consent_repository.dart';
import 'package:nihaisha_app/data/ai_model_config_repository.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_cl100k_base_tokenizer.dart';
import 'package:nihaisha_app/services/ai_cloud_embedding_adapter.dart';
import 'package:nihaisha_app/services/ai_http_transport.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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
  test(
    'standalone Cloud Embedding provider adapter uses exact model identity and persisted consent',
    () async {
      final enabled =
          Platform.environment['YANJI_CLOUD_EMBEDDING_E2E'] == '1';
      if (!enabled) {
        markTestSkipped(
          'Set YANJI_CLOUD_EMBEDDING_E2E=1 to run the explicit live Provider E2E.',
        );
      }

      String requiredEnvironment(String key) {
        final value = Platform.environment[key];
        if (value == null || value.trim().isEmpty) {
          throw StateError('CLOUD_EMBEDDING_E2E_CONFIG_MISSING:$key');
        }
        return value.trim();
      }

      int positiveEnvironmentInt(String key) {
        final value = int.tryParse(requiredEnvironment(key));
        if (value == null || value <= 0) {
          throw StateError('CLOUD_EMBEDDING_E2E_CONFIG_INVALID:$key');
        }
        return value;
      }

      if (requiredEnvironment('YANJI_CLOUD_EMBEDDING_E2E_CONFIRM') != 'yes') {
        throw StateError('CLOUD_EMBEDDING_E2E_EXPLICIT_OPT_IN_REQUIRED');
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
        throw StateError('CLOUD_EMBEDDING_E2E_BATCH_LIMIT_TOO_SMALL');
      }

      final baseUri = Uri.tryParse(baseUrl);
      if (baseUri == null ||
          baseUri.scheme.toLowerCase() != 'https' ||
          baseUri.host.isEmpty ||
          baseUri.userInfo.isNotEmpty ||
          baseUri.hasQuery ||
          baseUri.hasFragment) {
        throw StateError('CLOUD_EMBEDDING_E2E_BASE_URL_INVALID');
      }

      sqfliteFfiInit();
      final databaseDirectory = await Directory.systemTemp.createTemp(
        'yanji-live-cloud-embedding-provider-e2e-',
      );
      // ignore: invalid_use_of_visible_for_testing_member
      DatabaseHelper.configureTestDatabase(
        'yanji-live-cloud-embedding-provider-e2e.db',
        factory: databaseFactoryFfi,
        directoryPath: databaseDirectory.path,
      );

      AiHttpTransport? transport;
      try {
        final repository = AiModelConfigRepository();
        final consentRepository = AiCloudReasoningConsentRepository();
        final provider = AiProviderConfig(
          providerId: 'yanji-live-cloud-embedding-provider',
          displayName: 'Live Cloud Embedding Provider',
          protocolAdapterId: AiOpenAiEmbeddingAdapter.adapterIdentity,
          baseUrl: baseUrl,
        );
        await repository.saveProvider(provider);

        final model = AiModelConfig(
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
        );
        await consentRepository.saveForProvider(
          provider,
          allowUserText: true,
          allowSessionState: false,
          allowKnowledge: false,
        );
        final consent = await consentRepository.loadForProvider(provider);
        expect(consent, isNotNull);
        expect(consent!.allowUserText, isTrue);
        expect(consent.allowKnowledge, isFalse);

        final tokenizer = await AiCl100kBaseTokenizer.load();
        expect(tokenizer.isExact, isTrue);
        const inputs = <String>[
          'Synthetic user-text fixture: a blue ceramic vessel beside a river stone.',
          'Synthetic user-text fixture: a copper bell beside a wooden garden gate.',
        ];
        final tokenCounts = await Future.wait(
          inputs.map(tokenizer.countTokens),
        );
        expect(tokenCounts.every((count) => count > 0), isTrue);
        expect(tokenCounts.every((count) => count <= maxInputTokens), isTrue);

        final liveClient = _RecordingLiveHttpClient();
        transport = AiHttpTransport(client: liveClient);
        final adapter = AiOpenAiEmbeddingAdapter(
          transport: transport,
          loadConsent: consentRepository.loadForProvider,
        );
        final resolved = AiResolvedTaskModel(
          requestedTaskKind: AiTaskKind.embedding,
          selectionMode: AiTaskModelSelectionMode.explicit,
          modelConfig: model,
          provider: provider,
        );
        final response = await adapter.invoke(
          model: resolved,
          request: AiCloudEmbeddingRequest(
            inputs: inputs,
            tokenCounts: tokenCounts,
            dataScope: AiCloudEmbeddingDataScope.userText,
          ),
          credential: apiKey,
        );
        expect(response, isA<AiCloudEmbeddingResponse>());
        final embeddings = response as AiCloudEmbeddingResponse;
        expect(embeddings.dimension, dimension);
        expect(embeddings.embeddings, hasLength(inputs.length));
        for (final vector in embeddings.embeddings) {
          expect(vector, hasLength(dimension));
          expect(vector.every((value) => value.isFinite), isTrue);
          final norm = vector.fold<double>(
            0,
            (sum, value) => sum + value * value,
          );
          expect(norm, closeTo(1, 1e-5));
        }

        final basePath = baseUri.path.replaceFirst(RegExp(r'/+$'), '');
        expect(liveClient.requestedUris, hasLength(1));
        expect(liveClient.requestedMethods, <String>['POST']);
        expect(liveClient.requestedUris.single.scheme, 'https');
        expect(
          liveClient.requestedUris.single.path,
          '$basePath/embeddings',
        );
      } finally {
        transport?.close();
        // ignore: invalid_use_of_visible_for_testing_member
        await DatabaseHelper.closeTestDatabase();
        if (await databaseDirectory.exists()) {
          await databaseDirectory.delete(recursive: true);
        }
      }
    },
  );
}
