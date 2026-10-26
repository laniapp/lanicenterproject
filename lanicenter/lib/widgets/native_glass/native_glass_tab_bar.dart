import 'dart:io' show Platform;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/widgets/native_glass/lani_liquid_glass_gate.dart';
import 'package:lanicenter/widgets/shell/lani_fab_nav.dart';

/// Shell bottom nav.
///
/// - **iOS 26+ real Apple glass:** UiKitView → Runner `GlassTabBar` (`.glassEffect`).
/// - **Android / older iOS:** solid [LaniFabNav] (Material 3 / Lani design).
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

  static const double barHeight = LaniFabNav.barHeight;
  static const double sideInset = LaniFabNav.sideInset;

  static double systemBottomInset(BuildContext context) =>
      LaniFabNav.systemBottomInset(context);

  static double statusTopInset(BuildContext context) =>
      LaniFabNav.statusTopInset(context);

  static double reservedHeight(BuildContext context) =>
      LaniFabNav.reservedHeight(context);

  static double contentBottomPadding(BuildContext context) =>
      LaniFabNav.contentBottomPadding(context);

  static double dockTopFromBottom(BuildContext context) =>
      LaniFabNav.dockTopFromBottom(context);

  bool get _useIosNativeGlass {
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
    if (_useIosNativeGlass) {
      return _IosNativeGlassTabBar(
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

class _IosNativeGlassTabBar extends StatefulWidget {
  const _IosNativeGlassTabBar({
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
  State<_IosNativeGlassTabBar> createState() => _IosNativeGlassTabBarState();
}

class _IosNativeGlassTabBarState extends State<_IosNativeGlassTabBar> {
  MethodChannel? _channel;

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
    return c.toARGB32();
  }

  Map<String, Object?> get _creationParams => {
        'selectedIndex': widget.selectedIndex,
        'labels': _labelList,
        'badges': _badges,
        'accent': _accentArgb,
      };

  @override
  void didUpdateWidget(covariant _IosNativeGlassTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final ch = _channel;
    if (ch == null) return;
    if (oldWidget.selectedIndex != widget.selectedIndex ||
        oldWidget.cartCount != widget.cartCount ||
        oldWidget.wishlistCount != widget.wishlistCount ||
        oldWidget.accentColor != widget.accentColor ||
        oldWidget.classified != widget.classified) {
      ch.invokeMethod<void>('update', _creationParams);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = NativeGlassTabBar.systemBottomInset(context);
    // Keep the glass row at bar height. The home-indicator inset sits under
    // it so the UiKitView is not stretched across the safe area.
    final glass = SizedBox(
      height: NativeGlassTabBar.barHeight,
      child: UiKitView(
        viewType: 'com.lanicenter.app/glass_tab_bar',
        creationParams: _creationParams,
        creationParamsCodec: const StandardMessageCodec(),
        onPlatformViewCreated: (id) {
          _channel = MethodChannel('com.lanicenter.app/liquid_glass_tab_$id');
          _channel!.setMethodCallHandler((call) async {
            if (call.method == 'onSelect') {
              final args = call.arguments;
              int? index;
              if (args is Map) {
                final v = args['index'];
                if (v is int) index = v;
                if (v is num) index = v.toInt();
              }
              if (index != null) widget.onSelect(index);
            }
          });
        },
      ),
    );
    return SizedBox(
      height: NativeGlassTabBar.barHeight + bottom,
      width: double.infinity,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          glass,
          // Transparent home-indicator band so glass still reads as floating.
          if (bottom > 0)
            SizedBox(height: bottom, width: double.infinity),
        ],
      ),
    );
  }
}
