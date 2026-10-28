import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/widgets/native_glass/lani_liquid_glass_gate.dart';
import 'package:lanicenter/widgets/native_glass/liquid_glass_channel.dart';
import 'package:lanicenter/widgets/shell/lani_fab_nav.dart';

/// Shell bottom nav.
///
/// - **iOS 26+:** SwiftUI Liquid Glass capsule overlay above Flutter.
/// - **Android / older iOS:** Material 3 [LaniFabNav].
class NativeGlassTabBar extends StatelessWidget {
  const NativeGlassTabBar({
    super.key,
    required this.selectedIndex,
    required this.cartCount,
    required this.labels,
    required this.onSelect,
    this.wishlistCount = 0,
    this.accentColor = LaniOcean.primary,
    this.classified = false,
    this.forceFlutterFallback = false,
  });

  final int selectedIndex;
  final int cartCount;
  final int wishlistCount;
  final LaniFabNavLabels labels;
  final ValueChanged<int> onSelect;
  final Color accentColor;
  final bool classified;
  final bool forceFlutterFallback;

  static const double barHeight = 64;
  static const double sideInset = 16;

  static double systemBottomInset(BuildContext context) =>
      LaniFabNav.systemBottomInset(context);

  static double statusTopInset(BuildContext context) =>
      LaniFabNav.statusTopInset(context);

  /// Space reserved for the SwiftUI glass dock + home indicator.
  static double reservedHeight(BuildContext context) =>
      barHeight + systemBottomInset(context) + 4;

  static double contentBottomPadding(BuildContext context) =>
      reservedHeight(context) + 8;

  static double dockTopFromBottom(BuildContext context) =>
      reservedHeight(context);

  bool get _useNativeSwiftUi {
    if (forceFlutterFallback || kIsWeb) return false;
    try {
      if (!Platform.isIOS) return false;
    } catch (_) {
      return false;
    }
    return LaniLiquidGlassGate.useRealAppleGlass;
  }

  @override
  Widget build(BuildContext context) {
    if (_useNativeSwiftUi) {
      return _SwiftUiGlassTabBarOverlay(
        selectedIndex: selectedIndex,
        cartCount: cartCount,
        wishlistCount: wishlistCount,
        labels: labels,
        onSelect: onSelect,
        accentColor: accentColor,
        classified: classified,
      );
    }
    return LaniFabNav(
      selectedIndex: selectedIndex,
      cartCount: cartCount,
      wishlistCount: wishlistCount,
      labels: labels,
      onSelect: onSelect,
      accentColor: accentColor,
      classified: classified,
    );
  }
}

/// Transparent layout spacer; real glass paints in a native overlay.
class _SwiftUiGlassTabBarOverlay extends StatefulWidget {
  const _SwiftUiGlassTabBarOverlay({
    required this.selectedIndex,
    required this.cartCount,
    required this.wishlistCount,
    required this.labels,
    required this.onSelect,
    required this.accentColor,
    required this.classified,
  });

  final int selectedIndex;
  final int cartCount;
  final int wishlistCount;
  final LaniFabNavLabels labels;
  final ValueChanged<int> onSelect;
  final Color accentColor;
  final bool classified;

  @override
  State<_SwiftUiGlassTabBarOverlay> createState() =>
      _SwiftUiGlassTabBarOverlayState();
}

class _SwiftUiGlassTabBarOverlayState extends State<_SwiftUiGlassTabBarOverlay> {
  Brightness? _syncedBrightness;
  Timer? _updateDebounce;

  List<String> get _labelList {
    final l = widget.labels;
    if (widget.classified) {
      return [l.home, l.videos, l.sell, l.wishlist, l.profile];
    }
    return [l.home, l.categories, l.deals, l.cart, l.profile];
  }

  List<int> get _badges {
    if (widget.classified) {
      return [0, 0, 0, widget.wishlistCount, 0];
    }
    return [0, 0, 0, widget.cartCount, 0];
  }

  int get _accentArgb {
    final c = widget.accentColor;
    return ((c.a * 255).round() << 24) |
        ((c.r * 255).round() << 16) |
        ((c.g * 255).round() << 8) |
        (c.b * 255).round();
  }

  Map<String, Object?> _params(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return {
      'selectedIndex': widget.selectedIndex,
      'labels': _labelList,
      'badges': _badges,
      'accent': _accentArgb,
      'rtl': Directionality.of(context) == TextDirection.rtl,
      'classified': widget.classified,
      // Sync SwiftUI glass materials with Flutter (not phone system alone).
      'brightness': brightness == Brightness.dark ? 'dark' : 'light',
      'dark': brightness == Brightness.dark,
    };
  }

  @override
  void initState() {
    super.initState();
    LiquidGlassChannel.bindTabSelectHandler((i) {
      HapticFeedback.selectionClick();
      widget.onSelect(i);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncedBrightness = Theme.of(context).brightness;
      LiquidGlassChannel.showTabBarOverlay(_params(context));
    });
  }

  void _scheduleOverlayUpdate() {
    _updateDebounce?.cancel();
    _updateDebounce = Timer(const Duration(milliseconds: 80), () {
      if (!mounted) return;
      LiquidGlassChannel.updateTabBarOverlay(_params(context));
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final b = Theme.of(context).brightness;
    if (_syncedBrightness != null && _syncedBrightness != b) {
      _syncedBrightness = b;
      _scheduleOverlayUpdate();
    }
  }

  @override
  void didUpdateWidget(covariant _SwiftUiGlassTabBarOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    LiquidGlassChannel.bindTabSelectHandler((i) {
      HapticFeedback.selectionClick();
      widget.onSelect(i);
    });
    _scheduleOverlayUpdate();
  }

  @override
  void dispose() {
    _updateDebounce?.cancel();
    LiquidGlassChannel.hideTabBarOverlay();
    LiquidGlassChannel.bindTabSelectHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = NativeGlassTabBar.systemBottomInset(context);
    // Spacer only — SwiftUI glass overlay draws the real dock.
    return SizedBox(height: NativeGlassTabBar.barHeight + bottom + 4);
  }
}
