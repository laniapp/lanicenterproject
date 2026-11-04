import 'package:flutter/material.dart';
import 'package:lani_design/src/m3/lani_m3.dart';
import 'package:lani_design/src/m3/lani_scroll.dart';
import 'package:lani_design/src/motion/lani_transitions.dart';
import 'package:lani_design/src/spacing.dart';
import 'package:lani_design/src/tokens.dart';
import 'package:lani_design/src/ui_font.dart';

/// Pure Material 3 [ThemeData] with Lani Ocean seed — no Forui approximate.
ThemeData laniMaterial3Theme({
  bool dark = false,
  String? fontFamily,
  List<String>? fontFamilyFallback,
  Color? primary,
}) {
  final brandPrimary = primary ?? LaniBrandTokens.primary;
  final scheme = dark
      ? LaniM3.dark(seed: brandPrimary)
      : LaniM3.light(seed: brandPrimary);

  final family = (fontFamily == null || fontFamily.isEmpty)
      ? LaniUiFont.nunito.packageFamily
      : fontFamily;
  final fallback =
      fontFamilyFallback ?? LaniUiFont.fallbacksForFamily(family);

  final base = ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    colorScheme: scheme,
    typography: Typography.material2021(platform: TargetPlatform.android),
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    splashFactory: InkSparkle.splashFactory,
    fontFamily: family,
  );

  return laniApplyMaterialChrome(
    base,
    dark: dark,
    fontFamily: family,
    fontFamilyFallback: fallback,
    primary: brandPrimary,
  );
}

