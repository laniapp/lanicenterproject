// File: lib/widgets/home/photo_category_grid.dart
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
import 'package:lanicenter/widgets/home/category_tile_palette.dart';

/// iBazar-style 2×2 lifestyle category tiles (Ocean soft fills + soft shadow).
class PhotoCategoryGrid extends ConsumerWidget {
  const PhotoCategoryGrid({
    super.key,
    required this.categories,
    this.maxItems = 4,
  });

  final List<CategoryModel> categories;
  final int maxItems;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pad = Responsive.pagePadding(context);
    final lang = ref.watch(localeProvider);
    final s = ref.watch(stringsProvider);
    final cats = categories
        .where((c) => !c.isCatchAll)
        .take(maxItems)
        .toList(growable: false);
    if (cats.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: EdgeInsets.fromLTRB(pad, 4, pad, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
                  HapticFeedback.selectionClick();
                  context.go('/categories');
                },
                child: Text(
                  s.softMin('see_more', s.tr('see_all')),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = 10.0;
              final cellW = (constraints.maxWidth - gap) / 2;
              const cellH = 112.0;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (var i = 0; i < cats.length; i++)
                    SizedBox(
                      width: cellW,
                      height: cellH,
                      child: _PhotoCatTile(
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
                        onTap: () {
                          HapticFeedback.selectionClick();
                          final c = cats[i];
                          final name = c.localizedName(lang);
                          ref
                              .read(filterProvider.notifier)
                              .setCategorySelection(name: name, id: c.id);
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

class _PhotoCatTile extends StatelessWidget {
  const _PhotoCatTile({
    required this.label,
    required this.color,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final Color color;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return LaniTapScale(
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.alphaBlend(
                color.withValues(alpha: 0.22),
                Theme.of(context).colorScheme.surfaceContainerLowest,
              ),
              Color.alphaBlend(
                color.withValues(alpha: 0.08),
                Theme.of(context).colorScheme.surfaceContainerLowest,
              ),
            ],
          ),
          boxShadow: LaniSurfaces.elevationSoft,
        ),
        child: Stack(
          children: [
            PositionedDirectional(
              end: 12,
              top: 14,
              child: Icon(icon, size: 36, color: color.withValues(alpha: 0.85)),
            ),
            PositionedDirectional(
              start: 14,
              end: 14,
              bottom: 14,
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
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
