import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/ai_cloud_image_request.dart';

void main() {
  group('AiCloudImageRequest', () {
    test('copies bytes and rejects empty or oversized prompts', () {
      final bytes = <int>[0xff, 0xd8, 0xff];
      final request = AiCloudImageRequest(
        prompt: 'Describe',
        imageBytes: bytes,
        mimeType: 'image/jpeg',
      );
      bytes[0] = 0;
      expect(request.bytes.first, 0xff);

      expect(
        () => AiCloudImageRequest(
          prompt: ' ',
          imageBytes: const [0xff, 0xd8, 0xff],
          mimeType: 'image/jpeg',
        ),
        throwsArgumentError,
      );
      expect(
        () => AiCloudImageRequest(
          prompt: List<String>.filled(
            AiCloudImageRequest.maxPromptBytes + 1,
            'x',
          ).join(),
          imageBytes: const [0xff, 0xd8, 0xff],
          mimeType: 'image/jpeg',
        ),
        throwsArgumentError,
      );
    });

    test('rejects values outside the unsigned byte range', () {
      expect(
        () => AiCloudImageRequest(
          prompt: 'describe this image',
          imageBytes: [0xff, 0xd8, 0xff, 256],
          mimeType: 'image/jpeg',
        ),
        throwsArgumentError,
      );
      expect(
        () => AiCloudImageRequest(
          prompt: 'describe this image',
          imageBytes: [0xff, 0xd8, 0xff, -1],
          mimeType: 'image/jpeg',
        ),
        throwsArgumentError,
      );
    });

    test('accepts only image signatures matching supported MIME types', () {
      expect(
        () => AiCloudImageRequest(
          prompt: 'Describe',
          imageBytes: const [0x89, 0x50, 0x4e, 0x47, 0x0d],
          mimeType: 'image/jpeg',
        ),
        throwsArgumentError,
      );
      expect(
        () => AiCloudImageRequest(
          prompt: 'Describe',
          imageBytes: const [0, 1, 2, 3],
          mimeType: 'image/heic',
        ),
        throwsArgumentError,
      );
      expect(
        AiCloudImageRequest(
          prompt: 'Describe',
          imageBytes: const [0xff, 0xd8, 0xff, 0x01],
          mimeType: 'image/jpeg',
        ).mimeType,
        'image/jpeg',
      );
    });

    test('caps base64 attachment payload below the shared HTTP body limit', () {
      expect(AiCloudImageRequest.maxAttachmentBytes, 5 * 1024 * 1024);
      expect(
        () => AiCloudImageRequest(
          prompt: 'Describe',
          imageBytes: List<int>.filled(
            AiCloudImageRequest.maxAttachmentBytes + 1,
            0xff,
          ),
          mimeType: 'image/jpeg',
        ),
        throwsArgumentError,
      );
    });
  });
}
