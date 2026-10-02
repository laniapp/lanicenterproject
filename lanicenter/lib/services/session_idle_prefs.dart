// File: lib/services/session_idle_prefs.dart
import 'package:shared_preferences/shared_preferences.dart';

/// Idle auto-lock minutes. `0` = off.
class SessionIdlePrefs {
  static const _key = 'lani_idle_lock_minutes_v1';
  static const defaults = [0, 5, 15, 30];

  Future<int> get minutes async {
    final prefs = await SharedPreferences.getInstance();
    final v = prefs.getInt(_key) ?? 0;
    return defaults.contains(v) ? v : 0;
  }

  Future<void> setMinutes(int minutes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_key, defaults.contains(minutes) ? minutes : 0);
  }
}