/// Material 3 chrome merged with Lani Ocean (or active brand).
///
/// Call on a [ThemeData] that already has [ThemeData.useMaterial3] == true
/// and a Lani [ColorScheme]. Screens keep composing kit widgets — this makes
/// leftover Material look on-brand.
ThemeData laniApplyMaterialChrome(
  ThemeData base, {
  bool dark = false,
  String? fontFamily,
  List<String>? fontFamilyFallback,
  Color? primary,
}) {
  final brandPrimary = primary ?? LaniBrandTokens.primary;
  final scheme = dark
      ? LaniM3.dark(seed: brandPrimary)
      : LaniM3.light(seed: brandPrimary);

  final radius = BorderRadius.circular(LaniM3.radiusSm);
  // Cards/sheets = surfaceContainerLowest (M3 white/lowest); page = surface.
  final surface = scheme.surfaceContainerLowest;
  final ink = scheme.onSurface;
  final muted = scheme.onSurfaceVariant;
  final canvas = scheme.surface;
  // Fields/search = surfaceContainerHighest (= white, lighter than canvas).
  final fieldFill = scheme.surfaceContainerHighest;
  // Selected pills (nav/rail/tabs/chips) — exact M3 secondaryContainer.
  final selectedPill = scheme.secondaryContainer;
  final onSelectedPill = scheme.onSecondaryContainer;

  final family = (fontFamily == null || fontFamily.isEmpty)
      ? LaniUiFont.nunito.packageFamily
      : fontFamily;
  final fallback =
      fontFamilyFallback ?? LaniUiFont.fallbacksForFamily(family);

  TextStyle type({
    Color? color,
    FontWeight weight = FontWeight.w700,
    double size = 14,
    double? height,
    double? letterSpacing,
  }) =>
      TextStyle(
        color: color,
        fontWeight: weight,
        fontSize: size,
        height: height,
        letterSpacing: letterSpacing,
        fontFamily: family,
        fontFamilyFallback: fallback,
      );

  // M3 type scale (Material 3 Expressive-friendly sizes) on Lani ink.
  final textTheme = Typography.material2021(platform: TargetPlatform.android)
      .black
      .apply(
        fontFamily: family,
        fontFamilyFallback: fallback,
        bodyColor: ink,
        displayColor: ink,
      )
      .copyWith(
        displayLarge: type(color: ink, weight: FontWeight.w800, size: 57),
        displayMedium: type(color: ink, weight: FontWeight.w800, size: 45),
        displaySmall: type(color: ink, weight: FontWeight.w800, size: 36),
        headlineLarge: type(color: ink, weight: FontWeight.w800, size: 32),
        headlineMedium: type(color: ink, weight: FontWeight.w800, size: 28),
        headlineSmall: type(color: ink, weight: FontWeight.w800, size: 24),
        titleLarge: type(color: ink, weight: FontWeight.w800, size: 22),
        titleMedium: type(color: ink, weight: FontWeight.w700, size: 16),
        titleSmall: type(color: ink, weight: FontWeight.w700, size: 14),
        bodyLarge: type(color: ink, weight: FontWeight.w500, size: 16),
        bodyMedium: type(color: ink, weight: FontWeight.w500, size: 14),
        bodySmall: type(color: muted, weight: FontWeight.w500, size: 12),
        labelLarge: type(color: ink, weight: FontWeight.w700, size: 14),
        labelMedium: type(color: ink, weight: FontWeight.w600, size: 12),
        labelSmall: type(color: muted, weight: FontWeight.w600, size: 11),
      );

  // Soft fill only — never outline rings (DoD). Kit fields also force none.
  OutlineInputBorder border([Color? color, double width = 1]) =>
      OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide.none,
      );

  final input = InputDecorationTheme(
    filled: true,
    fillColor: fieldFill,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    hintStyle: type(color: muted, weight: FontWeight.w500),
    labelStyle: type(color: ink, weight: FontWeight.w600),
    floatingLabelStyle:
        type(color: brandPrimary, weight: FontWeight.w600, size: 13),
    border: border(),
    enabledBorder: border(),
    disabledBorder: border(),
    focusedBorder: border(),
    errorBorder: border(),
    focusedErrorBorder: border(),
  );

  final filled = FilledButton.styleFrom(
    backgroundColor: brandPrimary,
    foregroundColor: scheme.onPrimary,
    disabledBackgroundColor: brandPrimary.withValues(alpha: 0.4),
    disabledForegroundColor: scheme.onPrimary.withValues(alpha: 0.7),
    minimumSize: const Size(48, LaniSpace.buttonHeight),
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
    shape: const StadiumBorder(),
    elevation: 0,
    textStyle: type(weight: FontWeight.w700, size: 15),
  );

  // M3 filled tonal (secondaryContainer) — replaces outlined chrome.
  final outlined = OutlinedButton.styleFrom(
    foregroundColor: scheme.onSecondaryContainer,
    backgroundColor: scheme.secondaryContainer,
    minimumSize: const Size(48, LaniSpace.buttonHeight),
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
    side: BorderSide.none,
    shape: const StadiumBorder(),
    textStyle: type(color: scheme.onSecondaryContainer, weight: FontWeight.w700),
    elevation: 0,
  );

  final elevated = ElevatedButton.styleFrom(
    backgroundColor: brandPrimary,
    foregroundColor: scheme.onPrimary,
    minimumSize: const Size(48, LaniSpace.buttonHeight),
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
    shape: const StadiumBorder(),
    elevation: 0,
    textStyle: type(),
  );

  final textBtn = TextButton.styleFrom(
    foregroundColor: brandPrimary,
    minimumSize: const Size(40, 40),
    textStyle: type(weight: FontWeight.w700),
  );

  return base.copyWith(
    colorScheme: scheme,
    textTheme: textTheme,
    primaryTextTheme: textTheme,
    scaffoldBackgroundColor: canvas,
    canvasColor: canvas,
    splashFactory: InkSparkle.splashFactory,
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    inputDecorationTheme: input,
    filledButtonTheme: FilledButtonThemeData(style: filled),
    elevatedButtonTheme: ElevatedButtonThemeData(style: elevated),
    outlinedButtonTheme: OutlinedButtonThemeData(style: outlined),
    textButtonTheme: TextButtonThemeData(style: textBtn),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      // m3.material.io/components/floating-action-button
      backgroundColor: brandPrimary,
      foregroundColor: scheme.onPrimary,
      elevation: 0,
      highlightElevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      disabledElevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LaniM3.radiusMd),
      ),
      extendedSizeConstraints: const BoxConstraints(minHeight: 56),
      largeSizeConstraints: const BoxConstraints.tightFor(width: 96, height: 96),
      smallSizeConstraints: const BoxConstraints.tightFor(width: 40, height: 40),
    ),
    cardTheme: CardThemeData(
      // m3.material.io/components/cards — filled card, soft lift, no outline.
      color: surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LaniM3.radiusMd),
      ),
      clipBehavior: Clip.antiAlias,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
    ),
    dialogTheme: DialogThemeData(
      // m3.material.io/components/dialogs — extraLarge (28) corners, soft fill.
      backgroundColor: surface,
      elevation: 0,
      shadowColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LaniM3.radiusLg),
      ),
      surfaceTintColor: Colors.transparent,
      alignment: Alignment.center,
      actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      titleTextStyle: type(color: ink, weight: FontWeight.w800, size: 24),
      contentTextStyle: type(color: muted, weight: FontWeight.w500, size: 14),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      // m3.material.io/components/bottom-sheets — 28 top corners, soft surface.
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      modalElevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      showDragHandle: true,
      dragHandleColor: scheme.onSurfaceVariant.withValues(alpha: 0.4),
      dragHandleSize: const Size(32, 4),
    ),
    drawerTheme: DrawerThemeData(
      // m3.material.io/components/navigation-drawer — soft surface, no outline.
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shadowColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(16)),
      ),
    ),
    navigationDrawerTheme: NavigationDrawerThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      indicatorColor: selectedPill,
      indicatorShape: const StadiumBorder(),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return type(
          color: selected ? onSelectedPill : ink,
          weight: selected ? FontWeight.w700 : FontWeight.w600,
          size: 14,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          color: selected ? onSelectedPill : muted,
          size: 24,
        );
      }),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? scheme.inverseSurface : LaniOcean.ink2,
      contentTextStyle: type(color: scheme.onInverseSurface, size: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LaniM3.radiusSm),
      ),
      elevation: 0,
    ),
    navigationBarTheme: NavigationBarThemeData(
      // m3.material.io/components/navigation-bar — soft secondaryContainer pill.
      backgroundColor: canvas,
      indicatorColor: selectedPill,
      indicatorShape: const StadiumBorder(),
      elevation: 0,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      height: 80,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return type(
          color: selected ? onSelectedPill : muted,
          weight: selected ? FontWeight.w700 : FontWeight.w600,
          size: 12,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          color: selected ? onSelectedPill : muted,
          size: 24,
        );
      }),
    ),
    navigationRailTheme: NavigationRailThemeData(
      // m3.material.io/components/navigation-rail — soft selected pill.
      backgroundColor: canvas,
      indicatorColor: selectedPill,
      indicatorShape: const StadiumBorder(),
      selectedIconTheme: IconThemeData(color: onSelectedPill, size: 24),
      unselectedIconTheme: IconThemeData(color: muted, size: 24),
      selectedLabelTextStyle:
          type(color: onSelectedPill, weight: FontWeight.w700, size: 12),
      unselectedLabelTextStyle:
          type(color: muted, weight: FontWeight.w600, size: 12),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: canvas,
      foregroundColor: ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: true,
      titleTextStyle: type(color: ink, weight: FontWeight.w800, size: 18),
    ),
    dividerTheme: DividerThemeData(
      color: LaniOcean.mutedSoft.withValues(alpha: 0.35),
      thickness: 1,
      space: 1,
    ),
    listTileTheme: ListTileThemeData(
      // m3.material.io/components/lists — soft container, no outline.
      iconColor: brandPrimary,
      textColor: ink,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LaniM3.radiusSm),
      ),
      minVerticalPadding: 12,
      tileColor: Colors.transparent,
      selectedTileColor: selectedPill,
      selectedColor: onSelectedPill,
    ),
    searchBarTheme: SearchBarThemeData(
      // m3.material.io/components/search — full-round soft surface fill.
      backgroundColor: WidgetStateProperty.all(surface),
      elevation: WidgetStateProperty.all(0),
      shadowColor: WidgetStateProperty.all(Colors.transparent),
      overlayColor: WidgetStateProperty.all(
        selectedPill.withValues(alpha: 0.35),
      ),
      shape: WidgetStateProperty.all(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(LaniM3.radiusFull),
        ),
      ),
      padding: WidgetStateProperty.all(
        const EdgeInsets.symmetric(horizontal: 16),
      ),
      hintStyle: WidgetStateProperty.all(
        type(color: muted, weight: FontWeight.w500, size: 15),
      ),
      textStyle: WidgetStateProperty.all(
        type(color: ink, weight: FontWeight.w600, size: 15),
      ),
    ),
    searchViewTheme: SearchViewThemeData(
      // m3.material.io/components/search — full-screen / docked search view.
      backgroundColor: canvas,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      headerHintStyle: type(color: muted, weight: FontWeight.w500, size: 16),
      headerTextStyle: type(color: ink, weight: FontWeight.w600, size: 16),
      dividerColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LaniM3.radiusLg),
      ),
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      // m3.material.io/components/menus — soft surface menu, no outline.
      inputDecorationTheme: input,
      menuStyle: MenuStyle(
        backgroundColor: WidgetStateProperty.all(surface),
        elevation: WidgetStateProperty.all(0),
        shadowColor: WidgetStateProperty.all(Colors.transparent),
        shape: WidgetStateProperty.all(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(LaniM3.radiusMd),
          ),
        ),
      ),
      textStyle: type(color: ink, weight: FontWeight.w600, size: 14),
    ),
    menuButtonTheme: MenuButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((s) {
          if (s.contains(WidgetState.selected)) return selectedPill;
          return Colors.transparent;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((s) {
          if (s.contains(WidgetState.selected)) return onSelectedPill;
          return ink;
        }),
        shape: WidgetStateProperty.all(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(LaniM3.radiusSm),
          ),
        ),
        textStyle: WidgetStateProperty.all(
          type(weight: FontWeight.w600, size: 14),
        ),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: brandPrimary,
      linearTrackColor: brandPrimary.withValues(alpha: 0.12),
      circularTrackColor: brandPrimary.withValues(alpha: 0.12),
      // M3 Expressive (m3.material.io) — gapped track stop indicator.
      year2023: false,
      trackGap: 4,
      linearMinHeight: 4,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: LaniSlidePageTransitionsBuilder(),
        TargetPlatform.iOS: LaniSlidePageTransitionsBuilder(),
        TargetPlatform.macOS: LaniSlidePageTransitionsBuilder(),
        TargetPlatform.windows: LaniSlidePageTransitionsBuilder(),
        TargetPlatform.linux: LaniSlidePageTransitionsBuilder(),
        TargetPlatform.fuchsia: LaniSlidePageTransitionsBuilder(),
      },
    ),
    chipTheme: ChipThemeData(
      // m3.material.io/components/chips — soft fill, stadium, no outline.
      shape: const StadiumBorder(),
      side: BorderSide.none,
      selectedColor: selectedPill,
      backgroundColor: scheme.surfaceContainerHighest,
      disabledColor: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
      checkmarkColor: onSelectedPill,
      deleteIconColor: muted,
      labelStyle: type(color: ink, weight: FontWeight.w600, size: 14),
      secondaryLabelStyle: type(color: onSelectedPill, size: 14),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
      labelPadding: const EdgeInsets.symmetric(horizontal: 8),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      pressElevation: 0,
      showCheckmark: true,
      iconTheme: IconThemeData(color: onSelectedPill, size: 18),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.selected)) return scheme.onPrimary;
        return surface;
      }),
      trackColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.selected)) return brandPrimary;
        return scheme.surfaceContainerHighest;
      }),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.selected)) return brandPrimary;
        return scheme.surfaceContainerHighest;
      }),
      checkColor: WidgetStateProperty.all(scheme.onPrimary),
      side: BorderSide.none,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.selected)) return brandPrimary;
        return scheme.surfaceContainerHighest;
      }),
    ),
    // M3 Expressive (m3.material.io/components/sliders) — thick gapped
    // track + vertical handle thumb. year2023:false opts into post-2023
    // Material 3 Expressive defaults (HandleThumbShape / GappedTrack).
    sliderTheme: SliderThemeData(
      year2023: false,
      trackHeight: 16,
      trackGap: 6,
      activeTrackColor: brandPrimary,
      inactiveTrackColor: scheme.secondaryContainer,
      secondaryActiveTrackColor: brandPrimary.withValues(alpha: 0.54),
      disabledActiveTrackColor: ink.withValues(alpha: 0.38),
      disabledInactiveTrackColor: ink.withValues(alpha: 0.12),
      thumbColor: brandPrimary,
      disabledThumbColor: ink.withValues(alpha: 0.38),
      overlayColor: brandPrimary.withValues(alpha: 0.12),
      activeTickMarkColor: scheme.onPrimary,
      inactiveTickMarkColor: scheme.onSecondaryContainer,
      valueIndicatorColor: scheme.inverseSurface,
      valueIndicatorTextStyle: type(
        color: scheme.onInverseSurface,
        weight: FontWeight.w700,
        size: 14,
      ),
      showValueIndicator: ShowValueIndicator.onDrag,
      thumbShape: const HandleThumbShape(),
      trackShape: const GappedSliderTrackShape(),
      overlayShape: const RoundSliderOverlayShape(),
      tickMarkShape: const RoundSliderTickMarkShape(tickMarkRadius: 2),
      valueIndicatorShape: const RoundedRectSliderValueIndicatorShape(),
      rangeThumbShape: const HandleRangeSliderThumbShape(),
      rangeTrackShape: const GappedRangeSliderTrackShape(),
      rangeTickMarkShape:
          const RoundRangeSliderTickMarkShape(tickMarkRadius: 2),
      rangeValueIndicatorShape:
          const RoundedRectRangeSliderValueIndicatorShape(),
      thumbSize: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.pressed) ||
            states.contains(WidgetState.focused)) {
          return const Size(2, 44);
        }
        return const Size(4, 44);
      }),
      padding: EdgeInsets.zero,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      // m3.material.io/components/segmented-buttons — soft selected pill.
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((s) {
          if (s.contains(WidgetState.selected)) return selectedPill;
          return scheme.surfaceContainerHighest;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((s) {
          if (s.contains(WidgetState.selected)) return onSelectedPill;
          return ink;
        }),
        side: WidgetStateProperty.all(BorderSide.none),
        shape: WidgetStateProperty.all(const StadiumBorder()),
        textStyle: WidgetStateProperty.all(
          type(weight: FontWeight.w700, size: 13),
        ),
        padding: WidgetStateProperty.all(
          const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        ),
      ),
    ),
    badgeTheme: BadgeThemeData(
      backgroundColor: scheme.error,
      textColor: scheme.onError,
      smallSize: 8,
      largeSize: 18,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      textStyle: type(color: scheme.onError, weight: FontWeight.w800, size: 11),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: brandPrimary,
        minimumSize: const Size(48, 48),
        shape: const CircleBorder(),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      // m3.material.io tabs — soft secondaryContainer pill (not underline).
      indicatorColor: selectedPill,
      indicator: BoxDecoration(
        color: selectedPill,
        borderRadius: BorderRadius.circular(LaniM3.radiusFull),
      ),
      indicatorSize: TabBarIndicatorSize.tab,
      labelColor: onSelectedPill,
      unselectedLabelColor: muted,
      dividerColor: Colors.transparent,
      labelStyle: type(weight: FontWeight.w800, size: 14),
      unselectedLabelStyle: type(weight: FontWeight.w600, size: 14),
      overlayColor: WidgetStateProperty.all(
        selectedPill.withValues(alpha: 0.24),
      ),
    ),
    menuTheme: MenuThemeData(
      // m3.material.io/components/menus — soft surface, no outline/elevation.
      style: MenuStyle(
        backgroundColor: WidgetStateProperty.all(surface),
        elevation: WidgetStateProperty.all(0),
        shadowColor: WidgetStateProperty.all(Colors.transparent),
        surfaceTintColor: WidgetStateProperty.all(Colors.transparent),
        shape: WidgetStateProperty.all(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(LaniM3.radiusMd),
          ),
        ),
        padding: WidgetStateProperty.all(
          const EdgeInsets.symmetric(vertical: 8),
        ),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: surface,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LaniM3.radiusMd),
      ),
      textStyle: type(color: ink, weight: FontWeight.w600, size: 14),
      labelTextStyle: WidgetStateProperty.all(
        type(color: ink, weight: FontWeight.w600, size: 14),
      ),
    ),
    datePickerTheme: DatePickerThemeData(
      // m3.material.io/components/date-pickers — soft dialog, filled selection.
      backgroundColor: surface,
      headerBackgroundColor: brandPrimary,
      headerForegroundColor: scheme.onPrimary,
      headerHeadlineStyle: type(
        color: scheme.onPrimary,
        weight: FontWeight.w800,
        size: 32,
      ),
      headerHelpStyle: type(
        color: scheme.onPrimary,
        weight: FontWeight.w600,
        size: 14,
      ),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shadowColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LaniM3.radiusLg),
      ),
      dayBackgroundColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.selected)) return brandPrimary;
        return null;
      }),
      dayForegroundColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.selected)) return scheme.onPrimary;
        if (s.contains(WidgetState.disabled)) {
          return ink.withValues(alpha: 0.38);
        }
        return ink;
      }),
      dayShape: WidgetStateProperty.all(const CircleBorder()),
      todayForegroundColor: WidgetStateProperty.all(brandPrimary),
      todayBackgroundColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.selected)) return brandPrimary;
        return selectedPill;
      }),
      todayBorder: BorderSide.none,
      weekdayStyle: type(color: muted, weight: FontWeight.w600, size: 12),
      yearBackgroundColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.selected)) return brandPrimary;
        return null;
      }),
      yearForegroundColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.selected)) return scheme.onPrimary;
        return ink;
      }),
      rangeSelectionBackgroundColor: selectedPill,
      rangeSelectionOverlayColor: WidgetStateProperty.all(
        selectedPill.withValues(alpha: 0.24),
      ),
      dividerColor: Colors.transparent,
    ),
    timePickerTheme: TimePickerThemeData(
      // m3.material.io/components/time-pickers — soft dial + container chips.
      backgroundColor: surface,
      elevation: 0,
      dialBackgroundColor: scheme.surfaceContainerHighest,
      dialHandColor: brandPrimary,
      dialTextColor: ink,
      hourMinuteColor: scheme.secondaryContainer,
      hourMinuteTextColor: scheme.onSecondaryContainer,
      hourMinuteShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LaniM3.radiusSm),
      ),
      dayPeriodColor: scheme.secondaryContainer,
      dayPeriodTextColor: scheme.onSecondaryContainer,
      dayPeriodShape: const StadiumBorder(),
      dayPeriodBorderSide: BorderSide.none,
      entryModeIconColor: brandPrimary,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LaniM3.radiusLg),
      ),
    ),
  );
}

/// Soft Lani scroll behavior — attach on [MaterialApp.scrollBehavior].
ScrollBehavior get laniScrollBehavior => const LaniScrollBehavior();
