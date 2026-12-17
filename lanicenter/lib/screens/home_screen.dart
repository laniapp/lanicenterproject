// File: lib/screens/home_screen.dart
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/core/utils/responsive.dart';
import 'package:lanicenter/core/utils/product_insights.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/l10n/localized_text.dart';
import 'package:lanicenter/models/app_vertical.dart';
import 'package:lanicenter/models/discovery.dart';
import 'package:lanicenter/models/product.dart';
import 'package:lanicenter/models/product_filter.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/providers/connectivity_provider.dart';
import 'package:lanicenter/screens/verticals/classified_home_shell.dart';
import 'package:lanicenter/models/category.dart';
import 'package:lanicenter/widgets/ai/ask_lani_suggest.dart';
import 'package:lanicenter/widgets/home/collapse_with_scroll.dart';
import 'package:lanicenter/widgets/home/deals_rail.dart';
import 'package:lanicenter/widgets/home/featured_rail.dart';
import 'package:lanicenter/widgets/home/hero_banners.dart';
import 'package:lanicenter/widgets/home/home_browse_chips.dart';
import 'package:lanicenter/widgets/home/home_shop_tabs.dart';
import 'package:lanicenter/widgets/home/offline_panel.dart';
import 'package:lanicenter/widgets/home/photo_category_grid.dart';
import 'package:lanicenter/widgets/home/price_under_rail.dart';
import 'package:lanicenter/widgets/home/recent_order_rail.dart';
import 'package:lanicenter/widgets/home/shop_search_row.dart';
import 'package:lanicenter/widgets/home/sponsored_section.dart';
import 'package:lanicenter/widgets/home/stores_section.dart';
import 'package:lanicenter/widgets/home/suppliers_section.dart';
import 'package:lanicenter/widgets/home/vertical_switcher.dart';
import 'package:lanicenter/widgets/native_glass/native_glass_tab_bar.dart';
import 'package:lanicenter/widgets/product_card.dart';
import 'package:lanicenter/widgets/shimmer_box.dart';
import 'package:lanicenter/widgets/state_views.dart';
import 'package:lanicenter/widgets/variations_quantity_sheet.dart';
import 'package:lani_map/lani_map.dart';

Widget _homeChrome({
  required AppVertical vertical,
  required double pad,
  required ValueChanged<AppVertical> onVertical,
  required List<CategoryModel> categories,
}) {
  final column = Column(
    children: [
      CollapseWithHomeScroll(
        child: VerticalSwitcher(
          value: vertical,
          padding: pad,
          onChanged: onVertical,
        ),
      ),
      ShopSearchRow(padding: pad),
      CollapseWithHomeScroll(
        child: AskLaniSuggest(
          suggestionKey: 'ask_suggest_home',
          padding: EdgeInsetsDirectional.fromSTEB(pad, 0, pad, 8),
        ),
      ),
      CollapseWithHomeScroll(
        child: HomeBrowseChips(categories: categories),
      ),
    ],
  );
  // Soft Ocean wash → canvas (iBazar atmosphere cue). Search/chips host
  // their own panes on iOS 26+ — do not wrap in a glass pane.
  return Builder(
    builder: (context) {
      final canvas = LaniColors.canvasOf(context);
      final dark = Theme.of(context).brightness == Brightness.dark;
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.alphaBlend(
                LaniColors.primary.withValues(alpha: 0.10),
                canvas,
              ),
              canvas,
            ],
          ),
          border: Border(
            bottom: BorderSide(
              color: const Color(0xFFFFFFFF).withValues(alpha: dark ? 0.14 : 0.92),
              width: 1,
            ),
          ),
          boxShadow: LaniSurfaces.elevationSoft,
        ),
        child: column,
      );
    },
  );
}

