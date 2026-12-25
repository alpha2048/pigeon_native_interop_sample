// Prints a Markdown table comparing benchmark JSON files.
//
// Usage (from packages/interop_shared):
//   dart run bin/compare_benchmarks.dart A.json B.json [...]
//
// Each file is a report copied from the benchmark screen, or the output of
// `flutter drive` (build/benchmark_<app>.json). The first file is the
// baseline for the ratio columns.
import 'dart:convert';
import 'dart:io';

import 'package:interop_shared/benchmark_report.dart';

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln('usage: dart run bin/compare_benchmarks.dart A.json B.json');
    exitCode = 64;
    return;
  }
  final reports = [
    for (final path in args)
      BenchReport.fromAnyJson(
        jsonDecode(File(path).readAsStringSync()) as Map<String, Object?>,
      ),
  ];
  stdout.write(compareReportsMarkdown(reports));
}
