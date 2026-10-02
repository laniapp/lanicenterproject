// File: lib/widgets/search/search_discover_section.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/responsive.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/l10n/localized_text.dart';
import 'package:lanicenter/models/category.dart';
import 'package:lanicenter/models/discovery.dart';
import 'package:lanicenter/models/product.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/widgets/app_network_image.dart';
import 'package:lanicenter/widgets/home/category_tile_palette.dart';
import 'package:lanicenter/widgets/home/circular_category_grid.dart';

/// Search idle: soft opaque trend cards + popular circles (SVGator-like stagger).
class SearchDiscoverSection extends ConsumerWidget {
  const SearchDiscoverSection({
    super.key,
    required this.onQuery,
  });

  final ValueChanged<String> onQuery;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pad = Responsive.pagePadding(context);
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);
    final cats = ref.watch(categoriesProvider).valueOrNull ?? const [];
    final discovery =
        ref.watch(discoveryProvider).valueOrNull ?? DiscoveryData.empty;
    final trending = _trendingCards(
      featured: discovery.featured,
      vip: discovery.vip,
      categories: cats,
      lang: lang,
      max: 8,
    );
    final imageByCat = <String, String>{};
    for (final p in [...discovery.featured, ...discovery.vip]) {
      final id = (p.categoryId ?? '').trim();
      final img = (p.image ?? '').trim();
      if (id.isEmpty || img.isEmpty) continue;
      imageByCat.putIfAbsent(id, () => img);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (trending.isNotEmpty) ...[
          LaniPopIn(
            duration: LaniMotion.normal,
            beginScale: 0.96,
            offset: 0.03,
            child: Padding(
              padding: EdgeInsets.fromLTRB(pad, 8, pad, 10),
              child: Text(
                s.softMin('search_trending', 'گەڕانی ترێند'),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            child: LayoutBuilder(
              builder: (context, c) {
                final gap = 10.0;
                final w = (c.maxWidth - gap) / 2;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (var i = 0; i < trending.length; i++)
                      SizedBox(
                        width: w,
                        child: LaniPopIn(
                          delay: Duration(milliseconds: 40 + i * 45),
                          duration: LaniMotion.dramatic,
                          beginScale: 0.90,
                          offset: 0.05,
                          child: _TrendCard(
                            label: trending[i].label,
                            imageUrl: trending[i].imageUrl,
                            icon: trending[i].icon,
                            color: trending[i].color,
                            onTap: () {
                              final t = trending[i];
                              if (t.categoryId != null &&
                                  t.categoryId!.isNotEmpty) {
                                ref
                                    .read(filterProvider.notifier)
                                    .setCategorySelection(
                                      name: t.label,
                                      id: t.categoryId,
                                    );
                                context.push(
                                  Uri(
                                    path: '/browse',
                                    queryParameters: {
                                      'categoryId': t.categoryId!,
                                      'name': t.label,
                                    },
                                  ).toString(),
                                );
                              } else {
                                onQuery(t.label);
                              }
                            },
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
        LaniPopIn(
          delay: Duration(milliseconds: 80 + trending.length * 30),
          duration: LaniMotion.dramatic,
          beginScale: 0.94,
          offset: 0.04,
          child: PopularCategoryScroller(
            categories: cats,
            imageByCategoryId: imageByCat,
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

class _TrendItem {
  const _TrendItem({
    required this.label,
    required this.icon,
    required this.color,
    this.imageUrl,
    this.categoryId,
  });

  final String label;
  final String? imageUrl;
  final String? categoryId;
  final IconData icon;
  final Color color;
}

List<_TrendItem> _trendingCards({
  required List<Product> featured,
  required List<Product> vip,
  required List<CategoryModel> categories,
  required AppLang lang,
  required int max,
}) {
  final out = <_TrendItem>[];
  final seen = <String>{};

  void addProduct(Product p, int i) {
    final label = (p.category).trim().isNotEmpty
        ? p.category.trim()
        : p.localizedName(lang).trim();
    if (label.length < 2) return;
    if (!seen.add(label.toLowerCase())) return;
    out.add(
      _TrendItem(
        label: label,
        imageUrl: p.image,
        categoryId: p.categoryId,
        icon: LaniCategoryTilePalette.iconFor(
          index: i,
          name: p.category,
          nameEn: p.category,
          slug: p.categoryId ?? '',
          id: p.categoryId ?? '',
        ),
        color: LaniCategoryTilePalette
            .colors[out.length % LaniCategoryTilePalette.colors.length],
      ),
    );
  }

  for (var i = 0; i < featured.length && out.length < max; i++) {
    addProduct(featured[i], i);
  }
  for (var i = 0; i < vip.length && out.length < max; i++) {
    addProduct(vip[i], i + featured.length);
  }

  if (out.length < max) {
    for (final c in flattenLeafCategories(categories)) {
      if (out.length >= max) break;
      final label = c.localizedName(lang).trim();
      if (label.length < 2 || !seen.add(label.toLowerCase())) continue;
      out.add(
        _TrendItem(
          label: label,
          categoryId: c.id,
          icon: LaniCategoryTilePalette.iconFor(
            index: out.length,
            name: c.name,
            nameEn: c.nameEn,
            slug: c.slug,
            id: c.id,
          ),
          color: LaniCategoryTilePalette
              .colors[out.length % LaniCategoryTilePalette.colors.length],
        ),
      );
    }
  }

  return out;
}

/// Opaque soft card — no BackdropFilter (scroll perf + Apple HIG content rule).
class _TrendCard extends StatelessWidget {
  const _TrendCard({
    required this.label,
    required this.onTap,
    required this.icon,
    required this.color,
    this.imageUrl,
  });

  final String label;
  final String? imageUrl;
  final VoidCallback onTap;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return LaniLiquidPress(
      onTap: onTap,
      child: AnimatedContainer(
        duration: LaniMotion.fast,
        curve: LaniCurves.easeOutQuint,
        padding: const EdgeInsetsDirectional.fromSTEB(10, 10, 12, 10),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(LaniSpace.radiusLg),
          boxShadow: LaniSurfaces.elevationSoft,
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 52,
                height: 52,
                child: (imageUrl != null && imageUrl!.isNotEmpty)
                    ? AppNetworkImage(
                        url: imageUrl!,
                        fit: BoxFit.cover,
                      )
                    : ColoredBox(
                        color: color.withValues(alpha: 0.12),
                        child: Icon(icon, color: color, size: 26),
                      ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
