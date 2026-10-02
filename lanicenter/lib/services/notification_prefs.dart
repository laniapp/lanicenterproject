// File: lib/services/notification_prefs.dart
import 'package:shared_preferences/shared_preferences.dart';

/// Local preference for order-status alerts (local push + future FCM).
class NotificationPrefs {
  static const _key = 'lani_notify_orders_v1';

  Future<bool> get orderAlerts async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key) ?? true;
  }

  Future<void> setOrderAlerts(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, enabled);
  }
}
