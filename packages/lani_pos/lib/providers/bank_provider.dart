import 'package:flutter/material.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';
import '../helpers/database_helper.dart';
import '../sync/sync_hooks.dart';

class BankAccount {
  final String id;
  final String name;
  double balance;

  BankAccount({required this.id, required this.name, required this.balance});

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'balance': balance,
      };

  factory BankAccount.fromMap(Map<String, dynamic> m) => BankAccount(
        id: m['id'] as String,
        name: (m['name'] as String?) ?? '',
        balance: ((m['balance'] ?? 0) as num).toDouble(),
      );
}

class BankTransaction {
  final String id;
  final String accountId;
  final DateTime date;
  final double amount;
  final String type; // 'send' or 'receive'
  final String? note;

  BankTransaction({required this.id, required this.accountId, required this.date, required this.amount, required this.type, this.note});

  Map<String, dynamic> toMap() => {
        'id': id,
        'accountId': accountId,
        'date': date.toIso8601String(),
        'amount': amount,
        'type': type,
        'note': note,
      };

  factory BankTransaction.fromMap(Map<String, dynamic> m) => BankTransaction(
        id: m['id'] as String,
        accountId: (m['accountId'] as String?) ?? '',
        date: DateTime.parse(m['date'] as String),
        amount: ((m['amount'] ?? 0) as num).toDouble(),
        type: (m['type'] as String?) ?? 'receive',
        note: m['note'] as String?,
      );
}

class BankProvider with ChangeNotifier {
  final DatabaseHelper _db = DatabaseHelper();
  final _uuid = const Uuid();

  List<BankAccount> _accounts = [];
  List<BankTransaction> _transactions = [];

  List<BankAccount> get accounts => [..._accounts];
  List<BankTransaction> get transactions => [..._transactions];

  double get totalBalance => _accounts.fold(0.0, (s, a) => s + a.balance);

  Future<void> init() async {
    await _ensureTables();
    await fetchAccounts();
    await fetchTransactions();
  }

  Future<void> _ensureTables() async {
    final db = await _db.database;
    await db.execute('''
      CREATE TABLE IF NOT EXISTS bank_accounts (
        id TEXT PRIMARY KEY,
        name TEXT,
        balance REAL DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS bank_transactions (
        id TEXT PRIMARY KEY,
        accountId TEXT,
        date TEXT,
        amount REAL,
        type TEXT,
        note TEXT
      )
    ''');
  }

  Future<void> fetchAccounts() async {
    final db = await _db.database;
    final rows = await db.query('bank_accounts');
    _accounts = rows.map((r) => BankAccount.fromMap(r)).toList();
    notifyListeners();
  }

  Future<void> fetchTransactions() async {
    final db = await _db.database;
    final rows = await db.query('bank_transactions', orderBy: 'date DESC');
    _transactions = rows.map((r) => BankTransaction.fromMap(r)).toList();
    notifyListeners();
  }

  Future<void> addAccount(String name, {double initial = 0.0}) async {
    final acc = BankAccount(id: _uuid.v4(), name: name, balance: initial);
    final db = await _db.database;
    await db.insert('bank_accounts', acc.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
    _accounts.insert(0, acc);
    await SyncHooks.upsert('bank_accounts', acc.id, acc.toMap());
    notifyListeners();
  }

  Future<void> recordTransaction(String accountId, double amount, String type, {String? note}) async {
    if (amount <= 0) {
      throw ArgumentError('Transaction amount must be greater than zero.');
    }
    if (type != 'receive' && type != 'send' && type != 'deposit') {
      throw ArgumentError('Transaction type must be receive, send, or deposit.');
    }

    final id = _uuid.v4();
    final tx = BankTransaction(id: id, accountId: accountId, date: DateTime.now(), amount: amount, type: type, note: note);
    final db = await _db.database;
    await db.transaction((txn) async {
      await txn.insert('bank_transactions', tx.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);

      final rows = await txn.query(
        'bank_accounts',
        columns: ['balance'],
        where: 'id = ?',
        whereArgs: [accountId],
      );
      if (rows.isEmpty) {
        throw Exception('Bank account not found for transaction.');
      }

      final currentBalance = ((rows.first['balance'] as num?) ?? 0).toDouble();
      final nextBalance = (type == 'receive' || type == 'deposit') ? currentBalance + amount : currentBalance - amount;
      await txn.update(
        'bank_accounts',
        {'balance': nextBalance},
        where: 'id = ?',
        whereArgs: [accountId],
      );
    });

    // Keep in-memory account list in sync after atomic DB update.
    final idx = _accounts.indexWhere((a) => a.id == accountId);
    if (idx >= 0) {
      _accounts[idx].balance += ((type == 'receive' || type == 'deposit') ? amount : -amount);
      await SyncHooks.upsert('bank_accounts', _accounts[idx].id, _accounts[idx].toMap());
    }

    _transactions.insert(0, tx);
    await SyncHooks.upsert('bank_transactions', tx.id, tx.toMap());
    notifyListeners();
  }

  Future<void> deleteTransaction(String id) async {
    final db = await _db.database;
    final tx = _transactions.firstWhere((t) => t.id == id, orElse: () => throw Exception('Not found'));
    await db.transaction((txn) async {
      final rows = await txn.query(
        'bank_accounts',
        columns: ['balance'],
        where: 'id = ?',
        whereArgs: [tx.accountId],
      );
      if (rows.isEmpty) {
        throw Exception('Bank account not found for transaction rollback.');
      }

      final currentBalance = ((rows.first['balance'] as num?) ?? 0).toDouble();
      final revertedBalance = (tx.type == 'receive' || tx.type == 'deposit') ? currentBalance - tx.amount : currentBalance + tx.amount;

      await txn.update(
        'bank_accounts',
        {'balance': revertedBalance},
        where: 'id = ?',
        whereArgs: [tx.accountId],
      );
      await txn.delete('bank_transactions', where: 'id = ?', whereArgs: [id]);
    });

    final accIdx = _accounts.indexWhere((a) => a.id == tx.accountId);
    if (accIdx >= 0) {
      _accounts[accIdx].balance += ((tx.type == 'receive' || tx.type == 'deposit') ? -tx.amount : tx.amount);
      await SyncHooks.upsert('bank_accounts', _accounts[accIdx].id, _accounts[accIdx].toMap());
    }
    _transactions.removeWhere((t) => t.id == id);
    await SyncHooks.delete('bank_transactions', id);
    notifyListeners();
  }
}
