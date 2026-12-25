/// Summary statistics of per-call times, in microseconds.
class BenchStats {
  const BenchStats({
    required this.samples,
    required this.medianUs,
    required this.p95Us,
    required this.p99Us,
    required this.meanUs,
    required this.minUs,
    required this.maxUs,
  });

  /// Summarizes [samplesUs], the time of each call in microseconds.
  factory BenchStats.of(Iterable<double> samplesUs) {
    final sorted = samplesUs.toList()..sort();
    if (sorted.isEmpty) {
      throw ArgumentError.value(samplesUs, 'samplesUs', 'must not be empty');
    }
    final sum = sorted.fold<double>(0, (a, b) => a + b);
    return BenchStats(
      samples: sorted.length,
      medianUs: percentile(sorted, 50),
      p95Us: percentile(sorted, 95),
      p99Us: percentile(sorted, 99),
      meanUs: sum / sorted.length,
      minUs: sorted.first,
      maxUs: sorted.last,
    );
  }

  final int samples;
  final double medianUs;
  final double p95Us;
  final double p99Us;
  final double meanUs;
  final double minUs;
  final double maxUs;
}

/// The [p]th percentile (0–100) of [sorted], interpolating between ranks.
double percentile(List<double> sorted, double p) {
  if (sorted.isEmpty) {
    throw ArgumentError.value(sorted, 'sorted', 'must not be empty');
  }
  if (p < 0 || p > 100) throw RangeError.range(p, 0, 100, 'p');
  final position = (sorted.length - 1) * p / 100;
  final lower = position.floor();
  final upper = position.ceil();
  return sorted[lower] + (sorted[upper] - sorted[lower]) * (position - lower);
}
