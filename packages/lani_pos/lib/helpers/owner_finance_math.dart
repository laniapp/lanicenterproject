import 'package:flutter/material.dart';

import '../models/customer.dart';
import '../models/debt_transaction.dart';
import '../models/expenditure.dart';
import '../models/return_invoice.dart';
import '../models/sale_invoice.dart';
import '../providers/bank_provider.dart';

enum OwnerPayKind { cash, card, mobile, debt }

class OwnerFinanceSnapshot {
  final double cashSales;
  final double cardSales;
  final double mobileSales;
  final double debtSales;
  final double totalReturns;
  final double cashReturns;
  final double netSales;
  final double debtCollections;
  final double customersOwe;
  final double shopOwesCustomers;
  final double expenditures;
  final double receivedFromOwner;
  final double sentToOwner;
  final double tillDeposits;
  final double cashInHand;
  final double bankBalance;
  final double available;

  const OwnerFinanceSnapshot({
    required this.cashSales,
    required this.cardSales,
    required this.mobileSales,
    required this.debtSales,
    required this.totalReturns,
    required this.cashReturns,
    required this.netSales,
    required this.debtCollections,
    required this.customersOwe,
    required this.shopOwesCustomers,
    required this.expenditures,
    required this.receivedFromOwner,
    required this.sentToOwner,
    required this.tillDeposits,
    required this.cashInHand,
    required this.bankBalance,
    required this.available,
  });
}

OwnerPayKind classifyOwnerPayKind(String raw) {
  final method = raw.toLowerCase();
  if (method.contains('debt') || method.contains('credit')) return OwnerPayKind.debt;
  if (method.contains('card')) return OwnerPayKind.card;
  if (method.contains('mobile')) return OwnerPayKind.mobile;
  return OwnerPayKind.cash;
}

bool ownerFinanceInRange(DateTime date, DateTimeRange? range) {
  if (range == null) return true;
  final start = DateTime(range.start.year, range.start.month, range.start.day);
  final endExclusive = DateTime(range.end.year, range.end.month, range.end.day).add(const Duration(days: 1));
  return !date.isBefore(start) && date.isBefore(endExclusive);
}

double saleNet(SaleInvoice sale) => sale.totalAmount - sale.discount;

/// Owner-finance totals. Bank balance is the live bank-account sum.
/// Sales never get added into that bank figure.
OwnerFinanceSnapshot computeOwnerFinance({
  required List<SaleInvoice> sales,
  required List<ReturnInvoice> returns,
  required List<DebtTransaction> debtTransactions,
  required List<Customer> customers,
  required List<Expenditure> expenditures,
  required List<BankTransaction> bankTransactions,
  required double bankBalance,
  DateTimeRange? range,
}) {
  final salesById = {for (final sale in sales) sale.id: sale};

  double cashSales = 0;
  double cardSales = 0;
  double mobileSales = 0;
  double debtSales = 0;
  for (final sale in sales) {
    if (!ownerFinanceInRange(sale.date, range)) continue;
    final net = saleNet(sale);
    switch (classifyOwnerPayKind(sale.paymentMethod)) {
      case OwnerPayKind.cash:
        cashSales += net;
        break;
      case OwnerPayKind.card:
        cardSales += net;
        break;
      case OwnerPayKind.mobile:
        mobileSales += net;
        break;
      case OwnerPayKind.debt:
        debtSales += net;
        break;
    }
  }

  double totalReturns = 0;
  double cashReturns = 0;
  for (final ret in returns) {
    if (!ownerFinanceInRange(ret.date, range)) continue;
    final amount = ret.totalAmount;
    totalReturns += amount;
    final original = salesById[ret.originalSaleInvoiceId];
    final kind = original == null ? OwnerPayKind.cash : classifyOwnerPayKind(original.paymentMethod);
    if (kind == OwnerPayKind.cash) cashReturns += amount;
  }

  double debtCollections = 0;
  for (final tx in debtTransactions) {
    if (!ownerFinanceInRange(tx.date, range)) continue;
    if (tx.type == TransactionType.payment) debtCollections += tx.amountIqd;
  }

  final customersOwe = customers.fold<double>(0, (sum, c) => sum + (c.totalDebt > 0 ? c.totalDebt : 0));
  final shopOwesCustomers = customers.fold<double>(0, (sum, c) => sum + (c.totalDebt < 0 ? c.totalDebt.abs() : 0));

  double expenditureTotal = 0;
  for (final item in expenditures) {
    if (item.isDeleted) continue;
    if (!ownerFinanceInRange(item.date, range)) continue;
    expenditureTotal += item.amount;
  }

  double receivedFromOwner = 0;
  double sentToOwner = 0;
  double tillDeposits = 0;
  for (final tx in bankTransactions) {
    if (!ownerFinanceInRange(tx.date, range)) continue;
    if (tx.type == 'receive') receivedFromOwner += tx.amount;
    if (tx.type == 'send') sentToOwner += tx.amount;
    if (tx.type == 'deposit') tillDeposits += tx.amount;
  }

  final netSales = cashSales + cardSales + mobileSales + debtSales - totalReturns;
  final cashInHand = cashSales - cashReturns + debtCollections - expenditureTotal - tillDeposits;
  final available = bankBalance + cashInHand;

  return OwnerFinanceSnapshot(
    cashSales: cashSales,
    cardSales: cardSales,
    mobileSales: mobileSales,
    debtSales: debtSales,
    totalReturns: totalReturns,
    cashReturns: cashReturns,
    netSales: netSales,
    debtCollections: debtCollections,
    customersOwe: customersOwe,
    shopOwesCustomers: shopOwesCustomers,
    expenditures: expenditureTotal,
    receivedFromOwner: receivedFromOwner,
    sentToOwner: sentToOwner,
    tillDeposits: tillDeposits,
    cashInHand: cashInHand,
    bankBalance: bankBalance,
    available: available,
  );
}
