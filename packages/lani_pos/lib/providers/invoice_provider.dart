
import 'package:flutter/material.dart';
import '../models/invoice.dart';
import '../models/invoice_item.dart';
import '../models/inventory_models.dart';
import '../helpers/database_helper.dart';
import 'product_provider.dart';
import '../sync/sync_hooks.dart';
import 'package:uuid/uuid.dart';

class InvoiceProvider with ChangeNotifier {
  List<Invoice> _invoices = [];
  final ProductProvider _productProvider;
  bool _disposed = false;

  double? getLatestPurchasePrice(String productId) {
    // Find the latest purchase invoice containing this product
    final purchaseInvoices = _invoices
        .where((inv) => inv.items.any((item) => item.productId == productId))
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    if (purchaseInvoices.isNotEmpty) {
      final items = purchaseInvoices.first.items.where((item) => item.productId == productId).toList();
      if (items.isNotEmpty) {
        return items.first.purchasePrice;
      }
    }
    return null;
  }
  // Removed duplicate fields and methods. Only one set remains below.

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  List<Invoice> get invoices => [..._invoices];

  InvoiceProvider(this._productProvider) {
    fetchAndSetInvoices();
  }

  Future<void> fetchAndSetInvoices() async {
    final db = await DatabaseHelper().database;
    final invoicesData = await db.query('purchase_invoices', orderBy: 'date DESC');
    final List<Invoice> loadedInvoices = [];
    for (var invData in invoicesData) {
      final itemsData = await db.query('purchase_invoice_items', where: 'invoiceId = ?', whereArgs: [invData['id']]);
      final items = itemsData.map((item) => InvoiceItem.fromMap(item)).toList();
      loadedInvoices.add(Invoice.fromMap(invData, items));
    }
    _invoices = loadedInvoices;
    if (!_disposed) {
      notifyListeners();
    }
  }

  double get totalPurchaseValue {
    return _invoices.fold(0.0, (sum, inv) => sum + inv.totalAmount);
  }

  Future<void> addInvoice(Invoice invoice) async {
    final dbHelper = DatabaseHelper();
    final db = await dbHelper.database;
    final nextNumber = await dbHelper.getNextCounter('purchase_invoice_number');
    final newInvoice = Invoice(
      id: const Uuid().v4(),
      invoiceNumber: 'INV-${nextNumber.toString().padLeft(4, '0')}',
      supplierId: invoice.supplierId,
      supplierName: invoice.supplierName,
      date: invoice.date,
      items: invoice.items,
      userId: invoice.userId,
    );
    final pendingItemIds = <String>[];
    final pendingItems = <InvoiceItem>[];
    await db.transaction((txn) async {
      await txn.insert('purchase_invoices', newInvoice.toMap());
      for (var item in newInvoice.items) {
        final itemId = const Uuid().v4();
        await txn.insert('purchase_invoice_items', {
          'invoiceId': newInvoice.id,
          'remoteId': itemId,
          ...item.toMap(),
        });
        // Increase stock for each item in a purchase invoice
        await _productProvider.updateStock(
          item.productId,
          item.quantity,
          txn: txn,
          movementType: StockMovementType.purchase,
          recalcWac: true,
          refType: 'purchase',
          refId: newInvoice.id,
          userId: invoice.userId,
        );
        pendingItemIds.add(itemId);
        pendingItems.add(item);
      }
    
    });

    await _productProvider.fetchAndSetProducts();
    _invoices.insert(0, newInvoice);
    await SyncHooks.upsert('purchase_invoices', newInvoice.id, newInvoice.toMap());
    for (var i = 0; i < pendingItemIds.length; i++) {
      await SyncHooks.upsert('purchase_invoice_items', pendingItemIds[i], {
        'id': pendingItemIds[i],
        'invoiceId': newInvoice.id,
        ...pendingItems[i].toMap(),
      });
    }
    if (!_disposed) {
      notifyListeners();
    }
  }
  
  Future<void> deleteInvoice(String id) async {
    // Void: reverse stock then remove invoice rows.
    Invoice? invoice;
    try {
      invoice = _invoices.firstWhere((i) => i.id == id);
    } catch (_) {
      return;
    }
    final db = await DatabaseHelper().database;
    await db.transaction((txn) async {
      for (final item in invoice!.items) {
        await _productProvider.updateStock(
          item.productId,
          -item.quantity,
          txn: txn,
          movementType: StockMovementType.purchase,
          recalcWac: true,
          refType: 'purchase_void',
          refId: id,
        );
      }
      await txn.delete('purchase_invoice_items', where: 'invoiceId = ?', whereArgs: [id]);
      await txn.delete('purchase_invoices', where: 'id = ?', whereArgs: [id]);
    });
    _invoices.removeWhere((inv) => inv.id == id);
    await SyncHooks.delete('purchase_invoices', id);
    if (!_disposed) notifyListeners();
  }
  
  double? getLatestSellPrice(String productId) {
    final relevantInvoices = _invoices
      .where((inv) => inv.items.any((item) => item.productId == productId))
      .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    if (relevantInvoices.isNotEmpty) {
      return relevantInvoices.first.items
          .firstWhere((item) => item.productId == productId)
          .salePrice;
    }
    return null;
  }
  
  Future<void> updateInvoiceStatus(String id, InvoiceStatus status, String notes) async {
    final index = _invoices.indexWhere((inv) => inv.id == id);
    if (index != -1) {
      final oldInvoice = _invoices[index];
      final newInvoice = Invoice(
        id: oldInvoice.id,
        invoiceNumber: oldInvoice.invoiceNumber,
        supplierId: oldInvoice.supplierId,
        supplierName: oldInvoice.supplierName,
        date: oldInvoice.date,
        items: oldInvoice.items,
        userId: oldInvoice.userId,
        status: status,
        accountantNotes: notes,
      );
      _invoices[index] = newInvoice;
      
      final db = await DatabaseHelper().database;
      await db.update('purchase_invoices', {'status': invoiceStatusToString(status), 'accountantNotes': notes}, where: 'id = ?', whereArgs: [id]);
      await SyncHooks.upsert('purchase_invoices', id, newInvoice.toMap());
      if (!_disposed) {
        notifyListeners();
      }
    }
  }

  Invoice? findById(String id) {
    try {
      return _invoices.firstWhere((inv) => inv.id == id);
    } catch (e) {
      return null;
    }
  }
}