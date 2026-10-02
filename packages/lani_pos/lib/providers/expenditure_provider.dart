import 'package:flutter/material.dart';
import 'package:lani_pos/helpers/database_helper.dart';
import 'package:lani_pos/models/expenditure.dart';
import 'package:lani_pos/sync/sync_hooks.dart';

class ExpenditureProvider with ChangeNotifier {
  final DatabaseHelper _db = DatabaseHelper();
  List<Expenditure> _items = [];

  List<Expenditure> get items => [..._items];

  Future<void> fetchAndSet({DateTime? from, DateTime? to}) async {
    final list = await _db.getExpenditures(from: from, to: to);
    _items = list;
    notifyListeners();
  }

  Future<void> addExpenditure(Expenditure e) async {
    await _db.insertExpenditure(e);
    _items.insert(0, e);
    await SyncHooks.upsert('expenditures', e.id, e.toMap());
    notifyListeners();
  }

  Future<void> updateExpenditure(Expenditure e) async {
    await _db.updateExpenditure(e);
    final idx = _items.indexWhere((it) => it.id == e.id);
    if (idx >= 0) {
      _items[idx] = e;
      await SyncHooks.upsert('expenditures', e.id, e.toMap());
      notifyListeners();
    }
  }

  Future<void> deleteExpenditure(String id) async {
    await _db.markExpenditureDeleted(id, deleted: true);
    _items.removeWhere((it) => it.id == id);
    await SyncHooks.delete('expenditures', id);
    notifyListeners();
  }

  double get total => _items.fold(0.0, (s, e) => s + e.amount);
}
