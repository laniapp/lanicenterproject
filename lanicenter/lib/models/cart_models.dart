// File: lib/models/cart_models.dart
import 'package:lanicenter/core/utils/pricing.dart';
import 'package:lanicenter/models/product.dart';
import 'package:lanicenter/models/product_variant.dart';

class CartLine {
  const CartLine({
    required this.id,
    required this.productId,
    required this.quantity,
    required this.product,
    required this.lineTotal,
    this.variantId,
    this.variantLabel,
    this.unitPrice,
    this.tier,
    this.sellerId,
    this.sellerName,
  });

  final String id;
  final String productId;
  final String? variantId;
  final String? variantLabel;
  final int quantity;
  final Product product;
  final double lineTotal;
  final double? unitPrice;
  final String? tier;
  final String? sellerId;
  final String? sellerName;

  String get lineKey => cartLineKey(productId, variantId);

  ProductVariant? get variant =>
      product.findVariant(id: variantId);

  Product get pricedProduct => product.pricedFor(variant);

  /// First paint URL: priced variant → variant image → SPU gallery → SPU image.
  String get thumbUrl {
    final priced = pricedProduct.image?.trim() ?? '';
    if (priced.isNotEmpty) return priced;
    final v = variant?.imageUrl?.trim() ?? '';
    if (v.isNotEmpty) return v;
    for (final u in product.images) {
      final t = u.trim();
      if (t.isNotEmpty) return t;
    }
    return product.image?.trim() ?? '';
  }

  double get effectiveUnit {
    if (unitPrice != null) return unitPrice!;
    return Pricing.resolve(pricedProduct, quantity).unitPrice;
  }

  String get effectiveTier {
    if (tier != null) return tier!;
    return Pricing.resolve(pricedProduct, quantity).tier;
  }

  factory CartLine.fromJson(Map<String, dynamic> json) {
    final productJson = json['product'];
    final product = productJson is Map<String, dynamic>
        ? Product.fromJson(productJson)
        : productJson is Map
            ? Product.fromJson(Map<String, dynamic>.from(productJson))
            : Product.fromJson(const {});
    final qty = (json['quantity'] is num)
        ? (json['quantity'] as num).toInt()
        : int.tryParse('${json['quantity']}') ?? 1;
    final variantId = json['variantId']?.toString();
    final variantLabel = json['variantLabel']?.toString();
    final variant = product.findVariant(id: variantId);
    final priced = product.pricedFor(variant);
    final unit = json['unitPrice'] == null
        ? Pricing.resolve(priced, qty).unitPrice
        : (json['unitPrice'] is num)
            ? (json['unitPrice'] as num).toDouble()
            : double.tryParse('${json['unitPrice']}') ?? priced.price;
    final tier = json['tier']?.toString() ??
        Pricing.resolve(priced, qty).tier;
    return CartLine(
      id: json['id']?.toString() ??
          cartLineKey(product.id, variantId),
      productId: json['productId']?.toString() ?? product.id,
      sellerId: json['sellerId']?.toString() ?? product.sellerId,
      sellerName: json['sellerName']?.toString(),
      variantId: (variantId != null && variantId.isNotEmpty)
          ? variantId
          : variant?.id,
      variantLabel: (variantLabel != null && variantLabel.isNotEmpty)
          ? variantLabel
          : variant?.attrsLabel(
              langCode: 'ckb',
              colorOptions: product.colorOptions,
            ),
      quantity: qty,
      product: product,
      unitPrice: unit,
      tier: tier,
      lineTotal: (json['lineTotal'] is num)
          ? (json['lineTotal'] as num).toDouble()
          : unit * qty,
    );
  }
}

String cartLineKey(String productId, String? variantId) {
  final v = (variantId ?? '').trim();
  return v.isEmpty ? productId : '$productId::$v';
}

class CartSnapshot {
  const CartSnapshot({
    required this.items,
    required this.subtotal,
    required this.currency,
    this.savings = 0,
  });

  final List<CartLine> items;
  final double subtotal;
  final String currency;
  final double savings;

  int get itemCount => items.fold(0, (s, i) => s + i.quantity);

  factory CartSnapshot.fromJson(Map<String, dynamic> json) {
    final raw = json['items'];
    final items = <CartLine>[];
    if (raw is List) {
      for (final e in raw) {
        if (e is Map<String, dynamic>) {
          items.add(CartLine.fromJson(e));
        } else if (e is Map) {
          items.add(CartLine.fromJson(Map<String, dynamic>.from(e)));
        }
      }
    }
    final subtotal = (json['subtotal'] is num)
        ? (json['subtotal'] as num).toDouble()
        : items.fold<double>(0, (s, i) => s + i.lineTotal);
    final savings = (json['savings'] is num)
        ? (json['savings'] as num).toDouble()
        : items.fold<double>(
            0,
            (s, i) => s + Pricing.savingsVsRetail(i.pricedProduct, i.quantity),
          );
    return CartSnapshot(
      items: items,
      subtotal: subtotal,
      currency: json['currency']?.toString() ?? 'IQD',
      savings: savings,
    );
  }

  static const empty =
      CartSnapshot(items: [], subtotal: 0, currency: 'IQD', savings: 0);
}

class LocalCartItem {
  const LocalCartItem({
    required this.product,
    required this.quantity,
    this.variantId,
    this.sellerName,
  });

  final Product product;
  final String? variantId;
  final int quantity;
  final String? sellerName;

  LocalCartItem copyWith({
    Product? product,
    int? quantity,
    String? variantId,
    String? sellerName,
  }) =>
      LocalCartItem(
        product: product ?? this.product,
        quantity: quantity ?? this.quantity,
        variantId: variantId ?? this.variantId,
        sellerName: sellerName ?? this.sellerName,
      );

  Map<String, dynamic> toJson() => {
        'product': product.toLocalJson(),
        'quantity': quantity,
        if (variantId != null && variantId!.isNotEmpty) 'variantId': variantId,
        if (sellerName != null && sellerName!.isNotEmpty) 'sellerName': sellerName,
      };

  factory LocalCartItem.fromJson(Map<String, dynamic> json) {
    return LocalCartItem(
      product: Product.fromJson(
        (json['product'] as Map<String, dynamic>?) ??
            (json['product'] is Map
                ? Map<String, dynamic>.from(json['product'] as Map)
                : const {}),
      ),
      quantity: (json['quantity'] is num)
          ? (json['quantity'] as num).toInt()
          : 1,
      variantId: json['variantId']?.toString(),
      sellerName: json['sellerName']?.toString(),
    );
  }
}
