import 'package:flutter/material.dart';
import 'package:interop_shared/benchmark.dart';
import 'package:interop_shared/interop_shared.dart';

import 'generated/greeting.g.dart';

void main() => runApp(const MyApp());

/// Measures the app's API through Pigeon 30 Native Interop (Kotlin JNI / Swift FFI).
final benchTarget = BenchTarget(
  app: 'native_interop',
  transport: 'Native Interop (Pigeon 30.0.0)',
  createClient: NativeInteropGreetingClient.new,
);

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) => GreetingApp(
    title: 'Pigeon Native Interop',
    createClient: NativeInteropGreetingClient.new,
    benchmark: benchTarget,
  );
}

/// Calls the Pigeon 30 API through Kotlin JNI / Swift FFI.
class NativeInteropGreetingClient implements GreetingClient {
  NativeInteropGreetingClient();

  final GreetingApi _api = GreetingApi.createWithNativeInteropApi();

  @override
  Future<String> getGreeting() => _api.getGreeting();

  // The generated Future wrapper calls the native method synchronously.
  @override
  Future<void> saveDataSync(String value) => _api.saveDataSync(value);

  // @async generates Kotlin suspend / Swift async, awaited over JNI / FFI.
  @override
  Future<void> saveDataAsync(String value) => _api.saveDataAsync(value);
}
