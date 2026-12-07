import 'dart:convert';
import 'dart:math' as math;

import '../models/ai_model_config.dart';
import '../models/ai_cloud_reasoning_consent.dart';
import '../data/ai_cloud_reasoning_consent_repository.dart';
import '../models/ai_provider_config.dart';
import '../services/ai_model_gateway.dart';
import '../services/ai_http_transport.dart';
import '../services/ai_task_model_resolver.dart';

/// App-owned input contract for one explicitly selected Cloud Embedding model.
///
/// Token counts must come from a tokenizer or another documented exact source;
/// this adapter never estimates tokens from characters.
enum AiCloudEmbeddingDataScope { userText, knowledge }

class AiCloudEmbeddingRequest {
  AiCloudEmbeddingRequest({
    required List<String> inputs,
    required List<int> tokenCounts,
    this.expectedModelIdentity,
    this.dataScope = AiCloudEmbeddingDataScope.userText,
  })  : inputs = List<String>.unmodifiable(inputs),
        tokenCounts = List<int>.unmodifiable(tokenCounts) {
    if (this.inputs.isEmpty ||
        this.inputs.length != this.tokenCounts.length ||
        this.inputs.any((value) => value.trim().isEmpty) ||
        this.tokenCounts.any((value) => value <= 0)) {
      throw ArgumentError('AI_CLOUD_EMBEDDING_REQUEST_INVALID');
    }
  }

  final List<String> inputs;
  final List<int> tokenCounts;

  /// Optional immutable model-space pin for multi-batch index construction.
  /// It is checked both before consent and again by the Gateway-dispatched
  /// adapter, so a changed task selection cannot receive the batch.
  final AiCloudEmbeddingModelIdentity? expectedModelIdentity;
  final AiCloudEmbeddingDataScope dataScope;

  AiCloudEmbeddingRequest withDataScope(AiCloudEmbeddingDataScope scope) =>
      AiCloudEmbeddingRequest(
        inputs: inputs,
        tokenCounts: tokenCounts,
        expectedModelIdentity: expectedModelIdentity,
        dataScope: scope,
      );
}

/// Exact selected Cloud Embedding model-space identity. No value is inferred
/// from a Provider label, display name or model identifier.
class AiCloudEmbeddingModelIdentity {
  const AiCloudEmbeddingModelIdentity({
    required this.providerId,
    required this.providerBaseUrl,
    required this.providerProtocolAdapterId,
    required this.modelConfigId,
    required this.apiProtocolId,
    required this.modelIdentifier,
    required this.modelFingerprint,
    required this.dimension,
    required this.normalization,
    required this.tokenizerId,
    required this.tokenizerRevision,
    required this.maxInputTokens,
    required this.maxBatchItems,
  });

  final String providerId;
  final String providerBaseUrl;
  final String providerProtocolAdapterId;
  final String modelConfigId;
  final String apiProtocolId;
  final String modelIdentifier;
  final String modelFingerprint;
  final int dimension;
  final String normalization;
  final String tokenizerId;
  final String tokenizerRevision;
  final int maxInputTokens;
  final int maxBatchItems;

