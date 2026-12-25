// Runs the benchmark at launch and saves the report in the app; built by
// packages/interop_shared/bin/run_benchmarks.dart for iOS devices:
//   flutter build ios --profile --target=lib/benchmark_main.dart
import 'package:interop_shared/benchmark.dart';

import 'main.dart' show benchTarget;

void main() => runBenchmarkApp(benchTarget);
