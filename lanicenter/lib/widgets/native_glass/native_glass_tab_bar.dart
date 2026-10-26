import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/widgets/native_glass/lani_liquid_glass_gate.dart';
import 'package:lanicenter/widgets/shell/lani_fab_nav.dart';

/// Shell bottom nav.
///
/// - **iOS 26+:** SwiftUI Liquid Glass capsule via [UiKitView]
///   (`com.lanicenter.app/glass_tab_bar`).
/// - **Android / older iOS:** stock Material 3 [LaniFabNav] (`NavigationBar`).
///   Never Flutter shader / FakeGlass docks.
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

  static const double barHeight = 62;
  static const double sideInset = 16;

  static double systemBottomInset(BuildContext context) =>
      LaniFabNav.systemBottomInset(context);

  static double statusTopInset(BuildContext context) =>
      LaniFabNav.statusTopInset(context);

  static double reservedHeight(BuildContext context) =>
      barHeight + systemBottomInset(context) + 22;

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
      return _SwiftUiGlassTabBar(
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

class _SwiftUiGlassTabBar extends StatefulWidget {
  const _SwiftUiGlassTabBar({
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
  State<_SwiftUiGlassTabBar> createState() => _SwiftUiGlassTabBarState();
}

class _SwiftUiGlassTabBarState extends State<_SwiftUiGlassTabBar> {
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
    return ((c.a * 255).round() << 24) |
        ((c.r * 255).round() << 16) |
        ((c.g * 255).round() << 8) |
        (c.b * 255).round();
  }

  Map<String, Object?> _params(BuildContext context) => {
        'selectedIndex': widget.selectedIndex,
        'labels': _labelList,
        'badges': _badges,
        'accent': _accentArgb,
        'rtl': Directionality.of(context) == TextDirection.rtl,
      };

  @override
  void didUpdateWidget(covariant _SwiftUiGlassTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _channel?.invokeMethod<void>('update', _params(context));
  }

  @override
  Widget build(BuildContext context) {
    final bottom = NativeGlassTabBar.systemBottomInset(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, bottom + 8),
      child: SizedBox(
        height: NativeGlassTabBar.barHeight,
        child: UiKitView(
          viewType: 'com.lanicenter.app/glass_tab_bar',
          creationParams: _params(context),
          creationParamsCodec: const StandardMessageCodec(),
          onPlatformViewCreated: (id) {
            _channel =
                MethodChannel('com.lanicenter.app/liquid_glass_tab_$id');
            _channel!.setMethodCallHandler((call) async {
              if (call.method == 'onSelect') {
                final args = call.arguments;
                int? index;
                if (args is Map) {
                  final raw = args['index'];
                  if (raw is int) index = raw;
                  if (raw is num) index = raw.toInt();
                }
                if (index != null) {
                  HapticFeedback.selectionClick();
                  widget.onSelect(index);
                }
              }
            });
          },
        ),
      ),
    );
  }
}
