import 'package:flutter/material.dart';
import '../models/return_invoice.dart';
import '../models/invoice.dart';
import '../models/invoice_item.dart';
import '../models/inventory_models.dart';
import '../helpers/database_helper.dart';
import 'product_provider.dart';
import '../sync/sync_hooks.dart';
import 'package:uuid/uuid.dart';

class ReturnInvoiceProvider with ChangeNotifier {
  List<ReturnInvoice> _returnInvoices = [];
  final ProductProvider _productProvider;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  List<ReturnInvoice> get returnInvoices => [..._returnInvoices];

  ReturnInvoiceProvider(this._productProvider) {
    fetchAndSetReturnInvoices();
  }
  
  Future<void> fetchAndSetReturnInvoices() async {
    final db = await DatabaseHelper().database;
    final invoicesData = await db.query('return_invoices', orderBy: 'date DESC');
    final List<ReturnInvoice> loadedInvoices = [];
    for (var invData in invoicesData) {
      final itemsData = await db.query('return_invoice_items', where: 'returnInvoiceId = ?', whereArgs: [invData['id']]);
      final items = itemsData.map((item) => InvoiceItem.fromMap(item)).toList();
      loadedInvoices.add(ReturnInvoice.fromMap(invData, items));
    }
    _returnInvoices = loadedInvoices;
    if (!_disposed) {
      notifyListeners();
    }
  }

  Future<void> addReturnInvoice(ReturnInvoice returnInvoice) async {
    final dbHelper = DatabaseHelper();
    final db = await dbHelper.database;
    final nextNumber = await dbHelper.getNextCounter('return_invoice_number');
    final newReturn = ReturnInvoice(
      id: const Uuid().v4(),
      returnInvoiceNumber: 'RET-${nextNumber.toString().padLeft(4, '0')}',
      originalSaleInvoiceId: returnInvoice.originalSaleInvoiceId,
      date: DateTime.now(),
      items: returnInvoice.items,
      userId: returnInvoice.userId,
      reason: returnInvoice.reason,
    );
    final pendingItemIds = <String>[];
    final pendingItems = <InvoiceItem>[];
    await db.transaction((txn) async {
       await txn.insert('return_invoices', newReturn.toMap());
        for (var item in newReturn.items) {
          final itemId = const Uuid().v4();
          await txn.insert('return_invoice_items', {
            'returnInvoiceId': newReturn.id,
            'remoteId': itemId,
            ...item.toMap(),
          });
          // Increase stock for each returned item
          await _productProvider.updateStock(
            item.productId,
            item.quantity,
            txn: txn,
            movementType: StockMovementType.returnIn,
            recalcWac: false,
            refType: 'return',
            refId: newReturn.id,
            userId: returnInvoice.userId,
          );
          pendingItemIds.add(itemId);
          pendingItems.add(item);
        }
    });

    await _productProvider.fetchAndSetProducts();
    _returnInvoices.insert(0, newReturn);
    await SyncHooks.upsert('return_invoices', newReturn.id, newReturn.toMap());
    for (var i = 0; i < pendingItemIds.length; i++) {
      await SyncHooks.upsert('return_invoice_items', pendingItemIds[i], {
        'id': pendingItemIds[i],
        'returnInvoiceId': newReturn.id,
        ...pendingItems[i].toMap(),
      });
    }
    if (!_disposed) {
      notifyListeners();
    }
  }
  
  Future<void> updateReturnInvoiceStatus(String id, InvoiceStatus status, String notes) async {
    final index = _returnInvoices.indexWhere((inv) => inv.id == id);
    if (index != -1) {
      final oldInvoice = _returnInvoices[index];
      final newInvoice = ReturnInvoice(
        id: oldInvoice.id,
        returnInvoiceNumber: oldInvoice.returnInvoiceNumber,
        originalSaleInvoiceId: oldInvoice.originalSaleInvoiceId,
        date: oldInvoice.date,
        items: oldInvoice.items,
        userId: oldInvoice.userId,
        reason: oldInvoice.reason,
        status: status,
        accountantNotes: notes,
      );
      _returnInvoices[index] = newInvoice;

      final db = await DatabaseHelper().database;
      await db.update('return_invoices', {'status': invoiceStatusToString(status), 'accountantNotes': notes}, where: 'id = ?', whereArgs: [id]);
      await SyncHooks.upsert('return_invoices', id, newInvoice.toMap());
      if (!_disposed) {
        notifyListeners();
      }
    }
  }
}