import 'package:geocoding/geocoding.dart';

import 'geo_point.dart';
import 'nominatim.dart';

/// Reverse-geocode result used to prefill address forms.
class ReverseGeocodeResult {
  const ReverseGeocodeResult({
    this.governorate,
    this.district,
    this.landmark,
    this.displayName,
    this.source = 'none',
  });

  final String? governorate;
  final String? district;
  final String? landmark;
  final String? displayName;

  /// `platform` | `nominatim` | `none`
  final String source;
}

/// Prefer on-device Google/Apple geocoder (accurate streets), then OSM Nominatim.
class ReverseGeocodeService {
  ReverseGeocodeService({NominatimService? nominatim})
      : _nominatim = nominatim ?? NominatimService();

  final NominatimService _nominatim;

  Future<ReverseGeocodeResult> reverse(
    GeoPoint point, {
    String? acceptLanguage,
  }) async {
    final platform = await _fromPlatform(point, acceptLanguage: acceptLanguage);
    if (_usable(platform)) return platform!;

    final osm = await _nominatim.reverse(
      point,
      acceptLanguage: acceptLanguage,
    );
    if (osm == null) {
      return platform ?? const ReverseGeocodeResult();
    }
    return ReverseGeocodeResult(
      governorate: _clean(osm.governorate) ?? platform?.governorate,
      district: _clean(osm.district) ?? platform?.district,
      landmark: _clean(osm.landmark) ?? platform?.landmark,
      displayName: _clean(osm.displayName) ?? platform?.displayName,
      source: 'nominatim',
    );
  }

  Future<ReverseGeocodeResult?> _fromPlatform(
    GeoPoint point, {
    String? acceptLanguage,
  }) async {
    try {
      final locale = _platformLocale(acceptLanguage);
      if (locale != null) {
        await setLocaleIdentifier(locale);
      }
      final marks = await placemarkFromCoordinates(
        point.latitude,
        point.longitude,
      ).timeout(const Duration(seconds: 8));
      if (marks.isEmpty) return null;
      // First result is usually the most specific.
      return _fromPlacemark(marks.first);
    } catch (_) {
      return null;
    }
  }

  ReverseGeocodeResult _fromPlacemark(Placemark p) {
    final governorate = _clean(p.administrativeArea) ??
        _clean(p.subAdministrativeArea);
    final district = _clean(p.subLocality) ??
        _clean(p.locality) ??
        _clean(p.subAdministrativeArea);
    final landmark = _streetLine(p) ??
        _clean(p.name) ??
        _clean(p.thoroughfare) ??
        _clean(p.street);

    final display = [
      if (landmark != null) landmark,
      if (district != null && district != landmark) district,
      if (governorate != null && governorate != district) governorate,
      if (_clean(p.country) != null) _clean(p.country),
    ].join(', ');

    return ReverseGeocodeResult(
      governorate: governorate,
      district: district == governorate ? null : district,
      landmark: landmark,
      displayName: display.isEmpty ? null : display,
      source: 'platform',
    );
  }

  static String? _streetLine(Placemark p) {
    final number = _clean(p.subThoroughfare);
    final road = _clean(p.thoroughfare) ?? _clean(p.street);
    if (road == null) return number;
    if (number == null) return road;
    // Avoid "12 12 Main St" duplication.
    if (road.startsWith(number)) return road;
    return '$number $road';
  }

  static bool _usable(ReverseGeocodeResult? r) {
    if (r == null) return false;
    return (r.landmark?.isNotEmpty ?? false) ||
        (r.district?.isNotEmpty ?? false) ||
        (r.governorate?.isNotEmpty ?? false);
  }

  static String? _clean(String? raw) {
    if (raw == null) return null;
    final v = raw.trim();
    if (v.isEmpty) return null;
    final lower = v.toLowerCase();
    const junk = {
      'unnamed road',
      'unnamed',
      'null',
      'undefined',
      '-',
      'n/a',
      'iraq',
      'iq',
    };
    if (junk.contains(lower)) return null;
    return v;
  }

  /// Map app accept-language → platform geocoder locale.
  static String? _platformLocale(String? acceptLanguage) {
    if (acceptLanguage == null || acceptLanguage.isEmpty) return 'en';
    final primary = acceptLanguage.split(',').first.trim().toLowerCase();
    if (primary.startsWith('ar')) return 'ar';
    if (primary.startsWith('ckb') ||
        primary.startsWith('ku') ||
        primary.startsWith('kmr') ||
        primary.startsWith('bad') ||
        primary.startsWith('hac')) {
      // Device geocoders rarely have Sorani; Arabic/English streets are better
      // than wrong OSM names for Kurdistan.
      return 'ar';
    }
    if (primary.startsWith('en')) return 'en';
    return primary.length >= 2 ? primary.substring(0, 2) : 'en';
  }
}
