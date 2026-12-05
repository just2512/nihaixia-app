import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nihaisha_app/services/ai_cl100k_base_tokenizer.dart';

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

void main() {
  group('AiCl100kBaseTokenizer', () {
    test('loads only the pinned vocabulary in exact BPE mode', () async {
      final tokenizer = await _loadTokenizer();

      expect(tokenizer.isExact, isTrue);
      expect(AiCl100kBaseTokenizer.tokenizerId, 'cl100k_base');
      expect(
        AiCl100kBaseTokenizer.tokenizerRevision,
        'token_counter-1.0.0+cl100k_base-sha256-'
        '223921b76ee99bde995b7ff738513eef100fb51d18c93597a113bcffe865b2a7',
      );
    });

    test('matches published cl100k_base reference vectors', () async {
      final tokenizer = await _loadTokenizer();

      expect(
        await tokenizer.countTokens('antidisestablishmentarianism'),
        6,
      );
      expect(await tokenizer.countTokens('2 + 2 = 4'), 7);
      expect(await tokenizer.countTokens('お誕生日おめでとう'), 9);
    });

    test('counts empty input exactly without inventing a token', () async {
      final tokenizer = await _loadTokenizer();

      expect(await tokenizer.countTokens(''), 0);
    });

    test(
      'rejects every reserved cl100k special-token literal',
      () async {
        final tokenizer = await _loadTokenizer();
        const reservedTokens = [
          '<|endoftext|>',
          '<|fim_prefix|>',
          '<|fim_middle|>',
          '<|fim_suffix|>',
          '<|endofprompt|>',
        ];

        for (final token in reservedTokens) {
          await expectLater(
            tokenizer.countTokens('before $token after'),
            throwsA(
              isA<AiExactTokenizerException>().having(
                (error) => error.code,
                'code',
                'AI_TOKENIZER_RESERVED_SPECIAL_TOKEN_INPUT_UNSUPPORTED',
              ),
            ),
            reason: 'Reserved token $token must not be tokenized as plain text',
          );
        }
      },
    );

    test('rejects changed or substitute vocabulary bytes', () async {
      await expectLater(
        AiCl100kBaseTokenizer.fromBytesForTesting(
          Uint8List.fromList(<int>[1, 2, 3]),
        ),
        throwsA(
          isA<AiExactTokenizerException>().having(
            (error) => error.code,
            'code',
            'AI_TOKENIZER_VOCABULARY_CHECKSUM_MISMATCH',
          ),
        ),
      );
    });
  });
}
