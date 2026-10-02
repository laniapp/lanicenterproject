import 'dart:convert';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import '../helpers/database_helper.dart';
import '../helpers/logger.dart';

/// Local outbox of changes waiting to push to the tunnel API.
class SyncOutbox {
  SyncOutbox._();
  static final SyncOutbox instance = SyncOutbox._();
  final _uuid = const Uuid();

  Future<void> ensureTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_outbox (
        id TEXT PRIMARY KEY,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        operation TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        row_version INTEGER DEFAULT 1,
        device_id TEXT,
        created_at TEXT NOT NULL,
        synced INTEGER DEFAULT 0,
        last_error TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_meta (
        key TEXT PRIMARY KEY,
        value TEXT
      )
    ''');
  }

  Future<void> enqueue({
    required String entityType,
    required String entityId,
    required String operation,
    required Map<String, dynamic> payload,
    String? deviceId,
    int rowVersion = 1,
  }) async {
    try {
      final db = await DatabaseHelper().database;
      await ensureTable(db);
      final id = _uuid.v4();
      await db.insert('sync_outbox', {
        'id': id,
        'entity_type': entityType,
        'entity_id': entityId,
        'operation': operation,
        'payload_json': jsonEncode({
          ...payload,
          'id': entityId,
          'updatedAt': DateTime.now().toUtc().toIso8601String(),
          'rowVersion': rowVersion,
        }),
        'row_version': rowVersion,
        'device_id': deviceId,
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'synced': 0,
      });
    } catch (e) {
      Logger.error('sync_outbox enqueue failed: $e');
    }
  }

  Future<List<Map<String, dynamic>>> pending({int limit = 200}) async {
    final db = await DatabaseHelper().database;
    await ensureTable(db);
    final rows = await db.query(
      'sync_outbox',
      where: 'synced = 0',
      orderBy: 'created_at ASC',
      limit: limit,
    );
    return rows.map((r) {
      return {
        'outboxId': r['id'],
        'entityType': r['entity_type'],
        'entityId': r['entity_id'],
        'operation': r['operation'],
        'payload': jsonDecode(r['payload_json'] as String) as Map<String, dynamic>,
        'rowVersion': r['row_version'] ?? 1,
        'deviceId': r['device_id'],
        'updatedAt': (jsonDecode(r['payload_json'] as String) as Map)['updatedAt'],
      };
    }).toList();
  }

  Future<void> markSynced(List<String> outboxIds) async {
    if (outboxIds.isEmpty) return;
    final db = await DatabaseHelper().database;
    final batch = db.batch();
    for (final id in outboxIds) {
      batch.update('sync_outbox', {'synced': 1, 'last_error': null}, where: 'id = ?', whereArgs: [id]);
    }
    await batch.commit(noResult: true);
  }

  Future<void> markError(String outboxId, String error) async {
    final db = await DatabaseHelper().database;
    await db.update(
      'sync_outbox',
      {'last_error': error},
      where: 'id = ?',
      whereArgs: [outboxId],
    );
  }

  Future<int> pendingCount() async {
    final db = await DatabaseHelper().database;
    await ensureTable(db);
    final r = await db.rawQuery('SELECT COUNT(*) AS c FROM sync_outbox WHERE synced = 0');
    return (r.first['c'] as int?) ?? 0;
  }

  Future<String?> getMeta(String key) async {
    final db = await DatabaseHelper().database;
    await ensureTable(db);
    final rows = await db.query('sync_meta', where: 'key = ?', whereArgs: [key]);
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> setMeta(String key, String value) async {
    final db = await DatabaseHelper().database;
    await ensureTable(db);
    await db.insert(
      'sync_meta',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
