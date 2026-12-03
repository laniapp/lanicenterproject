// File: lib/services/seller_store.dart
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens the supplier listing on Google Play (Android).
class SellerStore {
  SellerStore._();

  static const packageId = 'com.lanicenter.supplier';

  static Uri get storeUri {
    try {
      final custom = (dotenv.env['PLAY_STORE_SUPPLIER_URL'] ?? '').trim();
      if (custom.isNotEmpty) return Uri.parse(custom);
    } catch (e) {
      debugPrint('[seller_store] PLAY_STORE_SUPPLIER_URL read failed: $e');
    }
    return Uri.parse(
      'https://play.google.com/store/apps/details?id=$packageId',
    );
  }

  static Future<bool> open() async {
    final market = Uri.parse('market://details?id=$packageId');
    try {
      if (await canLaunchUrl(market)) {
        return await launchUrl(market, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      debugPrint('[seller_store] market launch failed: $e');
    }
    final web = storeUri;
    if (await canLaunchUrl(web)) {
      return launchUrl(web, mode: LaunchMode.externalApplication);
    }
    return false;
  }
}
