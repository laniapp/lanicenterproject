import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart'; // <-- ADD THIS IMPORT
import '../models/category.dart';
import '../helpers/database_helper.dart';
import '../sync/sync_hooks.dart';

class CategoryProvider with ChangeNotifier {
  List<Category> _categories = [];

  // Legacy auto-generated category ids that should be retired.
  static const Set<String> _legacyAutoCategoryIds = {
    'general-items',
    'electronics',
    'food',
    'clothing',
    'health',
    'home',
    'sports',
    'stationery',
  };

  static const Set<String> _legacyAutoCategoryNames = {
    'General Items',
    'Electronics',
    'Food & Beverages',
    'Clothing',
    'Health & Beauty',
    'Home & Garden',
    'Sports',
    'Stationery',
  };

  List<Category> get categories => [..._categories];

  CategoryProvider() {
    _init();
  }

  Future<void> _init() async {
    await _syncAutoCategories();
    await fetchAndSetCategories();
  }

  Future<void> fetchAndSetCategories() async {
    final db = await DatabaseHelper().database;
    List<Map<String, dynamic>> dataList;
    try {
      dataList = await db.query('categories', orderBy: 'orderIndex ASC');
    } catch (e) {
      // Older databases may not have orderIndex column; fall back to unordered query
      dataList = await db.query('categories');
    }
    _categories = dataList.map((item) => Category.fromMap(item)).toList();
    if (_categories.isEmpty) {
      // Add default categories with advanced icons
      await _addDefaultCategories();
      await fetchAndSetCategories(); // Re-fetch after adding defaults
    }
    notifyListeners();
  }

  Future<void> _addDefaultCategories() async {
    await _syncAutoCategories();
  }

  /// Keeps auto categories aligned with current business requirements.
  /// - Removes legacy auto categories.
  /// - Adds required categories from the provided image list.
  /// - Never duplicates existing categories (checks both id and name).
  Future<void> _syncAutoCategories() async {
    final db = await DatabaseHelper().database;

    final desiredCategories = <Category>[
      Category(id: 'cat-ahram', name: 'ئەحرام', icon: Icons.checkroom, color: CategoryIcons.getColor('Indigo'), description: 'لوازماتی ئەحرام'),
      Category(id: 'cat-kamarband', name: 'کەمەربەند', icon: Icons.straighten, color: CategoryIcons.getColor('Blue Grey'), description: 'کەمەربەند و لوازماتی پەیوەندیدار'),
      Category(id: 'cat-zamzam', name: 'ئاوی زەمزەم', icon: Icons.local_drink, color: CategoryIcons.getColor('Cyan'), description: 'ئاوی زەمزەم'),
      Category(id: 'cat-ajwa-dates', name: 'خورمای عەجوە', icon: Icons.lunch_dining, color: CategoryIcons.getColor('Brown'), description: 'خورما و خۆراک'),
      Category(id: 'cat-tasbih', name: 'تەسبیح', icon: Icons.brightness_low, color: CategoryIcons.getColor('Teal'), description: 'تەسبیح و لوازماتی ذیکر'),
      Category(id: 'cat-prayer-clothes', name: 'جلی نوێژ', icon: Icons.checkroom, color: CategoryIcons.getColor('Deep Purple'), description: 'جلوبەرگی نوێژ'),
      Category(id: 'cat-kids-gifts', name: 'دیاری منداڵان', icon: Icons.toys, color: CategoryIcons.getColor('Orange'), description: 'دیاری بۆ منداڵان'),
      Category(id: 'cat-quran', name: 'قورئان', icon: Icons.menu_book, color: CategoryIcons.getColor('Green'), description: 'قورئان و کتێبی ئاینی'),
      Category(id: 'cat-head-cover', name: 'سەرپۆش', icon: Icons.checkroom, color: CategoryIcons.getColor('Light Blue'), description: 'سەرپۆش و لوازمات'),
      Category(id: 'cat-perfume', name: 'بۆن', icon: Icons.spa, color: CategoryIcons.getColor('Pink'), description: 'بۆن و عەتریات'),
      Category(id: 'cat-mens-clothes', name: 'کراسی پیاوان', icon: Icons.man, color: CategoryIcons.getColor('Blue'), description: 'جلوبەرگی پیاوان'),
      Category(id: 'cat-dishdasha', name: 'دشداشە', icon: Icons.checkroom, color: CategoryIcons.getColor('Grey'), description: 'دشداشە و جلە ئاینییەکان'),
      Category(id: 'cat-cups-trays', name: 'کوپ و سینی', icon: Icons.kitchen, color: CategoryIcons.getColor('Amber'), description: 'کوپ و سینی'),
      Category(id: 'cat-gloves', name: 'گەڵۆبژێن', icon: Icons.back_hand, color: CategoryIcons.getColor('Purple'), description: 'دەستەوانە/گەڵۆبژێن'),
      Category(id: 'cat-siwak', name: 'سیواک', icon: Icons.clean_hands, color: CategoryIcons.getColor('Light Green'), description: 'سیواک و پاکخێری'),
    ];

    await db.transaction((txn) async {
      // 1) Remove old auto-generated categories only (safe for user-created categories).
      final existingRows = await txn.query('categories', columns: ['id', 'name', 'orderIndex']);
      final desiredIds = desiredCategories.map((c) => c.id).toSet();
      final desiredNamesLower = desiredCategories.map((c) => c.name.toLowerCase()).toSet();

      for (final row in existingRows) {
        final id = (row['id'] ?? '').toString();
        final name = (row['name'] ?? '').toString();
        final isLegacy = _legacyAutoCategoryIds.contains(id) || _legacyAutoCategoryNames.contains(name);
        if (isLegacy && !desiredIds.contains(id) && !desiredNamesLower.contains(name.toLowerCase())) {
          await txn.delete('categories', where: 'id = ?', whereArgs: [id]);
        }
      }

      // 2) Re-read after cleanup and prepare fast duplicate checks.
      final currentRows = await txn.query('categories', columns: ['id', 'name', 'orderIndex']);
      final existingIdSet = <String>{};
      final existingNameSet = <String>{};
      int maxOrder = -1;

      for (final row in currentRows) {
        final id = (row['id'] ?? '').toString();
        final name = (row['name'] ?? '').toString();
        final orderIndex = (row['orderIndex'] as int?) ?? 0;
        existingIdSet.add(id);
        existingNameSet.add(name.toLowerCase());
        if (orderIndex > maxOrder) maxOrder = orderIndex;
      }

      // 3) Insert only categories that do not already exist by id or name.
      for (final category in desiredCategories) {
        if (existingIdSet.contains(category.id) || existingNameSet.contains(category.name.toLowerCase())) {
          continue;
        }
        maxOrder += 1;
        final toInsert = category.copyWith(orderIndex: maxOrder);
        await txn.insert('categories', toInsert.toMap(), conflictAlgorithm: ConflictAlgorithm.ignore);
        existingIdSet.add(toInsert.id);
        existingNameSet.add(toInsert.name.toLowerCase());
      }
    });
  }

