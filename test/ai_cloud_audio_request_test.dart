import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/ai_cloud_audio_request.dart';

List<int> _chunk(String id, List<int> payload) => [
      ...id.codeUnits,
      payload.length & 0xff,
      (payload.length >> 8) & 0xff,
      (payload.length >> 16) & 0xff,
      (payload.length >> 24) & 0xff,
      ...payload,
      if (payload.length.isOdd) 0,
    ];

List<int> _wave({
  List<int>? format,
  List<int>? data,
  List<List<int>> extraChunks = const [],
}) {
  final chunks = [
    if (format != null) _chunk('fmt ', format),
    ...extraChunks,
    if (data != null) _chunk('data', data),
  ];
  final body = [...'WAVE'.codeUnits, ...chunks.expand((chunk) => chunk)];
  final riffSize = body.length;
  return [
    ...'RIFF'.codeUnits,
    riffSize & 0xff,
    (riffSize >> 8) & 0xff,
    (riffSize >> 16) & 0xff,
    (riffSize >> 24) & 0xff,
    ...body,
  ];
}

void main() {
  group('AiCloudAudioRequest', () {
    final validWave = _wave(
      format: const [
        0x01, 0x00, // PCM
        0x01, 0x00, // mono
        0x80, 0x3e, 0x00, 0x00, // 16000 Hz
        0x00, 0x7d, 0x00, 0x00, // byte rate
        0x02, 0x00, // block align
        0x10, 0x00, // 16-bit samples
      ],
      data: const [0x01, 0x00],
    );

    test('copies input bytes and fixes the current App WAV MIME contract', () {
      final source = [...validWave];
      final request = AiCloudAudioRequest(audioBytes: source);
      source[0] = 0;
      expect(request.bytes.first, 0x52);
      expect(request.mimeType, 'audio/wav');
      expect(request.bytes, isNot(same(source)));
    });

    test('accepts a complete WAV exactly at the 5 MiB encoded-request-safe limit', () {
      final paddingLength =
          AiCloudAudioRequest.maxAttachmentBytes - validWave.length - 8;
      expect(paddingLength.isEven, isTrue);
      final boundaryWave = _wave(
        format: const [
          0x01, 0x00, // PCM
          0x01, 0x00, // mono
          0x80, 0x3e, 0x00, 0x00, // 16000 Hz
          0x00, 0x7d, 0x00, 0x00, // byte rate
          0x02, 0x00, // block align
          0x10, 0x00, // 16-bit samples
        ],
        extraChunks: [
          _chunk('JUNK', List<int>.filled(paddingLength, 0)),
        ],
        data: const [0x01, 0x00],
      );

      expect(boundaryWave.length, AiCloudAudioRequest.maxAttachmentBytes);
      final request = AiCloudAudioRequest(audioBytes: boundaryWave);
      expect(request.bytes.length, AiCloudAudioRequest.maxAttachmentBytes);
    });

    test('rejects empty and oversized audio payloads', () {
      expect(
        () => AiCloudAudioRequest(audioBytes: const []),
        throwsArgumentError,
      );
      expect(
        () => AiCloudAudioRequest(
          audioBytes: [
            ...validWave,
            ...List<int>.filled(
              AiCloudAudioRequest.maxAttachmentBytes + 1 - validWave.length,
              0,
            ),
          ],
        ),
        throwsArgumentError,
      );
    });

    test('rejects byte values outside the unsigned range', () {
      expect(
        () => AiCloudAudioRequest(audioBytes: [...validWave, -1]),
        throwsArgumentError,
      );
      expect(
        () => AiCloudAudioRequest(audioBytes: [...validWave, 256]),
        throwsArgumentError,
      );
    });

    test('accepts complete PCM WAV and padded ancillary chunks', () {
      final withAncillaryChunk = _wave(
        format: const [
          1, 0, 1, 0, 0x80, 0x3e, 0, 0,
          0, 0x7d, 0, 0, 2, 0, 16, 0,
        ],
        extraChunks: [
          _chunk('JUNK', const [0x41, 0x42, 0x43]),
        ],
        data: const [1, 0],
      );
      expect(
        AiCloudAudioRequest(audioBytes: validWave).mimeType,
        'audio/wav',
      );
      expect(
        AiCloudAudioRequest(audioBytes: withAncillaryChunk).bytes,
        hasLength(withAncillaryChunk.length),
      );
    });

    test('rejects mismatched MIME, truncated RIFF and non-WAVE formats', () {
      expect(
        () => AiCloudAudioRequest(
          audioBytes: validWave,
          mimeType: 'audio/mpeg',
        ),
        throwsArgumentError,
      );
      expect(
        () => AiCloudAudioRequest(
          audioBytes: validWave.sublist(0, validWave.length - 1),
        ),
        throwsArgumentError,
      );
      final mp3Like = [...validWave]..replaceRange(8, 12, 'MP3 '.codeUnits);
      expect(
        () => AiCloudAudioRequest(audioBytes: mp3Like),
        throwsArgumentError,
      );
    });

    test(
      'rejects WAV encoding, channel, sample-rate and sample-width drift',
      () {
        final unsupported = <List<int>>[
          // IEEE float instead of the recorder's PCM format.
          _wave(
            format: const [
              0x03, 0x00, 0x01, 0x00, 0x00, 0x3e, 0x00, 0x00,
              0x00, 0x7d, 0x00, 0x00, 0x02, 0x00, 0x10, 0x00,
            ],
            data: const [0x01, 0x00],
          ),
          // Stereo instead of mono.
          _wave(
            format: const [
              0x01, 0x00, 0x02, 0x00, 0x00, 0x3e, 0x00, 0x00,
              0x00, 0xfa, 0x00, 0x00, 0x04, 0x00, 0x10, 0x00,
            ],
            data: const [0x01, 0x00, 0x02, 0x00],
          ),
          // 48 kHz instead of 16 kHz.
          _wave(
            format: const [
              0x01, 0x00, 0x01, 0x00, 0x80, 0xbb, 0x00, 0x00,
              0x00, 0x77, 0x01, 0x00, 0x02, 0x00, 0x10, 0x00,
            ],
            data: const [0x01, 0x00],
          ),
          // 8-bit samples instead of 16-bit samples.
          _wave(
            format: const [
              0x01, 0x00, 0x01, 0x00, 0x80, 0x3e, 0x00, 0x00,
              0x00, 0x7d, 0x00, 0x00, 0x01, 0x00, 0x08, 0x00,
            ],
            data: const [0x01],
          ),
          // A 16-bit PCM data chunk must contain complete sample frames.
          _wave(
            format: const [
              0x01, 0x00, 0x01, 0x00, 0x80, 0x3e, 0x00, 0x00,
              0x00, 0x7d, 0x00, 0x00, 0x02, 0x00, 0x10, 0x00,
            ],
            data: const [0x01],
          ),
        ];

        for (final payload in unsupported) {
          expect(
            () => AiCloudAudioRequest(audioBytes: payload),
            throwsArgumentError,
          );
        }
      },
    );

    test('rejects malformed chunk lengths and missing required chunks', () {
      final badDeclaredSize = [...validWave]..[4] = validWave[4] - 1;
      expect(
        () => AiCloudAudioRequest(audioBytes: badDeclaredSize),
        throwsArgumentError,
      );
      expect(
        () => AiCloudAudioRequest(
          audioBytes: _wave(format: const [1, 2, 3], data: const [1, 0]),
        ),
        throwsArgumentError,
      );
      expect(
        () => AiCloudAudioRequest(
          audioBytes: _wave(
            format: const [
              1, 0, 1, 0, 0x80, 0x3e, 0, 0,
              0, 0x7d, 0, 0, 2, 0, 16, 0,
            ],
          ),
        ),
        throwsArgumentError,
      );
      expect(
        () => AiCloudAudioRequest(
          audioBytes: _wave(
            format: const [
              1, 0, 1, 0, 0x80, 0x3e, 0, 0,
              0, 0x7d, 0, 0, 2, 0, 16, 0,
            ],
            data: const [],
          ),
        ),
        throwsArgumentError,
      );
    });
  });
}
