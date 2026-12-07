import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/services/ai_token_budget_policy.dart';

AiModelConfig cloudText({
  int? contextWindowTokens = 128,
  int maxOutputTokens = 32,
  String? tokenizerId = 'test-tokenizer',
  String? tokenizerRevision = 'rev-1',
}) =>
    AiModelConfig(
      modelConfigId: 'cloud-text-1',
      displayName: 'Cloud text',
      taskKind: AiTaskKind.textReasoning,
      runtimeKind: AiRuntimeKind.cloud,
      modelIdentifier: 'test-chat-model',
      providerId: 'provider-1',
      apiProtocolId: 'chat-completions-v1',
      contextWindowTokens: contextWindowTokens,
      maxOutputTokens: maxOutputTokens,
      tokenizerId: tokenizerId,
      tokenizerRevision: tokenizerRevision,
    );

AiModelConfig localText() => AiModelConfig(
      modelConfigId: 'local-text-1',
      displayName: 'Local text',
      taskKind: AiTaskKind.textReasoning,
      runtimeKind: AiRuntimeKind.local,
      modelIdentifier: 'test-local-model',
      localAssetId: 'asset-1',
      modelFingerprint: 'local-fingerprint-1',
      contextWindowTokens: 128,
      maxOutputTokens: 32,
    );

AiTokenCountEvidence tokenizerEvidence({
  int? tokens = 88,
  String modelConfigId = 'cloud-text-1',
  String modelIdentifier = 'test-chat-model',
  String tokenizerId = 'test-tokenizer',
  String tokenizerRevision = 'rev-1',
}) =>
    AiTokenCountEvidence(
      source: AiTokenCountSource.tokenizer,
      modelConfigId: modelConfigId,
      modelIdentifier: modelIdentifier,
      promptTokens: tokens,
      tokenizerId: tokenizerId,
      tokenizerRevision: tokenizerRevision,
    );

AiTokenCountEvidence providerEvidence({
  int? tokens = 89,
  String providerId = 'provider-1',
  String modelConfigId = 'cloud-text-1',
  String modelIdentifier = 'test-chat-model',
}) =>
    AiTokenCountEvidence(
      source: AiTokenCountSource.providerPreflight,
      modelConfigId: modelConfigId,
      modelIdentifier: modelIdentifier,
      providerId: providerId,
      promptTokens: tokens,
    );

AiTokenCountEvidence providerEstimateEvidence({
  int? tokens = 12,
  String providerId = 'provider-1',
  String modelConfigId = 'cloud-text-1',
  String modelIdentifier = 'test-chat-model',
}) =>
    AiTokenCountEvidence(
      source: AiTokenCountSource.providerEstimate,
      modelConfigId: modelConfigId,
      modelIdentifier: modelIdentifier,
      providerId: providerId,
      promptTokens: tokens,
    );

AiTokenCountEvidence localEvidence({
  int? tokens = 64,
  String localAssetId = 'asset-1',
  String modelFingerprint = 'local-fingerprint-1',
}) =>
    AiTokenCountEvidence(
      source: AiTokenCountSource.localRuntime,
      modelConfigId: 'local-text-1',
      modelIdentifier: 'test-local-model',
      promptTokens: tokens,
      localAssetId: localAssetId,
      modelFingerprint: modelFingerprint,
    );

AiModelConfig embeddingModel() => AiModelConfig(
      modelConfigId: 'embedding-1',
      displayName: 'Embedding',
      taskKind: AiTaskKind.embedding,
      runtimeKind: AiRuntimeKind.local,
      modelIdentifier: 'embedding-model',
      localAssetId: 'embedding-asset',
      maxInputTokens: 512,
      embeddingDimension: 384,
      embeddingNormalization: 'l2',
      maxBatchItems: 16,
    );

