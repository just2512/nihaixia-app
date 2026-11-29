import 'package:flutter_test/flutter_test.dart';
import 'package:nihaisha_app/models/ai_cloud_text_request.dart';

void main() {
  group('AiCloudTextRequest', () {
    test('preserves App-authored message order and OpenAI roles', () {
      final request = AiCloudTextRequest(
        messages: const [
          AiCloudTextMessage(
            role: AiCloudTextRole.system,
            content: 'System contract',
          ),
          AiCloudTextMessage(
            role: AiCloudTextRole.user,
            content: 'Original user wording',
          ),
          AiCloudTextMessage(
            role: AiCloudTextRole.assistant,
            content: 'Prior assistant turn',
          ),
        ],
      );

      expect(request.toOpenAiMessages(), [
        {'role': 'system', 'content': 'System contract'},
        {'role': 'user', 'content': 'Original user wording'},
        {'role': 'assistant', 'content': 'Prior assistant turn'},
      ]);
    });

    test('rejects an empty transcript and transcripts without user text', () {
      expect(
        () => AiCloudTextRequest(messages: const []),
        throwsArgumentError,
      );
      expect(
        () => AiCloudTextRequest(messages: const [
          AiCloudTextMessage(
            role: AiCloudTextRole.system,
            content: 'System contract',
          ),
        ]),
        throwsArgumentError,
      );
    });

    test('rejects blank message content', () {
      expect(
        () => AiCloudTextRequest(messages: const [
          AiCloudTextMessage(
            role: AiCloudTextRole.user,
            content: ' ',
          ),
        ]),
        throwsArgumentError,
      );
    });
  });
}
