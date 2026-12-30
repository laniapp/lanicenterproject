// File: lib/services/app_rating.dart
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class AppRating {
  static const packageId = 'com.lanicenter.app';
  static const _promptedKey = 'lani_rate_prompted';

  static Uri get storeUri {
    try {
      final custom = (dotenv.env['PLAY_STORE_URL'] ?? '').trim();
      if (custom.isNotEmpty) return Uri.parse(custom);
    } catch (e) {
      debugPrint('[rating] PLAY_STORE_URL read failed: $e');
    }
    return Uri.parse(
      'https://play.google.com/store/apps/details?id=$packageId',
    );
  }

  static Future<bool> openStore() async {
    final market = Uri.parse('market://details?id=$packageId');
    try {
      if (await canLaunchUrl(market)) {
        return await launchUrl(market, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      debugPrint('[rating] market launch failed: $e');
    }
    final web = storeUri;
    if (await canLaunchUrl(web)) {
      return launchUrl(web, mode: LaunchMode.externalApplication);
    }
    return false;
  }

  static Future<bool> shouldSoftPrompt() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_promptedKey) != true;
  }

  static Future<void> markPrompted() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_promptedKey, true);
  }
}
