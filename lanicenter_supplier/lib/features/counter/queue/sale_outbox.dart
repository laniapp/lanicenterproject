import 'dart:convert';

import 'package:lanicenter_supplier/features/counter/day/day_session.dart';
import 'package:lanicenter_supplier/features/counter/sale/sale_draft.dart';
import 'package:lanicenter_supplier/features/counter/order/online_order.dart';
import 'package:lanicenter_supplier/features/counter/shelf/stock_movement.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CounterSnapshot {
  const CounterSnapshot({
    this.day,
    this.sales = const [],
    this.held = const [],
    this.catalog = const [],
    this.movements = const [],
    this.onlineOrders = const [],
    this.onlineSeeded = false,
    this.lastClosed,
  });

  final DaySession? day;
  final List<QueuedSale> sales;
  final List<SaleLine> held;
  final List<CounterProduct> catalog;
  final List<StockMovement> movements;
  final List<OnlineOrder> onlineOrders;
  final bool onlineSeeded;
  final DaySession? lastClosed;

  int cashTakenIqd(String dayId) {
    var sum = 0;
    for (final sale in sales) {
      if (sale.dayId == dayId && sale.status != 'rejected') sum += sale.totalIqd;
    }
    return sum;
  }
}

/// Seller-scoped JSON queue. No second database.
class SaleOutbox {
  static String _key(String sellerId) => 'lani_counter_v1_$sellerId';

  static Future<CounterSnapshot> load(String sellerId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(sellerId));
    if (raw == null || raw.isEmpty) return const CounterSnapshot();
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return const CounterSnapshot();
    final json = Map<String, dynamic>.from(decoded);
    final dayRaw = json['day'];
    return CounterSnapshot(
      day: dayRaw is Map
          ? DaySession.fromJson(Map<String, dynamic>.from(dayRaw))
          : null,
      sales: _list(json['sales'], QueuedSale.fromJson),
      held: _list(json['held'], SaleLine.fromJson),
      catalog: _list(json['catalog'], CounterProduct.fromJson),
      movements: _list(json['movements'], StockMovement.fromJson),
      onlineOrders: _list(json['onlineOrders'], OnlineOrder.fromJson),
      onlineSeeded: json['onlineSeeded'] == true,
      lastClosed: json['lastClosed'] is Map
          ? DaySession.fromJson(Map<String, dynamic>.from(json['lastClosed'] as Map))
          : null,
    );
  }

  static Future<void> addSaleToQueue(String sellerId, QueuedSale sale) async {
    final snap = await load(sellerId);
    final sales = [...snap.sales.where((row) => row.id != sale.id), sale];
    await save(sellerId, _copy(snap, sales: sales));
  }

  static Future<List<StockMovement>> getPendingMovements(String sellerId) async {
    final snap = await load(sellerId);
    return snap.movements.where((row) => row.status == 'queued').toList();
  }

  static Future<void> removeSyncedMovements(
    String sellerId,
    Iterable<String> ids,
  ) async {
    final done = ids.toSet();
    if (done.isEmpty) return;
    final snap = await load(sellerId);
    await save(
      sellerId,
      _copy(
        snap,
        movements: snap.movements.where((row) => !done.contains(row.id)).toList(),
      ),
    );
  }

  static Future<List<QueuedSale>> getPendingSales(String sellerId) async {
    final snap = await load(sellerId);
    return snap.sales.where((sale) => sale.status == 'queued').toList();
  }

  static Future<void> removeSyncedSales(String sellerId, Iterable<String> ids) async {
    final done = ids.toSet();
    if (done.isEmpty) return;
    final snap = await load(sellerId);
    await save(
      sellerId,
      _copy(snap, sales: snap.sales.where((sale) => !done.contains(sale.id)).toList()),
    );
  }

  static CounterSnapshot _copy(
    CounterSnapshot snap, {
    List<QueuedSale>? sales,
    List<StockMovement>? movements,
    List<OnlineOrder>? onlineOrders,
  }) {
    return CounterSnapshot(
      day: snap.day,
      sales: sales ?? snap.sales,
      held: snap.held,
      catalog: snap.catalog,
      movements: movements ?? snap.movements,
      onlineOrders: onlineOrders ?? snap.onlineOrders,
      onlineSeeded: snap.onlineSeeded,
      lastClosed: snap.lastClosed,
    );
  }

  static Future<void> addStockMovement(String sellerId, StockMovement movement) async {
    final snap = await load(sellerId);
    final movements = [
      ...snap.movements.where((row) => row.id != movement.id),
      movement,
    ];
    await save(sellerId, _copy(snap, movements: movements));
  }

  static Future<void> save(String sellerId, CounterSnapshot snapshot) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key(sellerId),
      jsonEncode({
        'day': snapshot.day?.toJson(),
        'sales': snapshot.sales.map((e) => e.toJson()).toList(),
        'held': snapshot.held.map((e) => e.toJson()).toList(),
        'catalog': snapshot.catalog.map((e) => e.toJson()).toList(),
        'movements': snapshot.movements.map((e) => e.toJson()).toList(),
        'onlineOrders': snapshot.onlineOrders.map((e) => e.toJson()).toList(),
        'onlineSeeded': snapshot.onlineSeeded,
        'lastClosed': snapshot.lastClosed?.toJson(),
      }),
    );
  }

  static List<T> _list<T>(
    Object? raw,
    T Function(Map<String, dynamic>) parse,
  ) {
    if (raw is! List) return <T>[];
    return raw
        .whereType<Map>()
        .map((e) => parse(Map<String, dynamic>.from(e)))
        .toList();
  }
}
