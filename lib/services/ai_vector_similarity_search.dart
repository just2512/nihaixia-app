import 'dart:math' as math;
import 'dart:typed_data';

import '../models/ai_embedding_index_generation.dart';
import 'ai_vector_index_store.dart';

/// Query vector plus the identity of the embedding space that produced it.
/// This type does not infer a model fingerprint from a Provider/model name.
class AiEmbeddingQueryVector {
  AiEmbeddingQueryVector({
    required this.modelFingerprint,
    required this.dimension,
    required this.normalization,
    required List<double> values,
  }) : values = List<double>.unmodifiable(values);

  final String modelFingerprint;
  final int dimension;
  final AiEmbeddingNormalization normalization;
  final List<double> values;
}

/// A similarity result retains the original local source metadata unchanged.
/// cosineSimilarity is an internal ranking score, not confidence.
class AiRankedEmbeddingMatch {
  const AiRankedEmbeddingMatch({
    required this.record,
    required this.cosineSimilarity,
  });

  final AiEmbeddingVectorRecord record;
  final double cosineSimilarity;
}

/// Ranks only the vectors in one immutable ACTIVE generation snapshot.
///
/// The caller is responsible for obtaining the snapshot atomically from
/// AiVectorIndexStore.loadActiveSnapshot() and embedding the query with the
/// same proven model fingerprint / dimension / normalization. This class
/// does not retrieve source text, resolve locators, or alter provenance.
class AiVectorSimilaritySearch {
  const AiVectorSimilaritySearch();

  static const double _l2Tolerance = 0.001;

  List<AiRankedEmbeddingMatch> rank({
    required AiActiveEmbeddingIndexSnapshot snapshot,
    required AiEmbeddingQueryVector query,
    required int limit,
  }) {
    if (limit <= 0) {
      throw ArgumentError.value(limit, 'limit', 'Must be positive');
    }

    final generation = snapshot.generation;
    if (generation.status != AiEmbeddingIndexGenerationStatus.active) {
      throw StateError('AI_EMBEDDING_QUERY_GENERATION_NOT_ACTIVE');
    }
    if (generation.modelFingerprint.trim().isEmpty ||
        generation.modelFingerprint.toLowerCase() == 'unknown' ||
        query.modelFingerprint.trim().isEmpty ||
        query.modelFingerprint.toLowerCase() == 'unknown' ||
        generation.modelFingerprint != query.modelFingerprint) {
      throw StateError('AI_EMBEDDING_QUERY_MODEL_FINGERPRINT_MISMATCH');
    }
    if (query.dimension != generation.dimension ||
        query.values.length != generation.dimension) {
      throw StateError('AI_EMBEDDING_QUERY_DIMENSION_MISMATCH');
    }
    if (query.normalization != generation.normalization) {
      throw StateError('AI_EMBEDDING_QUERY_NORMALIZATION_MISMATCH');
    }
    if (snapshot.vectors.isEmpty) {
      throw StateError('AI_EMBEDDING_ACTIVE_GENERATION_EMPTY');
    }

    final queryValues = _toStoredPrecision(
      query.values,
      requireL2: generation.normalization == AiEmbeddingNormalization.l2,
    );
    final queryNorm = _norm(queryValues);
    final seenChunkIds = <String>{};
    final matches = <AiRankedEmbeddingMatch>[];

    for (final record in snapshot.vectors) {
      if (!seenChunkIds.add(record.chunkId)) {
        throw StateError('AI_EMBEDDING_QUERY_DUPLICATE_CHUNK_ID');
      }
      if (record.values.length != generation.dimension) {
        throw StateError('AI_EMBEDDING_QUERY_STORED_DIMENSION_MISMATCH');
      }
      final storedValues = _toStoredPrecision(
        record.values,
        requireL2: generation.normalization == AiEmbeddingNormalization.l2,
      );
      final storedNorm = _norm(storedValues);
      final similarity =
          _cosineSimilarity(queryValues, queryNorm, storedValues, storedNorm);
      matches.add(
        AiRankedEmbeddingMatch(
          record: record,
          cosineSimilarity: similarity,
        ),
      );
    }

    matches.sort((left, right) {
      final scoreOrder =
          right.cosineSimilarity.compareTo(left.cosineSimilarity);
      if (scoreOrder != 0) return scoreOrder;
      final sourceOrder =
          left.record.sourceId.compareTo(right.record.sourceId);
      if (sourceOrder != 0) return sourceOrder;
      final versionOrder =
          left.record.sourceVersion.compareTo(right.record.sourceVersion);
      if (versionOrder != 0) return versionOrder;
      return left.record.chunkId.compareTo(right.record.chunkId);
    });

    return List.unmodifiable(matches.take(limit));
  }

  static List<double> _toStoredPrecision(
    List<double> values, {
    required bool requireL2,
  }) {
    if (values.isEmpty) {
      throw StateError('AI_EMBEDDING_QUERY_VECTOR_EMPTY');
    }
    final data = ByteData(values.length * 4);
    final rounded = <double>[];
    for (var index = 0; index < values.length; index++) {
      final value = values[index];
      if (!value.isFinite) {
        throw StateError('AI_EMBEDDING_QUERY_VECTOR_NON_FINITE');
      }
      final offset = index * 4;
      data.setFloat32(offset, value, Endian.little);
      final persistedValue = data.getFloat32(offset, Endian.little);
      if (!persistedValue.isFinite) {
        throw StateError('AI_EMBEDDING_QUERY_VECTOR_FLOAT32_NON_FINITE');
      }
      rounded.add(persistedValue);
    }

    final norm = _norm(rounded);
    if (norm == 0) {
      throw StateError('AI_EMBEDDING_QUERY_VECTOR_ZERO_NORM');
    }
    if (requireL2 && (norm - 1).abs() > _l2Tolerance) {
      throw StateError('AI_EMBEDDING_QUERY_VECTOR_NORMALIZATION_MISMATCH');
    }
    return List.unmodifiable(rounded);
  }

  static double _norm(List<double> values) {
    var squared = 0.0;
    for (final value in values) {
      squared += value * value;
    }
    return math.sqrt(squared);
  }

  static double _cosineSimilarity(
    List<double> query,
    double queryNorm,
    List<double> stored,
    double storedNorm,
  ) {
    var dot = 0.0;
    for (var index = 0; index < query.length; index++) {
      dot += query[index] * stored[index];
    }
    final score = dot / (queryNorm * storedNorm);
    if (!score.isFinite) {
      throw StateError('AI_EMBEDDING_QUERY_SIMILARITY_NON_FINITE');
    }
    return score.clamp(-1.0, 1.0).toDouble();
  }
}
