import '../models/ai_cloud_image_request.dart';
import '../models/ai_model_config.dart';
import '../models/ai_provider_config.dart';
import 'ai_task_model_resolver.dart';

/// In-memory Gateway envelope that pins the exact Provider/Model configuration
/// already checked against the persisted user-consent record. Snapshot fields
/// are never serialized into the vendor payload.
class AiCloudImageDispatchRequest {
  AiCloudImageDispatchRequest._({
    required this.image,
    required Map<String, Object?> providerSnapshot,
    required Map<String, Object?> modelSnapshot,
  })  : providerSnapshot =
            Map<String, Object?>.unmodifiable(providerSnapshot),
        modelSnapshot = Map<String, Object?>.unmodifiable(modelSnapshot);

  factory AiCloudImageDispatchRequest.pin({
    required AiCloudImageRequest image,
    required AiProviderConfig provider,
    required AiModelConfig model,
  }) =>
      AiCloudImageDispatchRequest._(
        image: image,
        providerSnapshot: provider.toDatabaseRow(),
        modelSnapshot: model.toDatabaseRow(),
      );

  final AiCloudImageRequest image;
  final Map<String, Object?> providerSnapshot;
  final Map<String, Object?> modelSnapshot;

  bool matches(AiResolvedTaskModel resolved) =>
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
