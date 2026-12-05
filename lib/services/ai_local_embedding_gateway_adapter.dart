import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../models/ai_local_model_asset.dart';
import '../models/ai_model_config.dart';
import 'ai_model_gateway.dart';
import 'ai_task_model_resolver.dart';

enum AiLocalEmbeddingPurpose { query, document }

class AiLocalEmbeddingInput {
  AiLocalEmbeddingInput({required this.text, this.title}) {
    if (text.trim().isEmpty || text != text.trim() || text.length > 24000) {
      throw ArgumentError('AI_LOCAL_EMBEDDING_INPUT_INVALID');
    }
    if (title != null &&
        (title!.trim().isEmpty ||
            title != title!.trim() ||
            title!.length > 240 ||
            title!.contains('\n') ||
            title!.contains('\r'))) {
      throw ArgumentError('AI_LOCAL_EMBEDDING_DOCUMENT_TITLE_INVALID');
    }
  }

  final String text;
  final String? title;

  String modelInput(AiLocalEmbeddingPurpose purpose) => switch (purpose) {
        AiLocalEmbeddingPurpose.query => 'task: search result | query: $text',
        AiLocalEmbeddingPurpose.document =>
          'title: ${title ?? 'none'} | text: $text',
      };

  Map<String, Object?> toNativeMap() => {
        'text': text,
        if (title != null) 'title': title,
      };
}

/// A typed request accepted only by the Local Embedding Gateway Adapter.
class AiLocalEmbeddingRequest {
  AiLocalEmbeddingRequest({
    required this.purpose,
    required List<AiLocalEmbeddingInput> inputs,
  }) : inputs = List<AiLocalEmbeddingInput>.unmodifiable(inputs) {
    if (this.inputs.isEmpty || this.inputs.length > 20) {
      throw ArgumentError('AI_LOCAL_EMBEDDING_BATCH_SIZE_INVALID');
    }
    if (purpose == AiLocalEmbeddingPurpose.query && this.inputs.length != 1) {
      throw ArgumentError('AI_LOCAL_EMBEDDING_QUERY_BATCH_MUST_BE_SINGLETON');
    }
  }

  final AiLocalEmbeddingPurpose purpose;
  final List<AiLocalEmbeddingInput> inputs;

  String get nativePurpose => switch (purpose) {
        AiLocalEmbeddingPurpose.query => 'query',
        AiLocalEmbeddingPurpose.document => 'document',
      };
}

/// Exact model-specific token counting. Character/byte estimates are not valid
/// substitutes. No production SentencePiece implementation is currently
/// registered, so Local Embedding calls fail closed until one is supplied.
abstract interface class AiLocalEmbeddingTokenCounter {
  String get tokenizerId;
  String get tokenizerRevision;

  Future<int> countTokens(String modelInput);
}

class AiLocalEmbeddingResponse {
  AiLocalEmbeddingResponse({
    required this.modelConfigId,
    required this.localAssetId,
    required this.modelFingerprint,
    required this.dimension,
    required this.normalization,
    required this.purpose,
    required List<List<double>> vectors,
  }) : vectors = List<List<double>>.unmodifiable(
          vectors.map((vector) => List<double>.unmodifiable(vector)),
        );

  final String modelConfigId;
  final String localAssetId;
  final String modelFingerprint;
  final int dimension;
  final String normalization;
  final AiLocalEmbeddingPurpose purpose;
  final List<List<double>> vectors;