  factory AiCloudEmbeddingModelIdentity.fromResolved(
    AiResolvedTaskModel resolved,
  ) {
    final model = resolved.modelConfig;
    final provider = resolved.provider;
    final providerBaseUrl = provider?.baseUrl;
    final providerProtocolAdapterId = provider?.protocolAdapterId;
    final apiProtocolId = model?.apiProtocolId;
    final fingerprint = model?.modelFingerprint;
    final tokenizerId = model?.tokenizerId;
    final tokenizerRevision = model?.tokenizerRevision;
    final dimension = model?.embeddingDimension;
    final normalization = model?.embeddingNormalization;
    final maxInputTokens = model?.maxInputTokens;
    final maxBatchItems = model?.maxBatchItems;
    if (resolved.requestedTaskKind != AiTaskKind.embedding ||
        model == null ||
        model.taskKind != AiTaskKind.embedding ||
        model.runtimeKind != AiRuntimeKind.cloud ||
        !model.enabled ||
        provider == null ||
        !provider.enabled ||
        model.providerId != provider.providerId ||
        provider.providerId.trim().isEmpty ||
        providerBaseUrl == null ||
        providerBaseUrl.trim().isEmpty ||
        providerProtocolAdapterId != AiOpenAiEmbeddingAdapter.adapterIdentity ||
        apiProtocolId != AiOpenAiEmbeddingAdapter.protocolIdentity ||
        model.modelConfigId.trim().isEmpty ||
        model.modelIdentifier.trim().isEmpty ||
        fingerprint == null ||
        fingerprint.trim().isEmpty ||
        fingerprint.trim().toLowerCase() == 'unknown' ||
        tokenizerId == null ||
        tokenizerId.trim().isEmpty ||
        tokenizerId.trim().toLowerCase() == 'unknown' ||
        tokenizerRevision == null ||
        tokenizerRevision.trim().isEmpty ||
        tokenizerRevision.trim().toLowerCase() == 'unknown' ||
        dimension == null ||
        dimension <= 0 ||
        (normalization != 'none' && normalization != 'l2') ||
        maxInputTokens == null ||
        maxInputTokens <= 0 ||
        maxBatchItems == null ||
        maxBatchItems <= 0) {
      throw const AiCloudEmbeddingException(
        'AI_CLOUD_EMBEDDING_MODEL_IDENTITY_UNKNOWN',
      );
    }
    return AiCloudEmbeddingModelIdentity(
      providerId: provider.providerId,
      providerBaseUrl: providerBaseUrl,
      providerProtocolAdapterId: providerProtocolAdapterId!,
      modelConfigId: model.modelConfigId,
      apiProtocolId: apiProtocolId!,
      modelIdentifier: model.modelIdentifier,
      modelFingerprint: fingerprint,
      dimension: dimension,
      normalization: normalization!,
      tokenizerId: tokenizerId,
      tokenizerRevision: tokenizerRevision,
      maxInputTokens: maxInputTokens,
      maxBatchItems: maxBatchItems,
    );
  }

  bool matches(AiResolvedTaskModel resolved) {
    final model = resolved.modelConfig;
    final provider = resolved.provider;
    return resolved.requestedTaskKind == AiTaskKind.embedding &&
        model != null &&
        model.taskKind == AiTaskKind.embedding &&
        model.runtimeKind == AiRuntimeKind.cloud &&
        model.enabled &&
        provider != null &&
        provider.enabled &&
        provider.providerId == providerId &&
        provider.baseUrl == providerBaseUrl &&
        provider.protocolAdapterId == providerProtocolAdapterId &&
        model.providerId == providerId &&
        model.modelConfigId == modelConfigId &&
        model.apiProtocolId == apiProtocolId &&
        model.modelIdentifier == modelIdentifier &&
        model.modelFingerprint == modelFingerprint &&
        model.embeddingDimension == dimension &&
        model.embeddingNormalization == normalization &&
        model.tokenizerId == tokenizerId &&
        model.tokenizerRevision == tokenizerRevision &&
        model.maxInputTokens == maxInputTokens &&
        model.maxBatchItems == maxBatchItems;
  }
}

/// Provider-reported token usage. Missing or malformed usage stays UNKNOWN.
class AiCloudEmbeddingUsage {
  const AiCloudEmbeddingUsage({this.promptTokens, this.totalTokens});

  final int? promptTokens;
  final int? totalTokens;
}

/// Immutable vectors in the exact input order.
class AiCloudEmbeddingResponse {
  AiCloudEmbeddingResponse({
    required List<List<double>> embeddings,
    required this.dimension,
    required this.normalization,
    required this.reportedModel,
    required this.usage,
  }) : embeddings = List<List<double>>.unmodifiable(
          embeddings.map((vector) => List<double>.unmodifiable(vector)),
        );

