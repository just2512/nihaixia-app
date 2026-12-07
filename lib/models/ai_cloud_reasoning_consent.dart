/// Provider-bound data scopes that may be included in one Cloud reasoning request.
///
/// This value must be obtained from an explicit user confirmation or a
/// persisted grant whose Provider identity still matches the selected
/// connection. A caller-created instance alone is not persisted authority.
class AiCloudReasoningConsent {
  const AiCloudReasoningConsent({
    required this.providerId,
    required this.confirmedProviderId,
    required this.allowUserText,
    required this.allowSessionState,
    required this.allowKnowledge,
    this.allowUserImage = false,
    this.allowUserAudio = false,
  });

  final String providerId;
  final String confirmedProviderId;
  final bool allowUserText;
  final bool allowSessionState;
  final bool allowKnowledge;
  final bool allowUserImage;
  final bool allowUserAudio;
}
