/// One app-authored OpenAI-compatible chat message for a selected cloud
/// text model. This is transport input only; it carries no credentials.
enum AiCloudTextRole {
  system,
  user,
  assistant,
}

class AiCloudTextMessage {
  const AiCloudTextMessage({
    required this.role,
    required this.content,
  });

  final AiCloudTextRole role;
  final String content;

  Map<String, Object?> toOpenAiMap() => {
        'role': role.name,
        'content': content,
      };
}

/// A complete, App-assembled prompt for one cloud text request.
///
/// Evidence, session state and the response contract must already have been
/// assembled by the existing App request/knowledge adapters. Do not construct
/// this object from raw model output or place API secrets in it.
class AiCloudTextRequest {
  AiCloudTextRequest({
    required List<AiCloudTextMessage> messages,
  }) : messages = List<AiCloudTextMessage>.unmodifiable(messages) {
    if (this.messages.isEmpty ||
        !this.messages.any((message) => message.role == AiCloudTextRole.user) ||
        this.messages.any((message) => message.content.trim().isEmpty)) {
      throw ArgumentError('AI_CLOUD_TEXT_MESSAGES_INVALID');
    }
  }

  final List<AiCloudTextMessage> messages;

  List<Map<String, Object?>> toOpenAiMessages() => List.unmodifiable(
        messages.map((message) => message.toOpenAiMap()),
      );
}
