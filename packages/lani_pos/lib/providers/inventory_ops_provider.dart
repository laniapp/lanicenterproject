import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import '../helpers/database_helper.dart';
import '../models/inventory_models.dart';
import '../models/supplier.dart';
import 'stock_ledger_provider.dart';
import 'product_provider.dart';
import '../sync/sync_hooks.dart';
import 'dart:convert';
import 'package:uuid/uuid.dart';

class InventoryOpsProvider with ChangeNotifier {
  final StockLedgerProvider ledger;
  final ProductProvider products;
  bool _disposed = false;

  List<StockTransfer> _transfers = [];
  List<StockAdjustment> _adjustments = [];
  List<StockCount> _counts = [];
  List<StockReservation> _reservations = [];
  List<Supplier> _suppliers = [];
  List<SupplierReturn> _rmas = [];
  List<StockLot> _lots = [];

  double varianceApprovalThresholdValue = 50000; // IQD default

  InventoryOpsProvider(this.ledger, this.products) {
    refreshAll();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  List<StockTransfer> get transfers => [..._transfers];
  List<StockAdjustment> get adjustments => [..._adjustments];
  List<StockCount> get counts => [..._counts];
  List<StockReservation> get reservations => [..._reservations];
  List<StockReservation> get activeReservations =>
      _reservations.where((r) => r.status == ReservationStatus.active).toList();
  List<Supplier> get suppliers => [..._suppliers];
  List<SupplierReturn> get rmas => [..._rmas];
  List<StockLot> get lots => [..._lots];

  Future<void> refreshAll() async {
    final db = await DatabaseHelper().database;

    final transferRows = await db.query('stock_transfers', orderBy: 'createdAt DESC');
    _transfers = [];
    for (final row in transferRows) {
      final lines = await db.query('stock_transfer_lines', where: 'transferId = ?', whereArgs: [row['id']]);
      _transfers.add(StockTransfer.fromMap(row, lines.map(StockTransferLine.fromMap).toList()));
    }

    final adjRows = await db.query('stock_adjustments', orderBy: 'createdAt DESC');
    _adjustments = [];
    for (final row in adjRows) {
      final lines = await db.query('stock_adjustment_lines', where: 'adjustmentId = ?', whereArgs: [row['id']]);
      _adjustments.add(StockAdjustment.fromMap(row, lines.map(StockAdjustmentLine.fromMap).toList()));
    }

    final countRows = await db.query('stock_counts', orderBy: 'createdAt DESC');
    _counts = [];
    for (final row in countRows) {
      final lines = await db.query('stock_count_lines', where: 'countId = ?', whereArgs: [row['id']]);
      _counts.add(StockCount.fromMap(row, lines.map(StockCountLine.fromMap).toList()));
    }

    final resRows = await db.query('stock_reservations', orderBy: 'createdAt DESC');
    _reservations = resRows.map(StockReservation.fromMap).toList();

    final supRows = await db.query('suppliers', orderBy: 'name ASC');
    _suppliers = supRows.map(Supplier.fromMap).toList();

    final rmaRows = await db.query('supplier_returns', orderBy: 'createdAt DESC');
    _rmas = [];
    for (final row in rmaRows) {
      final lines = await db.query('supplier_return_lines', where: 'returnId = ?', whereArgs: [row['id']]);
      _rmas.add(SupplierReturn.fromMap(row, lines.map(SupplierReturnLine.fromMap).toList()));
    }

    final lotRows = await db.query('stock_lots', where: 'qty > 0', orderBy: 'expiryDate ASC');
    _lots = lotRows.map(StockLot.fromMap).toList();

    await products.fetchAndSetProducts();
    await ledger.refresh();

    if (!_disposed) notifyListeners();
  }

  // --- Suppliers ---
  Future<void> saveSupplier(Supplier s) async {
    final db = await DatabaseHelper().database;
    await db.insert('suppliers', s.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
    await SyncHooks.upsert('suppliers', s.id, s.toMap());
    await refreshAll();
  }

  Future<void> deleteSupplier(String id) async {
    final db = await DatabaseHelper().database;
    await db.delete('suppliers', where: 'id = ?', whereArgs: [id]);
    await SyncHooks.delete('suppliers', id);
    await refreshAll();
  }

  // --- Transfers ---
  Future<StockTransfer> createTransfer({
    required String fromLocationId,
    required String toLocationId,
    required List<StockTransferLine> lines,
    String? userId,
    String? note,
  }) async {
    final id = DateTime.now().toIso8601String();
    final transfer = StockTransfer(
      id: id,
      fromLocationId: fromLocationId,
      toLocationId: toLocationId,
      status: StockDocStatus.draft,
      userId: userId,
      createdAt: DateTime.now().toIso8601String(),
      note: note,
      lines: lines
          .map((l) => StockTransferLine(transferId: id, productId: l.productId, qty: l.qty))
          .toList(),
    );
    final db = await DatabaseHelper().database;
    await db.insert('stock_transfers', transfer.toMap());
    for (final line in transfer.lines) {
      await db.insert('stock_transfer_lines', line.toMap());
    }
    await SyncHooks.upsert('stock_transfers', id, {
      ...transfer.toMap(),
      'linesJson': jsonEncode(transfer.lines.map((l) => l.toMap()).toList()),
    });
    await refreshAll();
    return transfer;
  }

  Future<void> postTransfer(String transferId) async {
    final transfer = _transfers.firstWhere((t) => t.id == transferId);
    if (transfer.status == StockDocStatus.posted) return;
    final db = await DatabaseHelper().database;
    await db.transaction((txn) async {
      for (final line in transfer.lines) {
        await ledger.postTransfer(
          fromLocationId: transfer.fromLocationId,
          toLocationId: transfer.toLocationId,
          productId: line.productId,
          qty: line.qty,
          userId: transfer.userId,
          refId: transferId,
          note: transfer.note,
          txn: txn,
        );
      }
      await txn.update(
        'stock_transfers',
        {'status': 'posted', 'postedAt': DateTime.now().toIso8601String()},
        where: 'id = ?',
        whereArgs: [transferId],
      );
    });
    await SyncHooks.upsert('stock_transfers', transferId, {
      ...transfer.toMap(),
      'status': 'posted',
      'postedAt': DateTime.now().toIso8601String(),
      'linesJson': jsonEncode(transfer.lines.map((l) => l.toMap()).toList()),
    });
    await refreshAll();
  }

  // --- Adjustments ---
  Future<StockAdjustment> createAndPostAdjustment({
    required String locationId,
    required AdjustmentReason reason,
    required List<StockAdjustmentLine> lines,
    String? userId,
    String? note,
    String? photoPath,
    double photoRequiredThreshold = 50000,
  }) async {
    final absValue = lines.fold<double>(0, (sum, l) {
      final p = products.findById(l.productId);
      return sum + (l.qtyChange.abs() * (p?.currentWac ?? 0));
    });
    if (absValue >= photoRequiredThreshold && (photoPath == null || photoPath.isEmpty)) {
      throw StateError('Photo required for high-value adjustments');
    }

    final id = DateTime.now().toIso8601String();
    final adj = StockAdjustment(
      id: id,
      locationId: locationId,
      reason: reason,
      status: StockDocStatus.posted,
      userId: userId,
      note: note,
      photoPath: photoPath,
      createdAt: DateTime.now().toIso8601String(),
      postedAt: DateTime.now().toIso8601String(),
      lines: lines
          .map((l) => StockAdjustmentLine(adjustmentId: id, productId: l.productId, qtyChange: l.qtyChange))
          .toList(),
    );
    final db = await DatabaseHelper().database;
    await db.transaction((txn) async {
      await txn.insert('stock_adjustments', adj.toMap());
      for (final line in adj.lines) {
        await txn.insert('stock_adjustment_lines', line.toMap());
        final toQuarantine = reason == AdjustmentReason.damage && line.qtyChange < 0;
        if (toQuarantine) {
          await ledger.postTransfer(
            fromLocationId: locationId,
            toLocationId: ledger.locations
                    .where((l) => l.type == LocationType.quarantine)
                    .map((l) => l.id)
                    .firstOrNull ??
                'loc_quarantine',
            productId: line.productId,
            qty: line.qtyChange.abs(),
            userId: userId,
            refId: id,
            note: note,
            txn: txn,
          );
        } else {
          await ledger.postMovement(
            productId: line.productId,
            locationId: locationId,
            qtyChange: line.qtyChange,
            type: StockMovementType.adjustment,
            refType: 'adjustment',
            refId: id,
            userId: userId,
            note: '${reason.name}: ${note ?? ''}',
            txn: txn,
          );
        }
      }
    });
    await SyncHooks.upsert('stock_adjustments', id, {
      ...adj.toMap(),
      'linesJson': jsonEncode(adj.lines.map((l) => l.toMap()).toList()),
    });
    await refreshAll();
    return adj;
  }

  // --- Pack / Unpack ---
  Future<void> packUnits({
    required String productId,
    required String locationId,
    required int packs,
    String? userId,
  }) async {
    final p = products.findById(productId);
    if (p == null) throw StateError('Product not found');
    final units = packs * (p.unitsPerPack <= 0 ? 1 : p.unitsPerPack);
    await ledger.postMovement(
      productId: productId,
      locationId: locationId,
      qtyChange: -units,
      type: StockMovementType.pack,
      refType: 'pack',
      userId: userId,
      note: 'Packed $packs × ${p.unitsPerPack}',
    );
    // Same SKU model: packing is operational note; qty reduces by units packed into cartons.
    // Unpack restores units.
  }

  Future<void> unpackUnits({
    required String productId,
    required String locationId,
    required int packs,
    String? userId,
  }) async {
    final p = products.findById(productId);
    if (p == null) throw StateError('Product not found');
    final units = packs * (p.unitsPerPack <= 0 ? 1 : p.unitsPerPack);
    await ledger.postMovement(
      productId: productId,
      locationId: locationId,
      qtyChange: units,
      type: StockMovementType.unpack,
      refType: 'unpack',
      userId: userId,
      note: 'Unpacked $packs × ${p.unitsPerPack}',
    );
  }

  // --- Reservations ---
  Future<void> createReservation({
    required String productId,
    required int qty,
    String? customerId,
    String? note,
    String? userId,
  }) async {
    final available = await ledger.getAvailableQty(productId);
    if (qty > available) throw StateError('Not enough available stock ($available)');
    final id = DateTime.now().toIso8601String();
    final db = await DatabaseHelper().database;
    await db.insert(
      'stock_reservations',
      StockReservation(
        id: id,
        productId: productId,
        qty: qty,
        customerId: customerId,
        note: note,
        userId: userId,
        createdAt: DateTime.now().toIso8601String(),
      ).toMap(),
    );
    await SyncHooks.upsert('stock_reservations', id, {
      'id': id,
      'productId': productId,
      'qty': qty,
      'customerId': customerId,
      'note': note,
      'status': 'active',
      'userId': userId,
      'createdAt': DateTime.now().toIso8601String(),
    });
    await ledger.postMovement(
      productId: productId,
      locationId: ledger.defaultSaleLocationId,
      qtyChange: 0,
      type: StockMovementType.reserve,
      refType: 'reservation',
      refId: id,
      userId: userId,
      note: note,
    );
    await refreshAll();
  }

  Future<void> releaseReservation(String id) async {
    final db = await DatabaseHelper().database;
    await db.update('stock_reservations', {'status': 'released'}, where: 'id = ?', whereArgs: [id]);
    final row = await db.query('stock_reservations', where: 'id = ?', whereArgs: [id], limit: 1);
    if (row.isNotEmpty) {
      await SyncHooks.upsert('stock_reservations', id, Map<String, dynamic>.from(row.first));
      await ledger.postMovement(
        productId: row.first['productId'] as String,
        locationId: ledger.defaultSaleLocationId,
        qtyChange: 0,
        type: StockMovementType.unreserve,
        refType: 'reservation',
        refId: id,
      );
    }
    await refreshAll();
  }

  Future<void> consumeReservationsForSale(String productId, int qty, {Transaction? txn}) async {
    final db = txn ?? await DatabaseHelper().database;
    var remaining = qty;
    final rows = await db.query(
      'stock_reservations',
      where: "productId = ? AND status = 'active'",
      whereArgs: [productId],
      orderBy: 'createdAt ASC',
    );
    for (final row in rows) {
      if (remaining <= 0) break;
      final rQty = (row['qty'] as num).toInt();
      final take = rQty <= remaining ? rQty : remaining;
      if (take == rQty) {
        await db.update('stock_reservations', {'status': 'consumed'}, where: 'id = ?', whereArgs: [row['id']]);
      } else {
        await db.update('stock_reservations', {'qty': rQty - take}, where: 'id = ?', whereArgs: [row['id']]);
      }
      remaining -= take;
    }
  }

  // --- Stock counts ---
  Future<StockCount> createCount({
    required String name,
    required CountPeriodType periodType,
    String? periodKey,
    String scope = 'all',
    String? categoryName,
    String? locationId,
    String? abcClass,
    int? targetPercent,
    bool blind = false,
    bool freezeSales = false,
    String? createdBy,
  }) async {
    final id = DateTime.now().toIso8601String();
    final locId = locationId ?? ledger.defaultSaleLocationId;
    final count = StockCount(
      id: id,
      name: name,
      periodType: periodType,
      periodKey: periodKey,
      scope: scope,
      categoryName: categoryName,
      locationId: locId,
      abcClass: abcClass,
      targetPercent: targetPercent,
      blind: blind,
      freezeSales: freezeSales,
      status: StockDocStatus.draft,
      createdBy: createdBy,
      createdAt: DateTime.now().toIso8601String(),
    );
    final db = await DatabaseHelper().database;
    await db.insert('stock_counts', count.toMap());
    await SyncHooks.upsert('stock_counts', count.id, {
      ...count.toMap(),
      'linesJson': '[]',
    });
    await refreshAll();
    return count;
  }

  Future<void> startCount(String countId) async {
    final count = _counts.firstWhere((c) => c.id == countId);
    final db = await DatabaseHelper().database;
    final locId = count.locationId ?? ledger.defaultSaleLocationId;
    var productRows = await db.query('products', orderBy: 'name ASC');
    if (count.scope == 'category' && count.categoryName != null) {
      productRows = productRows.where((p) => p['categoryName'] == count.categoryName).toList();
    }
    if (count.periodType == CountPeriodType.rolling && count.targetPercent != null) {
      final n = (productRows.length * count.targetPercent! / 100).ceil().clamp(1, productRows.length);
      productRows = productRows.take(n).toList();
    }

    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      for (final p in productRows) {
        final productId = p['id'] as String;
        final systemQty = await ledger.getBalance(productId, locId, txn: txn);
        await txn.insert('stock_count_lines', {
          'countId': countId,
          'productId': productId,
          'systemQty': systemQty,
          'countedQty': null,
          'variance': 0,
          'varianceValue': 0,
          'matchStatus': 'unchecked',
        });
      }
      await txn.update(
        'stock_counts',
        {'status': 'inProgress', 'freezeSnapshotAt': now},
        where: 'id = ?',
        whereArgs: [countId],
      );
    });
    await refreshAll();
  }

