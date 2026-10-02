import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lani_kyant_glass/src/gate.dart';

/// Android Kyant [LiquidButton] — Activity decor overlay (not PlatformView).
///
/// Matches LiquidGlassApp Buttons destination (clear / surface / tinted).
class NativeGlassButton extends StatefulWidget {
  const NativeGlassButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.tint,
    this.variant = NativeGlassButtonVariant.tinted,
    this.height = 48,
    this.forceFlutterFallback = false,
  });

  final String label;
  final VoidCallback onPressed;
  final Color? tint;
  final NativeGlassButtonVariant variant;
  final double height;
  final bool forceFlutterFallback;

  @override
  State<NativeGlassButton> createState() => _NativeGlassButtonState();
}

enum NativeGlassButtonVariant { clear, surface, tinted }

class _NativeGlassButtonState extends State<NativeGlassButton> {
  static const _overlay = MethodChannel('com.lanicenter.glass/button_overlay');
  static final Map<String, VoidCallback> _handlers = {};
  static bool _handlerBound = false;

  late final String _id =
      'btn_${identityHashCode(this)}_${DateTime.now().microsecondsSinceEpoch}';

  bool get _useAndroid {
    if (widget.forceFlutterFallback || kIsWeb) return false;
    try {
      return Platform.isAndroid && LaniLiquidGlassGate.useNativeKyant;
    } catch (_) {
      return false;
    }
  }

  static void _ensureHandler() {
    if (_handlerBound) return;
    _handlerBound = true;
    _overlay.setMethodCallHandler((call) async {
      if (call.method == 'onClick') {
        final id = (call.arguments as Map?)?['id']?.toString();
        if (id != null) _handlers[id]?.call();
      }
    });
  }

  @override
  void initState() {
    super.initState();
    if (_useAndroid) {
      _ensureHandler();
      _handlers[_id] = widget.onPressed;
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncOverlay());
    }
  }

  @override
  void didUpdateWidget(covariant NativeGlassButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_useAndroid) {
      _handlers[_id] = widget.onPressed;
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncOverlay());
    }
  }

  @override
  void dispose() {
    if (_useAndroid) {
      _handlers.remove(_id);
      _overlay.invokeMethod('remove', {'id': _id});
    }
    super.dispose();
  }

  Future<void> _syncOverlay() async {
    if (!mounted || !_useAndroid) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) return;
    final origin = box.localToGlobal(Offset.zero);
    final size = box.size;
    if (size.width < 8 || size.height < 8) return;
    await _overlay.invokeMethod('upsert', {
      'id': _id,
      'label': widget.label,
      'variant': widget.variant.name,
      if (widget.tint != null) 'tint': widget.tint!.toARGB32(),
      'left': origin.dx,
      'top': origin.dy,
      'width': size.width,
      'height': size.height,
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_useAndroid) {
      return SizedBox(
        height: widget.height,
        child: FilledButton(
          onPressed: widget.onPressed,
          style: widget.tint == null
              ? null
              : FilledButton.styleFrom(backgroundColor: widget.tint),
          child: Text(widget.label),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final screenW = MediaQuery.sizeOf(context).width;
        final maxW = constraints.maxWidth;
        final width = maxW.isFinite && maxW > 0
            ? maxW
            : math.min(screenW - 32, 360.0);
        // Transparent placeholder — real Kyant LiquidButton is the Activity overlay.
        return NotificationListener<ScrollNotification>(
          onNotification: (_) {
            WidgetsBinding.instance.addPostFrameCallback((_) => _syncOverlay());
            return false;
          },
          child: SizedBox(
            width: width.clamp(96.0, screenW),
            height: widget.height,
            child: const ColoredBox(color: Color(0x00000000)),
          ),
        );
      },
    );
  }
}
