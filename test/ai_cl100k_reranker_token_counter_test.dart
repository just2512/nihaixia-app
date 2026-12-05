import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nihaisha_app/models/ai_evidence.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/services/ai_cl100k_base_tokenizer.dart';
import 'package:nihaisha_app/services/ai_cloud_reranker_request_builder.dart';
import 'package:nihaisha_app/services/ai_cl100k_reranker_token_counter.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';
import 'package:nihaisha_app/services/ai_tokenizer_model_binding.dart';

class _RepositoryAssetBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    if (key != AiCl100kBaseTokenizer.vocabularyAssetPath) {
      throw StateError('Unexpected tokenizer asset path: $key');
    }
    final bytes = await File(key).readAsBytes();
    return ByteData.sublistView(Uint8List.fromList(bytes));
  }
}

Future<AiCl100kBaseTokenizer> _loadTokenizer() {
  return AiCl100kBaseTokenizer.load(
    assetBundle: _RepositoryAssetBundle(),
  );
}

AiResolvedTaskModel _resolved({
  AiTaskKind requestedTaskKind = AiTaskKind.reranking,
  AiTaskModelSelectionMode selectionMode = AiTaskModelSelectionMode.explicit,
  bool enabled = true,
  String? tokenizerId = AiCl100kBaseTokenizer.tokenizerId,
  String? tokenizerRevision = AiCl100kBaseTokenizer.tokenizerRevision,
  String providerId = 'reranker-provider',
  String providerBaseUrl = 'https://reranker.example.test/v1',
  String modelFingerprint = 'reranker-fingerprint-1',
}) {
  final model = AiModelConfig(
    modelConfigId: 'reranker-model-config',
    displayName: 'Pinned cl100k Reranker',
    taskKind: AiTaskKind.reranking,
    runtimeKind: AiRuntimeKind.cloud,
    modelIdentifier: 'reranker-model-v1',
    providerId: providerId,
    apiProtocolId: 'ordered-candidate-ids-v1',
    enabled: enabled,
    modelFingerprint: modelFingerprint,
    tokenizerId: tokenizerId,
    tokenizerRevision: tokenizerRevision,
    maxInputTokens: 4096,
    maxCandidates: 20,
    maxCandidateTokens: 512,
    outputProtocolId: 'ordered-candidate-ids-v1',
  );
  final provider = AiProviderConfig(
    providerId: providerId,
    displayName: 'Reranker Provider',
    protocolAdapterId: 'ordered-candidate-ids',
    baseUrl: providerBaseUrl,
    credentialRef: 'aicred:v1:reranker-test',
    enabled: true,
  );
  return AiResolvedTaskModel(
    requestedTaskKind: requestedTaskKind,
    selectionMode: selectionMode,
    modelConfig: model,
    provider: provider,
    credentialRef: provider.credentialRef,
  );
}

