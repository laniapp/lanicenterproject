// File: lib/widgets/home/home_shop_tabs.dart
import 'package:flutter/material.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/models/home_shop_tab.dart';

export 'package:lanicenter/models/home_shop_tab.dart';

/// iBazzar-style market-kind filter pills (Items / Gift / Digital / Games).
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

    return SizedBox(
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const LaniScrollPhysics(),
        padding: EdgeInsets.fromLTRB(padding, 0, padding, 8),
        itemCount: tabs.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final tab = tabs[i];
          final selected = value == tab.$1;
          return LaniFilterChip(
            label: tab.$2,
            selected: selected,
            avatar: Icon(
              tab.$3,
              size: 15,
              color: selected ? LaniBrandTokens.primary : LaniColors.primary,
            ),
            onSelected: (_) {
              if (selected) return;
              onChanged(tab.$1);
            },
          );
        },
      ),
    );
  }
}
