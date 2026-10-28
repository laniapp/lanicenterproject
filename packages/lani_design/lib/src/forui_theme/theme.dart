import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:lani_design/src/surfaces.dart';
import 'package:lani_design/src/tokens.dart';
import 'package:lani_design/src/ui_font.dart';

part 'colors.dart';
part 'typography.dart';
part 'style.dart';
part 'icons.dart';

/// Forui theme from create.forui.dev preset `aaddbc`
/// (Neutral base, Nunito Sans, Lucide, Medium radius) + Ocean primary.
///
/// Regenerate neutrals/typography/style with:
/// `dart run forui theme create --preset aaddbc -o lib/src/forui_theme/theme.dart --force`
/// then re-apply brand primaries in [colors.dart] and the package font family.
FThemeData laniForuiTheme({
  required Brightness brightness,
  required bool touch,
  String? fontFamily,
  LaniAppBrand brand = LaniAppBrand.buyer,
}) {
  LaniBrandTokens.install(brand);
  final family = (fontFamily == null || fontFamily.isEmpty)
      ? LaniUiFont.nunito.packageFamily
      : fontFamily;
  final fallback = LaniUiFont.fallbacksForFamily(family);
  final colors = brightness == Brightness.dark
      ? laniDarkColors(brand)
      : laniLightColors(brand);
  final typography = _typography(
    colors: colors,
    touch: touch,
    fontFamily: family,
    fontFamilyFallback: fallback,
  );
  final icons = _icons();
  final style = _style(colors: colors, typography: typography, touch: touch);

  final brandLabel = switch (brand) {
    LaniAppBrand.buyer => 'Ocean',
    LaniAppBrand.supplier => 'Supplier',
    LaniAppBrand.staff => 'Rose',
    LaniAppBrand.pos => 'POS',
    LaniAppBrand.support => 'Support',
  };

  return FThemeData(
    colors: colors,
    typography: typography,
    icons: icons,
    style: style,
    touch: touch,
    debugLabel: brightness == Brightness.dark
        ? (touch ? 'Lani $brandLabel Dark Touch' : 'Lani $brandLabel Dark Desktop')
        : (touch ? 'Lani $brandLabel Light Touch' : 'Lani $brandLabel Light Desktop'),
  );
}

/// Back-compat getters matching generated CLI names.
FThemeData get lightTheme => laniForuiTheme(brightness: .light, touch: true);

FThemeData get darkTheme => laniForuiTheme(brightness: .dark, touch: true);
