import 'dart:convert';

import '../data/ai_cloud_reasoning_consent_repository.dart';
import '../models/ai_cloud_reasoning_consent.dart';
import '../models/ai_model_config.dart';
import '../models/ai_provider_config.dart';
import '../services/ai_http_transport.dart';
import '../services/ai_model_gateway.dart';
import '../services/ai_task_model_resolver.dart';
import 'ai_tokenizer_model_binding.dart';

/// A request-scoped projection of CandidateEvidence. The adapter deliberately
/// receives no source identity, verification state, local path or session ID.
class AiCloudRerankerCandidate {
  AiCloudRerankerCandidate({
    required this.id,
    required this.title,
    required this.text,
    required this.tokenCount,
  }) {
    if (id.trim().isEmpty ||
        title.trim().isEmpty ||
        text.trim().isEmpty ||
        tokenCount <= 0) {
      throw ArgumentError('AI_CLOUD_RERANKER_CANDIDATE_INVALID');
    }
  }

  final String id;
  final String title;
  final String text;

  /// Exact tokenizer-reported count; never derived from character length.
  final int tokenCount;
}

/// Bounded query and candidate projections for one Reranker invocation.
class AiCloudRerankerRequest {
  AiCloudRerankerRequest({
    required this.query,
    required this.queryTokenCount,
    required this.modelBinding,
    required List<AiCloudRerankerCandidate> candidates,
  }) : candidates = List<AiCloudRerankerCandidate>.unmodifiable(candidates) {
    if (query.trim().isEmpty ||
        queryTokenCount <= 0 ||
        this.candidates.isEmpty) {
      throw ArgumentError('AI_CLOUD_RERANKER_REQUEST_INVALID');
    }
    final ids = this.candidates.map((candidate) => candidate.id).toList();
    if (ids.toSet().length != ids.length) {
      throw ArgumentError('AI_CLOUD_RERANKER_INPUT_IDS_DUPLICATED');
    }
  }

  final String query;

  /// Exact tokenizer-reported count; never derived from character length.
  final int queryTokenCount;

  /// App-local identity used to prove the Gateway's eventual model resolution
  /// still matches the model whose tokenizer measured this request. The
  /// adapter never serializes this binding into the Provider payload.
  final AiTokenizerModelBinding modelBinding;

  final List<AiCloudRerankerCandidate> candidates;
}

/// A validated complete permutation of the request-scoped candidate IDs.
class AiCloudRerankerResponse {
  AiCloudRerankerResponse({required List<String> orderedCandidateIds})
    : orderedCandidateIds = List<String>.unmodifiable(orderedCandidateIds);

  final List<String> orderedCandidateIds;
}

class AiCloudRerankerException implements Exception {
  const AiCloudRerankerException(this.code);

  final String code;

  @override
  String toString() => 'AiCloudRerankerException($code)';
}

/// Explicit ordered-candidate-ids JSON protocol. Provider identity and HTTPS
/// host remain user-defined; this adapter identifies only the wire contract.
class AiOrderedCandidateIdsRerankerAdapter implements AiModelTaskAdapter {
  AiOrderedCandidateIdsRerankerAdapter({
    required this.transport,
    required Future<AiCloudReasoningConsent?> Function(AiProviderConfig provider)
        loadConsent,
  }) : _loadConsent = loadConsent;

  static const String adapterIdentity = 'ordered-candidate-ids';
  static const String protocolIdentity = 'ordered-candidate-ids-v1';

  final AiHttpTransport transport;
  final Future<AiCloudReasoningConsent?> Function(AiProviderConfig provider)
      _loadConsent;

  @override
  String get adapterId => adapterIdentity;

  @override
  String get protocolId => protocolIdentity;

  @override
  Set<AiTaskKind> get supportedTasks => const {AiTaskKind.reranking};

