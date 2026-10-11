import 'dart:io';
import 'package:file_picker/file_picker.dart' show FileType;
import 'package:flutter/foundation.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../helpers/database_helper.dart';
import '../helpers/picked_file_helper.dart';
import '../helpers/platform_capabilities.dart';

class RestoreProductsHelper {
  /// Imports products from a backup `.db`.
  ///
  /// - [dbPath]: if null, opens a file picker.
  /// - New barcodes → inserted.
  /// - Existing barcodes → catalog fields updated (prices, name, photos…).
  ///   Stock/WAC are updated too so phone data-entry can push inventory;
  ///   run this on the PC *before* selling if the phone changed stock.
  ///
  /// Returns `added`, `updated`, `skipped`.
  ///
  /// [intoDatabase] overrides the live POS DB (used by offline E7 merge tests).
  static Future<Map<String, int>> importProductsFromBackup({
    String? dbPath,
    Database? intoDatabase,
  }) async {
    final Map<String, int> summary = {'added': 0, 'updated': 0, 'skipped': 0};
    try {
      String? backupPath = dbPath;
      if (backupPath == null) {
        final paths = await PickedFileHelper.pickAndMaterialize(
          type: FileType.custom,
          allowedExtensions: const ['db'],
          dialogTitle: 'Select a backup DB to import products from',
        );
        if (paths.isEmpty) return summary;
        backupPath = paths.first;
      }

      if (!File(backupPath).existsSync()) {
        debugPrint('Import products: backup file missing at $backupPath');
        return summary;
      }

      final Database backupDb = await _openReadOnly(backupPath);
      List<Map<String, Object?>> backupRows = [];
      try {
        backupRows = await backupDb.query('products');
      } catch (e) {
        await backupDb.close();
        rethrow;
      }
      await backupDb.close();

      if (backupRows.isEmpty) {
        return summary;
      }

      final db = intoDatabase ?? await DatabaseHelper().database;

      for (final row in backupRows) {
        try {
          final barcode = (row['barcode'] ?? '').toString();
          if (barcode.isEmpty) {
            summary['skipped'] = summary['skipped']! + 1;
            continue;
          }
          final existing = await db.query('products', where: 'barcode = ?', whereArgs: [barcode]);
          final data = Map<String, Object?>.from(row);

          if (existing.isEmpty) {
            await db.insert('products', data, conflictAlgorithm: ConflictAlgorithm.replace);
            summary['added'] = summary['added']! + 1;
            continue;
          }

          // Keep local id; update catalog from phone/cloud backup.
          final localId = existing.first['id'];
          data['id'] = localId;
          await db.update('products', data, where: 'id = ?', whereArgs: [localId]);
          summary['updated'] = summary['updated']! + 1;
        } catch (e) {
          summary['skipped'] = summary['skipped']! + 1;
        }
      }

      // Inventory-aware merge: balances + movements from backup when tables exist.
      try {
        await _mergeInventoryTables(backupPath, db);
      } catch (e) {
        debugPrint('Inventory merge skipped: $e');
      }

      // Stocktaking / counts merge (keeps local sales).
      try {
        final countSummary = await mergeCountsFromBackup(backupPath: backupPath, localDb: db);
        summary['countsAdded'] = countSummary['countsAdded'] ?? 0;
        summary['countsUpdated'] = countSummary['countsUpdated'] ?? 0;
        summary['countLines'] = countSummary['countLines'] ?? 0;
      } catch (e) {
        debugPrint('Count merge skipped: $e');
      }

      return summary;
    } catch (e) {
      debugPrint('Error importing products: $e');
      return {'added': 0, 'updated': 0, 'skipped': 0};
    }
  }