  final List<List<double>> embeddings;
  final int dimension;
  final String normalization;
  final String? reportedModel;
  final AiCloudEmbeddingUsage? usage;
}

class AiCloudEmbeddingException implements Exception {
  const AiCloudEmbeddingException(this.code);

  final String code;

  @override
  String toString() => 'AiCloudEmbeddingException($code)';
}

/// OpenAI-compatible Embeddings protocol adapter. Provider identity and host
/// remain user-defined; this class identifies only the wire protocol.
class AiOpenAiEmbeddingAdapter implements AiModelTaskAdapter {
  AiOpenAiEmbeddingAdapter({
    required this.transport,
    required Future<AiCloudReasoningConsent?> Function(AiProviderConfig provider)
        loadConsent,
  }) : _loadConsent = loadConsent;

  static const String adapterIdentity = 'openai-embeddings';
  static const String protocolIdentity = 'openai-embeddings-v1';
  static const String _endpointSuffix = '/embeddings';

  final AiHttpTransport transport;
  final Future<AiCloudReasoningConsent?> Function(AiProviderConfig provider)
      _loadConsent;

  @override
  String get adapterId => adapterIdentity;

  @override
  String get protocolId => protocolIdentity;

  @override
  Set<AiTaskKind> get supportedTasks => const {AiTaskKind.embedding};

