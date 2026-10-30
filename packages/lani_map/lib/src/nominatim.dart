import 'dart:convert';

import 'package:http/http.dart' as http;

import 'geo_point.dart';
import 'map_constants.dart';

/// Best-effort reverse geocode via OSM Nominatim (non-blocking UX).
class NominatimService {
  NominatimService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<NominatimResult?> reverse(GeoPoint point, {String? acceptLanguage}) async {
    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
        'format': 'jsonv2',
        'lat': point.latitude.toStringAsFixed(7),
        'lon': point.longitude.toStringAsFixed(7),
        // Higher zoom → street/neighbourhood instead of city-only.
        'zoom': '18',
        'addressdetails': '1',
        'accept-language': acceptLanguage ?? 'ckb,ku,ar,en',
      });
      final res = await _client.get(
        uri,
        headers: {
          'User-Agent': LaniMapDefaults.httpUserAgent,
          'Accept-Language': acceptLanguage ?? 'ckb,ku,ar,en',
        },
      ).timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return null;
      final data = jsonDecode(res.body);
      if (data is! Map) return null;
      final address = data['address'];
      if (address is! Map) {
        return NominatimResult(
          displayName: data['display_name']?.toString(),
        );
      }
      return NominatimResult(
        displayName: data['display_name']?.toString(),
        // Iraq / Kurdistan OSM tagging varies a lot — try several keys.
        governorate: _first(address, const [
          'state',
          'province',
          'region',
          'state_district',
          'county',
          'ISO3166-2-lvl4',
        ]),
        district: _first(address, const [
          'city',
          'town',
          'municipality',
          'city_district',
          'suburb',
          'village',
          'county',
          'district',
        ]),
        landmark: _first(address, const [
          'road',
          'pedestrian',
          'neighbourhood',
          'quarter',
          'residential',
          'hamlet',
          'building',
          'amenity',
          'shop',
        ]),
      );
    } catch (_) {
      return null;
    }
  }

  static String? _first(Map address, List<String> keys) {
    for (final k in keys) {
      final v = address[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return null;
  }
}

class NominatimResult {
  const NominatimResult({
    this.displayName,
    this.governorate,
    this.district,
    this.landmark,
  });

  final String? displayName;
  final String? governorate;
  final String? district;
  final String? landmark;
}