void main() {
  const policy = AiTokenBudgetPolicy();

  group('AiTokenBudgetPolicy', () {
    test('allows a prompt that fits the exact pinned tokenizer budget', () {
      final decision = policy.evaluate(
        model: cloudText(),
        tokenEvidence: tokenizerEvidence(),
        protocolOverheadTokens: 8,
      );

      expect(decision.status, AiTokenBudgetStatus.allowed);
      expect(decision.canDispatch, isTrue);
      expect(decision.availableInputTokens, 88);
      expect(decision.errorCode, isNull);
    });

    test('allows an exact-model provider preflight count', () {
      final decision = policy.evaluate(
        model: cloudText(),
        tokenEvidence: providerEvidence(tokens: 80),
        protocolOverheadTokens: 8,
      );

      expect(decision.status, AiTokenBudgetStatus.allowed);
      expect(decision.canDispatch, isTrue);
      expect(decision.errorCode, isNull);
      expect(decision.availableInputTokens, 88);
    });

    test('dispatches after exact Provider preflight when Cloud context is unset', () {
      final decision = policy.evaluate(
        model: cloudText(contextWindowTokens: null),
        tokenEvidence: providerEvidence(tokens: 80),
        protocolOverheadTokens: null,
      );

      expect(decision.status, AiTokenBudgetStatus.notConfigured);
      expect(decision.canDispatch, isTrue);
      expect(decision.contextWindowTokens, isNull);
      expect(decision.availableInputTokens, isNull);
      expect(decision.errorCode, isNull);
    });

    test('does not dispatch without exact Provider preflight when context is unset', () {
      final missingEvidence = policy.evaluate(
        model: cloudText(contextWindowTokens: null),
        tokenEvidence: null,
        protocolOverheadTokens: null,
      );
      final estimatedEvidence = policy.evaluate(
        model: cloudText(contextWindowTokens: null),
        tokenEvidence: providerEstimateEvidence(),
        protocolOverheadTokens: null,
      );

      expect(missingEvidence.status, AiTokenBudgetStatus.unknown);
      expect(missingEvidence.canDispatch, isFalse);
      expect(estimatedEvidence.status, AiTokenBudgetStatus.unknown);
      expect(estimatedEvidence.canDispatch, isFalse);
    });

    test('keeps a provider estimate UNKNOWN even when model and provider match', () {
      final decision = policy.evaluate(
        model: cloudText(),
        tokenEvidence: providerEstimateEvidence(tokens: 12),
        protocolOverheadTokens: 8,
      );

      expect(decision.status, AiTokenBudgetStatus.unknown);
      expect(decision.canDispatch, isFalse);
      expect(decision.countSource, AiTokenCountSource.providerEstimate);
      expect(decision.promptTokens, 12);
      expect(decision.errorCode, 'TOKEN_BUDGET_UNKNOWN');
    });

    test('keeps a provider estimate with no numeric count UNKNOWN', () {
      final decision = policy.evaluate(
        model: cloudText(),
        tokenEvidence: providerEstimateEvidence(tokens: null),
        protocolOverheadTokens: 8,
      );

      expect(decision.status, AiTokenBudgetStatus.unknown);
      expect(decision.canDispatch, isFalse);
      expect(decision.countSource, AiTokenCountSource.providerEstimate);
      expect(decision.promptTokens, isNull);
      expect(decision.errorCode, 'TOKEN_BUDGET_UNKNOWN');
    });

    test('rejects a prompt that exceeds the remaining input budget', () {
      final decision = policy.evaluate(
        model: cloudText(),
        tokenEvidence: providerEvidence(tokens: 89),
        protocolOverheadTokens: 8,
      );

      expect(decision.status, AiTokenBudgetStatus.exceeded);
      expect(decision.canDispatch, isFalse);
      expect(decision.errorCode, 'TOKEN_BUDGET_EXCEEDED');
    });

    test(
      'rejects a negative remaining input capacity even for an empty prompt',
      () {
        final decision = policy.evaluate(
          model: cloudText(contextWindowTokens: 32, maxOutputTokens: 31),
          tokenEvidence: tokenizerEvidence(tokens: 0),
          protocolOverheadTokens: 2,
        );

        expect(decision.status, AiTokenBudgetStatus.exceeded);
        expect(decision.canDispatch, isFalse);
        expect(decision.availableInputTokens, -1);
        expect(decision.errorCode, 'TOKEN_BUDGET_EXCEEDED');
      },
    );

    test('keeps missing token evidence UNKNOWN without estimating text', () {
      final decision = policy.evaluate(
        model: cloudText(),
        tokenEvidence: null,
        protocolOverheadTokens: 8,
      );

      expect(decision.status, AiTokenBudgetStatus.unknown);
      expect(decision.canDispatch, isFalse);
      expect(decision.errorCode, 'TOKEN_BUDGET_UNKNOWN');
    });

    test('keeps unknown protocol overhead UNKNOWN', () {
      final decision = policy.evaluate(
        model: cloudText(),
        tokenEvidence: tokenizerEvidence(tokens: 20),
        protocolOverheadTokens: null,
      );

      expect(decision.status, AiTokenBudgetStatus.unknown);
      expect(decision.availableInputTokens, isNull);
      expect(decision.errorCode, 'TOKEN_BUDGET_UNKNOWN');
    });

    test('requires tokenizer ID and revision to match the model config', () {
      final missingRevision = policy.evaluate(
        model: cloudText(tokenizerRevision: null),
        tokenEvidence: tokenizerEvidence(tokenizerRevision: ''),
        protocolOverheadTokens: 8,
      );
      final wrongTokenizer = policy.evaluate(
        model: cloudText(),
        tokenEvidence: tokenizerEvidence(tokenizerId: 'another-tokenizer'),
        protocolOverheadTokens: 8,
      );
      final wrongRevision = policy.evaluate(
        model: cloudText(),
        tokenEvidence: tokenizerEvidence(tokenizerRevision: 'rev-2'),
        protocolOverheadTokens: 8,
      );

      expect(missingRevision.status, AiTokenBudgetStatus.unknown);
      expect(wrongTokenizer.status, AiTokenBudgetStatus.unknown);
      expect(wrongRevision.status, AiTokenBudgetStatus.unknown);
    });

    test('requires provider preflight evidence to match selected provider', () {
      final decision = policy.evaluate(
        model: cloudText(),
        tokenEvidence: providerEvidence(providerId: 'other-provider'),
        protocolOverheadTokens: 8,
      );

      expect(decision.status, AiTokenBudgetStatus.unknown);
      expect(decision.errorCode, 'TOKEN_BUDGET_UNKNOWN');
    });

    test('requires count evidence to match selected model config and ID', () {
      final wrongConfig = policy.evaluate(
        model: cloudText(),
        tokenEvidence: tokenizerEvidence(modelConfigId: 'another-config'),
        protocolOverheadTokens: 8,
      );
      final wrongModel = policy.evaluate(
        model: cloudText(),
        tokenEvidence: tokenizerEvidence(modelIdentifier: 'another-model'),
        protocolOverheadTokens: 8,
      );

      expect(wrongConfig.status, AiTokenBudgetStatus.unknown);
      expect(wrongModel.status, AiTokenBudgetStatus.unknown);
    });

    test('requires local runtime counts to match selected asset and fingerprint', () {
      final valid = policy.evaluate(
        model: localText(),
        tokenEvidence: localEvidence(),
        protocolOverheadTokens: 8,
      );
      final wrongAsset = policy.evaluate(
        model: localText(),
        tokenEvidence: localEvidence(localAssetId: 'other-asset'),
        protocolOverheadTokens: 8,
      );
      final wrongFingerprint = policy.evaluate(
        model: localText(),
        tokenEvidence: localEvidence(modelFingerprint: 'other-fingerprint'),
        protocolOverheadTokens: 8,
      );

      expect(valid.status, AiTokenBudgetStatus.allowed);
      expect(valid.availableInputTokens, 88);
      expect(wrongAsset.status, AiTokenBudgetStatus.unknown);
      expect(wrongFingerprint.status, AiTokenBudgetStatus.unknown);
    });

    test('rejects local runtime evidence for a cloud model', () {
      final evidence = localEvidence();
      final decision = policy.evaluate(
        model: cloudText(),
        tokenEvidence: evidence,
        protocolOverheadTokens: 8,
      );

      expect(decision.status, AiTokenBudgetStatus.unknown);
    });

    test('rejects negative prompt and protocol-overhead counts', () {
      expect(
        () => policy.evaluate(
          model: cloudText(),
          tokenEvidence: tokenizerEvidence(tokens: -1),
          protocolOverheadTokens: 8,
        ),
        throwsArgumentError,
      );
      expect(
        () => policy.evaluate(
          model: cloudText(),
          tokenEvidence: tokenizerEvidence(tokens: 10),
          protocolOverheadTokens: -1,
        ),
        throwsArgumentError,
      );
    });

    test('rejects non-generative task models', () {
      expect(
        () => policy.evaluate(
          model: embeddingModel(),
          tokenEvidence: localEvidence(),
          protocolOverheadTokens: 0,
        ),
        throwsArgumentError,
      );
    });
  });
}
