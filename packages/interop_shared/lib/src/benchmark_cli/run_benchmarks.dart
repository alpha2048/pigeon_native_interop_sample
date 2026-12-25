import 'dart:convert';
import 'dart:io';

import '../benchmark/report.dart';
import 'aggregate.dart';
import 'devices.dart';

/// Settings of an automated benchmark run.
class RunBenchmarksOptions {
  const RunBenchmarksOptions({
    required this.root,
    required this.outDir,
    this.flutter = 'flutter',
    this.deviceIds = const [],
    this.apps = defaultApps,
    this.runs = 3,
    this.mode = 'profile',
    this.rounds,
    this.iterationScale,
    this.includeEmulators = false,
    this.dryRun = false,
    this.xcrun = 'xcrun',
    this.iosTimeout = const Duration(minutes: 30),
    this.pollInterval = const Duration(seconds: 5),
  });

  /// The apps under `apps/`. The first one is the baseline of the tables.
  static const defaultApps = ['method_channel', 'native_interop'];

  /// The repository root (the workspace root).
  final Directory root;

  /// Where reports, logs and `summary.md` are written.
  final Directory outDir;

  /// The `flutter` executable.
  final String flutter;

  /// Devices to use; if empty, all connected physical Android / iOS devices
  /// (and emulators with [includeEmulators]).
  final List<String> deviceIds;
  final List<String> apps;

  /// How often each app runs on each device.
  final int runs;

  /// `profile` (for results) or `debug` (only to check that it works).
  final String mode;

  /// Passed to the app as `BENCH_ROUNDS` / `BENCH_ITERATION_SCALE`.
  final int? rounds;
  final double? iterationScale;

  /// Whether to pick emulators and simulators when no device is given.
  final bool includeEmulators;

  /// Prints the commands without running them.
  final bool dryRun;

  /// The `xcrun` executable, for `devicectl` (iOS devices).
  final String xcrun;

  /// How long to wait for the report of one run on an iOS device.
  final Duration iosTimeout;

  /// How often to look for the report on an iOS device.
  final Duration pollInterval;
}

/// Whether [device] is measured with `devicectl` instead of `flutter drive`.
///
/// `flutter drive` needs the host to find the app's Dart VM service, which
/// often fails on iOS devices; the app then waits, paused, on a white screen.
/// On iOS devices the runner builds `lib/benchmark_main.dart`, which measures
/// at launch and saves the report in the app, and copies the report back.
bool usesDevicectl(BenchDevice device) =>
    device.platform == 'ios' && !device.emulator;

/// The outcome of one benchmark run of one app.
class DriveOutcome {
  const DriveOutcome({
    required this.device,
    required this.app,
    required this.run,
    required this.elapsed,
    this.report,
    this.failure,
  });

  final BenchDevice device;
  final String app;
  final int run;
  final Duration elapsed;
  final BenchReport? report;
  final String? failure;
}

/// Runs the benchmark of every app on every device [RunBenchmarksOptions.runs]
/// times, alternating the app order, and writes `summary.md`.
///
/// Returns the process exit code: 0 if every run produced a report.
Future<int> runBenchmarks(
  RunBenchmarksOptions options, {
  StringSink? log,
}) async {
  final out = log ?? stdout;
  final devices = await _selectDevices(options, out);
  if (devices == null) return 2;

  final total = devices.length * options.runs * options.apps.length;
  final outcomes = <DriveOutcome>[];
  final iosBuilds = <String, Future<String?>>{};
  var step = 0;
  for (final device in devices) {
    final deviceDir = Directory('${options.outDir.path}/${device.slug}');
    for (var run = 1; run <= options.runs; run++) {
      for (final app in appOrder(options.apps, run)) {
        out.writeln(
          '[${++step}/$total] ${device.name} / $app / '
          'run $run',
        );
        final outcome = usesDevicectl(device)
            ? await _runOnIosDevice(
                options,
                device,
                app,
                run,
                deviceDir,
                out,
                iosBuilds.putIfAbsent(app, () => _buildIos(options, app, out)),
              )
            : await _drive(options, device, app, run, deviceDir, out);
        if (outcome == null) continue; // dry run
        outcomes.add(outcome);
        out.writeln(
          outcome.failure == null
              ? '  ok (${_seconds(outcome.elapsed)})'
              : '  failed: ${outcome.failure}',
        );
      }
    }
  }
  if (options.dryRun) return 0;

  final summary = summaryMarkdown(options, devices, outcomes);
  options.outDir.createSync(recursive: true);
  final summaryFile = File('${options.outDir.path}/summary.md')
    ..writeAsStringSync(summary);
  out
    ..writeln()
    ..writeln(summary)
    ..writeln('Wrote ${summaryFile.path}');
  return outcomes.every((o) => o.failure == null) ? 0 : 1;
}

