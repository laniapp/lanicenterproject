import 'package:dio/dio.dart';
import 'package:lanicenter/models/discovery.dart';
import 'package:lanicenter/models/product.dart';

/// Debug catalog when the homeserver API is down.
/// Compiled in only when SUPABASE_URL and SUPABASE_KEY are passed
/// with --dart-define. Release builds without those defines stay unchanged.
class DemoCatalog {
  DemoCatalog._();

  static const _url = String.fromEnvironment('SUPABASE_URL');
  static const _key = String.fromEnvironment('SUPABASE_KEY');

  static bool get enabled => _url.isNotEmpty && _key.isNotEmpty;

  static Future<List<Map<String, dynamic>>> _rows() async {
    if (!enabled) return const [];
    final dio = Dio(
      BaseOptions(
        baseUrl: _url,
        headers: {
          'apikey': _key,
          'Authorization': 'Bearer $_key',
        },
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 8),
      ),
    );
    final res = await dio.get('/rest/v1/demo_products', queryParameters: {
      'select': '*',
      'order': 'id.asc',
    });
    final raw = res.data;
    if (raw is! List) return const [];
    return [
      for (final row in raw)
        if (row is Map) Map<String, dynamic>.from(row),
    ];
  }

  static Map<String, dynamic> _product(Map<String, dynamic> row) {
    final id = row['id']?.toString() ?? '';
    return {
      'id': id,
      'sku': id,
      'name': row['name_ckb'] ?? row['name'],
      'nameEn': row['name_en'] ?? '',
      'nameCkb': row['name_ckb'] ?? '',
      'category': row['category'] ?? '',
      'brand': row['brand'] ?? 'Lani Center',
      'price': row['price'],
      'priceUnit': row['price_unit'] ?? 'IQD',
      'image': row['image'],
      'inStock': true,
      'isAvailable': true,
      'stockTotal': row['stock'] ?? 12,
    };
  }

  static Future<DiscoveryData?> discovery() async {
    if (!enabled) return null;
    try {
      final rows = await _rows();
      if (rows.isEmpty) return null;
      final products = rows.map(_product).toList();
      return DiscoveryData.fromJson({
        'brand': 'Lani Center',
        'suppliers': [
          {
            'id': 'SET7L',
            'name': 'Lani Center',
            'nameEn': 'Lani Center',
            'nameCkb': 'لانی سەنتەر',
            'productCount': products.length,
          },
        ],
        'vip': products,
        'featured': products,
        'stores': [
          {
            'id': 'SET7L',
            'name': 'Lani Center',
            'nameCkb': 'لانی سەنتەر',
            'address': 'هەولێر',
          },
        ],
      });
    } catch (_) {
      return null;
    }
  }

  static Future<ProductPage?> products() async {
    if (!enabled) return null;
    try {
      final rows = await _rows();
      if (rows.isEmpty) return null;
      final items = rows.map(_product).toList();
      return ProductPage.fromJson({
        'items': items,
        'total': items.length,
        'page': 1,
        'pageSize': items.length,
        'totalPages': 1,
      });
    } catch (_) {
      return null;
    }
  }
}