  static AiLocalEmbeddingResponse fromNativeMap(
    Map<Object?, Object?> value, {
    required AiResolvedTaskModel resolved,
    required AiLocalEmbeddingRequest request,
  }) {
    final config = resolved.modelConfig;
    final asset = resolved.localAsset;
    if (config == null || asset == null) {
      throw const AiModelGatewayException('AI_LOCAL_EMBEDDING_MODEL_NOT_RESOLVED');
    }

    String stringField(String key) {
      final field = value[key];
      if (field is! String || field.trim().isEmpty) {
        throw const AiModelGatewayException('AI_LOCAL_EMBEDDING_RESPONSE_INVALID');
      }
      return field;
    }

    int intField(String key) {
      final field = value[key];
      if (field is! int || field <= 0) {
        throw const AiModelGatewayException('AI_LOCAL_EMBEDDING_RESPONSE_INVALID');
      }
      return field;
    }

    final responseConfigId = stringField('model_config_id');
    final responseAssetId = stringField('local_asset_id');
    final responseFingerprint = stringField('model_fingerprint').toLowerCase();
    final dimension = intField('dimension');
    final normalization = stringField('normalization');
    final responsePurpose = stringField('purpose');
    final rawVectors = value['vectors'];
    if (responseConfigId != config.modelConfigId ||
        responseAssetId != asset.localAssetId ||
        responseFingerprint != asset.sha256.toLowerCase() ||
        dimension != config.embeddingDimension ||
        normalization != config.embeddingNormalization ||
        responsePurpose != request.nativePurpose ||
        rawVectors is! List ||
        rawVectors.length != request.inputs.length) {
      throw const AiModelGatewayException('AI_LOCAL_EMBEDDING_RESPONSE_IDENTITY_MISMATCH');
    }

    final vectors = <List<double>>[];
    for (final rawVector in rawVectors) {
      if (rawVector is! List || rawVector.length != dimension) {
        throw const AiModelGatewayException('AI_LOCAL_EMBEDDING_VECTOR_DIMENSION_MISMATCH');
      }
      final vector = <double>[];
      for (final rawValue in rawVector) {
        if (rawValue is! num || !rawValue.toDouble().isFinite) {
          throw const AiModelGatewayException('AI_LOCAL_EMBEDDING_VECTOR_NON_FINITE');
        }
        vector.add(rawValue.toDouble());
      }
      if (normalization == 'l2') {
        final norm = math.sqrt(vector.fold<double>(
          0,
          (sum, value) => sum + value * value,
        ));
        if (!norm.isFinite || (norm - 1).abs() > 1e-3) {
          throw const AiModelGatewayException('AI_LOCAL_EMBEDDING_VECTOR_NORMALIZATION_MISMATCH');
        }
      } else if (normalization != 'none') {
        throw const AiModelGatewayException('AI_LOCAL_EMBEDDING_NORMALIZATION_UNSUPPORTED');
      }
      vectors.add(vector);
    }

    return AiLocalEmbeddingResponse(
      modelConfigId: responseConfigId,
      localAssetId: responseAssetId,
      modelFingerprint: responseFingerprint,
      dimension: dimension,
      normalization: normalization,
      purpose: request.purpose,
      vectors: vectors,
    );
  }
}

/// Local Native adapter for the single AiModelGateway dispatch boundary.
///
/// It does not read credentials, access SQLite, or create a second Gateway.
/// The Native MethodChannel independently checks AiModelAccessGate and executes
/// on the same serialized queue used by the existing E4B runtime.
class AiLocalEmbeddingGatewayAdapter implements AiModelTaskAdapter {
  AiLocalEmbeddingGatewayAdapter({
    MethodChannel? channel,
    AiLocalEmbeddingTokenCounter? tokenCounter,
  })  : _channel = channel ?? const MethodChannel('com.nihaisha.app/local_ai'),
        _tokenCounter = tokenCounter;

  static const String adapterIdentity = 'litertlm_embedding_v1';
  static const String protocolIdentity = 'litertlm';
  final MethodChannel _channel;
  final AiLocalEmbeddingTokenCounter? _tokenCounter;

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
    if (credential != null) {
      throw const AiModelGatewayException('AI_LOCAL_EMBEDDING_CREDENTIAL_NOT_ALLOWED');
    }
    if (request is! AiLocalEmbeddingRequest ||
        model.requestedTaskKind != AiTaskKind.embedding) {
      throw const AiModelGatewayException('AI_LOCAL_EMBEDDING_REQUEST_INVALID');
    }

    final config = model.modelConfig;
    final AiLocalModelAsset? asset = model.localAsset;
    if (config == null ||
        asset == null ||
        config.runtimeKind != AiRuntimeKind.local ||
        config.taskKind != AiTaskKind.embedding ||
        asset.taskKind != AiTaskKind.embedding ||
        asset.runtimeAdapterId != adapterIdentity ||
        asset.modelFormat != protocolIdentity ||
        config.localAssetId != asset.localAssetId ||
        config.modelIdentifier != asset.modelIdentifier ||
        config.modelRevision != asset.modelRevision ||
        config.modelFingerprint?.toLowerCase() != asset.sha256.toLowerCase() ||
        config.tokenizerId != asset.tokenizerId ||
        config.tokenizerRevision != asset.tokenizerRevision ||
        config.maxInputTokens != asset.maxInputTokens ||
        config.embeddingDimension != asset.embeddingDimension ||
        config.embeddingNormalization != asset.embeddingNormalization ||
        config.maxBatchItems != asset.maxBatchItems) {
      throw const AiModelGatewayException('AI_LOCAL_EMBEDDING_ASSET_CONFIG_MISMATCH');
    }
    if (request.inputs.length > (config.maxBatchItems ?? 0)) {
      throw const AiModelGatewayException('AI_LOCAL_EMBEDDING_BATCH_SIZE_INVALID');
    }