  Future<void> setCountedQty({
    required String countId,
    required String productId,
    required int countedQty,
    String? countedBy,
    double? wac,
  }) async {
    final db = await DatabaseHelper().database;
    final lines = await db.query(
      'stock_count_lines',
      where: 'countId = ? AND productId = ?',
      whereArgs: [countId, productId],
      limit: 1,
    );
    if (lines.isEmpty) return;
    final systemQty = (lines.first['systemQty'] as num).toInt();
    final safeQty = countedQty < 0 ? 0 : countedQty;
    final variance = safeQty - systemQty;
    final unitCost = wac ?? products.findById(productId)?.currentWac ?? 0;
    final match = variance == 0
        ? 'perfect'
        : (variance < 0 ? 'shortage' : 'surplus');
    await db.update(
      'stock_count_lines',
      {
        'countedQty': safeQty,
        'variance': variance,
        'varianceValue': variance.abs() * unitCost,
        'matchStatus': match,
        'countedBy': countedBy,
        'countedAt': DateTime.now().toIso8601String(),
      },
      where: 'countId = ? AND productId = ?',
      whereArgs: [countId, productId],
    );
    await _enqueueStockCountSnapshot(countId);
    await refreshAll();
  }

  /// Admin edit: system qty + counted qty (null counted = unchecked).
  Future<void> adminUpdateCountLine({
    required String countId,
    required String productId,
    required int systemQty,
    int? countedQty,
    String? countedBy,
    double? wac,
  }) async {
    final db = await DatabaseHelper().database;
    final lines = await db.query(
      'stock_count_lines',
      where: 'countId = ? AND productId = ?',
      whereArgs: [countId, productId],
      limit: 1,
    );
    if (lines.isEmpty) return;
    final safeSys = systemQty < 0 ? 0 : systemQty;
    final unitCost = wac ?? products.findById(productId)?.currentWac ?? 0;
    if (countedQty == null) {
      await db.update(
        'stock_count_lines',
        {
          'systemQty': safeSys,
          'countedQty': null,
          'variance': 0,
          'varianceValue': 0,
          'matchStatus': 'unchecked',
          'countedBy': null,
          'countedAt': null,
        },
        where: 'countId = ? AND productId = ?',
        whereArgs: [countId, productId],
      );
    } else {
      final safeQty = countedQty < 0 ? 0 : countedQty;
      final variance = safeQty - safeSys;
      final match = variance == 0
          ? 'perfect'
          : (variance < 0 ? 'shortage' : 'surplus');
      await db.update(
        'stock_count_lines',
        {
          'systemQty': safeSys,
          'countedQty': safeQty,
          'variance': variance,
          'varianceValue': variance.abs() * unitCost,
          'matchStatus': match,
          'countedBy': countedBy,
          'countedAt': DateTime.now().toIso8601String(),
        },
        where: 'countId = ? AND productId = ?',
        whereArgs: [countId, productId],
      );
    }
    await _enqueueStockCountSnapshot(countId);
    await refreshAll();
  }

