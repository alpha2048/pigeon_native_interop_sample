import '../greeting_client.dart';
import 'bench_case.dart';

/// The measured [GreetingClient] methods, in order.
const greetingCaseIds = ['getGreeting', 'saveDataSync', 'saveDataAsync'];

/// The cases for the app's own API, called through the same [GreetingClient]
/// the app's buttons use.
///
/// The save cases store the same kind of value as the save buttons, and make
/// fewer calls.
List<BenchCase> greetingBenchCases(GreetingClient client) {
  final value = '保存日: ${DateTime.now().toIso8601String()}';
  Future<void> expectSaved() async {
    final greeting = await client.getGreeting();
    if (!greeting.endsWith(value)) {
      throw StateError('saved value not read back: $greeting');
    }
  }

  return [
    BenchCase(
      id: 'getGreeting',
      iterations: 1000,
      run: client.getGreeting,
      verify: () async {
        final greeting = await client.getGreeting();
        if (!greeting.startsWith('Hello, ')) {
          throw StateError('unexpected greeting: $greeting');
        }
      },
    ),
    BenchCase(
      id: 'saveDataSync',
      iterations: 200,
      run: () => client.saveDataSync(value),
      verify: () async {
        await client.saveDataSync(value);
        await expectSaved();
      },
    ),
    BenchCase(
      id: 'saveDataAsync',
      iterations: 200,
      run: () => client.saveDataAsync(value),
      verify: () async {
        await client.saveDataAsync(value);
        await expectSaved();
      },
    ),
  ];
}
