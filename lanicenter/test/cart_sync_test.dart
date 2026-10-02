// File: test/cart_sync_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:lanicenter/models/cart_models.dart';
import 'package:lanicenter/models/product.dart';

Product _p() => Product(
      id: 'abc',
      sku: 'SKU1',
      name: 'Chair',
      nameEn: 'Chair',
      nameCkb: 'کورسی',
      category: 'Furniture',
      brand: 'Lani',
      price: 50000,
      discountPercent: 10,
      wholesalePrice: 40000,
      wholesaleMoq: 5,
      dividerMoq: 20,
      priceUnit: 'IQD',
      isAvailable: true,
      inStock: true,
      stockTotal: 40,
      images: const ['https://example.com/a.jpg'],
    );

void main() {
  test('LocalCartItem JSON roundtrip preserves qty and product id', () {
    final item = LocalCartItem(
      product: _p(),
      quantity: 12,
      variantId: 'var-1',
    );
    final again = LocalCartItem.fromJson(item.toJson());
    expect(again.quantity, 12);
    expect(again.product.id, 'abc');
    expect(again.variantId, 'var-1');
    expect(again.product.price, 50000);
    expect(again.product.wholesaleMoq, 5);
  });

  test('CartSnapshot.fromJson builds lines and itemCount', () {
    final snap = CartSnapshot.fromJson({
      'currency': 'IQD',
      'items': [
        {
          'id': '1',
          'productId': 'abc',
          'variantId': 'var-pink',
          'variantLabel': 'Pink',
          'quantity': 3,
          'unitPrice': 40000,
          'tier': 'wholesale',
          'lineTotal': 120000,
          'product': _p().toLocalJson(),
        },
        {
          'id': '2',
          'productId': 'abc',
          'variantId': 'var-black',
          'variantLabel': 'Black',
          'quantity': 2,
          'unitPrice': 40000,
          'tier': 'wholesale',
          'lineTotal': 80000,
          'product': _p().toLocalJson(),
        },
      ],
    });
    expect(snap.items.length, 2);
    expect(snap.itemCount, 5);
    expect(snap.currency, 'IQD');
    expect(snap.items.first.variantId, 'var-pink');
    expect(snap.items.first.effectiveUnit, 40000);
    expect(cartLineKey('abc', 'var-pink'), 'abc::var-pink');
  });
}