  /// Add to existing counted qty (does not replace). Atomic so concurrent adds sum.
  Future<void> addCountedQty({
    required String countId,
    required String productId,
    required int qtyToAdd,
    String? countedBy,
    double? wac,
  }) async {
    if (qtyToAdd == 0) return;
    final db = await DatabaseHelper().database;
    final lines = await db.query(
      'stock_count_lines',
      where: 'countId = ? AND productId = ?',
      whereArgs: [countId, productId],
      limit: 1,
    );
    if (lines.isEmpty) throw StateError('Product not in this count');
    final systemQty = (lines.first['systemQty'] as num).toInt();
    final unitCost = wac ?? products.findById(productId)?.currentWac ?? 0;
    final now = DateTime.now().toIso8601String();
    // Atomic sum in SQL so two counters adding at once do not overwrite each other.
    await db.rawUpdate(
      '''
      UPDATE stock_count_lines
      SET countedQty = COALESCE(countedQty, 0) + ?,
          variance = (COALESCE(countedQty, 0) + ?) - ?,
          varianceValue = ABS((COALESCE(countedQty, 0) + ?) - ?) * ?,
          matchStatus = CASE
            WHEN ((COALESCE(countedQty, 0) + ?) - ?) = 0 THEN 'perfect'
            WHEN ((COALESCE(countedQty, 0) + ?) - ?) < 0 THEN 'shortage'
            ELSE 'surplus'
          END,
          countedBy = ?,
          countedAt = ?
      WHERE countId = ? AND productId = ?
      ''',
      [
        qtyToAdd,
        qtyToAdd,
        systemQty,
        qtyToAdd,
        systemQty,
        unitCost,
        qtyToAdd,
        systemQty,
        qtyToAdd,
        systemQty,
        countedBy,
        now,
        countId,
        productId,
      ],
    );
    await _enqueueStockCountSnapshot(countId);
    await refreshAll();
  }

