import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/database_helper.dart';
import '../models/delivery.dart';
import '../models/delivery_item.dart';
import '../sync/sync_hooks.dart';

class DeliveryProvider extends ChangeNotifier {
  List<Delivery> _deliveries = [];
  bool _loaded = false;

  List<Delivery> get activeDeliveries =>
      _deliveries.where((d) => d.status != 'Delivered').toList();
  List<Delivery> get completedDeliveries =>
      _deliveries.where((d) => d.status == 'Delivered').toList();

  DeliveryProvider() {
    loadDeliveries();
  }

  Future<void> loadDeliveries() async {
    final db = await DatabaseHelper().database;
    await DatabaseHelper().ensureDeliveriesTable(db);
    final rows = await db.query('deliveries', orderBy: 'id DESC');
    _deliveries = rows.map(_fromRow).toList();
    _loaded = true;
    notifyListeners();
  }

  Delivery _fromRow(Map<String, dynamic> row) {
    final itemsRaw = row['itemsJson'] as String? ?? '[]';
    final list = (jsonDecode(itemsRaw) as List)
        .map((e) => DeliveryItem.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();
    return Delivery(
      id: row['id'] as String,
      customerName: (row['customerName'] as String?) ?? '',
      address: (row['address'] as String?) ?? '',
      phone: (row['phone'] as String?) ?? '',
      status: (row['status'] as String?) ?? 'Pending',
      deliveredDate: row['deliveredDate'] != null
          ? DateTime.tryParse(row['deliveredDate'] as String)
          : null,
      items: list,
      deliveryFee: (row['deliveryFee'] as num?)?.toDouble() ?? 0,
      subtotal: (row['subtotal'] as num?)?.toDouble() ?? 0,
      discount: (row['discount'] as num?)?.toDouble() ?? 0,
      total: (row['total'] as num?)?.toDouble() ?? 0,
    );
  }

  Map<String, dynamic> _toRow(Delivery d) => {
        'id': d.id,
        'customerName': d.customerName,
        'address': d.address,
        'phone': d.phone,
        'status': d.status,
        'deliveredDate': d.deliveredDate?.toIso8601String(),
        'itemsJson': jsonEncode(d.items.map((i) => i.toMap()).toList()),
        'deliveryFee': d.deliveryFee,
        'subtotal': d.subtotal,
        'discount': d.discount,
        'total': d.total,
      };

  Future<void> addDelivery(Delivery delivery) async {
    if (!_loaded) await loadDeliveries();
    final db = await DatabaseHelper().database;
    await DatabaseHelper().ensureDeliveriesTable(db);
    final row = _toRow(delivery);
    await db.insert('deliveries', row, conflictAlgorithm: ConflictAlgorithm.replace);
    _deliveries.add(delivery);
    await SyncHooks.upsert('deliveries', delivery.id, row);
    notifyListeners();
  }

  Future<void> updateDeliveryStatus(String id, String status, {DateTime? deliveredDate}) async {
    final index = _deliveries.indexWhere((d) => d.id == id);
    if (index == -1) return;
    _deliveries[index] = Delivery(
      id: _deliveries[index].id,
      customerName: _deliveries[index].customerName,
      address: _deliveries[index].address,
      phone: _deliveries[index].phone,
      status: status,
      deliveredDate: deliveredDate ?? _deliveries[index].deliveredDate,
      items: _deliveries[index].items,
      deliveryFee: _deliveries[index].deliveryFee,
      subtotal: _deliveries[index].subtotal,
      discount: _deliveries[index].discount,
      total: _deliveries[index].total,
    );
    final db = await DatabaseHelper().database;
    final row = _toRow(_deliveries[index]);
    await db.update('deliveries', row, where: 'id = ?', whereArgs: [id]);
    await SyncHooks.upsert('deliveries', id, row);
    notifyListeners();
  }

  Delivery? getDeliveryById(String id) {
    try {
      return _deliveries.firstWhere((d) => d.id == id);
    } catch (e) {
      return null;
    }
  }
}
