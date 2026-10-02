// File: lib/services/order_alert_service.dart
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:lanicenter/services/notification_prefs.dart';

/// Tracks order status changes locally for push/snackbar alerts.
class OrderAlertService {
  static const _key = 'lani_order_status_map_v1';

  /// Returns list of human-readable change lines for newly updated statuses.
  Future<List<({String orderId, String status})>> detectChanges(
    List<Map<String, dynamic>> orders,
  ) async {
    final enabled = await NotificationPrefs().orderAlerts;
    if (!enabled || orders.isEmpty) return const [];

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    final prev = <String, String>{};
    if (raw != null && raw.isNotEmpty) {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        decoded.forEach((k, v) => prev['$k'] = '$v');
      }
    }

    final next = <String, String>{};
    final changes = <({String orderId, String status})>[];
    for (final o in orders) {
      final id = o['id']?.toString() ?? '';
      if (id.isEmpty) continue;
      final status = '${o['status'] ?? ''}';
      next[id] = status;
      final old = prev[id];
      if (old != null && old.isNotEmpty && old != status) {
        changes.add((orderId: id, status: status));
      }
    }

    await prefs.setString(_key, jsonEncode(next));
    // First run: seed map without alerting.
    if (prev.isEmpty) return const [];
    return changes;
  }
}
