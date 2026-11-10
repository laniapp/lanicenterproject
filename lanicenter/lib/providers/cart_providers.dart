// File: lib/providers/cart_providers.dart
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/core/constants/cart_limits.dart';
import 'package:lanicenter/core/utils/pricing.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/l10n/localized_text.dart';
import 'package:lanicenter/models/cart_models.dart';
import 'package:lanicenter/models/discovery.dart';
import 'package:lanicenter/models/product.dart';
import 'package:lanicenter/providers/auth_providers.dart';
import 'package:lanicenter/providers/catalog_providers.dart';
import 'package:lanicenter/providers/core_providers.dart';
import 'package:lanicenter/services/cart_service.dart';
import 'package:lanicenter/services/funnel_analytics.dart';

class CartNotifier extends StateNotifier<AsyncValue<CartSnapshot>> {
  CartNotifier(this._cart, this._ref) : super(const AsyncValue.loading()) {
    refresh();
  }

  final CartService _cart;
  final Ref _ref;
  final Map<String, Timer> _syncTimers = {};
  int _op = 0;

  bool get _authed => _ref.read(authProvider).isAuthenticated;

  String? _resolveVariantId(Product product, String? variantId) {
    final explicit = (variantId ?? '').trim();
    if (explicit.isNotEmpty) return explicit;
    return product.findVariant()?.id;
  }

  CartLine _lineFor(
    Product product,
    int qty, {
    String? id,
    String? variantId,
    String? sellerName,
  }) {
    final vid = _resolveVariantId(product, variantId);
    final variant = product.findVariant(id: vid);
    final priced = product.pricedFor(variant);
    final resolved = Pricing.resolve(priced, qty);
    final lang = _ref.read(localeProvider);
    final label = variant?.attrsLabel(
      langCode: lang.code,
      colorOptions: product.colorOptions,
    );
    final title = variant?.titleFor(lang.code);
    final displayLabel = (title != null && title.isNotEmpty)
        ? title
        : (label != null && label.isNotEmpty ? label : null);
    return CartLine(
      id: id ?? cartLineKey(product.id, vid),
      productId: product.id,
      sellerId: product.sellerId,
      sellerName: sellerName ?? _sellerNameFor(product),
      variantId: vid,
      variantLabel: displayLabel,
      quantity: qty,
      product: product,
      unitPrice: resolved.unitPrice,
      tier: resolved.tier,
      lineTotal: resolved.unitPrice * qty,
    );
  }

  String? _sellerNameFor(Product product) {
    final sid = (product.sellerId ?? '').trim();
    if (sid.isNotEmpty) {
      try {
        final d = _ref.read(discoveryProvider).valueOrNull;
        final lang = _ref.read(localeProvider);
        for (final s in d?.suppliers ?? const <SupplierCard>[]) {
          if (s.id == sid) return s.localizedName(lang);
        }
      } catch (e) {
        debugPrint('[cart] sellerName lookup failed: $e');
      }
    }
    return null;
  }

  CartSnapshot _snapshotFromLines(List<CartLine> items) {
    final sub = items.fold<double>(0, (s, i) => s + i.lineTotal);
    final savings = items.fold<double>(
      0,
      (s, i) => s + Pricing.savingsVsRetail(i.pricedProduct, i.quantity),
    );
    return CartSnapshot(
      items: items,
      subtotal: sub,
      currency: 'IQD',
      savings: savings,
    );
  }

  List<CartLine> _applyLocalQty(
    List<CartLine> current,
    Product product,
    int qty, {
    String? variantId,
  }) {
    final vid = _resolveVariantId(product, variantId);
    final key = cartLineKey(product.id, vid);
    String? existingName;
    for (final e in current) {
      if (e.lineKey == key) {
        existingName = e.sellerName;
        break;
      }
    }
    final next = [...current]..removeWhere((e) => e.lineKey == key);
    if (qty > 0) {
      next.add(
        _lineFor(product, qty, variantId: vid, sellerName: existingName),
      );
    }
    return next;
  }

