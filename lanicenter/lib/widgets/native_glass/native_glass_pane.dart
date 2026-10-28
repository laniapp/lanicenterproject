import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lanicenter/widgets/native_glass/lani_liquid_glass_gate.dart';

/// iOS SwiftUI Liquid Glass pane (circle / capsule / rounded).
///
/// Use for chrome wells (category circles, icon wells). Content drawn in
/// Flutter should sit *above* this pane in a [Stack], or pass [symbol] for a
/// native SF Symbol glyph.
class NativeGlassPane extends StatelessWidget {
  const NativeGlassPane({
    super.key,
    required this.child,
    this.onTap,
    this.shape = NativeGlassPaneShape.rounded,
    this.cornerRadius = 20,
    this.symbol,
    this.tint,
    this.interactive = true,
    this.width,
    this.height,
  });

  final Widget child;
  final VoidCallback? onTap;
  final NativeGlassPaneShape shape;
  final double cornerRadius;
  final String? symbol;
  final Color? tint;
  final bool interactive;
  final double? width;
  final double? height;

  bool get _iosNative {
    if (kIsWeb) return false;
    try {
      if (!Platform.isIOS) return false;
    } catch (_) {
      return false;
    }
    return LaniLiquidGlassGate.useRealAppleGlass;
  }

  @override
  Widget build(BuildContext context) {
    if (!_iosNative) return child;
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Native glass is hit-through unless it owns an SF Symbol button.
          IgnorePointer(
            ignoring: symbol == null,
            child: _IosNativeGlassPane(
              shape: shape,
              cornerRadius: cornerRadius,
              symbol: symbol,
              tint: tint,
              interactive: interactive,
              onTap: onTap,
            ),
          ),
          // Flutter content (labels, hearts, images) receives taps above glass.
          if (symbol == null) child,
        ],
      ),
    );
  }
}

enum NativeGlassPaneShape { circle, capsule, rounded }

class _IosNativeGlassPane extends StatefulWidget {
  const _IosNativeGlassPane({
    required this.shape,
    required this.cornerRadius,
    required this.interactive,
    this.symbol,
    this.tint,
    this.onTap,
  });

  final NativeGlassPaneShape shape;
  final double cornerRadius;
  final String? symbol;
  final Color? tint;
  final bool interactive;
  final VoidCallback? onTap;

  @override
  State<_IosNativeGlassPane> createState() => _IosNativeGlassPaneState();
}

class _IosNativeGlassPaneState extends State<_IosNativeGlassPane> {
  MethodChannel? _channel;

  int? get _tintArgb {
    final c = widget.tint;
    if (c == null) return null;
    return ((c.a * 255).round() << 24) |
        ((c.r * 255).round() << 16) |
        ((c.g * 255).round() << 8) |
        (c.b * 255).round();
  }

  Map<String, Object?> get _params => {
        'shape': switch (widget.shape) {
          NativeGlassPaneShape.circle => 'circle',
          NativeGlassPaneShape.capsule => 'capsule',
          NativeGlassPaneShape.rounded => 'rounded',
        },
        'cornerRadius': widget.cornerRadius,
        'symbol': widget.symbol,
        'tint': _tintArgb,
        'interactive': widget.interactive,
      };

  @override
  void didUpdateWidget(covariant _IosNativeGlassPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    _channel?.invokeMethod<void>('update', _params);
  }

  @override
  Widget build(BuildContext context) {
    return UiKitView(
      viewType: 'com.lanicenter.app/glass_pane',
      creationParams: _params,
      creationParamsCodec: const StandardMessageCodec(),
      onPlatformViewCreated: (id) {
        _channel = MethodChannel('com.lanicenter.app/liquid_glass_pane_$id');
        _channel!.setMethodCallHandler((call) async {
          if (call.method == 'onTap') widget.onTap?.call();
        });
      },
    );
  }
}
