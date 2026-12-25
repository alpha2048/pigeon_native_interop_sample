import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    appDirectory: './',
    dartOut: 'lib/generated/greeting.g.dart',
    kotlinOut:
        'android/app/src/main/kotlin/com/example/pigeon_native_interop_sample/Greeting.g.kt',
    kotlinOptions: KotlinOptions(
      package: 'com.example.pigeon_native_interop_sample',
      useJni: true,
    ),
    swiftOut: 'ios/Runner/Greeting.g.swift',
    swiftOptions: SwiftOptions(useFfi: true, ffiModuleName: 'Runner'),
  ),
)
@HostApi()
abstract class GreetingApi {
  String getGreeting();

  void saveDataSync(String value);

  @async
  void saveDataAsync(String value);
}
