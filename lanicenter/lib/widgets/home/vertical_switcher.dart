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
      padding: EdgeInsetsDirectional.fromSTEB(padding, 8, padding, 4),
      child: LayoutBuilder(
        builder: (context, constraints) {
          const gap = LaniSpace.sm;
          final scaled = MediaQuery.textScalerOf(context).scale(13);
          final columns = constraints.maxWidth < 24 * scaled ? 2 : 4;
          final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final item in items)
                SizedBox(
                  width: width,
                  child: _VerticalChip(
                    label: item.$2,
                    selected: value == item.$1,
                    onTap: () {
                      if (value == item.$1) return;
                      HapticFeedback.selectionClick();
                      onChanged(item.$1);
                    },
                  ),
                ),
            ],
          );
        },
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
    final fill = selected ? scheme.primary : scheme.surfaceContainerLowest;
    final ink = selected ? scheme.onPrimary : scheme.onSurface;
    final duration = LaniMotion.reduced(context) ? Duration.zero : LaniMotion.fast;
    final labelText = AnimatedDefaultTextStyle(
      duration: duration,
      curve: LaniMotion.easeOut,
      textAlign: TextAlign.center,
      style: (Theme.of(context).textTheme.labelLarge ?? const TextStyle())
          .copyWith(
        fontSize: 13,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
        letterSpacing: 0,
        height: 1.3,
        color: ink,
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
    final content = SizedBox(
      height: LaniSpace.touchTarget,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Center(child: labelText),
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      child: LaniTapScale(
        scale: 0.97,
        onTap: onTap,
        child: LaniLiquidGlassGate.useRealAppleGlass
          ? NativeGlassPane(
              shape: NativeGlassPaneShape.capsule,
              interactive: true,
              tint: selected ? scheme.primary : null,
              height: LaniSpace.touchTarget,
              child: content,
            )
          : AnimatedContainer(
              duration: duration,
              curve: LaniMotion.easeOut,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(LaniSpace.radiusLg),
                color: fill,
                boxShadow: LaniSurfaces.elevationSoft,
              ),
              child: content,
            ),
      ),
    );
  }
}