  @override
  Future<Object?> invoke({
    required AiResolvedTaskModel model,
    required Object request,
    String? credential,
  }) async {
    final config = model.modelConfig;
    final provider = model.provider;
    if (model.requestedTaskKind != AiTaskKind.reranking ||
        config == null ||
        config.taskKind != AiTaskKind.reranking ||
        config.runtimeKind != AiRuntimeKind.cloud ||
        !config.enabled ||
        provider == null ||
        !provider.enabled ||
        config.providerId != provider.providerId ||
        provider.protocolAdapterId != adapterId ||
        config.apiProtocolId != protocolId ||
        config.outputProtocolId != protocolId ||
        credential == null ||
        credential.trim().isEmpty ||
        request is! AiCloudRerankerRequest) {
      throw const AiCloudRerankerException(
        'AI_CLOUD_RERANKER_MODEL_CONTRACT_MISMATCH',
      );
    }

    final AiTokenizerModelBinding actualBinding;
    try {
      actualBinding = AiTokenizerModelBinding.fromResolved(model);
    } on Object {
      throw const AiCloudRerankerException(
        'AI_CLOUD_RERANKER_MODEL_BINDING_CHANGED',
      );
    }
    if (!request.modelBinding.matchesBinding(actualBinding)) {
      throw const AiCloudRerankerException(
        'AI_CLOUD_RERANKER_MODEL_BINDING_CHANGED',
      );
    }

    final maxInputTokens = config.maxInputTokens;
    final maxCandidates = config.maxCandidates;
    final maxCandidateTokens = config.maxCandidateTokens;
    if (maxInputTokens == null ||
        maxInputTokens <= 0 ||
        maxCandidates == null ||
        maxCandidates <= 0 ||
        maxCandidateTokens == null ||
        maxCandidateTokens <= 0) {
      throw const AiCloudRerankerException(
        'AI_CLOUD_RERANKER_MODEL_LIMITS_INVALID',
      );
    }
    if (request.queryTokenCount > maxInputTokens) {
      throw const AiCloudRerankerException(
        'AI_CLOUD_RERANKER_QUERY_LIMIT_EXCEEDED',
      );
    }
    if (request.candidates.length > maxCandidates) {
      throw const AiCloudRerankerException(
        'AI_CLOUD_RERANKER_CANDIDATE_COUNT_EXCEEDED',
      );
    }
    var totalInputTokens = request.queryTokenCount;
    for (final candidate in request.candidates) {
      if (candidate.tokenCount > maxCandidateTokens) {
        throw const AiCloudRerankerException(
          'AI_CLOUD_RERANKER_CANDIDATE_LIMIT_EXCEEDED',
        );
      }
      // maxInputTokens is the aggregate query + candidate projection budget.
      // Subtract before adding to avoid integer overflow.
      if (candidate.tokenCount > maxInputTokens - totalInputTokens) {
        throw const AiCloudRerankerException(
          'AI_CLOUD_RERANKER_INPUT_BUDGET_EXCEEDED',
        );
      }
      totalInputTokens += candidate.tokenCount;
    }

    // Gateway credential reads and selection revalidation are asynchronous.
    // Re-read the Provider-bound data grants at the final adapter boundary so
    // revoking either scope while Gateway work is in flight blocks HTTP.
    await _requireCurrentConsent(provider);

    final uri = _endpoint(provider.baseUrl);
    final body = <String, Object?>{
      'model': config.modelIdentifier,
      'query': request.query,
      'candidates': request.candidates
          .map(
            (candidate) => {
              'id': candidate.id,
              'title': candidate.title,
              'text': candidate.text,
            },
          )
          .toList(growable: false),
    };

    final AiHttpTransportResponse response;
    try {
      response = await transport.post(
        uri: uri,
        headers: {
          'authorization': 'Bearer $credential',
          'content-type': 'application/json',
          'accept': 'application/json',
        },
        bodyBytes: utf8.encode(jsonEncode(body)),
      );
    } on AiHttpTransportException catch (error) {
      throw AiCloudRerankerException(error.code);
    } on Object {
      throw const AiCloudRerankerException(
        'AI_CLOUD_RERANKER_TRANSPORT_FAILED',
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AiCloudRerankerException(_httpFailureCode(response.statusCode));
    }
    final contentType = _header(response.headers, 'content-type');
    if (contentType == null || !_isJsonContentType(contentType)) {
      throw const AiCloudRerankerException(
        'AI_CLOUD_RERANKER_CONTENT_TYPE_UNSUPPORTED',
      );
    }

    final Map<String, dynamic> payload;
    try {
      final decoded = jsonDecode(response.decodeBodyAsUtf8());
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException();
      }
      payload = decoded;
    } on Object {
      throw const AiCloudRerankerException(
        'AI_CLOUD_RERANKER_RESPONSE_JSON_INVALID',
      );
    }

    final rawIds = payload['ordered_candidate_ids'];
    if (rawIds is! List || rawIds.any((value) => value is! String)) {
      throw const AiCloudRerankerException(
        'AI_CLOUD_RERANKER_RESPONSE_IDS_INVALID',
      );
    }
    final ids = rawIds.cast<String>();
    if (ids.any((id) => id.trim().isEmpty)) {
      throw const AiCloudRerankerException(
        'AI_CLOUD_RERANKER_RESPONSE_ID_EMPTY',
      );
    }

    final inputIds = request.candidates
        .map((candidate) => candidate.id)
        .toSet();
    final outputIds = ids.toSet();
    if (outputIds.length != ids.length) {
      throw const AiCloudRerankerException(
        'AI_CLOUD_RERANKER_RESPONSE_ID_DUPLICATED',
      );
    }
    if (ids.length != inputIds.length) {
      throw const AiCloudRerankerException(
        'AI_CLOUD_RERANKER_RESPONSE_ID_COUNT_MISMATCH',
      );
    }
    if (!inputIds.containsAll(outputIds)) {
      throw const AiCloudRerankerException(
        'AI_CLOUD_RERANKER_RESPONSE_ID_UNKNOWN',
      );
    }
    if (!outputIds.containsAll(inputIds)) {
      throw const AiCloudRerankerException(
        'AI_CLOUD_RERANKER_RESPONSE_ID_MISSING',
      );
    }

    return AiCloudRerankerResponse(orderedCandidateIds: ids);
  }