Future<List<BenchDevice>?> _selectDevices(
  RunBenchmarksOptions options,
  StringSink out,
) async {
  final result = await Process.run(options.flutter, [
    'devices',
    '--machine',
  ], runInShell: Platform.isWindows);
  if (result.exitCode != 0 && !options.dryRun) {
    out.writeln('flutter devices failed:\n${result.stderr}');
    return null;
  }
  final connected = result.exitCode == 0
      ? parseFlutterDevices(result.stdout as String)
      : <BenchDevice>[];
  final List<BenchDevice> devices;
  if (options.deviceIds.isEmpty) {
    devices = [
      for (final d in connected)
        if (options.includeEmulators || !d.emulator) d,
    ];
  } else {
    final missing = options.deviceIds.where(
      (id) => !connected.any((d) => d.id == id),
    );
    if (options.dryRun) {
      // Devices that are not connected are shown as if they were Android.
      connected.addAll([
        for (final id in missing)
          BenchDevice(id: id, name: id, platform: 'unknown', emulator: false),
      ]);
    } else if (missing.isNotEmpty) {
      out.writeln('Not connected: ${missing.join(', ')}');
      _listDevices(connected, out);
      return null;
    }
    devices = [
      for (final id in options.deviceIds)
        connected.firstWhere((d) => d.id == id),
    ];
  }
  if (devices.isEmpty) {
    out.writeln(
      'No Android / iOS device found. Connect a physical device, or pass '
      '-d <device-id>${options.includeEmulators ? '' : ' or --emulators'}.',
    );
    _listDevices(connected, out);
    return null;
  }
  for (final device in devices) {
    out.writeln('Device: $device');
    if (usesDevicectl(device)) {
      out.writeln(
        '  iOS device: builds lib/benchmark_main.dart and runs it with '
        'devicectl.',
      );
      if (options.mode == 'debug') {
        out.writeln(
          '  Debug builds do not start on iOS devices without a debugger; '
          'use --mode profile.',
        );
        return null;
      }
    }
    if (device.emulator && options.mode == 'profile') {
      out.writeln(
        '  Emulators and simulators do not support profile mode; use '
        '--mode debug only to check that the benchmark works.',
      );
    }
  }
  return devices;
}

void _listDevices(List<BenchDevice> devices, StringSink out) {
  if (devices.isEmpty) return;
  out.writeln('Connected Android / iOS devices:');
  for (final d in devices) {
    out.writeln('  $d');
  }
}

/// The `flutter drive` arguments for one run.
List<String> driveArguments(RunBenchmarksOptions options, BenchDevice device) =>
    [
      'drive',
      '--${options.mode}',
      '--driver=test_driver/integration_test.dart',
      '--target=integration_test/benchmark_test.dart',
      '-d',
      device.id,
      '--dart-define=BENCH_DEVICE=${device.name}',
      ..._benchDefines(options),
    ];

/// The `--dart-define`s with the benchmark settings.
List<String> _benchDefines(RunBenchmarksOptions options) => [
  if (options.rounds case final rounds?) '--dart-define=BENCH_ROUNDS=$rounds',
  if (options.iterationScale case final scale?)
    '--dart-define=BENCH_ITERATION_SCALE=$scale',
];

/// The `flutter build ios` arguments for the iOS device runs.
List<String> iosBuildArguments(RunBenchmarksOptions options) => [
  'build',
  'ios',
  '--${options.mode}',
  '--target=lib/benchmark_main.dart',
  ..._benchDefines(options),
];

/// The app's bundle identifier, from its Xcode project.
String? iosBundleId(Directory appDir) {
  final project = File('${appDir.path}/ios/Runner.xcodeproj/project.pbxproj');
  if (!project.existsSync()) return null;
  final ids = RegExp(r'PRODUCT_BUNDLE_IDENTIFIER = "?([^";]+)"?;')
      .allMatches(project.readAsStringSync())
      .map((m) => m.group(1)!)
      .where((id) => !id.endsWith('.RunnerTests'));
  return ids.firstOrNull;
}

