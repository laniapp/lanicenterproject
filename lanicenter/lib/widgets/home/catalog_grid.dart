// File: lib/widgets/home/catalog_grid.dart
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/responsive.dart';
import 'package:lanicenter/core/utils/product_insights.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/l10n/localized_text.dart';
import 'package:lanicenter/models/product.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/widgets/product_card.dart';
import 'package:lanicenter/widgets/shimmer_box.dart';
import 'package:lanicenter/widgets/state_views.dart';

String _catalogErrorMessage(String fallback, Object e) {
  if (e is DioException) {
    final code = e.response?.statusCode;
    final type = e.type.name;
    if (code != null) {
      // Keep status for support; hide raw HTML bodies (e.g. CF 400 pages).
      final raw = e.response?.data?.toString() ?? '';
      final isHtml = raw.contains('<html') || raw.contains('<!DOCTYPE');
      if (isHtml) return '$fallback\nHTTP $code';
      final body = raw.length > 100 ? '${raw.substring(0, 100)}…' : raw;
      return body.isEmpty ? '$fallback\nHTTP $code' : '$fallback\nHTTP $code · $body';
    }
    if (e.type == DioExceptionType.connectionError ||
        e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout) {
      final underlying = e.error?.toString() ?? e.message ?? '';
      final short = underlying.length > 100
          ? '${underlying.substring(0, 100)}…'
          : underlying;
      return short.isEmpty ? '$fallback\n($type)' : '$fallback\n($type) $short';
    }
    final msg = e.message;
    if (msg != null && msg.isNotEmpty) {
      return '$fallback\n${msg.length > 80 ? '${msg.substring(0, 80)}…' : msg}';
    }
  }
  return fallback;
}

/// Catalog product grid + load-more for the home feed.
///
/// Avoid [SliverFillRemaining] and flutter_animate here — swapping fill
/// slivers / animating cards inside a live [CustomScrollView] (esp. Search)
/// triggers `_elements.contains(element)` framework asserts.
class CatalogGridSlivers {
  CatalogGridSlivers._();

  static List<Widget> build({
    required BuildContext context,
    required WidgetRef ref,
    required AsyncValue<CatalogFeed> catalog,
    required double pad,
    required int cols,
    required AppLang lang,
    required AsyncValue<AppStrings> s,
    required VoidCallback onClearSearch,
    required ValueChanged<Product> onAddToCart,
    bool showResultCount = true,
    double fillHeight = 280,
    /// Home already has discovery rails — skip tall empty fill (white void).
    bool omitIdleEmptyFill = false,
  }) {
    SliverToBoxAdapter fill(Widget child) =>
        SliverToBoxAdapter(child: SizedBox(height: fillHeight, child: child));

    return catalog.when(
      loading: () => [
        if (!omitIdleEmptyFill)
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            sliver: SliverToBoxAdapter(
              child: SizedBox(
                height: fillHeight.clamp(160.0, 520.0),
                child: ProductGridShimmer(columns: cols),
              ),
            ),
          )
        else
          const SliverToBoxAdapter(child: SizedBox.shrink()),
      ],
      error: (e, _) => [
        fill(
          AppErrorView(
            message: _catalogErrorMessage(s.tr('products_load_error'), e),
            retryLabel: s.tr('retry'),
            onRetry: () => ref.read(catalogFeedProvider.notifier).refresh(),
          ),
        ),
      ],
      data: (feed) {
        if (feed.items.isEmpty) {
          final searching = ref.read(filterProvider).searchActive;
          // Soft refresh / AI in-flight: don't paint empty-state over a load.
          if (feed.loadingMore) {
            if (omitIdleEmptyFill) {
              return [const SliverToBoxAdapter(child: SizedBox.shrink())];
            }
            return [
              fill(
                Padding(
                  padding: EdgeInsets.all(pad + 12),
                  child: ProductGridShimmer(columns: cols),
                ),
              ),
            ];
          }
          // Home: discovery/special already filled the feed — no idle void.
          if (omitIdleEmptyFill && !searching) {
            return [const SliverToBoxAdapter(child: SizedBox.shrink())];
          }
          return [
            fill(
              EmptyState(
                message: searching
                    ? s.tr('no_search_results')
                    : s.tr('no_products_match'),
                icon: FLucideIcons.searchX,
                lottie: searching
                    ? LaniLottieAsset.emptySearch
                    : LaniLottieAsset.emptyResults,
                actionLabel: ref.read(filterProvider).hasActiveFilters
                    ? s.tr('clear_all_filters')
                    : null,
                onAction: ref.read(filterProvider).hasActiveFilters
                    ? () {
                        ref.read(filterProvider.notifier).reset();
                        onClearSearch();
                      }
                    : null,
              ),
            ),
          ];
        }
        final total = feed.total;
        final searching = ref.read(filterProvider).searchActive;
        return [
          if (showResultCount && searching && total > 0)
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad, 0, pad, 8),
                child: Text(
                  s.tr('search_result_count', {'count': '$total'}),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
            ),
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                mainAxisSpacing: 10,
                crossAxisSpacing: 8,
                childAspectRatio: Responsive.gridAspect(context),
              ),
              delegate: SliverChildBuilderDelegate((context, i) {
                final p = feed.items[i];
                return ProductCard(
                  key: ValueKey<String>(p.id),
                  product: p,
                  displayName: p.localizedName(lang),
                  enableHero: false,
                  onTap: () {
                    trackProductClick(ref, p.id);
                    context.push('/product/${p.id}');
                  },
                  onAddToCart: () => onAddToCart(p),
                );
              }, childCount: feed.items.length),
            ),
          ),
          if (feed.hasMore || feed.loadingMore)
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad, 16, pad, 8),
                child: Center(
                  child: feed.loadingMore
                      ? const SoftBusyDot()
                      : LaniOutlineButton(
                          label: s.tr('load_more'),
                          expand: false,
                          onPress: () =>
                              ref.read(catalogFeedProvider.notifier).loadMore(),
                        ),
                ),
              ),
            ),
        ];
      },
    );
  }
}
