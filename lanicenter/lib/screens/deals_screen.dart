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
import 'package:lanicenter/widgets/home/deals_rail.dart' show dealsProvider;
import 'package:lanicenter/widgets/mockup_brand_header.dart';
import 'package:lanicenter/widgets/native_glass/native_glass_tab_bar.dart';
import 'package:lanicenter/widgets/product_card.dart';
import 'package:lanicenter/widgets/shimmer_box.dart';
import 'package:lanicenter/widgets/state_views.dart';
import 'package:lanicenter/widgets/variations_quantity_sheet.dart';

class DealsScreen extends ConsumerStatefulWidget {
  const DealsScreen({super.key});

  @override
  ConsumerState<DealsScreen> createState() => _DealsScreenState();
}

class _DealsScreenState extends ConsumerState<DealsScreen> {
  Future<void> _addToCart(Product product) async {
    try {
      final full = await ref
          .read(catalogServiceProvider)
          .fetchProduct(product.id);
      if (!mounted) return;
      if (full.variants.length > 1) {
        await showVariationsQuantitySheet(context, product: full);
        return;
      }
      await ref
          .read(cartProvider.notifier)
          .add(full, variantId: full.findVariant()?.id);
      if (!mounted) return;
      final s = ref.read(stringsProvider);
      showLaniToast(context, title: s.tr('added_to_cart_short'));
    } catch (e) {
      if (!mounted) return;
      final s = ref.read(stringsProvider);
      showLaniErrorToast(context, ApiErrors.message(e, s.valueOrNull));
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(dealsProvider);
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);
    final cols = Responsive.productColumns(context);
    final pad = Responsive.pagePadding(context);
    final cartCount = ref.watch(cartProvider).valueOrNull?.itemCount ?? 0;
    final dockPad = NativeGlassTabBar.contentBottomPadding(context);

    return Scaffold(
      backgroundColor: LaniColors.canvasOf(context),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LaniPageHeader(
              title: s.tr('nav_deals'),
              padding: EdgeInsetsDirectional.fromSTEB(pad, 8, pad, 8),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LaniBarIcon(
                    tooltip: s.tr('search'),
                    icon: FLucideIcons.search,
                    padding: const EdgeInsets.all(LaniSpace.md),
                    onTap: () => context.push('/search'),
                  ),
                  LaniBarIcon(
                    tooltip: s.tr('cart_title'),
                    padding: const EdgeInsets.all(LaniSpace.md),
                    onTap: () => context.go('/cart'),
                    child: LaniCountBadge(
                      count: cartCount,
                      child: Icon(
                        FLucideIcons.shoppingBag,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: async.when(
                loading: () => Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(pad, 4, pad, dockPad),
                  child: ProductGridShimmer(columns: cols),
                ),
                error: (e, _) => AppErrorView(
                  message: ApiErrors.message(e, s.valueOrNull),
                  retryLabel: s.tr('retry'),
                  onRetry: () => ref.invalidate(dealsProvider),
                  bottomInset: dockPad,
                ),
                data: (data) {
                  final raw = (data['products'] as List? ?? const []);
                  final items = <Product>[
                    for (final e in raw)
                      if (e is Map)
                        Product.fromJson({
                          ...Map<String, Object?>.from(e),
                          if (e['compareAtPrice'] == null &&
                              e['listPrice'] != null)
                            'compareAtPrice': e['listPrice'],
                        }),
                  ];
                  if (items.isEmpty) {
                    return EmptyState(
                      message: s.tr('deals_empty'),
                      icon: FLucideIcons.tag,
                      lottie: LaniLottieAsset.emptyBox,
                      actionLabel: s.tr('shop_now'),
                      onAction: () => context.go('/'),
                      bottomInset: dockPad,
                    );
                  }
                  return RefreshIndicator(
                    color: Theme.of(context).colorScheme.primary,
                    onRefresh: () async => ref.refresh(dealsProvider.future),
                    child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        SliverPadding(
                          padding: EdgeInsetsDirectional.fromSTEB(
                            pad,
                            4,
                            pad,
                            dockPad,
                          ),
                          sliver: SliverGrid(
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: cols,
                                  crossAxisSpacing: 12,
                                  mainAxisSpacing: 12,
                                  childAspectRatio: Responsive.gridAspect(
                                    context,
                                  ),
                                ),
                            delegate: SliverChildBuilderDelegate((_, i) {
                              final p = items[i];
                              return ProductCard(
                                product: p,
                                displayName: p.localizedName(lang),
                                onTap: () {
                                  trackProductClick(ref, p.id);
                                  context.push('/product/${p.id}');
                                },
                                onAddToCart: () => _addToCart(p),
                              );
                            }, childCount: items.length),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
