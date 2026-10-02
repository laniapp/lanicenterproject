// File: lib/services/address_service.dart
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:lanicenter/core/constants/api_constants.dart';
import 'package:lanicenter/core/network/api_client.dart';
import 'package:lani_map/lani_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SavedAddress {
  const SavedAddress({
    required this.id,
    required this.fullName,
    required this.phone,
    required this.governorate,
    required this.district,
    required this.landmark,
    this.latitude,
    this.longitude,
    this.isDefault = false,
  });

  final String id;
  final String fullName;
  final String phone;
  final String governorate;
  final String district;
  final String landmark;
  final double? latitude;
  final double? longitude;
  final bool isDefault;

  GeoPoint? get geoPoint => GeoPoint.tryParse(
        latitude: latitude,
        longitude: longitude,
        label: fullName,
      );

  Map<String, dynamic> toJson() => {
        if (id.trim().isNotEmpty) 'id': id,
        'fullName': fullName,
        'phone': phone,
        'governorate': governorate,
        'district': district,
        'landmark': landmark,
        'isDefault': isDefault,
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
      };

  factory SavedAddress.fromJson(Map<String, dynamic> json) => SavedAddress(
        id: json['id']?.toString() ?? '',
        fullName: json['fullName']?.toString() ?? '',
        phone: json['phone']?.toString() ?? '',
        governorate: json['governorate']?.toString() ?? '',
        district: json['district']?.toString() ?? '',
        landmark: json['landmark']?.toString() ?? '',
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        isDefault: json['isDefault'] == true,
      );

  SavedAddress copyWith({
    String? id,
    String? fullName,
    String? phone,
    String? governorate,
    String? district,
    String? landmark,
    double? latitude,
    double? longitude,
    bool? isDefault,
    bool clearCoords = false,
  }) {
    return SavedAddress(
      id: id ?? this.id,
      fullName: fullName ?? this.fullName,
      phone: phone ?? this.phone,
      governorate: governorate ?? this.governorate,
      district: district ?? this.district,
      landmark: landmark ?? this.landmark,
      latitude: clearCoords ? null : (latitude ?? this.latitude),
      longitude: clearCoords ? null : (longitude ?? this.longitude),
      isDefault: isDefault ?? this.isDefault,
    );
  }
}

/// Address book is server-authoritative. No plaintext address cache on device.
class AddressService {
  AddressService([this._api]);

  final ApiClient? _api;

  /// Legacy SharedPreferences key — wiped once so PII is not left on disk.
  static const _legacyKey = 'lani_saved_addresses_v1';
  static bool _legacyCleared = false;

  Future<void> _purgeLegacyLocalCache() async {
    if (_legacyCleared) return;
    _legacyCleared = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_legacyKey);
    } catch (e) {
      debugPrint('[address] legacy prefs purge failed: $e');
    }
  }

  /// Load from API when authenticated; never read full addresses from local disk.
  Future<List<SavedAddress>> load({bool preferRemote = true}) async {
    await _purgeLegacyLocalCache();
    if (!preferRemote || _api == null) return const [];
    try {
      final res = await _api.dio.get(ApiConstants.addresses);
      final data = res.data is Map
          ? Map<String, dynamic>.from(res.data as Map)
          : {};
      return (data['items'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => SavedAddress.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } on DioException {
      return const [];
    } catch (_) {
      return const [];
    }
  }

  Future<SavedAddress> upsert(SavedAddress address) async {
    await _purgeLegacyLocalCache();
    if (_api == null) {
      throw StateError('Sign in to save addresses.');
    }
    final res = await _api.dio.post(
      ApiConstants.addresses,
      data: address.toJson(),
    );
    return SavedAddress.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<void> delete(String id) async {
    await _purgeLegacyLocalCache();
    if (_api == null) return;
    await _api.dio.delete(ApiConstants.address(id));
  }
}
