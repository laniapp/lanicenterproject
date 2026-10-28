// File: lib/widgets/home/home_shop_tabs.dart
import 'package:flutter/material.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/models/home_shop_tab.dart';
import 'package:lanicenter/widgets/native_glass/native_glass_pane.dart';
import 'package:lanicenter/widgets/native_glass/lani_liquid_glass_gate.dart';

export 'package:lanicenter/models/home_shop_tab.dart';

/// Market-kind filter pills — SwiftUI Liquid Glass capsule on iOS 26+.
class HomeMarketTabs extends StatelessWidget {
  const HomeMarketTabs({
    super.key,
    required this.value,
    required this.onChanged,
    required this.itemsLabel,
    required this.giftCardsLabel,
    required this.digitalCardsLabel,
    required this.gamesLabel,
    required this.padding,
  });

  final HomeMarketTab value;
  final ValueChanged<HomeMarketTab> onChanged;
  final String itemsLabel;
  final String giftCardsLabel;
  final String digitalCardsLabel;
  final String gamesLabel;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final tabs = <(HomeMarketTab, String, IconData)>[
      (HomeMarketTab.items, itemsLabel, FLucideIcons.shoppingBag),
      (HomeMarketTab.giftCards, giftCardsLabel, FLucideIcons.gift),
      (HomeMarketTab.digitalCards, digitalCardsLabel, FLucideIcons.creditCard),
      (HomeMarketTab.games, gamesLabel, FLucideIcons.gamepad2),
    ];
    final scheme = Theme.of(context).colorScheme;
    final glass = LaniLiquidGlassGate.useRealAppleGlass;

    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const LaniScrollPhysics(),
        padding: EdgeInsets.symmetric(horizontal: padding),
        itemCount: tabs.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final tab = tabs[i];
          final selected = value == tab.$1;
          final fg = selected
              ? scheme.primary
              : scheme.onSurfaceVariant;
          final label = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(tab.$3, size: 15, color: fg),
              const SizedBox(width: 6),
              Text(
                tab.$2,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          );
          final pill = Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: label,
          );
          return Center(
            child: LaniTapScale(
              onTap: () {
                if (selected) return;
                onChanged(tab.$1);
              },
              child: glass
                  ? NativeGlassPane(
                      shape: NativeGlassPaneShape.capsule,
                      interactive: true,
                      tint: selected ? scheme.primary : null,
                      height: 36,
                      child: pill,
                    )
                  : AnimatedContainer(
                      duration: LaniMotion.fast,
                      curve: LaniCurves.easeOutQuint,
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: selected
                            ? scheme.secondaryContainer
                            : scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      alignment: Alignment.center,
                      child: label,
                    ),
            ),
          );
        },
      ),
    );
  }
}
