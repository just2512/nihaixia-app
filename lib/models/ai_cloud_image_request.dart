import 'dart:convert';

/// Immutable, user-selected image bytes only. File paths, local identifiers,
/// session snapshots, knowledge content and tool data are not representable.
class AiCloudImageRequest {
  factory AiCloudImageRequest({
    required String prompt,
    required List<int> imageBytes,
    required String mimeType,
  }) {
    if (prompt.trim().isEmpty ||
        utf8.encode(prompt).length > maxPromptBytes) {
      throw ArgumentError('AI_CLOUD_IMAGE_PROMPT_INVALID');
    }
    if (imageBytes.isEmpty || imageBytes.length > maxAttachmentBytes) {
      throw ArgumentError('AI_CLOUD_IMAGE_SIZE_INVALID');
    }
    if (imageBytes.any((byte) => byte < 0 || byte > 0xff)) {
      throw ArgumentError('AI_CLOUD_IMAGE_BYTE_VALUE_INVALID');
    }
    if (!_supportedMimeTypes.contains(mimeType) ||
        !_matchesImageSignature(imageBytes, mimeType)) {
      throw ArgumentError('AI_CLOUD_IMAGE_FORMAT_UNSUPPORTED');
    }
    return AiCloudImageRequest._(
      prompt: prompt,
      bytes: List<int>.unmodifiable(imageBytes),
      mimeType: mimeType,
    );
  }

  AiCloudImageRequest._({
    required this.prompt,
    required this.bytes,
    required this.mimeType,
  });

  static const int maxPromptBytes = 32 * 1024;

  /// Base64 expands bytes by roughly 4/3. Keep the request below the existing
  /// 8 MiB JSON transport limit without changing the Local 15 MiB attachment cap.
  static const int maxAttachmentBytes = 5 * 1024 * 1024;

  static const Set<String> _supportedMimeTypes = {
    'image/jpeg',
    'image/png',
    'image/webp',
  };

  final String prompt;
  final List<int> bytes;
  final String mimeType;

  static bool _matchesImageSignature(List<int> bytes, String mimeType) {
    switch (mimeType) {
      case 'image/jpeg':
        return bytes.length >= 3 &&
            bytes[0] == 0xff &&
            bytes[1] == 0xd8 &&
            bytes[2] == 0xff;
      case 'image/png':
        const signature = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
        return bytes.length >= signature.length &&
            List.generate(signature.length, (i) => bytes[i])
                .asMap()
                .entries
                .every((entry) => entry.value == signature[entry.key]);
      case 'image/webp':
        return bytes.length >= 12 &&
            ascii.decode(bytes.sublist(0, 4), allowInvalid: true) == 'RIFF' &&
            _readUint32LittleEndian(bytes, 4) == bytes.length - 8 &&
            ascii.decode(bytes.sublist(8, 12), allowInvalid: true) == 'WEBP';
      default:
        return false;
    }
  }

  static int _readUint32LittleEndian(List<int> bytes, int offset) =>
      bytes[offset] |
      (bytes[offset + 1] << 8) |
      (bytes[offset + 2] << 16) |
      (bytes[offset + 3] << 24);
}
