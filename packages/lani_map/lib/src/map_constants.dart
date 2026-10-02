import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'geo_point.dart';

/// Default map center: Erbil (Kurdistan / CKB-first).
class LaniMapDefaults {
  LaniMapDefaults._();

  static const double latitude = 36.1911;
  static const double longitude = 44.0094;
  static const double zoom = 14;
  static const double maxZoom = 20;
  static const double previewHeight = 160;

  static const GeoPoint center = GeoPoint(
    latitude: latitude,
    longitude: longitude,
  );

  static LatLng get centerLatLng => const LatLng(latitude, longitude);

  /// Do **not** set a Map ID on `GoogleMap` — that switches billing
  /// to Dynamic Maps. Native Maps SDK without Map ID stays on the free SKU.
  static const String userAgentPackageName =
      'LaniCenter/1.0 (+https://lanicenter.com)';
}