  /// Merge stock_balances / stock_movements using newer updatedAt / createdAt.
  /// Remaps backup product IDs → local IDs by barcode (critical for phone↔PC).
  static Future<void> _mergeInventoryTables(String backupPath, Database localDb) async {
    final backupDb = await _openReadOnly(backupPath);
    try {
      final hasBal = await backupDb.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='stock_balances'",
      );
      if (hasBal.isEmpty) return;

      final idMap = await _buildBackupProductIdMap(backupDb, localDb);

      final balRows = await backupDb.query('stock_balances');
      for (final row in balRows) {
        final productId = row['productId'] as String?;
        final locationId = row['locationId'] as String?;
        if (productId == null || locationId == null) continue;
        final resolvedId = idMap[productId];
        if (resolvedId == null) continue;

        final existing = await localDb.query(
          'stock_balances',
          where: 'productId = ? AND locationId = ?',
          whereArgs: [resolvedId, locationId],
          limit: 1,
        );
        final remoteUpdated = row['updatedAt']?.toString() ?? '';
        final payload = Map<String, Object?>.from(row)..['productId'] = resolvedId;
        if (existing.isEmpty) {
          await localDb.insert(
            'stock_balances',
            payload,
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        } else {
          final localUpdated = existing.first['updatedAt']?.toString() ?? '';
          if (remoteUpdated.compareTo(localUpdated) >= 0) {
            await localDb.insert(
              'stock_balances',
              payload,
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
        }
      }

      final hasMov = await backupDb.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='stock_movements'",
      );
      if (hasMov.isNotEmpty) {
        final movRows = await backupDb.query('stock_movements');
        for (final row in movRows) {
          final id = row['id']?.toString();
          if (id == null) continue;
          final exists = await localDb.query(
            'stock_movements',
            where: 'id = ?',
            whereArgs: [id],
            limit: 1,
          );
          if (exists.isNotEmpty) continue;
          final payload = Map<String, Object?>.from(row);
          final remotePid = payload['productId']?.toString();
          if (remotePid != null && idMap.containsKey(remotePid)) {
            payload['productId'] = idMap[remotePid];
          }
          await localDb.insert(
            'stock_movements',
            payload,
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
      }

      // Resync products.stock from sellable balances.
      await localDb.execute('''
        UPDATE products SET stock = COALESCE((
          SELECT SUM(b.qty) FROM stock_balances b
          INNER JOIN locations l ON l.id = b.locationId
          WHERE b.productId = products.id AND l.isSellable = 1
        ), stock)
      ''');
    } finally {
      await backupDb.close();
    }
  }

  /// backupProductId → localProductId (same id, or barcode match).
  static Future<Map<String, String>> _buildBackupProductIdMap(
    Database backupDb,
    Database localDb,
  ) async {
    final map = <String, String>{};
    final backupProducts = await backupDb.query('products', columns: ['id', 'barcode']);
    for (final row in backupProducts) {
      final backupId = row['id']?.toString();
      if (backupId == null || backupId.isEmpty) continue;
      final byId = await localDb.query(
        'products',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [backupId],
        limit: 1,
      );
      if (byId.isNotEmpty) {
        map[backupId] = backupId;
        continue;
      }
      final barcode = (row['barcode'] ?? '').toString();
      if (barcode.isEmpty) continue;
      final byBarcode = await localDb.query(
        'products',
        columns: ['id'],
        where: 'barcode = ?',
        whereArgs: [barcode],
        limit: 1,
      );
      if (byBarcode.isNotEmpty) {
        map[backupId] = byBarcode.first['id']!.toString();
      }
    }
    return map;
  }

  /// Merge locations + stock_counts + stock_count_lines from a backup DB.
  /// Does not touch sales. Remaps product IDs by barcode when needed.
  static Future<Map<String, int>> mergeCountsFromBackup({
    required String backupPath,
    Database? localDb,
  }) async {
    final summary = {
      'countsAdded': 0,
      'countsUpdated': 0,
      'countLines': 0,
      'locationsAdded': 0,
    };
    if (!File(backupPath).existsSync()) return summary;

    final db = localDb ?? await DatabaseHelper().database;
    final backupDb = await _openReadOnly(backupPath);
    try {
      final hasCounts = await backupDb.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='stock_counts'",
      );
      if (hasCounts.isEmpty) return summary;

      // --- locations ---
      final hasLoc = await backupDb.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='locations'",
      );
      if (hasLoc.isNotEmpty) {
        final locs = await backupDb.query('locations');
        for (final row in locs) {
          final id = row['id']?.toString();
          if (id == null) continue;
          final existing = await db.query('locations', where: 'id = ?', whereArgs: [id], limit: 1);
          if (existing.isEmpty) {
            await db.insert('locations', row, conflictAlgorithm: ConflictAlgorithm.ignore);
            summary['locationsAdded'] = summary['locationsAdded']! + 1;
          }
        }
      }

      // backup productId → local productId (via barcode)
      final idMap = <String, String>{};
      try {
        final backupProducts = await backupDb.query('products', columns: ['id', 'barcode']);
        for (final p in backupProducts) {
          final bid = p['id']?.toString();
          final barcode = (p['barcode'] ?? '').toString();
          if (bid == null) continue;
          if (barcode.isEmpty) {
            idMap[bid] = bid;
            continue;
          }
          final local = await db.query(
            'products',
            columns: ['id'],
            where: 'barcode = ?',
            whereArgs: [barcode],
            limit: 1,
          );
          idMap[bid] = local.isNotEmpty ? local.first['id'].toString() : bid;
        }
      } catch (_) {}

      final counts = await backupDb.query('stock_counts', orderBy: 'createdAt ASC');
      for (final count in counts) {
        final countId = count['id']?.toString();
        if (countId == null) continue;

        final existing = await db.query(
          'stock_counts',
          where: 'id = ?',
          whereArgs: [countId],
          limit: 1,
        );

        // Don't overwrite a locally posted count with an older phone draft.
        if (existing.isNotEmpty) {
          final localStatus = existing.first['status']?.toString() ?? '';
          final remoteStatus = count['status']?.toString() ?? '';
          if (localStatus == 'posted' && remoteStatus != 'posted') {
            continue;
          }
        }

        await db.insert(
          'stock_counts',
          count,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        if (existing.isEmpty) {
          summary['countsAdded'] = summary['countsAdded']! + 1;
        } else {
          summary['countsUpdated'] = summary['countsUpdated']! + 1;
        }

        await db.delete('stock_count_lines', where: 'countId = ?', whereArgs: [countId]);

        final lines = await backupDb.query(
          'stock_count_lines',
          where: 'countId = ?',
          whereArgs: [countId],
        );
        for (final line in lines) {
          final data = Map<String, Object?>.from(line);
          data.remove('id'); // new local autoincrement
          final remotePid = data['productId']?.toString();
          if (remotePid != null) {
            data['productId'] = idMap[remotePid] ?? remotePid;
          }
          await db.insert('stock_count_lines', data);
          summary['countLines'] = summary['countLines']! + 1;
        }
      }
    } finally {
      await backupDb.close();
    }
    return summary;
  }

  /// Download-ready entry: open backup path and merge counts only.
  static Future<Map<String, int>> importCountsFromBackup({String? dbPath}) async {
    String? backupPath = dbPath;
    if (backupPath == null) {
      final paths = await PickedFileHelper.pickAndMaterialize(
        type: FileType.custom,
        allowedExtensions: const ['db'],
        dialogTitle: 'Select a backup DB to import counts from',
      );
      if (paths.isEmpty) {
        return {'countsAdded': 0, 'countsUpdated': 0, 'countLines': 0};
      }
      backupPath = paths.first;
    }
    return mergeCountsFromBackup(backupPath: backupPath);
  }

  static Future<Database> _openReadOnly(String path) async {
    if (PosPlatform.isDesktop) {
      sqfliteFfiInit();
      return databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(readOnly: true),
      );
    }
    return openDatabase(path, readOnly: true);
  }
}
