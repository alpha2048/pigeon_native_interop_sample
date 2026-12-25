@TestOn('linux || mac-os')
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:interop_shared/benchmark_cli.dart';

BenchReport report(String app, Map<String, double?> medians, {int run = 1}) =>
    BenchReport(
      app: app,
      transport: 'transport of $app',
      platform: 'android',
      osVersion: '16',
      device: 'Pixel',
      buildMode: 'profile',
      timestamp: DateTime.utc(2026, 12, 21, 0, 0, run),
      config: const {'warmup': 100, 'rounds': 5},
      results: [
        for (final MapEntry(:key, :value) in medians.entries)
          value == null
              ? BenchCaseResult(id: key, iterations: 10, rounds: 5, error: 'x')
              : BenchCaseResult(
                  id: key,
                  iterations: 10,
                  rounds: 5,
                  stats: BenchStats(
                    samples: 50,
                    medianUs: value,
                    p95Us: value * 2,
                    p99Us: value * 3,
                    meanUs: value,
                    minUs: value / 2,
                    maxUs: value * 4,
                  ),
                  opsPerSec: 1e6 / value,
                ),
      ],
    );

const pixel = BenchDevice(
  id: 'ABC123',
  name: 'Pixel 8',
  platform: 'android',
  emulator: false,
);

