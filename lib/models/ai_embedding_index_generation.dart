/// Immutable identity and lifecycle state for one staged embedding index.
///
/// Persistence and atomic active-generation switching are owned by the
/// VectorIndexStore. This model deliberately contains no database behavior.
enum AiEmbeddingIndexGenerationStatus {
  building,
  validating,
  active,
  failed,
  retired,
}

enum AiEmbeddingNormalization {
  none,
  l2,
}

/// Describes the exact model/chunk/source space represented by one generation.
///
/// A generation is not reusable across model, tokenizer, chunking, source
/// snapshot, vector dimension, normalization, or index-schema changes.
class AiEmbeddingIndexGeneration {
  AiEmbeddingIndexGeneration({
    required this.generationId,
    required this.modelConfigId,
    required this.modelFingerprint,
    required this.dimension,
    required this.normalization,
    required this.chunkingVersion,
    required this.sourceSnapshotHash,
    required this.indexSchemaVersion,
    required this.status,
    required DateTime createdAt,
    this.tokenizerId,
    this.tokenizerRevision,
  }) : createdAt = createdAt.toUtc() {
    _validate();
  }

  final String generationId;
  final String modelConfigId;
  final String modelFingerprint;
  final int dimension;
  final AiEmbeddingNormalization normalization;
  final String? tokenizerId;
  final String? tokenizerRevision;
  final String chunkingVersion;

  /// Lowercase hexadecimal SHA-256 of the canonical source inventory snapshot.
  final String sourceSnapshotHash;

  final int indexSchemaVersion;
  final AiEmbeddingIndexGenerationStatus status;
  final DateTime createdAt;

  bool get isActive => status == AiEmbeddingIndexGenerationStatus.active;

