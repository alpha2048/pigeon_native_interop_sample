// Runs both benchmark apps on connected devices (`flutter drive`, or
// `devicectl` on iOS devices) and writes a comparison summary.
// See docs/benchmark.md.
//
// From the repository root:
//   dart run packages/interop_shared/bin/run_benchmarks.dart [options]
import 'dart:io';
import 'dart:isolate';

import 'package:args/args.dart';
import 'package:interop_shared/benchmark_cli.dart';

Future<void> main(List<String> arguments) async {
  final parser = ArgParser()
    ..addMultiOption(
      'device',
      abbr: 'd',
      help:
          'Device id (repeatable). Default: every connected physical '
          'Android / iOS device.',
    )
    ..addOption('runs', abbr: 'n', defaultsTo: '3', help: 'Runs per app.')
    ..addMultiOption(
      'app',
      defaultsTo: RunBenchmarksOptions.defaultApps,
      allowed: RunBenchmarksOptions.defaultApps,
      help: 'Apps to run; the first is the baseline.',
    )
    ..addOption(
      'mode',
      defaultsTo: 'profile',
      allowed: ['profile', 'debug'],
      help: 'Use debug only to check that it works.',
    )
    ..addOption('rounds', help: 'Measured rounds per case (app default: 5).')
    ..addOption(
      'iteration-scale',
      help: 'Multiplies the calls per round, e.g. 0.1 for a quick check.',
    )
    ..addFlag(
      'emulators',
      negatable: false,
      help: 'Also pick emulators and simulators when no -d is given.',
    )
    ..addOption(
      'out',
      help: 'Output directory. Default: benchmark_results/<timestamp>.',
    )
    ..addOption('flutter', defaultsTo: 'flutter', help: 'flutter executable.')
    ..addOption(
      'xcrun',
      defaultsTo: 'xcrun',
      help: 'xcrun executable, for devicectl (iOS devices).',
    )
    ..addOption(
      'ios-timeout',
      defaultsTo: '30',
      help: 'Minutes to wait for the report of one run on an iOS device.',
    )
    ..addOption('root', help: 'Repository root. Default: found from here.')
    ..addFlag(
      'dry-run',
      negatable: false,
      help: 'Print the commands without running them.',
    )
    ..addFlag('help', abbr: 'h', negatable: false);

  final ArgResults args;
  try {
    args = parser.parse(arguments);
  } on FormatException catch (e) {
    stderr
      ..writeln(e.message)
      ..writeln(parser.usage);
    exit(64);
  }
  if (args.flag('help')) {
    stdout
      ..writeln('dart run packages/interop_shared/bin/run_benchmarks.dart')
      ..writeln(parser.usage);
    return;
  }

  // package:interop_shared/ is <root>/packages/interop_shared/lib/.
  final libDir = await Isolate.resolvePackageUri(
    Uri.parse('package:interop_shared/'),
  );
  final root = args.option('root') != null
      ? Directory(args.option('root')!).absolute
      : Directory.fromUri(libDir!).absolute.parent.parent.parent;
  final stamp = DateTime.now()
      .toIso8601String()
      .split('.')
      .first
      .replaceAll(':', '-');
  final options = RunBenchmarksOptions(
    root: root,
    outDir: Directory(
      args.option('out') ?? '${root.path}/benchmark_results/$stamp',
    ).absolute,
    flutter: args.option('flutter')!,
    deviceIds: args.multiOption('device'),
    apps: args.multiOption('app'),
    runs: int.parse(args.option('runs')!),
    mode: args.option('mode')!,
    rounds: args.option('rounds') == null
        ? null
        : int.parse(args.option('rounds')!),
    iterationScale: args.option('iteration-scale') == null
        ? null
        : double.parse(args.option('iteration-scale')!),
    includeEmulators: args.flag('emulators'),
    dryRun: args.flag('dry-run'),
    xcrun: args.option('xcrun')!,
    iosTimeout: Duration(minutes: int.parse(args.option('ios-timeout')!)),
  );
  exitCode = await runBenchmarks(options);
}
