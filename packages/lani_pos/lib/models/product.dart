import 'package:path/path.dart' as p;

class Product {
  final String id;
  final String barcode;
  final String name;
  final String categoryName;
  final String? summary;
  final String? size;
  final int stock;
  final double currentWac;
  final double price;
  final double wholesalePrice;
  final double wholesalerPrice;
  /// Optional local photo paths (each photo can represent a color/variant).
  final List<String> imagePaths;
  final int lowStockThreshold;
  final int unitsPerPack;
  final bool trackLots;
  final int? reorderPoint;
  final int? reorderQty;

  Product({
    required this.id,
    required this.barcode,
    required this.name,
    required this.categoryName,
    this.summary,
    this.size,
    this.stock = 0,
    this.currentWac = 0.0,
    this.price = 0.0,
    this.wholesalePrice = 0.0,
    this.wholesalerPrice = 0.0,
    this.imagePaths = const [],
    this.lowStockThreshold = 5,
    this.unitsPerPack = 1,
    this.trackLots = false,
    this.reorderPoint,
    this.reorderQty,
  });

  bool get hasImage => imagePaths.isNotEmpty;
  bool get hasMultipleImages => imagePaths.length > 1;
  String? get primaryImagePath => imagePaths.isEmpty ? null : imagePaths.first;
  bool get isLowStock => stock > 0 && stock <= lowStockThreshold;
  bool get isOutOfStock => stock <= 0;
  int get effectiveReorderPoint => reorderPoint ?? lowStockThreshold;

  Product copyWith({
    int? stock,
    double? currentWac,
    double? price,
    double? wholesalePrice,
    double? wholesalerPrice,
    String? name,
    String? barcode,
    String? categoryName,
    String? summary,
    String? size,
    List<String>? imagePaths,
    int? lowStockThreshold,
    int? unitsPerPack,
    bool? trackLots,
    int? reorderPoint,
    int? reorderQty,
    bool clearReorderPoint = false,
    bool clearReorderQty = false,
  }) {
    return Product(
      id: id,
      barcode: barcode ?? this.barcode,
      name: name ?? this.name,
      categoryName: categoryName ?? this.categoryName,
      summary: summary ?? this.summary,
      size: size ?? this.size,
      stock: stock ?? this.stock,
      currentWac: currentWac ?? this.currentWac,
      price: price ?? this.price,
      wholesalePrice: wholesalePrice ?? this.wholesalePrice,
      wholesalerPrice: wholesalerPrice ?? this.wholesalerPrice,
      imagePaths: imagePaths ?? this.imagePaths,
      lowStockThreshold: lowStockThreshold ?? this.lowStockThreshold,
      unitsPerPack: unitsPerPack ?? this.unitsPerPack,
      trackLots: trackLots ?? this.trackLots,
      reorderPoint: clearReorderPoint ? null : (reorderPoint ?? this.reorderPoint),
      reorderQty: clearReorderQty ? null : (reorderQty ?? this.reorderQty),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'barcode': barcode,
      'name': name,
      'categoryName': categoryName,
      'summary': summary,
      'size': size,
      'stock': stock,
      'currentWac': currentWac,
      'price': price,
      'wholesalePrice': wholesalePrice,
      'wholesalerPrice': wholesalerPrice,
      'imagePath': primaryImagePath == null ? null : p.basename(primaryImagePath!),
      'imagesJson': imagePaths.isEmpty ? null : imagePaths.map(p.basename).join('|'),
      'lowStockThreshold': lowStockThreshold,
      'unitsPerPack': unitsPerPack,
      'trackLots': trackLots ? 1 : 0,
      'reorderPoint': reorderPoint,
      'reorderQty': reorderQty,
    };
  }

  static List<String> _parsePaths(Map<String, dynamic> map) {
    final raw = map['imagesJson']?.toString();
    if (raw != null && raw.trim().isNotEmpty) {
      return raw
          .split('|')
          .map((p) => p.trim())
          .where((p) => p.isNotEmpty)
          .toList();
    }
    final single = map['imagePath']?.toString();
    if (single != null && single.trim().isNotEmpty) {
      return [single.trim()];
    }
    return const [];
  }

  factory Product.fromMap(Map<String, dynamic> map) {
    return Product(
      id: map['id'],
      barcode: map['barcode'],
      name: map['name'],
      categoryName: map['categoryName'] ?? map['categoryId'] ?? 'General',
      summary: map['summary'],
      stock: map['stock'] ?? 0,
      currentWac: (map['currentWac'] is int)
          ? (map['currentWac'] as int).toDouble()
          : (map['currentWac'] ?? 0.0),
      price: (map['price'] is int) ? (map['price'] as int).toDouble() : (map['price'] ?? 0.0),
      wholesalePrice: (map['wholesalePrice'] is int)
          ? (map['wholesalePrice'] as int).toDouble()
          : (map['wholesalePrice'] ?? 0.0),
      wholesalerPrice: (map['wholesalerPrice'] is int)
          ? (map['wholesalerPrice'] as int).toDouble()
          : (map['wholesalerPrice'] ?? 0.0),
      size: map['size'],
      imagePaths: _parsePaths(map),
      lowStockThreshold: (map['lowStockThreshold'] as num?)?.toInt() ?? 5,
      unitsPerPack: (map['unitsPerPack'] as num?)?.toInt() ?? 1,
      trackLots: (map['trackLots'] as int? ?? 0) == 1,
      reorderPoint: (map['reorderPoint'] as num?)?.toInt(),
      reorderQty: (map['reorderQty'] as num?)?.toInt(),
    );
  }
}
