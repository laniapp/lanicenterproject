part of 'theme.dart';

/// Generated from create.forui.dev preset `aaddbc` (Neutral / Nunito / Lucide / Medium),
/// with per-app brand primary (buyer Ocean, supplier green, staff rose).
FColors laniLightColors(LaniAppBrand brand) {
  LaniBrandTokens.install(brand);
  return FColors(
    brightness: .light,
    systemOverlayStyle: .dark,
    barrier: const Color(0x33000000),
    background: LaniOcean.canvas,
    foreground: LaniOcean.ink,
    primary: LaniBrandTokens.primary,
    primaryForeground: LaniOcean.onPrimary,
    secondary: LaniBrandTokens.primarySoft,
    secondaryForeground: LaniBrandTokens.primaryDeep,
    muted: LaniOcean.canvas,
    mutedForeground: LaniOcean.muted,
    destructive: LaniOcean.danger,
    destructiveForeground: LaniOcean.onPrimary,
    error: LaniOcean.danger,
    errorForeground: LaniOcean.onPrimary,
    card: LaniOcean.surface,
    border: LaniOcean.line,
    extensions: const [AppColors()],
  );
}

FColors laniDarkColors(LaniAppBrand brand) {
  LaniBrandTokens.install(brand);
  return FColors(
    brightness: .dark,
    systemOverlayStyle: .light,
    barrier: const Color(0x7A000000),
    background: LaniOcean.darkCanvas,
    foreground: const Color(0xFFF1F5F9),
    primary: LaniBrandTokens.darkPrimary,
    primaryForeground: LaniOcean.onPrimary,
    secondary: LaniBrandTokens.darkSecondaryBg,
    secondaryForeground: LaniBrandTokens.darkSecondaryFg,
    muted: const Color(0xFF1F2937),
    mutedForeground: LaniOcean.mutedSoft,
    destructive: LaniOcean.danger,
    destructiveForeground: LaniOcean.onPrimary,
    error: LaniOcean.danger,
    errorForeground: LaniOcean.onPrimary,
    card: LaniOcean.darkSurface,
    border: LaniOcean.darkLine,
    extensions: const [AppColors()],
  );
}

/// Buyer Ocean light palette (back-compat).
final FColors lightColors = laniLightColors(LaniAppBrand.buyer);

/// Buyer Ocean dark palette (back-compat).
final FColors darkColors = laniDarkColors(LaniAppBrand.buyer);

/// Provides convenient access to theme extensions on [FColors].
extension FColorsExtensions on FColors {
  AppColors get app => extension<AppColors>();
}

/// Custom color tokens unique to your app.
class AppColors extends ThemeExtension<AppColors> {
  const AppColors();

  @override
  AppColors copyWith() => const AppColors();

  @override
  AppColors lerp(covariant AppColors? other, double t) {
    if (other == null) {
      return this;
    }
    return const AppColors();
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppColors && runtimeType == other.runtimeType;

  @override
  int get hashCode => runtimeType.hashCode;
}