bool _unreachable(AsyncValue<dynamic> value) {
  final err = value.error;
  return err != null && ApiErrors.isUnreachable(err);
}

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _scroll = ScrollController();
  bool _showScrollTop = false;
  Timer? _shopRecover;
  int _shopRecoverTries = 0;

  @override
  void initState() {
    super.initState();
    // Home never hosts search results — keep feed clean if a prior session left filters.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final f = ref.read(filterProvider);
      if (f.searchActive) {
        ref.read(filterProvider.notifier).setQuery('');
      }
      _publishScrollTop(false);
      _collapsePx = 0;
      ref.read(homeChromeCollapseProvider.notifier).state = 0;
    });
    _scroll.addListener(_onScroll);
  }

  int _collapsePx = 0;

  /// Scroll-linked. A curve here has zero slope at the top, so the header
  /// stalls and then catches the finger. One update per pixel stays smooth
  /// without rebuilding the glass row on every sub-pixel.
  void _publishCollapse() {
    if (!_scroll.hasClients || !mounted) return;
    final raw = _scroll.offset;
    final px = raw <= 0 ? 0 : raw.round().clamp(0, 200);
    if (px == _collapsePx) return;
    _collapsePx = px;
    ref.read(homeChromeCollapseProvider.notifier).state = px / 200;
  }

  void _publishScrollTop(bool visible) {
    ref.read(scrollToTopChromeProvider.notifier).state = ScrollToTopChrome(
      visible: visible,
      onPressed: _scrollToTop,
    );
  }

  void _onScroll() {
    _publishCollapse();
    final show = _scroll.hasClients && _scroll.offset > 480;
    if (show == _showScrollTop || !mounted) return;
    // Do not setState — only chrome provider needs the flag; rebuilding
    // the whole home tree on every 480px cross caused scroll jank.
    _showScrollTop = show;
    _publishScrollTop(show);
  }

  /// The phone can look online while the shop API was down. Retry a few
  /// times so the home leaves the no-connection panel on its own.
  void _scheduleShopRecover() {
    if (_shopRecover != null || _shopRecoverTries >= 5) return;
    _shopRecoverTries++;
    _shopRecover = Timer(const Duration(milliseconds: 700), () {
      _shopRecover = null;
      if (!mounted) return;
      unawaited(_fixWholeHome());
    });
  }

  void _noteShopReached() {
    _shopRecoverTries = 0;
    _shopRecover?.cancel();
    _shopRecover = null;
  }

  void _scrollToTop() {
    HapticFeedback.selectionClick();
    if (!_scroll.hasClients) return;
    _scroll.animateTo(
      0,
      duration: LaniMotion.slow,
      curve: LaniCurves.easeOutQuint,
    );
  }

  Future<void> _fixWholeHome() async {
    HapticFeedback.selectionClick();
    ref.invalidate(chromeProvider);
    ref.invalidate(discoveryProvider);
    ref.invalidate(categoriesProvider);
    ref.invalidate(dealsProvider);
    ref.invalidate(monetizationProvider);
    await ref.read(catalogFeedProvider.notifier).refresh();
    await ref.read(cartProvider.notifier).refresh();
  }

  @override
  void deactivate() {
    // Never mutate providers synchronously during deactivate/build.
    final container = ProviderScope.containerOf(context, listen: false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      container.read(scrollToTopChromeProvider.notifier).state = null;
      container.read(homeChromeCollapseProvider.notifier).state = 0;
    });
    super.deactivate();
  }

  @override
  void dispose() {
    _shopRecover?.cancel();
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _addToCart(Product product) async {
    final s = ref.read(stringsProvider);
    if (!product.isAvailable || !product.inStock) {
      if (!mounted) return;
      showLaniErrorToast(context, s.tr('err_out_of_stock'));
      return;
    }
    if (product.variants.length > 1) {
      await showVariationsQuantitySheet(context, product: product);
      return;
    }
    final lang = ref.read(localeProvider);
    try {
      await ref
          .read(cartProvider.notifier)
          .add(product, variantId: product.findVariant()?.id);
      if (!mounted) return;
      HapticFeedback.lightImpact();
      showLaniToast(
        context,
        title: s.tr('added_to_cart', {'name': product.localizedName(lang)}),
        description: s.tr('open_cart'),
      );
    } catch (e) {
      if (!mounted) return;
      showLaniErrorToast(context, ApiErrors.message(e, s.valueOrNull));
    }
  }

  Future<void> _openStore(StoreBranch store) async {
    final point = store.geoPoint;
    final query = [
      store.name,
      if (store.address.trim().isNotEmpty) store.address.trim(),
    ].join(' ');
    final opened = await MapsLauncher.open(
      latitude: point?.latitude,
      longitude: point?.longitude,
      label: store.name,
      query: query,
    );
    if (opened) return;
    // Soft-fail: store row remains informational.
  }

  void _openStoresMap(List<StoreBranch> stores) {
    final markers = <LaniMapMarker>[];
    for (final store in stores) {
      final point = store.geoPoint;
      if (point == null) continue;
      markers.add(
        LaniMapMarker(
          point: point.copyWith(label: store.name),
          id: store.id,
          onTap: () => _openStore(store),
        ),
      );
    }
    if (markers.isEmpty) {
      // Fall back to first store text search.
      if (stores.isNotEmpty) _openStore(stores.first);
      return;
    }
    final s = ref.read(stringsProvider);
    showLaniSheet<void>(
      context: context,
      title: s.tr('stores_on_map'),
      mainAxisMaxRatio: 0.72,
      builder: (ctx) {
        return SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.62,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: LaniMapView(
              markers: markers,
              fitBounds: true,
              markerColor: LaniColors.primary,
            ),
          ),
        );
      },
    );
  }

  List<Product> _featuredProducts(DiscoveryData d) {
    final out = <Product>[];
    final seen = <String>{};
    for (final p in [...d.featured, ...d.vip]) {
      if (seen.add(p.id)) out.add(p);
    }
    out.sort((a, b) => b.discountPercent.compareTo(a.discountPercent));
    return out.take(16).toList();
  }

  /// Prefer live catalog; if empty/loading, fill with discovery so the dock
  /// never sits under a blank band after تایبەت.
  AsyncValue<CatalogFeed> _homeCatalogOrFallback(
    AsyncValue<CatalogFeed> catalog,
    AsyncValue<DiscoveryData> discovery,
  ) {
    final feed = catalog.valueOrNull;
    if (feed != null && feed.items.isNotEmpty) return catalog;

    final d = discovery.valueOrNull;
    if (d == null) return catalog;

    final seen = <String>{};
    final out = <Product>[];
    for (final p in [
      ...d.featured,
      ...d.vip,
      ..._sponsoredProducts(d, const []),
    ]) {
      if (seen.add(p.id)) out.add(p);
      if (out.length >= 12) break;
    }
    if (out.isEmpty) return catalog;

    return AsyncData(
      CatalogFeed(items: out, page: 1, totalPages: 1, total: out.length),
    );
  }

  String _marketSectionTitle(AsyncValue<AppStrings> s, HomeMarketTab tab) {
    switch (tab) {
      case HomeMarketTab.items:
        return s.tr('home_tab_items');
      case HomeMarketTab.giftCards:
        return s.tr('home_tab_gift_cards');
      case HomeMarketTab.digitalCards:
        return s.tr('home_tab_digital_cards');
      case HomeMarketTab.games:
        return s.tr('home_tab_games');
    }
  }

  List<Product> _sponsoredProducts(
    DiscoveryData d,
    List<Product> catalogItems,
  ) {
    final out = <Product>[];
    final seen = <String>{};
    void addAll(Iterable<Product> list) {
      for (final p in list) {
        if (!p.sponsored && p.discountPercent <= 0) continue;
        if (seen.add(p.id)) out.add(p);
      }
    }

    // Prefer explicitly sponsored, then deals from discovery/featured.
    for (final p in [...catalogItems, ...d.featured, ...d.vip]) {
      if (p.sponsored && seen.add(p.id)) out.add(p);
    }
    if (out.length < 8) addAll([...d.featured, ...d.vip, ...catalogItems]);
    out.sort((a, b) {
      final as = a.sponsored ? 1 : 0;
      final bs = b.sponsored ? 1 : 0;
      if (bs != as) return bs - as;
      return b.discountPercent.compareTo(a.discountPercent);
    });
    return out.take(14).toList();
  }

  @override
  Widget build(BuildContext context) {
    final vertical = ref.watch(appVerticalProvider);
    if (!vertical.isShop) {
      return _VerticalSwap(
        swapKey: vertical,
        child: Scaffold(
        backgroundColor: LaniColors.canvasOf(context),
        body: SafeArea(
          top: false,
          bottom: false,
          child: ClassifiedHomeShell(vertical: vertical),
        ),
      ),
      );
    }

    final pad = Responsive.pagePadding(context);
    final cols = Responsive.productColumns(context);
    final discovery = ref.watch(discoveryProvider);
    final catalog = ref.watch(catalogFeedProvider);
    final chrome = ref.watch(chromeProvider);
    final online = ref.watch(connectivityOnlineProvider).valueOrNull ?? true;
    final filter = ref.watch(filterProvider);
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);
    final cats = ref.watch(categoriesProvider).valueOrNull ?? const [];
    final homeFeed = _homeCatalogOrFallback(catalog, discovery);
    final homeRaw = homeFeed.valueOrNull?.items ?? const <Product>[];
    final pictured = homeRaw.where((p) {
      final img = (p.image ?? '').trim();
      if (img.isNotEmpty) return true;
      return p.images.any((e) => e.trim().isNotEmpty);
    }).toList(growable: false);
    final homeItems = pictured.isNotEmpty ? pictured : homeRaw;
    final marketTitle = _marketSectionTitle(
      s,
      HomeMarketTabX.fromKind(filter.marketKind),
    );

    // Auto-refresh when connectivity returns.
    ref.listen(connectivityOnlineProvider, (prev, next) {
      final wasOffline = prev?.valueOrNull == false;
      final nowOnline = next.valueOrNull == true;
      if (wasOffline && nowOnline) {
        unawaited(_fixWholeHome());
        showLaniToast(context, title: s.tr('retry'));
      }
    });

    // The shop cannot be reached. One panel under the search bar.
    // Do not leave category tiles and a stray product under a retry card.
    if (!online || _unreachable(chrome)) {
      if (online) _scheduleShopRecover();
      return _VerticalSwap(
        swapKey: vertical,
        child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: LaniColors.canvasOf(context),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _homeChrome(
              vertical: vertical,
              pad: pad,
              categories: cats,
              onVertical: (v) =>
                  ref.read(appVerticalProvider.notifier).setVertical(v),
            ),
            Expanded(
              child: Center(
                child: LaniPopIn(
                  duration: LaniMotion.fast,
                  beginScale: 0.96,
                  offset: 0.04,
                  child: HomeOfflinePanel(
                    title: s.tr('offline_title'),
                    body: s.tr('offline_body'),
                    retryLabel: s.tr('retry'),
                    onRetry: () => unawaited(_fixWholeHome()),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      );
    }

    _noteShopReached();

    // Full-page unload: chrome and the catalog both failed and the feed is empty.
    final pageBroken = homeItems.isEmpty &&
        chrome.hasError &&
        (catalog.hasError || discovery.hasError);
    if (pageBroken) {
      return _VerticalSwap(
        swapKey: vertical,
        child: Scaffold(
        backgroundColor: LaniColors.canvasOf(context),
        body: SafeArea(
          child: AppErrorView(
            message: s.softMin(
              'home_page_load_failed',
              s.tr('err_generic'),
            ),
            retryLabel: s.tr('retry'),
            onRetry: () => unawaited(_fixWholeHome()),
          ),
        ),
      ),
      );
    }

    // Chrome stays OUTSIDE the scroll view. Putting NativeGlass UiKitViews /
    // Fresnel chips inside a bouncing sliver re-layers them after scroll-down
    // then scroll-up (market tabs paint over search).
    return _VerticalSwap(
      swapKey: vertical,
      child: Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: LaniColors.canvasOf(context),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _homeChrome(
            vertical: vertical,
            pad: pad,
            categories: cats,
            onVertical: (v) =>
                ref.read(appVerticalProvider.notifier).setVertical(v),
          ),
          Expanded(
            child: RefreshIndicator(
              color: Theme.of(context).colorScheme.primary,
              onRefresh: () async {
                ref.invalidate(discoveryProvider);
                ref.invalidate(categoriesProvider);
                ref.invalidate(dealsProvider);
                await ref.read(catalogFeedProvider.notifier).refresh();
                await ref.read(cartProvider.notifier).refresh();
              },
              child: CustomScrollView(
                controller: _scroll,
                physics: (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS)
                    ? const BouncingScrollPhysics(
                        parent: AlwaysScrollableScrollPhysics(),
                      )
                    : const AlwaysScrollableScrollPhysics(
                        parent: LaniScrollPhysics(),
                      ),
                slivers: [
            SliverToBoxAdapter(
              child: LaniFadeRise(
                delay: const Duration(milliseconds: 35),
                duration: LaniMotion.fast,
                child: HeroBanners(),
              ),
            ),

            SliverToBoxAdapter(
              child: LaniFadeRise(
                delay: const Duration(milliseconds: 50),
                duration: LaniMotion.fast,
                child: PhotoCategoryGrid(categories: cats),
              ),
            ),

            SliverToBoxAdapter(
              child: LaniFadeRise(
                delay: const Duration(milliseconds: 80),
                duration: LaniMotion.fast,
                child: PriceUnderRail(
                  onProduct: (p) {
                    trackProductClick(ref, p.id);
                    context.push('/product/${p.id}');
                  },
                  onAddToCart: _addToCart,
                ),
              ),
            ),

            const SliverToBoxAdapter(child: DealsRail()),

            SliverToBoxAdapter(
              child: LaniFadeRise(
                delay: const Duration(milliseconds: 70),
                duration: LaniMotion.fast,
                child: RecentOrderRail(),
              ),
            ),

            // Active filter chips + deals shortcut
            SliverToBoxAdapter(
              child: _ActiveFilterChips(
                padding: pad,
                filter: filter,
                strings: s,
                onDiscounts: () {
                  HapticFeedback.selectionClick();
                  ref
                      .read(filterProvider.notifier)
                      .setDiscounts(!filter.discountsOnly);
                },
                onClearQuery: () =>
                    ref.read(filterProvider.notifier).setQuery(''),
                onClearCategory: () => ref
                    .read(filterProvider.notifier)
                    .setCategorySelection(name: null, id: null),
                onClearBrand: () =>
                    ref.read(filterProvider.notifier).setBrand(null),
                onClearSeller: () =>
                    ref.read(filterProvider.notifier).setSellerId(null),
                onClearMaterial: () =>
                    ref.read(filterProvider.notifier).setMaterial(null),
                onClearPrice: () =>
                    ref.read(filterProvider.notifier).setPriceRange(null, null),
                onClearVip: () =>
                    ref.read(filterProvider.notifier).setVip(false),
                onClearColors: () => ref
                    .read(filterProvider.notifier)
                    .apply(filter.copyWith(colors: {})),
                onClearAll: () {
                  HapticFeedback.selectionClick();
                  ref.read(filterProvider.notifier).reset();
                },
              ),
            ),

            // Featured / Deals rail
            SliverToBoxAdapter(
              child: discovery.when(
                loading: () => Padding(
                  padding: EdgeInsets.fromLTRB(pad, 8, pad, 0),
                  child: const ShimmerBox(
                    height: 168,
                    radius: LaniSpace.radiusMd,
                  ),
                ),
                error: (_, _) => const SizedBox.shrink(),
                data: (d) {
                  final featured = _featuredProducts(d);
                  if (featured.isEmpty) return const SizedBox.shrink();
                  return LaniFadeRise(
                    delay: const Duration(milliseconds: 80),
                    child: FeaturedRail(
                      products: featured,
                      padding: pad,
                      title: s.softMin(
                        'section_featured',
                        s.tr('section_best_sellers'),
                      ),
                      subtitle: s.softMin('section_featured_hint', ''),
                      badgeLabel: s.softMin('badge_featured', 'Featured'),
                      lang: lang,
                      viewAllLabel: s.tr('see_all'),
                      onViewAll: () {
                        HapticFeedback.selectionClick();
                        if (filter.hasActiveFilters) {
                          ref.read(filterProvider.notifier).reset();
                        }
                        context.push('/browse');
                      },
                      onProduct: (p) {
                        trackProductClick(ref, p.id);
                        context.push('/product/${p.id}');
                      },
                      onAddToCart: _addToCart,
                    ),
                  );
                },
              ),
            ),

            // Sponsored: main card + feed (not a tab)
            discovery.maybeWhen(
              data: (d) {
                final feedItems =
                    catalog.valueOrNull?.items ?? const <Product>[];
                final sponsored = _sponsoredProducts(d, feedItems);
                if (sponsored.isEmpty) {
                  return const SliverToBoxAdapter(child: SizedBox.shrink());
                }
                return SliverToBoxAdapter(
                  child: LaniFadeRise(
                    delay: const Duration(milliseconds: 90),
                    child: SponsoredSection(
                      products: sponsored,
                      padding: pad,
                      title: s.tr('section_sponsored'),
                      badgeLabel: s.tr('badge_sponsored'),
                      lang: lang,
                      viewAllLabel: s.tr('see_all'),
                      onViewAll: () {
                        HapticFeedback.selectionClick();
                        ref.read(filterProvider.notifier).setSponsored(true);
                      },
                      onProduct: (p) {
                        trackProductClick(ref, p.id);
                        context.push('/product/${p.id}');
                      },
                      onAddToCart: _addToCart,
                    ),
                  ),
                );
              },
              orElse: () => const SliverToBoxAdapter(child: SizedBox.shrink()),
            ),

            // Product grid under تایبەت — fills the band above the dock.
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad, 8, pad, 8),
                child: Text(
                  homeItems.isEmpty
                      ? marketTitle
                      : '$marketTitle · ${homeItems.length}',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                    fontSize: 15,
                  ),
                ),
              ),
            ),
            if (homeItems.isEmpty &&
                catalog.isLoading &&
                catalog.valueOrNull == null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(pad, 0, pad, 16),
                  child: SizedBox(
                    height: 220,
                    child: ProductGridShimmer(columns: cols),
                  ),
                ),
              )
            else if (homeItems.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(pad, 4, pad, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.tr('home_items_empty'),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 14,
                          height: 1.4,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      LaniSpringTap(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          context.go('/categories');
                        },
                        child: Text(
                          s.tr('shop_now'),
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(pad, 0, pad, 16),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 8,
                    childAspectRatio: Responsive.gridAspect(context),
                  ),
                  delegate: SliverChildBuilderDelegate((context, i) {
                    final p = homeItems[i];
                    final card = ProductCard(
                      key: ValueKey<String>('home-${p.id}'),
                      product: p,
                      displayName: p.localizedName(lang),
                      enableHero: false,
                      enableEnterAnim: false,
                      onTap: () {
                        trackProductClick(ref, p.id);
                        context.push('/product/${p.id}');
                      },
                      onAddToCart: () => _addToCart(p),
                    );
                    if (i >= 4) return card;
                    return LaniFadeRise(
                      delay: Duration(milliseconds: 40 * i),
                      duration: LaniMotion.fast,
                      offset: 0.02,
                      child: card,
                    );
                  }, childCount: homeItems.length.clamp(0, 12)),
                ),
              ),

            discovery.maybeWhen(
              data: (d) {
                if (d.stores.isEmpty) {
                  return const SliverToBoxAdapter(child: SizedBox.shrink());
                }
                return SliverToBoxAdapter(
                  child: LaniFadeRise(
                    delay: const Duration(milliseconds: 100),
                    duration: LaniMotion.fast,
                    child: StoresSection(
                      stores: d.stores,
                      padding: pad,
                      title: s.tr('section_visit_us'),
                      mapLabel: s.tr('stores_on_map'),
                      lang: lang,
                      onTap: _openStore,
                      onOpenMap: () => _openStoresMap(d.stores),
                    ),
                  ),
                );
              },
              orElse: () => const SliverToBoxAdapter(child: SizedBox.shrink()),
            ),

            SliverToBoxAdapter(
              child: discovery.when(
                loading: () => Padding(
                  padding: EdgeInsets.fromLTRB(pad, 12, pad, 0),
                  child: const ShimmerBox(
                    height: 176,
                    radius: LaniSpace.radiusMd,
                  ),
                ),
                error: (_, _) => const SizedBox.shrink(),
                data: (d) {
                  if (d.suppliers.isEmpty) return const SizedBox.shrink();
                  return LaniFadeRise(
                    delay: const Duration(milliseconds: 110),
                    duration: LaniMotion.fast,
                    child: SuppliersSection(
                      suppliers: d.suppliers.take(8).toList(),
                      padding: pad,
                      title: s.tr('suppliers'),
                      selectedBrand: filter.sellerId,
                      allLabel: s.tr('all_sellers'),
                      lang: lang,
                      countLabel: (n) => s.tr('items_count', {'count': '$n'}),
                      onClear: () =>
                          ref.read(filterProvider.notifier).setSellerId(null),
                      onOpenSupplier: (sup) {
                        HapticFeedback.selectionClick();
                        if (sup.id.isEmpty) return;
                        context.push('/supplier/${sup.id}');
                      },
                    ),
                  );
                },
              ),
            ),

            // Shell Column owns the dock — only a breath of end padding.
            SliverToBoxAdapter(
              child: SizedBox(
                height: 8 + NativeGlassTabBar.contentBottomPadding(context),
              ),
            ),
                ],
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

/// Crossfades the shop and the other verticals. Same key skips the fade.
class _VerticalSwap extends StatelessWidget {
  const _VerticalSwap({required this.swapKey, required this.child});

  final Object swapKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduced = LaniMotion.reduced(context);
    final duration = reduced
        ? Duration.zero
        : const Duration(milliseconds: 240);
    final reverse = reduced
        ? Duration.zero
        : const Duration(milliseconds: 200);
    return SizedBox.expand(
      child: AnimatedSwitcher(
        duration: duration,
        reverseDuration: reverse,
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        layoutBuilder: (current, previous) => Stack(
          fit: StackFit.expand,
          children: [...previous, ?current],
        ),
        transitionBuilder: (child, animation) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return _GlassSafeFade(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.03),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
        child: KeyedSubtree(key: ValueKey<Object>(swapKey), child: child),
      ),
    );
  }
}

/// Fades only while the vertical switch is moving. A settled [FadeTransition]
/// keeps an opacity layer, and that layer snapshots `lani/native_glass` into
/// a flat fill.
class _GlassSafeFade extends StatelessWidget {
  const _GlassSafeFade({required this.opacity, required this.child});

  final Animation<double> opacity;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: opacity,
      builder: (context, child) {
        final settled = child;
        if (settled == null) return const SizedBox.shrink();
        final t = opacity.value;
        if (opacity.status == AnimationStatus.completed || t >= 0.999) {
          return settled;
        }
        return Opacity(opacity: t.clamp(0, 1), child: settled);
      },
      child: child,
    );
  }
}

