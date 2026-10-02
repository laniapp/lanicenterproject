import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TokenStorage {
  TokenStorage({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  final FlutterSecureStorage _storage;

  static const _accessKey = 'lani_admin_access';
  static const _deviceKey = 'lani_admin_device_id';

  Future<void> saveToken(String accessToken) async {
    await _storage.write(key: _accessKey, value: accessToken);
    // Clear legacy prefs copy if present.
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_accessKey);
    } catch (_) {}
  }

  Future<String?> get accessToken async {
    final secure = await _storage.read(key: _accessKey);
    if (secure != null && secure.isNotEmpty) return secure;
    // Migrate from SharedPreferences fallback.
    try {
      final prefs = await SharedPreferences.getInstance();
      final legacy = prefs.getString(_accessKey);
      if (legacy != null && legacy.isNotEmpty) {
        await _storage.write(key: _accessKey, value: legacy);
        await prefs.remove(_accessKey);
        return legacy;
      }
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
    final existing = await _storage.read(key: _deviceKey);
    if (existing != null && existing.isNotEmpty) return existing;
    // Prefer legacy prefs device id so OTP abuse keys stay stable.
    try {
      final prefs = await SharedPreferences.getInstance();
      final legacy = prefs.getString(_deviceKey);
      if (legacy != null && legacy.isNotEmpty) {
        await _storage.write(key: _deviceKey, value: legacy);
        return legacy;
      }
    } catch (_) {}
    final id =
        'a_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}_${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
    await _storage.write(key: _deviceKey, value: id);
    return id;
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
