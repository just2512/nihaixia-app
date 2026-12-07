import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/ai_evidence.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_cloud_embedding_app_retrieval.dart';
import 'package:nihaisha_app/services/ai_cloud_embedding_adapter.dart';
import 'package:nihaisha_app/services/ai_cl100k_base_tokenizer.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';

AiResolvedTaskModel _cloudEmbedding({
  String tokenizerId = AiCl100kBaseTokenizer.tokenizerId,
  String tokenizerRevision = AiCl100kBaseTokenizer.tokenizerRevision,
}) {
  final model = AiModelConfig(
    modelConfigId: 'cloud-embedding-model',
    displayName: 'Cloud Embedding',
    taskKind: AiTaskKind.embedding,
    runtimeKind: AiRuntimeKind.cloud,
    modelIdentifier: 'embedding-model-id',
    providerId: 'provider-1',
    apiProtocolId: AiOpenAiEmbeddingAdapter.protocolIdentity,
    modelFingerprint: 'embedding-fingerprint',
    tokenizerId: tokenizerId,
    tokenizerRevision: tokenizerRevision,
    maxInputTokens: 8192,
    embeddingDimension: 3,
    embeddingNormalization: 'l2',
    maxBatchItems: 16,
  );
  final provider = AiProviderConfig(
    providerId: 'provider-1',
    displayName: 'Provider',
    protocolAdapterId: AiOpenAiEmbeddingAdapter.adapterIdentity,
    baseUrl: 'https://api.example.test/v1',
  );
  return AiResolvedTaskModel(
    requestedTaskKind: AiTaskKind.embedding,
    selectionMode: AiTaskModelSelectionMode.explicit,
    modelConfig: model,
    provider: provider,
  );
}

AiResolvedTaskModel _localEmbedding() {
  final model = AiModelConfig(
    modelConfigId: 'local-embedding-model',
    displayName: 'Local Embedding',
    taskKind: AiTaskKind.embedding,
    runtimeKind: AiRuntimeKind.local,
    modelIdentifier: 'local-embedding-id',
    localAssetId: 'local-embedding-asset',
    modelFingerprint: 'local-embedding-fingerprint',
    maxInputTokens: 512,
    embeddingDimension: 3,
    embeddingNormalization: 'l2',
    maxBatchItems: 8,
  );
  return AiResolvedTaskModel(
    requestedTaskKind: AiTaskKind.embedding,
    selectionMode: AiTaskModelSelectionMode.explicit,
    modelConfig: model,
  );
}

CandidateEvidenceBatch _emptyBatch({
  required String requestId,
  required String originalQuery,
  String queryId = 'embedding-query',
  String embeddingQuery = 'query',
  CandidateEvidenceBatchStatus status = CandidateEvidenceBatchStatus.missing,
  List<String> diagnostics = const ['AI_EMBEDDING_VECTOR_NO_MATCHES'],
}) =>
    CandidateEvidenceBatch(
      requestId: requestId,
      originalQuery: originalQuery,
      derivedQueries: [
        DerivedEvidenceQuery(
          queryId: queryId,
          query: embeddingQuery,
          reasons: const ['CURRENT_USER_TEXT'],
        ),
      ],
      status: status,
      candidates: const [],
      diagnostics: diagnostics,
    );

