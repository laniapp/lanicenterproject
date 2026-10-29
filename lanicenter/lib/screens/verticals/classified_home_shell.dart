// File: lib/screens/verticals/classified_home_shell.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/responsive.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/models/app_vertical.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/widgets/home/shop_search_row.dart';
import 'package:lanicenter/widgets/home/vertical_switcher.dart';
import 'package:lanicenter/widgets/supplier_apply_sheet.dart';

/// Shared UI shell for Cars / Real Estate / Marketplace verticals.
class ClassifiedHomeShell extends ConsumerWidget {
  const ClassifiedHomeShell({super.key, required this.vertical});

  final AppVertical vertical;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final pad = Responsive.pagePadding(context);
    final accent = vertical.accent;
    final title = switch (vertical) {
      AppVertical.cars => s.softMin('vertical_cars', 'ئۆتۆمبێل'),
      AppVertical.realEstate => s.softMin('vertical_real_estate', 'خانووبەرە'),
      AppVertical.marketplace => s.softMin(
        'vertical_marketplace',
        'مارکێت پڵەیس',
      ),
      AppVertical.shop => s.softMin('vertical_shop', 'لانی'),
    };
    final banner = switch (vertical) {
      AppVertical.cars => s.softMin(
        'vertical_cars_banner',
        'دەست بکە بە فرۆشتن',
      ),
      AppVertical.realEstate => s.softMin(
        'vertical_re_banner',
        'ئێستا موڵکەکەت بفرۆشە',
      ),
      AppVertical.marketplace => s.softMin(
        'vertical_mkt_banner',
        'باشترین ئۆفەرەکان',
      ),
      AppVertical.shop => '',
    };
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: LaniScrollPhysics(),
        ),
        slivers: [
          SliverToBoxAdapter(
            child: VerticalSwitcher(
              value: vertical,
              padding: pad,
              onChanged: (v) =>
                  ref.read(appVerticalProvider.notifier).setVertical(v),
            ),
          ),
          SliverToBoxAdapter(
            child: ShopSearchRow(padding: pad, showChat: true),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(pad, 4, pad, 12),
              child: LaniSpringTap(
                onTap: () async {
                  HapticFeedback.selectionClick();
                  await showSupplierApplySheet(context);
                },
                child: DecoratedBox(
                  decoration: LaniSurfaces.primary(
                    color: accent,
                  ).copyWith(borderRadius: BorderRadius.circular(18)),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 22, 16, 22),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: TextStyle(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onPrimary,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 18,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                banner,
                                style: TextStyle(
                                  color: LaniOcean.onPrimary.withValues(
                                    alpha: 0.95,
                                  ),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                              const SizedBox(height: 12),
                              // Visual CTA chip — whole banner is already tappable.
                              IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onPrimary,
                                    borderRadius: BorderRadius.circular(
                                      LaniSpace.radiusSm,
                                    ),
                                    boxShadow: LaniSurfaces.elevationSoft,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 10,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          FLucideIcons.plus,
                                          color: accent,
                                          size: 18,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          s.softMin(
                                            'vertical_start_selling',
                                            'دەستپێکردن',
                                          ),
                                          style: TextStyle(
                                            color: accent,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 14,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          switch (vertical) {
                            AppVertical.cars => FLucideIcons.car,
                            AppVertical.realEstate => FLucideIcons.house,
                            _ => FLucideIcons.store,
                          },
                          size: 56,
                          color: LaniOcean.onPrimary.withValues(alpha: 0.35),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(pad, 0, pad, 8),
              child: Text(
                s.softMin(
                  'vertical_shell_soon',
                  'ئەم بەشە بەم زووانە بە تەواوی چالاک دەبێت — ئێستا دەتوانیت کاتالۆگی لانی بگەڕێیت.',
                ),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 14,
                  height: 1.4,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(pad, 4, pad, 24),
              child: LaniDialogActions(
                secondaryLabel: s.tr('browse_products'),
                primaryLabel: s.softMin(
                  'vertical_back_shop',
                  'گەڕانەوە بۆ بازاڕ',
                ),
                onSecondary: () {
                  HapticFeedback.selectionClick();
                  context.push('/browse');
                },
                onPrimary: () {
                  HapticFeedback.selectionClick();
                  ref
                      .read(appVerticalProvider.notifier)
                      .setVertical(AppVertical.shop);
                  context.go('/');
                },
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 80)),
        ],
      ),
    );
  }
}
