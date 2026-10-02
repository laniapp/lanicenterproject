import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// OEM / GMS probes for Huawei, Honor, and other no-GMS Android builds.
class DeviceCompat {
  DeviceCompat._();

  static const _channel = MethodChannel('lanicenter/device_compat');
  static bool? _hasGms;

  /// True when Google Play Services package is installed.
  /// On failure / non-Android, returns true so GMS paths still attempt soft-fail.
  static Future<bool> hasGooglePlayServices() async {
    if (kIsWeb) return false;
    if (_hasGms != null) return _hasGms!;
    try {
      final v = await _channel.invokeMethod<bool>('hasGooglePlayServices');
      _hasGms = v ?? true;
    } catch (_) {
      _hasGms = true;
    }
    return _hasGms!;
  }
}