  Category findById(String id) {
    // If categories are not loaded yet, return a placeholder
    if (_categories.isEmpty) {
      return Category(id: 'not-found', name: 'Not Found');
    }
    return _categories.firstWhere((cat) => cat.id == id, orElse: () => Category(id: 'not-found', name: 'Not Found'));
  }

  Category findByName(String name) {
    if (_categories.isEmpty) {
      return Category(id: 'not-found', name: 'Not Found');
    }
    return _categories.firstWhere((cat) => cat.name.toLowerCase() == name.toLowerCase(), 
        orElse: () => Category(id: 'not-found', name: 'Not Found'));
  }

  String getCategoryName(String categoryIdOrName) {
    // Try to find by ID first
    final categoryById = _categories.where((cat) => cat.id == categoryIdOrName).firstOrNull;
    if (categoryById != null) {
      return categoryById.name;
    }
    
    // If not found by ID, assume it's already a name
    final categoryByName = _categories.where((cat) => cat.name.toLowerCase() == categoryIdOrName.toLowerCase()).firstOrNull;
    if (categoryByName != null) {
      return categoryByName.name;
    }
    
    // Return the original value if not found
    return categoryIdOrName;
  }

  String getCategoryId(String categoryName) {
    final category = _categories.where((cat) => cat.name.toLowerCase() == categoryName.toLowerCase()).firstOrNull;
    return category?.id ?? categoryName;
  }

