// File: lib/services/recent_search_service.dart
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class RecentSearchService {
  static const _key = 'lani_recent_searches_v1';
  static const _max = 8;

  Future<List<String>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return const [];
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    return decoded.map((e) => '$e'.trim()).where((e) => e.isNotEmpty).toList();
  }

  Future<List<String>> add(String query) async {
    final q = query.trim();
    if (q.length < 2) return load();
    final prefs = await SharedPreferences.getInstance();
    final next = [
      q,
      ...(await load()).where((e) => e.toLowerCase() != q.toLowerCase()),
    ].take(_max).toList();
    await prefs.setString(_key, jsonEncode(next));
    return next;
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
