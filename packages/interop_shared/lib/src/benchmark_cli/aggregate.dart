import '../benchmark/report.dart';
import '../benchmark/stats.dart';

/// Combines repeated runs of one app on one device into one report.
///
/// Each statistic is the median over the runs, except samples (summed), min
/// and max. A case that failed in some runs uses the successful runs; a case
/// that failed in every run keeps the last error.
BenchReport mergeRuns(List<BenchReport> runs) {
  if (runs.isEmpty) throw ArgumentError.value(runs, 'runs', 'is empty');
  final first = runs.first;
  final ids = <String>{
    for (final run in runs)
      for (final result in run.results) result.id,
  };
  return BenchReport(
    app: first.app,
    transport: first.transport,
    platform: first.platform,
    osVersion: first.osVersion,
    device: first.device,
    buildMode: first.buildMode,
    timestamp: first.timestamp,
    config: {...first.config, 'runs': runs.length},
    results: [for (final id in ids) _mergeCase(id, runs)],
  );
}

BenchCaseResult _mergeCase(String id, List<BenchReport> runs) {
  final results = [
    for (final run in runs)
      for (final result in run.results)
        if (result.id == id) result,
  ];
  final ok = [
    for (final r in results)
      if (r.stats != null) r,
  ];
  if (ok.isEmpty) {
    return BenchCaseResult(
      id: id,
      iterations: results.last.iterations,
      rounds: results.last.rounds,
      error: results.last.error ?? 'no result',
    );
  }
  final stats = [for (final r in ok) r.stats!];
  double median(Iterable<double> values) =>
      percentile(values.toList()..sort(), 50);
  final ops = [for (final r in ok) ?r.opsPerSec];
  return BenchCaseResult(
    id: id,
    iterations: ok.first.iterations,
    rounds: ok.first.rounds,
    stats: BenchStats(
      samples: stats.fold(0, (a, s) => a + s.samples),
      medianUs: median(stats.map((s) => s.medianUs)),
      p95Us: median(stats.map((s) => s.p95Us)),
      p99Us: median(stats.map((s) => s.p99Us)),
      meanUs: median(stats.map((s) => s.meanUs)),
      minUs: stats.map((s) => s.minUs).reduce((a, b) => a < b ? a : b),
      maxUs: stats.map((s) => s.maxUs).reduce((a, b) => a > b ? a : b),
    ),
    opsPerSec: ops.isEmpty ? null : median(ops),
  );
}

/// The order of [apps] in run [run] (1-based): forward in odd runs, reversed
/// in even runs, so no app always runs first on a cool device.
List<String> appOrder(List<String> apps, int run) =>
    run.isOdd ? List.of(apps) : apps.reversed.toList();

/// A Markdown table of each run's median, to show how stable the runs are.
String runsMarkdown(Map<String, List<BenchReport>> runsByApp) {
  final apps = runsByApp.keys.toList();
  final ids = <String>{
    for (final runs in runsByApp.values)
      for (final run in runs)
        for (final result in run.results) result.id,
  };
  final buffer = StringBuffer()
    ..write('| ケース |')
    ..writeAll([for (final app in apps) ' $app 各回の中央値 µs |'])
    ..writeln()
    ..write('| --- |')
    ..writeln(' --- |' * apps.length);
  for (final id in ids) {
    buffer.write('| $id |');
    for (final app in apps) {
      final values = [
        for (final run in runsByApp[app]!)
          switch (run.results.where((r) => r.id == id).firstOrNull) {
            null => '-',
            BenchCaseResult(stats: final s?) => _fmt(s.medianUs),
            _ => 'エラー',
          },
      ];
      buffer.write(' ${values.join(' / ')} |');
    }
    buffer.writeln();
  }
  return buffer.toString();
}

String _fmt(double us) => us >= 100
    ? us.toStringAsFixed(0)
    : us >= 10
    ? us.toStringAsFixed(1)
    : us.toStringAsFixed(2);
