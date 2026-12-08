import 'package:nihaisha_app/screens/local_ai_interview_screen.dart';

/// Ordinary Assistant Widget suites do not exercise persisted Cloud Media
/// selections. Keep their fake-async tests off the real SQLite lookup path;
/// media-specific tests opt in through the per-widget resolver, which takes
/// precedence over this suite-wide default.
Future<void> testExecutable(Future<void> Function() testMain) async {
  LocalAiInterviewScreen.testDefaultCloudMediaTaskSelection = false;
  LocalAiInterviewScreen.testDefaultEmbeddingTaskUnconfigured = true;
  LocalAiInterviewScreen.testDefaultRerankerTaskUnconfigured = true;
  await testMain();
}
