import 'package:flutter/foundation.dart';
import 'package:lani_pos/providers/settings_provider.dart';

double roundIqdPrice(double price) {
  return (price / 250).round() * 250;
}

class CartItem {
  final String productId;
  final String title;
  int quantity;
  final double price;
  final double purchasePrice;
  /// Optional photo path selected for this cart line (color shown in the picture).
  final String? selectedImagePath;

  CartItem({
    required this.productId,
    required this.title,
    required this.quantity,
    required this.price,
    required this.purchasePrice,
    this.selectedImagePath,
  });

  /// Cart map key so same product with different photos stay separate.
  static String keyFor(String productId, String? selectedImagePath) {
    if (selectedImagePath == null || selectedImagePath.trim().isEmpty) return productId;
    return '$productId::${selectedImagePath.trim()}';
  }

  String get cartKey => keyFor(productId, selectedImagePath);

  String get displayTitle => title;
}

class CartProvider with ChangeNotifier {
  Map<String, CartItem> _items = {};
  double _discount = 0.0;
  bool _isDiscountPercentage = false;

  Map<String, CartItem> get items => {..._items};
  int get itemCount => _items.length;
  double get subtotal => _items.values.fold(0.0, (sum, item) => sum + item.price * item.quantity);

  double get discountAmount {
    if (_isDiscountPercentage) {
      return subtotal * (_discount / 100);
    }
    return _discount;
  }

  double get totalAmount {
    final raw = subtotal - discountAmount;
    // Cart line prices are IQD. Round cash totals only when display currency is IQD.
    if (_displayCurrency == Currency.iqd) {
      return roundIqdPrice(raw);
    }
    return raw;
  }

  Currency _displayCurrency = Currency.iqd;

  /// Kept in sync from the app's SettingsProvider (do not construct a new one here).
  void syncDisplayCurrency(Currency currency) {
    if (_displayCurrency == currency) return;
    _displayCurrency = currency;
    notifyListeners();
  }

  void addItem(
    String prodId,
    double price,
    String title,
    double purchasePrice, {
    String? selectedImagePath,
  }) {
    final key = CartItem.keyFor(prodId, selectedImagePath);
    _items.update(
      key,
      (existing) => CartItem(
        productId: existing.productId,
        title: existing.title,
        quantity: existing.quantity + 1,
        price: existing.price,
        purchasePrice: existing.purchasePrice,
        selectedImagePath: existing.selectedImagePath,
      ),
      ifAbsent: () => CartItem(
        productId: prodId,
        title: title,
        price: price,
        quantity: 1,
        purchasePrice: purchasePrice,
        selectedImagePath:
            selectedImagePath?.trim().isEmpty == true ? null : selectedImagePath?.trim(),
      ),
    );
    notifyListeners();
  }

  void removeSingleItem(String cartKey) {
    if (!_items.containsKey(cartKey)) return;
    if (_items[cartKey]!.quantity > 1) {
      _items.update(
        cartKey,
        (existing) => CartItem(
          productId: existing.productId,
          title: existing.title,
          quantity: existing.quantity - 1,
          price: existing.price,
          purchasePrice: existing.purchasePrice,
          selectedImagePath: existing.selectedImagePath,
        ),
      );
    }
    notifyListeners();
  }

  void updateQuantity(String cartKey, int newQuantity) {
    if (!_items.containsKey(cartKey) || newQuantity <= 0) return;
    _items.update(
      cartKey,
      (existing) => CartItem(
        productId: existing.productId,
        title: existing.title,
        quantity: newQuantity,
        price: existing.price,
        purchasePrice: existing.purchasePrice,
        selectedImagePath: existing.selectedImagePath,
      ),
    );
    notifyListeners();
  }

  void updateItemPrices(Map<String, double> pricesByProductId) {
    var changed = false;
    final updated = <String, CartItem>{};
    _items.forEach((key, existing) {
      final price = pricesByProductId[existing.productId];
      if (price == null || existing.price == price) {
        updated[key] = existing;
        return;
      }
      updated[key] = CartItem(
        productId: existing.productId,
        title: existing.title,
        quantity: existing.quantity,
        price: price,
        purchasePrice: existing.purchasePrice,
        selectedImagePath: existing.selectedImagePath,
      );
      changed = true;
    });
    if (changed) {
      _items = updated;
      notifyListeners();
    }
  }

  void applyDiscount(double value, bool isPercentage) {
    _discount = value;
    _isDiscountPercentage = isPercentage;
    notifyListeners();
  }

  void removeItem(String cartKey) {
    _items.remove(cartKey);
    notifyListeners();
  }

  void clear() {
    _items = {};
    _discount = 0.0;
    _isDiscountPercentage = false;
    notifyListeners();
  }
}
