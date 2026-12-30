import 'package:flutter/material.dart';
import 'package:lani_design/src/surfaces.dart';
import 'package:lani_design/src/tokens.dart';

/// Design tokens for chrome / cards.
///
/// - **iOS 26+** with Xcode 26 + `LANI_LIQUID_GLASS_SDK`: real Apple glass via
///   SwiftUI platform views (see buyer `native_glass` + Runner `LaniGlassChrome`).
/// - **Android / older iOS**: solid Lani surfaces — radii / hairline / elevation
///   helpers only. **Not** OS Liquid Glass (impossible on Android).
abstract final class LaniGlass {
  LaniGlass._();

  static const double radiusSm = 16;
  static const double radiusMd = 22;
  static const double radiusLg = 28;
  static const double radiusXl = 34; // iOS 27 Liquid Glass large
  static const double sheetRadius = 34;

  /// Floating nav / dock pill radius (iOS 27 continuous capsule).
  static const double dockRadius = 34;

  static Color hairline([double alpha = 0.55]) =>
      const Color(0xFF3C3C43).withValues(alpha: alpha * 0.29 / 0.55);

  static Color hairlineOnGlass([double alpha = 0.4]) =>
      const Color(0xFFDBDBDB).withValues(alpha: alpha.clamp(0.35, 1));

  static const List<BoxShadow> elevation = LaniSurfaces.elevationSoft;

  static const List<BoxShadow> elevationBar = LaniSurfaces.elevationSoft;

  static const List<BoxShadow> elevationDock = LaniSurfaces.elevationSoft;

  /// Specular highlight — iOS 27 lower light intensity rim.
  static LinearGradient get specular => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: 0.35),
          Colors.white.withValues(alpha: 0.08),
          Colors.white.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.22, 1.0],
      );

  /// Soft edge glow for floating docks (used as border wash, not fill).
  static LinearGradient get rimLight => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: 0.40),
          Colors.white.withValues(alpha: 0.06),
          const Color(0xFFDBDBDB).withValues(alpha: 0.25),
        ],
      );

  static const int recommendedMaxLiveBlurs = 2;

  /// Blur for Flutter [LaniGlassSurface]. Always **0** — real Liquid Glass is
  /// iOS-native only; Android / Flutter fallbacks are solid Lani surfaces.
  static double blurSigma(BuildContext context) => 0;

  /// Thin bars — solid (no milky frost substitute).
  static double chromeBlurSigma(BuildContext context) => 0;

  /// Floating dock — solid (real glass dock is UiKitView on iOS 26+).
  static double dockBlurSigma(BuildContext context) => 0;

  static Color tintBarForPlatform(BuildContext context, [double? alpha]) {
    // Solid canvas matching the current brightness — light bars were leaking
    // into dark mode on both platforms.
    final dark = Theme.of(context).brightness == Brightness.dark;
    return dark ? LaniOcean.darkCanvas : LaniOcean.canvas;
  }

  static Color tintLight([double alpha = 0.70]) =>
      LaniOcean.canvas.withValues(alpha: alpha);

  static Color tintBrand([double alpha = 0.5]) =>
      LaniOcean.primarySoft.withValues(alpha: alpha);

  static Color tintBar([double alpha = 0.75]) => LaniOcean.canvas;

  static Color tintSheet([double alpha = 0.86]) => LaniOcean.surface;

  static Color tintDock(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return dark ? LaniOcean.darkSurface : LaniOcean.canvas;
  }

  static BorderRadius get sheetBorderRadius => const BorderRadius.vertical(
        top: Radius.circular(sheetRadius),
      );

  static BorderRadius radiusAll(double r) => BorderRadius.circular(r);

  /// Opt-in liquid glass. Solid [LaniGlassSurface] does not read these.
  ///
  /// Blur is the sigma for a real glass layer (native or web). Flutter panes
  /// stay solid. The highlight is a 1px white top edge, not a color ramp.
  /// Shadow is [LaniSurfaces.elevationSoft].
  static const double liquidBlurSigma = 28;

  static const double specularTopWidth = 1;

  static const Color specularTopLight = Color(0x8CFFFFFF);

  static const Color specularTopDark = Color(0x2EFFFFFF);

  static const List<BoxShadow> liquidElevation = LaniSurfaces.elevationSoft;

  static Color specularTopColor({bool dark = false}) =>
      dark ? specularTopDark : specularTopLight;

  static Border specularTopBorder({bool dark = false}) => Border(
    top: BorderSide(
      color: specularTopColor(dark: dark),
      width: specularTopWidth,
    ),
  );

  /// Light fill is translucent white, so it stays lighter than [LaniOcean.canvas].
  /// Dark fill is [LaniOcean.darkSurface2], lighter than [LaniOcean.darkCanvas].
  static Color liquidFill({bool dark = false}) =>
      dark ? LaniOcean.darkSurface2 : const Color(0xBFFFFFFF);

  static BoxDecoration liquidDecoration({
    bool dark = false,
    BorderRadius borderRadius = const BorderRadius.all(
      Radius.circular(radiusLg),
    ),
    Color? fill,
  }) {
    return BoxDecoration(
      color: fill ?? liquidFill(dark: dark),
      borderRadius: borderRadius,
      border: specularTopBorder(dark: dark),
      boxShadow: liquidElevation,
    );
  }
}

