import 'package:flutter/foundation.dart';
import 'package:lani_pos/helpers/database_helper.dart';
import 'package:lani_pos/models/invoice.dart';
import 'package:lani_pos/models/invoice_item.dart';
import 'package:lani_pos/models/sale_invoice.dart';
import 'package:lani_pos/models/inventory_models.dart';
import 'package:lani_pos/providers/product_provider.dart';
import 'package:lani_pos/sync/sync_hooks.dart';
import 'package:lani_pos/sync/sync_outbox.dart';
import 'package:uuid/uuid.dart';

class SaleInvoiceProvider with ChangeNotifier {
  List<SaleInvoice> _invoices = [];
  final ProductProvider _productProvider;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  List<SaleInvoice> get invoices => [..._invoices];

  SaleInvoiceProvider(this._productProvider) {
    fetchAndSetSaleInvoices();
  }

  Future<void> fetchAndSetSaleInvoices() async {
    final db = await DatabaseHelper().database;
    final invoicesData = await db.query('sale_invoices', orderBy: 'date DESC');
    final List<SaleInvoice> loadedInvoices = [];
    for (var invData in invoicesData) {
      final itemsData = await db.query('sale_invoice_items', where: 'invoiceId = ?', whereArgs: [invData['id']]);
      final items = itemsData.map((item) => InvoiceItem.fromMap(item)).toList();
      loadedInvoices.add(SaleInvoice.fromMap(invData, items));
    }
    _invoices = loadedInvoices;
    if (!_disposed) {
      notifyListeners();
    }
  }

  double get todaySales {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    double total = 0.0;
    for (var invoice in _invoices) {
      if (!invoice.date.isBefore(todayStart)) {
        total += (invoice.totalAmount - invoice.discount);
      }
    }
    return total;
  }

  Map<int, double> get weeklySales {
    Map<int, double> salesData = { 0: 0.0, 1: 0.0, 2: 0.0, 3: 0.0, 4: 0.0, 5: 0.0, 6: 0.0 };
    for (var invoice in _invoices) {
      salesData.update(invoice.date.weekday - 1, (value) => value + (invoice.totalAmount - invoice.discount), ifAbsent: () => (invoice.totalAmount - invoice.discount));
    }
    return salesData;
  }

  SaleInvoice? findById(String id) {
    try {
      return _invoices.firstWhere((inv) => inv.id == id);
    } catch (e) {
      return null;
    }
  }

