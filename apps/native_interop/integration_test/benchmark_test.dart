// Run in profile mode on a physical Android device; see docs/benchmark.md:
//   flutter drive --profile --driver=test_driver/integration_test.dart \
//     --target=integration_test/benchmark_test.dart -d <device-id>
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:interop_shared/benchmark.dart';
import 'package:pigeon_native_interop_sample/main.dart' show benchTarget;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('benchmark', (tester) async {
    final report = await runBenchmark(
      benchTarget,
      // BENCH_ROUNDS / BENCH_ITERATION_SCALE / BENCH_DEVICE from
      // --dart-define, as set by packages/interop_shared/bin/run_benchmarks.dart.
      config: benchConfigFromEnvironment(),
      device: benchDeviceFromEnvironment(),
    );
    binding.reportData = {'benchmark': report.toJson()};
    debugPrint(report.toMarkdown());
    debugPrint('BENCHMARK_JSON ${jsonEncode(report.toJson())}');
    final failed = [
      for (final result in report.results)
        if (result.error != null) '${result.id}: ${result.error}',
    ];
    expect(failed, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 15)));
}
