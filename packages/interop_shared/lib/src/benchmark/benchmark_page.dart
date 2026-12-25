import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'report.dart';
import 'run_benchmark.dart';
import 'runner.dart';

/// Runs the benchmark of [target] and shows the results.
class BenchmarkPage extends StatefulWidget {
  const BenchmarkPage({
    super.key,
    required this.target,
    this.config = const BenchConfig(),
    this.autoStart = false,
    this.onReport,
  });

  final BenchTarget target;
  final BenchConfig config;

  /// Starts the benchmark after the first frame.
  final bool autoStart;

  /// Called with the finished report; the returned text is shown below the
  /// results.
  final Future<String> Function(BenchReport report)? onReport;

  @override
  State<BenchmarkPage> createState() => _BenchmarkPageState();
}

class _BenchmarkPageState extends State<BenchmarkPage> {
  bool _running = false;
  int _done = 0;
  int _total = 0;
  String? _current;
  BenchReport? _report;
  String? _message;

  @override
  void initState() {
    super.initState();
    if (widget.autoStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _run());
    }
  }

  Future<void> _run() async {
    setState(() {
      _running = true;
      _report = null;
      _message = null;
    });
    final report = await runBenchmark(
      widget.target,
      config: widget.config,
      onProgress: (done, total, current) {
        if (!mounted) return;
        setState(() {
          _done = done;
          _total = total;
          _current = current;
        });
      },
    );
    // One line, so it can be picked from `flutter run` / logcat output.
    debugPrint('BENCHMARK_JSON ${jsonEncode(report.toJson())}');
    String? message;
    if (widget.onReport case final onReport?) {
      try {
        message = await onReport(report);
      } on Object catch (e) {
        message = '結果を保存できませんでした: $e';
      }
      debugPrint(message);
    }
    if (!mounted) return;
    setState(() {
      _running = false;
      _report = report;
      _message = message;
    });
  }

  Future<void> _copy(String label, String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$labelをコピーしました')));
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: const Text('ベンチマーク'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.target.transport,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (kDebugMode)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'debugモードの数値は比較に使えません。'
                  'profileまたはreleaseモードで実行してください。',
                  style: TextStyle(color: Colors.red),
                ),
              ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _running ? null : _run,
              child: const Text('計測を開始'),
            ),
            if (_running) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(
                value: _total == 0 ? null : _done / _total,
              ),
              const SizedBox(height: 8),
              Text('計測中: ${_current ?? ''}（${_done + 1}/$_total）'),
            ],
            if (report != null) ...[
              const SizedBox(height: 16),
              Text(
                '${report.platform} ${report.osVersion} / ${report.buildMode}',
              ),
              const SizedBox(height: 8),
              if (_message case final message?) ...[
                Text(message),
                const SizedBox(height: 8),
              ],
              _ResultTable(report: report),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: () => _copy('JSON', jsonEncode(report.toJson())),
                    child: const Text('JSONをコピー'),
                  ),
                  OutlinedButton(
                    onPressed: () => _copy('Markdown', report.toMarkdown()),
                    child: const Text('Markdownをコピー'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ResultTable extends StatelessWidget {
  const _ResultTable({required this.report});

  final BenchReport report;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: DataTable(
      columns: const [
        DataColumn(label: Text('ケース')),
        DataColumn(label: Text('中央値 µs'), numeric: true),
        DataColumn(label: Text('p95 µs'), numeric: true),
        DataColumn(label: Text('ops/s'), numeric: true),
      ],
      rows: [
        for (final result in report.results)
          DataRow(
            cells: switch (result.stats) {
              final s? => [
                DataCell(Text(result.id)),
                DataCell(Text(s.medianUs.toStringAsFixed(2))),
                DataCell(Text(s.p95Us.toStringAsFixed(2))),
                DataCell(Text(result.opsPerSec?.toStringAsFixed(0) ?? '-')),
              ],
              null => [
                DataCell(Text(result.id)),
                DataCell(Text('エラー: ${result.error}')),
                const DataCell(Text('')),
                const DataCell(Text('')),
              ],
            },
          ),
      ],
    ),
  );
}
