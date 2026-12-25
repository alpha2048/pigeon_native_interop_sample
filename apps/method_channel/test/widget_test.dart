import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pigeon_method_channel_sample/main.dart';

void main() {
  // Button behavior is covered by packages/interop_shared; the native calls
  // are covered by integration_test/greeting_test.dart on a device.
  testWidgets('shows the Method Channel app', (tester) async {
    await tester.pumpWidget(const MyApp());
    expect(find.text('Pigeon Method Channel'), findsOneWidget);
    expect(find.byType(ElevatedButton), findsNWidgets(5));
    expect(find.byTooltip('ベンチマーク'), findsOneWidget);
  });
}
