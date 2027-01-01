import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lani_pos/helpers/app_localizations.dart';
import 'package:lani_pos/helpers/thermal_receipt_pdf_helper.dart';
import 'package:lani_pos/models/invoice_item.dart';
import 'package:lani_pos/providers/settings_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'autoRateEnabled': false,
      'businessName': 'بازاڕی ئازادی',
    });
  });

  InvoiceItem item() => InvoiceItem(
        productId: 'p1',
        productName: 'چای ڤانێلیا',
        quantity: 2,
        purchasePrice: 1000,
        salePrice: 1500,
      );

  test('80 mm cash receipt is black Kurdish UI type with cutter feed', () async {
    final settings = SettingsProvider();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    settings.businessName = 'بازاڕی ئازادی';
    final loc = AppLocalizations(const Locale('ckb'));
    final bytes = await ThermalReceiptPdfHelper.generateCashReceipt(
      cartItems: [item()],
      soldAt: DateTime(2027, 1, 1, 18, 32, 45, 123),
      subtotal: 3000,
      discountAmount: 0,
      totalAmount: 3000,
      amountPaid: 5000,
      changeDue: 2000,
      settingsProvider: settings,
      loc: loc,
      cashierName: 'شەنکار مەردان',
    );
    final asText = String.fromCharCodes(bytes);
    expect(bytes.length, greaterThan(800));
    expect(asText.contains('Helvetica'), isFalse);
    expect(asText.contains('LaniSansUiKurdishPdf'), isTrue);
    expect(
      ThermalReceiptPdfHelper.pageFormat.width,
      closeTo(80 * 72 / 25.4, 0.2),
    );
    expect(
      ThermalReceiptPdfHelper.pageFormat.marginBottom,
      closeTo(18 * 72 / 25.4, 0.2),
    );
    final media = RegExp(r'/MediaBox\s*\[\s*0\s+0\s+([0-9.]+)').firstMatch(asText);
    expect(media, isNotNull);
    expect(double.parse(media!.group(1)!), closeTo(80 * 72 / 25.4, 1.0));
    final out = File('/tmp/lani-pos-verify/ckb-thermal-cash-receipt.pdf');
    await out.parent.create(recursive: true);
    await out.writeAsBytes(bytes, flush: true);
  });

  test('80 mm debt receipt stays on the same roll width', () async {
    final settings = SettingsProvider();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final loc = AppLocalizations(const Locale('ckb'));
    final bytes = await ThermalReceiptPdfHelper.generateDebtReceipt(
      cartItems: [item()],
      soldAt: DateTime(2027, 1, 1, 18, 33, 10),
      subtotal: 3000,
      discountAmount: 0,
      totalAmount: 3000,
      settingsProvider: settings,
      loc: loc,
      cashierName: 'شەنکار مەردان',
      customerName: 'هانا عەبدوڵا',
      customerPhone: '07700000000',
    );
    final asText = String.fromCharCodes(bytes);
    expect(asText.contains('LaniSansUiKurdishPdf'), isTrue);
    final media = RegExp(r'/MediaBox\s*\[\s*0\s+0\s+([0-9.]+)').firstMatch(asText);
    expect(media, isNotNull);
    expect(double.parse(media!.group(1)!), closeTo(80 * 72 / 25.4, 1.0));
  });

  test('English till still draws Kurdish receipt lines right to left', () async {
    final settings = SettingsProvider();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    settings.businessName = 'nawendy sana';
    final loc = AppLocalizations(const Locale('en'));
    final bytes = await ThermalReceiptPdfHelper.generateCashReceipt(
      cartItems: [
        InvoiceItem(
          productId: 'p2',
          productName: 'ئاوی مەزمەز ٥ لیتر',
          quantity: 1,
          purchasePrice: 4000,
          salePrice: 5000,
        ),
      ],
      subtotal: 5000,
      discountAmount: 0,
      totalAmount: 5000,
      amountPaid: 5000,
      changeDue: 0,
      settingsProvider: settings,
      loc: loc,
      cashierName: 'شەنکار مەردان',
      soldAt: DateTime(2027, 1, 1, 18, 32, 45, 123),
    );
    final out = File('/tmp/lani-pos-verify/en-thermal-kurdish-receipt.pdf');
    await out.parent.create(recursive: true);
    await out.writeAsBytes(bytes, flush: true);
    final asText = String.fromCharCodes(bytes);
    expect(bytes.length, greaterThan(800));
    expect(asText.contains('LaniSansUiKurdishPdf'), isTrue);
    expect(asText.contains('64a390c8-5335-42ae-9543-488114057be4'), isFalse);
    expect(
      ThermalReceiptPdfHelper.shortReceiptNumber(
        DateTime(2027, 1, 1, 18, 32, 45, 123),
      ),
      '450132180127123',
    );
  });

  test('cashier receipt paper persists thermal 80 mm', () async {
    SharedPreferences.setMockInitialValues({
      'autoRateEnabled': false,
      'cashierReceiptPaper': 'thermal80',
    });
    final settings = SettingsProvider();
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(settings.cashierReceiptThermal, isTrue);
    settings.setCashierReceiptPaper(SettingsProvider.cashierReceiptPaperA4);
    expect(settings.cashierReceiptThermal, isFalse);
  });
}
