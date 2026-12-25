import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'benchmark/benchmark_page.dart';
import 'benchmark/run_benchmark.dart';
import 'greeting_client.dart';

/// The preferences key on the Flutter side. Native code uses
/// `flutter.savedData`, because the plugin adds the `flutter.` prefix.
const savedDataKey = 'savedData';

/// The app shell shared by the sample apps.
class GreetingApp extends StatelessWidget {
  const GreetingApp({
    super.key,
    required this.title,
    required this.createClient,
    this.benchmark,
    this.seedColor = Colors.deepPurple,
  });

  /// Shown in the app bar, to tell the apps apart.
  final String title;

  /// Creates the client lazily, after Flutter has started.
  final GreetingClient Function() createClient;

  /// Adds a button that opens the [BenchmarkPage], if given.
  final BenchTarget? benchmark;

  final Color seedColor;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: title,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: seedColor),
      useMaterial3: true,
    ),
    home: GreetingHomePage(
      title: title,
      createClient: createClient,
      benchmark: benchmark,
    ),
  );
}

/// Five buttons that save and read [savedDataKey] from Flutter and native code.
class GreetingHomePage extends StatefulWidget {
  const GreetingHomePage({
    super.key,
    required this.title,
    required this.createClient,
    this.benchmark,
  });

  final String title;
  final GreetingClient Function() createClient;
  final BenchTarget? benchmark;

  @override
  State<GreetingHomePage> createState() => _GreetingHomePageState();
}

class _GreetingHomePageState extends State<GreetingHomePage> {
  // Create after Flutter/JNI startup, not during Dart plugin registration.
  late final GreetingClient _client = widget.createClient();

  void _showToast(String message) {
    Fluttertoast.showToast(
      msg: message,
      toastLength: Toast.LENGTH_LONG,
      gravity: ToastGravity.BOTTOM,
      timeInSecForIosWeb: 3,
      backgroundColor: Colors.blueGrey,
      textColor: Colors.white,
      fontSize: 18,
    );
  }

  String _newValue() => '保存日: ${DateTime.now().toIso8601String()}';

  Future<void> _saveFlutter() async {
    final value = _newValue();
    // Intentionally legacy SharedPreferences, matching the original KMP app.
    // SharedPreferencesAsync defaults to DataStore on Android instead.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(savedDataKey, value);
    _showToast('Flutterで保存: $value');
  }

  Future<void> _readNative() async {
    try {
      final result = await _client.getGreeting();
      _showToast('ネイティブで読出し: $result');
    } on PlatformException catch (error) {
      _showToast('ネイティブで読出しエラー: $error');
    }
  }

  Future<void> _readFlutter() async {
    final prefs = await SharedPreferences.getInstance();
    // Native writes bypass the Dart-side cache.
    await prefs.reload();
    final value = prefs.getString(savedDataKey) ?? 'データなし';
    _showToast('Flutterで読出し: $value');
  }

  Future<void> _saveNative({required bool asynchronous}) async {
    final mode = asynchronous ? '非同期' : '同期';
    final value = _newValue();
    try {
      if (asynchronous) {
        await _client.saveDataAsync(value);
      } else {
        await _client.saveDataSync(value);
      }
      _showToast('ネイティブで保存（$mode）: $value');
    } on PlatformException catch (error) {
      _showToast('ネイティブで保存エラー（$mode）: $error');
    }
  }

  Widget _button(String label, VoidCallback onPressed) => ElevatedButton(
    onPressed: onPressed,
    child: Text(label, style: Theme.of(context).textTheme.bodyLarge),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      backgroundColor: Theme.of(context).colorScheme.inversePrimary,
      title: Text(widget.title),
      actions: [
        if (widget.benchmark case final target?)
          IconButton(
            icon: const Icon(Icons.speed),
            tooltip: 'ベンチマーク',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => BenchmarkPage(target: target),
              ),
            ),
          ),
      ],
    ),
    body: Center(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 16,
            children: [
              _button('Flutterで保存', _saveFlutter),
              _button('ネイティブで読出し', _readNative),
              _button('Flutterで読出し', _readFlutter),
              _button('ネイティブで保存（同期）', () => _saveNative(asynchronous: false)),
              _button('ネイティブで保存（非同期）', () => _saveNative(asynchronous: true)),
            ],
          ),
        ),
      ),
    ),
  );
}
