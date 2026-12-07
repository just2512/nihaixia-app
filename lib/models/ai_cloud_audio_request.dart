/// Immutable completed recording input for the Cloud audio-understanding task.
///
/// The current App recorder produces WAV files (16 kHz, mono) and enforces a
/// 15 MiB Local attachment ceiling. Cloud requests encode audio as Base64 JSON. A 5 MiB raw limit leaves room
/// for Base64 expansion and JSON framing inside the existing 8 MiB transport
/// ceiling without changing Local attachment behavior.
///
/// This DTO deliberately does not choose a Provider endpoint, multipart
/// encoding, transcription model, or audio protocol. Those belong to a
/// separately reviewed Cloud Audio Adapter contract.
class AiCloudAudioRequest {
  factory AiCloudAudioRequest({
    required List<int> audioBytes,
    String mimeType = wavMimeType,
  }) {
    if (audioBytes.isEmpty || audioBytes.length > maxAttachmentBytes) {
      throw ArgumentError('AI_CLOUD_AUDIO_SIZE_INVALID');
    }
    if (audioBytes.any((byte) => byte < 0 || byte > 0xff)) {
      throw ArgumentError('AI_CLOUD_AUDIO_BYTE_VALUE_INVALID');
    }
    if (mimeType != wavMimeType || !_isCompleteWaveFile(audioBytes)) {
      throw ArgumentError('AI_CLOUD_AUDIO_FORMAT_UNSUPPORTED');
    }
    return AiCloudAudioRequest._(
      bytes: List<int>.unmodifiable(audioBytes),
      mimeType: mimeType,
    );
  }

  AiCloudAudioRequest._({
    required this.bytes,
    required this.mimeType,
  });

  static const String wavMimeType = 'audio/wav';

  /// Matches the existing shared AiHttpTransport default request-body bound.
  /// The eventual protocol adapter must still account for its framing overhead.
  static const int maxAttachmentBytes = 5 * 1024 * 1024;

  final List<int> bytes;
  final String mimeType;

  static bool _isCompleteWaveFile(List<int> bytes) {
    if (bytes.length < 12 ||
        !_matchesAscii(bytes, 0, 'RIFF') ||
        !_matchesAscii(bytes, 8, 'WAVE')) {
      return false;
    }

    final riffEnd = _readUint32(bytes, 4) + 8;
    if (riffEnd != bytes.length || riffEnd < 12) return false;

    var cursor = 12;
    var hasFormat = false;
    var hasAudioData = false;
    while (cursor < riffEnd) {
      if (riffEnd - cursor < 8) return false;
      final chunkLength = _readUint32(bytes, cursor + 4);
      final chunkDataStart = cursor + 8;
      final chunkEnd = chunkDataStart + chunkLength;
      if (chunkEnd > riffEnd) return false;

      if (_matchesAscii(bytes, cursor, 'fmt ')) {
        if (chunkLength < 16) return false;
        hasFormat = true;
      } else if (_matchesAscii(bytes, cursor, 'data')) {
        if (chunkLength == 0) return false;
        hasAudioData = true;
      }

      cursor = chunkEnd + (chunkLength.isOdd ? 1 : 0);
      if (cursor > riffEnd) return false;
    }
    return cursor == riffEnd && hasFormat && hasAudioData;
  }

  static bool _matchesAscii(List<int> bytes, int offset, String value) {
    if (offset < 0 || offset + value.length > bytes.length) return false;
    for (var index = 0; index < value.length; index++) {
      if (bytes[offset + index] != value.codeUnitAt(index)) return false;
    }
    return true;
  }

  static int _readUint32(List<int> bytes, int offset) =>
      bytes[offset] |
      (bytes[offset + 1] << 8) |
      (bytes[offset + 2] << 16) |
      (bytes[offset + 3] << 24);
}
