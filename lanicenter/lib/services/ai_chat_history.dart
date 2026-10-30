import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Local thread for the shopping assistant. Survives leaving the screen.
class AiChatHistory {
  static const _key = 'ai_assistant_thread_v1';
  static const _max = 40;

  static Future<List<Map<String, dynamic>>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> save(List<Map<String, dynamic>> turns) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = turns.length > _max ? turns.sublist(turns.length - _max) : turns;
    await prefs.setString(_key, jsonEncode(trimmed));
  }
}
