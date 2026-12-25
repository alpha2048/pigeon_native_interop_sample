import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import 'benchmark_page.dart';
import 'report.dart';
import 'run_benchmark.dart';
import 'runner.dart';

// Set with --dart-define by packages/interop_shared/bin/run_benchmarks.dart.
const _rounds = int.fromEnvironment('BENCH_ROUNDS', defaultValue: 5);
const _iterationScale = String.fromEnvironment('BENCH_ITERATION_SCALE');
const _device = String.fromEnvironment('BENCH_DEVICE');

/// The [BenchConfig] given with `--dart-define=BENCH_ROUNDS=...` and
/// `--dart-define=BENCH_ITERATION_SCALE=...`; the full benchmark by default.
BenchConfig benchConfigFromEnvironment() => BenchConfig(
  rounds: _rounds,
  iterationScale: double.tryParse(_iterationScale) ?? 1.0,
);

/// The device name given with `--dart-define=BENCH_DEVICE=...`.
String? benchDeviceFromEnvironment() => _device.isEmpty ? null : _device;

/// Where [runBenchmarkApp] saves the report: `Documents/benchmark_<app>.json`
/// in the app's data container (on iOS, the parent of `tmp/`).
File benchResultFile(String app) =>
    File('${Directory.systemTemp.parent.path}/Documents/benchmark_$app.json');

/// Starts an app that runs the benchmark of [target] at launch, shows the
/// progress and results, and saves the report to [benchResultFile].
///
/// `bin/run_benchmarks.dart` builds this entry point for iOS devices, launches
/// it with `devicectl` and copies the report from the device, so no
/// connection between the host and the app is needed.
void runBenchmarkApp(BenchTarget target) {
  runApp(
    MaterialApp(
      title: target.transport,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
      ),
      home: BenchmarkPage(
        target: target,
        config: benchConfigFromEnvironment(),
        autoStart: true,
        onReport: (report) =>
            saveBenchReport(report, benchResultFile(target.app)),
      ),
    ),
  );
}

/// Writes [report] to [file] atomically, so a reader never sees half of it.
Future<String> saveBenchReport(BenchReport report, File file) async {
  await file.parent.create(recursive: true);
  final part = File('${file.path}.part');
  await part.writeAsString(jsonEncode(report.toJson()));
  await part.rename(file.path);
  return '結果を保存しました: ${file.path}';
}
