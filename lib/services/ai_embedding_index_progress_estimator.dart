import 'ai_embedding_index_build_service.dart';

/// A user-facing estimate based only on observed Local Embedding batch times.
///
/// The first completed batch is deliberately excluded because it may contain
/// cold model initialization. ETA appears only after two warm batch intervals
/// have been observed; no fixed duration is guessed for a new device or corpus.
class AiEmbeddingIndexProgressEstimate {
  const AiEmbeddingIndexProgressEstimate({
    required this.elapsed,
    required this.remaining,
  });

  final Duration elapsed;
  final Duration? remaining;
}

class AiEmbeddingIndexProgressEstimator {
  AiEmbeddingIndexProgressEstimator({
    required this.startedAt,
    this.sampleWindow = 5,
  }) : assert(sampleWindow > 0);

  final DateTime startedAt;
  final int sampleWindow;
  final List<Duration> _warmBatchDurations = <Duration>[];

  int _lastCompletedBatches = 0;
  DateTime? _lastBatchCompletedAt;
  int? _totalBatches;

  AiEmbeddingIndexProgressEstimate observe(
    AiEmbeddingIndexBuildProgress progress, {
    required DateTime now,
  }) {
    if (progress.phase == AiEmbeddingIndexBuildPhase.embedding) {
      final completed = progress.completedBatches < 0
          ? 0
          : progress.completedBatches;
      if (completed > _lastCompletedBatches) {
        final previousCompletion = _lastBatchCompletedAt;
        final completedDelta = completed - _lastCompletedBatches;
        if (_lastCompletedBatches > 0 && previousCompletion != null) {
          final interval = now.difference(previousCompletion);
          if (interval > Duration.zero) {
            final perBatch = Duration(
              microseconds: interval.inMicroseconds ~/ completedDelta,
            );
            _warmBatchDurations.add(perBatch);
            if (_warmBatchDurations.length > sampleWindow) {
              _warmBatchDurations.removeAt(0);
            }
          }
        }
        _lastCompletedBatches = completed;
        _lastBatchCompletedAt = now;
      }
      _totalBatches = progress.totalBatches;
    }

    final elapsed = now.isBefore(startedAt)
        ? Duration.zero
        : now.difference(startedAt);
    Duration? remaining;
    final total = _totalBatches;
    if (progress.phase == AiEmbeddingIndexBuildPhase.embedding &&
        total != null &&
        total > _lastCompletedBatches &&
        _warmBatchDurations.length >= 2) {
      final totalMicros = _warmBatchDurations.fold<int>(
        0,
        (sum, sample) => sum + sample.inMicroseconds,
      );
      final averageMicros = totalMicros ~/ _warmBatchDurations.length;
      remaining = Duration(
        microseconds: averageMicros * (total - _lastCompletedBatches),
      );
    }

    return AiEmbeddingIndexProgressEstimate(
      elapsed: elapsed,
      remaining: remaining,
    );
  }
}