  @override
  Future<Object?> invoke({
    required AiResolvedTaskModel model,
    required Object request,
    String? credential,
  }) async {
    final config = model.modelConfig;
    final provider = model.provider;
    if (model.requestedTaskKind != AiTaskKind.embedding ||
        config == null ||
        config.taskKind != AiTaskKind.embedding ||
        config.runtimeKind != AiRuntimeKind.cloud ||
        !config.enabled ||
        provider == null ||
        !provider.enabled ||
        config.providerId != provider.providerId ||
        provider.protocolAdapterId != adapterId ||
        config.apiProtocolId != protocolId ||
        credential == null ||
        credential.trim().isEmpty ||
        request is! AiCloudEmbeddingRequest) {
      throw const AiCloudEmbeddingException(
        'AI_CLOUD_EMBEDDING_MODEL_CONTRACT_MISMATCH',
      );
    }

    final expectedModelIdentity = request.expectedModelIdentity;
    if (expectedModelIdentity != null &&
        !expectedModelIdentity.matches(model)) {
      throw const AiCloudEmbeddingException(
        'AI_CLOUD_EMBEDDING_MODEL_SELECTION_CHANGED',
      );
    }

    final dimension = config.embeddingDimension;
    final maxInputTokens = config.maxInputTokens;
    final maxBatchItems = config.maxBatchItems;
    final normalization = config.embeddingNormalization;
    if (dimension == null ||
        dimension <= 0 ||
        maxInputTokens == null ||
        maxInputTokens <= 0 ||
        maxBatchItems == null ||
        maxBatchItems <= 0 ||
        (normalization != 'none' && normalization != 'l2')) {
      throw const AiCloudEmbeddingException(
        'AI_CLOUD_EMBEDDING_MODEL_LIMITS_INVALID',
      );
    }
    if (request.inputs.length > maxBatchItems) {
      throw const AiCloudEmbeddingException(
        'AI_CLOUD_EMBEDDING_BATCH_LIMIT_EXCEEDED',
      );
    }
    if (request.tokenCounts.any((count) => count > maxInputTokens)) {
      throw const AiCloudEmbeddingException(
        'AI_CLOUD_EMBEDDING_INPUT_LIMIT_EXCEEDED',
      );
    }

    // Consent is checked again at the final HTTP boundary. Gateway credential
    // access and model re-resolution are asynchronous, so the user's scope may
    // have been revoked after the Invocation Service's initial check.
    await _requireCurrentConsent(provider, request.dataScope);

    final uri = _endpoint(provider);
    final body = <String, Object?>{
      'model': config.modelIdentifier,
      'input': request.inputs,
      'encoding_format': 'float',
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
      throw AiCloudEmbeddingException(error.code);
    } on Object {
      throw const AiCloudEmbeddingException(
        'AI_CLOUD_EMBEDDING_TRANSPORT_FAILED',
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AiCloudEmbeddingException(_httpFailureCode(response.statusCode));
    }
    final contentType = _header(response.headers, 'content-type');
    if (contentType == null || !_isJsonContentType(contentType)) {
      throw const AiCloudEmbeddingException(
        'AI_CLOUD_EMBEDDING_CONTENT_TYPE_UNSUPPORTED',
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
      throw const AiCloudEmbeddingException(
        'AI_CLOUD_EMBEDDING_RESPONSE_JSON_INVALID',
      );
    }

    final rawData = payload['data'];
    if (rawData is! List || rawData.length != request.inputs.length) {
      throw const AiCloudEmbeddingException(
        'AI_CLOUD_EMBEDDING_RESPONSE_COUNT_MISMATCH',
      );
    }

    final ordered = List<List<double>?>.filled(request.inputs.length, null);
    for (final item in rawData) {
      if (item is! Map ||
          item['index'] is! int ||
          item['embedding'] is! List) {
        throw const AiCloudEmbeddingException(
          'AI_CLOUD_EMBEDDING_RESPONSE_ITEM_INVALID',
        );
      }
      final index = item['index'] as int;
      if (index < 0 || index >= ordered.length || ordered[index] != null) {
        throw const AiCloudEmbeddingException(
          'AI_CLOUD_EMBEDDING_RESPONSE_INDEX_INVALID',
        );
      }
      final rawVector = item['embedding'] as List;
      if (rawVector.length != dimension) {
        throw const AiCloudEmbeddingException(
          'AI_CLOUD_EMBEDDING_DIMENSION_MISMATCH',
        );
      }
      final vector = <double>[];
      for (final value in rawVector) {
        if (value is! num || !value.toDouble().isFinite) {
          throw const AiCloudEmbeddingException(
            'AI_CLOUD_EMBEDDING_VECTOR_VALUE_INVALID',
          );
        }
        vector.add(value.toDouble());
      }
      ordered[index] = normalization == 'l2' ? _l2Normalize(vector) : vector;
    }

    if (ordered.any((vector) => vector == null)) {
      throw const AiCloudEmbeddingException(
        'AI_CLOUD_EMBEDDING_RESPONSE_INDEX_MISSING',
      );
    }
    final reportedModel = payload['model'];
    if (reportedModel != null &&
        (reportedModel is! String || reportedModel.trim().isEmpty)) {
      throw const AiCloudEmbeddingException(
        'AI_CLOUD_EMBEDDING_RESPONSE_MODEL_INVALID',
      );
    }
    // A Provider may route an alias to a different embedding model. Never
    // accept a response that explicitly identifies a different model space
    // from the one pinned in the selected ModelConfig. An omitted model stays
    // UNKNOWN and is not evidence of provider-side model identity.
    if (reportedModel != null && reportedModel != config.modelIdentifier) {
      throw const AiCloudEmbeddingException(
        'AI_CLOUD_EMBEDDING_RESPONSE_MODEL_MISMATCH',
      );
    }

    return AiCloudEmbeddingResponse(
      embeddings: ordered.cast<List<double>>(),
      dimension: dimension,
      normalization: normalization!,
      reportedModel: reportedModel as String?,
      usage: _parseUsage(payload['usage']),
    );
  }

  List<double> _l2Normalize(List<double> vector) {
    // Scale before squaring so finite provider values near the IEEE-754
    // extremes do not overflow or underflow the squared norm.
    final scale = vector.fold<double>(0, (largest, value) {
      final absolute = value.abs();
      return absolute > largest ? absolute : largest;
    });
    if (!scale.isFinite || scale == 0) {
      throw const AiCloudEmbeddingException(
        'AI_CLOUD_EMBEDDING_VECTOR_NORM_INVALID',
      );
    }
    final scaled = vector.map((value) => value / scale).toList(growable: false);
    final scaledNorm = math.sqrt(
      scaled.fold<double>(0, (sum, value) => sum + value * value),
    );
    if (!scaledNorm.isFinite || scaledNorm == 0) {
      throw const AiCloudEmbeddingException(
        'AI_CLOUD_EMBEDDING_VECTOR_NORM_INVALID',
      );
    }
    return scaled.map((value) => value / scaledNorm).toList(growable: false);
  }

  AiCloudEmbeddingUsage? _parseUsage(Object? raw) {
    if (raw is! Map) return null;
    int? nonNegativeInt(String key) {
      final value = raw[key];
      return value is int && value >= 0 ? value : null;
    }

    final prompt = nonNegativeInt('prompt_tokens');
    final total = nonNegativeInt('total_tokens');
    // Embeddings have prompt tokens only: total_tokens must equal
    // prompt_tokens. A larger total is inconsistent with this protocol and
    // remains UNKNOWN rather than being accepted as valid usage.
    if (prompt == null || total == null || total != prompt) return null;
    return AiCloudEmbeddingUsage(
      promptTokens: prompt,
      totalTokens: total,
    );
  }

  Future<void> _requireCurrentConsent(
    AiProviderConfig provider,
    AiCloudEmbeddingDataScope dataScope,
  ) async {
    final AiCloudReasoningConsent? consent;
    try {
      consent = await _loadConsent(provider);
    } on Object {
      throw const AiCloudEmbeddingException(
        'AI_CLOUD_EMBEDDING_CONSENT_STATUS_UNKNOWN',
      );
    }
    if (consent == null) {
      throw const AiCloudEmbeddingException(
        'AI_CLOUD_EMBEDDING_CONSENT_REQUIRED',
      );
    }
    if (consent.providerId != provider.providerId ||
        consent.confirmedProviderId != provider.providerId) {
      throw const AiCloudEmbeddingException(
        'AI_CLOUD_EMBEDDING_PROVIDER_CONSENT_MISMATCH',
      );
    }
    if (dataScope == AiCloudEmbeddingDataScope.userText &&
        !consent.allowUserText) {
      throw const AiCloudEmbeddingException(
        'AI_CLOUD_EMBEDDING_USER_TEXT_SCOPE_NOT_AUTHORIZED',
      );
    }
    if (dataScope == AiCloudEmbeddingDataScope.knowledge &&
        !consent.allowKnowledge) {
      throw const AiCloudEmbeddingException(
        'AI_CLOUD_EMBEDDING_KNOWLEDGE_SCOPE_NOT_AUTHORIZED',
      );
    }
  }

  Uri _endpoint(AiProviderConfig provider) {
    final base = Uri.tryParse(provider.baseUrl);
    if (base == null ||
        base.scheme.toLowerCase() != 'https' ||
        base.host.isEmpty ||
        base.userInfo.isNotEmpty ||
        base.hasQuery ||
        base.hasFragment) {
      throw const AiCloudEmbeddingException(
        'AI_CLOUD_EMBEDDING_BASE_URL_INVALID',
      );
    }
    final basePath = base.path.replaceFirst(RegExp(r'/+$'), '');
    return base.replace(path: '$basePath$_endpointSuffix');
  }

  String _httpFailureCode(int statusCode) {
    if (statusCode == 401) return 'AI_CLOUD_EMBEDDING_AUTH_REJECTED';
    if (statusCode == 403) return 'AI_CLOUD_EMBEDDING_ACCESS_FORBIDDEN';
    if (statusCode == 429) return 'AI_CLOUD_EMBEDDING_RATE_LIMITED';
    if (statusCode >= 500) return 'AI_CLOUD_EMBEDDING_SERVER_ERROR';
    return 'AI_CLOUD_EMBEDDING_HTTP_REJECTED';
  }

  bool _isJsonContentType(String value) {
    // Match the media type token exactly; startsWith('application/json')
    // would also accept unrelated types such as application/jsonp.
    final mediaType = value.split(';').first.trim().toLowerCase();
    return mediaType == 'application/json';
  }

  String? _header(Map<String, String> headers, String name) {
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == name.toLowerCase()) return entry.value;
    }
    return null;
  }
}

