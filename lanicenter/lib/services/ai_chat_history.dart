import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class AiThreadMeta {
  AiThreadMeta({required this.id, required this.title, required this.updatedAt});

  final String id;
  final String title;
  final String updatedAt;
}

/// Several local assistant threads. The active one restores when the chat opens.
class AiChatHistory {
  static const _threadsKey = 'ai_assistant_threads_v2';
  static const _activeKey = 'ai_assistant_active_v2';
  static const _legacyKey = 'ai_assistant_thread_v1';
  static const _max = 40;

  static Future<String> activeId() async {
    final prefs = await SharedPreferences.getInstance();
    await _importLegacy(prefs);
    var id = prefs.getString(_activeKey);
    final all = _decode(prefs.getString(_threadsKey));
    if (id == null || !all.containsKey(id)) {
      id = DateTime.now().millisecondsSinceEpoch.toString();
      all[id] = {'title': '', 'updatedAt': DateTime.now().toIso8601String(), 'turns': <dynamic>[]};
      await prefs.setString(_threadsKey, jsonEncode(all));
      await prefs.setString(_activeKey, id);
    }
    return id;
  }

  static Future<List<AiThreadMeta>> list() async {
    final prefs = await SharedPreferences.getInstance();
    await _importLegacy(prefs);
    final all = _decode(prefs.getString(_threadsKey));
    final rows = all.entries.map((e) {
      final value = e.value;
      return AiThreadMeta(
        id: e.key,
        title: (value['title'] ?? '').toString(),
        updatedAt: (value['updatedAt'] ?? '').toString(),
      );
    }).toList();
    rows.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return rows;
  }

  static Future<String> create() async {
    final prefs = await SharedPreferences.getInstance();
    final all = _decode(prefs.getString(_threadsKey));
    final id = DateTime.now().millisecondsSinceEpoch.toString();
    all[id] = {'title': '', 'updatedAt': DateTime.now().toIso8601String(), 'turns': <dynamic>[]};
    await prefs.setString(_threadsKey, jsonEncode(all));
    await prefs.setString(_activeKey, id);
    return id;
  }

  static Future<void> activate(String id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_activeKey, id);
  }

  static Future<void> delete(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final all = _decode(prefs.getString(_threadsKey));
    all.remove(id);
    await prefs.setString(_threadsKey, jsonEncode(all));
    if (prefs.getString(_activeKey) == id) {
      await prefs.remove(_activeKey);
    }
  }

  static Future<List<Map<String, dynamic>>> load() async {
    final prefs = await SharedPreferences.getInstance();
    await _importLegacy(prefs);
    final id = await activeId();
    final all = _decode(prefs.getString(_threadsKey));
    final turns = all[id]?['turns'];
    if (turns is! List) return const [];
    return turns.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  static Future<void> save(List<Map<String, dynamic>> turns) async {
    final prefs = await SharedPreferences.getInstance();
    final id = await activeId();
    final all = _decode(prefs.getString(_threadsKey));
    final trimmed = turns.length > _max ? turns.sublist(turns.length - _max) : turns;
    final title = trimmed
        .cast<Map>()
        .where((m) => m['role'] == 'user')
        .map((m) => '${m['text'] ?? ''}'.trim())
        .firstWhere((t) => t.isNotEmpty, orElse: () => '');
    all[id] = {
      'title': title,
      'updatedAt': DateTime.now().toIso8601String(),
      'turns': trimmed,
    };
    await prefs.setString(_threadsKey, jsonEncode(all));
  }

  static Map<String, Map<String, dynamic>> _decode(String? raw) {
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      return decoded.map((key, value) {
        if (value is Map) return MapEntry('$key', Map<String, dynamic>.from(value));
        return MapEntry('$key', <String, dynamic>{});
      });
    } catch (_) {
      return {};
    }
  }

  static Future<void> _importLegacy(SharedPreferences prefs) async {
    final legacy = prefs.getString(_legacyKey);
    if (legacy == null || legacy.isEmpty) return;
    if ((prefs.getString(_threadsKey) ?? '').isNotEmpty) {
      await prefs.remove(_legacyKey);
      return;
    }
    final id = 'legacy';
    await prefs.setString(
      _threadsKey,
      jsonEncode({
        id: {
          'title': '',
          'updatedAt': DateTime.now().toIso8601String(),
          'turns': jsonDecode(legacy),
        },
      }),
    );
    await prefs.setString(_activeKey, id);
    await prefs.remove(_legacyKey);
  }
}
