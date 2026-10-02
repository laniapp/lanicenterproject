import 'package:google_maps_flutter/google_maps_flutter.dart';

/// A geographic point used across Lani Center map UIs.
class GeoPoint {
  const GeoPoint({required this.latitude, required this.longitude, this.label});

  final double latitude;
  final double longitude;
  final String? label;

  LatLng get latLng => LatLng(latitude, longitude);

  bool get isValid =>
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180 &&
      latitude.isFinite &&
      longitude.isFinite;

  Map<String, dynamic> toJson() => {
        'latitude': latitude,
        'longitude': longitude,
        if (label != null) 'label': label,
      };

  factory GeoPoint.fromJson(Map<String, dynamic> json) {
    return GeoPoint(
      latitude: (json['latitude'] as num?)?.toDouble() ??
          (json['lat'] as num?)?.toDouble() ??
          0,
      longitude: (json['longitude'] as num?)?.toDouble() ??
          (json['lng'] as num?)?.toDouble() ??
          (json['lon'] as num?)?.toDouble() ??
          0,
      label: json['label']?.toString() ?? json['name']?.toString(),
    );
  }

  static GeoPoint? tryParse({
    Object? latitude,
    Object? longitude,
    String? label,
  }) {
    final lat = latitude is num
        ? latitude.toDouble()
        : double.tryParse('$latitude');
    final lng = longitude is num
        ? longitude.toDouble()
        : double.tryParse('$longitude');
    if (lat == null || lng == null) return null;
    final p = GeoPoint(latitude: lat, longitude: lng, label: label);
    return p.isValid ? p : null;
  }

  GeoPoint copyWith({double? latitude, double? longitude, String? label}) {
    return GeoPoint(
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      label: label ?? this.label,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GeoPoint &&
          latitude == other.latitude &&
          longitude == other.longitude;

  @override
  int get hashCode => Object.hash(latitude, longitude);
}

bool hasCoords(Object? latitude, Object? longitude) =>
    GeoPoint.tryParse(latitude: latitude, longitude: longitude) != null;
