// File: lib/screens/wishlist_screen.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/core/utils/product_insights.dart';
import 'package:lanicenter/core/utils/responsive.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/l10n/localized_text.dart';
import 'package:lanicenter/models/product.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/services/cart_service.dart';
import 'package:lanicenter/widgets/product_card.dart';
import 'package:lanicenter/widgets/native_glass/native_glass_tab_bar.dart';
import 'package:lanicenter/widgets/shimmer_box.dart';
import 'package:lanicenter/widgets/state_views.dart';
import 'package:lanicenter/widgets/variations_quantity_sheet.dart';

typedef WishlistResult = ({List<Product> items, int failedCount});

final wishlistProductsProvider =
    AutoDisposeAsyncNotifierProvider<WishlistShelfNotifier, WishlistResult>(
      WishlistShelfNotifier.new,
    );

class WishlistShelfNotifier extends AutoDisposeAsyncNotifier<WishlistResult> {
  @override
  Future<WishlistResult> build() async {
    final auth = ref.watch(authProvider);
    final cart = ref.read(cartServiceProvider);
    final ids = ref.watch(wishlistProvider);
    if (auth.isAuthenticated) {
      final cached = await cart.peekWishlistShelf();
      final shown = cached.where((p) => ids.contains(p.id)).toList();
      if (shown.isNotEmpty) {
        unawaited(_syncShelf(cart));
        return (items: shown, failedCount: 0);
      }
      final items = await cart.fetchServerWishlist();
      return (items: items, failedCount: 0);
    }
  if (ids.isEmpty) return (items: const <Product>[], failedCount: 0);
  final catalog = ref.watch(catalogServiceProvider);
  final out = <Product>[];
  var failedCount = 0;
  for (final id in ids) {
    try {
      out.add(await catalog.fetchProduct(id));
    } catch (_) {
      failedCount++;
    }
  }
    return (items: out, failedCount: failedCount);
  }

  Future<void> _syncShelf(CartService cart) async {
    try {
      final items = await cart.fetchServerWishlist();
      state = AsyncData((items: items, failedCount: 0));
    } catch (_) {}
  }
}

class WishlistScreen extends ConsumerWidget {
  const WishlistScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(wishlistProductsProvider);
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);
    final cols = Responsive.productColumns(context);
    final pad = Responsive.pagePadding(context);
    final dockPad = NativeGlassTabBar.contentBottomPadding(context);

    ref.listen<AsyncValue<WishlistResult>>(wishlistProductsProvider, (
      prev,
      next,
    ) {
      final failedCount = next.valueOrNull?.failedCount ?? 0;
      if (failedCount > 0) {
        showLaniErrorToast(context, s.tr('wishlist_partial_error'));
      }
    });

    return LaniPage(
      nested: true,
      childPad: false,
      title: Text(s.tr('wishlist_title')),
      onBack: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/profile');
        }
      },
      child: async.when(
        loading: () => Padding(
          padding: EdgeInsetsDirectional.fromSTEB(pad, 16, pad, dockPad),
          child: GridView.count(
            crossAxisCount: cols,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: Responsive.gridAspect(context),
            children: const [
              ShimmerBox(height: 200),
              ShimmerBox(height: 200),
            ],
          ),
        ),
        error: (e, _) => AppErrorView(
          message: ApiErrors.message(e, s.valueOrNull),
          retryLabel: s.tr('retry'),
          onRetry: () => ref.invalidate(wishlistProductsProvider),
          bottomInset: dockPad,
        ),
        data: (result) {
          final items = result.items;
          if (items.isEmpty) {
            return EmptyState(
              message: s.tr('wishlist_empty'),
              icon: FLucideIcons.heart,
              lottie: LaniLottieAsset.wishlist,
              actionLabel: s.tr('browse_products'),
              onAction: () => context.go('/'),
              bottomInset: dockPad,
            );
          }
          return GridView.builder(
            padding: EdgeInsetsDirectional.fromSTEB(pad, 8, pad, dockPad),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: cols,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: Responsive.gridAspect(context),
            ),
            itemCount: items.length,
            itemBuilder: (_, i) {
              final p = items[i];
              return LaniFadeRise(
                delay: Duration(milliseconds: 35 + i * 22),
                child: ProductCard(
                product: p,
                displayName: p.localizedName(lang),
                onTap: () {
                  trackProductClick(ref, p.id);
                  context.push('/product/${p.id}');
                },
                onAddToCart: () async {
                  if (p.variants.length > 1) {
                    await showVariationsQuantitySheet(context, product: p);
                    return;
                  }
                  await ref.read(cartProvider.notifier).add(
                        p,
                        variantId: p.findVariant()?.id,
                      );
                  if (!context.mounted) return;
                  showLaniToast(
                    context,
                    title: s.tr('added_to_cart_short'),
                  );
                },
                ),
              );
            },
          );
        },
      ),
    );
  }
}
