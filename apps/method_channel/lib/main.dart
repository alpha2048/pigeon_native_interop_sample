import 'package:flutter/material.dart';
import 'package:interop_shared/benchmark.dart';
import 'package:interop_shared/interop_shared.dart';

import 'generated/greeting.g.dart';

void main() => runApp(const MyApp());

/// Measures the app's API through Pigeon 28.1.0 Platform Channels (BasicMessageChannel).
final benchTarget = BenchTarget(
  app: 'method_channel',
  transport: 'Platform Channel (Pigeon 28.1.0)',
  createClient: MethodChannelGreetingClient.new,
);

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) => GreetingApp(
    title: 'Pigeon Method Channel',
    createClient: MethodChannelGreetingClient.new,
    benchmark: benchTarget,
    seedColor: Colors.teal,
  );
}

/// Calls the Pigeon 28 API through BasicMessageChannel.
class MethodChannelGreetingClient implements GreetingClient {
  MethodChannelGreetingClient();

  final GreetingApi _api = GreetingApi();

  @override
  Future<String> getGreeting() => _api.getGreeting();

  // Runs synchronously on the platform thread, but Dart always awaits a reply.
  @override
  Future<void> saveDataSync(String value) => _api.saveDataSync(value);

  // @async generates Kotlin suspend / Swift async on the platform side.
  @override
  Future<void> saveDataAsync(String value) => _api.saveDataAsync(value);
}
