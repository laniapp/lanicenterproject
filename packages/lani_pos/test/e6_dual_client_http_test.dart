import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:lani_pos/sync/sync_api_client.dart';
import 'package:uuid/uuid.dart';

/// E6 dual-client HTTP proof via the real [SyncApiClient] (same stack SyncEngine uses).
///
/// Requires a reachable pos-api:
///   POS_API_BASE=http://127.0.0.1:3002 flutter test test/e6_dual_client_http_test.dart
///
/// Credentials default to pos-api seed admin1/admin1.
void main() {
  // Do NOT call TestWidgetsFlutterBinding.ensureInitialized() — it stubs
  // HttpClient so every real network call returns 400 with an empty body.

  final base = (Platform.environment['POS_API_BASE'] ?? 'http://127.0.0.1:3002')
      .replaceAll(RegExp(r'/$'), '');
  final user = Platform.environment['POS_USER'] ?? 'admin1';
  final pass = Platform.environment['POS_PASS'] ?? 'admin1';
  final outFile = Platform.environment['E6_DUAL_OUT'] ??
      '/opt/cursor/artifacts/pos_e6_flutter_dual_http.json';

  test('E6 dual-client: SyncApiClient A push → B pull sees product/sale/stock',
      () async {
    // Probe availability; skip cleanly if API is down (CI without Postgres).
    late http.Response probe;
    try {
      probe = await http
          .get(
            Uri.parse('$base/health'),
            headers: SyncApiClient.posClientHeaders,
          )
          .timeout(const Duration(seconds: 5));
    } catch (e) {
      // ignore: avoid_print
      print('SKIP: pos-api unreachable at $base ($e)');
      return;
    }
    if (probe.statusCode != 200) {
      fail(
        'pos-api health ${probe.statusCode} at $base '
        'headers=${SyncApiClient.posClientHeaders} body=${probe.body}',
      );
    }

    final uuid = const Uuid();
    final deviceA = 'e6-flutter-a-${uuid.v4().substring(0, 8)}';
    final deviceB = 'e6-flutter-b-${uuid.v4().substring(0, 8)}';
    final productId = uuid.v4();
    final invoiceId = uuid.v4();
    final itemId = uuid.v4();
    final moveId = uuid.v4();
    final now = DateTime.now().toUtc().toIso8601String();

    final clientA = SyncApiClient(baseUrl: base);
    final clientB = SyncApiClient(baseUrl: base);

    final health = await clientA.health();
    expect(health['status'], 'ok');
    expect(health['db'], isTrue);

    await clientA.login(user, pass);
    await clientB.login(user, pass);
    expect(clientA.accessToken, isNotEmpty);
    expect(clientB.accessToken, isNotEmpty);

    await clientA.registerDevice(
      deviceId: deviceA,
      name: 'E6 Flutter A',
      platform: 'linux',
      appVersion: 'e6-dual-http',
      label: 'Phone',
      pendingOutbox: 4,
      syncCursor: 0,
    );
    await clientB.registerDevice(
      deviceId: deviceB,
      name: 'E6 Flutter B',
      platform: 'linux',
      appVersion: 'e6-dual-http',
      label: 'PC',
      pendingOutbox: 0,
      syncCursor: 0,
    );

    final changes = <Map<String, dynamic>>[
      {
        'entityType': 'products',
        'entityId': productId,
        'operation': 'upsert',
        'deviceId': deviceA,
        'rowVersion': 1,
        'updatedAt': now,
        'payload': {
          'id': productId,
          'barcode': 'E6F-${productId.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').substring(0, 16)}',
          'name': 'E6 Flutter Dual Product',
          'stock': 12,
          'price': 2500,
          'currentWac': 1000,
        },
      },
      {
        'entityType': 'sale_invoices',
        'entityId': invoiceId,
        'operation': 'upsert',
        'deviceId': deviceA,
        'rowVersion': 1,
        'updatedAt': now,
        'payload': {
          'id': invoiceId,
          'customerId': '',
          'customerName': 'Walk-in',
          'paymentMethod': 'cash',
          'totalAmount': 2500,
          'discount': 0,
          'amountPaid': 2500,
          'changeDue': 0,
          'date': now,
          'userId': 'admin-seed-0001',
          'status': 'normal',
          'accountantNotes': '',
        },
      },
      {
        'entityType': 'sale_invoice_items',
        'entityId': itemId,
        'operation': 'upsert',
        'deviceId': deviceA,
        'rowVersion': 1,
        'updatedAt': now,
        'payload': {
          'id': itemId,
          'invoiceId': invoiceId,
          'productId': productId,
          'productName': 'E6 Flutter Dual Product',
          'quantity': 1,
          'purchasePrice': 1000,
          'salePrice': 2500,
          'wacAtSale': 1000,
        },
      },
      {
        'entityType': 'stock_movements',
        'entityId': moveId,
        'operation': 'upsert',
        'deviceId': deviceA,
        'rowVersion': 1,
        'updatedAt': now,
        'payload': {
          'id': moveId,
          'productId': productId,
          'locationId': 'loc_main_store',
          'qty': -1,
          'type': 'sale',
          'refType': 'sale_invoice',
          'refId': invoiceId,
          'userId': 'admin-seed-0001',
          'createdAt': now,
          'unitCost': 1000,
        },
      },
    ];

    final push = await clientA.push(changes);
    final acked = (push['acked'] as List?)?.map((e) => '$e').toList() ?? [];
    expect(acked, contains('sale_invoices:$invoiceId'));
    expect(acked, contains('sale_invoice_items:$itemId'));
    expect(acked, contains('stock_movements:$moveId'));
    expect((push['rejected'] as List?) ?? const [], isEmpty);

    final pull = await clientB.pull(since: 0, limit: 2000);
    final rows = (pull['changes'] as List? ?? pull['items'] as List? ?? [])
        .cast<dynamic>();
    expect(rows, isNotEmpty, reason: 'peer B pull must return changes');

    final byType = <String, Set<String>>{};
    for (final raw in rows) {
      final m = Map<String, dynamic>.from(raw as Map);
      final t = '${m['entityType'] ?? m['entity_type'] ?? ''}';
      final id = '${m['entityId'] ?? m['entity_id'] ?? ''}';
      byType.putIfAbsent(t, () => <String>{}).add(id);
    }

    expect(byType['products']?.contains(productId), isTrue,
        reason: 'product missing on B');
    expect(byType['sale_invoices']?.contains(invoiceId), isTrue,
        reason: 'sale missing on B');
    expect(byType['sale_invoice_items']?.contains(itemId), isTrue,
        reason: 'sale item missing on B');
    expect(byType['stock_movements']?.contains(moveId), isTrue,
        reason: 'stock movement missing on B');

    final summary = <String, dynamic>{
      'status': 'PASS',
      'base': base,
      'proof': 'SyncApiClient dual-device HTTP (SyncEngine transport)',
      'deviceA': deviceA,
      'deviceB': deviceB,
      'productId': productId,
      'invoiceId': invoiceId,
      'itemId': itemId,
      'moveId': moveId,
      'pullChangeCount': rows.length,
      'typesSeen': byType.keys.toList()..sort(),
      'clientHeaders': SyncApiClient.posClientHeaders,
      'at': DateTime.now().toUtc().toIso8601String(),
    };
    await File(outFile).writeAsString(
      const JsonEncoder.withIndent('  ').convert(summary),
    );
    // ignore: avoid_print
    print('E6 dual-client HTTP PASS → $outFile');
    // ignore: avoid_print
    print(jsonEncode(summary));
  });
}
