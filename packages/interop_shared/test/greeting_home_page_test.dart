import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:interop_shared/interop_shared.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Keeps the saved value in memory, in place of the native code.
class FakeGreetingClient implements GreetingClient {
  final calls = <String>[];
  String? stored;
  bool fail = false;

  void _check() {
    if (fail) throw PlatformException(code: 'save-failed');
  }

  @override
  Future<String> getGreeting() async {
    calls.add('getGreeting');
    _check();
    return 'Hello, Fake 1! with data: ${stored ?? 'データなし'}';
  }

  @override
  Future<void> saveDataSync(String value) async {
    calls.add('saveDataSync');
    _check();
    stored = value;
  }

  @override
  Future<void> saveDataAsync(String value) async {
    calls.add('saveDataAsync');
    _check();
    stored = value;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const toastChannel = MethodChannel('PonnamKarthik/fluttertoast');
  late List<String> messages;
  late FakeGreetingClient client;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    messages = [];
    client = FakeGreetingClient();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(toastChannel, (call) async {
          if (call.method == 'showToast') {
            messages.add(call.arguments['msg'] as String);
          }
          return true;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(toastChannel, null);
  });

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
    // Let the Toast timer expire, so no timer is pending at the end.
    await tester.pump(const Duration(seconds: 4));
  }

  Future<void> pumpApp(WidgetTester tester) => tester.pumpWidget(
    GreetingApp(title: 'Test App', createClient: () => client),
  );

  testWidgets('shows the title and five buttons', (tester) async {
    await pumpApp(tester);
    expect(find.text('Test App'), findsOneWidget);
    expect(find.byType(ElevatedButton), findsNWidgets(5));
    for (final label in [
      'Flutterで保存',
      'ネイティブで読出し',
      'Flutterで読出し',
      'ネイティブで保存（同期）',
      'ネイティブで保存（非同期）',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(client.calls, isEmpty, reason: 'the client is used on demand');
  });

  testWidgets('saves and reads from Flutter', (tester) async {
    await pumpApp(tester);
    await tap(tester, 'Flutterで読出し');
    expect(messages.last, 'Flutterで読出し: データなし');

    await tap(tester, 'Flutterで保存');
    final saved = (await SharedPreferences.getInstance()).getString(
      savedDataKey,
    );
    expect(saved, startsWith('保存日: '));
    expect(DateTime.tryParse(saved!.substring('保存日: '.length)), isNotNull);
    expect(messages.last, 'Flutterで保存: $saved');

    await tap(tester, 'Flutterで読出し');
    expect(messages.last, 'Flutterで読出し: $saved');
  });

  for (final asynchronous in [false, true]) {
    final mode = asynchronous ? '非同期' : '同期';
    testWidgets('saves natively ($mode) and reads natively', (tester) async {
      await pumpApp(tester);
      await tap(tester, 'ネイティブで保存（$mode）');
      expect(client.calls, [asynchronous ? 'saveDataAsync' : 'saveDataSync']);
      final value = client.stored!;
      expect(value, startsWith('保存日: '));
      expect(messages.last, 'ネイティブで保存（$mode）: $value');

      await tap(tester, 'ネイティブで読出し');
      expect(messages.last, 'ネイティブで読出し: Hello, Fake 1! with data: $value');
    });

    testWidgets('shows native save errors ($mode)', (tester) async {
      client.fail = true;
      await pumpApp(tester);
      await tap(tester, 'ネイティブで保存（$mode）');
      expect(messages.last, startsWith('ネイティブで保存エラー（$mode）: '));
      expect(messages.last, contains('save-failed'));
    });
  }

  testWidgets('shows native read errors', (tester) async {
    client.fail = true;
    await pumpApp(tester);
    await tap(tester, 'ネイティブで読出し');
    expect(messages.last, startsWith('ネイティブで読出しエラー: '));
  });
}
