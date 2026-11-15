import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TokenStorage {
  TokenStorage({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
              mOptions: MacOsOptions(
                accountName: 'com.lanicenter.ops.session',
                useDataProtectionKeyChain: true,
              ),
            );

  final FlutterSecureStorage _storage;

  static const _accessKey = 'lani_admin_access';
  static const _deviceKey = 'lani_admin_device_id';

  Future<void> saveToken(String accessToken) async {
    try {
      await _storage.write(key: _accessKey, value: accessToken);
    } catch (_) {}
    if (!kDebugMode) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_accessKey, accessToken);
    } catch (_) {}
  }

  Future<String?> get accessToken async {
    try {
      final secure = await _storage.read(key: _accessKey);
      if (secure != null && secure.isNotEmpty) return secure;
    } catch (_) {}
    if (!kDebugMode) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final legacy = prefs.getString(_accessKey);
      if (legacy != null && legacy.isNotEmpty) return legacy;
    } catch (_) {}
    return null;
  }

  Future<void> seedDeviceId(String id) async {
    final trimmed = id.trim();
    if (trimmed.isEmpty) return;
    await _storage.write(key: _deviceKey, value: trimmed);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_deviceKey, trimmed);
    } catch (_) {}
  }

  Future<String> deviceId() async {
    try {
      final existing = await _storage.read(key: _deviceKey);
      if (existing != null && existing.isNotEmpty) return existing;
    } catch (_) {}
    try {
      final prefs = await SharedPreferences.getInstance();
      final legacy = prefs.getString(_deviceKey);
      if (legacy != null && legacy.isNotEmpty) return legacy;
      final id =
          'a_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
      await prefs.setString(_deviceKey, id);
      return id;
    } catch (_) {
      return 'a_mac';
    }
  }

  Future<void> clear() async {
    await _storage.delete(key: _accessKey);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_accessKey);
    } catch (_) {}
    // Keep device id across logout for OTP daily abuse keys.
  }
}
