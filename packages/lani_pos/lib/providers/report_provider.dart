import 'package:flutter/material.dart';
import 'package:lani_pos/models/product.dart';
import 'package:lani_pos/models/sale_invoice.dart';
import 'package:lani_pos/models/invoice_item.dart';
import 'package:lani_pos/providers/invoice_provider.dart';
import 'package:lani_pos/providers/product_provider.dart';
import 'package:lani_pos/providers/return_invoice_provider.dart';
import 'package:lani_pos/providers/sale_invoice_provider.dart';
import 'package:lani_pos/helpers/database_helper.dart';

class ReportProvider with ChangeNotifier {
  final SaleInvoiceProvider _saleInvoiceProvider;
  final ReturnInvoiceProvider _returnInvoiceProvider;
  final InvoiceProvider _purchaseInvoiceProvider;
  final ProductProvider _productProvider;

  ReportProvider(this._saleInvoiceProvider, this._returnInvoiceProvider,
      this._purchaseInvoiceProvider, this._productProvider);

  List<SaleInvoice> getFilteredSales(DateTimeRange? range) {
    if (range == null) {
      return _saleInvoiceProvider.invoices;
    }
    return _saleInvoiceProvider.invoices.where((inv) =>
        inv.date.isAfter(range.start) && inv.date.isBefore(range.end.add(const Duration(days: 1)))).toList();
  }

  double getSaleAmount(SaleInvoice sale) {
    return (sale.totalAmount - sale.discount);
  }

  double getTotalSalesAmount(List<SaleInvoice> sales) {
    return sales.fold(0.0, (sum, sale) => sum + getSaleAmount(sale));
  }

  /// Net sales subtracting expenditures in optional date range
  Future<double> getNetSales(List<SaleInvoice> sales, {DateTimeRange? range}) async {
    final salesAmount = getTotalSalesAmount(sales);
    final db = DatabaseHelper();
    final expenses = await db.getTotalExpenditureInRange(range?.start, range?.end);
    return salesAmount - expenses;
  }

  List<ProductPerformance> getProductPerformance(DateTimeRange? range) {
    final Map<String, ProductPerformance> performanceMap = {};

    final sales = getFilteredSales(range);
    final returns = _returnInvoiceProvider.returnInvoices.where((inv) {
        if (range == null) return true;
        return inv.date.isAfter(range.start) && inv.date.isBefore(range.end.add(const Duration(days: 1)));
    }).toList();

    for (var sale in sales) {
      for (var item in sale.items) {
        performanceMap.putIfAbsent(item.productId, () {
          // --- FIX STARTS HERE ---
          // Use the new, safer findById function. This is the correct lookup.
          Product? product = _productProvider.findById(item.productId);
          
          // If the product was deleted, create a "dummy" product from the invoice item.
          product ??= Product(
              id: item.productId,
              barcode: '', // Barcode is unknown for deleted products
              name: '${item.productName} (Deleted)',
              categoryName: '', // Category is unknown
              price: 0.0,
              wholesalePrice: 0.0,
              wholesalerPrice: 0.0,
            );
          // --- FIX ENDS HERE ---
          
          return ProductPerformance(product: product);
        });
        
        performanceMap[item.productId]!.addSale(item);
      }
    }
    
    for (var ret in returns) {
       for (var item in ret.items) {
        if (performanceMap.containsKey(item.productId)) {
          performanceMap[item.productId]!.addReturn(item);
        }
      }
    }
    
    final performanceList = performanceMap.values.where((p) => p.unitsSold > 0 || p.unitsReturned > 0).toList();
    performanceList.sort((a, b) => b.netUnitsSold.compareTo(a.netUnitsSold));
    return performanceList;
  }

  Map<String, double> getSupplierPerformance(DateTimeRange? range) {
    Map<String, double> supplierTotals = {};
    final purchases = _purchaseInvoiceProvider.invoices.where((inv) {
        if (range == null) return true;
        return inv.date.isAfter(range.start) && inv.date.isBefore(range.end.add(const Duration(days: 1)));
    }).toList();

    for (var invoice in purchases) {
      supplierTotals.update(
        invoice.supplierName, 
        (value) => value + invoice.totalAmount,
        ifAbsent: () => invoice.totalAmount
      );
    }
    return supplierTotals;
  }
}

class ProductPerformance {
  final Product product;
  int unitsSold = 0;
  int unitsReturned = 0;
  double totalRevenue = 0;
  double totalCost = 0;
  double returnRevenue = 0;
  double returnCost = 0;

  ProductPerformance({required this.product});

  void addSale(InvoiceItem item) {
    unitsSold += item.quantity;
    totalRevenue += (item.salePrice * item.quantity);
    final unitCost = (item.wacAtSale != null && item.wacAtSale! > 0) ? item.wacAtSale! : item.purchasePrice;
    totalCost += unitCost * item.quantity;
  }
  
  void addReturn(InvoiceItem item) {
    unitsReturned += item.quantity;
    returnRevenue += (item.salePrice * item.quantity);
    final unitCost = (item.wacAtSale != null && item.wacAtSale! > 0) ? item.wacAtSale! : item.purchasePrice;
    returnCost += unitCost * item.quantity;
  }
  
  int get netUnitsSold => unitsSold - unitsReturned;
  double get netRevenue => totalRevenue - returnRevenue;
  double get netCost => totalCost - returnCost;
  double get grossProfit => netRevenue - netCost;
}