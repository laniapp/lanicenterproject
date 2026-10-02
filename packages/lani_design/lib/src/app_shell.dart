import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:lani_design/src/material_chrome.dart';
import 'package:lani_design/src/theme.dart';
import 'package:lani_design/src/tokens.dart';
import 'package:lani_design/src/ui_font.dart';

/// Wraps [child] with Forui [FTheme] + toaster (Ocean). Use at each app root.
///
/// Forces the active UI font (and Latin↔Arabic fallbacks) onto Material +
/// [DefaultTextStyle] so every [Text] inherits a bundled face — no system
/// “unfonted” glyphs for ckb/ar/en.
class LaniAppShell extends StatelessWidget {
  const LaniAppShell({
    super.key,
    required this.child,
    this.brightness = Brightness.light,
    this.brand = LaniAppBrand.buyer,
    this.forceTouch,
    this.fontFamily,
  });

  final Widget child;
  final Brightness brightness;
  final LaniAppBrand brand;
  final bool? forceTouch;

  /// Package-qualified family (`packages/lani_design/NRT`).
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    LaniBrandTokens.install(brand);
    final platform = defaultTargetPlatform;
    final touch = forceTouch ?? LaniTheme.isTouchPlatform(platform);
    final family = (fontFamily == null || fontFamily!.isEmpty)
        ? LaniUiFont.nunito.packageFamily
        : fontFamily!;
    final fallback = LaniUiFont.fallbacksForFamily(family);
    final data = LaniTheme.ofBrightness(
      brightness,
      touch: touch,
      fontFamily: family,
      brand: brand,
    );
    final fPlatform = touch ? FPlatformVariant.iOS : FPlatformVariant.macOS;
    final material = Theme.of(context);
    final chromed = laniApplyMaterialChrome(
      material,
      dark: brightness == Brightness.dark,
      fontFamily: family,
      fontFamilyFallback: fallback,
      primary: LaniBrandTokens.primary,
    );

    final textTheme = chromed.textTheme.apply(
      fontFamily: family,
      fontFamilyFallback: fallback,
    );
    final primaryTextTheme = chromed.primaryTextTheme.apply(
      fontFamily: family,
      fontFamilyFallback: fallback,
    );
    final input = chromed.inputDecorationTheme;

    return FTheme(
      data: data,
      platform: fPlatform,
      child: Theme(
        data: chromed.copyWith(
          textTheme: textTheme,
          primaryTextTheme: primaryTextTheme,
          inputDecorationTheme: input.copyWith(
            hintStyle: (input.hintStyle ?? textTheme.bodyMedium)?.copyWith(
              fontFamily: family,
              fontFamilyFallback: fallback,
            ),
            labelStyle: (input.labelStyle ?? textTheme.bodyMedium)?.copyWith(
              fontFamily: family,
              fontFamilyFallback: fallback,
            ),
            helperStyle: (input.helperStyle ?? textTheme.bodySmall)?.copyWith(
              fontFamily: family,
              fontFamilyFallback: fallback,
            ),
            errorStyle: (input.errorStyle ?? textTheme.bodySmall)?.copyWith(
              fontFamily: family,
              fontFamilyFallback: fallback,
            ),
            floatingLabelStyle:
                (input.floatingLabelStyle ?? textTheme.bodySmall)?.copyWith(
              fontFamily: family,
              fontFamilyFallback: fallback,
            ),
          ),
          appBarTheme: chromed.appBarTheme.copyWith(
            titleTextStyle: (chromed.appBarTheme.titleTextStyle ??
                    textTheme.titleLarge)
                ?.copyWith(fontFamily: family, fontFamilyFallback: fallback),
            toolbarTextStyle: (chromed.appBarTheme.toolbarTextStyle ??
                    textTheme.bodyMedium)
                ?.copyWith(fontFamily: family, fontFamilyFallback: fallback),
          ),
          snackBarTheme: chromed.snackBarTheme.copyWith(
            contentTextStyle: (chromed.snackBarTheme.contentTextStyle ??
                    textTheme.bodyMedium)
                ?.copyWith(fontFamily: family, fontFamilyFallback: fallback),
          ),
          dialogTheme: chromed.dialogTheme.copyWith(
            titleTextStyle: (chromed.dialogTheme.titleTextStyle ??
                    textTheme.titleLarge)
                ?.copyWith(fontFamily: family, fontFamilyFallback: fallback),
            contentTextStyle: (chromed.dialogTheme.contentTextStyle ??
                    textTheme.bodyMedium)
                ?.copyWith(fontFamily: family, fontFamilyFallback: fallback),
          ),
          chipTheme: chromed.chipTheme.copyWith(
            labelStyle: (chromed.chipTheme.labelStyle ?? textTheme.labelLarge)
                ?.copyWith(fontFamily: family, fontFamilyFallback: fallback),
            secondaryLabelStyle:
                (chromed.chipTheme.secondaryLabelStyle ?? textTheme.labelLarge)
                    ?.copyWith(
                      fontFamily: family,
                      fontFamilyFallback: fallback,
                    ),
          ),
          tabBarTheme: chromed.tabBarTheme.copyWith(
            labelStyle: (chromed.tabBarTheme.labelStyle ?? textTheme.titleSmall)
                ?.copyWith(fontFamily: family, fontFamilyFallback: fallback),
            unselectedLabelStyle:
                (chromed.tabBarTheme.unselectedLabelStyle ??
                        textTheme.titleSmall)
                    ?.copyWith(
                      fontFamily: family,
                      fontFamilyFallback: fallback,
                    ),
          ),
          listTileTheme: chromed.listTileTheme.copyWith(
            titleTextStyle: (chromed.listTileTheme.titleTextStyle ??
                    textTheme.titleMedium)
                ?.copyWith(fontFamily: family, fontFamilyFallback: fallback),
            subtitleTextStyle: (chromed.listTileTheme.subtitleTextStyle ??
                    textTheme.bodyMedium)
                ?.copyWith(fontFamily: family, fontFamilyFallback: fallback),
          ),
          tooltipTheme: chromed.tooltipTheme.copyWith(
            textStyle: (chromed.tooltipTheme.textStyle ?? textTheme.bodySmall)
                ?.copyWith(fontFamily: family, fontFamilyFallback: fallback),
          ),
        ),
        child: DefaultTextStyle.merge(
          style: TextStyle(
            fontFamily: family,
            fontFamilyFallback: fallback,
            inherit: true,
          ),
          child: MediaQuery.withClampedTextScaling(
            // Keep dense marketplace layouts usable under system large text
            // without clipping critical CTAs (Telegram-style clamp band).
            minScaleFactor: 0.85,
            maxScaleFactor: 1.35,
            child: FToaster(
              child: FTooltipGroup(child: child),
            ),
          ),
        ),
      ),
    );
  }
}
