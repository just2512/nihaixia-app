import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/ai_evidence.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/models/ai_task_model_selection.dart';
import 'package:nihaisha_app/models/ai_provider_config.dart';
import 'package:nihaisha_app/services/ai_cloud_reranker_adapter.dart';
import 'package:nihaisha_app/services/ai_cloud_reranker_request_builder.dart';
import 'package:nihaisha_app/services/ai_task_model_resolver.dart';
import 'package:nihaisha_app/services/ai_tokenizer_model_binding.dart';

class _FakeTokenCounter implements AiRerankerTokenCounter {
  _FakeTokenCounter({
    this.tokenizerId = 'reranker-tokenizer',
    this.tokenizerRevision = 'revision-4',
    Map<String, int>? counts,
    this.failure,
    AiTokenizerModelBinding? modelBinding,
  })  : counts = counts ?? const {},
        modelBinding = modelBinding ??
            AiTokenizerModelBinding.fromResolved(
              _resolved(
                tokenizerId: tokenizerId,
                tokenizerRevision: tokenizerRevision,
              ),
            );

  @override
  final AiTokenizerModelBinding modelBinding;
  @override
  final String tokenizerId;
  @override
  final String tokenizerRevision;
  final Map<String, int> counts;
  final Object? failure;
  final List<String> inputs = [];

  @override
  Future<int> countTokens(String text) async {
    inputs.add(text);
    if (failure != null) throw failure!;
    return counts[text] ?? 1;
  }
}

AiResolvedTaskModel _resolved({
  AiTaskKind requestedTaskKind = AiTaskKind.reranking,
  AiRuntimeKind runtimeKind = AiRuntimeKind.cloud,
  bool enabled = true,
  String providerId = 'provider-1',
  String providerBaseUrl = 'https://api.example.test/v1',
  String modelFingerprint = 'reranker-fingerprint-v1',
  String? tokenizerId = 'reranker-tokenizer',
  String? tokenizerRevision = 'revision-4',
  int maxInputTokens = 40,
  int maxCandidates = 4,
  int maxCandidateTokens = 12,
}) {
  final resolvedProviderId = runtimeKind == AiRuntimeKind.cloud
      ? providerId
      : null;
  final model = AiModelConfig(
    modelConfigId: 'reranker-model-1',
    displayName: 'Test Reranker',
    taskKind: AiTaskKind.reranking,
    runtimeKind: runtimeKind,
    modelIdentifier: 'reranker-v1',
    providerId: resolvedProviderId,
    localAssetId: runtimeKind == AiRuntimeKind.local ? 'asset-1' : null,
    apiProtocolId: runtimeKind == AiRuntimeKind.cloud
        ? 'ordered-candidate-ids-v1'
        : null,
    enabled: enabled,
    modelFingerprint: modelFingerprint,
    tokenizerId: tokenizerId,
    tokenizerRevision: tokenizerRevision,
    maxInputTokens: maxInputTokens,
    maxCandidates: maxCandidates,
    maxCandidateTokens: maxCandidateTokens,
    outputProtocolId: 'ordered-candidate-ids-v1',
  );
  final provider = runtimeKind == AiRuntimeKind.cloud
      ? AiProviderConfig(
          providerId: providerId,
          displayName: 'Test Provider',
          protocolAdapterId: 'ordered-candidate-ids',
          baseUrl: providerBaseUrl,
          credentialRef: 'aicred:v1:test-reference',
          enabled: true,
        )
      : null;
  return AiResolvedTaskModel(
    requestedTaskKind: requestedTaskKind,
    selectionMode: AiTaskModelSelectionMode.explicit,
    modelConfig: model,
    provider: provider,
    credentialRef: provider?.credentialRef,
  );
}

CandidateEvidence _evidence({
  String evidenceId = 'evidence-1',
  String sourceId = 'source-private-1',
  String title = 'Source title',
  String excerpt = 'Retrieved excerpt text.',
  String localBacklink = 'assets/lecture/source.md',
}) => CandidateEvidence(
  evidenceId: evidenceId,
  sourceId: sourceId,
  origin: CandidateEvidenceOrigin.appData,
  materialKind: 'lecture',
  title: title,
  excerpt: excerpt,
  queryId: 'query-1',
  retrievalMethod: 'CLASSIC_SUBSTRING_INDEX',
  matchBasis: 'KEYWORD',
  completeness: CandidateEvidenceCompleteness.complete,
  sourceKey: 'classic',
  sourceLabel: 'Classic source',
  localBacklink: localBacklink,
  hasLocalBacklink: localBacklink.isNotEmpty,
);