  Future<void> _requireCurrentConsent(AiProviderConfig provider) async {
    final AiCloudReasoningConsent? consent;
    try {
      consent = await _loadConsent(provider);
    } on Object {
      throw const AiCloudRerankerException(
        'AI_CLOUD_RERANKER_CONSENT_STATUS_UNKNOWN',
      );
    }
    if (consent == null) {
      throw const AiCloudRerankerException(
        'AI_CLOUD_RERANKER_CONSENT_REQUIRED',
      );
    }
    if (consent.providerId != provider.providerId ||
        consent.confirmedProviderId != provider.providerId) {
      throw const AiCloudRerankerException(
        'AI_CLOUD_RERANKER_PROVIDER_CONSENT_MISMATCH',
      );
    }
    if (!consent.allowUserText) {
      throw const AiCloudRerankerException(
        'AI_CLOUD_RERANKER_USER_TEXT_SCOPE_NOT_AUTHORIZED',
      );
    }
    if (!consent.allowKnowledge) {
      throw const AiCloudRerankerException(
        'AI_CLOUD_RERANKER_KNOWLEDGE_SCOPE_NOT_AUTHORIZED',
      );
    }
  }

  Uri _endpoint(String baseUrl) {
    final base = Uri.parse(baseUrl);
    final basePath = base.path.endsWith('/') ? base.path : '${base.path}/';
    return base.replace(path: '${basePath}rerank');
  }

  String _httpFailureCode(int statusCode) {
    if (statusCode == 401) return 'AI_HTTP_UNAUTHORIZED';
    if (statusCode == 403) return 'AI_HTTP_FORBIDDEN';
    if (statusCode == 429) return 'AI_HTTP_RATE_LIMITED';
    if (statusCode >= 500) return 'AI_HTTP_SERVER_ERROR';
    if (statusCode >= 400) return 'AI_HTTP_CLIENT_ERROR';
    return 'AI_HTTP_STATUS_UNEXPECTED';
  }

  String? _header(Map<String, String> headers, String name) {
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == name) return entry.value;
    }
    return null;
  }

  bool _isJsonContentType(String value) {
    final mediaType = value.split(';').first.trim().toLowerCase();
    return mediaType == 'application/json';
  }
}

/// The persisted Provider consent needed for one Cloud Reranker call.
/// A rerank request contains both the user's query and knowledge excerpts.
class AiCloudRerankerInvocationException implements Exception {
  const AiCloudRerankerInvocationException(this.code);

  final String code;

  @override
  String toString() => 'AiCloudRerankerInvocationException($code)';
}

typedef AiCloudRerankerConsentLoader =
    Future<AiCloudReasoningConsent?> Function(AiProviderConfig provider);

typedef AiCloudRerankerDispatch = Future<Object?> Function({
  required String selectedProviderId,
  required String selectedModelConfigId,
  required AiCloudReasoningConsent consent,
  required AiCloudRerankerRequest request,
});

/// Provider-bound consent and explicit task selection in front of the single
/// AiModelGateway boundary.
///
/// This service does not read credentials, perform HTTP, retry, change the
/// selected Provider/Model or fall back to another runtime. The Gateway owns
/// ai_access, the AI switch, credential access, selection revalidation and
/// adapter dispatch.
class AiCloudRerankerInvocationService {
  AiCloudRerankerInvocationService({
    required this._resolveRerankingModel,
    required this._loadConsent,
    required this._dispatch,
  });

  factory AiCloudRerankerInvocationService.fromDependencies({
    required AiTaskModelResolver taskModelResolver,
    required AiCloudReasoningConsentRepository consentRepository,
    required AiModelGateway gateway,
  }) {
    return AiCloudRerankerInvocationService(
      resolveRerankingModel: () =>
          taskModelResolver.resolve(AiTaskKind.reranking),
      loadConsent: consentRepository.loadForProvider,
      dispatch:
          ({
            required String selectedProviderId,
            required String selectedModelConfigId,
            required AiCloudReasoningConsent consent,
            required AiCloudRerankerRequest request,
          }) {
            return gateway.invoke(
              taskKind: AiTaskKind.reranking,
              request: request,
              expectedProviderId: selectedProviderId,
              expectedModelConfigId: selectedModelConfigId,
            );
          },
    );
  }

