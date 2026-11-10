// File: lib/services/offline_catalog_cache.dart
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Last-known catalog JSON for offline browsing (images via CachedNetworkImage).
class OfflineCatalogCache {
  static const _discovery = 'lani_cache_discovery_v1';
  static const _categories = 'lani_cache_categories_v1';
  static const _products = 'lani_cache_products_home_v1';
  static String _productKey(String id) => 'lani_cache_product_$id';

  Future<void> saveDiscovery(Map<String, dynamic> json) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_discovery, jsonEncode(json));
  }

  Future<Map<String, dynamic>?> loadDiscovery() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_discovery);
    if (raw == null || raw.isEmpty) return null;
    final decoded = jsonDecode(raw);
    return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
  }

  Future<void> saveCategories(List<dynamic> json) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_categories, jsonEncode(json));
  }

  Future<List<dynamic>?> loadCategories() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_categories);
    if (raw == null || raw.isEmpty) return null;
    final decoded = jsonDecode(raw);
    return decoded is List ? decoded : null;
  }

  Future<void> saveHomeProducts(Map<String, dynamic> json) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_products, jsonEncode(json));
  }

  Future<Map<String, dynamic>?> loadHomeProducts() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_products);
    if (raw == null || raw.isEmpty) return null;
    final decoded = jsonDecode(raw);
    return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
  }

  Future<void> saveProduct(String id, Map<String, dynamic> json) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_productKey(id), jsonEncode(json));
  }

  /// One prefs read for a whole page. List fetches must not await this.
  Future<void> saveProductShells(List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    for (final row in rows) {
      final id = '${row['id'] ?? ''}'.trim();
      if (id.isEmpty) continue;
      await prefs.setString(_productKey(id), jsonEncode(row));
    }
  }

  Future<Map<String, dynamic>?> loadProduct(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_productKey(id));
    if (raw == null || raw.isEmpty) return null;
    final decoded = jsonDecode(raw);
    return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
  }
}
