import '../models/ai_cloud_audio_request.dart';
import '../models/ai_model_config.dart';
import '../models/ai_provider_config.dart';
import 'ai_task_model_resolver.dart';

/// In-memory Gateway envelope pinning the exact Provider/Model configuration
/// selected when the Cloud audio request was prepared.
///
/// The snapshot is only a race guard; it is never serialized to a Provider.
class AiCloudAudioDispatchRequest {
  AiCloudAudioDispatchRequest._({
    required this.audio,
    required Map<String, Object?> providerSnapshot,
    required Map<String, Object?> modelSnapshot,
  })  : providerSnapshot = Map<String, Object?>.unmodifiable(providerSnapshot),
        modelSnapshot = Map<String, Object?>.unmodifiable(modelSnapshot);

  factory AiCloudAudioDispatchRequest.pin({
    required AiCloudAudioRequest audio,
    required AiProviderConfig provider,
    required AiModelConfig model,
  }) =>
      AiCloudAudioDispatchRequest._(
        audio: audio,
        providerSnapshot: provider.toDatabaseRow(),
        modelSnapshot: model.toDatabaseRow(),
      );

  final AiCloudAudioRequest audio;
  final Map<String, Object?> providerSnapshot;
  final Map<String, Object?> modelSnapshot;

  bool matches(AiResolvedTaskModel resolved) =>
      resolved.requestedTaskKind == AiTaskKind.audioUnderstanding &&
      resolved.provider != null &&
      resolved.modelConfig != null &&
      _sameRow(providerSnapshot, resolved.provider!.toDatabaseRow()) &&
      _sameRow(modelSnapshot, resolved.modelConfig!.toDatabaseRow());

  bool _sameRow(
    Map<String, Object?> expected,
    Map<String, Object?> actual,
  ) =>
      expected.length == actual.length &&
      expected.entries.every(
        (entry) =>
            actual.containsKey(entry.key) && actual[entry.key] == entry.value,
      );
}