  Future<void> addCategory(String name, IconData icon, {Color? color, String? description}) async {
    final newCategory = Category(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      name: name,
      icon: icon,
      color: color ?? Colors.blue,
      description: description ?? '',
      orderIndex: _categories.length,
    );
    final db = await DatabaseHelper().database;
    await db.insert('categories', newCategory.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
    _categories.add(newCategory);
    await SyncHooks.upsert('categories', newCategory.id, newCategory.toMap());
    notifyListeners();
  }

  Future<void> updateCategory(String id, String newName, IconData newIcon, {Color? newColor, String? newDescription}) async {
    final catIndex = _categories.indexWhere((cat) => cat.id == id);
    if (catIndex >= 0) {
      final oldCategory = _categories[catIndex];
      final updatedCategory = Category(
        id: id, 
        name: newName, 
        icon: newIcon,
        color: newColor ?? oldCategory.color,
        description: newDescription ?? oldCategory.description,
        orderIndex: oldCategory.orderIndex,
      );
      final db = await DatabaseHelper().database;
      await db.update('categories', updatedCategory.toMap(), where: 'id = ?', whereArgs: [id]);
      _categories[catIndex] = updatedCategory;
      await SyncHooks.upsert('categories', id, updatedCategory.toMap());
      notifyListeners();
    }
  }

  Future<void> deleteCategory(String id) async {
    final db = await DatabaseHelper().database;
    await db.delete('categories', where: 'id = ?', whereArgs: [id]);
    _categories.removeWhere((cat) => cat.id == id);
    await SyncHooks.delete('categories', id);
    // Recompute orderIndex for remaining categories
    for (int i = 0; i < _categories.length; i++) {
      final c = _categories[i];
      if (c.orderIndex != i) {
        final updated = c.copyWith(orderIndex: i);
        await db.update('categories', updated.toMap(), where: 'id = ?', whereArgs: [c.id]);
        _categories[i] = updated;
      }
    }
    notifyListeners();
  }

  /// Fast + safe clear for categories not referenced by any product categoryName.
  /// A category is considered used when a product categoryName matches either
  /// the category id or category name (case-insensitive).
  Future<int> clearUnusedCategoriesFast() async {
    final db = await DatabaseHelper().database;

    final deletedCount = await db.transaction<int>((txn) async {
      final categoryRows = await txn.query('categories', columns: ['id', 'name']);
      if (categoryRows.isEmpty) return 0;

      final usedRows = await txn.query(
        'products',
        columns: ['categoryName'],
        distinct: true,
        where: 'categoryName IS NOT NULL AND TRIM(categoryName) != ""',
      );

      final usedSet = <String>{};
      for (final row in usedRows) {
        final raw = row['categoryName'];
        if (raw == null) continue;
        final v = raw.toString().trim().toLowerCase();
        if (v.isNotEmpty) usedSet.add(v);
      }

      final idsToDelete = <String>[];
      for (final row in categoryRows) {
        final id = (row['id'] ?? '').toString().trim();
        final name = (row['name'] ?? '').toString().trim();
        if (id.isEmpty) continue;

        final idKey = id.toLowerCase();
        final nameKey = name.toLowerCase();
        final isUsed = usedSet.contains(idKey) || (nameKey.isNotEmpty && usedSet.contains(nameKey));
        if (!isUsed) {
          idsToDelete.add(id);
        }
      }

      if (idsToDelete.isEmpty) return 0;

      int totalDeleted = 0;
      const chunkSize = 900; // Keep below SQLite variable limits.
      for (int i = 0; i < idsToDelete.length; i += chunkSize) {
        final end = (i + chunkSize < idsToDelete.length) ? i + chunkSize : idsToDelete.length;
        final chunk = idsToDelete.sublist(i, end);
        final placeholders = List.filled(chunk.length, '?').join(', ');
        totalDeleted += await txn.delete(
          'categories',
          where: 'id IN ($placeholders)',
          whereArgs: chunk,
        );
      }

      return totalDeleted;
    });

    if (deletedCount > 0) {
      await fetchAndSetCategories();
    }

    return deletedCount;
  }

  /// Reorder categories in memory and persist new orderIndex to DB
  Future<void> reorderCategories(int oldIndex, int newIndex) async {
    // Backwards-compatible: perform in-memory reorder synchronously, then persist
    reorderInMemory(oldIndex, newIndex);
    await persistOrderIndices();
  }

  /// Perform the list mutation synchronously and notify listeners immediately.
  void reorderInMemory(int oldIndex, int newIndex) {
    if (oldIndex < newIndex) newIndex -= 1;
    final moved = _categories.removeAt(oldIndex);
    _categories.insert(newIndex, moved);
    // Update orderIndex fields locally
    for (int i = 0; i < _categories.length; i++) {
      final c = _categories[i];
      if (c.orderIndex != i) {
        _categories[i] = c.copyWith(orderIndex: i);
      }
    }
    notifyListeners();
  }

  /// Persist current in-memory orderIndex values to the database.
  Future<void> persistOrderIndices() async {
    final db = await DatabaseHelper().database;
    for (int i = 0; i < _categories.length; i++) {
      final c = _categories[i];
      try {
        await db.update('categories', c.toMap(), where: 'id = ?', whereArgs: [c.id]);
      } catch (_) {
        // ignore persistence errors; caller may handle logging
      }
    }
  }

  List<Category> getCategoriesByType(String type) {
    return _categories.where((cat) => 
      cat.name.toLowerCase().contains(type.toLowerCase()) ||
      cat.description.toLowerCase().contains(type.toLowerCase())
    ).toList();
  }

  List<Category> searchCategories(String query) {
    if (query.isEmpty) return _categories;
    
    return _categories.where((cat) => 
      cat.name.toLowerCase().contains(query.toLowerCase()) ||
      cat.description.toLowerCase().contains(query.toLowerCase())
    ).toList();
  }
}