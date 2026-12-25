import 'dart:async';
import 'dart:math' as math;

import 'bench_case.dart';
import 'report.dart';
import 'stats.dart';

/// How many calls the runner makes.
class BenchConfig {
  const BenchConfig({
    this.warmup = 100,
    this.rounds = 5,
    this.iterationScale = 1.0,
  });

  /// Unmeasured calls before the first round, so JIT, caches and class
  /// lookups are warm. Capped at the case's iterations.
  final int warmup;

  /// Measured rounds. Each round makes the case's iterations calls.
  final int rounds;

  /// Multiplies each case's iterations, for example 0.1 for a quick run.
  final double iterationScale;

  int iterationsOf(BenchCase benchCase) =>
      math.max(1, (benchCase.iterations * iterationScale).round());

  Map<String, Object?> toJson() => {
    'warmup': warmup,
    'rounds': rounds,
    'iterationScale': iterationScale,
  };
}

/// Progress of a run: [done] of [total] cases, now measuring [current].
typedef BenchProgress = void Function(int done, int total, String? current);

/// Measures [BenchCase]s with a [Stopwatch] around every call.
class BenchRunner {
  const BenchRunner({this.config = const BenchConfig()});

  final BenchConfig config;

  /// Runs [cases] in order. A failing case is reported, not rethrown.
  Future<List<BenchCaseResult>> runAll(
    List<BenchCase> cases, {
    BenchProgress? onProgress,
  }) async {
    final results = <BenchCaseResult>[];
    for (final (i, benchCase) in cases.indexed) {
      onProgress?.call(i, cases.length, benchCase.id);
      results.add(await run(benchCase));
    }
    onProgress?.call(cases.length, cases.length, null);
    return results;
  }

  Future<BenchCaseResult> run(BenchCase benchCase) async {
    final iterations = config.iterationsOf(benchCase);
    try {
      await benchCase.verify?.call();
      final warmup = math.min(config.warmup, iterations);
      final samples = <double>[];
      var totalUs = 0.0;
      for (var round = -1; round < config.rounds; round++) {
        // Let the UI update between rounds.
        await Future<void>.delayed(Duration.zero);
        final measured = round >= 0;
        final count = measured ? iterations : warmup;
        final roundSamples = await _measure(benchCase.run, count);
        if (measured) {
          samples.addAll(roundSamples);
          totalUs += roundSamples.fold<double>(0, (a, b) => a + b);
        }
      }
      return BenchCaseResult(
        id: benchCase.id,
        iterations: iterations,
        rounds: config.rounds,
        stats: BenchStats.of(samples),
        opsPerSec: totalUs == 0 ? null : samples.length * 1e6 / totalUs,
      );
    } catch (error) {
      return BenchCaseResult(
        id: benchCase.id,
        iterations: iterations,
        rounds: config.rounds,
        error: '$error',
      );
    }
  }

  static Future<List<double>> _measure(
    Future<void> Function() run,
    int count,
  ) async {
    final samples = List<double>.filled(count, 0);
    final stopwatch = Stopwatch()..start();
    final toUs = 1e6 / stopwatch.frequency;
    for (var i = 0; i < count; i++) {
      final start = stopwatch.elapsedTicks;
      await run();
      samples[i] = (stopwatch.elapsedTicks - start) * toUs;
    }
    return samples;
  }
}