/// The data category of one explicit Cloud Embedding batch.
/// Query text and indexed knowledge are authorized independently.
class AiCloudEmbeddingInvocationException implements Exception {
  const AiCloudEmbeddingInvocationException(this.code);

  final String code;

  @override
  String toString() => 'AiCloudEmbeddingInvocationException($code)';
}

typedef AiCloudEmbeddingConsentLoader = Future<AiCloudReasoningConsent?>
    Function(AiProviderConfig provider);

typedef AiCloudEmbeddingDispatch = Future<Object?> Function({
  required String selectedProviderId,
  required String selectedModelConfigId,
  required AiCloudReasoningConsent consent,
  required AiCloudEmbeddingRequest request,
});

/// Provider-bound consent and task selection in front of the single
/// AiModelGateway boundary.
///
/// This service does not read credentials, perform HTTP, retry, change
/// Provider/Model selection or fall back to another runtime. [fromDependencies]
/// routes through the current Gateway, which re-resolves the exact task and
/// owns ai_access, entitlement, AI switch, Credential Vault and Adapter checks.
class AiCloudEmbeddingInvocationService {
  AiCloudEmbeddingInvocationService({
    required Future<AiResolvedTaskModel> Function() resolveEmbeddingModel,
    required AiCloudEmbeddingConsentLoader loadConsent,
    required AiCloudEmbeddingDispatch dispatch,
  })  : _resolveEmbeddingModel = resolveEmbeddingModel,
        _loadConsent = loadConsent,
        _dispatch = dispatch;

