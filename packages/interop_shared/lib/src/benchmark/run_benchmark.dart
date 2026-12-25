import 'dart:io';

import 'package:flutter/foundation.dart';

import '../greeting_client.dart';
import 'greeting_cases.dart';
import 'report.dart';
import 'runner.dart';

/// Describes the app being measured.
class BenchTarget {
  const BenchTarget({
    required this.app,
    required this.transport,
    required this.createClient,
  });

  /// The app's directory name under `apps/`, for example `native_interop`.
  final String app;

  /// For example `Native Interop (Pigeon 30.0.0)`.
  final String transport;

  /// Creates the app's [GreetingClient] after Flutter has started (and the
  /// native APIs are registered).
  final GreetingClient Function() createClient;
}

/// `debug`, `profile` or `release`.
String get currentBuildMode => kReleaseMode
    ? 'release'
    : kProfileMode
    ? 'profile'
    : 'debug';

/// Measures the [greetingCaseIds] of [target] and describes the device.
Future<BenchReport> runBenchmark(
  BenchTarget target, {
  BenchConfig config = const BenchConfig(),
  String? device,
  BenchProgress? onProgress,
}) async {
  final timestamp = DateTime.now();
  final results = await BenchRunner(
    config: config,
  ).runAll(greetingBenchCases(target.createClient()), onProgress: onProgress);
  return BenchReport(
    app: target.app,
    transport: target.transport,
    platform: Platform.operatingSystem,
    osVersion: Platform.operatingSystemVersion,
    device: device,
    buildMode: currentBuildMode,
    timestamp: timestamp,
    config: config.toJson(),
    results: results,
  );
}
