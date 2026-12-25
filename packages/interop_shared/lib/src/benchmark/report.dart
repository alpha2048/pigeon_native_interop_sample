import 'stats.dart';

/// The measurements of one benchmark case.
class BenchCaseResult {
  const BenchCaseResult({
    required this.id,
    required this.iterations,
    required this.rounds,
    this.stats,
    this.opsPerSec,
    this.error,
  });

  factory BenchCaseResult.fromJson(Map<String, Object?> json) {
    final medianUs = json['medianUs'] as num?;
    return BenchCaseResult(
      id: json['id']! as String,
      iterations: (json['iterations']! as num).toInt(),
      rounds: (json['rounds']! as num).toInt(),
      stats: medianUs == null
          ? null
          : BenchStats(
              samples: (json['samples']! as num).toInt(),
              medianUs: medianUs.toDouble(),
              p95Us: (json['p95Us']! as num).toDouble(),
              p99Us: (json['p99Us']! as num).toDouble(),
              meanUs: (json['meanUs']! as num).toDouble(),
              minUs: (json['minUs']! as num).toDouble(),
              maxUs: (json['maxUs']! as num).toDouble(),
            ),
      opsPerSec: (json['opsPerSec'] as num?)?.toDouble(),
      error: json['error'] as String?,
    );
  }

  /// For example `getGreeting`.
  final String id;

  /// Measured calls per round.
  final int iterations;
  final int rounds;

  /// Per-call times, or null if the case failed.
  final BenchStats? stats;

  /// Measured calls per second over all rounds.
  final double? opsPerSec;

  /// Why the case failed, if it did.
  final String? error;

  Map<String, Object?> toJson() => {
    'id': id,
    'iterations': iterations,
    'rounds': rounds,
    if (stats case final s?) ...{
      'samples': s.samples,
      'medianUs': _round(s.medianUs),
      'p95Us': _round(s.p95Us),
      'p99Us': _round(s.p99Us),
      'meanUs': _round(s.meanUs),
      'minUs': _round(s.minUs),
      'maxUs': _round(s.maxUs),
    },
    if (opsPerSec case final ops?) 'opsPerSec': _round(ops),
    'error': ?error,
  };
}

/// All results of one benchmark run on one device.
class BenchReport {
  const BenchReport({
    required this.app,
    required this.transport,
    required this.platform,
    required this.osVersion,
    this.device,
    required this.buildMode,
    required this.timestamp,
    required this.config,
    required this.results,
  });

  factory BenchReport.fromJson(Map<String, Object?> json) => BenchReport(
    app: json['app']! as String,
    transport: json['transport']! as String,
    platform: json['platform']! as String,
    osVersion: json['osVersion']! as String,
    device: json['device'] as String?,
    buildMode: json['buildMode']! as String,
    timestamp: DateTime.parse(json['timestamp']! as String),
    config: Map<String, Object?>.from(json['config']! as Map),
    results: [
      for (final result in json['results']! as List)
        BenchCaseResult.fromJson(Map<String, Object?>.from(result as Map)),
    ],
  );

  /// Reads a report, or the `benchmark` entry of `flutter drive` output.
  factory BenchReport.fromAnyJson(Map<String, Object?> json) =>
      BenchReport.fromJson(
        json.containsKey('results')
            ? json
            : Map<String, Object?>.from(json['benchmark']! as Map),
      );

  /// The app's directory name under `apps/`, for example `native_interop`.
  final String app;

  /// For example `Native Interop (Pigeon 30.0.0)`.
  final String transport;

  /// `android` or `ios`.
  final String platform;
  final String osVersion;

  /// The device name, if the run was told it (`--dart-define=BENCH_DEVICE`).
  final String? device;

  /// `debug`, `profile` or `release`.
  final String buildMode;
  final DateTime timestamp;

  /// The runner settings, for example warmup and rounds.
  final Map<String, Object?> config;
  final List<BenchCaseResult> results;

  Map<String, Object?> toJson() => {
    'app': app,
    'transport': transport,
    'platform': platform,
    'osVersion': osVersion,
    'device': ?device,
    'buildMode': buildMode,
    'timestamp': timestamp.toIso8601String(),
    'config': config,
    'results': [for (final result in results) result.toJson()],
  };

  /// A Markdown table of this report.
  String toMarkdown() {
    final buffer = StringBuffer()
      ..writeln('$transport / ${_deviceLabel(this)} / $buildMode')
      ..writeln()
      ..writeln('| ケース | 中央値 µs | p95 µs | p99 µs | ops/s |')
      ..writeln('| --- | ---: | ---: | ---: | ---: |');
    for (final r in results) {
      final s = r.stats;
      buffer.writeln(
        s == null
            ? '| ${r.id} | エラー: ${r.error} | | | |'
            : '| ${r.id} | ${_fmt(s.medianUs)} | ${_fmt(s.p95Us)} | '
                  '${_fmt(s.p99Us)} | ${_fmtOps(r.opsPerSec)} |',
      );
    }
    return buffer.toString();
  }
}

/// A Markdown table comparing the median per-call time of [reports].
///
/// The ratio columns divide each report's median by the first report's, so a
/// value below 1 means faster than the first report.
String compareReportsMarkdown(List<BenchReport> reports) {
  if (reports.isEmpty) return '';
  final ids = <String>{
    for (final report in reports)
      for (final result in report.results) result.id,
  }.toList();
  final buffer = StringBuffer();
  for (final (i, r) in reports.indexed) {
    buffer.writeln(
      '- ${_label(i)}: ${r.transport} / ${_deviceLabel(r)} / '
      '${r.buildMode} / ${r.timestamp.toIso8601String()}',
    );
  }
  buffer
    ..writeln()
    ..write('| ケース |');
  for (var i = 0; i < reports.length; i++) {
    buffer.write(' ${_label(i)} 中央値 µs (p95) |');
  }
  for (var i = 1; i < reports.length; i++) {
    buffer.write(' ${_label(i)}/${_label(0)} |');
  }
  buffer
    ..writeln()
    ..write('| --- |')
    ..writeln(' ---: |' * (reports.length * 2 - 1));
  for (final id in ids) {
    final stats = [for (final r in reports) _find(r, id)?.stats];
    buffer.write('| $id |');
    for (final s in stats) {
      buffer.write(
        s == null ? ' - |' : ' ${_fmt(s.medianUs)} (${_fmt(s.p95Us)}) |',
      );
    }
    for (final s in stats.skip(1)) {
      final base = stats.first;
      buffer.write(
        s == null || base == null || base.medianUs == 0
            ? ' - |'
            : ' ${(s.medianUs / base.medianUs).toStringAsFixed(2)} |',
      );
    }
    buffer.writeln();
  }
  return buffer.toString();
}

BenchCaseResult? _find(BenchReport report, String id) {
  for (final result in report.results) {
    if (result.id == id) return result;
  }
  return null;
}

String _deviceLabel(BenchReport r) =>
    [?r.device, '${r.platform} ${r.osVersion}'].join(' / ');

String _label(int index) => String.fromCharCode('A'.codeUnitAt(0) + index);

double _round(double value) => (value * 1000).roundToDouble() / 1000;

String _fmt(double us) => us >= 100
    ? us.toStringAsFixed(0)
    : us >= 10
    ? us.toStringAsFixed(1)
    : us.toStringAsFixed(2);

String _fmtOps(double? ops) => ops == null ? '-' : ops.toStringAsFixed(0);
