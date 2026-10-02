import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import 'geo_point.dart';

/// Opens external Google Maps / Apple Maps for turn-by-turn navigation.
class MapsLauncher {
  MapsLauncher._();

  static Future<bool> open({
    double? latitude,
    double? longitude,
    String? label,
    String? query,
  }) async {
    final point = GeoPoint.tryParse(
      latitude: latitude,
      longitude: longitude,
      label: label,
    );

    if (point != null) {
      final name = Uri.encodeComponent(label?.trim().isNotEmpty == true
          ? label!.trim()
          : '${point.latitude},${point.longitude}');
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final geo = Uri.parse(
          'geo:${point.latitude},${point.longitude}?q=${point.latitude},${point.longitude}($name)',
        );
        if (await _launch(geo)) return true;
      }
      if (await _launch(_coordsUri(point, name))) return true;
    }

    final q = (query ?? label ?? '').trim();
    if (q.isEmpty) return false;
    final search = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(q)}',
    );
    return _launch(search);
  }

  static Future<bool> _launch(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  static Uri _coordsUri(GeoPoint point, String encodedLabel) {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      return Uri.parse(
        'https://maps.apple.com/?ll=${point.latitude},${point.longitude}&q=$encodedLabel',
      );
    }
    return Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=${point.latitude},${point.longitude}',
    );
  }
}
