// File: lib/core/network/token_storage.dart
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:lanicenter/services/app_functions_session.dart';

class TokenStorage {
  TokenStorage({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
              mOptions: MacOsOptions(
                accountName: 'com.lanicenter.buyer.session',
                useDataProtectionKeyChain: true,
              ),
            );

  final FlutterSecureStorage _storage;

  static const _accessKey = 'lani_buyer_access';
  static const _refreshKey = 'lani_buyer_refresh';
  static const _deviceKey = 'lani_buyer_device_id';

  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    await _storage.write(key: _accessKey, value: accessToken);
    await _storage.write(key: _refreshKey, value: refreshToken);
    await AppFunctionsSession.sync(accessToken: accessToken);
  }

  Future<String?> get accessToken => _storage.read(key: _accessKey);
  Future<String?> get refreshToken => _storage.read(key: _refreshKey);

  Future<String> deviceId() async {
    final existing = await _storage.read(key: _deviceKey);
    if (existing != null && existing.isNotEmpty) return existing;
    final id =
        'f_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}_${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
    await _storage.write(key: _deviceKey, value: id);
    return id;
  }

  Future<void> clear() async {
    await _storage.delete(key: _accessKey);
    await _storage.delete(key: _refreshKey);
    await AppFunctionsSession.clear();
    // Keep device id across logout for OTP daily abuse keys.
  }
}
