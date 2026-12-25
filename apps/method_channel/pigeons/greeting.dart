// Generated with Pigeon 28.1.0: run `dart run bin/generate.dart` in
// tools/pigeon_v28. The workspace resolves Pigeon 30 for apps/native_interop,
// so this app does not depend on pigeon itself.
// ignore_for_file: depend_on_referenced_packages
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartPackageName: 'pigeon_method_channel_sample',
    dartOut: 'lib/generated/greeting.g.dart',
    kotlinOut:
        'android/app/src/main/kotlin/com/example/pigeon_method_channel_sample/Greeting.g.kt',
    kotlinOptions: KotlinOptions(
      package: 'com.example.pigeon_method_channel_sample',
    ),
    swiftOut: 'ios/Runner/Greeting.g.swift',
  ),
)
@HostApi()
abstract class GreetingApi {
  String getGreeting();

  void saveDataSync(String value);

  @async
  void saveDataAsync(String value);
}
