import 'ai_cl100k_base_tokenizer.dart';
import 'ai_embedding_index_build_service.dart';

/// Production Embedding token counter bound to the repository's pinned
/// cl100k_base vocabulary. It never estimates from characters or bytes.
class AiCl100kEmbeddingTokenCounter implements AiEmbeddingTokenCounter {
  const AiCl100kEmbeddingTokenCounter(this._tokenizer);

  final AiCl100kBaseTokenizer _tokenizer;

  @override
  String get tokenizerId => AiCl100kBaseTokenizer.tokenizerId;

  @override
  String get tokenizerRevision => AiCl100kBaseTokenizer.tokenizerRevision;

  @override
  Future<int> countTokens(String text) => _tokenizer.countTokens(text);
}