/// Builds the iOS app of [app]; returns the failure, or null.
Future<String?> _buildIos(
  RunBenchmarksOptions options,
  String app,
  StringSink out,
) async {
  final appDir = Directory('${options.root.path}/apps/$app');
  final arguments = iosBuildArguments(options);
  if (options.dryRun) {
    out.writeln(
      '  (cd ${appDir.path} && ${options.flutter} ${arguments.join(' ')})',
    );
    return null;
  }
  out.writeln('  Building $app for iOS devices...');
  options.outDir.createSync(recursive: true);
  final logFile = File('${options.outDir.path}/${app}_ios_build.log');
  final log = logFile.openWrite();
  try {
    final code = await _runLogged(
      options.flutter,
      arguments,
      log,
      workingDirectory: appDir.path,
    );
    return code == 0
        ? null
        : 'flutter build ios exited with $code, see ${logFile.path}';
  } finally {
    await log.close();
  }
}

/// Runs one benchmark on an iOS device with `devicectl`: reinstalls the
/// built app (which clears an old report), launches it and copies the
/// report once the app has saved it.
Future<DriveOutcome?> _runOnIosDevice(
  RunBenchmarksOptions options,
  BenchDevice device,
  String app,
  int run,
  Directory deviceDir,
  StringSink out,
  Future<String?> build,
) async {
  final appDir = Directory('${options.root.path}/apps/$app');
  final bundleId = iosBundleId(appDir);
  final appBundle = '${appDir.path}/build/ios/iphoneos/Runner.app';
  final reportCopy = File('${deviceDir.path}/${app}_run$run.json');
  // xcrun devicectl device <subcommand> --device <id> <rest>
  List<String> devicectl(String subcommand, List<String> rest) => [
    'devicectl',
    'device',
    ...subcommand.split(' '),
    '--device',
    device.id,
    ...rest,
  ];
  final commands = <String, List<String>>{
    'uninstall': devicectl('uninstall app', ['$bundleId']),
    'install': devicectl('install app', [appBundle]),
    'launch': devicectl('process launch', [
      '--terminate-existing',
      '$bundleId',
    ]),
    'copy': devicectl('copy from', [
      '--domain-type',
      'appDataContainer',
      '--domain-identifier',
      '$bundleId',
      '--user',
      'mobile',
      '--source',
      'Documents/benchmark_$app.json',
      '--destination',
      reportCopy.path,
    ]),
  };
  final buildFailure = await build;
  if (options.dryRun) {
    for (final command in commands.values) {
      out.writeln('  ${options.xcrun} ${command.join(' ')}');
    }
    return null;
  }

  final stopwatch = Stopwatch()..start();
  DriveOutcome outcome({BenchReport? report, String? failure}) => DriveOutcome(
    device: device,
    app: app,
    run: run,
    elapsed: stopwatch.elapsed,
    report: report,
    failure: failure,
  );
  if (buildFailure != null) return outcome(failure: buildFailure);
  if (bundleId == null) {
    return outcome(failure: 'no bundle identifier in ${appDir.path}/ios');
  }

  deviceDir.createSync(recursive: true);
  if (reportCopy.existsSync()) reportCopy.deleteSync();
  final logFile = File('${deviceDir.path}/${app}_run$run.log');
  final log = logFile.openWrite();
  Future<int> xcrun(String step) =>
      _runLogged(options.xcrun, commands[step]!, log);
  try {
    // Uninstalling fails when the app is not installed; that is fine.
    await xcrun('uninstall');
    for (final step in ['install', 'launch']) {
      final code = await xcrun(step);
      if (code != 0) {
        return outcome(
          failure:
              'devicectl $step exited with $code (is the device unlocked?), '
              'see ${logFile.path}',
        );
      }
    }
    out.writeln('  measuring on the device...');
    var nextNote = const Duration(minutes: 1);
    while (stopwatch.elapsed < options.iosTimeout) {
      await Future<void>.delayed(options.pollInterval);
      if (await xcrun('copy') == 0 && reportCopy.existsSync()) {
        final json =
            jsonDecode(reportCopy.readAsStringSync()) as Map<String, Object?>;
        // The app does not know the device name; record it here.
        json['device'] = device.name;
        reportCopy.writeAsStringSync(
          const JsonEncoder.withIndent('  ').convert(json),
        );
        return outcome(report: BenchReport.fromJson(json));
      }
      if (stopwatch.elapsed >= nextNote) {
        out.writeln('  still measuring (${_seconds(stopwatch.elapsed)})');
        nextNote += const Duration(minutes: 1);
      }
    }
    return outcome(
      failure:
          'no report after ${options.iosTimeout.inMinutes} minutes, '
          'see ${logFile.path}',
    );
  } finally {
    await log.close();
  }
}