  Future<void> _enqueueStockCountSnapshot(String countId) async {
    final db = await DatabaseHelper().database;
    final headers = await db.query('stock_counts', where: 'id = ?', whereArgs: [countId], limit: 1);
    if (headers.isEmpty) return;
    final lines = await db.query('stock_count_lines', where: 'countId = ?', whereArgs: [countId]);
    await SyncHooks.upsert('stock_counts', countId, {
      ...headers.first,
      'linesJson': jsonEncode(lines),
    });
  }

  Future<void> incrementCountedByBarcode(String countId, String barcode, String? userId) async {
    final product = products.findByBarcode(barcode);
    if (product == null) throw StateError('Barcode not found');
    await addCountedQty(
      countId: countId,
      productId: product.id,
      qtyToAdd: 1,
      countedBy: userId,
      wac: product.currentWac,
    );
  }

  Future<void> incrementCountedByProductId(String countId, String productId, String? userId) async {
    final product = products.findById(productId);
    await addCountedQty(
      countId: countId,
      productId: productId,
      qtyToAdd: 1,
      countedBy: userId,
      wac: product?.currentWac,
    );
  }

  Future<void> submitCountForReview(String countId) async {
    final db = await DatabaseHelper().database;
    await db.update('stock_counts', {'status': 'review'}, where: 'id = ?', whereArgs: [countId]);
    await SyncHooks.upsert('stock_counts', countId, {
      'id': countId,
      'status': 'review',
    });
    await refreshAll();
  }

