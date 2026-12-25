// Driver for `flutter drive`. Writes the benchmark report to
// build/benchmark_method_channel.json; see docs/benchmark.md.
import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver(
  responseDataCallback: (data) async {
    if (data != null) {
      await writeResponseData(
        data,
        testOutputFilename: 'benchmark_method_channel',
      );
    }
  },
);
