import 'package:latlong2/latlong.dart';

import 'geo_point.dart';

/// Default map center + Kurdistan city presets (flutter_map / OSM).
class LaniMapDefaults {
  LaniMapDefaults._();

  /// Sulaymaniyah — default storefront center.
  static const double latitude = 35.5613;
  static const double longitude = 45.4304;
  static const double zoom = 14;
  static const double maxZoom = 19;
  static const double minZoom = 5;
  static const double previewHeight = 160;

  static const GeoPoint center = GeoPoint(
    latitude: latitude,
    longitude: longitude,
  );

  static LatLng get centerLatLng => const LatLng(latitude, longitude);

  static const GeoPoint sulaymaniyah = GeoPoint(
    latitude: 35.5613,
    longitude: 45.4304,
  );
  static const GeoPoint erbil = GeoPoint(
    latitude: 36.1901,
    longitude: 44.0091,
  );
  static const GeoPoint duhok = GeoPoint(
    latitude: 36.8671,
    longitude: 42.9884,
  );

  /// OSM-compatible XYZ template (override via [tileUrlTemplate]).
  /// Default: OpenStreetMap HTTPS tiles. Prefer a commercial/OpenFreeMap
  /// mirror in production by setting [tileUrlTemplate].
  static const String defaultTileUrlTemplate =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  /// Optional override (e.g. OpenFreeMap / self-hosted raster).
  static String tileUrlTemplate = defaultTileUrlTemplate;

  /// Real app package IDs — never `com.example.app` (OSM Tile Usage Policy).
  static const String buyerUserAgentPackageName = 'com.lanicenter.app';
  static const String supplierUserAgentPackageName = 'com.lanicenter.supplier';

  /// Active UA for this process (apps should set before first map).
  static String userAgentPackageName = buyerUserAgentPackageName;

  /// Nominatim / HTTP User-Agent product string.
  static const String httpUserAgent =
      'LaniCenter/2.0 (+https://lanicenter.com; maps@lanicenter.com)';

  /// Local tile cache TTL (7+ days).
  static const Duration tileCacheMaxAge = Duration(days: 8);
}
