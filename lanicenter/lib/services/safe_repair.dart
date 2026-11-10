import 'package:shared_preferences/shared_preferences.dart';

/// Safe client repairs only — never mutates money/auth server state.
class SafeRepair {
  SafeRepair._();

  /// Clear non-auth local caches that commonly cause stale UI bugs.
  static Future<SafeRepairResult> clearStaleLocalState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final keys = prefs.getKeys().where((k) {
        final lower = k.toLowerCase();
        if (lower.contains('token') ||
            lower.contains('session') ||
            lower.contains('refresh') ||
            lower.contains('auth') ||
            lower.contains('secure')) {
          return false;
        }
        return lower.contains('cache') ||
            lower.contains('catalog') ||
            lower.contains('ai_chat') ||
            lower.contains('search');
      }).toList();
      for (final k in keys) {
        await prefs.remove(k);
      }
      return SafeRepairResult(ok: true, clearedKeys: keys.length);
    } catch (_) {
      return const SafeRepairResult(ok: false, clearedKeys: 0);
    }
  }
}

class SafeRepairResult {
  const SafeRepairResult({required this.ok, required this.clearedKeys});

  final bool ok;
  final int clearedKeys;
}
