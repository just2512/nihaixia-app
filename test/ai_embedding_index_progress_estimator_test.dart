import 'package:flutter_test/flutter_test.dart';
import 'package:nihaixia_app/models/ai_model_config.dart';
import 'package:nihaixia_app/services/ai_embedding_index_build_service.dart';
import 'package:nihaixia_app/services/ai_embedding_index_progress_estimator.dart';

void main() {
  group('AiEmbeddingIndexProgressEstimator', () {
    final startedAt = DateTime.utc(2026, 12, 12, 1);

    AiEmbeddingIndexBuildProgress progress({
      required int completed,
      required int total,
      AiEmbeddingIndexBuildPhase phase = AiEmbeddingIndexBuildPhase.embedding,
    }) =>
        AiEmbeddingIndexBuildProgress(
          phase: phase,
          sourceCount: 20,
          completedBatches: completed,
          totalBatches: total,
        );

    test('does not invent ETA before two warm batch intervals exist', () {
      final estimator = AiEmbeddingIndexProgressEstimator(
        startedAt: startedAt,
      );

      final first = estimator.observe(
        progress(completed: 1, total: 10),
        now: startedAt.add(const Duration(minutes: 2)),
      );
      expect(first.elapsed, const Duration(minutes: 2));
      expect(first.remaining, isNull);

      final second = estimator.observe(
        progress(completed: 2, total: 10),
        now: startedAt.add(const Duration(minutes: 2, seconds: 10)),
      );
      expect(second.remaining, isNull);

      final third = estimator.observe(
        progress(completed: 3, total: 10),
        now: startedAt.add(const Duration(minutes: 2, seconds: 20)),
      );
      expect(third.elapsed, const Duration(minutes: 2, seconds: 20));
      expect(third.remaining, const Duration(seconds: 70));
    });

    test('uses the most recent warm batch durations', () {
      final estimator = AiEmbeddingIndexProgressEstimator(
        startedAt: startedAt,
        sampleWindow: 2,
      );
      estimator.observe(
        progress(completed: 1, total: 8),
        now: startedAt,
      );
      estimator.observe(
        progress(completed: 2, total: 8),
        now: startedAt.add(const Duration(seconds: 8)),
      );
      estimator.observe(
        progress(completed: 3, total: 8),
        now: startedAt.add(const Duration(seconds: 18)),
      );
      final estimate = estimator.observe(
        progress(completed: 4, total: 8),
        now: startedAt.add(const Duration(seconds: 33)),
      );

      // The two most recent intervals are 10s and 15s, so four remaining
      // batches are estimated at 12.5s each.
      expect(estimate.remaining, const Duration(seconds: 50));
    });

    test('does not produce ETA outside the embedding phase', () {
      final estimator = AiEmbeddingIndexProgressEstimator(
        startedAt: startedAt,
      );
      estimator.observe(
        progress(completed: 1, total: 4),
        now: startedAt,
      );
      estimator.observe(
        progress(completed: 2, total: 4),
        now: startedAt.add(const Duration(seconds: 10)),
      );
      estimator.observe(
        progress(completed: 3, total: 4),
        now: startedAt.add(const Duration(seconds: 20)),
      );

      final estimate = estimator.observe(
        progress(
          completed: 3,
          total: 4,
          phase: AiEmbeddingIndexBuildPhase.sealing,
        ),
        now: startedAt.add(const Duration(seconds: 21)),
      );
      expect(estimate.elapsed, const Duration(seconds: 21));
      expect(estimate.remaining, isNull);
    });

    test('ignores duplicate progress events for the same completed batch', () {
      final estimator = AiEmbeddingIndexProgressEstimator(
        startedAt: startedAt,
      );
      estimator.observe(
        progress(completed: 1, total: 5),
        now: startedAt,
      );
      estimator.observe(
        progress(completed: 2, total: 5),
        now: startedAt.add(const Duration(seconds: 10)),
      );
      estimator.observe(
        progress(completed: 2, total: 5),
        now: startedAt.add(const Duration(seconds: 25)),
      );
      final estimate = estimator.observe(
        progress(completed: 3, total: 5),
        now: startedAt.add(const Duration(seconds: 35)),
      );

      expect(estimate.remaining, const Duration(seconds: 20));
    });
  });
}
