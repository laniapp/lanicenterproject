// File: lib/models/home_shop_tab.dart

/// Top marketplace verticals (iBazzar-style): Items / Gift / Digital / Games.
enum HomeMarketTab {
  items,
  giftCards,
  digitalCards,
  games,
}

extension HomeMarketTabX on HomeMarketTab {
  /// API `kind` query value.
  String get apiKind {
    switch (this) {
      case HomeMarketTab.items:
        return 'items';
      case HomeMarketTab.giftCards:
        return 'gift_cards';
      case HomeMarketTab.digitalCards:
        return 'digital_cards';
      case HomeMarketTab.games:
        return 'games';
    }
  }

  static HomeMarketTab fromKind(String? kind) {
    switch ((kind ?? '').trim().toLowerCase()) {
      case 'gift_cards':
      case 'gift':
        return HomeMarketTab.giftCards;
      case 'digital_cards':
      case 'digital':
        return HomeMarketTab.digitalCards;
      case 'games':
      case 'game':
        return HomeMarketTab.games;
      default:
        return HomeMarketTab.items;
    }
  }
}
