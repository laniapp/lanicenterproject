import 'package:flutter/material.dart';
import '../models/customer.dart';
import '../models/debt_transaction.dart';
import '../helpers/database_helper.dart';
import '../sync/sync_hooks.dart';

class CustomerProvider with ChangeNotifier {
  List<Customer> _customers = [];
  List<DebtTransaction> _transactions = [];

  List<Customer> get customers => [..._customers];
  List<DebtTransaction> get transactions => [..._transactions];

  CustomerProvider() {
    fetchAndSetCustomers();
    fetchAndSetTransactions();
  }

  Future<void> fetchAndSetCustomers() async {
    final db = await DatabaseHelper().database;
    final dataList = await db.query('customers');
    _customers = dataList.map((item) => Customer.fromMap(item)).toList();
    notifyListeners();
  }

  Future<void> fetchAndSetTransactions() async {
    final db = await DatabaseHelper().database;
    final dataList = await db.query('debt_transactions', orderBy: 'date DESC');
    _transactions = dataList.map((item) => DebtTransaction.fromMap(item)).toList();
    notifyListeners();
  }

  List<DebtTransaction> getTransactionsForCustomer(String customerId) {
    return _transactions.where((tx) => tx.customerId == customerId).toList();
  }

  Customer findById(String id) {
    return _customers.firstWhere((cust) => cust.id == id);
  }

  Future<void> addCustomer(String name, String phone, String address) async {
    final newCustomer = Customer(
      id: DateTime.now().toIso8601String(),
      name: name,
      phone: phone,
      address: address,
    );
    final db = await DatabaseHelper().database;
    await db.insert('customers', newCustomer.toMap());
    _customers.add(newCustomer);
    await SyncHooks.upsert('customers', newCustomer.id, newCustomer.toMap());
    notifyListeners();
  }

  Future<void> updateCustomer(String id, String newName, String newPhone, String newAddress) async {
    final custIndex = _customers.indexWhere((cust) => cust.id == id);
    if (custIndex >= 0) {
      final oldCustomer = _customers[custIndex];
      final updatedCustomer = Customer(
        id: id, name: newName, phone: newPhone, address: newAddress, totalDebt: oldCustomer.totalDebt,
      );
      final db = await DatabaseHelper().database;
      await db.update('customers', updatedCustomer.toMap(), where: 'id = ?', whereArgs: [id]);
      _customers[custIndex] = updatedCustomer;
      await SyncHooks.upsert('customers', id, updatedCustomer.toMap());
      notifyListeners();
    }
  }
  
  Future<void> addTransaction(String customerId, double amountIqd, TransactionType type, String description, double? customExchangeRate) async {
    final custIndex = _customers.indexWhere((cust) => cust.id == customerId);
    if (custIndex < 0) return;
    if (amountIqd <= 0) return;

    // Use the exchange rate passed in (required)
    final exchangeRate = (customExchangeRate != null && customExchangeRate > 0) ? customExchangeRate : 1.0;
    final amountUsd = amountIqd / exchangeRate;

    final newTransaction = DebtTransaction(
      id: DateTime.now().toIso8601String(),
      customerId: customerId,
      description: description,
      amountIqd: amountIqd,
      amountUsd: amountUsd,
      exchangeRate: exchangeRate,
      type: type,
      date: DateTime.now(),
    );
    final db = await DatabaseHelper().database;
    final updatedDebt = await db.transaction<double>((txn) async {
      await txn.insert('debt_transactions', newTransaction.toMap());

      final rows = await txn.query(
        'customers',
        columns: ['totalDebt'],
        where: 'id = ?',
        whereArgs: [customerId],
      );
      if (rows.isEmpty) {
        throw Exception('Customer not found for debt transaction.');
      }

      final currentDebt = ((rows.first['totalDebt'] as num?) ?? 0).toDouble();
      double nextDebt = currentDebt;
      if (type == TransactionType.debt) {
        nextDebt += amountIqd;
      } else if (type == TransactionType.payment) {
        nextDebt -= amountIqd.abs();
      }

      // Keep debt ledger non-negative to avoid invalid accounting states.
      if (nextDebt < 0) {
        nextDebt = 0;
      }

      await txn.update(
        'customers',
        {'totalDebt': nextDebt},
        where: 'id = ?',
        whereArgs: [customerId],
      );

      return nextDebt;
    });

    _transactions.insert(0, newTransaction);
    _customers[custIndex].totalDebt = updatedDebt;
    await SyncHooks.upsert('debt_transactions', newTransaction.id, newTransaction.toMap());
    await SyncHooks.upsert('customers', _customers[custIndex].id, _customers[custIndex].toMap());
    notifyListeners();
  }
}