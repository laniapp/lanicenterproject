import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lanicenter/models/buyer.dart';

/// Persists buyer profile fields on-device; refreshed from `/me` on sync.
///
/// Profile JSON (name / phone / email) lives in [FlutterSecureStorage], not
/// plain SharedPreferences. Avatar bytes stay in the app documents directory.
class BuyerProfileCache {
  BuyerProfileCache({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  final FlutterSecureStorage _storage;

  static const _profileKey = 'lani_buyer_profile_v1';
  static const _avatarFileName = 'buyer_avatar.jpg';

  Future<File> avatarFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$_avatarFileName');
  }

  Future<Buyer?> load() async {
    // Prefer encrypted storage; migrate any legacy SharedPreferences copy once.
    var raw = await _storage.read(key: _profileKey);
    if (raw == null || raw.trim().isEmpty) {
      raw = await _migrateFromPrefs();
    }
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      return Buyer.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<String?> _migrateFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final legacy = prefs.getString(_profileKey);
      if (legacy == null || legacy.trim().isEmpty) return null;
      await _storage.write(key: _profileKey, value: legacy);
      await prefs.remove(_profileKey);
      return legacy;
    } catch (_) {
      return null;
    }
  }

  Future<void> save(Buyer buyer, {List<int>? avatarBytes}) async {
    var next = buyer;
    if (avatarBytes != null && avatarBytes.isNotEmpty) {
      final file = await avatarFile();
      await file.writeAsBytes(avatarBytes, flush: true);
      next = buyer.copyWith(localAvatarPath: file.path);
    }
    await _storage.write(
      key: _profileKey,
      value: jsonEncode(next.toJson()),
    );
    // Drop any leftover plaintext cache from older builds.
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_profileKey);
    } catch (e) {
      debugPrint('[profile-cache] prefs migrate remove failed: $e');
    }
  }

  Future<void> clear() async {
    await _storage.delete(key: _profileKey);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_profileKey);
    } catch (e) {
      debugPrint('[profile-cache] prefs clear failed: $e');
    }
    try {
      final file = await avatarFile();
      if (await file.exists()) await file.delete();
    } catch (e) {
      debugPrint('[profile-cache] avatar delete failed: $e');
    }
  }

  /// Keep offline avatar when server avatar URL changes unless bytes replaced.
  Buyer mergeWithCachedAvatar(Buyer remote, Buyer? cached) {
    if (cached == null) return remote;
    final local = cached.localAvatarPath?.trim() ?? '';
    if (local.isEmpty) return remote;
    final path = local.startsWith('file://')
        ? local.replaceFirst('file://', '')
        : local;
    if (!File(path).existsSync()) return remote;
    if (cached.avatarUrl == remote.avatarUrl || remote.avatarUrl.isEmpty) {
      return remote.copyWith(localAvatarPath: path);
    }
    return remote;
  }
}
