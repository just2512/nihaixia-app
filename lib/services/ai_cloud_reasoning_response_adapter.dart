import '../models/reasoning_request.dart';
import '../models/reasoning_response.dart';
import 'reasoning_response_codec.dart';

/// Maps one provider-neutral cloud text completion into the existing strict
/// App reasoning-response contract.
///
/// The adapter binds decoding to the original request ID and only the evidence
/// candidates actually supplied for that request. It does not resolve source
/// IDs, execute actions, authorize capabilities, or perform IO.
class AiCloudReasoningResponseAdapter {
  const AiCloudReasoningResponseAdapter();

  ReasoningResponseDecodeResult decode({
    required String completionContent,
    required ReasoningRequest request,
  }) {
    if (request.mode == 'tools' ||
        request.allowedCapabilityIds.isNotEmpty) {
      return _unsupported('AI_CLOUD_REASONING_TOOL_SCOPE_UNSUPPORTED');
    }
    if (request.attachmentType != null || request.attachmentPromptGenerated) {
      return _unsupported('AI_CLOUD_REASONING_ATTACHMENT_SCOPE_UNSUPPORTED');
    }

    return ReasoningResponseCodec.decode(
      raw: completionContent,
      expectedRequestId: request.requestId,
      rankedEvidenceIds: request.rankedEvidence
          .map((reference) => reference.evidenceId)
          .toSet(),
      knownEvidenceIds: request.knownEvidenceIds.toSet(),
      // Cloud Stage 3 is text-only. No model-produced action proposal is
      // authorized by this adapter, even if a caller accidentally supplies
      // a non-empty capability set in a future request type.
      allowedCapabilityIds: const {},
    );
  }

  ReasoningResponseDecodeResult _unsupported(String diagnostic) =>
      ReasoningResponseDecodeResult(
        status: ReasoningResponseStatus.unknown,
        diagnostics: [diagnostic],
      );
}
