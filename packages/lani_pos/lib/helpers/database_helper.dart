// lib/helpers/database_helper.dart
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:flutter/material.dart';
import '../helpers/category_ckb_data.dart';
import '../models/category.dart';
import '../models/user.dart';
import '../models/expenditure.dart';
import './logger.dart';
import './inventory_schema.dart';
import './app_paths.dart';
import '../sync/sync_outbox.dart';

class DatabaseHelper {
  /// Persisted deliveries (previously in-memory only).
  Future<void> ensureDeliveriesTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS deliveries (
        id TEXT PRIMARY KEY,
        customerName TEXT,
        address TEXT,
        phone TEXT,
        status TEXT,
        deliveredDate TEXT,
        itemsJson TEXT,
        deliveryFee REAL DEFAULT 0,
        subtotal REAL DEFAULT 0,
        discount REAL DEFAULT 0,
        total REAL DEFAULT 0,
        saleInvoiceId TEXT
      )
    ''');
  }

  /// remoteId links local autoincrement invoice lines to cloud UUIDs (prevents dupes on sync).
  Future<void> ensureInvoiceItemRemoteIds(Database db) async {
    for (final table in [
      'sale_invoice_items',
      'purchase_invoice_items',
      'return_invoice_items',
    ]) {
      try {
        final cols = await db.rawQuery('PRAGMA table_info($table)');
        if (cols.isEmpty) continue;
        final hasRemote = cols.any((c) => c['name'] == 'remoteId');
        if (!hasRemote) {
          await db.execute('ALTER TABLE $table ADD COLUMN remoteId TEXT');
        }
        await db.execute(
          'CREATE UNIQUE INDEX IF NOT EXISTS idx_${table}_remote_id ON $table(remoteId) WHERE remoteId IS NOT NULL',
        );
      } catch (e) {
        Logger.info('⚠️ ensureInvoiceItemRemoteIds($table): $e');
      }
    }
  }

  /// Ensures the 'users' table exists and has the isHidden column
  Future<void> ensureUsersTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS users (
        id TEXT PRIMARY KEY,
        username TEXT,
        password TEXT,
        role TEXT,
        name TEXT,
        phoneNumber TEXT,
        idNumber TEXT,
        isHidden INTEGER DEFAULT 0,
        lastLogin TEXT,
        activityLog TEXT
      )
    ''');
    // Add isHidden column if missing
    final columns = await db.rawQuery("PRAGMA table_info(users)");
    final hasIsHidden = columns.any((col) => col['name'] == 'isHidden');
    if (!hasIsHidden) {
      await db.execute('ALTER TABLE users ADD COLUMN isHidden INTEGER DEFAULT 0');
    }
    // Add lastLogin column if missing
    final hasLastLogin = columns.any((col) => col['name'] == 'lastLogin');
    if (!hasLastLogin) {
      await db.execute('ALTER TABLE users ADD COLUMN lastLogin TEXT');
    }
    // Add activityLog column if missing
    final hasActivityLog = columns.any((col) => col['name'] == 'activityLog');
    if (!hasActivityLog) {
      await db.execute('ALTER TABLE users ADD COLUMN activityLog TEXT');
    }
  }
  /// Ensures the 'wacAtSale' column exists in purchase_invoice_items, adds it if missing (robust, runs every startup)
  Future<void> ensurePurchaseInvoiceItemsWacAtSaleColumn(Database db) async {
    final columns = await db.rawQuery("PRAGMA table_info(purchase_invoice_items)");
    final hasWacAtSale = columns.any((col) => col['name'] == 'wacAtSale');
    if (!hasWacAtSale) {
      try {
        await db.execute('ALTER TABLE purchase_invoice_items ADD COLUMN wacAtSale REAL DEFAULT 0.0');
        Logger.info('✅ Added wacAtSale column to purchase_invoice_items table');
      } catch (e) {
        Logger.info('⚠️ Could not add wacAtSale column to purchase_invoice_items: $e');
      }
    }
  }
  /// Ensures the 'supplierId' and 'supplierName' columns exist in purchase_invoices, adds if missing (robust, runs every startup)
  Future<void> ensurePurchaseInvoicesSupplierColumns(Database db) async {
    final columns = await db.rawQuery("PRAGMA table_info(purchase_invoices)");
    final hasSupplierId = columns.any((col) => col['name'] == 'supplierId');
    if (!hasSupplierId) {
      try {
        await db.execute('ALTER TABLE purchase_invoices ADD COLUMN supplierId TEXT');
        Logger.info('✅ Added supplierId column to purchase_invoices table');
      } catch (e) {
        Logger.info('⚠️ Could not add supplierId column to purchase_invoices: $e');
      }
    }
    final hasSupplierName = columns.any((col) => col['name'] == 'supplierName');
    if (!hasSupplierName) {
      try {
        await db.execute('ALTER TABLE purchase_invoices ADD COLUMN supplierName TEXT');
        Logger.info('✅ Added supplierName column to purchase_invoices table');
      } catch (e) {
        Logger.info('⚠️ Could not add supplierName column to purchase_invoices: $e');
      }
    }
  }
  /// Optional product photos (single imagePath + multi imagesJson).
  Future<void> ensureProductImageAndColorsColumns(Database db) async {
    final columns = await db.rawQuery('PRAGMA table_info(products)');
    final hasImagePath = columns.any((col) => col['name'] == 'imagePath');
    if (!hasImagePath) {
      try {
        await db.execute('ALTER TABLE products ADD COLUMN imagePath TEXT');
        Logger.info('✅ Added imagePath column to products table');
      } catch (e) {
        Logger.info('⚠️ Could not add imagePath column: $e');
      }
    }
    final hasImagesJson = columns.any((col) => col['name'] == 'imagesJson');
    if (!hasImagesJson) {
      try {
        await db.execute('ALTER TABLE products ADD COLUMN imagesJson TEXT');
        Logger.info('✅ Added imagesJson column to products table');
      } catch (e) {
        Logger.info('⚠️ Could not add imagesJson column: $e');
      }
    }
    // Migrate legacy single imagePath into imagesJson when needed.
    try {
      await db.execute(
        "UPDATE products SET imagesJson = imagePath "
        "WHERE (imagesJson IS NULL OR imagesJson = '') "
        "AND imagePath IS NOT NULL AND imagePath != ''",
      );
    } catch (e) {
      Logger.info('⚠️ Could not migrate imagePath to imagesJson: $e');
    }
  }

  /// Selected photo path on each sold line item.
  Future<void> ensureSaleInvoiceItemsSelectedColorColumn(Database db) async {
    final columns = await db.rawQuery('PRAGMA table_info(sale_invoice_items)');
    final hasSelectedImage = columns.any((col) => col['name'] == 'selectedImagePath');
    if (!hasSelectedImage) {
      try {
        await db.execute('ALTER TABLE sale_invoice_items ADD COLUMN selectedImagePath TEXT');
        Logger.info('✅ Added selectedImagePath column to sale_invoice_items table');
      } catch (e) {
        Logger.info('⚠️ Could not add selectedImagePath column: $e');
      }
    }
    // Keep legacy selectedColor if missing (older installs); copy path into new column.
    final refreshed = await db.rawQuery('PRAGMA table_info(sale_invoice_items)');
    final hasSelectedColor = refreshed.any((col) => col['name'] == 'selectedColor');
    if (!hasSelectedColor) {
      try {
        await db.execute('ALTER TABLE sale_invoice_items ADD COLUMN selectedColor TEXT');
      } catch (_) {}
    }
    try {
      await db.execute(
        "UPDATE sale_invoice_items SET selectedImagePath = selectedColor "
        "WHERE (selectedImagePath IS NULL OR selectedImagePath = '') "
        "AND selectedColor IS NOT NULL AND selectedColor != ''",
      );
    } catch (_) {}
  }

  /// Ensures the 'note' column exists in sale_invoice_items, adds it if missing (robust, runs every startup)
  Future<void> ensureSaleInvoiceItemsNoteColumn(Database db) async {
    final columns = await db.rawQuery("PRAGMA table_info(sale_invoice_items)");
    final hasNote = columns.any((col) => col['name'] == 'note');
    if (!hasNote) {
      try {
        await db.execute('ALTER TABLE sale_invoice_items ADD COLUMN note TEXT');
        Logger.info('✅ Added note column to sale_invoice_items table');
      } catch (e) {
        Logger.info('⚠️ Could not add note column to sale_invoice_items: $e');
      }
    }
  }
  Future<void> ensureCurrentWacColumn(Database db) async {
    // Check if 'currentWac' column exists, add if missing
    final columns = await db.rawQuery("PRAGMA table_info(products)");
    final hasCurrentWac = columns.any((col) => col['name'] == 'currentWac');
    if (!hasCurrentWac) {
      await db.execute('ALTER TABLE products ADD COLUMN currentWac REAL DEFAULT 0.0');
      Logger.info('✅ Added currentWac column to products table');
    }
  }

  Future<void> ensureProductPriceColumns(Database db) async {
    final columns = await db.rawQuery("PRAGMA table_info(products)");

    final hasPrice = columns.any((col) => col['name'] == 'price');
    if (!hasPrice) {
      await db.execute('ALTER TABLE products ADD COLUMN price REAL DEFAULT 0.0');
      Logger.info('✅ Added price column to products table');
    }

    final hasWholesalePrice = columns.any((col) => col['name'] == 'wholesalePrice');
    if (!hasWholesalePrice) {
      await db.execute('ALTER TABLE products ADD COLUMN wholesalePrice REAL DEFAULT 0.0');
      Logger.info('✅ Added wholesalePrice column to products table');
    }

    final hasWholesalerPrice = columns.any((col) => col['name'] == 'wholesalerPrice');
    if (!hasWholesalerPrice) {
      await db.execute('ALTER TABLE products ADD COLUMN wholesalerPrice REAL DEFAULT 0.0');
      Logger.info('✅ Added wholesalerPrice column to products table');
    }
  }

  Future<void> ensureWacAtSaleColumn(Database db) async {
    // Check if 'wacAtSale' column exists in sale_invoice_items, add if missing
    final columns = await db.rawQuery("PRAGMA table_info(sale_invoice_items)");
    final hasWacAtSale = columns.any((col) => col['name'] == 'wacAtSale');
    if (!hasWacAtSale) {
      await db.execute('ALTER TABLE sale_invoice_items ADD COLUMN wacAtSale REAL DEFAULT 0.0');
      Logger.info('✅ Added wacAtSale column to sale_invoice_items table');
    }
  }
  /// Seed all categories from category_ckb_data.dart into the database (Kurdish).
  /// Runs only when the categories table is empty to avoid duplicates every launch.
  Future<void> seedAllCategories() async {
    final db = await database;
    final countRows = await db.rawQuery('SELECT COUNT(*) AS c FROM categories');
    final existing = (countRows.isNotEmpty ? countRows.first['c'] as int? : 0) ?? 0;
    if (existing > 0) return;

    final iconMap = CategoryIcons.businessIcons;
    final color = Colors.blue;
    final batch = db.batch();
    for (final cat in advancedMarketCategoriesCkb) {
      final name = cat['ckb'] ?? cat['name'] ?? '';
      if (name.isEmpty) continue;
      final engName = cat['name'] ?? '';
      final IconData icon = iconMap[engName] ?? Icons.category_outlined;
      batch.insert('categories', {
        'id': UniqueKey().toString(),
        'name': name,
        'iconCodePoint': icon.codePoint,
        'colorValue': color.toARGB32(),
        'description': '',
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    await batch.commit(noResult: true);
  }

  /// Wipe all business tables (remote security command). Keeps schema; reseeds admin on next login.
  Future<void> wipeAllBusinessData() async {
    final db = await database;
    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'",
    );
    await db.execute('PRAGMA foreign_keys = OFF');
    for (final t in tables) {
      final name = t['name']?.toString();
      if (name == null || name.isEmpty) continue;
      try {
        await db.delete(name);
      } catch (_) {}
    }
    await db.execute('PRAGMA foreign_keys = ON');
  }

  /// Close the open database so files can be replaced (e.g. restore backup).
  Future<void> closeDatabase() async {
    if (_database != null) {
      if (_database!.isOpen) {
        await _database!.close();
      }
      _database = null;
    }
  }

  static final DatabaseHelper _instance = DatabaseHelper._internal();
  factory DatabaseHelper() => _instance;
  DatabaseHelper._internal();

  static Database? _database;
  static bool _ffiInitialized = false;

  /// Widget/unit-test override so [getDbPath] skips path_provider (MissingPlugin).
  static String? _debugDbPathForTest;

  /// Point SQLite at a temp file for deterministic Flutter tests (phone-shell E5).
  @visibleForTesting
  static void debugSetDbPathForTest(String? path) {
    _debugDbPathForTest = path;
  }

  /// Close + clear test override. Safe to call from tearDown (timeouts force-null).
  @visibleForTesting
  static Future<void> debugResetForTest() async {
    try {
      await _instance.closeDatabase().timeout(const Duration(seconds: 2));
    } catch (_) {
      _database = null;
    }
    _debugDbPathForTest = null;
  }

  static Future<String> getDbPath() async {
    final override = _debugDbPathForTest;
    if (override != null && override.isNotEmpty) {
      return override;
    }

    // Prefer existing pre-Lani DB if present; otherwise lanicenter_pos.
    if (Platform.isWindows) {
      final appData = Platform.environment['APPDATA'];
      if (appData != null && appData.isNotEmpty) {
        final legacy = p.join(
          appData,
          AppPaths.preLaniAppFolder,
          'databace',
          '${AppPaths.preLaniAppFolder}.db',
        );
        if (await File(legacy).exists()) return legacy;
        return p.join(
          appData,
          AppPaths.currentAppFolder,
          'databace',
          '${AppPaths.currentAppFolder}.db',
        );
      }
    }

    final support = await getApplicationSupportDirectory();
    final legacy = p.join(
      p.dirname(support.path),
      AppPaths.preLaniAppFolder,
      'databace',
      '${AppPaths.preLaniAppFolder}.db',
    );
    if (await File(legacy).exists()) return legacy;

    return p.join(
      support.path,
      AppPaths.currentAppFolder,
      'databace',
      '${AppPaths.currentAppFolder}.db',
    );
  }

  Future<Database> get database async {
    if (!_ffiInitialized && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      _ffiInitialized = true;
    }

    if (_database != null && _database!.isOpen) return _database!;
    _database = await _initDb();
    return _database!;
  }

  Future<Database> _initDb() async {
    final path = await getDbPath();

    // Parent dirs are not created automatically on Android.
    await Directory(p.dirname(path)).create(recursive: true);

    if (kDebugMode) {
      Logger.info('--- NEW DATABASE PATH: $path ---');
    }

    final db = await openDatabase(
      path,
      version: 22, // Accountant close day and period lock
      onConfigure: (db) async {
        // Enforce relational integrity and better concurrent-read behavior.
        await db.execute('PRAGMA foreign_keys = ON');
        // Android sqflite: journal_mode returns a row, so use rawQuery (not execute).
        await db.rawQuery('PRAGMA journal_mode = WAL');
      },
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
    await ensureUsersTable(db);
    await ensureCurrentWacColumn(db);
    await ensureProductPriceColumns(db);
    await ensureWacAtSaleColumn(db);
    await ensureSaleInvoiceItemsNoteColumn(db);
    await ensureProductImageAndColorsColumns(db);
    await ensureSaleInvoiceItemsSelectedColorColumn(db);
    await ensurePurchaseInvoicesSupplierColumns(db);
    await ensurePurchaseInvoiceItemsWacAtSaleColumn(db);
    await ensureExpendituresTable(db);
    await ensureCategoriesOrderIndex(db);
    await fixWholesalePackPricesStoredAsUnit(db);
    await InventorySchema.ensureInventorySchema(db);
    await ensureDeliveriesTable(db);
    await ensureAccountantCloseTables(db);
    await ensureInvoiceItemRemoteIds(db);
    await SyncOutbox.instance.ensureTable(db);
    return db;
  }

  /// One-time: pack (12 pcs) prices wrongly saved as unit → divide by 12.
  /// Detects cases where wholesale/wholesaler is higher than retail piece price.
  Future<void> fixWholesalePackPricesStoredAsUnit(Database db) async {
    try {
      final flag = await db.query('counters', where: 'key = ?', whereArgs: ['fixed_wholesale_pack_v1']);
      if (flag.isNotEmpty) return;

      final wholesaleFixed = await db.rawUpdate(
        'UPDATE products SET wholesalePrice = wholesalePrice / 12.0 '
        'WHERE wholesalePrice > price AND price > 0 AND wholesalePrice > 0',
      );
      final wholesalerFixed = await db.rawUpdate(
        'UPDATE products SET wholesalerPrice = wholesalerPrice / 12.0 '
        'WHERE wholesalerPrice > price AND price > 0 AND wholesalerPrice > 0',
      );
      await db.insert('counters', {'key': 'fixed_wholesale_pack_v1', 'value': 1});
      Logger.info('✅ Fixed wholesale pack-as-unit prices: wholesale=$wholesaleFixed, wholesaler=$wholesalerFixed');
    } catch (e) {
      Logger.info('⚠️ Could not fix wholesale pack prices: $e');
    }
  }

  /// Ensure categories table has orderIndex column (for older DBs)
  Future<void> ensureCategoriesOrderIndex(Database db) async {
    try {
      final cols = await db.rawQuery("PRAGMA table_info(categories)");
      final hasOrderIndex = cols.any((c) => c['name'] == 'orderIndex');
      if (!hasOrderIndex) {
        await db.execute('ALTER TABLE categories ADD COLUMN orderIndex INTEGER DEFAULT 0');
        Logger.info('✅ Added orderIndex column to categories (runtime)');
      }
    } catch (e) {
      // Log and continue; other code will fall back to unordered queries where necessary
      Logger.info('⚠️ ensureCategoriesOrderIndex failed: $e');
    }
  }

  Future<void> ensureAccountantCloseTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS day_closes (
        day TEXT PRIMARY KEY,
        expectedCash REAL NOT NULL,
        countedCash REAL NOT NULL,
        difference REAL NOT NULL,
        closedBy TEXT,
        closedAt TEXT NOT NULL,
        note TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS period_locks (
        period TEXT PRIMARY KEY,
        lockedBy TEXT,
        lockedAt TEXT NOT NULL
      )
    ''');
  }

  /// Ensures the expenditures table exists and has necessary columns
  Future<void> ensureExpendituresTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS expenditures (
        id TEXT PRIMARY KEY,
        date TEXT,
        amount REAL,
        currency TEXT,
        category TEXT,
        vendor TEXT,
        note TEXT,
        isDeleted INTEGER DEFAULT 0
      )
    ''');
    // Defensive: ensure columns exist (for older DBs)
    final columns = await db.rawQuery("PRAGMA table_info(expenditures)");
    final hasCurrency = columns.any((c) => c['name'] == 'currency');
    if (!hasCurrency) {
      try {
        await db.execute('ALTER TABLE expenditures ADD COLUMN currency TEXT').catchError((_) {});
      } catch (_) {}
    }
  }

  // User CRUD
  Future<void> insertUser(User user) async {
    final db = await database;
    await db.insert('users', {
      'id': user.id,
      'username': user.username,
      'password': user.password,
      'role': user.role.toString().split('.').last,
      'name': user.name,
      'phoneNumber': user.phoneNumber,
      'idNumber': user.idNumber,
      'isHidden': user.isHidden ? 1 : 0,
      'lastLogin': user.lastLogin,
      'activityLog': user.activityLog,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<User>> getAllUsers() async {
    final db = await database;
    final result = await db.query('users');
    return result.map((row) {
      final roleRaw = (row['role'] as String?)?.trim() ?? 'cashier';
      return User(
        id: (row['id'] as String?) ?? '',
        username: (row['username'] as String?) ?? '',
        password: (row['password'] as String?) ?? '',
        role: UserRole.values.firstWhere(
          (e) => e.toString().split('.').last == roleRaw,
          orElse: () => UserRole.cashier,
        ),
        name: (row['name'] as String?) ?? '',
        phoneNumber: (row['phoneNumber'] as String?) ?? '',
        idNumber: (row['idNumber'] as String?) ?? '',
        isHidden: (row['isHidden'] ?? 0) == 1,
        lastLogin: row['lastLogin'] as String?,
        activityLog: row['activityLog'] as String?,
      );
    }).where((u) => u.id.isNotEmpty && u.username.isNotEmpty).toList();
  }

  Future<void> updateUser(User user) async {
    final db = await database;
    await db.update('users', {
      'username': user.username,
      'password': user.password,
      'role': user.role.toString().split('.').last,
      'name': user.name,
      'phoneNumber': user.phoneNumber,
      'idNumber': user.idNumber,
      'isHidden': user.isHidden ? 1 : 0,
      'lastLogin': user.lastLogin,
      'activityLog': user.activityLog,
    }, where: 'id = ?', whereArgs: [user.id]);
  }

  Future<void> deleteUser(String id) async {
    final db = await database;
    await db.delete('users', where: 'id = ?', whereArgs: [id]);
  }

  Future<bool> hasUserActivity(String userId) async {
    final db = await database;
    final sale = await db.rawQuery(
      'SELECT 1 FROM sale_invoices WHERE userId = ? LIMIT 1',
      [userId],
    );
    if (sale.isNotEmpty) return true;

    final purchase = await db.rawQuery(
      'SELECT 1 FROM purchase_invoices WHERE userId = ? LIMIT 1',
      [userId],
    );
    if (purchase.isNotEmpty) return true;

    final ret = await db.rawQuery(
      'SELECT 1 FROM return_invoices WHERE userId = ? LIMIT 1',
      [userId],
    );
    return ret.isNotEmpty;
  }

  // Expenditure CRUD
  Future<void> insertExpenditure(Expenditure e) async {
    final db = await database;
    await db.insert('expenditures', e.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Expenditure>> getExpenditures({DateTime? from, DateTime? to, bool includeDeleted = false}) async {
    final db = await database;
    final whereClauses = <String>[];
    final whereArgs = <dynamic>[];
    if (from != null) {
      whereClauses.add('date >= ?');
      whereArgs.add(from.toIso8601String());
    }
    if (to != null) {
      whereClauses.add('date <= ?');
      whereArgs.add(to.toIso8601String());
    }
    if (!includeDeleted) {
      whereClauses.add('isDeleted = 0');
    }
    final where = whereClauses.isEmpty ? null : whereClauses.join(' AND ');
    final rows = await db.query('expenditures', where: where, whereArgs: whereArgs);
    return rows.map((r) => Expenditure.fromMap(r)).toList();
  }

  Future<void> updateExpenditure(Expenditure e) async {
    final db = await database;
    await db.update('expenditures', e.toMap(), where: 'id = ?', whereArgs: [e.id]);
  }

  Future<void> markExpenditureDeleted(String id, {bool deleted = true}) async {
    final db = await database;
    await db.update('expenditures', {'isDeleted': deleted ? 1 : 0}, where: 'id = ?', whereArgs: [id]);
  }

  Future<double> getTotalExpenditureInRange(DateTime? from, DateTime? to) async {
    final db = await database;
    final whereClauses = <String>[];
    final whereArgs = <dynamic>[];
    if (from != null) {
      whereClauses.add('date >= ?');
      whereArgs.add(from.toIso8601String());
    }
    if (to != null) {
      whereClauses.add('date <= ?');
      whereArgs.add(to.toIso8601String());
    }
    whereClauses.add('isDeleted = 0');
    final where = whereClauses.join(' AND ');
    final result = await db.rawQuery('SELECT SUM(amount) as total FROM expenditures WHERE $where', whereArgs);
    final total = result.first['total'];
    if (total == null) return 0.0;
    return (total as num).toDouble();
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    await ensureAccountantCloseTables(db);
    // Ensure counters table exists for upgraded installations.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS counters (
        key TEXT PRIMARY KEY,
        value INTEGER
      )
    ''');

    // Add reason column to return_invoices if not exists
    final returnInvoicesColumns = await db.rawQuery("PRAGMA table_info(return_invoices)");
    final hasReason = returnInvoicesColumns.any((col) => col['name'] == 'reason');
    if (!hasReason) {
      await db.execute('ALTER TABLE return_invoices ADD COLUMN reason TEXT').catchError((e) {});
    }
    if (oldVersion < 13) {
      // Add wacAtSale column to return_invoice_items if not exists
      final columns = await db.rawQuery("PRAGMA table_info(return_invoice_items)");
      final hasWacAtSale = columns.any((col) => col['name'] == 'wacAtSale');
      if (!hasWacAtSale) {
        await db.execute('ALTER TABLE return_invoice_items ADD COLUMN wacAtSale REAL DEFAULT 0.0').catchError((e) {});
      }
    }
    if (oldVersion < 12) {
      // Add note column to return_invoice_items if not exists
      final columns = await db.rawQuery("PRAGMA table_info(return_invoice_items)");
      final hasNote = columns.any((col) => col['name'] == 'note');
      if (!hasNote) {
        await db.execute('ALTER TABLE return_invoice_items ADD COLUMN note TEXT').catchError((e) {});
      }
    }
    if (oldVersion < 10) {
      // Add note column to purchase_invoice_items if not exists
      await db.execute('ALTER TABLE purchase_invoice_items ADD COLUMN note TEXT').catchError((e) {});
      // Add note column to sale_invoice_items if not exists
      final saleInvoiceItemsColumns = await db.rawQuery("PRAGMA table_info(sale_invoice_items)");
      final hasNote = saleInvoiceItemsColumns.any((col) => col['name'] == 'note');
      if (!hasNote) {
        await db.execute('ALTER TABLE sale_invoice_items ADD COLUMN note TEXT').catchError((e) {});
      }
    }
    if (oldVersion < 9) {
      // Ensure suppliers table exists for all upgrades
      await db.execute('''
        CREATE TABLE IF NOT EXISTS suppliers (
          id TEXT PRIMARY KEY,
          name TEXT,
          phone TEXT,
          address TEXT,
          email TEXT,
          notes TEXT
        )
      ''');
    }
    if (oldVersion < 8) {
      // Add supplierId and supplierName to purchase_invoices
      await db.execute('ALTER TABLE purchase_invoices ADD COLUMN supplierId TEXT').catchError((e) {});
      await db.execute('ALTER TABLE purchase_invoices ADD COLUMN supplierName TEXT').catchError((e) {});
    }
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE sale_invoices ADD COLUMN discount REAL DEFAULT 0.0').catchError((e) {});
    }
    // Ensure categories table has orderIndex for ordering in UI
    try {
      final catColumns = await db.rawQuery("PRAGMA table_info(categories)");
      final hasOrderIndex = catColumns.any((col) => col['name'] == 'orderIndex');
      if (!hasOrderIndex) {
        await db.execute('ALTER TABLE categories ADD COLUMN orderIndex INTEGER DEFAULT 0').catchError((e) {});
        Logger.info('✅ Added orderIndex to categories');
      }
    } catch (e) {
      Logger.info('⚠️ Could not ensure orderIndex on categories: $e');
    }
    if (oldVersion < 3) {
      await db.execute('ALTER TABLE products ADD COLUMN stock INTEGER DEFAULT 0').catchError((e) {});
    }
    if (oldVersion < 4) {
      // Add categoryName column and enhanced category features
  await db.execute('ALTER TABLE products ADD COLUMN categoryName TEXT').catchError((e) {});
  await db.execute('ALTER TABLE categories ADD COLUMN colorValue INTEGER DEFAULT ${Colors.blue.toARGB32()}').catchError((e) {});
      await db.execute('ALTER TABLE categories ADD COLUMN description TEXT DEFAULT ""').catchError((e) {});
      
      // Migrate existing category IDs to names
      await _migrateCategoryIdsToNames(db);
    }
    if (oldVersion < 5) {
      // Add dual-currency columns to debt_transactions
      await db.execute('ALTER TABLE debt_transactions ADD COLUMN amountIqd REAL').catchError((e) {});
      await db.execute('ALTER TABLE debt_transactions ADD COLUMN amountUsd REAL').catchError((e) {});
      await db.execute('ALTER TABLE debt_transactions ADD COLUMN exchangeRate REAL').catchError((e) {});
      // Optional: Migrate old data if needed (set amountIqd = amount, amountUsd = amount / currentRate, exchangeRate = currentRate)
    }
    if (oldVersion < 15) {
      // Neutralize legacy book/library category names for the market app.
      await db.execute("""
        UPDATE categories
        SET name = CASE
          WHEN lower(name) LIKE '%book%' OR lower(name) LIKE '%books%' OR lower(name) LIKE '%library%' THEN 'کاڵای گشتی'
          ELSE name
        END
      """).catchError((e) {});
    }
    if (oldVersion < 16) {
      await db.execute('ALTER TABLE products ADD COLUMN price REAL DEFAULT 0.0').catchError((e) {});
      await db.execute('ALTER TABLE products ADD COLUMN wholesalePrice REAL DEFAULT 0.0').catchError((e) {});
      await db.execute('ALTER TABLE products ADD COLUMN wholesalerPrice REAL DEFAULT 0.0').catchError((e) {});
    }
    if (oldVersion < 17) {
      await _dropDeprecatedProductColumns(db);
    }
    if (oldVersion < 21) {
      await InventorySchema.ensureInventorySchema(db);
    }
  }

  Future<void> _dropDeprecatedProductColumns(Database db) async {
    final columns = await db.rawQuery("PRAGMA table_info(products)");
    final columnNames = columns
        .map((c) => c['name']?.toString() ?? '')
        .where((name) => name.isNotEmpty)
        .toSet();

    const deprecated = {
      'author',
      'language',
      'pages',
      'lowStockThreshold',
      'publisher',
      'translator',
      'printing',
      'year',
      'printRotation',
      'ownership',
      'weight',
    };

    final hasDeprecated = deprecated.any(columnNames.contains);
    if (!hasDeprecated) return;

    await db.transaction((txn) async {
      await txn.execute('''
        CREATE TABLE products_new (
          id TEXT PRIMARY KEY,
          barcode TEXT UNIQUE,
          name TEXT,
          categoryId TEXT,
          categoryName TEXT,
          summary TEXT,
          size TEXT,
          stock INTEGER DEFAULT 0,
          currentWac REAL DEFAULT 0.0,
          price REAL DEFAULT 0.0,
          wholesalePrice REAL DEFAULT 0.0,
          wholesalerPrice REAL DEFAULT 0.0
        )
      ''');

      await txn.execute('''
        INSERT INTO products_new (
          id,
          barcode,
          name,
          categoryId,
          categoryName,
          summary,
          size,
          stock,
          currentWac,
          price,
          wholesalePrice,
          wholesalerPrice
        )
        SELECT
          id,
          barcode,
          name,
          categoryId,
          COALESCE(categoryName, categoryId, ''),
          summary,
          size,
          COALESCE(stock, 0),
          COALESCE(currentWac, 0.0),
          COALESCE(price, 0.0),
          COALESCE(wholesalePrice, 0.0),
          COALESCE(wholesalerPrice, 0.0)
        FROM products
      ''');

      await txn.execute('DROP TABLE products');
      await txn.execute('ALTER TABLE products_new RENAME TO products');
    });
    Logger.info('✅ Dropped deprecated product columns and rebuilt products table');
  }

  Future<void> _migrateCategoryIdsToNames(Database db) async {
    try {
      Logger.info('🔄 Migrating category IDs to names...');
      
      // Get all categories
      final categories = await db.query('categories');
      final categoryMap = <String, String>{};
      
      for (final category in categories) {
        categoryMap[category['id'] as String] = category['name'] as String;
      }
      
      // Update products to use category names
      for (final entry in categoryMap.entries) {
        await db.execute('''
          UPDATE products 
          SET categoryName = ?
          WHERE categoryId = ? AND (categoryName IS NULL OR categoryName = '')
        ''', [entry.value, entry.key]);
      }
      
      Logger.info('✅ Category migration completed');
    } catch (e) {
      Logger.error('❌ Error during category migration: $e');
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE suppliers (
        id TEXT PRIMARY KEY,
        name TEXT,
        phone TEXT,
        address TEXT,
        email TEXT,
        notes TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE products (
        id TEXT PRIMARY KEY,
        barcode TEXT UNIQUE,
        name TEXT,
        categoryId TEXT,
        categoryName TEXT,
        summary TEXT,
        size TEXT,
        stock INTEGER DEFAULT 0,
        currentWac REAL DEFAULT 0.0,
        price REAL DEFAULT 0.0,
        wholesalePrice REAL DEFAULT 0.0,
        wholesalerPrice REAL DEFAULT 0.0,
        imagePath TEXT,
        imagesJson TEXT,
        lowStockThreshold INTEGER DEFAULT 5,
        unitsPerPack INTEGER DEFAULT 1,
        trackLots INTEGER DEFAULT 0,
        reorderPoint INTEGER,
        reorderQty INTEGER
      )
    ''');
    await InventorySchema.ensureInventorySchema(db);

    await db.execute('''
      CREATE TABLE purchase_invoices (
        id TEXT PRIMARY KEY,
        invoiceNumber TEXT,
        companyName TEXT,
        date TEXT,
        userId TEXT,
        status TEXT,
        accountantNotes TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE purchase_invoice_items (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  invoiceId TEXT,
  productId TEXT,
  productName TEXT,
  quantity INTEGER,
  purchasePrice REAL,
  salePrice REAL,
  note TEXT,
  purchasePriceUsd REAL DEFAULT 0.0,
  purchasePriceIqd REAL DEFAULT 0.0,
  salePriceUsd REAL DEFAULT 0.0,
  salePriceIqd REAL DEFAULT 0.0,
  FOREIGN KEY (invoiceId) REFERENCES purchase_invoices (id) ON DELETE CASCADE
      )
    ''');

     await db.execute('''
      CREATE TABLE sale_invoices (
        id TEXT PRIMARY KEY,
        customerId TEXT,
        customerName TEXT,
        paymentMethod TEXT,
        totalAmount REAL,
        totalAmountUsd REAL DEFAULT 0.0,
        totalAmountIqd REAL DEFAULT 0.0,
        discount REAL DEFAULT 0.0,
        discountUsd REAL DEFAULT 0.0,
        discountIqd REAL DEFAULT 0.0,
        amountPaid REAL,
        amountPaidUsd REAL DEFAULT 0.0,
        amountPaidIqd REAL DEFAULT 0.0,
        changeDue REAL,
        changeDueUsd REAL DEFAULT 0.0,
        changeDueIqd REAL DEFAULT 0.0,
        date TEXT,
        userId TEXT,
        status TEXT,
        accountantNotes TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE sale_invoice_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        invoiceId TEXT,
        productId TEXT,
        productName TEXT,
        quantity INTEGER,
        purchasePrice REAL,
        purchasePriceUsd REAL DEFAULT 0.0,
        purchasePriceIqd REAL DEFAULT 0.0,
        salePrice REAL,
        salePriceUsd REAL DEFAULT 0.0,
        salePriceIqd REAL DEFAULT 0.0,
        wacAtSale REAL DEFAULT 0.0,
        selectedImagePath TEXT,
        FOREIGN KEY (invoiceId) REFERENCES sale_invoices (id) ON DELETE CASCADE
      )
    ''');

     await db.execute('''
      CREATE TABLE return_invoices (
        id TEXT PRIMARY KEY,
        returnInvoiceNumber TEXT,
        originalSaleInvoiceId TEXT,
        date TEXT,
        userId TEXT,
        reason TEXT,
        status TEXT,
        accountantNotes TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE return_invoice_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        returnInvoiceId TEXT,
        productId TEXT,
        productName TEXT,
        quantity INTEGER,
        purchasePrice REAL,
        purchasePriceUsd REAL DEFAULT 0.0,
        purchasePriceIqd REAL DEFAULT 0.0,
        salePrice REAL,
        salePriceUsd REAL DEFAULT 0.0,
        salePriceIqd REAL DEFAULT 0.0,
        note TEXT,
        wacAtSale REAL DEFAULT 0.0,
        FOREIGN KEY (returnInvoiceId) REFERENCES return_invoices (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE customers (
        id TEXT PRIMARY KEY,
        name TEXT,
        phone TEXT,
        address TEXT,
        totalDebt REAL
      )
    ''');
    await db.execute('''
      CREATE TABLE debt_transactions (
        id TEXT PRIMARY KEY,
        customerId TEXT,
        description TEXT,
        amount REAL,
        amountIqd REAL,
        amountUsd REAL,
        exchangeRate REAL,
        type TEXT,
        date TEXT,
        FOREIGN KEY (customerId) REFERENCES customers (id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE categories (
        id TEXT PRIMARY KEY,
        name TEXT,
        iconCodePoint INTEGER,
        colorValue INTEGER,
        description TEXT,
        orderIndex INTEGER DEFAULT 0
      )
    ''');
    // Counters table to store sequence values (e.g., next invoice numbers)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS counters (
        key TEXT PRIMARY KEY,
        value INTEGER
      )
    ''');
  }

  // orderIndex migration is handled below in the main _onUpgrade flow

  /// Return the next integer counter for the given key.
  /// Ensures atomic increment using a transaction.
  Future<int> getNextCounter(String key) async {
    final db = await database;
    final next = await db.transaction<int>((txn) async {
      final rows = await txn.query('counters', where: 'key = ?', whereArgs: [key]);
      if (rows.isEmpty) {
        await txn.insert('counters', {'key': key, 'value': 1});
        return 1;
      } else {
        final current = (rows.first['value'] as int?) ?? 0;
        final value = current + 1;
        await txn.update('counters', {'value': value}, where: 'key = ?', whereArgs: [key]);
        return value;
      }
    });
    // Best-effort cloud sync so other devices take GREATEST(counter).
    try {
      // ignore: avoid_dynamic_calls
      await SyncOutbox.instance.enqueue(
        entityType: 'counters',
        entityId: key,
        operation: 'upsert',
        payload: {'key': key, 'value': next},
      );
    } catch (_) {}
    return next;
  }
}