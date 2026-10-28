// File: lib/widgets/home/circular_category_grid.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/responsive.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/l10n/localized_text.dart';
import 'package:lanicenter/models/category.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/widgets/home/category_tile_palette.dart';
import 'package:lanicenter/widgets/app_network_image.dart';

/// iBazzar-style circular category grid (single home category surface).
class CircularCategoryGrid extends ConsumerWidget {
  const CircularCategoryGrid({
    super.key,
    required this.categories,
    this.maxItems = 10,
    this.showHeader = true,
    this.compact = false,
  });

  final List<CategoryModel> categories;
  final int maxItems;
  final bool showHeader;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pad = Responsive.pagePadding(context);
    final lang = ref.watch(localeProvider);
    final s = ref.watch(stringsProvider);
    final cats = flattenLeafCategories(categories).take(maxItems).toList();
    if (cats.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: EdgeInsets.fromLTRB(pad, compact ? 2 : 4, pad, compact ? 6 : 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showHeader)
            Row(
              children: [
                Expanded(
                  child: Text(
                    s.softMin(
                      'section_popular_categories',
                      s.tr('section_top_categories'),
                    ),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
                LaniSpringTap(
                  onTap: () {
                    context.go('/categories');
                  },
                  child: Text(
                    s.softMin('see_all', s.tr('see_all')),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
            ),
          if (showHeader) SizedBox(height: compact ? 8 : 12),
          LayoutBuilder(
            builder: (context, constraints) {
              const cols = 5;
              final gap = compact ? 4.0 : 8.0;
              final cellW = (constraints.maxWidth - (cols - 1) * gap) / cols;
              return Wrap(
                spacing: gap,
                runSpacing: compact ? 8 : 12,
                children: [
                  for (var i = 0; i < cats.length; i++)
                    SizedBox(
                      width: cellW,
                      child: _CircleCat(
                        label: cats[i].localizedName(lang),
                        color: LaniCategoryTilePalette.colors[
                            i % LaniCategoryTilePalette.colors.length],
                        icon: LaniCategoryTilePalette.iconFor(
                          index: i,
                          name: cats[i].name,
                          nameEn: cats[i].nameEn,
                          slug: cats[i].slug,
                          id: cats[i].id,
                        ),
                        compact: compact,
                        onTap: () {
                          final c = cats[i];
                          final name = c.localizedName(lang);
                          ref.read(filterProvider.notifier).setCategorySelection(
                                name: name,
                                id: c.id,
                              );
                          context.push(
                            Uri(
                              path: '/browse',
                              queryParameters: {
                                'categoryId': c.id,
                                'name': name,
                              },
                            ).toString(),
                          );
                        },
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Horizontal popular categories (search idle / iBazzar bottom row).
class PopularCategoryScroller extends ConsumerWidget {
  const PopularCategoryScroller({
    super.key,
    required this.categories,
    this.maxItems = 12,
    this.imageByCategoryId = const {},
  });

  final List<CategoryModel> categories;
  final int maxItems;
  final Map<String, String> imageByCategoryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pad = Responsive.pagePadding(context);
    final lang = ref.watch(localeProvider);
    final s = ref.watch(stringsProvider);
    final cats = flattenLeafCategories(categories).take(maxItems).toList();
    if (cats.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(pad, 8, pad, 10),
          child: Text(
            s.softMin('section_popular_products', 'بەرهەمە بەناوبانگەکان'),
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 14,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
        SizedBox(
          height: 108,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: pad),
            itemCount: cats.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) {
              final c = cats[i];
              final label = c.localizedName(lang);
              final img = imageByCategoryId[c.id];
              final color = LaniCategoryTilePalette.colors[
                  i % LaniCategoryTilePalette.colors.length];
              final icon = LaniCategoryTilePalette.iconFor(
                index: i,
                name: c.name,
                nameEn: c.nameEn,
                slug: c.slug,
                id: c.id,
              );
              return SizedBox(
                width: 76,
                child: LaniLiquidPress(
                  onTap: () {
                    ref.read(filterProvider.notifier).setCategorySelection(
                          name: label,
                          id: c.id,
                        );
                    context.push(
                      Uri(
                        path: '/browse',
                        queryParameters: {
                          'categoryId': c.id,
                          'name': label,
                        },
                      ).toString(),
                    );
                  },
                  child: Column(
                    children: [
                      SizedBox(
                        width: 64,
                        height: 64,
                        child: LaniAppleGlass.paneAllowed(context)
                            ? LaniAppleGlassPane(
                                circle: true,
                                interactive: true,
                                tint: color,
                                child: ClipOval(
                                  child: (img != null && img.isNotEmpty)
                                      ? AppNetworkImage(
                                          url: img,
                                          fit: BoxFit.cover,
                                        )
                                      : Center(
                                          child: Icon(
                                            icon,
                                            color: color,
                                            size: 28,
                                          ),
                                        ),
                                ),
                              )
                            : DecoratedBox(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: color.withValues(alpha: 0.1),
                                  boxShadow: LaniSurfaces.elevationSoft,
                                ),
                                child: ClipOval(
                                  child: (img != null && img.isNotEmpty)
                                      ? AppNetworkImage(
                                          url: img,
                                          fit: BoxFit.cover,
                                        )
                                      : Center(
                                          child: Icon(
                                            icon,
                                            color: color,
                                            size: 28,
                                          ),
                                        ),
                                ),
                              ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _CircleCat extends StatelessWidget {
  const _CircleCat({
    required this.label,
    required this.onTap,
    required this.color,
    required this.icon,
    this.compact = false,
  });

  final String label;
  final Color color;
  final IconData icon;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final size = compact ? 54.0 : 60.0;
    final glyph = SizedBox(
      width: size,
      height: size,
      child: Center(
        child: Icon(icon, color: color, size: compact ? 24 : 27),
      ),
    );
    final well = LaniAppleGlass.paneAllowed(context)
        ? LaniAppleGlassPane(
            circle: true,
            interactive: true,
            tint: color,
            child: glyph,
          )
        : DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Color.alphaBlend(
                color.withValues(alpha: 0.10),
                Theme.of(context).colorScheme.secondaryContainer,
              ),
            ),
            child: glyph,
          );
    return LaniLiquidPress(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          well,
          SizedBox(height: compact ? 4 : 6),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: compact ? 10.5 : 11.5,
              fontWeight: FontWeight.w700,
              height: 1.15,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}
