// File: test/auth_refresh_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:lanicenter/core/network/token_storage.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// In-memory fake for secure storage (no platform channel).
class _MemStore extends FlutterSecureStorage {
  _MemStore() : super();
  final map = <String, String>{};

  @override
  Future<void> write({
    required String key,
    required String? value,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WindowsOptions? wOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
  }) async {
    if (value == null) {
      map.remove(key);
    } else {
      map[key] = value;
    }
  }

  @override
  Future<String?> read({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WindowsOptions? wOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
  }) async =>
      map[key];

  @override
  Future<void> delete({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WindowsOptions? wOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
  }) async {
    map.remove(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('TokenStorage save/read/clear for refresh flow', () async {
    final mem = _MemStore();
    final tokens = TokenStorage(storage: mem);

    await tokens.saveTokens(
      accessToken: 'access-1',
      refreshToken: 'refresh-1',
    );
    expect(await tokens.accessToken, 'access-1');
    expect(await tokens.refreshToken, 'refresh-1');

    // Simulate refresh rotation
    await tokens.saveTokens(
      accessToken: 'access-2',
      refreshToken: 'refresh-2',
    );
    expect(await tokens.accessToken, 'access-2');
    expect(await tokens.refreshToken, 'refresh-2');

    await tokens.clear();
    expect(await tokens.accessToken, isNull);
    expect(await tokens.refreshToken, isNull);
  });
}
