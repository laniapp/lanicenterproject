// lib/helpers/currency_helper.dart

import 'package:provider/provider.dart';
import 'package:flutter/material.dart';
import '../providers/settings_provider.dart';

/// Professional currency helper for USD/IQD dual-currency system
/// 
/// Key Features:
/// - All prices stored in IQD in database
/// - Real-time IQD/USD conversion for display
/// - Cashiers can input either USD or IQD
/// - Reports show both currencies
/// - Automatic exchange rate updates
class CurrencyHelper {
  
  /// Format amount for display based on current currency setting
  static String formatAmount(BuildContext context, double amount, {bool showBothCurrencies = false}) {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    
    if (showBothCurrencies) {
      // For reports - show both USD and IQD
      final iqdAmount = amount; // Assume amount is in IQD (database storage)
      final usdAmount = settings.convertIqdToUsd(iqdAmount);
      return '\$${usdAmount.toStringAsFixed(2)} (${iqdAmount.toStringAsFixed(0)} دینار)';
    } else {
      // Regular display based on selected currency
      switch (settings.currency) {
        case Currency.usd:
          final usdAmount = settings.convertIqdToUsd(amount);
          return '\$${usdAmount.toStringAsFixed(2)}';
        case Currency.iqd:
          return '${amount.toStringAsFixed(0)} دینار';
      }
    }
  }
  
  /// Format amount for cashier input (always show IQD equivalent)
  static String formatForCashier(BuildContext context, double iqdAmount) {
    return '${iqdAmount.toStringAsFixed(0)} دینار';
  }
  
  /// Convert user input to IQD for database storage
  static double convertInputToIqd(BuildContext context, double inputAmount, Currency inputCurrency) {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    
    switch (inputCurrency) {
      case Currency.usd:
        return settings.convertUsdToIqd(inputAmount);
      case Currency.iqd:
        return inputAmount;
    }
  }
  
  /// Get current exchange rate display text
  static String getExchangeRateText(BuildContext context) {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final rate = settings.getCurrentExchangeRate();
    return '1 USD = ${rate.toStringAsFixed(2)} IQD';
  }
  
  /// Check if exchange rate needs updating
  static bool needsRateUpdate(BuildContext context) {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    return !settings.isExchangeRateCurrent();
  }
  
  /// Format total for invoice/receipt (shows both currencies)
  static String formatInvoiceTotal(BuildContext context, double iqdTotal) {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final usdTotal = settings.convertIqdToUsd(iqdTotal);
    
    return '''
Total: \$${usdTotal.toStringAsFixed(2)}
المجموع: ${iqdTotal.toStringAsFixed(0)} دینار
کۆی گشتی: ${iqdTotal.toStringAsFixed(0)} دینار''';
  }
  
  /// Format amount for reports (professional dual display)
  static String formatReportAmount(BuildContext context, double usdAmount) {
    return formatAmount(context, usdAmount, showBothCurrencies: true);
  }
  
  /// Get currency symbol for selected currency
  static String getCurrencySymbol(BuildContext context) {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    return settings.currencySymbol;
  }
  
  /// Calculate change in both currencies
  static Map<String, String> calculateChange(BuildContext context, double iqdTotal, double paidAmount, Currency paidCurrency) {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    
    // Convert paid amount to IQD
    final paidIqd = convertInputToIqd(context, paidAmount, paidCurrency);
    final changeIqd = paidIqd - iqdTotal;
    
    if (changeIqd <= 0) {
      return {'usd': '\$0.00', 'iqd': '0 دینار'};
    }
    
    final changeUsd = settings.convertIqdToUsd(changeIqd);
    
    return {
      'usd': '\$${changeUsd.toStringAsFixed(2)}',
      'iqd': '${changeIqd.toStringAsFixed(0)} دینار'
    };
  }
  
  /// Format price for product display (shows customer-friendly IQD)
  static String formatProductPrice(BuildContext context, double iqdPrice) {
    // Always show IQD for products (customer-facing)
    return '${iqdPrice.toStringAsFixed(0)} دینار';
  }
  
  /// Parse user input amount (handles both USD and IQD)
  static double parseInputAmount(String input, Currency inputCurrency) {
    // Remove currency symbols and clean input
    String cleanInput = input
        .replaceAll('\$', '')
        .replaceAll('دینار', '')
        .replaceAll(',', '')
        .trim();
    
    return double.tryParse(cleanInput) ?? 0.0;
  }
  
  /// Get exchange rate status indicator
  static Widget getExchangeRateStatus(BuildContext context) {
    final settings = Provider.of<SettingsProvider>(context);
    final isRecent = settings.isExchangeRateCurrent();
    
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isRecent ? Colors.green : Colors.orange,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isRecent ? Icons.check_circle : Icons.warning,
            color: Colors.white,
            size: 16,
          ),
          const SizedBox(width: 4),
          Text(
            getExchangeRateText(context),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

/// Extension for easy currency formatting
extension CurrencyExtension on double {
  String toUSD() => '\$${toStringAsFixed(2)}';
  String toIQD() => '${toStringAsFixed(0)} دینار';
  
  String formatCurrency(BuildContext context) {
    return CurrencyHelper.formatAmount(context, this);
  }
  
  String formatDualCurrency(BuildContext context) {
    return CurrencyHelper.formatAmount(context, this, showBothCurrencies: true);
  }
}
