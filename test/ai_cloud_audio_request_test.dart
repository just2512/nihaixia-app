import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/ai_cloud_audio_request.dart';

void main() {
  group('AiCloudAudioRequest', () {
    const validWaveHeader = <int>[
      0x52, 0x49, 0x46, 0x46, // RIFF
      0x24, 0x00, 0x00, 0x00, // RIFF chunk length
      0x57, 0x41, 0x56, 0x45, // WAVE
    ];

    test('copies input bytes and fixes the current App WAV MIME contract', () {
      final source = [...validWaveHeader, 0x01, 0x02];
      final request = AiCloudAudioRequest(audioBytes: source);
      source[0] = 0;
      expect(request.bytes.first, 0x52);
      expect(request.mimeType, 'audio/wav');
      expect(request.bytes, isNot(same(source)));
    });

    test('rejects empty and oversized audio payloads', () {
      expect(
        () => AiCloudAudioRequest(audioBytes: const []),
        throwsArgumentError,
      );
      expect(
        () => AiCloudAudioRequest(
          audioBytes: [
            ...validWaveHeader,
            ...List<int>.filled(
              AiCloudAudioRequest.maxAttachmentBytes + 1 - 12,
              0,
            ),
          ],
        ),
        throwsArgumentError,
      );
    });

    test('rejects byte values outside the unsigned range', () {
      expect(
        () => AiCloudAudioRequest(audioBytes: [...validWaveHeader, -1]),
        throwsArgumentError,
      );
      expect(
        () => AiCloudAudioRequest(audioBytes: [...validWaveHeader, 256]),
        throwsArgumentError,
      );
    });

    test('accepts only RIFF/WAVE signature with the matching MIME type', () {
      expect(
        AiCloudAudioRequest(audioBytes: validWaveHeader).mimeType,
        'audio/wav',
      );
      expect(
        () => AiCloudAudioRequest(
          audioBytes: validWaveHeader,
          mimeType: 'audio/mpeg',
        ),
        throwsArgumentError,
      );
      expect(
        () => AiCloudAudioRequest(
          audioBytes: const [0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0],
        ),
        throwsArgumentError,
      );
      expect(
        () => AiCloudAudioRequest(
          audioBytes: const [
            0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0,
            0x4d, 0x50, 0x33, 0x20,
          ],
        ),
        throwsArgumentError,
      );
    });
  });
}
