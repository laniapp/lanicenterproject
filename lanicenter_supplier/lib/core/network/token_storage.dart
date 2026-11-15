import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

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
    if (await _writeSecure(_accessKey, accessToken)) return;
    if (!kDebugMode) {
      throw StateError('The session could not be saved.');
    }
    await _writePrivate(_accessKey, accessToken);
  }

  Future<String?> get accessToken async {
    final secure = await _readSecure(_accessKey);
    if (secure != null && secure.isNotEmpty) return secure;
    if (!kDebugMode) return null;
    return _readPrivate(_accessKey);
  }

  Future<String> deviceId() async {
    final existing = await _readSecure(_deviceKey);
    if (existing != null && existing.isNotEmpty) return existing;
    if (kDebugMode) {
      final saved = await _readPrivate(_deviceKey);
      if (saved != null && saved.isNotEmpty) return saved;
    }
    final id =
        'f_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}_${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
    if (!await _writeSecure(_deviceKey, id)) {
      if (!kDebugMode) return id;
      await _writePrivate(_deviceKey, id);
    }
    return id;
  }

  /// Stable device id for QA device smokes (`adb --es lani_qa_device …`).
  Future<void> seedDeviceId(String id) async {
    final trimmed = id.trim();
    if (trimmed.isEmpty) return;
    if (!await _writeSecure(_deviceKey, trimmed) && kDebugMode) {
      await _writePrivate(_deviceKey, trimmed);
    }
  }

  Future<void> clear() async {
    try {
      await _storage.delete(key: _accessKey);
    } on PlatformException {
      // The debug Mac build has no keychain entitlement.
    }
    final file = await _privateFile(_accessKey);
    if (file.existsSync()) await file.delete();
  }

  Future<String?> _readSecure(String key) async {
    try {
      return await _storage.read(key: key);
    } on PlatformException {
      return null;
    }
  }

  Future<bool> _writeSecure(String key, String value) async {
    try {
      await _storage.write(key: key, value: value);
      return true;
    } on PlatformException {
      return false;
    }
  }

  Future<File> _privateFile(String name) async {
    final dir = await getApplicationSupportDirectory();
    final folder = Directory('${dir.path}/session');
    if (!folder.existsSync()) folder.createSync(recursive: true);
    return File('${folder.path}/$name');
  }

  Future<void> _writePrivate(String name, String value) async {
    final file = await _privateFile(name);
    await file.writeAsString(value, flush: true);
    if (Platform.isMacOS || Platform.isLinux) {
      try {
        await Process.run('chmod', ['600', file.path]);
      } on ProcessException {
        // A sandboxed Mac build cannot spawn chmod. The file stays in the app container.
      }
    }
  }

  Future<String?> _readPrivate(String name) async {
    final file = await _privateFile(name);
    if (!file.existsSync()) return null;
    final value = (await file.readAsString()).trim();
    return value.isEmpty ? null : value;
  }
}