  factory AiCloudEmbeddingInvocationService.fromDependencies({
    required AiTaskModelResolver taskModelResolver,
    required AiCloudReasoningConsentRepository consentRepository,
    required AiModelGateway gateway,
  }) {
    return AiCloudEmbeddingInvocationService(
      resolveEmbeddingModel: () =>
          taskModelResolver.resolve(AiTaskKind.embedding),
      loadConsent: consentRepository.loadForProvider,
      dispatch: ({
        required String selectedProviderId,
        required String selectedModelConfigId,
        required AiCloudReasoningConsent consent,
        required AiCloudEmbeddingRequest request,
      }) {
        return gateway.invoke(
          taskKind: AiTaskKind.embedding,
          request: request,
          expectedProviderId: selectedProviderId,
          expectedModelConfigId: selectedModelConfigId,
        );
      },
    );
  }

  final Future<AiResolvedTaskModel> Function() _resolveEmbeddingModel;
  final AiCloudEmbeddingConsentLoader _loadConsent;
  final AiCloudEmbeddingDispatch _dispatch;

  Future<AiCloudEmbeddingResponse> embed({
    required AiCloudEmbeddingRequest request,
    required AiCloudEmbeddingDataScope dataScope,
  }) async {
    final AiResolvedTaskModel resolved;
    try {
      resolved = await _resolveEmbeddingModel();
    } on AiTaskModelResolutionException catch (error) {
      throw AiCloudEmbeddingInvocationException(error.code);
    } on Object {
      throw const AiCloudEmbeddingInvocationException(
        'AI_CLOUD_EMBEDDING_TASK_SELECTION_UNAVAILABLE',
      );
    }

    if (resolved.requestedTaskKind != AiTaskKind.embedding) {
      throw const AiCloudEmbeddingInvocationException(
        'AI_CLOUD_EMBEDDING_TASK_KIND_MISMATCH',
      );
    }
    final model = resolved.modelConfig;
    if (model == null || model.taskKind != AiTaskKind.embedding) {
      throw const AiCloudEmbeddingInvocationException(
        'AI_CLOUD_EMBEDDING_MODEL_NOT_CONFIGURED',
      );
    }
    if (!model.enabled) {
      throw const AiCloudEmbeddingInvocationException(
        'AI_CLOUD_EMBEDDING_MODEL_DISABLED',
      );
    }
    if (model.runtimeKind != AiRuntimeKind.cloud) {
      // This is an explicit Cloud entry point, not an auto-routing policy.
      throw const AiCloudEmbeddingInvocationException(
        'AI_CLOUD_EMBEDDING_SELECTED_MODEL_NOT_CLOUD',
      );
    }

    final provider = resolved.provider;
    if (provider == null ||
        !provider.enabled ||
        model.providerId != provider.providerId) {
      throw const AiCloudEmbeddingInvocationException(
        'AI_CLOUD_EMBEDDING_PROVIDER_SELECTION_INVALID',
      );
    }
    if (provider.protocolAdapterId !=
            AiOpenAiEmbeddingAdapter.adapterIdentity ||
        model.apiProtocolId != AiOpenAiEmbeddingAdapter.protocolIdentity) {
      throw const AiCloudEmbeddingInvocationException(
        'AI_CLOUD_EMBEDDING_PROTOCOL_UNSUPPORTED',
      );
    }
    final expectedModelIdentity = request.expectedModelIdentity;
    if (expectedModelIdentity != null &&
        !expectedModelIdentity.matches(resolved)) {
      throw const AiCloudEmbeddingInvocationException(
        'AI_CLOUD_EMBEDDING_MODEL_SELECTION_CHANGED',
      );
    }

    final AiCloudReasoningConsent? consent;
    try {
      consent = await _loadConsent(provider);
    } on Object {
      throw const AiCloudEmbeddingInvocationException(
        'AI_CLOUD_EMBEDDING_CONSENT_UNAVAILABLE',
      );
    }
    if (consent == null) {
      throw const AiCloudEmbeddingInvocationException(
        'AI_CLOUD_EMBEDDING_CONSENT_REQUIRED',
      );
    }
    if (consent.providerId != provider.providerId ||
        consent.confirmedProviderId != provider.providerId) {
      throw const AiCloudEmbeddingInvocationException(
        'AI_CLOUD_EMBEDDING_PROVIDER_CONSENT_MISMATCH',
      );
    }
    if (dataScope == AiCloudEmbeddingDataScope.userText &&
        !consent.allowUserText) {
      throw const AiCloudEmbeddingInvocationException(
        'AI_CLOUD_EMBEDDING_USER_TEXT_SCOPE_NOT_AUTHORIZED',
      );
    }
    if (dataScope == AiCloudEmbeddingDataScope.knowledge &&
        !consent.allowKnowledge) {
      throw const AiCloudEmbeddingInvocationException(
        'AI_CLOUD_EMBEDDING_KNOWLEDGE_SCOPE_NOT_AUTHORIZED',
      );
    }

    final Object? result;
    try {
      result = await _dispatch(
        selectedProviderId: provider.providerId,
        selectedModelConfigId: model.modelConfigId,
        consent: consent,
        request: request.withDataScope(dataScope),
      );
    } on AiModelGatewayException {
      rethrow;
    } on Object {
      throw const AiCloudEmbeddingInvocationException(
        'AI_CLOUD_EMBEDDING_DISPATCH_FAILED',
      );
    }
    if (result is! AiCloudEmbeddingResponse) {
      throw const AiCloudEmbeddingInvocationException(
        'AI_CLOUD_EMBEDDING_GATEWAY_RESPONSE_INVALID',
      );
    }
    return result;
  }
}

