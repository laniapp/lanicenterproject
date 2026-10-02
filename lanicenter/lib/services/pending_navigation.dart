// File: lib/services/pending_navigation.dart
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Post-OTP / post-auth deep-link target (`?next=/checkout`).
class PendingNavigation {
  PendingNavigation._();

  static const _key = 'pending_nav_next';

  /// Only allow in-app relative paths (no scheme, no //).
  static String? sanitize(String? raw) {
    final n = (raw ?? '').trim();
    if (n.isEmpty) return null;
    if (!n.startsWith('/') || n.startsWith('//')) return null;
    if (n.contains('://')) return null;
    return n.length > 300 ? n.substring(0, 300) : n;
  }

  static Future<void> saveFromUri(Uri uri) async {
    final next = sanitize(uri.queryParameters['next']);
    if (next == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, next);
  }

  static Future<void> save(String? path) async {
    final next = sanitize(path);
    if (next == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, next);
  }

  static Future<String?> peek() async {
    final prefs = await SharedPreferences.getInstance();
    return sanitize(prefs.getString(_key));
  }

  static Future<String?> take() async {
    final prefs = await SharedPreferences.getInstance();
    final v = sanitize(prefs.getString(_key));
    await prefs.remove(_key);
    return v;
  }

  /// Call after successful OTP / login.
  static Future<bool> goIfPending(BuildContext context) async {
    final next = await take();
    if (next == null || !context.mounted) return false;
    context.go(next);
    return true;
  }
}
