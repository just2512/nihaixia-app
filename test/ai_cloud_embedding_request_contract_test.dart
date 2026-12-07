import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/services/ai_cloud_embedding_adapter.dart';

void main() {
  group('AiCloudEmbeddingRequest', () {
    test('takes immutable snapshots of inputs and exact token counts', () {
      final inputs = <String>['query', 'document'];
      final tokenCounts = <int>[2, 7];

      final request = AiCloudEmbeddingRequest(
        inputs: inputs,
        tokenCounts: tokenCounts,
      );

      inputs[0] = 'mutated';
      tokenCounts[0] = 999;

      expect(request.inputs, ['query', 'document']);
      expect(request.tokenCounts, [2, 7]);
      expect(
        () => request.inputs.add('third'),
        throwsUnsupportedError,
      );
      expect(
        () => request.tokenCounts.add(3),
        throwsUnsupportedError,
      );
    });

    test('pins data scope onto a separate immutable Gateway request', () {
      final modelIdentity = AiCloudEmbeddingModelIdentity(
        providerId: 'provider',
        providerBaseUrl: 'https://provider.example.test/v1',
        providerProtocolAdapterId: 'openai-embeddings',
        modelConfigId: 'embedding-model',
        apiProtocolId: 'openai-embeddings-v1',
        modelIdentifier: 'embedding-v1',
        modelFingerprint: 'fingerprint-v1',
        dimension: 3,
        normalization: 'l2',
        tokenizerId: 'tokenizer-v1',
        tokenizerRevision: 'revision-1',
        maxInputTokens: 128,
        maxBatchItems: 4,
      );
      final original = AiCloudEmbeddingRequest(
        inputs: const ['knowledge excerpt'],
        tokenCounts: const [4],
        expectedModelIdentity: modelIdentity,
      );
      final scoped =
          original.withDataScope(AiCloudEmbeddingDataScope.knowledge);

      expect(original.dataScope, AiCloudEmbeddingDataScope.userText);
      expect(scoped.dataScope, AiCloudEmbeddingDataScope.knowledge);
      expect(scoped.inputs, original.inputs);
      expect(scoped.tokenCounts, original.tokenCounts);
      expect(scoped.expectedModelIdentity, same(modelIdentity));
      expect(scoped, isNot(same(original)));
    });

    test('rejects empty, mismatched, blank and non-positive inputs', () {
      expect(
        () => AiCloudEmbeddingRequest(inputs: const [], tokenCounts: const []),
        throwsArgumentError,
      );
      expect(
        () => AiCloudEmbeddingRequest(
          inputs: const ['query'],
          tokenCounts: const [],
        ),
        throwsArgumentError,
      );
      expect(
        () => AiCloudEmbeddingRequest(
          inputs: const ['  '],
          tokenCounts: const [1],
        ),
        throwsArgumentError,
      );
      expect(
        () => AiCloudEmbeddingRequest(
          inputs: const ['query'],
          tokenCounts: const [0],
        ),
        throwsArgumentError,
      );
      expect(
        () => AiCloudEmbeddingRequest(
          inputs: const ['query'],
          tokenCounts: const [-1],
        ),
        throwsArgumentError,
      );
    });
  });

  group('AiCloudEmbeddingResponse', () {
    test('takes a deep immutable snapshot of vectors', () {
      final first = <double>[0.25, 0.75];
      final second = <double>[1.0, 0.0];
      final vectors = <List<double>>[first, second];

      final response = AiCloudEmbeddingResponse(
        embeddings: vectors,
        dimension: 2,
        normalization: 'none',
        reportedModel: 'embedding-model-v1',
        usage: const AiCloudEmbeddingUsage(
          promptTokens: 9,
          totalTokens: 9,
        ),
      );

      first[0] = 99;
      vectors.add(<double>[3.0, 4.0]);

      expect(response.embeddings, [
        [0.25, 0.75],
        [1.0, 0.0],
      ]);
      expect(
        () => response.embeddings.add(<double>[3.0, 4.0]),
        throwsUnsupportedError,
      );
      expect(
        () => response.embeddings.first[0] = 99,
        throwsUnsupportedError,
      );
    });
  });
}
