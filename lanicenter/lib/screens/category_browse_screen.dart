// File: lib/screens/category_browse_screen.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/responsive.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/l10n/localized_text.dart';
import 'package:lanicenter/models/category.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/widgets/ai/ask_lani_suggest.dart';
import 'package:lanicenter/widgets/filter_bottom_sheet.dart';
import 'package:lanicenter/widgets/native_glass/native_glass_tab_bar.dart';
import 'package:lanicenter/widgets/product_card.dart';
import 'package:lanicenter/widgets/shimmer_box.dart';
import 'package:lanicenter/widgets/state_views.dart';
import 'package:lanicenter/widgets/variations_quantity_sheet.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/models/product.dart';

/// Fashion-style category browse: chips, sort/filter, product grid, View Cart.
class CategoryBrowseScreen extends ConsumerStatefulWidget {
  const CategoryBrowseScreen({
    super.key,
    this.categoryId,
    this.categoryName,
  });

  final String? categoryId;
  final String? categoryName;

  @override
  ConsumerState<CategoryBrowseScreen> createState() =>
      _CategoryBrowseScreenState();
}

class _CategoryBrowseScreenState extends ConsumerState<CategoryBrowseScreen> {
  String? _activeId;
  String? _activeName;
  bool _seeded = false;

  Future<void> _addToCart(Product product) async {
    try {
      final full =
          await ref.read(catalogServiceProvider).fetchProduct(product.id);
      if (!mounted) return;
      if (full.variants.length > 1) {
        await showVariationsQuantitySheet(context, product: full);
        return;
      }
      await ref.read(cartProvider.notifier).add(
            full,
            variantId: full.findVariant()?.id,
          );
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
  void initState() {
    super.initState();
    _activeId = widget.categoryId;
    _activeName = widget.categoryName;
    WidgetsBinding.instance.addPostFrameCallback((_) => _seedFilter());
  }

  @override
  void didUpdateWidget(covariant CategoryBrowseScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final idChanged = (widget.categoryId ?? '') != (oldWidget.categoryId ?? '');
    final nameChanged =
        (widget.categoryName ?? '') != (oldWidget.categoryName ?? '');
    if (!idChanged && !nameChanged) return;
    _activeId = widget.categoryId;
    _activeName = widget.categoryName;
    // Allow re-seed when route query changes after Apply Filters.
    _seeded = false;
    WidgetsBinding.instance.addPostFrameCallback((_) => _seedFilter());
  }

  void _seedFilter() {
    if (_seeded || !mounted) return;
    _seeded = true;
    final id = (_activeId ?? '').trim();
    final name = (_activeName ?? '').trim();
    // Preserve colors / sellers / price from the filter sheet — only sync
    // the category from the route (do not wipe other facets).
    if (id.isEmpty && name.isEmpty) return;
    ref.read(filterProvider.notifier).setCategorySelection(
          name: name.isEmpty ? null : name,
          id: id.isEmpty ? null : id,
          clearAttrs: false,
        );
  }

  void _selectCategory({required String? id, required String? name}) {
    setState(() {
      _activeId = id;
      _activeName = name;
    });
    ref.read(filterProvider.notifier).setCategorySelection(
          name: name,
          id: id,
        );
  }

  CategoryModel? _findById(List<CategoryModel> roots, String id) {
    for (final c in roots) {
      if (c.id == id) return c;
      final nested = _findById(c.children, id);
      if (nested != null) return nested;
    }
    return null;
  }

  /// Chips = siblings under parent, or children of selected branch.
  ({CategoryModel? root, List<CategoryModel> chips, String? allId, String? allName})
      _chipContext(List<CategoryModel> roots, String? id) {
    if (id == null || id.isEmpty) {
      return (root: null, chips: const [], allId: null, allName: null);
    }
    final node = _findById(roots, id);
    if (node == null) {
      return (root: null, chips: const [], allId: id, allName: _activeName);
    }
    if (node.children.isNotEmpty) {
      return (
        root: node,
        chips: node.children.where((c) => !c.isCatchAll).toList(),
        allId: node.id,
        allName: node.localizedName(ref.read(localeProvider)),
      );
    }
    // Leaf: show siblings under parent.
    if (node.parentId != null && node.parentId!.isNotEmpty) {
      final parent = _findById(roots, node.parentId!);
      if (parent != null && parent.children.isNotEmpty) {
        return (
          root: parent,
          chips: parent.children.where((c) => !c.isCatchAll).toList(),
          allId: parent.id,
          allName: parent.localizedName(ref.read(localeProvider)),
        );
      }
    }
    return (root: node, chips: const [], allId: node.id, allName: _activeName);
  }

  String _sortLabel(String sort, AsyncValue<AppStrings> strings) {
    switch (sort) {
      case 'price_asc':
        return strings.tr('sort_price_asc');
      case 'price_desc':
        return strings.tr('sort_price_desc');
      case 'discount':
        return strings.tr('sort_discount');
      case 'newest':
      default:
        return strings.tr('sort_newest');
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = Responsive.pagePadding(context);
    final cols = Responsive.productColumns(context);
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);
    final filter = ref.watch(filterProvider);
    final catalog = ref.watch(catalogFeedProvider);
    final catsAsync = ref.watch(categoriesProvider);
    final cartCount = ref.watch(cartProvider).valueOrNull?.itemCount ?? 0;

    final title = (_activeName ?? widget.categoryName ?? '').trim().isNotEmpty
        ? (_activeName ?? widget.categoryName)!.trim()
        : s.tr('nav_categories');

    final roots = catsAsync.valueOrNull ?? const <CategoryModel>[];
    final chipCtx = _chipContext(roots, _activeId ?? widget.categoryId);
    final allSelected = (_activeId == null || _activeId!.isEmpty) ||
        (_activeId == chipCtx.allId &&
            (chipCtx.chips.isEmpty ||
                !chipCtx.chips.any((c) => c.id == _activeId)));

    return Scaffold(
      backgroundColor: LaniColors.canvasOf(context),
      appBar: LaniCompactBar.of(
        context,
        title: title,
        onBack: () {
          if (context.canPop()) {
            context.pop();
          } else {
            context.go('/categories');
          }
        },
        actions: [
          LaniBarIcon(
            tooltip: s.tr('search'),
            icon: FLucideIcons.search,
            onTap: () => context.push('/search'),
          ),
          LaniBarIcon(
            tooltip: s.tr('cart_title'),
            onTap: () => context.go('/cart'),
            child: LaniCountBadge(
              count: cartCount,
              child: Icon(FLucideIcons.shoppingBag, color: LaniColors.primary),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (chipCtx.chips.isNotEmpty)
            LaniFadeRise(
              child: SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: pad, vertical: 6),
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: LaniFilterChip(
                      label: s.tr('chip_all_products'),
                      selected: allSelected ||
                          _activeId == chipCtx.allId,
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        _selectCategory(
                          id: chipCtx.allId,
                          name: chipCtx.allName,
                        );
                      },
                    ),
                  ),
                  for (final c in chipCtx.chips)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: LaniFilterChip(
                        label: c.localizedName(lang),
                        selected: _activeId == c.id,
                        onSelected: (_) {
                          HapticFeedback.selectionClick();
                          _selectCategory(
                            id: c.id,
                            name: c.localizedName(lang),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
            ),
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(pad, 0, pad, 8),
            child: AskLaniSuggest(
              suggestionKey: 'ask_suggest_category',
              vars: {'name': askLaniClip(title)},
            ),
          ),
          LaniFadeRise(
            delay: const Duration(milliseconds: 35),
            child: Padding(
              padding: EdgeInsets.fromLTRB(pad, 4, pad, 8),
              child: LaniTapScale(
                onTap: () {
                  HapticFeedback.selectionClick();
                  showFilterBottomSheet(context);
                },
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: LaniSurfaces.compactM3(
                    Theme.of(context).colorScheme,
                    selected: filter.hasActiveFilters,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        FLucideIcons.listFilter,
                        size: 18,
                        color: filter.hasActiveFilters
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.onSurface,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        s.tr('filters'),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: filter.hasActiveFilters
                              ? LaniColors.primary
                              : LaniColors.text,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          '· ${_sortLabel(filter.sort, s)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: catalog.when(
              loading: () => Padding(
                padding: EdgeInsets.symmetric(horizontal: pad),
                child: ProductGridShimmer(columns: cols),
              ),
              error: (_, _) => AppErrorView(
                message: s.tr('products_load_error'),
                retryLabel: s.tr('retry'),
                onRetry: () =>
                    ref.read(catalogFeedProvider.notifier).refresh(),
              ),
              data: (feed) {
                if (feed.items.isEmpty) {
                  return EmptyState(
                    message: s.tr('no_products_match'),
                    icon: FLucideIcons.searchX,
                    lottie: LaniLottieAsset.emptyResults,
                    actionLabel: filter.hasActiveFilters
                        ? s.tr('clear_all_filters')
                        : null,
                    onAction: filter.hasActiveFilters
                        ? () {
                            final id = (widget.categoryId ?? '').trim();
                            final name = (widget.categoryName ?? '').trim();
                            ref.read(filterProvider.notifier).reset();
                            _selectCategory(
                              id: id.isEmpty ? null : id,
                              name: name.isEmpty ? null : name,
                            );
                          }
                        : null,
                  );
                }
                return NotificationListener<ScrollNotification>(
                  onNotification: (n) {
                    if (n.metrics.pixels >
                            n.metrics.maxScrollExtent - 400 &&
                        feed.hasMore &&
                        !feed.loadingMore) {
                      ref.read(catalogFeedProvider.notifier).loadMore();
                    }
                    return false;
                  },
                  child: GridView.builder(
                    padding: EdgeInsets.fromLTRB(
                      pad,
                      0,
                      pad,
                      NativeGlassTabBar.contentBottomPadding(context),
                    ),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: Responsive.gridAspect(context),
                    ),
                    itemCount: feed.items.length + (feed.loadingMore ? 2 : 0),
                    itemBuilder: (context, i) {
                      if (i >= feed.items.length) {
                        return const ShimmerBox(height: 180);
                      }
                      final p = feed.items[i];
                      return LaniFadeRise(
                        delay: Duration(milliseconds: 40 + (i % 12) * 18),
                        child: ProductCard(
                          product: p,
                          displayName: p.localizedName(lang),
                          onTap: () => context.push('/product/${p.id}'),
                          onAddToCart: () => unawaited(_addToCart(p)),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: cartCount > 0
          ? SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad, 8, pad, 8),
                child: LaniPrimaryButton(
                  icon: FLucideIcons.shoppingBag,
                  label: s.tr('view_cart_count', {'count': '$cartCount'}),
                  onPress: () {
                    HapticFeedback.selectionClick();
                    context.go('/cart');
                  },
                ),
              ),
            )
          : null,
    );
  }
}