  final Future<AiResolvedTaskModel> Function() _resolveRerankingModel;
  final AiCloudRerankerConsentLoader _loadConsent;
  final AiCloudRerankerDispatch _dispatch;

  Future<AiCloudRerankerResponse> rerank({
    required AiCloudRerankerRequest request,
  }) async {
    final AiResolvedTaskModel resolved;
    try {
      resolved = await _resolveRerankingModel();
    } on AiTaskModelResolutionException catch (error) {
      throw AiCloudRerankerInvocationException(error.code);
    } on Object {
      throw const AiCloudRerankerInvocationException(
        'AI_CLOUD_RERANKER_TASK_SELECTION_UNAVAILABLE',
      );
    }

    if (resolved.requestedTaskKind != AiTaskKind.reranking) {
      throw const AiCloudRerankerInvocationException(
        'AI_CLOUD_RERANKER_TASK_KIND_MISMATCH',
      );
    }
    final model = resolved.modelConfig;
    if (model == null || model.taskKind != AiTaskKind.reranking) {
      throw const AiCloudRerankerInvocationException(
        'AI_CLOUD_RERANKER_MODEL_NOT_CONFIGURED',
      );
    }
    if (!model.enabled) {
      throw const AiCloudRerankerInvocationException(
        'AI_CLOUD_RERANKER_MODEL_DISABLED',
      );
    }
    if (model.runtimeKind != AiRuntimeKind.cloud) {
      // This is the explicit Cloud path, not an implicit routing policy.
      throw const AiCloudRerankerInvocationException(
        'AI_CLOUD_RERANKER_SELECTED_MODEL_NOT_CLOUD',
      );
    }

    final provider = resolved.provider;
    if (provider == null ||
        !provider.enabled ||
        model.providerId != provider.providerId) {
      throw const AiCloudRerankerInvocationException(
        'AI_CLOUD_RERANKER_PROVIDER_SELECTION_INVALID',
      );
    }
    if (provider.protocolAdapterId !=
            AiOrderedCandidateIdsRerankerAdapter.adapterIdentity ||
        model.apiProtocolId !=
            AiOrderedCandidateIdsRerankerAdapter.protocolIdentity ||
        model.outputProtocolId !=
            AiOrderedCandidateIdsRerankerAdapter.protocolIdentity) {
      throw const AiCloudRerankerInvocationException(
        'AI_CLOUD_RERANKER_PROTOCOL_UNSUPPORTED',
      );
    }

    final AiCloudReasoningConsent? consent;
    try {
      consent = await _loadConsent(provider);
    } on Object {
      throw const AiCloudRerankerInvocationException(
        'AI_CLOUD_RERANKER_CONSENT_UNAVAILABLE',
      );
    }
    if (consent == null) {
      throw const AiCloudRerankerInvocationException(
        'AI_CLOUD_RERANKER_CONSENT_REQUIRED',
      );
    }
    if (consent.providerId != provider.providerId ||
        consent.confirmedProviderId != provider.providerId) {
      throw const AiCloudRerankerInvocationException(
        'AI_CLOUD_RERANKER_PROVIDER_CONSENT_MISMATCH',
      );
    }
    // The request contains both user-entered query text and knowledge excerpts;
    // both scopes are required before any Provider dispatch is permitted.
    if (!consent.allowUserText) {
      throw const AiCloudRerankerInvocationException(
        'AI_CLOUD_RERANKER_USER_TEXT_SCOPE_NOT_AUTHORIZED',
      );
    }
    if (!consent.allowKnowledge) {
      throw const AiCloudRerankerInvocationException(
        'AI_CLOUD_RERANKER_KNOWLEDGE_SCOPE_NOT_AUTHORIZED',
      );
    }

    final Object? result;
    try {
      result = await _dispatch(
        selectedProviderId: provider.providerId,
        selectedModelConfigId: model.modelConfigId,
        consent: consent,
        request: request,
      );
    } on AiModelGatewayException {
      rethrow;
    } on Object {
      throw const AiCloudRerankerInvocationException(
        'AI_CLOUD_RERANKER_DISPATCH_FAILED',
      );
    }
    if (result is! AiCloudRerankerResponse) {
      throw const AiCloudRerankerInvocationException(
        'AI_CLOUD_RERANKER_GATEWAY_RESPONSE_INVALID',
      );
    }
    return result;
  }
}
