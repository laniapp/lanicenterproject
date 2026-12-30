import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lani_pos/helpers/database_helper.dart';
import 'package:lani_pos/models/debt_transaction.dart';
import 'package:lani_pos/providers/customer_provider.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('lani_debt_credit_');
    DatabaseHelper.debugSetDbPathForTest(p.join(tmp.path, 'pos.db'));
  });

  tearDown(() async {
    await DatabaseHelper.debugResetForTest();
    if (tmp.existsSync()) {
      tmp.deleteSync(recursive: true);
    }
  });

  Future<CustomerProvider> seededProvider(double startingDebt) async {
    final db = await DatabaseHelper().database;
    await db.insert('customers', {
      'id': 'c1',
      'name': 'Test Customer',
      'phone': '07500000000',
      'address': '',
      'totalDebt': startingDebt,
    });
    final provider = CustomerProvider();
    await provider.fetchAndSetCustomers();
    await provider.fetchAndSetTransactions();
    return provider;
  }

  test('payment on a zero balance stores shop credit instead of clamping to 0', () async {
    final provider = await seededProvider(0);
    await provider.addTransaction(
      'c1',
      25000,
      TransactionType.payment,
      'Payment received',
      1500,
    );
    expect(provider.findById('c1').totalDebt, -25000);
  });

  test('overpayment of a 50000 debt stores the leftover as shop credit', () async {
    final provider = await seededProvider(50000);
    await provider.addTransaction(
      'c1',
      100000,
      TransactionType.payment,
      'Payment received',
      1500,
    );
    expect(provider.findById('c1').totalDebt, -50000);
  });

  test('a later debt sale reduces existing customer credit', () async {
    final provider = await seededProvider(-50000);
    await provider.addTransaction(
      'c1',
      20000,
      TransactionType.debt,
      'Sale',
      1500,
    );
    expect(provider.findById('c1').totalDebt, -30000);
  });
}
