import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pigeon_native_interop_sample/generated/greeting.g.dart';
import 'package:pigeon_native_interop_sample/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final messages = <String>[];
  setUp(() {
    messages.clear();
    // Observe Toast text only. Preferences and Pigeon use the real native APIs.
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('PonnamKarthik/fluttertoast'),
      (call) async {
        if (call.method == 'showToast') {
          messages.add(call.arguments['msg'] as String);
        }
        return true;
      },
    );
  });
  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('PonnamKarthik/fluttertoast'),
      null,
    );
  });

  testWidgets('native interop reads the value written by Flutter', (
    tester,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('savedData');
    final api = GreetingApi.createWithNativeInteropApi();
    final empty = await api.getGreeting();
    expect(empty, endsWith('with data: ${Platform.isAndroid ? 'データなし' : ''}'));

    await tester.pumpWidget(const MyApp());
    await tester.tap(find.text('Flutterで保存'));
    await tester.pumpAndSettle();
    final saved = prefs.getString('savedData')!;
    final greeting = await api.getGreeting();
    expect(
      greeting,
      startsWith('Hello, ${Platform.isAndroid ? 'Android' : 'iOS'} '),
    );
    expect(greeting, endsWith('! with data: $saved'));

    await tester.tap(find.text('ネイティブで読出し'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    const updated = '保存日: 2026-11-14T12:34:56.000 日本語';
    await prefs.setString('savedData', updated);
    expect(await api.getGreeting(), endsWith('! with data: $updated'));
    // Restore a real save timestamp, leaving the app useful for manual testing.
    await tester.tap(find.text('Flutterで保存'));
    await tester.pumpAndSettle();
  });

  for (final asynchronous in [false, true]) {
    final mode = asynchronous ? '非同期' : '同期';
    testWidgets('native $mode save is visible through Flutter reload', (
      tester,
    ) async {
      final prefs = await SharedPreferences.getInstance();
      const oldValue = '保存日: old cached value';
      await prefs.setString('savedData', oldValue);
      final nativeApi = GreetingApiForNativeInterop.getInstance()!;
      final value = '保存日: 2026-11-14T12:34:56.000 日本語 $mode';
      if (asynchronous) {
        await nativeApi.saveDataAsync(value);
      } else {
        // This generated native interface returns void, not a Future.
        nativeApi.saveDataSync(value);
      }
      expect(prefs.getString('savedData'), oldValue);
      expect(nativeApi.getGreeting(), endsWith('! with data: $value'));

      await tester.pumpWidget(const MyApp());
      await tapAndWaitForToast(tester, 'Flutterで読出し', messages);
      expect(messages.last, 'Flutterで読出し: $value');
      expect(prefs.getString('savedData'), value);

      await tapAndWaitForToast(tester, 'ネイティブで保存（$mode）', messages);
      final saved = messages.last.substring('ネイティブで保存（$mode）: '.length);
      expect(saved, startsWith('保存日: '));
      expect(DateTime.tryParse(saved.substring('保存日: '.length)), isNotNull);
      expect(nativeApi.getGreeting(), endsWith('! with data: $saved'));
      await tapAndWaitForToast(tester, 'Flutterで読出し', messages);
      expect(messages.last, 'Flutterで読出し: $saved');
      expect(prefs.getString('savedData'), saved);
      expect(tester.takeException(), isNull);
    });
  }
}

Future<void> tapAndWaitForToast(
  WidgetTester tester,
  String button,
  List<String> messages,
) async {
  final count = messages.length;
  await tester.ensureVisible(find.text(button));
  await tester.tap(find.text(button));
  for (var i = 0; i < 100 && messages.length == count; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(
    messages.length,
    count + 1,
    reason: '$button must finish and display its result',
  );
}
