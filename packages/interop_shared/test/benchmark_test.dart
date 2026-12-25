import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:interop_shared/benchmark.dart';
import 'package:interop_shared/interop_shared.dart';

/// Stores the value like the native side and counts every call.
class FakeGreetingClient implements GreetingClient {
  int calls = 0;
  String saved = '';

  /// Drops saves, so the read-back check fails.
  bool brokenSave = false;

  @override
  Future<String> getGreeting() async {
    calls++;
    return 'Hello, Fake 1! with data: $saved';
  }

  @override
  Future<void> saveDataSync(String value) async {
    calls++;
    if (!brokenSave) saved = value;
  }

  @override
  Future<void> saveDataAsync(String value) async {
    calls++;
    if (!brokenSave) saved = value;
  }
}

BenchTarget fakeTarget(FakeGreetingClient client) => BenchTarget(
  app: 'fake',
  transport: 'Fake transport',
  createClient: () => client,
);

void main() {
  group('stats', () {
    test('percentiles interpolate between ranks', () {
      final sorted = [for (var i = 1; i <= 101; i++) i.toDouble()];
      expect(percentile(sorted, 0), 1);
      expect(percentile(sorted, 50), 51);
      expect(percentile(sorted, 95), 96);
      expect(percentile(sorted, 100), 101);
      expect(percentile([1, 2], 50), 1.5);
    });

    test('summarizes unsorted samples', () {
      final stats = BenchStats.of([5, 1, 3, 2, 4]);
      expect(stats.samples, 5);
      expect(stats.medianUs, 3);
      expect(stats.meanUs, 3);
      expect(stats.minUs, 1);
      expect(stats.maxUs, 5);
      expect(() => BenchStats.of([]), throwsArgumentError);
    });
  });

  group('greeting cases', () {
    test('measure the three API methods', () {
      expect([
        for (final c in greetingBenchCases(FakeGreetingClient())) c.id,
      ], greetingCaseIds);
      expect(greetingCaseIds, ['getGreeting', 'saveDataSync', 'saveDataAsync']);
    });

    test('save cases store the kind of value the save buttons do', () async {
      final client = FakeGreetingClient();
      final cases = greetingBenchCases(client);
      await cases[1].run();
      expect(client.saved, startsWith('保存日: '));
      for (final c in cases) {
        await c.verify!();
      }
    });
  });

  group('runner', () {
    const config = BenchConfig(warmup: 3, rounds: 2, iterationScale: 0.01);

    test('measures every case and counts calls', () async {
      final client = FakeGreetingClient();
      final cases = greetingBenchCases(client);
      final progress = <int>[];
      final results = await const BenchRunner(config: config)
          .runAll(cases, onProgress: (done, total, _) => progress.add(done));

      expect(progress, [0, 1, 2, 3]);
      expect([for (final r in results) r.id], greetingCaseIds);
      // verify (getGreeting: 1 call, saves: save + read back) + warmup +
      // measured rounds.
      var expectedCalls = 0;
      for (final (i, result) in results.indexed) {
        expect(result.error, isNull, reason: result.id);
        final iterations = config.iterationsOf(cases[i]);
        expect(result.iterations, iterations);
        expect(result.stats!.samples, iterations * 2);
        expect(result.opsPerSec, greaterThan(0));
        final verifyCalls = i == 0 ? 1 : 2;
        final warmup = iterations < 3 ? iterations : 3;
        expectedCalls += verifyCalls + warmup + iterations * 2;
      }
      expect(client.calls, expectedCalls);
    });

    test('reports a failing verification without stopping', () async {
      final client = FakeGreetingClient()..brokenSave = true;
      final results = await const BenchRunner(config: config)
          .runAll(greetingBenchCases(client));
      expect(results.first.stats, isNotNull, reason: 'getGreeting still runs');
      expect(
        [
          for (final r in results)
            if (r.error != null) r.id,
        ],
        ['saveDataSync', 'saveDataAsync'],
      );
    });
  });

  group('report', () {
    BenchReport report(String transport, double scale) => BenchReport(
      app: transport,
      transport: transport,
      platform: 'android',
      osVersion: '16',
      buildMode: 'profile',
      timestamp: DateTime.utc(2026, 12, 20),
      config: const BenchConfig().toJson(),
      results: [
        BenchCaseResult(
          id: 'getGreeting',
          iterations: 1000,
          rounds: 5,
          stats: BenchStats.of([1 * scale, 2 * scale, 3 * scale]),
          opsPerSec: 500000 / scale,
        ),
        const BenchCaseResult(
          id: 'saveDataSync',
          iterations: 1000,
          rounds: 5,
          error: 'broken',
        ),
      ],
    );

    test('round-trips through JSON and flutter drive output', () {
      final original = report('A', 1);
      final json = jsonDecode(jsonEncode(original.toJson())) as Map;
      final decoded = BenchReport.fromAnyJson(Map<String, Object?>.from(json));
      expect(jsonEncode(decoded.toJson()), jsonEncode(original.toJson()));
      final driveOutput = {'benchmark': json};
      expect(
        jsonEncode(BenchReport.fromAnyJson(driveOutput).toJson()),
        jsonEncode(original.toJson()),
      );
    });

    test('compares medians against the first report', () {
      final table = compareReportsMarkdown([report('A', 1), report('B', 4)]);
      expect(
        table,
        contains('| ケース | A 中央値 µs (p95) | B 中央値 µs (p95) | B/A |'),
      );
      expect(
        table,
        contains('| getGreeting | 2.00 (2.90) | 8.00 (11.6) | 4.00 |'),
      );
      expect(table, contains('| saveDataSync | - | - | - |'));
    });

    test('formats one report', () {
      final table = report('A', 1).toMarkdown();
      expect(table, contains('| getGreeting | 2.00 | 2.90 | 2.98 | 500000 |'));
      expect(table, contains('| saveDataSync | エラー: broken | | | |'));
    });
  });

  testWidgets('benchmark page runs the cases and shows results', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: BenchmarkPage(
          target: fakeTarget(FakeGreetingClient()),
          config: const BenchConfig(
            warmup: 1,
            rounds: 1,
            iterationScale: 0.001,
          ),
        ),
      ),
    );
    expect(find.text('Fake transport'), findsOneWidget);
    await tester.tap(find.text('計測を開始'));
    for (var i = 0; i < 500 && find.text('JSONをコピー').evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(find.text('JSONをコピー'), findsOneWidget);
    for (final id in greetingCaseIds) {
      expect(find.text(id), findsOneWidget, reason: id);
    }
  });

  testWidgets('auto-start page runs at once and hands over the report', (
    tester,
  ) async {
    BenchReport? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: BenchmarkPage(
          target: fakeTarget(FakeGreetingClient()),
          config: const BenchConfig(
            warmup: 1,
            rounds: 1,
            iterationScale: 0.001,
          ),
          autoStart: true,
          onReport: (report) async {
            saved = report;
            return '結果を保存しました: test';
          },
        ),
      ),
    );
    for (var i = 0; i < 500 && saved == null; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    await tester.pump();
    expect(saved?.app, 'fake');
    expect(find.text('結果を保存しました: test'), findsOneWidget);
  });

  test('saveBenchReport writes the whole report', () async {
    final dir = Directory.systemTemp.createTempSync('bench_report');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/Documents/benchmark_fake.json');
    final report = BenchReport(
      app: 'fake',
      transport: 'Fake transport',
      platform: 'ios',
      osVersion: '26',
      buildMode: 'profile',
      timestamp: DateTime.utc(2026),
      config: const BenchConfig().toJson(),
      results: const [],
    );
    await saveBenchReport(report, file);
    expect(File('${file.path}.part').existsSync(), isFalse);
    final read = BenchReport.fromJson(
      jsonDecode(file.readAsStringSync()) as Map<String, Object?>,
    );
    expect(read.app, 'fake');
  });
}
