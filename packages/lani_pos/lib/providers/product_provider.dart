import 'dart:io';
import 'dart:convert';
import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import '../models/product.dart';
import '../helpers/database_helper.dart';
import '../helpers/inventory_schema.dart';
import '../models/inventory_models.dart';
import 'stock_ledger_provider.dart';
import '../sync/sync_hooks.dart';

class ProductProvider with ChangeNotifier {
  List<Product> _items = [];
  bool _disposed = false;
  StockLedgerProvider? _ledger;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void attachLedger(StockLedgerProvider ledger) {
    _ledger = ledger;
  }

  List<Product> get items => [..._items];

  List<Product> get lowStockItems =>
      _items.where((p) => p.stock > 0 && p.stock <= p.lowStockThreshold).toList();

  List<Product> get outOfStockItems => _items.where((p) => p.stock <= 0).toList();

  ProductProvider() {
    fetchAndSetProducts();
  }

  Future<void> fetchAndSetProducts() async {
    final db = await DatabaseHelper().database;
    final dataList = await db.query('products', orderBy: 'name ASC');
    _items = dataList.map((item) => Product.fromMap(item)).toList();
    if (!_disposed) {
      notifyListeners();
    }
  }

  Product? findById(String id) {
    try {
      return _items.firstWhere((p) => p.id == id);
    } catch (e) {
      return null;
    }
  }

  Product? findByBarcode(String barcode) {
    final key = barcode.trim();
    if (key.isEmpty) return null;
    try {
      return _items.firstWhere((p) => p.barcode == key);
    } catch (e) {
      return null;
    }
  }

