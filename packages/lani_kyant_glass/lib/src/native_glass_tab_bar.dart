import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lani_kyant_glass/src/gate.dart';

/// One tab entry for [NativeGlassTabBar].
class NativeGlassTabItem {
  const NativeGlassTabItem({
    required this.label,
    required this.iconKey,
    this.badge = 0,
  });

  final String label;

  /// Drawable key: home, grid, deals, cart, profile, play, plus, heart.
  final String iconKey;
  final int badge;
}

/// Bottom nav — Android: Kyant liquid-glass indicator via PlatformView.
/// Elsewhere: simple Material [NavigationBar] fallback (no app-local deps).
class NativeGlassTabBar extends StatefulWidget {
  const NativeGlassTabBar({
    super.key,
    required this.selectedIndex,
    required this.items,
    required this.onSelect,
    this.accentColor = const Color(0xFF2563EB),
    this.canvasColor = const Color(0xFFF2F4F7),
    this.forceFlutterFallback = false,
  });

  final int selectedIndex;
  final List<NativeGlassTabItem> items;
  final ValueChanged<int> onSelect;
  final Color accentColor;
  final Color canvasColor;
  final bool forceFlutterFallback;

  static const double barHeight = 64;
  static const double sideInset = 16;

  static double systemBottomInset(BuildContext context) {
    final view = View.maybeOf(context);
    if (view != null) {
      return view.viewPadding.bottom / view.devicePixelRatio;
    }
    return MediaQuery.viewPaddingOf(context).bottom;
  }

  static double reservedHeight(BuildContext context) {
    return barHeight + _bottomGap(context) + 8;
  }

  static double _bottomGap(BuildContext context) {
    return math.max(systemBottomInset(context), 10.0) + 12.0;
  }

  @override
  State<NativeGlassTabBar> createState() => _NativeGlassTabBarState();
}

class _NativeGlassTabBarState extends State<NativeGlassTabBar> {
  MethodChannel? _channel;

  bool get _useAndroidKyant {
    if (widget.forceFlutterFallback || kIsWeb) return false;
    try {
      return Platform.isAndroid && LaniLiquidGlassGate.useGlassChrome;
    } catch (_) {
      return false;
    }
  }

  Map<String, dynamic> get _androidParams {
    final items = widget.items;
    return {
      'selectedIndex': widget.selectedIndex.clamp(0, items.length - 1),
      'accent': widget.accentColor.toARGB32(),
      'canvas': widget.canvasColor.toARGB32(),
      'isLight': true,
      'isRtl': Directionality.of(context) == TextDirection.rtl,
      'labels': [for (final t in items) t.label],
      'icons': [for (final t in items) t.iconKey],
      'badges': [for (final t in items) t.badge],
    };
  }

  void _onAndroidCreated(int id) {
    _channel = MethodChannel('com.lanicenter.glass/tab_$id');
    _channel!.setMethodCallHandler((call) async {
      if (call.method == 'onSelect') {
        final idx = (call.arguments as Map?)?['index'] as int?;
        if (idx != null) widget.onSelect(idx);
      }
    });
    _channel!.invokeMethod('update', _androidParams);
  }

  @override
  void didUpdateWidget(covariant NativeGlassTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_channel != null &&
        (oldWidget.selectedIndex != widget.selectedIndex ||
            oldWidget.accentColor != widget.accentColor ||
            oldWidget.canvasColor != widget.canvasColor ||
            oldWidget.items != widget.items)) {
      _channel!.invokeMethod('update', _androidParams);
    }
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomPad = NativeGlassTabBar._bottomGap(context);

    if (_useAndroidKyant) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          NativeGlassTabBar.sideInset,
          0,
          NativeGlassTabBar.sideInset,
          bottomPad,
        ),
        child: SizedBox(
          height: NativeGlassTabBar.barHeight,
          child: AndroidView(
            viewType: 'com.lanicenter.glass/tab_bar',
            layoutDirection: Directionality.of(context),
            creationParams: _androidParams,
            creationParamsCodec: const StandardMessageCodec(),
            onPlatformViewCreated: _onAndroidCreated,
            gestureRecognizers: const {},
          ),
        ),
      );
    }

    final items = widget.items;
    final index = widget.selectedIndex.clamp(0, items.length - 1);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        NativeGlassTabBar.sideInset,
        8,
        NativeGlassTabBar.sideInset,
        bottomPad,
      ),
      child: SizedBox(
        height: NativeGlassTabBar.barHeight,
        child: Material(
          color: widget.canvasColor,
          borderRadius: BorderRadius.circular(32),
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => widget.onSelect(i),
                    borderRadius: BorderRadius.circular(32),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.circle,
                          size: 18,
                          color: i == index
                              ? widget.accentColor
                              : const Color(0xFF3C3C43).withValues(alpha: 0.55),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          items[i].label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight:
                                i == index ? FontWeight.w600 : FontWeight.w500,
                            color: i == index
                                ? widget.accentColor
                                : const Color(0xFF3C3C43)
                                    .withValues(alpha: 0.72),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
