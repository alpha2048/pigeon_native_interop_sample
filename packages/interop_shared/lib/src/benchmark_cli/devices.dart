import 'dart:convert';

/// A device from `flutter devices --machine`.
class BenchDevice {
  const BenchDevice({
    required this.id,
    required this.name,
    required this.platform,
    required this.emulator,
    this.sdk,
  });

  final String id;
  final String name;

  /// `android` or `ios`.
  final String platform;
  final bool emulator;

  /// For example `Android 16 (API 36)`.
  final String? sdk;

  /// A file-system-safe name, for example `Pixel_8_1A2B3C`.
  String get slug => '${name}_$id'.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_');

  @override
  String toString() =>
      '$name ($id, $platform${emulator ? ', emulator' : ''}'
      '${sdk == null ? '' : ', $sdk'})';
}

/// Android and iOS devices in the output of `flutter devices --machine`.
List<BenchDevice> parseFlutterDevices(String machineJson) {
  // Flutter may print notices before the JSON array.
  final start = machineJson.indexOf('[');
  if (start < 0) return const [];
  final list = jsonDecode(machineJson.substring(start)) as List;
  return [
    for (final entry in list.cast<Map<String, Object?>>())
      if (_platformOf(entry['targetPlatform'] as String?) case final platform?)
        if (entry['isSupported'] != false)
          BenchDevice(
            id: entry['id']! as String,
            name: entry['name']! as String,
            platform: platform,
            emulator: entry['emulator'] == true,
            sdk: entry['sdk'] as String?,
          ),
  ];
}

String? _platformOf(String? targetPlatform) => switch (targetPlatform) {
  final p? when p.startsWith('android') => 'android',
  'ios' => 'ios',
  _ => null,
};