/// Solid Lani surface — radii / hairline / elevation helpers.
///
/// Real Apple Liquid Glass is **not** drawn here (iOS 26+ uses UiKitView /
/// fresnel). This widget never applies BackdropFilter blur as a substitute.
class LaniGlassSurface extends StatelessWidget {
  const LaniGlassSurface({
    super.key,
    required this.child,
    this.borderRadius,
    this.tint,
    this.blur,
    this.border,
    this.shadows,
    this.clip = true,
    this.enabled = true,
    this.specular = true,
    this.rim = false,
    this.padding,
  });

  final Widget child;
  final BorderRadius? borderRadius;
  final Color? tint;
  final double? blur;
  final BoxBorder? border;
  final List<BoxShadow>? shadows;
  final bool clip;
  final bool enabled;
  final bool specular;
  final bool rim;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? LaniGlass.radiusAll(LaniGlass.radiusMd);
    // Product policy: solid Lani surface only — never BackdropFilter frost.
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fill = tint ?? (dark ? LaniOcean.darkSurface : LaniOcean.surface);

    final body = DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: radius,
        border: border,
        boxShadow: shadows,
      ),
      child: padding == null ? child : Padding(padding: padding!, child: child),
    );

    return clip ? ClipRRect(borderRadius: radius, child: body) : body;
  }
}

/// Full-width thin glass strip (status / legacy bars).
class LaniGlassBar extends StatelessWidget {
  const LaniGlassBar({
    super.key,
    required this.child,
    this.tint,
    this.topBorder = false,
    this.bottomBorder = false,
    this.specular = false,
  });

  final Widget child;
  final Color? tint;
  final bool topBorder;
  final bool bottomBorder;
  final bool specular;

  @override
  Widget build(BuildContext context) {
    // Soft fill only — never hairline borders (DoD: soft fill + shadow).
    return LaniGlassSurface(
      borderRadius: BorderRadius.zero,
      tint: tint ?? LaniGlass.tintBarForPlatform(context),
      blur: LaniGlass.chromeBlurSigma(context),
      specular: specular,
      shadows: topBorder || bottomBorder
          ? const [
              BoxShadow(
                color: Color(0x0A000000),
                blurRadius: 8,
                offset: Offset(0, -2),
              ),
            ]
          : const [],
      border: null,
      child: child,
    );
  }
}

/// Floating Liquid-Glass dock — best shared look for Android + iOS Flutter chrome.
class LaniGlassDock extends StatelessWidget {
  const LaniGlassDock({
    super.key,
    required this.child,
    this.margin = const EdgeInsets.fromLTRB(12, 0, 12, 10),
  });

  final Widget child;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    return Padding(
      // Float clear of the home indicator; never sit under it.
      padding: margin.add(EdgeInsets.only(bottom: bottom > 0 ? 0 : 8)),
      child: LaniGlassSurface(
        // Capsule like iOS 27 Tab Bar — do not hard-clip children (labels /
        // selected indicators get sheared by ClipRRect otherwise).
        borderRadius: BorderRadius.circular(LaniGlass.dockRadius),
        tint: LaniGlass.tintDock(context),
        blur: LaniGlass.dockBlurSigma(context),
        specular: true,
        rim: false,
        clip: false,
        shadows: LaniGlass.elevationDock,
        border: null,
        child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(LaniGlass.dockRadius),
          clipBehavior: Clip.antiAlias,
          child: child,
        ),
      ),
    );
  }
}
