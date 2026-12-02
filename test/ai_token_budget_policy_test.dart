import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/ai_model_config.dart';
import 'package:nihaisha_app/services/ai_token_budget_policy.dart';

AiModelConfig cloudText({
  int contextWindowTokens = 128,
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
      contextWindowTokens: 128,
      maxOutputTokens: 32,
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
    test('allows a prompt that fits the exact tokenizer budget', () {
      final decision = policy.evaluate(
        model: cloudText(),
        promptTokens: 88,
        countSource: AiTokenCountSource.tokenizer,
        protocolOverheadTokens: 8,
      );

      expect(decision.status, AiTokenBudgetStatus.allowed);
      expect(decision.canDispatch, isTrue);
      expect(decision.availableInputTokens, 88);
      expect(decision.errorCode, isNull);
    });

    test('rejects a prompt that exceeds the remaining input budget', () {
      final decision = policy.evaluate(
        model: cloudText(),
        promptTokens: 89,
        countSource: AiTokenCountSource.providerPreflight,
        protocolOverheadTokens: 8,
      );

      expect(decision.status, AiTokenBudgetStatus.exceeded);
      expect(decision.canDispatch, isFalse);
      expect(decision.errorCode, 'TOKEN_BUDGET_EXCEEDED');
      expect(decision.availableInputTokens, 88);
    });

    test('keeps missing prompt token count UNKNOWN without estimating text', () {
      final decision = policy.evaluate(
        model: cloudText(),
        promptTokens: null,
        countSource: AiTokenCountSource.unknown,
        protocolOverheadTokens: 8,
      );

      expect(decision.status, AiTokenBudgetStatus.unknown);
      expect(decision.canDispatch, isFalse);
      expect(decision.errorCode, 'TOKEN_BUDGET_UNKNOWN');
    });

    test('keeps unknown protocol overhead UNKNOWN', () {
      final decision = policy.evaluate(
        model: cloudText(),
        promptTokens: 20,
        countSource: AiTokenCountSource.tokenizer,
        protocolOverheadTokens: null,
      );

      expect(decision.status, AiTokenBudgetStatus.unknown);
      expect(decision.availableInputTokens, isNull);
      expect(decision.errorCode, 'TOKEN_BUDGET_UNKNOWN');
    });

    test('requires a pinned tokenizer revision for tokenizer counts', () {
      final decision = policy.evaluate(
        model: cloudText(tokenizerRevision: null),
        promptTokens: 20,
        countSource: AiTokenCountSource.tokenizer,
        protocolOverheadTokens: 8,
      );

      expect(decision.status, AiTokenBudgetStatus.unknown);
      expect(decision.errorCode, 'TOKEN_BUDGET_UNKNOWN');
    });

    test('rejects a local-runtime count source for a cloud model', () {
      final decision = policy.evaluate(
        model: cloudText(),
        promptTokens: 20,
        countSource: AiTokenCountSource.localRuntime,
        protocolOverheadTokens: 8,
      );

      expect(decision.status, AiTokenBudgetStatus.unknown);
    });

    test('accepts a local runtime count for a local model', () {
      final decision = policy.evaluate(
        model: localText(),
        promptTokens: 64,
        countSource: AiTokenCountSource.localRuntime,
        protocolOverheadTokens: 8,
      );

      expect(decision.status, AiTokenBudgetStatus.allowed);
      expect(decision.availableInputTokens, 88);
    });

    test('rejects negative prompt and protocol-overhead counts', () {
      expect(
        () => policy.evaluate(
          model: cloudText(),
          promptTokens: -1,
          countSource: AiTokenCountSource.tokenizer,
          protocolOverheadTokens: 8,
        ),
        throwsArgumentError,
      );
      expect(
        () => policy.evaluate(
          model: cloudText(),
          promptTokens: 10,
          countSource: AiTokenCountSource.tokenizer,
          protocolOverheadTokens: -1,
        ),
        throwsArgumentError,
      );
    });

    test('rejects non-generative task models', () {
      expect(
        () => policy.evaluate(
          model: embeddingModel(),
          promptTokens: 20,
          countSource: AiTokenCountSource.localRuntime,
          protocolOverheadTokens: 0,
        ),
        throwsArgumentError,
      );
    });
  });
}