/// Runs [executable] with its output written to [log]; returns the exit code.
Future<int> _runLogged(
  String executable,
  List<String> arguments,
  IOSink log, {
  String? workingDirectory,
}) async {
  log.writeln('\$ $executable ${arguments.join(' ')}');
  final process = await Process.start(
    executable,
    arguments,
    workingDirectory: workingDirectory,
    runInShell: Platform.isWindows,
  );
  await Future.wait([
    process.stdout.forEach(log.add),
    process.stderr.forEach(log.add),
  ]);
  final code = await process.exitCode;
  log.writeln('(exit $code)');
  return code;
}

Future<DriveOutcome?> _drive(
  RunBenchmarksOptions options,
  BenchDevice device,
  String app,
  int run,
  Directory deviceDir,
  StringSink out,
) async {
  final appDir = Directory('${options.root.path}/apps/$app');
  final arguments = driveArguments(options, device);
  if (options.dryRun) {
    out.writeln(
      '  (cd ${appDir.path} && ${options.flutter} ${arguments.join(' ')})',
    );
    return null;
  }
  deviceDir.createSync(recursive: true);
  final reportFile = File('${appDir.path}/build/benchmark_$app.json');
  if (reportFile.existsSync()) reportFile.deleteSync();

  final logFile = File('${deviceDir.path}/${app}_run$run.log');
  final logSink = logFile.openWrite();
  final stopwatch = Stopwatch()..start();
  final int exitCode;
  try {
    exitCode = await _runLogged(
      options.flutter,
      arguments,
      logSink,
      workingDirectory: appDir.path,
    );
  } finally {
    await logSink.close();
  }
  stopwatch.stop();

  String? failure;
  BenchReport? report;
  if (exitCode != 0) {
    failure = 'flutter drive exited with $exitCode, see ${logFile.path}';
  }
  if (reportFile.existsSync()) {
    final copy = File('${deviceDir.path}/${app}_run$run.json');
    reportFile.copySync(copy.path);
    report = BenchReport.fromAnyJson(
      jsonDecode(copy.readAsStringSync()) as Map<String, Object?>,
    );
  } else {
    failure ??= 'no report written, see ${logFile.path}';
  }
  return DriveOutcome(
    device: device,
    app: app,
    run: run,
    elapsed: stopwatch.elapsed,
    report: report,
    failure: failure,
  );
}

/// The Markdown summary of all runs, one section per device.
String summaryMarkdown(
  RunBenchmarksOptions options,
  List<BenchDevice> devices,
  List<DriveOutcome> outcomes,
) {
  final buffer = StringBuffer()
    ..writeln('# ベンチマーク結果')
    ..writeln()
    ..writeln(
      '${options.mode} モード、端末ごとに各アプリ ${options.runs} 回 '
      '(${options.apps.join(' / ')} を交互に実行、計 ${outcomes.length} 回)。',
    )
    ..writeln(
      '各値は複数回の中央値。比の列は最初のアプリ (${options.apps.first}) '
      'を基準とする。',
    );
  for (final device in devices) {
    final runsByApp = <String, List<BenchReport>>{
      for (final app in options.apps)
        app: [
          for (final o in outcomes)
            if (o.device.id == device.id && o.app == app) ?o.report,
        ],
    };
    buffer
      ..writeln()
      ..writeln('## ${device.name}')
      ..writeln();
    final merged = [
      for (final runs in runsByApp.values)
        if (runs.isNotEmpty) mergeRuns(runs),
    ];
    if (merged.isEmpty) {
      buffer.writeln('結果なし。');
    } else {
      buffer
        ..writeln(compareReportsMarkdown(merged))
        ..writeln('### 各回の結果')
        ..writeln()
        ..writeln(
          runsMarkdown({
            for (final MapEntry(:key, :value) in runsByApp.entries)
              if (value.isNotEmpty) key: value,
          }),
        );
    }
    final failures = [
      for (final o in outcomes)
        if (o.device.id == device.id && o.failure != null) o,
    ];
    if (failures.isNotEmpty) {
      buffer
        ..writeln('### 失敗')
        ..writeln();
      for (final o in failures) {
        buffer.writeln('- ${o.app} ${o.run} 回目: ${o.failure}');
      }
    }
  }
  return buffer.toString();
}

String _seconds(Duration d) => '${(d.inMilliseconds / 1000).round()}s';