void main() {
  group('AiCl100kRerankerTokenCounter', () {
    test(
      'binds exact cl100k identity to an explicit Cloud Reranker model',
      () async {
        final tokenizer = await _loadTokenizer();
        final resolved = _resolved();
        final counter = AiCl100kRerankerTokenCounter.bind(
          resolvedModel: resolved,
          tokenizer: tokenizer,
        );

        expect(counter.tokenizerId, AiCl100kBaseTokenizer.tokenizerId);
        expect(
          counter.tokenizerRevision,
          AiCl100kBaseTokenizer.tokenizerRevision,
        );
        expect(counter.modelBinding.matchesResolved(resolved), isTrue);
        expect(
          await counter.countTokens('antidisestablishmentarianism'),
          6,
        );
      },
    );

    test('rejects missing, UNKNOWN or mismatched tokenizer metadata', () async {
      final tokenizer = await _loadTokenizer();
      final invalidModels = [
        _resolved(tokenizerId: null),
        _resolved(tokenizerRevision: 'UNKNOWN'),
        _resolved(tokenizerId: 'o200k_base'),
        _resolved(tokenizerRevision: 'another-cl100k-revision'),
      ];

      for (final resolved in invalidModels) {
        expect(
          () => AiCl100kRerankerTokenCounter.bind(
            resolvedModel: resolved,
            tokenizer: tokenizer,
          ),
          throwsA(isA<AiCl100kRerankerTokenCounterException>()),
        );
      }
    });

    test('rejects disabled, wrong-task and non-explicit selections', () async {
      final tokenizer = await _loadTokenizer();
      final invalidModels = [
        _resolved(enabled: false),
        _resolved(requestedTaskKind: AiTaskKind.embedding),
        _resolved(selectionMode: AiTaskModelSelectionMode.inheritTextReasoning),
      ];

      for (final resolved in invalidModels) {
        expect(
          () => AiCl100kRerankerTokenCounter.bind(
            resolvedModel: resolved,
            tokenizer: tokenizer,
          ),
          throwsA(isA<AiCl100kRerankerTokenCounterException>()),
        );
      }
    });

    test('propagates reserved-token rejection from the exact tokenizer', () async {
      final tokenizer = await _loadTokenizer();
      final counter = AiCl100kRerankerTokenCounter.bind(
        resolvedModel: _resolved(),
        tokenizer: tokenizer,
      );

      await expectLater(
        counter.countTokens('query <|fim_prefix|> text'),
        throwsA(
          isA<AiExactTokenizerException>().having(
            (error) => error.code,
            'code',
            'AI_TOKENIZER_RESERVED_SPECIAL_TOKEN_INPUT_UNSUPPORTED',
          ),
        ),
      );
    });

    test('retains Provider and model fingerprint in the immutable binding', () async {
      final tokenizer = await _loadTokenizer();
      final counter = AiCl100kRerankerTokenCounter.bind(
        resolvedModel: _resolved(),
        tokenizer: tokenizer,
      );
      final otherProvider = AiTokenizerModelBinding.fromResolved(
        _resolved(providerId: 'another-provider'),
      );
      final otherModel = AiTokenizerModelBinding.fromResolved(
        _resolved(modelFingerprint: 'another-model-fingerprint'),
      );

      expect(counter.modelBinding.matchesBinding(otherProvider), isFalse);
      expect(counter.modelBinding.matchesBinding(otherModel), isFalse);
      expect(counter.modelBinding.modelFingerprint, 'reranker-fingerprint-1');
    });

    test(
      'passes exact counter results through the existing request builder',
      () async {
        final tokenizer = await _loadTokenizer();
        final resolved = _resolved();
        final counter = AiCl100kRerankerTokenCounter.bind(
          resolvedModel: resolved,
          tokenizer: tokenizer,
        );
        final evidence = CandidateEvidence(
          evidenceId: 'private-evidence-1',
          sourceId: 'private-source-1',
          origin: CandidateEvidenceOrigin.appData,
          materialKind: 'lecture',
          title: 'Source title',
          excerpt: 'Retrieved excerpt text.',
          queryId: 'query-1',
          retrievalMethod: 'CLASSIC_SUBSTRING_INDEX',
          matchBasis: 'KEYWORD',
          completeness: CandidateEvidenceCompleteness.complete,
          sourceKey: 'classic',
          sourceLabel: 'Classic source',
          localBacklink: 'assets/lecture/source.md',
          hasLocalBacklink: true,
        );

        final prepared = await AiCloudRerankerRequestBuilder(
          tokenCounter: counter,
        ).build(
          query: 'antidisestablishmentarianism',
          model: resolved,
          candidates: [evidence],
        );

        expect(prepared.request.queryTokenCount, 6);
        expect(
          prepared.request.candidates.single.tokenCount,
          await tokenizer.countTokens('Source title\nRetrieved excerpt text.'),
        );
        expect(
          prepared.evidenceByCandidateId['candidate-1'],
          same(evidence),
        );
      },
    );
  });
}
