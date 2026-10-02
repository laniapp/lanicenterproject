import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import './logger.dart';

/// Creates inventory tables and migrates existing product stock into the ledger.
class InventorySchema {
  static const mainStoreId = 'loc_main_store';
  static const warehouseId = 'loc_warehouse';
  static const quarantineId = 'loc_quarantine';

  static Future<void> ensureInventorySchema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS counters (
        key TEXT PRIMARY KEY,
        value INTEGER
      )
    ''');
    await _createTables(db);
    await _ensureProductInventoryColumns(db);
    await _seedLocations(db);
    await _backfillOpeningBalances(db);
  }

  static Future<void> _createTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS locations (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        code TEXT NOT NULL,
        type TEXT NOT NULL,
        isSellable INTEGER DEFAULT 1,
        isActive INTEGER DEFAULT 1,
        isDefaultSale INTEGER DEFAULT 0,
        sortOrder INTEGER DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS stock_balances (
        productId TEXT NOT NULL,
        locationId TEXT NOT NULL,
        qty INTEGER DEFAULT 0,
        updatedAt TEXT,
        PRIMARY KEY (productId, locationId)
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS stock_movements (
        id TEXT PRIMARY KEY,
        productId TEXT NOT NULL,
        locationId TEXT NOT NULL,
        toLocationId TEXT,
        lotId TEXT,
        qty INTEGER NOT NULL,
        type TEXT NOT NULL,
        refType TEXT,
        refId TEXT,
        userId TEXT,
        note TEXT,
        createdAt TEXT NOT NULL,
        unitCost REAL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS stock_lots (
        id TEXT PRIMARY KEY,
        productId TEXT NOT NULL,
        locationId TEXT NOT NULL,
        lotCode TEXT NOT NULL,
        expiryDate TEXT,
        qty INTEGER DEFAULT 0,
        unitCost REAL DEFAULT 0,
        createdAt TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS stock_reservations (
        id TEXT PRIMARY KEY,
        productId TEXT NOT NULL,
        qty INTEGER NOT NULL,
        customerId TEXT,
        note TEXT,
        status TEXT NOT NULL,
        userId TEXT,
        createdAt TEXT NOT NULL,
        expiresAt TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS stock_transfers (
        id TEXT PRIMARY KEY,
        fromLocationId TEXT NOT NULL,
        toLocationId TEXT NOT NULL,
        status TEXT NOT NULL,
        userId TEXT,
        createdAt TEXT NOT NULL,
        postedAt TEXT,
        note TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS stock_transfer_lines (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        transferId TEXT NOT NULL,
        productId TEXT NOT NULL,
        qty INTEGER NOT NULL,
        FOREIGN KEY (transferId) REFERENCES stock_transfers (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS stock_adjustments (
        id TEXT PRIMARY KEY,
        locationId TEXT NOT NULL,
        reason TEXT NOT NULL,
        status TEXT NOT NULL,
        userId TEXT,
        note TEXT,
        photoPath TEXT,
        createdAt TEXT NOT NULL,
        postedAt TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS stock_adjustment_lines (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        adjustmentId TEXT NOT NULL,
        productId TEXT NOT NULL,
        qtyChange INTEGER NOT NULL,
        FOREIGN KEY (adjustmentId) REFERENCES stock_adjustments (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS stock_counts (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        periodType TEXT NOT NULL,
        periodKey TEXT,
        scope TEXT NOT NULL,
        categoryName TEXT,
        locationId TEXT,
        abcClass TEXT,
        targetPercent INTEGER,
        blind INTEGER DEFAULT 0,
        freezeSales INTEGER DEFAULT 0,
        status TEXT NOT NULL,
        freezeSnapshotAt TEXT,
        createdBy TEXT,
        countedByUsers TEXT,
        approvedBy TEXT,
        secondApproverId TEXT,
        createdAt TEXT NOT NULL,
        postedAt TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS stock_count_lines (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        countId TEXT NOT NULL,
        productId TEXT NOT NULL,
        systemQty INTEGER NOT NULL,
        countedQty INTEGER,
        variance INTEGER DEFAULT 0,
        varianceValue REAL DEFAULT 0,
        matchStatus TEXT NOT NULL,
        note TEXT,
        countedBy TEXT,
        countedAt TEXT,
        FOREIGN KEY (countId) REFERENCES stock_counts (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS supplier_returns (
        id TEXT PRIMARY KEY,
        supplierId TEXT,
        supplierName TEXT,
        locationId TEXT NOT NULL,
        status TEXT NOT NULL,
        userId TEXT,
        note TEXT,
        purchaseInvoiceId TEXT,
        createdAt TEXT NOT NULL,
        postedAt TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS supplier_return_lines (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        returnId TEXT NOT NULL,
        productId TEXT NOT NULL,
        qty INTEGER NOT NULL,
        unitCost REAL DEFAULT 0,
        lotId TEXT,
        FOREIGN KEY (returnId) REFERENCES supplier_returns (id) ON DELETE CASCADE
      )
    ''');

    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_stock_movements_product ON stock_movements(productId, createdAt)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_stock_balances_location ON stock_balances(locationId)',
    );
  }

  static Future<void> _ensureProductInventoryColumns(Database db) async {
    final columns = await db.rawQuery('PRAGMA table_info(products)');
    final names = columns.map((c) => c['name']?.toString() ?? '').toSet();

    Future<void> add(String col, String ddl) async {
      if (names.contains(col)) return;
      try {
        await db.execute('ALTER TABLE products ADD COLUMN $ddl');
        Logger.info('✅ Added products.$col');
      } catch (e) {
        Logger.info('⚠️ Could not add products.$col: $e');
      }
    }

    await add('lowStockThreshold', 'lowStockThreshold INTEGER DEFAULT 5');
    await add('unitsPerPack', 'unitsPerPack INTEGER DEFAULT 1');
    await add('trackLots', 'trackLots INTEGER DEFAULT 0');
    await add('reorderPoint', 'reorderPoint INTEGER');
    await add('reorderQty', 'reorderQty INTEGER');
  }

  static Future<void> _seedLocations(Database db) async {
    final existing = await db.query('locations', limit: 1);
    if (existing.isNotEmpty) return;

    await db.insert('locations', {
      'id': mainStoreId,
      'name': 'Main Store',
      'code': 'MAIN',
      'type': 'store',
      'isSellable': 1,
      'isActive': 1,
      'isDefaultSale': 1,
      'sortOrder': 0,
    });
    await db.insert('locations', {
      'id': warehouseId,
      'name': 'Warehouse',
      'code': 'WH',
      'type': 'warehouse',
      'isSellable': 1,
      'isActive': 1,
      'isDefaultSale': 0,
      'sortOrder': 1,
    });
    await db.insert('locations', {
      'id': quarantineId,
      'name': 'Damaged / Quarantine',
      'code': 'QUAR',
      'type': 'quarantine',
      'isSellable': 0,
      'isActive': 1,
      'isDefaultSale': 0,
      'sortOrder': 2,
    });
    Logger.info('✅ Seeded inventory locations');
  }

  static Future<void> _backfillOpeningBalances(Database db) async {
    final flag = await db.query('counters', where: 'key = ?', whereArgs: ['inventory_opening_v21']);
    if (flag.isNotEmpty) return;

    final products = await db.query('products', columns: ['id', 'stock', 'currentWac']);
    final now = DateTime.now().toIso8601String();
    var n = 0;
    await db.transaction((txn) async {
      for (final p in products) {
        final stock = (p['stock'] as num?)?.toInt() ?? 0;
        if (stock <= 0) continue;
        final productId = p['id'] as String;
        final wac = (p['currentWac'] as num?)?.toDouble() ?? 0.0;
        await txn.insert(
          'stock_balances',
          {
            'productId': productId,
            'locationId': mainStoreId,
            'qty': stock,
            'updatedAt': now,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
        await txn.insert('stock_movements', {
          'id': 'open_${productId}_$n',
          'productId': productId,
          'locationId': mainStoreId,
          'qty': stock,
          'type': 'opening',
          'refType': 'migration',
          'refId': 'v21',
          'createdAt': now,
          'unitCost': wac,
        });
        n++;
      }
      await txn.insert('counters', {'key': 'inventory_opening_v21', 'value': 1});
    });
    Logger.info('✅ Backfilled opening stock balances for $n products');
  }
}
