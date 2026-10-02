// File: lib/services/product_share.dart
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:share_plus/share_plus.dart';

class ProductShare {
  ProductShare._();

  static String _host() {
    var host = '';
    try {
      host = (dotenv.env['APP_WEB_HOST'] ?? '').trim();
    } catch (e) {
      debugPrint('[share] APP_WEB_HOST read failed: $e');
    }
    if (host.isEmpty) host = 'https://lanicenter.com';
    return host.replaceAll(RegExp(r'/$'), '');
  }

  /// Website PDP uses query style: `/product?id=…&variant=…`
  static String webUrl(String productId, {String? variantId}) {
    final id = productId.trim();
    final q = StringBuffer('id=${Uri.encodeQueryComponent(id)}');
    final vid = (variantId ?? '').trim();
    if (vid.isNotEmpty) {
      q.write('&variant=${Uri.encodeQueryComponent(vid)}');
    }
    return '${_host()}/product?$q';
  }

  static String deepLink(String productId, {String? variantId}) {
    final id = productId.trim();
    final vid = (variantId ?? '').trim();
    if (vid.isEmpty) return 'lanicenter://app/product/$id';
    return 'lanicenter://app/product/$id?variant=${Uri.encodeQueryComponent(vid)}';
  }

  static Future<void> share({
    required String productId,
    required String name,
    String? subject,
    String? variantId,
  }) async {
    final url = webUrl(productId, variantId: variantId);
    final text = name.trim().isEmpty ? url : '$name\n$url';
    await SharePlus.instance.share(
      ShareParams(
        text: text,
        subject: subject ?? name,
      ),
    );
  }
}