class _ActiveFilterChips extends StatelessWidget {
  const _ActiveFilterChips({
    required this.padding,
    required this.filter,
    required this.strings,
    required this.onDiscounts,
    required this.onClearQuery,
    required this.onClearCategory,
    required this.onClearBrand,
    required this.onClearSeller,
    required this.onClearMaterial,
    required this.onClearPrice,
    required this.onClearVip,
    required this.onClearColors,
    required this.onClearAll,
  });

  final double padding;
  final ProductFilter filter;
  final AsyncValue<AppStrings> strings;
  final VoidCallback onDiscounts;
  final VoidCallback onClearQuery;
  final VoidCallback onClearCategory;
  final VoidCallback onClearBrand;
  final VoidCallback onClearSeller;
  final VoidCallback onClearMaterial;
  final VoidCallback onClearPrice;
  final VoidCallback onClearVip;
  final VoidCallback onClearColors;
  final VoidCallback onClearAll;

  @override
  Widget build(BuildContext context) {
    final chips = <Widget>[];
    if (filter.discountsOnly) {
      chips.add(
        LaniFilterChip(
          label: strings.tr('chip_top_discounts'),
          selected: true,
          onSelected: (_) => onDiscounts(),
        ),
      );
    }

    if (filter.query.trim().isNotEmpty) {
      chips.add(
        LaniFilterChip(
          label: '“${filter.query.trim()}”',
          selected: true,
          onSelected: (_) => onClearQuery(),
        ),
      );
    }
    if (filter.category != null && filter.category!.isNotEmpty) {
      final cat = filter.category!.trim();
      final catLabel = cat.toLowerCase() == 'general'
          ? strings.tr('settings_section_general')
          : cat;
      chips.add(
        LaniFilterChip(
          label: catLabel,
          selected: true,
          onSelected: (_) => onClearCategory(),
        ),
      );
    }
    if (filter.brand != null && filter.brand!.isNotEmpty) {
      chips.add(
        LaniFilterChip(
          label: filter.brand!,
          selected: true,
          onSelected: (_) => onClearBrand(),
        ),
      );
    }
    if (filter.sellerId != null && filter.sellerId!.isNotEmpty) {
      chips.add(
        LaniFilterChip(
          label: strings.tr('supplier_title'),
          selected: true,
          onSelected: (_) => onClearSeller(),
        ),
      );
    }
    if (filter.material != null && filter.material!.isNotEmpty) {
      chips.add(
        LaniFilterChip(
          label: filter.material!,
          selected: true,
          onSelected: (_) => onClearMaterial(),
        ),
      );
    }
    if (filter.minPrice != null || filter.maxPrice != null) {
      final min = filter.minPrice?.round().toString() ?? '0';
      final max = filter.maxPrice?.round().toString() ?? '∞';
      chips.add(
        LaniFilterChip(
          label: '$min – $max',
          selected: true,
          onSelected: (_) => onClearPrice(),
        ),
      );
    }
    if (filter.vipOnly) {
      chips.add(
        LaniFilterChip(
          label: strings.tr('section_vip'),
          selected: true,
          onSelected: (_) => onClearVip(),
        ),
      );
    }
    if (filter.colors.isNotEmpty) {
      chips.add(
        LaniFilterChip(
          label: filter.colors.join(', '),
          selected: true,
          onSelected: (_) => onClearColors(),
        ),
      );
    }
    if (filter.hasActiveFilters) {
      chips.add(
        LaniFilterChip(
          label: strings.tr('clear_all_filters'),
          selected: false,
          onSelected: (_) => onClearAll(),
        ),
      );
    }

    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: AlignmentDirectional.topStart,
      child: chips.isEmpty
          ? const SizedBox(width: double.infinity, height: 0)
          : SizedBox(
      height: 52,
      child: ListView.separated(
        padding: EdgeInsetsDirectional.symmetric(horizontal: padding, vertical: 6),
        scrollDirection: Axis.horizontal,
        itemCount: chips.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) => chips[i],
      ),
    ),
    );
  }
}
