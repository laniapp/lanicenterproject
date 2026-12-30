// File: lib/widgets/home/category_tiles.dart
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
import 'package:lanicenter/services/funnel_analytics.dart';
import 'package:lanicenter/widgets/home/category_tile_palette.dart';

/// Discover-style category icon rail (All + leaf categories).
class CategoryTiles extends ConsumerWidget {
  const CategoryTiles({super.key, required this.categories});

  final List<CategoryModel> categories;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pad = Responsive.pagePadding(context);
    final filter = ref.watch(filterProvider);
    final lang = ref.watch(localeProvider);
    final s = ref.watch(stringsProvider);
    final cats = flattenLeafCategories(categories).take(12).toList();
    if (cats.isEmpty) return const SizedBox.shrink();

    final allSelected = filter.categoryId == null &&
        (filter.category == null || filter.category!.trim().isEmpty);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(pad, 4, pad, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  s.tr('section_top_categories'),
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                    letterSpacing: -0.2,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
              LaniSpringTap(
                onTap: () {
                  HapticFeedback.selectionClick();
                  context.go('/categories');
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: LaniSurfaces.chipM3(Theme.of(context).colorScheme),
                  child: Text(
                    s.tr('see_all'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 118,
          child: ListView.separated(
            padding: EdgeInsets.fromLTRB(pad, 4, pad, 8),
            scrollDirection: Axis.horizontal,
            itemCount: cats.length + 1,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, i) {
              if (i == 0) {
                return _IconTile(
                  label: s.tr('chip_all_products'),
                  icon: FLucideIcons.layoutGrid,
                  selected: allSelected,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    ref.read(filterProvider.notifier).reset();
                    context.push('/browse');
                  },
                );
              }
              final c = cats[i - 1];
              final selected = filter.categoryId == c.id ||
                  (filter.categoryId == null &&
                      (filter.category == c.name ||
                          filter.category == c.nameEn ||
                          filter.category == c.localizedName(lang)));
              return _IconTile(
                label: c.localizedName(lang),
                icon: LaniCategoryTilePalette.iconFor(
                  index: i - 1,
                  name: c.name,
                  nameEn: c.nameEn,
                  slug: c.slug,
                  id: c.id,
                ),
                selected: selected,
                onTap: () {
                  HapticFeedback.selectionClick();
                  final label = c.localizedName(lang);
                  unawaited(
                    FunnelAnalytics.instance.categoryClick(categoryId: c.id),
                  );
                  context.push(
                    Uri(
                      path: '/browse',
                      queryParameters: {
                        if (c.id.isNotEmpty) 'categoryId': c.id,
                        'name': label,
                      },
                    ).toString(),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _IconTile extends StatelessWidget {
  const _IconTile({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = selected ? LaniColors.primary : LaniColors.text;
    return LaniTapScale(
      scale: 0.97,
      onTap: onTap,
      child: SizedBox(
        width: 86,
        child: Column(
          children: [
            AnimatedContainer(
              duration: LaniMotion.fast,
              curve: LaniMotion.easeOut,
              width: 56,
              height: 56,
              alignment: Alignment.center,
              decoration: LaniSurfaces.compactM3(
                Theme.of(context).colorScheme,
                selected: selected,
              ),
              child: Icon(icon, size: 24, color: ink),
            ),
            const SizedBox(height: 6),
            AnimatedDefaultTextStyle(
              duration: LaniMotion.fast,
              curve: LaniMotion.easeOut,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: ink,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                fontSize: 11.5,
                height: 1.25,
              ),
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
