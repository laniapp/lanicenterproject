// File: test/pricing_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:lanicenter/core/utils/pricing.dart';
import 'package:lanicenter/models/product.dart';

Product _product({
  double price = 10000,
  double? wholesale,
  int wholesaleMoq = 10,
  double? divider,
  int dividerMoq = 50,
}) {
  return Product(
    id: 'p1',
    sku: 'SKU',
    name: 'Test',
    nameEn: 'Test',
    nameCkb: 'تێست',
    category: 'cat',
    brand: 'Lani',
    price: price,
    discountPercent: 0,
    wholesalePrice: wholesale,
    wholesaleMoq: wholesaleMoq,
    dividerPrice: divider,
    dividerMoq: dividerMoq,
    priceUnit: 'IQD',
    isAvailable: true,
    inStock: true,
    stockTotal: 100,
    images: const [],
  );
}

void main() {
  test('retail qty uses retail price', () {
    final p = _product(wholesale: 8000, divider: 6000);
    final r = Pricing.resolve(p, 1);
    expect(r.tier, 'retail');
    expect(r.unitPrice, 10000);
  });

  test('wholesale MOQ unlocks wholesale tier', () {
    final p = _product(wholesale: 8000, divider: 6000);
    final r = Pricing.resolve(p, 10);
    expect(r.tier, 'wholesale');
    expect(r.unitPrice, 8000);
  });

  test('divider MOQ unlocks divider tier', () {
    final p = _product(wholesale: 8000, divider: 6000);
    final r = Pricing.resolve(p, 50);
    expect(r.tier, 'divider');
    expect(r.unitPrice, 6000);
  });

  test('line total and savings', () {
    final p = _product(wholesale: 8000);
    expect(Pricing.lineTotal(p, 10), 80000);
    expect(Pricing.savingsVsRetail(p, 10), 20000);
  });
}
