// File: lib/screens/categories_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/responsive.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/l10n/localized_text.dart';
import 'package:lanicenter/models/app_vertical.dart';
import 'package:lanicenter/models/category.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/widgets/home/category_tile_palette.dart';
import 'package:lanicenter/widgets/mockup_brand_header.dart';
import 'package:lanicenter/widgets/native_glass/native_glass_tab_bar.dart';
import 'package:lanicenter/widgets/shimmer_box.dart';
import 'package:lanicenter/widgets/state_views.dart';

/// Soft M3 category list — canvas bg, white cards, proper RTL row.
class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pad = Responsive.pagePadding(context);
    final cats = ref.watch(categoriesProvider);
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);
    final dockPad = NativeGlassTabBar.contentBottomPadding(context);

    return Scaffold(
      backgroundColor: LaniColors.canvasOf(context),
      body: SafeArea(
        // Shell owns status-bar + dock limits.
        top: false,
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LaniPageHeader(
              title: s.tr('nav_categories'),
              padding: EdgeInsetsDirectional.fromSTEB(pad, 8, pad, 8),
              trailing: LaniBarIcon(
                tooltip: s.tr('search'),
                icon: FLucideIcons.search,
                padding: const EdgeInsets.all(LaniSpace.md),
                onTap: () => context.push('/search'),
              ),
            ),
            Expanded(
              child: cats.when(
                loading: () => ListView.separated(
                  padding: EdgeInsetsDirectional.fromSTEB(pad, 4, pad, dockPad),
                  itemCount: 6,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (_, _) =>
                      const ShimmerBox(height: 72, radius: LaniSpace.radiusMd),
                ),
                error: (_, _) => AppErrorView(
                  message: s.tr('categories_load_error'),
                  retryLabel: s.tr('retry'),
                  onRetry: () => ref.invalidate(categoriesProvider),
                  bottomInset: dockPad,
                ),
                data: (list) {
                  final tops = list.where((c) => !c.isCatchAll).toList();
                  final shown = tops.isNotEmpty
                      ? tops
                      : flattenLeafCategories(list);
                  if (shown.isEmpty) {
                    return EmptyState(
                      message: s.tr('categories_empty'),
                      icon: FLucideIcons.layoutGrid,
                      actionLabel: s.tr('browse_products'),
                      onAction: () => context.push('/browse'),
                      bottomInset: dockPad,
                    );
                  }
                  final verticals = <(AppVertical, String, IconData, Color)>[
                    (
                      AppVertical.realEstate,
                      s.softMin('vertical_real_estate', 'خانووبەرە'),
                      FLucideIcons.house,
                      LaniStorefront.realEstate,
                    ),
                    (
                      AppVertical.cars,
                      s.softMin('vertical_cars', 'ئۆتۆمبێل'),
                      FLucideIcons.car,
                      LaniStorefront.cars,
                    ),
                  ];
                  return ListView.separated(
                    padding: EdgeInsetsDirectional.fromSTEB(pad, 4, pad, dockPad),
                    itemCount: verticals.length + shown.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (_, i) {
                      if (i < verticals.length) {
                        final v = verticals[i];
                        return _CategoryListRow(
                          index: i,
                          label: v.$2,
                          icon: v.$3,
                          color: v.$4,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            ref
                                .read(appVerticalProvider.notifier)
                                .setVertical(v.$1);
                            context.go('/');
                          },
                        );
                      }
                      final c = shown[i - verticals.length];
                      final icon = LaniCategoryTilePalette.iconFor(
                        index: i,
                        name: c.name,
                        nameEn: c.nameEn,
                        slug: c.slug,
                        id: c.id,
                      );
                      final label = c.localizedName(lang);
                      final color = LaniCategoryTilePalette
                          .colors[i % LaniCategoryTilePalette.colors.length];
                      return _CategoryListRow(
                        index: i,
                        label: label,
                        icon: icon,
                        color: color,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          final q = Uri(
                            path: '/browse',
                            queryParameters: {
                              if (c.id.isNotEmpty) 'categoryId': c.id,
                              'name': label,
                            },
                          ).toString();
                          context.push(q);
                        },
                      );
                    },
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

class _CategoryListRow extends StatelessWidget {
  const _CategoryListRow({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
    this.index = 0,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final int index;

  @override
  Widget build(BuildContext context) {
    // RTL: start=right → icon · title · chevron(end=left).
    return LaniFadeRise(
      duration: LaniMotion.listItem,
      offset: 0.045,
      delay: Duration(milliseconds: 40 + index.clamp(0, 12) * 36),
      child: LaniTapScale(
        onTap: onTap,
        child: DecoratedBox(
          decoration: LaniSurfaces.cardM3(Theme.of(context).colorScheme),
          child: Padding(
            padding: const EdgeInsets.all(LaniSpace.md),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.10),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: color, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.start,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                const SizedBox(width: 8),
                LaniDirectionalIcons.chevronForward(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  size: 18,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
