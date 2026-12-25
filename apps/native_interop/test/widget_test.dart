import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pigeon_native_interop_sample/main.dart';

void main() {
  // Button behavior is covered by packages/interop_shared; the native calls
  // are covered by integration_test/greeting_test.dart on a device.
  testWidgets('shows the Native Interop app', (tester) async {
    await tester.pumpWidget(const MyApp());
    expect(find.text('Pigeon Native Interop'), findsOneWidget);
    expect(find.byType(ElevatedButton), findsNWidgets(5));
    expect(find.byTooltip('ベンチマーク'), findsOneWidget);
  });
}
