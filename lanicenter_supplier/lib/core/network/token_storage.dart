import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class TokenStorage {
  TokenStorage({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
              // Data-protection keychain. The login keychain asks for the
              // Mac password on every new debug signature.
              mOptions: MacOsOptions(
                accountName: 'com.lanicenter.supplier.session',
                useDataProtectionKeyChain: true,
              ),
            );

  final FlutterSecureStorage _storage;

  static const _accessKey = 'lani_supplier_access';
  static const _deviceKey = 'lani_supplier_device_id';

  Future<void> saveToken(String accessToken) async {
    await _storage.write(key: _accessKey, value: accessToken);
  }

  Future<String?> get accessToken => _storage.read(key: _accessKey);

  Future<String> deviceId() async {
    final existing = await _storage.read(key: _deviceKey);
    if (existing != null && existing.isNotEmpty) return existing;
    final id =
        'f_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}_${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
    await _storage.write(key: _deviceKey, value: id);
    return id;
  }

  /// Stable device id for QA device smokes (`adb --es lani_qa_device …`).
  Future<void> seedDeviceId(String id) async {
    final trimmed = id.trim();
    if (trimmed.isEmpty) return;
    await _storage.write(key: _deviceKey, value: trimmed);
  }

  Future<void> clear() async {
    await _storage.delete(key: _accessKey);
    // Keep device id across logout so trusted-device recognition still works.
  }
}
