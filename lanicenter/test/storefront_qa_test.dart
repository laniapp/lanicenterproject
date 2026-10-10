import 'package:flutter_test/flutter_test.dart';
import 'package:lanicenter/core/utils/governorates.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/l10n/localized_text.dart';
import 'package:lanicenter/models/category.dart';
import 'package:lanicenter/models/product.dart';
import 'package:lanicenter/models/product_variant.dart';

ProductVariant _v({
  required String id,
  required String sku,
  int stock = 0,
  String? color,
  String? size,
}) {
  return ProductVariant(
    id: id,
    sku: sku,
    attributes: {
      'Color': ?color,
      'Size': ?size,
    },
    retailPrice: 1000,
    stock: stock,
    isAvailable: true,
  );
}

Product _tasbihLike() {
  return Product(
    id: 'p',
    sku: 'LC-0A7C6482',
    name: 'tasbih',
    nameEn: 'tasbih',
    nameCkb: 'تەزبیح',
    category: 'General',
    brand: 'Lani Center',
    price: 1000,
    discountPercent: 0,
    wholesaleMoq: 1,
    dividerMoq: 1,
    priceUnit: 'IQD',
    isAvailable: true,
    inStock: true,
    stockTotal: 22220,
    images: const [],
    variants: [
      _v(id: 'ghost', sku: 'LC-0A7C6482', stock: 0),
      _v(id: 'black', sku: 'LC-E8420FD5', stock: 0, color: 'Black'),
      _v(id: 'blue', sku: 'LC-1970A0C3', stock: 22220, color: 'Royal Blue'),
    ],
  );
}

void main() {
  test('findVariant skips nameless OOS default when another SKU has stock', () {
    final p = _tasbihLike();
    expect(p.findVariant()?.id, 'blue');
    expect(p.uniqueSizes, isEmpty);
  });

  test('SKU-like titles are blank', () {
    expect(ProductVariant.looksLikeSkuId('LC-0A7C6482'), isTrue);
    expect(ProductVariant.canonicalizeSku('P-0A7C6482'), 'LC-0A7C6482');
    final v = _v(id: 'x', sku: 'P-0A7C6482');
    expect(v.titleFor('ckb'), isEmpty);
  });

  test('Amazon import tails stripped from display names', () {
    expect(
      cleanSeedDisplayName(
        'Apple iPhone 14 Pro 128GB : Cell Phones & Accessories',
      ),
      'Apple iPhone 14 Pro 128GB',
    );
    expect(
      cleanSeedDisplayName('Fire TV Stick 3rd Gen | Alexa Voice Remote : Electronics'),
      'Fire TV Stick 3rd Gen | Alexa Voice Remote',
    );
    expect(
      cleanSeedDisplayName('Galaxy Buds FE — White #4'),
      'Galaxy Buds FE',
    );
  });

  test('General category localizes', () {
    const c = CategoryModel(
      id: 'General',
      name: 'General',
      nameEn: 'General',
      nameCkb: 'General',
      nameAr: 'General',
    );
    expect(c.localizedName(AppLang.ckb), 'گشتی');
    expect(c.localizedName(AppLang.ar), 'عام');
    expect(c.localizedName(AppLang.en), 'General');
  });

  test('governorate aliases localize', () {
    expect(localizeGovernorate('Sulaymaniyah Governorate', AppLang.ckb), 'سلێمانی');
    expect(localizeGovernorate('Erbil', AppLang.ar), 'أربيل');
    expect(localizeGovernorate('هەولێر', AppLang.en), 'Erbil');
  });
}