void main() {
  group('AiCloudRerankerRequestBuilder', () {
    test(
      'projects only temporary IDs, title and excerpt with exact counts',
      () async {
        final counter = _FakeTokenCounter(
          counts: {
            'query text': 2,
            'Title A\nExcerpt A': 3,
            'Title B\nExcerpt B': 4,
          },
        );
        final builder = AiCloudRerankerRequestBuilder(tokenCounter: counter);
        final first = _evidence(
          evidenceId: 'private-evidence-a',
          sourceId: 'private-source-a',
          title: 'Title A',
          excerpt: 'Excerpt A',
        );
        final second = _evidence(
          evidenceId: 'private-evidence-b',
          sourceId: 'private-source-b',
          title: 'Title B',
          excerpt: 'Excerpt B',
        );

        final selectedModel = _resolved();
        final prepared = await builder.build(
          query: 'query text',
          model: selectedModel,
          candidates: [first, second],
        );

        expect(
          prepared.request.modelBinding.matchesResolved(selectedModel),
          isTrue,
        );
        expect(prepared.request.query, 'query text');
        expect(prepared.request.queryTokenCount, 2);
        expect(
          prepared.request.candidates.map((candidate) => candidate.id).toList(),
          ['candidate-1', 'candidate-2'],
        );
        expect(prepared.request.candidates[0].title, 'Title A');
        expect(prepared.request.candidates[0].text, 'Excerpt A');
        expect(prepared.request.candidates[0].tokenCount, 3);
        expect(prepared.request.candidates[1].tokenCount, 4);
        expect(prepared.evidenceByCandidateId['candidate-1'], same(first));
        expect(prepared.evidenceByCandidateId['candidate-2'], same(second));
        final providerVisible = prepared.request.candidates
            .map(
              (candidate) =>
                  '${candidate.id} ${candidate.title} ${candidate.text}',
            )
            .join(' ');
        expect(providerVisible, isNot(contains('private-source-a')));
        expect(providerVisible, isNot(contains('private-evidence-a')));
        expect(providerVisible, isNot(contains('assets/lecture')));
      },
    );

    test(
      'rejects a counter bound to a different Provider despite matching tokenizer labels',
      () async {
        final model = _resolved();
        final wrongProviderBinding = AiTokenizerModelBinding.fromResolved(
          _resolved(providerId: 'provider-other'),
        );
        final builder = AiCloudRerankerRequestBuilder(
          tokenCounter: _FakeTokenCounter(modelBinding: wrongProviderBinding),
        );
        await expectLater(
          builder.build(query: 'query', model: model, candidates: [_evidence()]),
          throwsA(
            isA<AiCloudRerankerRequestBuildException>().having(
              (error) => error.code,
              'code',
              'AI_CLOUD_RERANKER_TOKENIZER_IDENTITY_MISMATCH',
            ),
          ),
        );
      },
    );

    test(
      'rejects a counter bound to a different model fingerprint',
      () async {
        final model = _resolved();
        final wrongModelBinding = AiTokenizerModelBinding.fromResolved(
          _resolved(modelFingerprint: 'another-model-fingerprint'),
        );
        final builder = AiCloudRerankerRequestBuilder(
          tokenCounter: _FakeTokenCounter(modelBinding: wrongModelBinding),
        );
        await expectLater(
          builder.build(query: 'query', model: model, candidates: [_evidence()]),
          throwsA(
            isA<AiCloudRerankerRequestBuildException>().having(
              (error) => error.code,
              'code',
              'AI_CLOUD_RERANKER_TOKENIZER_IDENTITY_MISMATCH',
            ),
          ),
        );
      },
    );

    test('uses the exact selected tokenizer identity and revision', () async {
      final wrongId = AiCloudRerankerRequestBuilder(
        tokenCounter: _FakeTokenCounter(tokenizerId: 'another-tokenizer'),
      );
      await expectLater(
        wrongId.build(
          query: 'query',
          model: _resolved(),
          candidates: [_evidence()],
        ),
        throwsA(
          isA<AiCloudRerankerRequestBuildException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_RERANKER_TOKENIZER_IDENTITY_MISMATCH',
          ),
        ),
      );

      final wrongRevision = AiCloudRerankerRequestBuilder(
        tokenCounter: _FakeTokenCounter(tokenizerRevision: 'revision-3'),
      );
      await expectLater(
        wrongRevision.build(
          query: 'query',
          model: _resolved(),
          candidates: [_evidence()],
        ),
        throwsA(
          isA<AiCloudRerankerRequestBuildException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_RERANKER_TOKENIZER_IDENTITY_MISMATCH',
          ),
        ),
      );
    });

    test('rejects absent or UNKNOWN tokenizer metadata', () async {
      for (final model in [
        _resolved(tokenizerId: null),
        _resolved(tokenizerRevision: 'UNKNOWN'),
      ]) {
        await expectLater(
          AiCloudRerankerRequestBuilder(tokenCounter: _FakeTokenCounter())
              .build(query: 'query', model: model, candidates: [_evidence()]),
          throwsA(
            isA<AiCloudRerankerRequestBuildException>().having(
              (error) => error.code,
              'code',
              'AI_CLOUD_RERANKER_TOKENIZER_IDENTITY_UNKNOWN',
            ),
          ),
        );
      }
    });

    test('rejects a deterministic-unconfigured selection', () async {
      final model = _resolved();
      final deterministic = AiResolvedTaskModel(
        requestedTaskKind: AiTaskKind.reranking,
        selectionMode: AiTaskModelSelectionMode.deterministicUnconfigured,
        modelConfig: model.modelConfig,
      );
      await expectLater(
        AiCloudRerankerRequestBuilder(tokenCounter: _FakeTokenCounter()).build(
          query: 'query',
          model: deterministic,
          candidates: [_evidence()],
        ),
        throwsA(
          isA<AiCloudRerankerRequestBuildException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_RERANKER_EXPLICIT_SELECTION_REQUIRED',
          ),
        ),
      );
    });

    test(
      'rejects a non-Cloud or disabled selected model without fallback',
      () async {
        final builder = AiCloudRerankerRequestBuilder(
          tokenCounter: _FakeTokenCounter(),
        );
        await expectLater(
          builder.build(
            query: 'query',
            model: _resolved(runtimeKind: AiRuntimeKind.local),
            candidates: [_evidence()],
          ),
          throwsA(
            isA<AiCloudRerankerRequestBuildException>().having(
              (error) => error.code,
              'code',
              'AI_CLOUD_RERANKER_SELECTED_MODEL_NOT_CLOUD',
            ),
          ),
        );
        await expectLater(
          builder.build(
            query: 'query',
            model: _resolved(enabled: false),
            candidates: [_evidence()],
          ),
          throwsA(
            isA<AiCloudRerankerRequestBuildException>().having(
              (error) => error.code,
              'code',
              'AI_CLOUD_RERANKER_MODEL_DISABLED',
            ),
          ),
        );
      },
    );

    test(
      'rejects candidate count and each token budget before dispatch',
      () async {
        final builder = AiCloudRerankerRequestBuilder(
          tokenCounter: _FakeTokenCounter(
            counts: {'query': 3, 'Source title\nRetrieved excerpt text.': 9},
          ),
        );
        await expectLater(
          builder.build(
            query: 'query',
            model: _resolved(maxCandidates: 1),
            candidates: [
              _evidence(),
              _evidence(evidenceId: 'evidence-2'),
            ],
          ),
          throwsA(
            isA<AiCloudRerankerRequestBuildException>().having(
              (error) => error.code,
              'code',
              'AI_CLOUD_RERANKER_CANDIDATE_COUNT_EXCEEDED',
            ),
          ),
        );

        await expectLater(
          builder.build(
            query: 'query',
            model: _resolved(maxCandidateTokens: 8),
            candidates: [_evidence()],
          ),
          throwsA(
            isA<AiCloudRerankerRequestBuildException>().having(
              (error) => error.code,
              'code',
              'AI_CLOUD_RERANKER_CANDIDATE_LIMIT_EXCEEDED',
            ),
          ),
        );

        await expectLater(
          AiCloudRerankerRequestBuilder(
            tokenCounter: _FakeTokenCounter(counts: {'query': 8}),
          ).build(
            query: 'query',
            model: _resolved(maxInputTokens: 8),
            candidates: [_evidence()],
          ),
          throwsA(
            isA<AiCloudRerankerRequestBuildException>().having(
              (error) => error.code,
              'code',
              'AI_CLOUD_RERANKER_INPUT_BUDGET_EXCEEDED',
            ),
          ),
        );
      },
    );

    test(
      'rejects duplicate evidence IDs and candidates without local backlinks',
      () async {
        final builder = AiCloudRerankerRequestBuilder(
          tokenCounter: _FakeTokenCounter(),
        );
        await expectLater(
          builder.build(
            query: 'query',
            model: _resolved(),
            candidates: [_evidence(), _evidence()],
          ),
          throwsA(
            isA<AiCloudRerankerRequestBuildException>().having(
              (error) => error.code,
              'code',
              'AI_CLOUD_RERANKER_EVIDENCE_ID_INVALID',
            ),
          ),
        );
        await expectLater(
          builder.build(
            query: 'query',
            model: _resolved(),
            candidates: [_evidence(localBacklink: '')],
          ),
          throwsA(
            isA<AiCloudRerankerRequestBuildException>().having(
              (error) => error.code,
              'code',
              'AI_CLOUD_RERANKER_CANDIDATE_SOURCE_INVALID',
            ),
          ),
        );
      },
    );

    test(
      'maps a valid response permutation back to original evidence objects',
      () async {
        final first = _evidence(evidenceId: 'evidence-a', sourceId: 'source-a');
        final second = _evidence(
          evidenceId: 'evidence-b',
          sourceId: 'source-b',
        );
        final prepared =
            await AiCloudRerankerRequestBuilder(
              tokenCounter: _FakeTokenCounter(),
            ).build(
              query: 'query',
              model: _resolved(),
              candidates: [first, second],
            );

        final ordered = prepared.apply(
          AiCloudRerankerResponse(
            orderedCandidateIds: ['candidate-2', 'candidate-1'],
          ),
        );
        expect(ordered[0], same(second));
        expect(ordered[1], same(first));
        expect(ordered[0].sourceId, 'source-b');
        expect(ordered[1].sourceId, 'source-a');
      },
    );

    test('rejects missing, duplicate or unknown response IDs', () async {
      final prepared =
          await AiCloudRerankerRequestBuilder(tokenCounter: _FakeTokenCounter())
              .build(
                query: 'query',
                model: _resolved(),
                candidates: [
                  _evidence(),
                  _evidence(evidenceId: 'evidence-2'),
                ],
              );
      for (final ids in [
        ['candidate-1'],
        ['candidate-1', 'candidate-1'],
        ['candidate-1', 'unknown'],
      ]) {
        expect(
          () =>
              prepared.apply(AiCloudRerankerResponse(orderedCandidateIds: ids)),
          throwsA(
            isA<AiCloudRerankerRequestBuildException>().having(
              (error) => error.code,
              'code',
              'AI_CLOUD_RERANKER_RESPONSE_NOT_INPUT_PERMUTATION',
            ),
          ),
        );
      }
    });

    test('fails closed on tokenizer error or non-positive counts', () async {
      await expectLater(
        AiCloudRerankerRequestBuilder(
          tokenCounter: _FakeTokenCounter(
            failure: StateError('secret-free test failure'),
          ),
        ).build(query: 'query', model: _resolved(), candidates: [_evidence()]),
        throwsA(
          isA<AiCloudRerankerRequestBuildException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_RERANKER_TOKEN_COUNT_FAILED',
          ),
        ),
      );
      await expectLater(
        AiCloudRerankerRequestBuilder(
          tokenCounter: _FakeTokenCounter(counts: {'query': 0}),
        ).build(query: 'query', model: _resolved(), candidates: [_evidence()]),
        throwsA(
          isA<AiCloudRerankerRequestBuildException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_RERANKER_TOKEN_COUNT_INVALID',
          ),
        ),
      );
    });

    test('rejects a wrong task selection and empty request', () async {
      final builder = AiCloudRerankerRequestBuilder(
        tokenCounter: _FakeTokenCounter(),
      );
      await expectLater(
        builder.build(
          query: 'query',
          model: _resolved(requestedTaskKind: AiTaskKind.embedding),
          candidates: [_evidence()],
        ),
        throwsA(
          isA<AiCloudRerankerRequestBuildException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_RERANKER_TASK_KIND_MISMATCH',
          ),
        ),
      );
      await expectLater(
        builder.build(
          query: ' ',
          model: _resolved(),
          candidates: [_evidence()],
        ),
        throwsA(
          isA<AiCloudRerankerRequestBuildException>().having(
            (error) => error.code,
            'code',
            'AI_CLOUD_RERANKER_REQUEST_EMPTY',
          ),
        ),
      );
    });
  });
}