  /// Search by name, barcode, or category (contains, case-insensitive).
  /// Good for products with no real barcode.
  List<Product> searchProducts(String query, {int limit = 40}) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return items.take(limit).toList();
    final matches = _items.where((p) {
      final name = p.name.toLowerCase();
      final barcode = p.barcode.toLowerCase();
      final category = p.categoryName.toLowerCase();
      final summary = (p.summary ?? '').toLowerCase();
      return name.contains(q) ||
          barcode.contains(q) ||
          category.contains(q) ||
          summary.contains(q);
    }).toList();
    // Prefer names that start with the query
    matches.sort((a, b) {
      final aStarts = a.name.toLowerCase().startsWith(q) ? 0 : 1;
      final bStarts = b.name.toLowerCase().startsWith(q) ? 0 : 1;
      if (aStarts != bStarts) return aStarts - bStarts;
      return a.name.compareTo(b.name);
    });
    if (matches.length <= limit) return matches;
    return matches.take(limit).toList();
  }

  /// Generate a unique internal code when the product has no shop barcode.
  Future<String> nextInternalBarcode() async {
    final db = await DatabaseHelper().database;
    final n = await DatabaseHelper().getNextCounter('internal_barcode');
    var code = 'NB-${n.toString().padLeft(6, '0')}';
    while (true) {
      final exists = await db.query('products', where: 'barcode = ?', whereArgs: [code], limit: 1);
      if (exists.isEmpty) return code;
      final again = await DatabaseHelper().getNextCounter('internal_barcode');
      code = 'NB-${again.toString().padLeft(6, '0')}';
    }
  }

  Future<int> availableQty(String productId) async {
    if (_ledger != null) return _ledger!.getAvailableQty(productId);
    return findById(productId)?.stock ?? 0;
  }

  Future<void> addProduct(Product product) async {
    final newProduct = Product(
      id: DateTime.now().toIso8601String(),
      name: product.name,
      barcode: product.barcode,
      categoryName: product.categoryName,
      summary: product.summary,
      size: product.size,
      stock: product.stock,
      currentWac: product.currentWac,
      price: product.price,
      wholesalePrice: product.wholesalePrice,
      wholesalerPrice: product.wholesalerPrice,
      imagePaths: product.imagePaths,
      lowStockThreshold: product.lowStockThreshold,
      unitsPerPack: product.unitsPerPack,
      trackLots: product.trackLots,
      reorderPoint: product.reorderPoint,
      reorderQty: product.reorderQty,
    );
    final db = await DatabaseHelper().database;
    await db.insert('products', newProduct.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);

    _items.insert(0, newProduct);
    if (!_disposed) notifyListeners();

    if (newProduct.stock > 0 && _ledger != null) {
      await _ledger!.postMovement(
        productId: newProduct.id,
        locationId: InventorySchema.mainStoreId,
        qtyChange: newProduct.stock,
        type: StockMovementType.opening,
        refType: 'product_create',
        refId: newProduct.id,
        unitCost: newProduct.currentWac,
      );
    } else if (newProduct.stock > 0) {
      final now = DateTime.now().toIso8601String();
      await db.insert('stock_balances', {
        'productId': newProduct.id,
        'locationId': InventorySchema.mainStoreId,
        'qty': newProduct.stock,
        'updatedAt': now,
      });
      await SyncHooks.upsert(
        'stock_balances',
        '${newProduct.id}|${InventorySchema.mainStoreId}',
        {
          'id': '${newProduct.id}|${InventorySchema.mainStoreId}',
          'productId': newProduct.id,
          'locationId': InventorySchema.mainStoreId,
          'qty': newProduct.stock,
        },
      );
    }
    await SyncHooks.upsert('products', newProduct.id, newProduct.toMap());
  }

  Future<void> updateProduct(String id, Product newProduct) async {
    final prodIndex = _items.indexWhere((p) => p.id == id);
    if (prodIndex >= 0) {
      final old = _items[prodIndex];
      // Stock changes on product form go through adjustment, not silent overwrite.
      final saved = newProduct.copyWith(stock: old.stock);
      _items[prodIndex] = saved;
      final db = await DatabaseHelper().database;
      await db.update('products', saved.toMap(), where: 'id = ?', whereArgs: [id]);
      await SyncHooks.upsert('products', id, saved.toMap());
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> deleteProduct(String id) async {
    final db = await DatabaseHelper().database;
    await db.delete('products', where: 'id = ?', whereArgs: [id]);
    await db.delete('stock_balances', where: 'productId = ?', whereArgs: [id]);
    _items.removeWhere((p) => p.id == id);
    await SyncHooks.delete('products', id);
    await SyncHooks.delete('stock_balances', '$id|${InventorySchema.mainStoreId}');
    if (!_disposed) notifyListeners();
  }

  Future<void> updateStock(
    String productId,
    int quantityChange, {
    Transaction? txn,
    StockMovementType? movementType,
    bool? recalcWac,
    String? locationId,
    String? refType,
    String? refId,
    String? userId,
  }) async {
    if (_ledger != null) {
      final isPositive = quantityChange > 0;
      final type = movementType ??
          (isPositive ? StockMovementType.returnIn : StockMovementType.sale);
      await _ledger!.updateStockViaLedger(
        productId,
        quantityChange,
        txn: txn,
        type: type,
        locationId: locationId,
        refType: refType,
        refId: refId,
        userId: userId,
        recalcWacFromPurchases: recalcWac ?? (type == StockMovementType.purchase),
      );
      return;
    }

    // Legacy fallback before ledger attaches
    final db = txn ?? await DatabaseHelper().database;
    final rows = await db.query(
      'products',
      columns: ['stock', 'currentWac'],
      where: 'id = ?',
      whereArgs: [productId],
      limit: 1,
    );
    if (rows.isEmpty) return;

    final oldStock = ((rows.first['stock'] as num?) ?? 0).toInt();
    final currentWac = ((rows.first['currentWac'] as num?) ?? 0).toDouble();
    final isPurchase = quantityChange > 0;
    int newStock = oldStock + quantityChange;
    if (newStock < 0) newStock = 0;
    double newWac = currentWac;
    if (isPurchase) {
      final dbRows = await db.query(
        'purchase_invoice_items',
        where: 'productId = ?',
        whereArgs: [productId],
      );
      double totalCost = 0.0;
      int totalQty = 0;
      for (var row in dbRows) {
        final qty = (row['quantity'] as num?)?.toInt() ?? 0;
        final price = (row['purchasePrice'] as num?)?.toDouble() ?? 0.0;
        totalCost += qty * price;
        totalQty += qty;
      }
      newWac = totalQty > 0 ? totalCost / totalQty : 0.0;
    }

    await db.update(
      'products',
      {'stock': newStock, 'currentWac': newWac},
      where: 'id = ?',
      whereArgs: [productId],
    );

    final prodIndex = _items.indexWhere((p) => p.id == productId);
    if (prodIndex >= 0) {
      final product = _items[prodIndex];
      _items[prodIndex] = product.copyWith(stock: newStock, currentWac: newWac);
    }
    if (!_disposed) notifyListeners();
  }

  Future<String> addProductsFromCsv(String filePath) async {
    try {
      final file = File(filePath);
      final input = file.openRead();
      final fields = await input
          .transform(utf8.decoder)
          .transform(const CsvToListConverter(shouldParseNumbers: false))
          .toList();
      if (fields.isEmpty || fields.length < 2) {
        return "Error: CSV file is empty or has no data rows.";
      }

      String normalizeHeader(String value) =>
          value.toLowerCase().trim().replaceAll('_', '').replaceAll(' ', '');
      final headers = fields.first.map((h) => normalizeHeader(h.toString())).toList();
      final requiredHeaders = [
        'name',
        'categoryname',
        'price',
        'wholesaleprice',
        'wholesalerprice',
      ];
      for (var requiredHeader in requiredHeaders) {
        if (!headers.contains(requiredHeader)) {
          return "Error: Missing required column header '$requiredHeader'.";
        }
      }
      // barcode column is optional — empty barcodes get auto NB-xxxxxx codes

      final db = await DatabaseHelper().database;
      final existingCategories = await db.query('categories', columns: ['name']);
      final validCategoryNames =
          existingCategories.map((row) => row['name'].toString().toLowerCase().trim()).toSet();
      final existingRows = await db.query('products', columns: ['barcode']);
      final existingBarcodes = existingRows
          .map((r) => r['barcode']?.toString().trim().toLowerCase() ?? '')
          .where((b) => b.isNotEmpty)
          .toSet();

      final List<Product> productsToAdd = [];
      final List<String> failedRows = [];
      final fileBarcodes = <String>{};

      int headerIndex(String name) => headers.indexOf(name);
      String cell(List<dynamic> row, String headerName) {
        final idx = headerIndex(headerName);
        if (idx < 0 || idx >= row.length) return '';
        return row[idx].toString().trim();
      }

      double? parseDoubleStrict(String value) {
        if (value.isEmpty) return null;
        return double.tryParse(value.replaceAll(',', ''));
      }

      for (var i = 1; i < fields.length; i++) {
        final row = fields[i];
        final rowNum = i + 1;

        final name = cell(row, 'name');
        var barcode = cell(row, 'barcode');
        final categoryNameRaw = cell(row, 'categoryname');
        final categoryNameFromCsv = categoryNameRaw.toLowerCase();
        final retailPriceRaw = cell(row, 'price');
        final wholesaleRaw = cell(row, 'wholesaleprice');
        final wholesalerRaw = cell(row, 'wholesalerprice');
        final size = cell(row, 'size');
        final summary = cell(row, 'summary');
        final stockRaw = cell(row, 'stock');
        final currentWacRaw = cell(row, 'currentwac');

        if (name.isEmpty || categoryNameRaw.isEmpty) {
          failedRows.add('Row $rowNum: Missing required values (name/categoryname).');
          continue;
        }

        if (barcode.isEmpty) {
          barcode = await nextInternalBarcode();
        }

        final barcodeKey = barcode.toLowerCase();
        if (existingBarcodes.contains(barcodeKey) || fileBarcodes.contains(barcodeKey)) {
          failedRows.add('Row $rowNum (Barcode: $barcode): Barcode already exists.');
          continue;
        }

        if (!validCategoryNames.contains(categoryNameFromCsv)) {
          failedRows.add('Row $rowNum (Barcode: $barcode): Invalid categoryName "$categoryNameRaw"');
          continue;
        }

        final retailPrice = parseDoubleStrict(retailPriceRaw);
        final wholesale12 = parseDoubleStrict(wholesaleRaw);
        final wholesaler12 = parseDoubleStrict(wholesalerRaw);
        if (retailPrice == null || wholesale12 == null || wholesaler12 == null) {
          failedRows.add('Row $rowNum (Barcode: $barcode): Invalid price value(s).');
          continue;
        }

        final wholesalePerPiece = wholesale12 > 0 ? wholesale12 / 12.0 : 0.0;
        final wholesalerPerPiece = wholesaler12 > 0 ? wholesaler12 / 12.0 : 0.0;

        final product = Product(
          id: DateTime.now().millisecondsSinceEpoch.toString() + i.toString(),
          name: name,
          barcode: barcode,
          categoryName: categoryNameRaw,
          size: size,
          summary: summary,
          stock: int.tryParse(stockRaw) ?? 0,
          currentWac: double.tryParse(currentWacRaw.replaceAll(',', '')) ?? 0.0,
          price: retailPrice,
          wholesalePrice: wholesalePerPiece,
          wholesalerPrice: wholesalerPerPiece,
        );
        productsToAdd.add(product);
        fileBarcodes.add(barcodeKey);
      }

      if (productsToAdd.isEmpty) {
        return "Error: No products imported. ${failedRows.isNotEmpty ? failedRows.first : 'Please check your CSV data.'}";
      }

      await db.transaction((txn) async {
        for (var product in productsToAdd) {
          await txn.insert('products', product.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
          if (product.stock > 0) {
            await txn.insert('stock_balances', {
              'productId': product.id,
              'locationId': InventorySchema.mainStoreId,
              'qty': product.stock,
              'updatedAt': DateTime.now().toIso8601String(),
            });
          }
        }
      });

      for (final product in productsToAdd) {
        await SyncHooks.upsert('products', product.id, product.toMap());
        if (product.stock > 0) {
          await SyncHooks.upsert(
            'stock_balances',
            '${product.id}|${InventorySchema.mainStoreId}',
            {
              'id': '${product.id}|${InventorySchema.mainStoreId}',
              'productId': product.id,
              'locationId': InventorySchema.mainStoreId,
              'qty': product.stock,
            },
          );
        }
      }

      await fetchAndSetProducts();

      String successMessage = "Success: Imported ${productsToAdd.length} products.";
      if (failedRows.isNotEmpty) {
        successMessage += "\nSkipped ${failedRows.length} row(s).";
      }
      return successMessage;
    } catch (e) {
      return "An unexpected error occurred: ${e.toString()}";
    }
  }
}
