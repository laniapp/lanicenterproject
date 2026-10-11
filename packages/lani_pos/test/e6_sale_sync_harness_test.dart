import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// E6 local harness (not cloud dual-client E2E).
///
/// Proves that a completed cash sale is represented on the live-sync outbox with
/// the entity types the sync engine maps for peer visibility:
/// `sale_invoices`, `sale_invoice_items`, `stock_movements`.
///
/// Uses the agent Linux POS sqlite DB when present; otherwise skips.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  final dbPath = Platform.environment['LANI_POS_DB'] ??
      '${Platform.environment['HOME']}/.local/share/com.lanicenter.pos/lanicenter_pos/databace/lanicenter_pos.db';

  test('E6 harness: completed sale is queued on sync outbox with mapped entities',
      () async {
    final file = File(dbPath);
    if (!file.existsSync()) {
      // ignore: avoid_print
      print('SKIP: no local POS DB at $dbPath');
      return;
    }

    final syncEngine = File('lib/sync/sync_engine.dart').existsSync()
        ? File('lib/sync/sync_engine.dart')
        : File('../../packages/lani_pos/lib/sync/sync_engine.dart');
    final syncText = syncEngine.readAsStringSync();
    const required = <String>[
      "'sale_invoices': 'sale_invoices'",
      "'sale_invoice_items': 'sale_invoice_items'",
      "'stock_movements': 'stock_movements'",
    ];
    for (final key in required) {
      expect(syncText.contains(key), isTrue, reason: 'sync map missing $key');
    }

    final db = await databaseFactoryFfi.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
    );
    addTearDown(() async {
      await db.close();
    });

    final invoices = await db.query(
      'sale_invoices',
      where: "paymentMethod = ?",
      whereArgs: ['cash'],
      orderBy: 'date DESC',
      limit: 5,
    );
    expect(invoices, isNotEmpty, reason: 'E5 cash sale must exist for harness');
    final invoice = invoices.first;
    final invoiceId = invoice['id'] as String;
    expect(invoice['totalAmount'], isNotNull);
    expect((invoice['totalAmount'] as num) > 0, isTrue);

    final items = await db.query(
      'sale_invoice_items',
      where: 'invoiceId = ?',
      whereArgs: [invoiceId],
    );
    expect(items, isNotEmpty);

    final outbox = await db.query(
      'sync_outbox',
      where: 'synced = 0',
      orderBy: 'created_at DESC',
      limit: 50,
    );
    final types = outbox.map((r) => r['entity_type'] as String).toSet();
    expect(types.contains('sale_invoices'), isTrue);
    expect(types.contains('sale_invoice_items'), isTrue);
    expect(types.contains('stock_movements'), isTrue);

    final saleRow = outbox.firstWhere(
      (r) =>
          r['entity_type'] == 'sale_invoices' && r['entity_id'] == invoiceId,
    );
    final payload =
        jsonDecode(saleRow['payload_json'] as String) as Map<String, dynamic>;
    expect(payload['id'], invoiceId);
    expect(payload['paymentMethod'], 'cash');
    expect((payload['totalAmount'] as num?) ?? 0, greaterThan(0));

    // Document cloud dual-client gap without claiming E2E.
    // ignore: avoid_print
    print(
      'E6 harness PASS for invoice $invoiceId '
      '(outbox types: ${types.toList()..sort()}). '
      'Cloud/peer E2E still requires a running pos-api with migrations + two clients.',
    );
  });
}