  /// Returns true if second approver is required.
  Future<bool> needsSecondApprover(String countId) async {
    final count = _counts.firstWhere((c) => c.id == countId);
    return count.lines.any((l) => l.varianceValue >= varianceApprovalThresholdValue);
  }

  Future<String?> approveAndPostCount({
    required String countId,
    required String approverId,
    String? secondApproverId,
  }) async {
    final count = _counts.firstWhere((c) => c.id == countId);
    final needsSecond = await needsSecondApprover(countId);
    if (needsSecond) {
      if (secondApproverId == null || secondApproverId.isEmpty || secondApproverId == approverId) {
        final db = await DatabaseHelper().database;
        await db.update(
          'stock_counts',
          {'status': 'awaitingSecond', 'approvedBy': approverId},
          where: 'id = ?',
          whereArgs: [countId],
        );
        await refreshAll();
        return 'needs_second';
      }
    }

    final locId = count.locationId ?? ledger.defaultSaleLocationId;
    final db = await DatabaseHelper().database;
    await db.transaction((txn) async {
      for (final line in count.lines) {
        if (line.countedQty == null) continue;
        if (line.variance == 0) continue;
        await ledger.postMovement(
          productId: line.productId,
          locationId: locId,
          qtyChange: line.variance,
          type: StockMovementType.countAdjustment,
          refType: 'stock_count',
          refId: countId,
          userId: approverId,
          note: 'Count variance',
          unitCost: products.findById(line.productId)?.currentWac,
          txn: txn,
        );
      }
      await txn.update(
        'stock_counts',
        {
          'status': 'posted',
          'approvedBy': approverId,
          'secondApproverId': secondApproverId,
          'postedAt': DateTime.now().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [countId],
      );
    });
    await SyncHooks.upsert('stock_counts', countId, {
      ...count.toMap(),
      'status': 'posted',
      'approvedBy': approverId,
      'secondApproverId': secondApproverId,
      'postedAt': DateTime.now().toIso8601String(),
      'linesJson': jsonEncode(count.lines.map((l) => l.toMap()).toList()),
    });
    await refreshAll();
    return null;
  }

  Future<void> cancelCount(String countId) async {
    final db = await DatabaseHelper().database;
    await db.update('stock_counts', {'status': 'cancelled'}, where: 'id = ?', whereArgs: [countId]);
    await SyncHooks.upsert('stock_counts', countId, {'id': countId, 'status': 'cancelled'});
    await refreshAll();
  }

  // --- Lots ---
  Future<void> receiveLot({
    required String productId,
    required String locationId,
    required String lotCode,
    required int qty,
    String? expiryDate,
    double unitCost = 0,
  }) async {
    final id = DateTime.now().toIso8601String();
    final db = await DatabaseHelper().database;
    await db.insert(
      'stock_lots',
      StockLot(
        id: id,
        productId: productId,
        locationId: locationId,
        lotCode: lotCode,
        expiryDate: expiryDate,
        qty: qty,
        unitCost: unitCost,
        createdAt: DateTime.now().toIso8601String(),
      ).toMap(),
    );
    await refreshAll();
  }

  Future<List<StockLot>> fefoLots(String productId, String locationId) async {
    final db = await DatabaseHelper().database;
    final rows = await db.query(
      'stock_lots',
      where: 'productId = ? AND locationId = ? AND qty > 0',
      whereArgs: [productId, locationId],
      orderBy: "CASE WHEN expiryDate IS NULL THEN 1 ELSE 0 END, expiryDate ASC",
    );
    return rows.map(StockLot.fromMap).toList();
  }

  Future<void> consumeLotsFefo({
    required String productId,
    required String locationId,
    required int qty,
    Transaction? txn,
  }) async {
    final db = txn ?? await DatabaseHelper().database;
    var remaining = qty;
    final lots = await db.query(
      'stock_lots',
      where: 'productId = ? AND locationId = ? AND qty > 0',
      whereArgs: [productId, locationId],
      orderBy: "CASE WHEN expiryDate IS NULL THEN 1 ELSE 0 END, expiryDate ASC",
    );
    for (final lot in lots) {
      if (remaining <= 0) break;
      final q = (lot['qty'] as num).toInt();
      final take = q <= remaining ? q : remaining;
      await db.update('stock_lots', {'qty': q - take}, where: 'id = ?', whereArgs: [lot['id']]);
      remaining -= take;
    }
  }

  // --- Supplier RMA ---
  Future<void> createAndPostRma({
    required String supplierId,
    required String supplierName,
    required String locationId,
    required List<SupplierReturnLine> lines,
    String? userId,
    String? note,
    String? purchaseInvoiceId,
  }) async {
    final id = const Uuid().v4();
    final db = await DatabaseHelper().database;
    await db.transaction((txn) async {
      await txn.insert(
        'supplier_returns',
        SupplierReturn(
          id: id,
          supplierId: supplierId,
          supplierName: supplierName,
          locationId: locationId,
          status: StockDocStatus.posted,
          userId: userId,
          note: note,
          purchaseInvoiceId: purchaseInvoiceId,
          createdAt: DateTime.now().toIso8601String(),
          postedAt: DateTime.now().toIso8601String(),
        ).toMap(),
      );
      for (final line in lines) {
        await txn.insert(
          'supplier_return_lines',
          SupplierReturnLine(
            returnId: id,
            productId: line.productId,
            qty: line.qty,
            unitCost: line.unitCost,
            lotId: line.lotId,
          ).toMap(),
        );
        await ledger.postMovement(
          productId: line.productId,
          locationId: locationId,
          qtyChange: -line.qty,
          type: StockMovementType.supplierReturn,
          lotId: line.lotId,
          refType: 'supplier_return',
          refId: id,
          userId: userId,
          note: note,
          unitCost: line.unitCost,
          txn: txn,
        );
      }
    });
    await SyncHooks.upsert('supplier_returns', id, {
      'id': id,
      'supplierId': supplierId,
      'supplierName': supplierName,
      'locationId': locationId,
      'status': 'posted',
      'userId': userId,
      'note': note,
      'purchaseInvoiceId': purchaseInvoiceId,
      'createdAt': DateTime.now().toIso8601String(),
      'postedAt': DateTime.now().toIso8601String(),
      'linesJson': jsonEncode(lines.map((l) => l.toMap()).toList()),
    });
    await refreshAll();
  }

  // --- Reminders ---
  bool get monthlyCountDue {
    final now = DateTime.now();
    final key = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    return !_counts.any((c) =>
        c.periodType == CountPeriodType.monthly &&
        c.periodKey == key &&
        c.status == StockDocStatus.posted);
  }

  bool get yearlyCountDue {
    final key = '${DateTime.now().year}';
    return !_counts.any((c) =>
        c.periodType == CountPeriodType.yearly &&
        c.periodKey == key &&
        c.status == StockDocStatus.posted);
  }
}

extension _FirstOrNull2<E> on Iterable<E> {
  E? get firstOrNull {
    final it = iterator;
    if (it.moveNext()) return it.current;
    return null;
  }
}
