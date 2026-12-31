import 'package:flutter_test/flutter_test.dart';
import 'package:lani_pos/helpers/kurdish_printing_helper.dart';
import 'package:lani_pos/helpers/price_label_digits.dart';
import 'package:lani_pos/helpers/price_label_pdf_helper.dart';
import 'package:lani_pos/models/price_label_layout.dart';
import 'package:lani_pos/widgets/price_label_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  test('saved label layouts keep new studio fields', () {
    final layout = PriceLabelLayout(
      showCategory: true,
      showSize: true,
      showStock: true,
      showWholesaler: true,
      showBorder: true,
      useQr: true,
      fieldOrder: ['name', 'price', 'barcode'],
    );
    final decoded = PriceLabelLayout.decode(layout.encode());
    expect(decoded.showCategory, isTrue);
    expect(decoded.showSize, isTrue);
    expect(decoded.showStock, isTrue);
    expect(decoded.showWholesaler, isTrue);
    expect(decoded.showBorder, isTrue);
    expect(decoded.useQr, isTrue);
    expect(decoded.resolvedFieldOrder().first, 'name');
    expect(decoded.resolvedFieldOrder(), contains('stock'));
  });

  test('old templates still open and gain the new field keys', () {
    final decoded = PriceLabelLayout.decode(
      '{"widthMm":50,"heightMm":30,"showPrice":true,"fieldOrder":["name","price"]}',
    );
    expect(decoded.widthMm, 50);
    expect(decoded.showCategory, isFalse);
    expect(decoded.resolvedFieldOrder(), containsAll(['name', 'price', 'barcode', 'stock']));
  });

  test('label PDF builds with category, QR, and extra prices', () async {
    final layout = PriceLabelLayout.preset50x30()
      ..showCategory = true
      ..showSize = true
      ..showStock = true
      ..showWholesaler = true
      ..showWholesale = true
      ..useQr = true
      ..showBorder = true
      ..showShopName = true
      ..shopName = 'بازاڕی ئازادی';
    final bytes = await PriceLabelPdfHelper.buildPdf(
      layout: layout,
      items: [
        PriceLabelItem(
          productId: 'p1',
          name: 'کراس',
          barcode: '1234567890123',
          category: 'جل',
          size: 'L',
          stock: 4,
          price: 15000,
          wholesalePrice: 12000,
          wholesalerPrice: 11000,
          packPcs: 6,
          copies: 2,
        ),
      ],
    );
    expect(bytes.length, greaterThan(500));
    expect(PriceLabelPdfHelper.expandCopies([
      PriceLabelItem(productId: 'p1', name: 'A', barcode: '1', price: 1, copies: 3),
    ]).length, 3);
  });

  test('small price stickers fill more of an A4 page', () {
    final small = PriceLabelLayout(widthMm: 30, heightMm: 20, sheetMode: true, pageMarginMm: 8, gapMm: 2);
    final large = PriceLabelLayout(widthMm: 70, heightMm: 50, sheetMode: true, pageMarginMm: 8, gapMm: 2);
    final smallFit = PriceLabelPdfHelper.sheetFit(small, autoColumns: true);
    final largeFit = PriceLabelPdfHelper.sheetFit(large, autoColumns: true);
    expect(smallFit.perPage, greaterThan(largeFit.perPage));
    expect(smallFit.perPage, greaterThan(20));
  });

  test('logo slider position is saved on the layout', () {
    final layout = PriceLabelLayout(
      widthMm: 30,
      heightMm: 20,
      showLogo: true,
      logoFreeMove: true,
      logoXMm: 4,
      logoYMm: 1.5,
    );
    final decoded = PriceLabelLayout.decode(layout.encode());
    expect(decoded.logoFreeMove, isTrue);
    expect(decoded.logoXMm, 4);
    expect(decoded.logoYMm, 1.5);
    expect(decoded.clampedLogoXMm(), lessThanOrEqualTo(30));
  });

  test('quick price accepts Kurdish digits and prints them', () async {
    expect(PriceLabelDigits.parsePrice('٢٥٠٠'), 2500);
    expect(PriceLabelDigits.parsePrice('۲,۵۰۰'), 2500);
    expect(PriceLabelDigits.parseInt('١٢'), 12);
    expect(
      PriceLabelDigits.formatPrice(
        2500,
        kurdishDigits: true,
        showCurrency: true,
        currencySuffix: 'IQD',
      ),
      '٢,٥٠٠ IQD',
    );
    final layout = PriceLabelLayout(
      widthMm: 30,
      heightMm: 20,
      sheetMode: true,
      showLogo: false,
      showProductName: false,
      showBarcode: false,
      showPrice: true,
      kurdishDigits: true,
    );
    final bytes = await PriceLabelPdfHelper.buildPdf(
      layout: layout,
      items: [
        PriceLabelItem(
          productId: '_quick_price',
          name: '',
          barcode: '',
          price: PriceLabelDigits.parsePrice('٢٥٠٠')!,
          copies: 2,
        ),
      ],
    );
    expect(bytes.length, greaterThan(400));
  });

  test('label font and bold flags survive save and load', () {
    final layout = PriceLabelLayout(
      labelFont: 'amiri',
      boldName: true,
      boldShop: false,
      boldPrice: false,
      nameFontPt: 11,
      priceFontPt: 18,
    );
    final decoded = PriceLabelLayout.decode(layout.encode());
    expect(decoded.labelFont, 'amiri');
    expect(decoded.boldName, isTrue);
    expect(decoded.boldShop, isFalse);
    expect(decoded.boldPrice, isFalse);
    expect(decoded.nameFontPt, 11);
    expect(decoded.priceFontPt, 18);
    expect(KurdishPrintingHelper.previewFamily('amiri'), 'LaniAmiriKurdishPdf');
    expect(PriceLabelPreview.previewFontPx(14, 2.8), closeTo(14 * 2.8 * 25.4 / 72.0, 0.001));
  });

  test('label PDF embeds the chosen print font', () async {
    final layout = PriceLabelLayout.preset50x30()
      ..labelFont = 'amiri'
      ..boldName = true
      ..showProductName = true
      ..showPrice = true;
    final bytes = await PriceLabelPdfHelper.buildPdf(
      layout: layout,
      items: [
        PriceLabelItem(productId: 'p1', name: 'کراس', barcode: '123', price: 2500),
      ],
    );
    final asText = String.fromCharCodes(bytes);
    expect(bytes.length, greaterThan(500));
    expect(asText.contains('LaniAmiriKurdishPdf'), isTrue);
  });

  test('too-large price type is fitted to the label height', () {
    final layout = PriceLabelLayout(widthMm: 90, heightMm: 20, marginMm: 1.5, priceFontPt: 28);
    expect(layout.fitFontPt(28), lessThan(28));
    expect(layout.fitFontPt(12), 12);
  });
}
