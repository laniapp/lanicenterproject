import 'dart:io' show Platform;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show BuildContext, Theme;
import 'package:flutter/services.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/widgets/living_canvas.dart';
import 'package:lanicenter/widgets/native_glass/lani_liquid_glass_gate.dart';

Decoration _solidFill(
  BuildContext context, {
  required BorderRadius radius,
  bool circle = false,
}) {
  // White chrome — lighter than page canvas grey (matches search fields).
  return BoxDecoration(
    shape: circle ? BoxShape.circle : BoxShape.rectangle,
    borderRadius: circle ? null : radius,
    color: Theme.of(context).colorScheme.surfaceContainerLowest,
    boxShadow: LaniSurfaces.elevationSoft,
  );
}

/// Circular control — real Apple glass on iOS 26+ when [symbol] is set;
/// otherwise solid Lani (Android / older iOS). No BackdropFilter fakes.
class NativeGlassIconButton extends StatelessWidget {
  const NativeGlassIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.active = false,
    this.activeColor,
    this.iconWidget,
    this.symbol,
    this.size = 44,
  });

  final IconData icon;
  final Widget? iconWidget;
  final VoidCallback onTap;
  final bool active;
  final Color? activeColor;
  final String? symbol;
  final double size;

  bool get _iosNative {
    if (kIsWeb || symbol == null) return false;
    try {
      if (!Platform.isIOS) return false;
    } catch (_) {
      return false;
    }
    return LaniLiquidGlassGate.useRealAppleGlass;
  }

  @override
  Widget build(BuildContext context) {
    if (_iosNative) {
      return _IosNativeGlassIconButton(
        symbol: symbol!,
        active: active,
        size: size,
        onTap: onTap,
      );
    }

    final tint = activeColor ?? Theme.of(context).colorScheme.error;
    final glyph =
        iconWidget ??
        Icon(
          icon,
          size: size * 0.48,
          color: active ? tint : Theme.of(context).colorScheme.onSurface,
        );

    return SizedBox(
      width: size,
      height: size,
      child: LaniLiquidPress(
        onTap: onTap,
        pressedScale: 0.90,
        child: DecoratedBox(
          decoration: _solidFill(
            context,
            radius: BorderRadius.circular(999),
            circle: true,
          ),
          child: Center(child: glyph),
        ),
      ),
    );
  }
}

class _IosNativeGlassIconButton extends StatefulWidget {
  const _IosNativeGlassIconButton({
    required this.symbol,
    required this.active,
    required this.size,
    required this.onTap,
  });

  final String symbol;
  final bool active;
  final double size;
  final VoidCallback onTap;

  @override
  State<_IosNativeGlassIconButton> createState() =>
      _IosNativeGlassIconButtonState();
}

class _IosNativeGlassIconButtonState extends State<_IosNativeGlassIconButton> {
  MethodChannel? _channel;

  @override
  void didUpdateWidget(covariant _IosNativeGlassIconButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.symbol != widget.symbol ||
        oldWidget.active != widget.active) {
      _channel?.invokeMethod<void>('update', {
        'symbol': widget.symbol,
        'active': widget.active,
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: UiKitView(
        viewType: 'com.lanicenter.app/glass_icon_button',
        creationParams: {'symbol': widget.symbol, 'active': widget.active},
        creationParamsCodec: const StandardMessageCodec(),
        onPlatformViewCreated: (id) {
          _channel = MethodChannel('com.lanicenter.app/liquid_glass_icon_$id');
          _channel!.setMethodCallHandler((call) async {
            if (call.method == 'onTap') widget.onTap();
          });
        },
      ),
    );
  }
}

/// Grouped solid action pill (Android / fallback). No BackdropFilter.
class LaniFrostActionPill extends StatelessWidget {
  const LaniFrostActionPill({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: _solidFill(context, radius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
        child: Row(mainAxisSize: MainAxisSize.min, children: children),
      ),
    );
  }
}

/// CTA dock — live Ocean wash, not a white slab matching the sheet.
/// Primary button stays Ocean.
class LaniFrostBuyBar extends StatelessWidget {
  const LaniFrostBuyBar({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return ClipRect(
      child: Stack(
        children: [
          const Positioned.fill(child: LaniLivingCanvas(vivid: true)),
          Padding(
            padding: EdgeInsets.fromLTRB(14, 10, 14, 10 + bottom),
            child: SizedBox(width: double.infinity, child: child),
          ),
        ],
      ),
    );
  }
}