void main() {
  group('parseFlutterDevices', () {
    test('keeps supported Android and iOS devices', () {
      final devices = parseFlutterDevices('''
Flutter notice before the JSON
[
  {"name": "Pixel 8", "id": "ABC123", "isSupported": true,
   "targetPlatform": "android-arm64", "emulator": false,
   "sdk": "Android 16 (API 36)"},
  {"name": "iPhone", "id": "0000-1111", "isSupported": true,
   "targetPlatform": "ios", "emulator": false, "sdk": "iOS 26.1"},
  {"name": "sdk gphone64", "id": "emulator-5554", "isSupported": true,
   "targetPlatform": "android-x64", "emulator": true},
  {"name": "Linux", "id": "linux", "isSupported": true,
   "targetPlatform": "linux-x64", "emulator": false},
  {"name": "Old phone", "id": "old", "isSupported": false,
   "targetPlatform": "android-arm", "emulator": false}
]''');
      expect(devices.map((d) => d.id), [
        'ABC123',
        '0000-1111',
        'emulator-5554',
      ]);
      expect(devices.map((d) => d.platform), ['android', 'ios', 'android']);
      expect(devices.map((d) => d.emulator), [false, false, true]);
      expect(devices.first.sdk, 'Android 16 (API 36)');
      expect(devices.first.slug, 'Pixel_8_ABC123');
    });

    test('returns nothing without JSON', () {
      expect(parseFlutterDevices('No devices'), isEmpty);
    });
  });

  test('appOrder alternates the order', () {
    const apps = ['a', 'b'];
    expect(appOrder(apps, 1), ['a', 'b']);
    expect(appOrder(apps, 2), ['b', 'a']);
    expect(appOrder(apps, 3), ['a', 'b']);
  });

  group('mergeRuns', () {
    test('takes the median of each statistic over the runs', () {
      final merged = mergeRuns([
        report('a', {'x': 10, 'y': 1}, run: 1),
        report('a', {'x': 30, 'y': null}, run: 2),
        report('a', {'x': 20, 'y': 3}, run: 3),
      ]);
      expect(merged.config['runs'], 3);
      expect(merged.device, 'Pixel');
      final x = merged.results.firstWhere((r) => r.id == 'x');
      expect(x.stats!.medianUs, 20);
      expect(x.stats!.p95Us, 40);
      expect(x.stats!.minUs, 5);
      expect(x.stats!.maxUs, 120);
      expect(x.stats!.samples, 150);
      expect(x.opsPerSec, 1e6 / 20);
      // A case that failed once uses the successful runs.
      final y = merged.results.firstWhere((r) => r.id == 'y');
      expect(y.stats!.medianUs, 2);
      expect(y.stats!.samples, 100);
    });

    test('keeps the error of a case that always failed', () {
      final merged = mergeRuns([
        report('a', {'x': null}),
        report('a', {'x': null}),
      ]);
      expect(merged.results.single.stats, isNull);
      expect(merged.results.single.error, 'x');
    });
  });

  test('runsMarkdown lists each run', () {
    final markdown = runsMarkdown({
      'a': [
        report('a', {'x': 10}),
        report('a', {'x': null}),
      ],
      'b': [
        report('b', {'x': 5}),
      ],
    });
    expect(markdown, contains('| x | 10.0 / エラー | 5.00 |'));
  });

  test('driveArguments passes the settings to the app', () {
    final options = RunBenchmarksOptions(
      root: Directory('/repo'),
      outDir: Directory('/out'),
      rounds: 3,
      iterationScale: 0.5,
    );
    expect(driveArguments(options, pixel), [
      'drive',
      '--profile',
      '--driver=test_driver/integration_test.dart',
      '--target=integration_test/benchmark_test.dart',
      '-d',
      'ABC123',
      '--dart-define=BENCH_DEVICE=Pixel 8',
      '--dart-define=BENCH_ROUNDS=3',
      '--dart-define=BENCH_ITERATION_SCALE=0.5',
    ]);
  });

  group('runBenchmarks with a fake flutter', () {
    late Directory temp;
    late Directory root;
    late File fakeFlutter;
    late File fakeXcrun;
    late File devices;
    late File calls;
    late File builds;
    late File xcrunCalls;

    setUp(() {
      temp = Directory.systemTemp.createTempSync('run_benchmarks_test');
      root = Directory('${temp.path}/repo');
      for (final app in RunBenchmarksOptions.defaultApps) {
        File('${root.path}/apps/$app/ios/Runner.xcodeproj/project.pbxproj')
          ..createSync(recursive: true)
          ..writeAsStringSync('''
PRODUCT_BUNDLE_IDENTIFIER = com.example.$app;
PRODUCT_BUNDLE_IDENTIFIER = com.example.$app.RunnerTests;
''');
        // The reports the fake device apps save.
        File('${temp.path}/reports/$app.json')
          ..createSync(recursive: true)
          ..writeAsStringSync(
            jsonEncode(
              report(app, {'getGreeting': app == 'method_channel' ? 40 : 4}).toJson()
                ..remove('device'),
            ),
          );
      }
      calls = File('${temp.path}/calls.txt');
      builds = File('${temp.path}/builds.txt');
      xcrunCalls = File('${temp.path}/xcrun.txt');
      devices = File('${temp.path}/devices.json')
        ..writeAsStringSync('''
[{"name": "Pixel 8", "id": "ABC123", "isSupported": true,
  "targetPlatform": "android-arm64", "emulator": false},
 {"name": "sdk gphone64", "id": "emulator-5554", "isSupported": true,
  "targetPlatform": "android-x64", "emulator": true}]
''');
      fakeFlutter = File('${temp.path}/flutter')
        ..writeAsStringSync('''
#!/usr/bin/env bash
if [ "\$1" = devices ]; then
  echo 'Checking devices...'
  cat '${devices.path}'
  exit 0
fi
app=\$(basename "\$PWD")
if [ "\$1" = build ]; then
  echo "\$app \$*" >> '${builds.path}'
  [ -n "\$FAIL_BUILD" ] && exit 1
  mkdir -p build/ios/iphoneos/Runner.app
  exit 0
fi
echo "\$app \$*" >> '${calls.path}'
echo "driving \$app"
if [ "\$app" = native_interop ] && [ -n "\$FAIL_NATIVE" ]; then
  echo 'boom' >&2
  exit 1
fi
mkdir -p build
echo "{\\"benchmark\\": \$(cat '${temp.path}/reports/'\$app.json)}" \\
  > "build/benchmark_\$app.json"
''');
      // devicectl on a device whose apps save their report a moment after
      // launch: the first copy after a launch finds nothing.
      final device = '${temp.path}/device';
      fakeXcrun = File('${temp.path}/xcrun')
        ..writeAsStringSync('''
#!/usr/bin/env bash
echo "\$*" >> '${xcrunCalls.path}'
[ "\$1 \$2" = 'devicectl device' ] || exit 64
shift 2
case "\$1 \$2" in
  'uninstall app')
    [ -d '$device/'\$6 ] || { echo 'not installed' >&2; exit 1; }
    rm -rf '$device/'\$6 ;;
  'install app')
    [ -d "\$5" ] || exit 1 ;;
  'process launch')
    [ -n "\$LOCKED" ] && { echo 'device is locked' >&2; exit 1; }
    bundle=\$6
    app=\${bundle#com.example.}
    mkdir -p '$device/'\$bundle/Documents
    cp '${temp.path}/reports/'\$app.json \\
      '$device/'\$bundle/Documents/benchmark_\$app.json
    touch '$device/'\$bundle.pending ;;
  'copy from')
    while [ \$# -gt 0 ]; do
      case "\$1" in
        --domain-identifier) id=\$2 ;;
        --source) source=\$2 ;;
        --destination) destination=\$2 ;;
      esac
      shift
    done
    if [ -f '$device/'\$id.pending ]; then
      rm '$device/'\$id.pending
      exit 1
    fi
    cp '$device/'\$id/\$source "\$destination" ;;
  *) exit 64 ;;
esac
''');
      for (final file in [fakeFlutter, fakeXcrun]) {
        Process.runSync('chmod', ['+x', file.path]);
      }
    });

    tearDown(() => temp.deleteSync(recursive: true));

    RunBenchmarksOptions options({List<String> deviceIds = const []}) =>
        RunBenchmarksOptions(
          root: root,
          outDir: Directory('${temp.path}/out'),
          flutter: fakeFlutter.path,
          xcrun: fakeXcrun.path,
          deviceIds: deviceIds,
          runs: 2,
          pollInterval: const Duration(milliseconds: 10),
        );

    test('runs both apps alternately on physical devices', () async {
      final log = StringBuffer();
      final code = await runBenchmarks(options(), log: log);
      expect(code, 0, reason: '$log');

      final driven = calls.readAsLinesSync().map((l) => l.split(' ').first);
      expect(driven, [
        'method_channel',
        'native_interop',
        'native_interop',
        'method_channel',
      ]);
      expect(calls.readAsLinesSync().first, contains('-d ABC123'));
      expect(calls.readAsStringSync(), isNot(contains('emulator-5554')));

      final deviceDir = '${temp.path}/out/${pixel.slug}';
      for (final name in [
        'method_channel_run1.json',
        'native_interop_run2.json',
        'native_interop_run1.log',
      ]) {
        expect(File('$deviceDir/$name').existsSync(), isTrue, reason: name);
      }
      final summary = File('${temp.path}/out/summary.md').readAsStringSync();
      expect(summary, contains('## Pixel 8'));
      expect(summary, contains('| getGreeting |'));
      expect(summary, contains('| 0.10 |'));
      expect(summary, contains('40.0 / 40.0'));
      expect(summary, isNot(contains('### 失敗')));
    });

    test('reports failed runs and exits with 1', () async {
      final log = StringBuffer();
      final code = await runBenchmarks(
        RunBenchmarksOptions(
          root: root,
          outDir: Directory('${temp.path}/out'),
          flutter: 'env',
          runs: 1,
        ),
        log: log,
      );
      // `env devices --machine` fails: no device list.
      expect(code, 2);

      final failing = File('${temp.path}/failing')
        ..writeAsStringSync(
          '#!/usr/bin/env bash\nFAIL_NATIVE=1 exec "${fakeFlutter.path}" "\$@"\n',
        );
      Process.runSync('chmod', ['+x', failing.path]);
      final code2 = await runBenchmarks(
        RunBenchmarksOptions(
          root: root,
          outDir: Directory('${temp.path}/out'),
          flutter: failing.path,
          runs: 1,
        ),
        log: log,
      );
      expect(code2, 1);
      final summary = File('${temp.path}/out/summary.md').readAsStringSync();
      expect(summary, contains('### 失敗'));
      expect(summary, contains('native_interop 1 回目: flutter drive exited'));
      expect(
        File('${temp.path}/out/${pixel.slug}/native_interop_run1.log')
            .readAsStringSync(),
        contains('boom'),
      );
    });

    /// [executable] with the environment variable [variable] set.
    String withEnv(File executable, String variable) {
      final wrapper = File('${executable.path}_$variable')
        ..writeAsStringSync(
          '#!/usr/bin/env bash\n$variable=1 exec "${executable.path}" "\$@"\n',
        );
      Process.runSync('chmod', ['+x', wrapper.path]);
      return wrapper.path;
    }

    void addIphone() => devices.writeAsStringSync('''
[{"name": "Pixel 8", "id": "ABC123", "isSupported": true,
  "targetPlatform": "android-arm64", "emulator": false},
 {"name": "iPhone", "id": "00008030-0001", "isSupported": true,
  "targetPlatform": "ios", "emulator": false}]
''');

    test('runs iOS devices with devicectl', () async {
      addIphone();
      final log = StringBuffer();
      final code = await runBenchmarks(
        options(deviceIds: ['00008030-0001']),
        log: log,
      );
      expect(code, 0, reason: '$log');

      // Built once per app, never driven.
      expect(builds.readAsLinesSync(), [
        'method_channel build ios --profile --target=lib/benchmark_main.dart',
        'native_interop build ios --profile --target=lib/benchmark_main.dart',
      ]);
      expect(calls.existsSync(), isFalse);

      final xcrun = xcrunCalls.readAsLinesSync();
      expect(xcrun.first, startsWith('devicectl device uninstall app'));
      expect(
        xcrun.where((l) => l.startsWith('devicectl device process launch')),
        hasLength(4),
      );
      expect(
        xcrun.firstWhere((l) => l.startsWith('devicectl device install')),
        'devicectl device install app --device 00008030-0001 '
        '${root.path}/apps/method_channel/build/ios/iphoneos/Runner.app',
      );
      expect(
        xcrun.firstWhere((l) => l.contains('copy from')),
        contains(
          '--domain-type appDataContainer '
          '--domain-identifier com.example.method_channel --user mobile '
          '--source Documents/benchmark_method_channel.json',
        ),
      );

      final deviceDir = '${temp.path}/out/iPhone_00008030-0001';
      final copied = BenchReport.fromJson(
        jsonDecode(
          File('$deviceDir/native_interop_run2.json').readAsStringSync(),
        ) as Map<String, Object?>,
      );
      expect(copied.device, 'iPhone');
      expect(copied.app, 'native_interop');
      final summary = File('${temp.path}/out/summary.md').readAsStringSync();
      expect(summary, contains('## iPhone'));
      expect(summary, contains('| 0.10 |'));
      expect(summary, isNot(contains('### 失敗')));
    });

    test('reports a locked iOS device', () async {
      addIphone();
      final log = StringBuffer();
      final code = await runBenchmarks(
        RunBenchmarksOptions(
          root: root,
          outDir: Directory('${temp.path}/out'),
          flutter: fakeFlutter.path,
          xcrun: withEnv(fakeXcrun, 'LOCKED'),
          deviceIds: ['00008030-0001'],
          runs: 1,
          pollInterval: const Duration(milliseconds: 10),
        ),
        log: log,
      );
      expect(code, 1);
      final summary = File('${temp.path}/out/summary.md').readAsStringSync();
      expect(summary, contains('devicectl launch exited with 1'));
      expect(
        File('${temp.path}/out/iPhone_00008030-0001/method_channel_run1.log')
            .readAsStringSync(),
        contains('device is locked'),
      );
    });

    test('reports a failed iOS build for every run of the app', () async {
      addIphone();
      final code = await runBenchmarks(
        RunBenchmarksOptions(
          root: root,
          outDir: Directory('${temp.path}/out'),
          flutter: withEnv(fakeFlutter, 'FAIL_BUILD'),
          xcrun: fakeXcrun.path,
          deviceIds: ['00008030-0001'],
          runs: 2,
        ),
        log: StringBuffer(),
      );
      expect(code, 1);
      expect(builds.readAsLinesSync(), hasLength(2));
      expect(xcrunCalls.existsSync(), isFalse);
      final summary = File('${temp.path}/out/summary.md').readAsStringSync();
      expect(
        'flutter build ios exited with 1'.allMatches(summary),
        hasLength(4),
      );
    });

    test('refuses debug mode on iOS devices', () async {
      addIphone();
      final log = StringBuffer();
      final code = await runBenchmarks(
        RunBenchmarksOptions(
          root: root,
          outDir: Directory('${temp.path}/out'),
          flutter: fakeFlutter.path,
          deviceIds: ['00008030-0001'],
          mode: 'debug',
        ),
        log: log,
      );
      expect(code, 2);
      expect('$log', contains('use --mode profile'));
    });

    test('rejects a device that is not connected', () async {
      final log = StringBuffer();
      final code = await runBenchmarks(options(deviceIds: ['nope']), log: log);
      expect(code, 2);
      expect('$log', contains('Not connected: nope'));
      expect(calls.existsSync(), isFalse);
    });

    test('dry run prints the commands only', () async {
      final dry = StringBuffer();
      await runBenchmarks(
        RunBenchmarksOptions(
          root: root,
          outDir: Directory('${temp.path}/dry'),
          flutter: fakeFlutter.path,
          deviceIds: ['ABC123'],
          dryRun: true,
        ),
        log: dry,
      );
      expect('$dry', contains('flutter drive --profile'));

      addIphone();
      final dryIos = StringBuffer();
      await runBenchmarks(
        RunBenchmarksOptions(
          root: root,
          outDir: Directory('${temp.path}/dry'),
          flutter: fakeFlutter.path,
          deviceIds: ['00008030-0001'],
          dryRun: true,
        ),
        log: dryIos,
      );
      expect('$dryIos', contains('build ios --profile'));
      expect('$dryIos', contains('xcrun devicectl device process launch'));
      expect(builds.existsSync(), isFalse);
      expect(calls.existsSync(), isFalse);
      expect(Directory('${temp.path}/dry').existsSync(), isFalse);
    });
  });
}