  Future<void> refresh({bool? showLoading}) async {
    final token = ++_op;
    // Paint the last saved cart before the server round trip.
    if (!state.hasValue && _authed) {
      final cached = await _cart.peekMemberCart();
      if (token != _op) return;
      if (cached != null) state = AsyncValue.data(cached);
    }
    // Soft refresh when we already have cart data — avoids full-screen wipe.
    final wipe = showLoading ?? !state.hasValue;
    if (wipe) state = const AsyncValue.loading();
    try {
      if (_authed) {
        final snap = await _cart.fetchServerCart();
        if (token != _op) return;
        state = AsyncValue.data(snap);
      } else {
        final guest = await _cart.loadGuestCart();
        if (token != _op) return;
        final items = guest
            .map(
              (e) => _lineFor(
                e.product,
                e.quantity,
                variantId: e.variantId,
                sellerName: e.sellerName,
              ),
            )
            .toList();
        state = AsyncValue.data(_snapshotFromLines(items));
      }
    } catch (e, st) {
      if (token != _op) return;
      // Keep previous cart visible on refresh failure when possible.
      if (state.hasValue) return;
      state = AsyncValue.error(e, st);
    }
  }

  /// Instant UI update; persists in background (debounced for server).
  Future<void> setQuantity(
    Product product,
    int qty, {
    String? variantId,
  }) async {
    if (qty < 0) qty = 0;
    if (qty > kMaxBuyQuantity) qty = kMaxBuyQuantity;

    final vid = _resolveVariantId(product, variantId);
    // Clamp against real availability (`stock - stockReserved`) when Mode A.
    final variant = product.findVariant(id: vid);
    if (qty > 0 && !product.tracksInventory) {
      if (!product.isAvailable ||
          (variant != null && !variant.isAvailable) ||
          !product.inStock) {
        qty = 0;
      }
      // Mode B: no numeric cap beyond kMaxBuyQuantity.
    } else if (variant != null && qty > 0) {
      if (!variant.isAvailable) qty = 0;
    } else if (variant == null && qty > 0) {
      if (!product.isAvailable || !product.inStock) qty = 0;
    }
    final current = state.valueOrNull?.items ?? const <CartLine>[];
    final optimistic =
        _applyLocalQty(current, product, qty, variantId: vid);
    state = AsyncValue.data(_snapshotFromLines(optimistic));

    final syncKey = cartLineKey(product.id, vid);

    if (_authed) {
      _syncTimers[syncKey]?.cancel();
      final requested = qty;
      final seq = ++_op;
      _syncTimers[syncKey] = Timer(
        const Duration(milliseconds: 400),
        () async {
          try {
            final snap = await _cart.upsertServerCart(
              productId: product.id,
              quantity: requested,
              variantId: vid,
            );
            final latest = state.valueOrNull?.items
                .where((e) => e.lineKey == syncKey)
                .map((e) => e.quantity);
            final liveQty =
                latest == null || latest.isEmpty ? null : latest.first;
            // User changed qty again while sync was in flight.
            if (liveQty != null && liveQty != requested) return;
            if (seq > _op) return;

            if (requested <= 0) {
              final cleaned = snap.items
                  .where((e) => e.lineKey != syncKey && e.quantity > 0)
                  .toList();
              state = AsyncValue.data(_snapshotFromLines(cleaned));
              return;
            }

            final fixed = snap.items
                .where((e) => e.quantity > 0)
                .map((e) {
                  if (e.lineKey != syncKey) return e;
                  return _lineFor(
                    e.product,
                    requested,
                    id: e.id,
                    variantId: e.variantId ?? vid,
                    sellerName: e.sellerName,
                  );
                })
                .toList();
            if (fixed.every((e) => e.lineKey != syncKey)) {
              state = AsyncValue.data(_snapshotFromLines(optimistic));
              return;
            }
            state = AsyncValue.data(_snapshotFromLines(fixed));
          } catch (e, st) {
            state = AsyncValue.error(e, st);
            await refresh(showLoading: false);
          }
        },
      );
      return;
    }

    final guest = optimistic
        .map(
          (e) => LocalCartItem(
            product: e.product,
            quantity: e.quantity,
            variantId: e.variantId,
            sellerName: e.sellerName,
          ),
        )
        .toList();
    await _cart.saveGuestCart(guest);
  }

  Future<void> add(
    Product product, {
    int qty = 1,
    String? variantId,
  }) async {
    final vid = _resolveVariantId(product, variantId);
    final key = cartLineKey(product.id, vid);
    final current = state.valueOrNull;
    var existing = 0;
    for (final e in current?.items ?? const <CartLine>[]) {
      if (e.lineKey == key) {
        existing = e.quantity;
        break;
      }
    }
    await setQuantity(product, existing + qty, variantId: vid);
    unawaited(
      FunnelAnalytics.instance.addToCart(
        product.id,
        sellerId: product.sellerId,
      ),
    );
  }

