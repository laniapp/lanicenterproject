import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lani_kyant_glass/src/gate.dart';

/// Android Kyant [LiquidToggle] PlatformView — fixed 72×36 bounds.
class NativeGlassToggle extends StatefulWidget {
  const NativeGlassToggle({
    super.key,
    required this.value,
    required this.onChanged,
    this.width = 72,
    this.height = 36,
    this.forceFlutterFallback = false,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final double width;
  final double height;
  final bool forceFlutterFallback;

  @override
  State<NativeGlassToggle> createState() => _NativeGlassToggleState();
}

class _NativeGlassToggleState extends State<NativeGlassToggle> {
  MethodChannel? _channel;

  bool get _useAndroid {
    if (widget.forceFlutterFallback || kIsWeb) return false;
    try {
      return Platform.isAndroid && LaniLiquidGlassGate.useNativeKyant;
    } catch (_) {
      return false;
    }
  }

  Map<String, dynamic> get _params => {'selected': widget.value};

  void _onCreated(int id) {
    _channel = MethodChannel('com.lanicenter.glass/toggle_$id');
    _channel!.setMethodCallHandler((call) async {
      if (call.method == 'onChange') {
        final v = (call.arguments as Map?)?['selected'] as bool?;
        if (v != null) widget.onChanged(v);
      }
    });
    _channel!.invokeMethod('update', _params);
  }

  @override
  void didUpdateWidget(covariant NativeGlassToggle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_channel != null && oldWidget.value != widget.value) {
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
        child: Switch(value: widget.value, onChanged: widget.onChanged),
      );
    }
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: AndroidView(
        viewType: 'com.lanicenter.glass/toggle',
        layoutDirection: Directionality.of(context),
        creationParams: _params,
        creationParamsCodec: const StandardMessageCodec(),
        onPlatformViewCreated: _onCreated,
        gestureRecognizers: const {},
      ),
    );
  }
}
