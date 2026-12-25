// Runs Pigeon 28.1.0 for apps/method_channel.
//
// Usage, from the repository root:
//   (cd tools/pigeon_v28 && dart run bin/generate.dart)
import 'dart:io';
import 'dart:isolate';

import 'package:pigeon/pigeon.dart';

Future<void> main(List<String> args) async {
  // Resolve the app from this package, wherever `dart run` was started.
  final toolRoot = (await Isolate.resolvePackageUri(
    Uri.parse('package:pigeon_v28_tool/'),
  ))!.resolve('..');
  Directory.current = toolRoot.resolve('../../apps/method_channel/').toFilePath();
  exit(await Pigeon.run(['--input', 'pigeons/greeting.dart', ...args]));
}