  /// Creates the next immutable lifecycle state.
  ///
  /// EMPTY is represented by the absence of a generation row. The legal
  /// persisted transitions are BUILDING -> VALIDATING -> ACTIVE, with FAILED
  /// allowed from BUILDING/VALIDATING and RETIRED allowed from ACTIVE.
  AiEmbeddingIndexGeneration transitionTo(
    AiEmbeddingIndexGenerationStatus nextStatus,
  ) {
    final allowed = switch (status) {
      AiEmbeddingIndexGenerationStatus.building =>
        nextStatus == AiEmbeddingIndexGenerationStatus.validating ||
            nextStatus == AiEmbeddingIndexGenerationStatus.failed,
      AiEmbeddingIndexGenerationStatus.validating =>
        nextStatus == AiEmbeddingIndexGenerationStatus.active ||
            nextStatus == AiEmbeddingIndexGenerationStatus.failed,
      AiEmbeddingIndexGenerationStatus.active =>
        nextStatus == AiEmbeddingIndexGenerationStatus.retired,
      AiEmbeddingIndexGenerationStatus.failed ||
      AiEmbeddingIndexGenerationStatus.retired => false,
    };

    if (!allowed) {
      throw StateError(
        'Invalid embedding generation transition: '
        '${status.name} -> ${nextStatus.name}',
      );
    }

    if (nextStatus == AiEmbeddingIndexGenerationStatus.active) {
      _validateActivationIdentity();
    }

    return AiEmbeddingIndexGeneration(
      generationId: generationId,
      modelConfigId: modelConfigId,
      modelFingerprint: modelFingerprint,
      dimension: dimension,
      normalization: normalization,
      tokenizerId: tokenizerId,
      tokenizerRevision: tokenizerRevision,
      chunkingVersion: chunkingVersion,
      sourceSnapshotHash: sourceSnapshotHash,
      indexSchemaVersion: indexSchemaVersion,
      status: nextStatus,
      createdAt: createdAt,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'generationId': generationId,
        'modelConfigId': modelConfigId,
        'modelFingerprint': modelFingerprint,
        'dimension': dimension,
        'normalization': normalization.name,
        'tokenizerId': tokenizerId,
        'tokenizerRevision': tokenizerRevision,
        'chunkingVersion': chunkingVersion,
        'sourceSnapshotHash': sourceSnapshotHash,
        'indexSchemaVersion': indexSchemaVersion,
        'status': status.name,
        'createdAt': createdAt.toIso8601String(),
      };

  factory AiEmbeddingIndexGeneration.fromJson(Map<String, Object?> json) {
    final normalizationName = _requiredString(json, 'normalization');
    final statusName = _requiredString(json, 'status');

    final normalization = _normalizationFromName(normalizationName);
    if (normalization == null) {
      throw FormatException(
        'Unsupported embedding normalization: $normalizationName',
      );
    }

    final status = _statusFromName(statusName);
    if (status == null) {
      throw FormatException(
        'Unsupported embedding generation status: $statusName',
      );
    }

    final createdAtText = _requiredString(json, 'createdAt');
    final createdAt = DateTime.tryParse(createdAtText);
    if (createdAt == null) {
      throw const FormatException('Invalid embedding generation createdAt');
    }

    return AiEmbeddingIndexGeneration(
      generationId: _requiredString(json, 'generationId'),
      modelConfigId: _requiredString(json, 'modelConfigId'),
      modelFingerprint: _requiredString(json, 'modelFingerprint'),
      dimension: _requiredInt(json, 'dimension'),
      normalization: normalization,
      tokenizerId: _optionalString(json, 'tokenizerId'),
      tokenizerRevision: _optionalString(json, 'tokenizerRevision'),
      chunkingVersion: _requiredString(json, 'chunkingVersion'),
      sourceSnapshotHash: _requiredString(json, 'sourceSnapshotHash'),
      indexSchemaVersion: _requiredInt(json, 'indexSchemaVersion'),
      status: status,
      createdAt: createdAt,
    );
  }

  void _validate() {
    _requireNonBlank(generationId, 'generationId');
    _requireNonBlank(modelConfigId, 'modelConfigId');
    _requireNonBlank(modelFingerprint, 'modelFingerprint');
    _requireNonBlank(chunkingVersion, 'chunkingVersion');

    if (dimension <= 0) {
      throw ArgumentError.value(dimension, 'dimension', 'Must be positive');
    }
    if (indexSchemaVersion <= 0) {
      throw ArgumentError.value(
        indexSchemaVersion,
        'indexSchemaVersion',
        'Must be positive',
      );
    }
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(sourceSnapshotHash)) {
      throw ArgumentError.value(
        sourceSnapshotHash,
        'sourceSnapshotHash',
        'Must be a lowercase SHA-256 hex digest',
      );
    }

    final hasTokenizerId = tokenizerId != null && tokenizerId!.trim().isNotEmpty;
    final hasTokenizerRevision =
        tokenizerRevision != null && tokenizerRevision!.trim().isNotEmpty;
    if (hasTokenizerId != hasTokenizerRevision) {
      throw ArgumentError(
        'tokenizerId and tokenizerRevision must be provided together',
      );
    }
    if (tokenizerId != null) _requireNonBlank(tokenizerId!, 'tokenizerId');
    if (tokenizerRevision != null) {
      _requireNonBlank(tokenizerRevision!, 'tokenizerRevision');
    }

    if (status == AiEmbeddingIndexGenerationStatus.active ||
        status == AiEmbeddingIndexGenerationStatus.retired) {
      _validateActivationIdentity();
    }
  }

  void _validateActivationIdentity() {
    if (_isUnknown(modelFingerprint)) {
      throw StateError('A generation with an unknown model fingerprint cannot '
          'become active');
    }
    if (tokenizerId == null ||
        tokenizerRevision == null ||
        _isUnknown(tokenizerId!) ||
        _isUnknown(tokenizerRevision!)) {
      throw StateError(
        'A generation requires a pinned tokenizer identity before activation',
      );
    }
  }

  static AiEmbeddingNormalization? _normalizationFromName(String name) {
    for (final value in AiEmbeddingNormalization.values) {
      if (value.name == name) return value;
    }
    return null;
  }

  static AiEmbeddingIndexGenerationStatus? _statusFromName(String name) {
    for (final value in AiEmbeddingIndexGenerationStatus.values) {
      if (value.name == name) return value;
    }
    return null;
  }

  static bool _isUnknown(String value) =>
      value.trim().toLowerCase() == 'unknown';

  static void _requireNonBlank(String value, String field) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, field, 'Must not be blank');
    }
  }

  static String _requiredString(Map<String, Object?> json, String key) {
    final value = json[key];
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('Missing or invalid string field: $key');
    }
    return value;
  }

  static String? _optionalString(Map<String, Object?> json, String key) {
    final value = json[key];
    if (value == null) return null;
    if (value is! String) {
      throw FormatException('Invalid optional string field: $key');
    }
    return value;
  }

  static int _requiredInt(Map<String, Object?> json, String key) {
    final value = json[key];
    if (value is! int) {
      throw FormatException('Missing or invalid integer field: $key');
    }
    return value;
  }
}
