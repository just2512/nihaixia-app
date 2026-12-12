import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/data/ai_model_config_repository.dart';
import 'package:nihaisha_app/data/database_helper.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_cloud_reranker_app_integration.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('legacy Cloud Reranker row never creates a model or HTTP integration',
      () async {
    sqfliteFfiInit();
    final directory =
        await Directory.systemTemp.createTemp('retired-cloud-reranker-');
    DatabaseHelper.configureTestDatabase(
      'retired-cloud-reranker.db',
      factory: databaseFactoryFfi,
      directoryPath: directory.path,
    );
    try {
      final repository = AiModelConfigRepository();
      final provider = AiProviderConfig(
        providerId: 'legacy-reranker-provider',
        displayName: 'Legacy Reranker Provider',
        protocolAdapterId: 'legacy-reranker-adapter',
        baseUrl: 'https://reranker.example.test/v1',
        credentialRef: 'aicred:v1:legacy-reranker',
      );
      await repository.saveProvider(provider);
      await repository.saveModelConfig(
        AiModelConfig(
          modelConfigId: 'legacy-reranker-model',
          displayName: 'Legacy Cloud Reranker',
          taskKind: AiTaskKind.reranking,
          runtimeKind: AiRuntimeKind.cloud,
          modelIdentifier: 'legacy-reranker-model-id',
          providerId: provider.providerId,
          apiProtocolId: 'legacy-reranker-v1',
          modelFingerprint: 'legacy-fingerprint',
          tokenizerId: 'legacy-tokenizer',
          tokenizerRevision: 'legacy-tokenizer-revision',
          maxInputTokens: 256,
          maxCandidates: 4,
          maxCandidateTokens: 96,
          outputProtocolId: 'ordered-candidate-ids-v1',
        ),
      );
      await repository.saveTaskSelection(
        AiTaskModelSelection(
          taskKind: AiTaskKind.reranking,
          selectionMode: AiTaskModelSelectionMode.explicit,
          modelConfigId: 'legacy-reranker-model',
        ),
      );

      final integration =
          await AiCloudRerankerAppIntegration.createIfConfigured(
        accessCoordinator: null,
        repository: repository,
      );

      expect(integration, isNull);
      expect(
        await repository.getTaskSelection(AiTaskKind.reranking),
        isNotNull,
        reason: 'Legacy rows are retained, not destructively migrated.',
      );
    } finally {
      await DatabaseHelper.closeTestDatabase();
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    }
  });
}