  /// Replace cart lines with an exact snapshot (idempotent — never doubles).
  ///
  /// Used after unpaid checkout cancel/rechoose: server cart was cleared at
  /// order create; we put the pre-checkout lines back at their original qtys.
  Future<void> restoreExact(List<CartLine> lines) async {
    await refresh(showLoading: false);
    final current = List<CartLine>.from(
      state.valueOrNull?.items ?? const <CartLine>[],
    );
    final wanted = <String, CartLine>{};
    for (final line in lines) {
      if (line.quantity <= 0) continue;
      wanted[line.lineKey] = line;
    }
    // Drop anything that was not in the snapshot.
    for (final e in current) {
      if (!wanted.containsKey(e.lineKey)) {
        await setQuantity(e.product, 0, variantId: e.variantId);
      }
    }
    // Set exact quantities (not additive).
    for (final line in wanted.values) {
      await setQuantity(
        line.product,
        line.quantity,
        variantId: line.variantId,
      );
    }
    await refresh(showLoading: false);
  }

  /// Add/replace quantities for multiple SKUs of one product in one go.
  Future<void> addVariants(
    Product product,
    Map<String, int> qtyByVariantId,
  ) async {
    for (final entry in qtyByVariantId.entries) {
      final q = entry.value;
      if (q <= 0) continue;
      await add(product, qty: q, variantId: entry.key);
    }
  }

  @override
  void dispose() {
    for (final t in _syncTimers.values) {
      t.cancel();
    }
    super.dispose();
  }
}

final cartProvider =
    StateNotifierProvider<CartNotifier, AsyncValue<CartSnapshot>>((ref) {
  final notifier = CartNotifier(ref.watch(cartServiceProvider), ref);
  ref.listen<AuthState>(authProvider, (prev, next) {
    if (prev?.isAuthenticated != next.isAuthenticated) {
      notifier.refresh();
    }
  });
  return notifier;
});

class WishlistNotifier extends StateNotifier<Set<String>> {
  WishlistNotifier(this._cart, this._ref) : super(const {}) {
    refresh();
  }

  final CartService _cart;
  final Ref _ref;
  int _gen = 0;
  bool _open = true;

  @override
  void dispose() {
    _open = false;
    super.dispose();
  }

  Future<void> refresh() async {
    final gen = ++_gen;
    if (_ref.read(authProvider).isAuthenticated) {
      final local = await _cart.loadMemberWishlist();
      if (!_open || gen != _gen) return;
      if (local.isNotEmpty) state = local;
      try {
        final items = await _cart.fetchServerWishlist();
        if (!_open || gen != _gen) return;
        state = items.map((e) => e.id).toSet();
      } catch (e) {
        debugPrint('[wishlist] sync failed: $e');
      }
      return;
    }
    final guest = await _cart.loadGuestWishlist();
    if (!_open || gen != _gen) return;
    state = guest;
  }

  /// Heart fills immediately. The server copy catches up after.
  Future<bool> toggle(String productId) async {
    final gen = ++_gen;
    final next = {...state};
    final wished = !next.contains(productId);
    if (wished) {
      next.add(productId);
    } else {
      next.remove(productId);
    }
    state = next;
    if (_ref.read(authProvider).isAuthenticated) {
      unawaited(_cart.saveMemberWishlist(next));
      try {
        final serverWished = await _cart.toggleServerWishlist(productId);
        if (!_open || gen != _gen) return wished;
        final corrected = {...state};
        if (serverWished) {
          corrected.add(productId);
        } else {
          corrected.remove(productId);
        }
        state = corrected;
        unawaited(_cart.saveMemberWishlist(corrected));
      } catch (e) {
        debugPrint('[wishlist] toggle sync failed: $e');
      }
      return wished;
    }
    await _cart.saveGuestWishlist(next);
    return wished;
  }
}

final wishlistProvider = StateNotifierProvider<WishlistNotifier, Set<String>>((
  ref,
) {
  final n = WishlistNotifier(ref.watch(cartServiceProvider), ref);
  ref.listen<AuthState>(authProvider, (prev, next) {
    if (prev?.isAuthenticated != next.isAuthenticated) n.refresh();
  });
  return n;
});
