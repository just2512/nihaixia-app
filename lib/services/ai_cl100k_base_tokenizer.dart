import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';
import 'package:token_counter/token_counter.dart';

/// A fail-closed error from loading or running the pinned cl100k tokenizer.
class AiExactTokenizerException implements Exception {
  const AiExactTokenizerException(this.code);

  final String code;

  @override
  String toString() => 'AiExactTokenizerException($code)';
}

/// Exact OpenAI cl100k_base BPE tokenizer.
///
/// This implementation is selected explicitly by tokenizer identity. It does
/// not infer an encoding from a Provider or arbitrary model identifier, and it
/// never falls back to TokenCounter's heuristic mode.
class AiCl100kBaseTokenizer {
  AiCl100kBaseTokenizer._(this._counter);

  static const String tokenizerId = 'cl100k_base';
  static const String vocabularySha256 =
      '223921b76ee99bde995b7ff738513eef100fb51d18c93597a113bcffe865b2a7';
  static const String tokenizerRevision =
      'token_counter-1.0.0+cl100k_base-sha256-223921b76ee99bde995b7ff738513eef100fb51d18c93597a113bcffe865b2a7';
  static const String vocabularyAssetPath =
      'assets/tokenizers/cl100k_base.tiktoken';

  final TokenCounter _counter;

  static const List<String> _reservedSpecialTokens = [
    '<|endoftext|>',
    '<|fim_prefix|>',
    '<|fim_middle|>',
    '<|fim_suffix|>',
    '<|endofprompt|>',
  ];

  /// Always true for an instance returned by [load] or [fromBytesForTesting].
  bool get isExact => _counter.isExact;

  /// Loads the pinned vocabulary from the packaged Flutter asset.
  ///
  /// Asset read, integrity, parser or encoder failures are returned as typed
  /// failures. No network request or heuristic fallback is attempted.
  static Future<AiCl100kBaseTokenizer> load({
    AssetBundle? assetBundle,
  }) async {
    final ByteData asset;
    try {
      asset = await (assetBundle ?? rootBundle).load(vocabularyAssetPath);
    } on Object {
      throw const AiExactTokenizerException(
        'AI_TOKENIZER_VOCABULARY_ASSET_UNAVAILABLE',
      );
    }
    final bytes = asset.buffer.asUint8List(
      asset.offsetInBytes,
      asset.lengthInBytes,
    );
    return _fromPinnedBytes(bytes);
  }

  /// Exact token count for the supplied text.
  Future<int> countTokens(String text) async {
    if (_reservedSpecialTokens.any((token) => text.contains(token))) {
      throw const AiExactTokenizerException(
        'AI_TOKENIZER_RESERVED_SPECIAL_TOKEN_INPUT_UNSUPPORTED',
      );
    }
    try {
      return _counter.count(text);
    } on Object {
      throw const AiExactTokenizerException('AI_TOKENIZER_COUNT_FAILED');
    }
  }

  /// Injects vocabulary bytes for integrity and tokenizer-vector tests.
  ///
  /// The same pinned SHA-256 check and exact-BPE assertion used by [load] are
  /// always applied; tests cannot inject a substitute vocabulary.
  @visibleForTesting
  static Future<AiCl100kBaseTokenizer> fromBytesForTesting(
    Uint8List bytes,
  ) {
    return _fromPinnedBytes(bytes);
  }

  static Future<AiCl100kBaseTokenizer> _fromPinnedBytes(
    Uint8List bytes,
  ) async {
    final actualSha256 = sha256.convert(bytes).toString();
    if (actualSha256 != vocabularySha256) {
      throw const AiExactTokenizerException(
        'AI_TOKENIZER_VOCABULARY_CHECKSUM_MISMATCH',
      );
    }

    final TokenCounter counter;
    try {
      // LlmModel.gpt4 is used only to select the cl100k_base encoding family.
      // Its context-window and pricing metadata are not used by this service.
      counter = await TokenCounter.forModel(LlmModel.gpt4).loadVocab(
        BytesVocabLoader(bytes),
        specialTokens: TiktokenSpecialTokens.cl100kBase,
      );
    } on Object {
      throw const AiExactTokenizerException(
        'AI_TOKENIZER_EXACT_BPE_INITIALIZATION_FAILED',
      );
    }

    if (!counter.isExact) {
      throw const AiExactTokenizerException(
        'AI_TOKENIZER_EXACT_BPE_REQUIRED',
      );
    }
    return AiCl100kBaseTokenizer._(counter);
  }
}
