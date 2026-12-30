import '../models/customer.dart';
import '../models/debt_transaction.dart';
import '../models/invoice.dart';
import '../models/invoice_item.dart';
import '../models/return_invoice.dart';
import '../models/sale_invoice.dart';

double itemUnitCost(InvoiceItem item) {
  final wac = item.wacAtSale;
  if (wac != null && wac > 0) return wac;
  if (item.purchasePrice > 0) return item.purchasePrice;
  return item.purchasePriceIqd;
}

double itemsCost(List<InvoiceItem> items) {
  return items.fold<double>(0, (sum, item) => sum + itemUnitCost(item) * item.quantity);
}

double saleRevenue(SaleInvoice sale) => sale.totalAmount - sale.discount;

double saleCost(SaleInvoice sale) => itemsCost(sale.items);

double saleProfit(SaleInvoice sale) => saleRevenue(sale) - saleCost(sale);

class ProfitSnapshot {
  final double revenue;
  final double cost;
  final double returns;
  final double returnCost;
  final double grossProfit;

  const ProfitSnapshot({
    required this.revenue,
    required this.cost,
    required this.returns,
    required this.returnCost,
    required this.grossProfit,
  });
}

ProfitSnapshot computeProfit({
  required List<SaleInvoice> sales,
  required List<ReturnInvoice> returns,
}) {
  final revenue = sales.fold<double>(0, (sum, sale) => sum + saleRevenue(sale));
  final cost = sales.fold<double>(0, (sum, sale) => sum + saleCost(sale));
  final returnRevenue = returns.fold<double>(0, (sum, ret) => sum + ret.totalAmount);
  final returnCost = returns.fold<double>(0, (sum, ret) => sum + itemsCost(ret.items));
  return ProfitSnapshot(
    revenue: revenue,
    cost: cost,
    returns: returnRevenue,
    returnCost: returnCost,
    grossProfit: (revenue - returnRevenue) - (cost - returnCost),
  );
}

class DebtAgingBucket {
  final double current;
  final double days31to60;
  final double days61to90;
  final double over90;

  const DebtAgingBucket({
    required this.current,
    required this.days31to60,
    required this.days61to90,
    required this.over90,
  });

  double get total => current + days31to60 + days61to90 + over90;
}

class CustomerDebtAging {
  final Customer customer;
  final DebtAgingBucket bucket;

  const CustomerDebtAging({required this.customer, required this.bucket});
}

bool debtTransactionReducesBalance(TransactionType type) {
  return type == TransactionType.payment || type == TransactionType.returnCredit;
}

DebtAgingBucket ageCustomerDebt({
  required List<DebtTransaction> transactions,
  required DateTime asOf,
}) {
  final chrono = [...transactions]..sort((a, b) => a.date.compareTo(b.date));
  final lots = <_DebtLot>[];
  for (final tx in chrono) {
    if (tx.type == TransactionType.debt) {
      lots.add(_DebtLot(date: tx.date, remaining: tx.amountIqd));
      continue;
    }
    if (!debtTransactionReducesBalance(tx.type)) continue;
    var left = tx.amountIqd.abs();
    for (final lot in lots) {
      if (left <= 0) break;
      if (lot.remaining <= 0) continue;
      final used = lot.remaining < left ? lot.remaining : left;
      lot.remaining -= used;
      left -= used;
    }
  }

  var current = 0.0;
  var days31to60 = 0.0;
  var days61to90 = 0.0;
  var over90 = 0.0;
  for (final lot in lots) {
    if (lot.remaining <= 0) continue;
    final age = asOf.difference(DateTime(lot.date.year, lot.date.month, lot.date.day)).inDays;
    if (age <= 30) {
      current += lot.remaining;
    } else if (age <= 60) {
      days31to60 += lot.remaining;
    } else if (age <= 90) {
      days61to90 += lot.remaining;
    } else {
      over90 += lot.remaining;
    }
  }
  return DebtAgingBucket(
    current: current,
    days31to60: days31to60,
    days61to90: days61to90,
    over90: over90,
  );
}

List<CustomerDebtAging> buildDebtAging({
  required List<Customer> customers,
  required List<DebtTransaction> transactions,
  required DateTime asOf,
}) {
  final byCustomer = <String, List<DebtTransaction>>{};
  for (final tx in transactions) {
    byCustomer.putIfAbsent(tx.customerId, () => []).add(tx);
  }
  final rows = <CustomerDebtAging>[];
  for (final customer in customers) {
    if (customer.totalDebt <= 0) continue;
    rows.add(
      CustomerDebtAging(
        customer: customer,
        bucket: ageCustomerDebt(
          transactions: byCustomer[customer.id] ?? const [],
          asOf: asOf,
        ),
      ),
    );
  }
  rows.sort((a, b) => b.customer.totalDebt.compareTo(a.customer.totalDebt));
  return rows;
}

class SupplierBalance {
  final String supplierId;
  final String supplierName;
  final double purchases;
  final double returns;
  final double balance;

  const SupplierBalance({
    required this.supplierId,
    required this.supplierName,
    required this.purchases,
    required this.returns,
    required this.balance,
  });
}

List<SupplierBalance> buildSupplierBalances({
  required List<Invoice> purchases,
  required List<SupplierReturnCredit> returns,
}) {
  final map = <String, SupplierBalance>{};
  for (final invoice in purchases) {
    final key = invoice.supplierId.isNotEmpty ? invoice.supplierId : invoice.supplierName;
    final prev = map[key];
    map[key] = SupplierBalance(
      supplierId: invoice.supplierId,
      supplierName: invoice.supplierName,
      purchases: (prev?.purchases ?? 0) + invoice.totalAmount,
      returns: prev?.returns ?? 0,
      balance: 0,
    );
  }
  for (final ret in returns) {
    final key = ret.supplierId.isNotEmpty ? ret.supplierId : ret.supplierName;
    final prev = map[key];
    map[key] = SupplierBalance(
      supplierId: ret.supplierId,
      supplierName: prev?.supplierName ?? ret.supplierName,
      purchases: prev?.purchases ?? 0,
      returns: (prev?.returns ?? 0) + ret.amount,
      balance: 0,
    );
  }
  final rows = map.values
      .map(
        (row) => SupplierBalance(
          supplierId: row.supplierId,
          supplierName: row.supplierName,
          purchases: row.purchases,
          returns: row.returns,
          balance: row.purchases - row.returns,
        ),
      )
      .toList()
    ..sort((a, b) => b.balance.compareTo(a.balance));
  return rows;
}

class SupplierReturnCredit {
  final String supplierId;
  final String supplierName;
  final double amount;

  const SupplierReturnCredit({
    required this.supplierId,
    required this.supplierName,
    required this.amount,
  });
}

class _DebtLot {
  final DateTime date;
  double remaining;
  _DebtLot({required this.date, required this.remaining});
}
