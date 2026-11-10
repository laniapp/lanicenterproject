import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Shop notes kept on the phone so the inbox shows them after the tray is gone.
class EngagementNote {
  const EngagementNote({
    required this.title,
    required this.body,
    required this.route,
    required this.at,
  });

  final String title;
  final String body;
  final String route;
  final int at;

  Map<String, dynamic> toJson() => {
        'title': title,
        'body': body,
        'route': route,
        'at': at,
      };

  static EngagementNote? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final title = raw['title']?.toString() ?? '';
    final body = raw['body']?.toString() ?? '';
    if (title.isEmpty && body.isEmpty) return null;
    final route = raw['route']?.toString() ?? '/';
    final at = int.tryParse('${raw['at']}') ?? 0;
    return EngagementNote(
      title: title,
      body: body,
      route: route.startsWith('/') ? route : '/',
      at: at,
    );
  }
}

class EngagementInbox {
  static const _key = 'lani_engagement_inbox_v1';

  static Future<List<EngagementNote>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded.map(EngagementNote.fromJson).whereType<EngagementNote>().toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> add({
    required String title,
    required String body,
    required String route,
  }) async {
    if (title.isEmpty && body.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final current = await load();
    final recent = current.where((n) {
      return n.title == title && n.body == body && now - n.at < 3600000;
    });
    if (recent.isNotEmpty) return;
    final next = [
      EngagementNote(title: title, body: body, route: route, at: now),
      ...current,
    ].take(30).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode(next.map((n) => n.toJson()).toList()),
    );
  }
}
