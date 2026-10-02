import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lani_kyant_glass/src/gate.dart';

/// Android Kyant [LiquidSlider] PlatformView — bounded width/height only.
class NativeGlassSlider extends StatefulWidget {
  const NativeGlassSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 1,
    this.height = 40,
    this.forceFlutterFallback = false,
  });

  final double value;
  final ValueChanged<double> onChanged;
  final double min;
  final double max;
  final double height;
  final bool forceFlutterFallback;

  @override
  State<NativeGlassSlider> createState() => _NativeGlassSliderState();
}

class _NativeGlassSliderState extends State<NativeGlassSlider> {
  MethodChannel? _channel;

  bool get _useAndroid {
    if (widget.forceFlutterFallback || kIsWeb) return false;
    try {
      return Platform.isAndroid && LaniLiquidGlassGate.useNativeKyant;
    } catch (_) {
      return false;
    }
  }

  Map<String, dynamic> get _params => {
        'value': widget.value,
        'min': widget.min,
        'max': widget.max,
      };

  void _onCreated(int id) {
    _channel = MethodChannel('com.lanicenter.glass/slider_$id');
    _channel!.setMethodCallHandler((call) async {
      if (call.method == 'onChange') {
        final v = (call.arguments as Map?)?['value'];
        if (v is num) widget.onChanged(v.toDouble());
      }
    });
    _channel!.invokeMethod('update', _params);
  }

  @override
  void didUpdateWidget(covariant NativeGlassSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_channel != null &&
        (oldWidget.value != widget.value ||
            oldWidget.min != widget.min ||
            oldWidget.max != widget.max)) {
      _channel!.invokeMethod('update', _params);
    }
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_useAndroid) {
      return SizedBox(
        height: widget.height,
        child: Slider(
          value: widget.value.clamp(widget.min, widget.max),
          min: widget.min,
          max: widget.max,
          onChanged: widget.onChanged,
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final screenW = MediaQuery.sizeOf(context).width;
        final maxW = constraints.maxWidth;
        final width = maxW.isFinite && maxW > 0
            ? maxW
            : math.min(screenW - 32, 400.0);
        return SizedBox(
          width: width.clamp(120.0, screenW),
          height: widget.height,
          child: AndroidView(
            viewType: 'com.lanicenter.glass/slider',
            layoutDirection: Directionality.of(context),
            creationParams: _params,
            creationParamsCodec: const StandardMessageCodec(),
            onPlatformViewCreated: _onCreated,
            gestureRecognizers: const {},
          ),
        );
      },
    );
  }
}