  Future<String> addSaleInvoice(SaleInvoice invoice) async {
  final db = await DatabaseHelper().database;
    // Patch: Always set wacAtSale from product.currentWac for every item
    final patchedItems = invoice.items.map((item) {
      final product = _productProvider.findById(item.productId);
      final wacAtSale = product?.currentWac ?? item.wacAtSale ?? 0.0;
      return InvoiceItem(
        productId: item.productId,
        productName: item.productName,
        quantity: item.quantity,
        purchasePrice: item.purchasePrice,
        salePrice: item.salePrice,
        note: item.note,
        wacAtSale: wacAtSale,
        selectedImagePath: item.selectedImagePath,
        purchasePriceUsd: item.purchasePriceUsd,
        purchasePriceIqd: item.purchasePriceIqd,
        salePriceUsd: item.salePriceUsd,
        salePriceIqd: item.salePriceIqd,
      );
    }).toList();
    late final SaleInvoice newInvoice;
    final pendingItemIds = <String>[];
    final pendingItems = <InvoiceItem>[];

    // Capture counter for outbox AFTER the transaction — SyncOutbox.enqueue uses
    // DatabaseHelper().database and will deadlock if called while txn is open.
    var saleCounterNext = 0;
    await db.transaction((txn) async {
      // Keep a monotonic local counter for reporting; invoice PK is UUID (multi-device safe).
      final counterRows = await txn.query('counters', where: 'key = ?', whereArgs: ['sale_invoice_id']);
      final currentCounter = counterRows.isEmpty ? 0 : ((counterRows.first['value'] as int?) ?? 0);
      final next = currentCounter + 1;
      saleCounterNext = next;
      if (counterRows.isEmpty) {
        await txn.insert('counters', {'key': 'sale_invoice_id', 'value': next});
      } else {
        await txn.update('counters', {'value': next}, where: 'key = ?', whereArgs: ['sale_invoice_id']);
      }

      // UUID avoids multi-device collisions (padded numeric IDs conflict offline).
      final newId = const Uuid().v4();
      newInvoice = SaleInvoice(
        id: newId,
        customerId: invoice.customerId,
        customerName: invoice.customerName,
        paymentMethod: invoice.paymentMethod,
        items: patchedItems,
        totalAmount: invoice.totalAmount,
        discount: invoice.discount,
        amountPaid: invoice.amountPaid,
        changeDue: invoice.changeDue,
        date: invoice.date,
        userId: invoice.userId,
      );

      await txn.insert('sale_invoices', newInvoice.toMap());
      for (var item in newInvoice.items) {
        final itemId = const Uuid().v4();
        await txn.insert('sale_invoice_items', {
          'invoiceId': newInvoice.id,
          'remoteId': itemId,
          ...item.toMap(),
        });
        await _productProvider.updateStock(
          item.productId,
          -item.quantity,
          txn: txn,
          movementType: StockMovementType.sale,
          refType: 'sale',
          refId: newInvoice.id,
          userId: invoice.userId,
        );
        pendingItemIds.add(itemId);
        pendingItems.add(item);
      }
    });

    // Sync reporting counter so other devices take GREATEST(value).
    try {
      await SyncOutbox.instance.enqueue(
        entityType: 'counters',
        entityId: 'sale_invoice_id',
        operation: 'upsert',
        payload: {'key': 'sale_invoice_id', 'value': saleCounterNext},
      );
    } catch (_) {}

    await _productProvider.fetchAndSetProducts();
    _invoices.insert(0, newInvoice);
    await SyncHooks.upsert('sale_invoices', newInvoice.id, newInvoice.toMap());
    for (var i = 0; i < pendingItemIds.length; i++) {
      final itemId = pendingItemIds[i];
      final item = pendingItems[i];
      await SyncHooks.upsert('sale_invoice_items', itemId, {
        'id': itemId,
        'invoiceId': newInvoice.id,
        ...item.toMap(),
      });
    }
    // Stock ledger writes ran inside the sale txn without outbox (avoid deadlock).
    // Enqueue movements + balances now that the transaction has committed.
    try {
      final moves = await db.query(
        'stock_movements',
        where: 'refId = ?',
        whereArgs: [newInvoice.id],
      );
      for (final row in moves) {
        final id = row['id'] as String?;
        if (id == null) continue;
        await SyncHooks.upsert('stock_movements', id, Map<String, dynamic>.from(row));
        final productId = row['productId'] as String?;
        final locationId = row['locationId'] as String?;
        if (productId != null && locationId != null) {
          final bal = await db.query(
            'stock_balances',
            where: 'productId = ? AND locationId = ?',
            whereArgs: [productId, locationId],
            limit: 1,
          );
          if (bal.isNotEmpty) {
            await SyncHooks.upsert(
              'stock_balances',
              '$productId|$locationId',
              {
                'id': '$productId|$locationId',
                ...Map<String, dynamic>.from(bal.first),
              },
            );
          }
        }
      }
    } catch (_) {}
    if (!_disposed) {
      notifyListeners();
    }
    return newInvoice.id;
  }
  
  Future<void> updateSaleInvoiceStatus(String id, InvoiceStatus status, String notes) async {
    final index = _invoices.indexWhere((inv) => inv.id == id);
    if (index != -1) {
      final oldInvoice = _invoices[index];
      final newInvoice = SaleInvoice(
        id: oldInvoice.id,
        customerId: oldInvoice.customerId,
        customerName: oldInvoice.customerName,
        paymentMethod: oldInvoice.paymentMethod,
        items: oldInvoice.items,
        totalAmount: oldInvoice.totalAmount,
        discount: oldInvoice.discount,
        amountPaid: oldInvoice.amountPaid,
        changeDue: oldInvoice.changeDue,
        date: oldInvoice.date,
       
        userId: oldInvoice.userId,
        status: status,
        accountantNotes: notes,
      );
      _invoices[index] = newInvoice;

      final db = await DatabaseHelper().database;
      await db.update('sale_invoices', {'status': invoiceStatusToString(status), 'accountantNotes': notes}, where: 'id = ?', whereArgs: [id]);
      await SyncHooks.upsert('sale_invoices', id, newInvoice.toMap());
      if (!_disposed) {
        notifyListeners();
      }
    }
  }
}