    final tokenCounter = _tokenCounter;
    if (tokenCounter == null) {
      throw const AiModelGatewayException('TOKEN_BUDGET_UNKNOWN');
    }
    if (config.tokenizerId != tokenCounter.tokenizerId ||
        config.tokenizerRevision != tokenCounter.tokenizerRevision ||
        asset.tokenizerId != tokenCounter.tokenizerId ||
        asset.tokenizerRevision != tokenCounter.tokenizerRevision) {
      throw const AiModelGatewayException(
        'AI_LOCAL_EMBEDDING_TOKENIZER_IDENTITY_MISMATCH',
      );
    }
    final tokenCounts = <int>[];
    for (final input in request.inputs) {
      final int count;
      try {
        count = await tokenCounter.countTokens(input.modelInput(request.purpose));
      } on Object {
        throw const AiModelGatewayException('TOKEN_BUDGET_UNKNOWN');
      }
      if (count <= 0) {
        throw const AiModelGatewayException('TOKEN_BUDGET_UNKNOWN');
      }
      if (count > (config.maxInputTokens ?? 0)) {
        throw const AiModelGatewayException('AI_LOCAL_EMBEDDING_INPUT_LIMIT_EXCEEDED');
      }
      tokenCounts.add(count);
    }

    final identity = <String, Object?>{
      'model_config_id': config.modelConfigId,
      'local_asset_id': asset.localAssetId,
      'model_identifier': config.modelIdentifier,
      'model_revision': config.modelRevision!,
      'model_fingerprint': config.modelFingerprint!,
      'private_relative_path': asset.privateRelativePath,
      'byte_length': asset.byteLength,
      'dimension': config.embeddingDimension!,
      'normalization': config.embeddingNormalization!,
      'max_input_tokens': config.maxInputTokens!,
      'max_batch_items': config.maxBatchItems!,
    };
    late final AiLocalEmbeddingResponse parsed;
    try {
      final load = await _channel.invokeMapMethod<Object?, Object?>(
        'loadEmbeddingModel',
        identity,
      );
      if (load?['loaded'] != true ||
          load?['model_config_id'] != config.modelConfigId ||
          load?['local_asset_id'] != asset.localAssetId ||
          load?['model_fingerprint'] != asset.sha256.toLowerCase()) {
        throw const AiModelGatewayException('AI_LOCAL_EMBEDDING_RUNTIME_NOT_READY');
      }

      final response = await _channel.invokeMapMethod<Object?, Object?>(
        'embedLocalBatch',
        {
          'model_config_id': config.modelConfigId,
          'local_asset_id': asset.localAssetId,
          'model_fingerprint': asset.sha256.toLowerCase(),
          'purpose': request.nativePurpose,
          'inputs': request.inputs.map((input) => input.toNativeMap()).toList(),
          'token_counts': tokenCounts,
        },
      );
      if (response == null) {
        throw const AiModelGatewayException('AI_LOCAL_EMBEDDING_EMPTY_RESPONSE');
      }
      parsed = AiLocalEmbeddingResponse.fromNativeMap(
        response,
        resolved: model,
        request: request,
      );
    } on Object {
      try {
        await _channel.invokeMethod<void>('releaseEmbeddingModel');
      } on Object {
        throw const AiModelGatewayException(
          'AI_LOCAL_EMBEDDING_RUNTIME_RELEASE_FAILED',
        );
      }
      rethrow;
    }

    // No Find N2 memory measurements exist yet. Treat each Gateway invocation
    // as a runtime lease and release it before returning to the caller.
    try {
      await _channel.invokeMethod<void>('releaseEmbeddingModel');
    } on Object {
      throw const AiModelGatewayException(
        'AI_LOCAL_EMBEDDING_RUNTIME_RELEASE_FAILED',
      );
    }
    return parsed;
  }
}
