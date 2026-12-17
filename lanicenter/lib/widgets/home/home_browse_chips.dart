// File: lib/widgets/home/home_browse_chips.dart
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

/// iBazar-style horizontal browse chips under search (Home + top categories).
class HomeBrowseChips extends ConsumerWidget {
  const HomeBrowseChips({
    super.key,
    required this.categories,
    this.maxItems = 8,
  });

  final List<CategoryModel> categories;
  final int maxItems;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pad = Responsive.pagePadding(context);
    final lang = ref.watch(localeProvider);
    final s = ref.watch(stringsProvider);
    final filter = ref.watch(filterProvider);
    final scheme = Theme.of(context).colorScheme;

    final roots = categories
        .where((c) => !c.isCatchAll)
        .take(maxItems)
        .toList(growable: false);
    if (roots.isEmpty) return const SizedBox.shrink();

    final homeSelected = filter.categoryId == null &&
        (filter.category == null || filter.category!.trim().isEmpty);

    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsetsDirectional.fromSTEB(pad, 0, pad, 8),
        itemCount: roots.length + 1,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          if (i == 0) {
            return _BrowseChip(
              label: s.softMin('chip_home', s.tr('nav_home')),
              selected: homeSelected,
              scheme: scheme,
              onTap: () {
                HapticFeedback.selectionClick();
                ref.read(filterProvider.notifier).setCategorySelection(
                      name: null,
                      id: null,
                    );
              },
            );
          }
          final c = roots[i - 1];
          final label = c.localizedName(lang);
          final selected = filter.categoryId == c.id ||
              (filter.categoryId == null &&
                  filter.category != null &&
                  filter.category == c.name);
          return _BrowseChip(
            label: label,
            selected: selected,
            scheme: scheme,
            onTap: () {
              HapticFeedback.selectionClick();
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
          );
        },
      ),
    );
  }
}

class _BrowseChip extends StatelessWidget {
  const _BrowseChip({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.scheme,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final bg = selected ? scheme.primary : LaniOcean.surface;
    final fg = selected ? scheme.onPrimary : scheme.onSurface;
    return LaniSpringTap(
      scale: 0.97,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: Colors.white.withValues(
              alpha: Theme.of(context).brightness == Brightness.dark
                  ? 0.16
                  : 0.96,
            ),
            width: 1,
          ),
          boxShadow: LaniSurfaces.elevationSoft,
        ),
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: 14,
          vertical: 9,
        ),
        child: AnimatedDefaultTextStyle(
          duration: LaniMotion.fast,
          curve: LaniMotion.easeOut,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 13,
            color: fg,
          ),
          child: Text(label),
        ),
      ),
    );
  }
}
