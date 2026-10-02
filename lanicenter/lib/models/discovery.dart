// File: lib/models/discovery.dart
import 'package:lanicenter/models/product.dart';
import 'package:lani_map/lani_map.dart';

class MaterialCard {
  const MaterialCard({
    required this.id,
    required this.name,
    this.image,
  });

  final String id;
  final String name;
  final String? image;

  factory MaterialCard.fromJson(Map<String, dynamic> json) {
    return MaterialCard(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      image: json['image']?.toString(),
    );
  }
}

class CollectionCard {
  const CollectionCard({
    required this.id,
    required this.title,
    required this.titleCkb,
    this.titleAr,
    required this.subtitle,
    this.image,
    this.filter = const {},
  });

  final String id;
  final String title;
  final String titleCkb;
  final String? titleAr;
  final String subtitle;
  final String? image;
  final Map<String, dynamic> filter;

  factory CollectionCard.fromJson(Map<String, dynamic> json) {
    return CollectionCard(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      titleCkb: json['titleCkb']?.toString() ?? '',
      titleAr: json['titleAr']?.toString(),
      subtitle: json['subtitle']?.toString() ?? '',
      image: json['image']?.toString(),
      filter: (json['filter'] as Map<String, dynamic>?) ?? const {},
    );
  }
}

class StoreBranch {
  const StoreBranch({
    required this.id,
    required this.name,
    required this.nameCkb,
    required this.address,
    this.image,
    this.latitude,
    this.longitude,
  });

  final String id;
  final String name;
  final String nameCkb;
  final String address;
  final String? image;
  final double? latitude;
  final double? longitude;

  GeoPoint? get geoPoint => GeoPoint.tryParse(
        latitude: latitude,
        longitude: longitude,
        label: name,
      );

  factory StoreBranch.fromJson(Map<String, dynamic> json) {
    return StoreBranch(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      nameCkb: json['nameCkb']?.toString() ?? '',
      address: json['address']?.toString() ?? '',
      image: json['image']?.toString(),
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
    );
  }
}

class PriceHint {
  const PriceHint({
    required this.id,
    required this.label,
    this.minPrice,
    this.maxPrice,
  });

  final String id;
  final String label;
  final double? minPrice;
  final double? maxPrice;

  factory PriceHint.fromJson(Map<String, dynamic> json) {
    return PriceHint(
      id: json['id']?.toString() ?? '',
      label: json['label']?.toString() ?? '',
      minPrice: json['minPrice'] == null
          ? null
          : (json['minPrice'] as num).toDouble(),
      maxPrice: json['maxPrice'] == null
          ? null
          : (json['maxPrice'] as num).toDouble(),
    );
  }
}

class SupplierCard {
  const SupplierCard({
    required this.id,
    required this.name,
    this.nameEn = '',
    this.nameCkb = '',
    this.nameAr = '',
    this.image,
    this.productCount = 0,
  });

  final String id;
  final String name;
  final String nameEn;
  final String nameCkb;
  final String nameAr;
  final String? image;
  final int productCount;

  factory SupplierCard.fromJson(Map<String, dynamic> json) {
    final image = json['image']?.toString() ?? json['logo']?.toString();
    final name = json['name']?.toString() ?? '';
    return SupplierCard(
      id: json['id']?.toString() ?? '',
      name: name,
      nameEn: json['nameEn']?.toString() ?? '',
      nameCkb: json['nameCkb']?.toString() ?? '',
      nameAr: json['nameAr']?.toString() ?? '',
      image: (image == null || image.isEmpty) ? null : image,
      productCount: (json['productCount'] as num?)?.toInt() ?? 0,
    );
  }
}

class DiscoveryData {
  const DiscoveryData({
    required this.brand,
    required this.materials,
    required this.suppliers,
    required this.vip,
    required this.collections,
    required this.stores,
    required this.priceHints,
    required this.featured,
  });

  final String brand;
  final List<MaterialCard> materials;
  final List<SupplierCard> suppliers;
  final List<Product> vip;
  final List<CollectionCard> collections;
  final List<StoreBranch> stores;
  final List<PriceHint> priceHints;
  final List<Product> featured;

  factory DiscoveryData.fromJson(Map<String, dynamic> json) {
    List<T> mapList<T>(
      dynamic raw,
      T Function(Map<String, dynamic>) map,
    ) {
      final out = <T>[];
      if (raw is List) {
        for (final e in raw) {
          if (e is Map<String, dynamic>) out.add(map(e));
        }
      }
      return out;
    }

    return DiscoveryData(
      brand: json['brand']?.toString() ?? 'Lani Center',
      materials: mapList(json['materials'], MaterialCard.fromJson),
      suppliers: mapList(json['suppliers'], SupplierCard.fromJson),
      vip: mapList(json['vip'], Product.fromJson),
      collections: mapList(json['collections'], CollectionCard.fromJson),
      stores: mapList(json['stores'], StoreBranch.fromJson),
      priceHints: mapList(json['priceHints'], PriceHint.fromJson),
      featured: mapList(json['featured'], Product.fromJson),
    );
  }

  static const empty = DiscoveryData(
    brand: 'Lani Center',
    materials: [],
    suppliers: [],
    vip: [],
    collections: [],
    stores: [],
    priceHints: [],
    featured: [],
  );
}
