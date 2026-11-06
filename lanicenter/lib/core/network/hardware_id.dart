import 'package:android_id/android_id.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _brokenAndroidId = '9774d56d682e549c';
Future<String?>? _cached;

String _clean(String raw) => raw.trim().replaceAll('{', '').replaceAll('}', '');

/// OS id the system gives this app. Null when the system does not share one.
Future<String?> hardwareHeader() {
  final existing = _cached;
  if (existing != null) return existing;
  final next = _load();
  _cached = next;
  return next.then((value) {
    if (value == null) _cached = null;
    return value;
  });
}

Future<String?> _load() async {
  try {
    final pair = await _read();
    if (pair == null) return null;
    return '${pair.$1}:${pair.$2}';
  } catch (_) {
    return null;
  }
}

Future<(String, String)?> _read() async {
  if (kIsWeb) {
    final prefs = await SharedPreferences.getInstance();
    var id = _clean(prefs.getString('lani_web_device_id') ?? '');
    if (id.length < 8) {
      final now = DateTime.now();
      id = 'w${now.microsecondsSinceEpoch.toRadixString(36)}${now.millisecondsSinceEpoch.toRadixString(36)}';
      await prefs.setString('lani_web_device_id', id);
    }
    return ('web', id);
  }
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      final id = _clean((await AndroidId().getId()) ?? '');
      if (id.length < 8 || id == _brokenAndroidId) return null;
      return ('android', id);
    case TargetPlatform.iOS:
      final id = _clean((await DeviceInfoPlugin().iosInfo).identifierForVendor ?? '');
      if (id.length < 8) return null;
      return ('ios', id);
    case TargetPlatform.macOS:
      final id = _clean((await DeviceInfoPlugin().macOsInfo).systemGUID ?? '');
      if (id.length < 8) return null;
      return ('macos', id);
    case TargetPlatform.windows:
      final id = _clean((await DeviceInfoPlugin().windowsInfo).deviceId);
      if (id.length < 8) return null;
      return ('windows', id);
    case TargetPlatform.linux:
      final id = _clean((await DeviceInfoPlugin().linuxInfo).machineId ?? '');
      if (id.length < 8) return null;
      return ('linux', id);
    default:
      return null;
  }
}
