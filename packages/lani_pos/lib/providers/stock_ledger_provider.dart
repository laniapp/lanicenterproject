import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import '../helpers/database_helper.dart';
import '../helpers/inventory_schema.dart';
import '../models/inventory_models.dart';
import 'product_provider.dart';
import '../sync/sync_hooks.dart';

/// Central stock ledger: every qty change writes a movement and updates balances.
class StockLedgerProvider with ChangeNotifier {
  final ProductProvider productProvider;
  List<InventoryLocation> _locations = [];
  List<StockMovement> _recentMovements = [];
  bool _disposed = false;
  String? _defaultSaleLocationId;
  String? _defaultReceiveLocationId;

  StockLedgerProvider(this.productProvider) {
    refresh();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  List<InventoryLocation> get locations => [..._locations];
  List<InventoryLocation> get sellableLocations =>
      _locations.where((l) => l.isActive && l.isSellable).toList();
  List<InventoryLocation> get activeLocations => _locations.where((l) => l.isActive).toList();
  List<StockMovement> get recentMovements => [..._recentMovements];

  String get defaultSaleLocationId =>
      _defaultSaleLocationId ??
      _locations.where((l) => l.isDefaultSale).map((l) => l.id).firstOrNull ??
      InventorySchema.mainStoreId;

  String get defaultReceiveLocationId =>
      _defaultReceiveLocationId ?? InventorySchema.warehouseId;

  InventoryLocation? findLocation(String id) {
    try {
      return _locations.firstWhere((l) => l.id == id);
    } catch (_) {
      return null;
    }
  }

  Future<void> refresh() async {
    final db = await DatabaseHelper().database;
    final locRows = await db.query('locations', orderBy: 'sortOrder ASC, name ASC');
    _locations = locRows.map(InventoryLocation.fromMap).toList();
    final movRows = await db.query('stock_movements', orderBy: 'createdAt DESC', limit: 200);
    _recentMovements = movRows.map(StockMovement.fromMap).toList();
    if (!_disposed) notifyListeners();
  }

  Future<void> setDefaultSaleLocation(String locationId) async {
    final db = await DatabaseHelper().database;
    await db.update('locations', {'isDefaultSale': 0});
    await db.update('locations', {'isDefaultSale': 1}, where: 'id = ?', whereArgs: [locationId]);
    _defaultSaleLocationId = locationId;
    await refresh();
  }

  Future<InventoryLocation> addLocation(InventoryLocation location) async {
    final db = await DatabaseHelper().database;
    await db.insert('locations', location.toMap());
    await refresh();
    return location;
  }

  Future<void> updateLocation(InventoryLocation location) async {
    final db = await DatabaseHelper().database;
    await db.update('locations', location.toMap(), where: 'id = ?', whereArgs: [location.id]);
    await refresh();
  }

  Future<String?> deactivateLocation(String id) async {
    final db = await DatabaseHelper().database;
    final bal = await db.rawQuery(
      'SELECT COALESCE(SUM(qty),0) AS t FROM stock_balances WHERE locationId = ?',
      [id],
    );
    final total = (bal.first['t'] as num?)?.toInt() ?? 0;
    if (total != 0) return 'Location still has stock ($total). Transfer or adjust first.';
    await db.update('locations', {'isActive': 0}, where: 'id = ?', whereArgs: [id]);
    await refresh();
    return null;
  }

  Future<int> getBalance(String productId, String locationId, {DatabaseExecutor? txn}) async {
    final db = txn ?? await DatabaseHelper().database;
    final rows = await db.query(
      'stock_balances',
      columns: ['qty'],
      where: 'productId = ? AND locationId = ?',
      whereArgs: [productId, locationId],
      limit: 1,
    );
    if (rows.isEmpty) return 0;
    return (rows.first['qty'] as num?)?.toInt() ?? 0;
  }

  Future<int> getSellableStock(String productId, {DatabaseExecutor? txn}) async {
    final db = txn ?? await DatabaseHelper().database;
    final rows = await db.rawQuery('''
      SELECT COALESCE(SUM(b.qty), 0) AS t
      FROM stock_balances b
      INNER JOIN locations l ON l.id = b.locationId
      WHERE b.productId = ? AND l.isSellable = 1 AND l.isActive = 1
    ''', [productId]);
    return (rows.first['t'] as num?)?.toInt() ?? 0;
  }

  Future<int> getReservedQty(String productId, {DatabaseExecutor? txn}) async {
    final db = txn ?? await DatabaseHelper().database;
    final rows = await db.rawQuery('''
      SELECT COALESCE(SUM(qty), 0) AS t
      FROM stock_reservations
      WHERE productId = ? AND status = 'active'
    ''', [productId]);
    return (rows.first['t'] as num?)?.toInt() ?? 0;
  }

  Future<int> getAvailableQty(String productId, {DatabaseExecutor? txn}) async {
    final sellable = await getSellableStock(productId, txn: txn);
    final reserved = await getReservedQty(productId, txn: txn);
    final avail = sellable - reserved;
    return avail < 0 ? 0 : avail;
  }

  Future<bool> isLocationSalesFrozen(String locationId, {DatabaseExecutor? txn}) async {
    final db = txn ?? await DatabaseHelper().database;
    final rows = await db.query(
      'stock_counts',
      where: "locationId = ? AND freezeSales = 1 AND status = 'inProgress'",
      whereArgs: [locationId],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  /// Apply a signed qty change at a location and sync products.stock (sellable sum).
  Future<void> postMovement({
    required String productId,
    required String locationId,
    required int qtyChange,
    required StockMovementType type,
    String? toLocationId,
    String? lotId,
    String? refType,
    String? refId,
    String? userId,
    String? note,
    double? unitCost,
    bool recalcWacFromPurchases = false,
    Transaction? txn,
  }) async {
    StockMovement? pendingMovement;
    int pendingBalanceQty = 0;

    Future<void> run(DatabaseExecutor db) async {
      final now = DateTime.now().toIso8601String();
      final product = productProvider.findById(productId);
      final cost = unitCost ?? product?.currentWac ?? 0.0;

      final movement = StockMovement(
        id: '${DateTime.now().microsecondsSinceEpoch}_$productId',
        productId: productId,
        locationId: locationId,
        toLocationId: toLocationId,
        lotId: lotId,
        qty: qtyChange,
        type: type,
        refType: refType,
        refId: refId,
        userId: userId,
        note: note,
        createdAt: now,
        unitCost: cost,
      );
      await db.insert('stock_movements', movement.toMap());
      pendingMovement = movement;

      final current = await getBalance(productId, locationId, txn: db);
      var next = current + qtyChange;
      if (next < 0) next = 0;
      pendingBalanceQty = next;
      await db.insert(
        'stock_balances',
        {
          'productId': productId,
          'locationId': locationId,
          'qty': next,
          'updatedAt': now,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      if (toLocationId != null &&
          (type == StockMovementType.transferOut || type == StockMovementType.quarantineOut)) {
        // companion transfer handled by caller posting transferIn separately
      }

      double newWac = product?.currentWac ?? 0.0;
      if (recalcWacFromPurchases) {
        final dbRows = await db.query(
          'purchase_invoice_items',
          where: 'productId = ?',
          whereArgs: [productId],
        );
        double totalCost = 0;
        int totalQty = 0;
        for (final row in dbRows) {
          final q = (row['quantity'] as num?)?.toInt() ?? 0;
          final price = (row['purchasePrice'] as num?)?.toDouble() ?? 0.0;
          totalCost += q * price;
          totalQty += q;
        }
        newWac = totalQty > 0 ? totalCost / totalQty : newWac;
      }

      final sellable = await getSellableStock(productId, txn: db);
      await db.update(
        'products',
        {'stock': sellable, 'currentWac': newWac},
        where: 'id = ?',
        whereArgs: [productId],
      );
    }

    if (txn != null) {
      // Nested in caller's transaction: do not SyncHooks/outbox here — enqueue uses
      // DatabaseHelper().database and deadlocks while [txn] is still open.
      await run(txn);
      return;
    }

    final db = await DatabaseHelper().database;
    await db.transaction(run);
    await productProvider.fetchAndSetProducts();
    await refresh();
    if (pendingMovement != null) {
      await SyncHooks.upsert('stock_movements', pendingMovement!.id, pendingMovement!.toMap());
      await SyncHooks.upsert('stock_balances', '$productId|$locationId', {
        'id': '$productId|$locationId',
        'productId': productId,
        'locationId': locationId,
        'qty': pendingBalanceQty,
      });
    }
  }

  /// Compatibility wrapper used by sale/return/purchase providers.
  Future<void> updateStockViaLedger(
    String productId,
    int quantityChange, {
    Transaction? txn,
    StockMovementType? type,
    String? locationId,
    String? refType,
    String? refId,
    String? userId,
    bool recalcWacFromPurchases = false,
  }) async {
    final loc = locationId ??
        (quantityChange > 0 ? defaultReceiveLocationId : defaultSaleLocationId);
    final resolvedType = type ??
        (quantityChange > 0
            ? (recalcWacFromPurchases ? StockMovementType.purchase : StockMovementType.returnIn)
            : StockMovementType.sale);
    await postMovement(
      productId: productId,
      locationId: loc,
      qtyChange: quantityChange,
      type: resolvedType,
      refType: refType,
      refId: refId,
      userId: userId,
      recalcWacFromPurchases: recalcWacFromPurchases,
      txn: txn,
    );
  }

  Future<void> postTransfer({
    required String fromLocationId,
    required String toLocationId,
    required String productId,
    required int qty,
    String? userId,
    String? refId,
    String? note,
    Transaction? txn,
  }) async {
    Future<void> run(Transaction t) async {
      final available = await getBalance(productId, fromLocationId, txn: t);
      if (qty > available) {
        throw StateError('Not enough stock at source ($available < $qty)');
      }
      final fromLoc = findLocation(fromLocationId);
      final toLoc = findLocation(toLocationId);
      final outType = (toLoc != null && !toLoc.isSellable)
          ? StockMovementType.quarantineOut
          : StockMovementType.transferOut;
      final inType = (toLoc != null && !toLoc.isSellable)
          ? StockMovementType.quarantineIn
          : StockMovementType.transferIn;

      await postMovement(
        productId: productId,
        locationId: fromLocationId,
        qtyChange: -qty,
        type: outType,
        toLocationId: toLocationId,
        refType: 'transfer',
        refId: refId,
        userId: userId,
        note: note,
        txn: t,
      );
      await postMovement(
        productId: productId,
        locationId: toLocationId,
        qtyChange: qty,
        type: inType,
        toLocationId: fromLocationId,
        refType: 'transfer',
        refId: refId,
        userId: userId,
        note: note,
        txn: t,
      );
      // silence unused
      fromLoc;
    }

    if (txn != null) {
      await run(txn);
    } else {
      final db = await DatabaseHelper().database;
      await db.transaction(run);
    }
  }

  Future<List<StockBalance>> balancesForProduct(String productId) async {
    final db = await DatabaseHelper().database;
    final rows = await db.query(
      'stock_balances',
      where: 'productId = ? AND qty != 0',
      whereArgs: [productId],
    );
    return rows.map(StockBalance.fromMap).toList();
  }

  Future<List<Map<String, dynamic>>> stockByLocationReport({
    String? locationId,
    String? categoryName,
    String? search,
    bool lowOnly = false,
  }) async {
    final db = await DatabaseHelper().database;
    final where = <String>['1=1'];
    final args = <dynamic>[];
    if (locationId != null) {
      where.add('b.locationId = ?');
      args.add(locationId);
    }
    if (categoryName != null && categoryName.isNotEmpty) {
      where.add('p.categoryName = ?');
      args.add(categoryName);
    }
    if (search != null && search.trim().isNotEmpty) {
      where.add('(p.name LIKE ? OR p.barcode LIKE ?)');
      final q = '%${search.trim()}%';
      args.add(q);
      args.add(q);
    }
    if (lowOnly) {
      where.add('p.stock > 0 AND p.stock <= COALESCE(p.lowStockThreshold, 5)');
    }
    return db.rawQuery('''
      SELECT b.productId, b.locationId, b.qty AS locationQty,
             p.name, p.barcode, p.categoryName, p.stock AS totalSellable,
             p.currentWac, p.lowStockThreshold, l.name AS locationName, l.isSellable
      FROM stock_balances b
      INNER JOIN products p ON p.id = b.productId
      INNER JOIN locations l ON l.id = b.locationId
      WHERE ${where.join(' AND ')} AND b.qty != 0
      ORDER BY p.name ASC
    ''', args);
  }

  Future<Map<String, dynamic>> hubKpis() async {
    final db = await DatabaseHelper().database;
    final sku = await db.rawQuery('SELECT COUNT(*) AS c FROM products');
    final sellable = await db.rawQuery('''
      SELECT COALESCE(SUM(b.qty),0) AS t FROM stock_balances b
      INNER JOIN locations l ON l.id = b.locationId WHERE l.isSellable = 1
    ''');
    final quarantine = await db.rawQuery('''
      SELECT COALESCE(SUM(b.qty),0) AS t FROM stock_balances b
      INNER JOIN locations l ON l.id = b.locationId WHERE l.isSellable = 0
    ''');
    final value = await db.rawQuery('''
      SELECT COALESCE(SUM(b.qty * p.currentWac),0) AS t FROM stock_balances b
      INNER JOIN products p ON p.id = b.productId
      INNER JOIN locations l ON l.id = b.locationId WHERE l.isSellable = 1
    ''');
    final low = await db.rawQuery(
      'SELECT COUNT(*) AS c FROM products WHERE stock > 0 AND stock <= COALESCE(lowStockThreshold, 5)',
    );
    final openCounts = await db.rawQuery(
      "SELECT COUNT(*) AS c FROM stock_counts WHERE status NOT IN ('posted','cancelled')",
    );
    final reservations = await db.rawQuery(
      "SELECT COUNT(*) AS c FROM stock_reservations WHERE status = 'active'",
    );
    final soon = DateTime.now().add(const Duration(days: 30)).toIso8601String().substring(0, 10);
    final expiring = await db.rawQuery(
      "SELECT COUNT(*) AS c FROM stock_lots WHERE qty > 0 AND expiryDate IS NOT NULL AND expiryDate <= ?",
      [soon],
    );
    return {
      'skuCount': (sku.first['c'] as num?)?.toInt() ?? 0,
      'sellableUnits': (sellable.first['t'] as num?)?.toInt() ?? 0,
      'quarantineUnits': (quarantine.first['t'] as num?)?.toInt() ?? 0,
      'inventoryValue': (value.first['t'] as num?)?.toDouble() ?? 0.0,
      'lowStockCount': (low.first['c'] as num?)?.toInt() ?? 0,
      'openCounts': (openCounts.first['c'] as num?)?.toInt() ?? 0,
      'activeReservations': (reservations.first['c'] as num?)?.toInt() ?? 0,
      'lotsExpiring': (expiring.first['c'] as num?)?.toInt() ?? 0,
    };
  }
}

extension _FirstOrNull<E> on Iterable<E> {
  E? get firstOrNull {
    final it = iterator;
    if (it.moveNext()) return it.current;
    return null;
  }
}
