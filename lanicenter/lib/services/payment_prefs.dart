// File: lib/services/payment_prefs.dart
import 'package:shared_preferences/shared_preferences.dart';

/// Remembers the buyer's preferred checkout payment method on this device.
class PaymentPrefs {
  static const _methodKey = 'lani_preferred_payment_v1';
  static const _rememberKey = 'lani_remember_payment_v1';

  Future<bool> get rememberPayment async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_rememberKey) ?? true;
  }

  Future<void> setRememberPayment(bool remember) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_rememberKey, remember);
  }

  Future<String?> loadPreferredMethod() async {
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool(_rememberKey) ?? true)) return null;
    final id = prefs.getString(_methodKey)?.trim();
    if (id == null || id.isEmpty) return null;
    return id.toUpperCase();
  }

  Future<void> savePreferredMethod(String methodId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_methodKey, methodId.trim().toUpperCase());
  }

  Future<void> clearPreferredMethod() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_methodKey);
  }
}
