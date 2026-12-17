// File: lib/widgets/home/vertical_switcher.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/models/app_vertical.dart';
import 'package:lanicenter/widgets/native_glass/lani_liquid_glass_gate.dart';
import 'package:lanicenter/widgets/native_glass/native_glass_pane.dart';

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
    final items = <(AppVertical, String)>[
      // First child sits on the trailing/start edge in RTL (right) — Lani shop
      // is the primary vertical and belongs there.
      (AppVertical.shop, s.softMin('vertical_shop', 'Lani')),
      (AppVertical.cars, s.softMin('vertical_cars', 'ئۆتۆمبێل')),
      (AppVertical.realEstate, s.softMin('vertical_real_estate', 'خانووبەرە')),
      (AppVertical.marketplace, s.softMin('vertical_marketplace', 'بازاڕ')),
    ];

    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(padding, 10, padding, 2),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: _VerticalChip(
                label: items[i].$2,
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
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fill = selected
        ? scheme.primary
        : (dark ? scheme.surfaceContainerHigh : LaniOcean.surface);
    final ink = selected ? scheme.onPrimary : scheme.onSurface;
    final labelText = AnimatedDefaultTextStyle(
      duration: LaniMotion.fast,
      curve: LaniMotion.easeOut,
      textAlign: TextAlign.center,
      style: (Theme.of(context).textTheme.labelLarge ?? const TextStyle())
          .copyWith(
        fontSize: 11.5,
        fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
        color: ink,
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
    final content = SizedBox(
      height: 40,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Center(child: labelText),
      ),
    );
    return LaniTapScale(
      scale: 0.97,
      onTap: onTap,
      child: LaniLiquidGlassGate.useRealAppleGlass
          ? NativeGlassPane(
              shape: NativeGlassPaneShape.capsule,
              interactive: true,
              tint: selected ? scheme.primary : null,
              height: 40,
              child: content,
            )
          : AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                color: fill,
                border: Border.all(
                  color: Colors.white.withValues(alpha: dark ? 0.16 : 0.96),
                  width: 1,
                ),
                boxShadow: LaniSurfaces.elevationSoft,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: labelText,
            ),
    );
  }
}
