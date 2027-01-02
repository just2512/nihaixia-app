import 'dart:isolate';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:dart_sentencepiece_tokenizer/dart_sentencepiece_tokenizer.dart';
import 'package:flutter/services.dart' show PlatformException;

import '../models/ai_local_model_asset.dart';
import '../models/ai_model_config.dart';
import 'ai_model_gateway.dart';
import 'ai_task_model_resolver.dart';
import 'local_ai_service.dart';

enum AiLocalEmbeddingPurpose { query, document }

class AiLocalEmbeddingInput {
  AiLocalEmbeddingInput({required String text, this.title})
    : text = text.trim() {
    if (this.text.isEmpty || this.text.length > 24000) {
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

/// Exact SentencePiece counter for the one imported EmbeddingGemma 2
/// Text 270M bundle. It reads only the bundle's pinned tokenizer section
/// through Native; model files and tokenizer bytes are never added to the APK.
class AiLocalEmbeddingGemmaSentencePieceTokenCounter
    implements AiLocalEmbeddingTokenCounter {
  AiLocalEmbeddingGemmaSentencePieceTokenCounter({
    required LocalAiService localAiService,
  }) : _localAiService = localAiService;

  static const String _tokenizerId = 'embeddinggemma_sentencepiece';
  static const String _tokenizerRevision =
      '8c9f652b5233a80313d5c848f3656e492cf0397f';
  static const int _tokenizerByteLength = 4689013;
  static const int _vocabularySize = 262144;
  static const String _tokenizerSha256 =
      'e594c8a90eb08d8bda498ff4747977dc827ae0c3c56b5c0d41a605a22d02ef03';

  final LocalAiService _localAiService;
  Future<SentencePieceTokenizer>? _tokenizerFuture;

  @override
  String get tokenizerId => _tokenizerId;

  @override
  String get tokenizerRevision => _tokenizerRevision;

  @override
  Future<int> countTokens(String modelInput) async {
    if (modelInput.isEmpty || modelInput.length > 25000) {
      throw const AiModelGatewayException('TOKEN_BUDGET_UNKNOWN');
    }
    try {
      final tokenizer = await _getTokenizer();
      final count = tokenizer
          .encode(modelInput, addSpecialTokens: true)
          .ids
          .length;
      if (count <= 0) {
        throw const AiModelGatewayException('TOKEN_BUDGET_UNKNOWN');
      }
      return count;
    } on AiModelGatewayException {
      rethrow;
    } on Object {
      throw const AiModelGatewayException('TOKEN_BUDGET_UNKNOWN');
    }
  }

  Future<SentencePieceTokenizer> _getTokenizer() {
    final cached = _tokenizerFuture;
    if (cached != null) return cached;

    final pending = _loadTokenizer();
    _tokenizerFuture = pending;
    return pending.catchError((Object error, StackTrace stackTrace) {
      if (identical(_tokenizerFuture, pending)) {
        _tokenizerFuture = null;
      }
      Error.throwWithStackTrace(error, stackTrace);
    });
  }

  Future<SentencePieceTokenizer> _loadTokenizer() async {
    final bytes = await _localAiService.readEmbeddingTokenizerModel();
    if (bytes == null ||
        bytes.length != _tokenizerByteLength ||
        sha256.convert(bytes).toString() != _tokenizerSha256) {
      throw const AiModelGatewayException('TOKEN_BUDGET_UNKNOWN');
    }

    // Parsing the 4.69 MB, 262k-piece vocabulary happens off the UI isolate.
    final tokenizer = await Isolate.run(
      () => SentencePieceTokenizer.fromBytes(
        bytes,
        config: SentencePieceConfig.gemma,
      ),
    );
    if (tokenizer.modelType != ModelType.bpe ||
        tokenizer.vocabSize != _vocabularySize ||
        tokenizer.vocab.bosId != 2 ||
        tokenizer.vocab.eosId != 1 ||
        tokenizer.vocab.unkId != 3 ||
        tokenizer.vocab.padId != 0 ||
        !tokenizer.vocab.hasByteFallback) {
      throw const AiModelGatewayException('TOKEN_BUDGET_UNKNOWN');
    }
    return tokenizer;
  }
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
      throw const AiModelGatewayException(
        'AI_LOCAL_EMBEDDING_MODEL_NOT_RESOLVED',
      );
    }

    String stringField(String key) {
      final field = value[key];
      if (field is! String || field.trim().isEmpty) {
        throw const AiModelGatewayException(
          'AI_LOCAL_EMBEDDING_RESPONSE_INVALID',
        );
      }
      return field;
    }

    int intField(String key) {
      final field = value[key];
      if (field is! int || field <= 0) {
        throw const AiModelGatewayException(
          'AI_LOCAL_EMBEDDING_RESPONSE_INVALID',
        );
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
      throw const AiModelGatewayException(
        'AI_LOCAL_EMBEDDING_RESPONSE_IDENTITY_MISMATCH',
      );
    }

    final vectors = <List<double>>[];
    for (final rawVector in rawVectors) {
      if (rawVector is! List || rawVector.length != dimension) {
        throw const AiModelGatewayException(
          'AI_LOCAL_EMBEDDING_VECTOR_DIMENSION_MISMATCH',
        );
      }
      final vector = <double>[];
      for (final rawValue in rawVector) {
        if (rawValue is! num || !rawValue.toDouble().isFinite) {
          throw const AiModelGatewayException(
            'AI_LOCAL_EMBEDDING_VECTOR_NON_FINITE',
          );
        }
        vector.add(rawValue.toDouble());
      }
      if (normalization == 'l2') {
        final norm = math.sqrt(
          vector.fold<double>(0, (sum, value) => sum + value * value),
        );
        if (!norm.isFinite || (norm - 1).abs() > 1e-3) {
          throw const AiModelGatewayException(
            'AI_LOCAL_EMBEDDING_VECTOR_NORMALIZATION_MISMATCH',
          );
        }
      } else if (normalization != 'none') {
        throw const AiModelGatewayException(
          'AI_LOCAL_EMBEDDING_NORMALIZATION_UNSUPPORTED',
        );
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
    LocalAiService? localAiService,
    AiLocalEmbeddingTokenCounter? tokenCounter,
  }) {
    final service = localAiService ?? LocalAiService();
    _localAiService = service;
    _tokenCounter =
        tokenCounter ??
        AiLocalEmbeddingGemmaSentencePieceTokenCounter(localAiService: service);
  }

  static const String adapterIdentity = 'litertlm_embedding_v1';
  static const String protocolIdentity = 'litertlm';

  /// Stable Dart code for the Native guard that rejects Embedding work while a
  /// structured reasoning turn is still pending finalization. It is a transient
  /// interruption, not an index/model integrity failure.
  static const String reasoningTurnPendingCode =
      'AI_LOCAL_EMBEDDING_REASONING_TURN_PENDING';
  static const String _nativeReasoningTurnPendingMessage =
      'REASONING_PENDING_TURN_MUST_BE_FINALIZED_OR_REJECTED';

  /// True when [error] is the transient Native pending-reasoning guard.
  static bool isReasoningTurnPendingError(Object error) =>
      (error is PlatformException &&
          error.message == _nativeReasoningTurnPendingMessage) ||
      (error is AiModelGatewayException &&
          error.code == reasoningTurnPendingCode);

  late final LocalAiService _localAiService;
  late final AiLocalEmbeddingTokenCounter _tokenCounter;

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
      throw const AiModelGatewayException(
        'AI_LOCAL_EMBEDDING_CREDENTIAL_NOT_ALLOWED',
      );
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
      throw const AiModelGatewayException(
        'AI_LOCAL_EMBEDDING_ASSET_CONFIG_MISMATCH',
      );
    }
    if (request.inputs.length > (config.maxBatchItems ?? 0)) {
      throw const AiModelGatewayException(
        'AI_LOCAL_EMBEDDING_BATCH_SIZE_INVALID',
      );
    }

    final tokenCounter = _tokenCounter;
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
        count = await tokenCounter.countTokens(
          input.modelInput(request.purpose),
        );
      } on Object {
        throw const AiModelGatewayException('TOKEN_BUDGET_UNKNOWN');
      }
      if (count <= 0) {
        throw const AiModelGatewayException('TOKEN_BUDGET_UNKNOWN');
      }
      if (count > (config.maxInputTokens ?? 0)) {
        throw const AiModelGatewayException(
          'AI_LOCAL_EMBEDDING_INPUT_LIMIT_EXCEEDED',
        );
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
    // Native retains one fixed Embedding Engine across sequential batch calls.
    // The index builder ends the session once after the complete generation
    // build; E4B loading releases Embedding before E4B becomes resident. Every
    // Native call is serialized by the shared process executor.
    final Map<Object?, Object?>? response;
    try {
      response = await _localAiService.embedLocalBatch({
        ...identity,
        'purpose': request.nativePurpose,
        'inputs': request.inputs.map((input) => input.toNativeMap()).toList(),
        'token_counts': tokenCounts,
      });
    } on PlatformException catch (error) {
      if (isReasoningTurnPendingError(error)) {
        throw const AiModelGatewayException(reasoningTurnPendingCode);
      }
      rethrow;
    }
    if (response == null) {
      throw const AiModelGatewayException(
        'AI_LOCAL_EMBEDDING_EMPTY_RESPONSE',
      );
    }
    return AiLocalEmbeddingResponse.fromNativeMap(
      response,
      resolved: model,
      request: request,
    );
  }
}