void main() {
  test('unconfigured Embedding task selection returns null and never dispatches', () async {
    var dispatchCount = 0;
    final app = AiCloudEmbeddingAppRetrieval.forTesting(
      resolveIfConfigured: () async => null,
      retrieve: ({
        required requestId,
        required originalQuery,
        required embeddingQuery,
        required queryId,
        required topK,
      }) async {
        dispatchCount++;
        return _emptyBatch(
          requestId: requestId,
          originalQuery: originalQuery,
        );
      },
    );

    final result = await app.retrieveIfConfigured(
      requestId: 'request-1',
      originalQuery: 'history plus current turn',
      embeddingQuery: 'current turn only',
      queryId: 'embedding-query',
    );

    expect(result, isNull);
    expect(dispatchCount, 0);
  });

  test('explicit Local Embedding selection fails without Cloud fallback', () async {
    final app = AiCloudEmbeddingAppRetrieval.forTesting(
      resolveIfConfigured: () async => _localEmbedding(),
      retrieve: ({
        required requestId,
        required originalQuery,
        required embeddingQuery,
        required queryId,
        required topK,
      }) async => _emptyBatch(
        requestId: requestId,
        originalQuery: originalQuery,
      ),
    );

    await expectLater(
      app.retrieveIfConfigured(
        requestId: 'request-2',
        originalQuery: 'query',
        embeddingQuery: 'query',
        queryId: 'embedding-query',
      ),
      throwsA(
        isA<AiCloudEmbeddingAppRetrievalException>().having(
          (error) => error.code,
          'code',
          'AI_EMBEDDING_LOCAL_RUNTIME_NOT_REGISTERED',
        ),
      ),
    );
  });

  test('unknown tokenizer identity fails before any Cloud retrieval', () async {
    final app = AiCloudEmbeddingAppRetrieval.forTesting(
      resolveIfConfigured: () async => _cloudEmbedding(
        tokenizerId: 'unknown-provider-tokenizer',
        tokenizerRevision: 'unknown-revision',
      ),
      retrieve: ({
        required requestId,
        required originalQuery,
        required embeddingQuery,
        required queryId,
        required topK,
      }) async => throw StateError('must not dispatch'),
    );

    await expectLater(
      app.retrieveIfConfigured(
        requestId: 'request-3',
        originalQuery: 'query',
        embeddingQuery: 'query',
        queryId: 'embedding-query',
      ),
      throwsA(
        isA<AiCloudEmbeddingAppRetrievalException>().having(
          (error) => error.code,
          'code',
          'AI_EMBEDDING_TOKENIZER_IDENTITY_UNSUPPORTED',
        ),
      ),
    );
  });

  test('only the explicitly supplied current-turn text is passed to retrieval', () async {
    String? capturedOriginalQuery;
    String? capturedEmbeddingQuery;
    String? capturedQueryId;
    final app = AiCloudEmbeddingAppRetrieval.forTesting(
      resolveIfConfigured: () async => _cloudEmbedding(),
      retrieve: ({
        required requestId,
        required originalQuery,
        required embeddingQuery,
        required queryId,
        required topK,
      }) async {
        capturedOriginalQuery = originalQuery;
        capturedEmbeddingQuery = embeddingQuery;
        capturedQueryId = queryId;
        return _emptyBatch(
          requestId: requestId,
          originalQuery: originalQuery,
          queryId: queryId,
          embeddingQuery: embeddingQuery,
        );
      },
    );

    final result = await app.retrieveIfConfigured(
      requestId: 'request-4',
      originalQuery: 'earlier conversation history + current turn',
      embeddingQuery: 'current user-authored turn only',
      queryId: 'embedding-query',
    );

    expect(result, isNotNull);
    expect(capturedOriginalQuery, 'earlier conversation history + current turn');
    expect(capturedEmbeddingQuery, 'current user-authored turn only');
    expect(capturedEmbeddingQuery, isNot(contains('earlier conversation history')));
    expect(capturedQueryId, 'embedding-query');
  });

  test('rejects a retrieval result bound to a different query ID or text', () async {
    for (final mismatch in [
      (queryId: 'different-query-id', embeddingQuery: 'query'),
      (queryId: 'embedding-query', embeddingQuery: 'different query'),
    ]) {
      final app = AiCloudEmbeddingAppRetrieval.forTesting(
        resolveIfConfigured: () async => _cloudEmbedding(),
        retrieve: ({
          required requestId,
          required originalQuery,
          required embeddingQuery,
          required queryId,
          required topK,
        }) async => _emptyBatch(
          requestId: requestId,
          originalQuery: originalQuery,
          queryId: mismatch.queryId,
          embeddingQuery: mismatch.embeddingQuery,
        ),
      );

      await expectLater(
        app.retrieveIfConfigured(
          requestId: 'request-query-binding',
          originalQuery: 'original question',
          embeddingQuery: 'query',
          queryId: 'embedding-query',
        ),
        throwsA(
          isA<AiCloudEmbeddingAppRetrievalException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_EMBEDDING_RESULT_QUERY_MISMATCH',
          ),
        ),
      );
    }
  });

  test('missing active index fails instead of silently falling back', () async {
    final app = AiCloudEmbeddingAppRetrieval.forTesting(
      resolveIfConfigured: () async => _cloudEmbedding(),
      retrieve: ({
        required requestId,
        required originalQuery,
        required embeddingQuery,
        required queryId,
        required topK,
      }) async => _emptyBatch(
        requestId: requestId,
        originalQuery: originalQuery,
        diagnostics: const ['AI_EMBEDDING_VECTOR_INDEX_NOT_CONFIGURED'],
      ),
    );

    await expectLater(
      app.retrieveIfConfigured(
        requestId: 'request-5',
        originalQuery: 'query',
        embeddingQuery: 'query',
        queryId: 'embedding-query',
      ),
      throwsA(
        isA<AiCloudEmbeddingAppRetrievalException>().having(
          (error) => error.code,
          'code',
          'AI_EMBEDDING_VECTOR_INDEX_NOT_CONFIGURED',
        ),
      ),
    );
  });

  test('valid active index with zero matches is a normal empty batch', () async {
    final app = AiCloudEmbeddingAppRetrieval.forTesting(
      resolveIfConfigured: () async => _cloudEmbedding(),
      retrieve: ({
        required requestId,
        required originalQuery,
        required embeddingQuery,
        required queryId,
        required topK,
      }) async => _emptyBatch(
        requestId: requestId,
        originalQuery: originalQuery,
      ),
    );

    final result = await app.retrieveIfConfigured(
      requestId: 'request-6',
      originalQuery: 'query',
      embeddingQuery: 'query',
      queryId: 'embedding-query',
    );

    expect(result?.status, CandidateEvidenceBatchStatus.missing);
    expect(result?.diagnostics, contains('AI_EMBEDDING_VECTOR_NO_MATCHES'));
  });

  test('partial or unknown retrieval batches fail closed', () async {
    for (final status in [
      CandidateEvidenceBatchStatus.partial,
      CandidateEvidenceBatchStatus.unknown,
      CandidateEvidenceBatchStatus.failed,
    ]) {
      final app = AiCloudEmbeddingAppRetrieval.forTesting(
        resolveIfConfigured: () async => _cloudEmbedding(),
        retrieve: ({
          required requestId,
          required originalQuery,
          required embeddingQuery,
          required queryId,
          required topK,
        }) async => _emptyBatch(
          requestId: requestId,
          originalQuery: originalQuery,
          status: status,
          diagnostics: const ['INJECTED_INCOMPLETE_RETRIEVAL'],
        ),
      );

      await expectLater(
        app.retrieveIfConfigured(
          requestId: 'request-7',
          originalQuery: 'query',
          embeddingQuery: 'query',
          queryId: 'embedding-query',
        ),
        throwsA(isA<AiCloudEmbeddingAppRetrievalException>().having(
          (error) => error.code,
          'code',
          'AI_CLOUD_EMBEDDING_RETRIEVAL_INCOMPLETE',
        )),
      );
    }
  });
}
