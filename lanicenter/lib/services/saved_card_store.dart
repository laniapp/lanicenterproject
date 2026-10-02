// File: lib/services/saved_card_store.dart
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Device-local SuperQi card prefills.
///
/// Stores holder + PAN + expiry in encrypted storage for autofill next time.
/// Never stores CVC.
class SavedCardStore {
  static const _kHolder = 'lani_qi_card_holder_v1';
  static const _kPan = 'lani_qi_card_pan_v1';
  static const _kExpiry = 'lani_qi_card_expiry_v1';
  static const _kRemember = 'lani_qi_card_remember_v1';

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  Future<bool> get remember async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kRemember) ?? true;
  }

  Future<void> setRemember(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kRemember, value);
    if (!value) await clear();
  }

  Future<SavedCard?> load() async {
    if (!await remember) return null;
    final holder = (await _storage.read(key: _kHolder) ?? '').trim();
    final pan = (await _storage.read(key: _kPan) ?? '').replaceAll(RegExp(r'\D'), '');
    final expiry = (await _storage.read(key: _kExpiry) ?? '').trim();
    if (holder.isEmpty && pan.isEmpty && expiry.isEmpty) return null;
    return SavedCard(holder: holder, pan: pan, expiry: expiry);
  }

  Future<void> save({
    required String holder,
    required String pan,
    required String expiry,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kRemember, true);
    final cleanPan = pan.replaceAll(RegExp(r'\D'), '');
    await _storage.write(key: _kHolder, value: holder.trim());
    await _storage.write(key: _kPan, value: cleanPan);
    await _storage.write(key: _kExpiry, value: expiry.trim());
  }

  Future<void> clear() async {
    await _storage.delete(key: _kHolder);
    await _storage.delete(key: _kPan);
    await _storage.delete(key: _kExpiry);
  }
}

class SavedCard {
  const SavedCard({
    required this.holder,
    required this.pan,
    required this.expiry,
  });

  final String holder;
  final String pan;
  final String expiry;
}
