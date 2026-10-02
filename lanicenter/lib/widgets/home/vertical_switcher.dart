// File: lib/widgets/home/vertical_switcher.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/models/app_vertical.dart';

/// iBazzar-style four top vertical chips.
class VerticalSwitcher extends ConsumerWidget {
  const VerticalSwitcher({
    super.key,
    required this.value,
    required this.onChanged,
    this.padding = 12,
  });

  final AppVertical value;
  final ValueChanged<AppVertical> onChanged;
  final double padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final items = <(AppVertical, String, Color, Color)>[
      // First child sits on the trailing/start edge in RTL (right) — Lani shop
      // is the primary vertical and belongs there.
      (
        AppVertical.shop,
        s.softMin('vertical_shop', 'لانی'),
        LaniOcean.primary,
        LaniOcean.primarySoft,
      ),
      (
        AppVertical.cars,
        s.softMin('vertical_cars', 'ئۆتۆمبێل'),
        LaniStorefront.cars,
        LaniStorefront.carsSoft,
      ),
      (
        AppVertical.realEstate,
        s.softMin('vertical_real_estate', 'خانووبەرە'),
        LaniStorefront.realEstate,
        LaniStorefront.realEstateSoft,
      ),
      (
        AppVertical.marketplace,
        s.softMin('vertical_marketplace', 'مارکێت پڵەیس'),
        LaniStorefront.marketplace,
        LaniStorefront.marketplaceSoft,
      ),
    ];

    return Padding(
      padding: EdgeInsets.fromLTRB(padding, 8, padding, 4),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: _VerticalChip(
                label: items[i].$2,
                accent: items[i].$3,
                soft: items[i].$4,
                selected: value == items[i].$1,
                onTap: () {
                  if (value == items[i].$1) return;
                  HapticFeedback.selectionClick();
                  onChanged(items[i].$1);
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _VerticalChip extends StatelessWidget {
  const _VerticalChip({
    required this.label,
    required this.accent,
    required this.soft,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color accent;
  final Color soft;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // m3.material.io chips — selected = secondaryContainer soft pill (or
    // vertical accent soft fill); never a hard outline.
    final scheme = Theme.of(context).colorScheme;
    final isOcean = accent == LaniOcean.primary;
    final fill = selected
        ? (isOcean ? scheme.secondaryContainer : accent)
        : soft;
    final ink = selected
        ? (isOcean ? scheme.onSecondaryContainer : LaniStorefront.onAccent)
        : accent;
    return LaniTapScale(
      onTap: onTap,
      child: AnimatedContainer(
        duration: LaniMotion.fast,
        curve: LaniCurves.easeOutQuint,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          color: fill,
          boxShadow: LaniSurfaces.elevationSoft,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: ink,
              ),
        ),
      ),
    );
  }
}
