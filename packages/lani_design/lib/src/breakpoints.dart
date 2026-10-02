import 'package:flutter/widgets.dart';

/// Shared breakpoints — phone / tablet / desktop for every app.
abstract final class LaniBreakpoints {
  static const double phoneMax = 599;
  static const double tabletMax = 1023;
  static const double desktopMin = 1024;
  static const double wideMin = 1440;

  static bool isPhone(double width) => width <= phoneMax;
  static bool isTablet(double width) => width > phoneMax && width <= tabletMax;
  static bool isDesktop(double width) => width >= desktopMin;
  static bool isWide(double width) => width >= wideMin;

  static LaniSizeClass ofWidth(double width) {
    if (width <= phoneMax) return LaniSizeClass.phone;
    if (width <= tabletMax) return LaniSizeClass.tablet;
    if (width < wideMin) return LaniSizeClass.desktop;
    return LaniSizeClass.wide;
  }

  static LaniSizeClass of(BuildContext context) =>
      ofWidth(MediaQuery.sizeOf(context).width);
}

enum LaniSizeClass { phone, tablet, desktop, wide }

extension LaniSizeClassX on LaniSizeClass {
  bool get isCompact => this == LaniSizeClass.phone;
  bool get isExpanded =>
      this == LaniSizeClass.desktop || this == LaniSizeClass.wide;

  /// Content max width for readable layouts.
  double get contentMaxWidth => switch (this) {
        LaniSizeClass.phone => double.infinity,
        LaniSizeClass.tablet => 720,
        LaniSizeClass.desktop => 1100,
        LaniSizeClass.wide => 1280,
      };

  /// Horizontal page padding.
  double get pagePadding => switch (this) {
        LaniSizeClass.phone => 16,
        LaniSizeClass.tablet => 24,
        LaniSizeClass.desktop => 32,
        LaniSizeClass.wide => 40,
      };

  /// Prefer NavigationRail / side nav.
  bool get useSideNav => isExpanded;

  /// Prefer bottom navigation.
  bool get useBottomNav => isCompact;
}
