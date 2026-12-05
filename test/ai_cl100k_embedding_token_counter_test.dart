import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/services/ai_cl100k_base_tokenizer.dart';
import 'package:nihaisha_app/services/ai_cl100k_embedding_token_counter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Embedding counter delegates to the pinned cl100k_base implementation', () async {
    final tokenizer = await AiCl100kBaseTokenizer.load();
    final counter = AiCl100kEmbeddingTokenCounter(tokenizer);

    expect(counter.tokenizerId, AiCl100kBaseTokenizer.tokenizerId);
    expect(counter.tokenizerRevision, AiCl100kBaseTokenizer.tokenizerRevision);
    expect(
      await counter.countTokens('黄帝内经：素问、灵枢；AI embedding 2026'),
      await tokenizer.countTokens('黄帝内经：素问、灵枢；AI embedding 2026'),
    );
    await expectLater(
      counter.countTokens('reserved <|fim_prefix|> token'),
      throwsA(isA<AiExactTokenizerException>()),
    );
  });
}
