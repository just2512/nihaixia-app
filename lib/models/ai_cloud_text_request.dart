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

/// Provider-bound data-scope snapshot used to assemble one Cloud text request.
/// The adapter rechecks that these scopes remain granted before each network call.
class AiCloudTextRequestAuthorization {
  const AiCloudTextRequestAuthorization({
    required this.providerId,
    required this.allowUserText,
    this.allowSessionState = false,
    this.allowKnowledge = false,
  });

  final String providerId;
  final bool allowUserText;
  final bool allowSessionState;
  final bool allowKnowledge;
}

/// A complete, App-assembled prompt for one cloud text request.
///
/// Evidence, session state and the response contract must already have been
/// assembled by the existing App request/knowledge adapters. Do not construct
/// this object from raw model output or place API secrets in it.
class AiCloudTextRequest {
  AiCloudTextRequest({
    required List<AiCloudTextMessage> messages,
    this.authorization,
  }) : messages = List<AiCloudTextMessage>.unmodifiable(messages) {
    if (this.messages.isEmpty ||
        !this.messages.any((message) => message.role == AiCloudTextRole.user) ||
        this.messages.any((message) => message.content.trim().isEmpty)) {
      throw ArgumentError('AI_CLOUD_TEXT_MESSAGES_INVALID');
    }
    final scope = authorization;
    if (scope != null &&
        (scope.providerId.trim().isEmpty || !scope.allowUserText)) {
      throw ArgumentError('AI_CLOUD_TEXT_AUTHORIZATION_INVALID');
    }
  }

  final List<AiCloudTextMessage> messages;
  final AiCloudTextRequestAuthorization? authorization;

  List<Map<String, Object?>> toOpenAiMessages() => List.unmodifiable(
        messages.map((message) => message.toOpenAiMap()),
      );
}
