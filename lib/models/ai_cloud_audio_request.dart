/// Immutable completed recording input for the Cloud audio-understanding task.
///
/// The current App recorder produces WAV files (16 kHz, mono) and enforces a
/// 15 MiB Local attachment ceiling. Cloud requests use the existing 8 MiB
/// bounded HTTP transport, so this transport-neutral request applies that
/// tighter byte ceiling without changing Local attachment behavior.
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
    if (mimeType != wavMimeType || !_hasWaveSignature(audioBytes)) {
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
  static const int maxAttachmentBytes = 8 * 1024 * 1024;

  final List<int> bytes;
  final String mimeType;

  static bool _hasWaveSignature(List<int> bytes) =>
      bytes.length >= 12 &&
      bytes[0] == 0x52 && // R
      bytes[1] == 0x49 && // I
      bytes[2] == 0x46 && // F
      bytes[3] == 0x46 && // F
      bytes[8] == 0x57 && // W
      bytes[9] == 0x41 && // A
      bytes[10] == 0x56 && // V
      bytes[11] == 0x45; // E
}
