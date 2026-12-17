import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:lani_pos/native_glass_slot.dart';

const String _kViewType = 'lani/native_glass';
const MethodChannel _kChannel = MethodChannel('lani/native_glass');

/// Wires the till search field to the iOS and Android glass views.
abstract final class LaniNativeGlass {
  static void install() {
    PosNativeGlassSlot.builder = _build;
    PosNativeGlassSlot.haptic = _haptic;
  }

  static bool get _native =>
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.android;

  static void _haptic() {
    if (!_native) return;
    unawaited(_invokeHaptic());
  }

  static Future<void> _invokeHaptic() async {
    try {
      await _kChannel.invokeMethod<void>('haptic');
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }

  static Widget _build(PosNativeGlassSpec spec) {
    if (!_native) {
      return _DesktopField(child: spec.child);
    }
    return _LaniNativeGlassSurface(spec: spec);
  }
}

class _DesktopField extends StatelessWidget {
  const _DesktopField({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final light = Theme.of(context).brightness == Brightness.light;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: light ? Colors.white : const Color(0xFF1C1C24),
        borderRadius: BorderRadius.circular(12),
        boxShadow: light
            ? const <BoxShadow>[
                BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ]
            : const <BoxShadow>[],
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(10, 4, 10, 4),
        child: child,
      ),
    );
  }
}

class _LaniNativeGlassSurface extends StatefulWidget {
  const _LaniNativeGlassSurface({required this.spec});

  final PosNativeGlassSpec spec;

  @override
  State<_LaniNativeGlassSurface> createState() => _LaniNativeGlassSurfaceState();
}

class _LaniNativeGlassSurfaceState extends State<_LaniNativeGlassSurface> {
  Future<void> _push() async {
    try {
      await _kChannel.invokeMethod<void>('setBrightness', <String, Object>{
        'brightness': widget.spec.brightness,
      });
      await _kChannel.invokeMethod<void>('setDirection', <String, Object>{
        'locale': widget.spec.locale,
      });
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }

  @override
  void didUpdateWidget(covariant _LaniNativeGlassSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.spec.brightness != widget.spec.brightness ||
        oldWidget.spec.locale != widget.spec.locale) {
      unawaited(_push());
    }
  }

  @override
  Widget build(BuildContext context) {
    final rtl = widget.spec.locale == 'ckb' || widget.spec.locale == 'ar';
    final direction = rtl ? TextDirection.rtl : TextDirection.ltr;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Stack(
        children: [
          Positioned.fill(
            child: _platformView(direction),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(10, 4, 10, 4),
              child: widget.spec.child,
            ),
          ),
        ],
      ),
    );
  }

  Widget _platformView(TextDirection direction) {
    final params = <String, Object>{
      'brightness': widget.spec.brightness,
      'locale': widget.spec.locale,
    };
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return UiKitView(
        key: const ValueKey<String>('lani-native-glass'),
        viewType: _kViewType,
        hitTestBehavior: PlatformViewHitTestBehavior.transparent,
        layoutDirection: direction,
        gestureRecognizers: const <Factory<OneSequenceGestureRecognizer>>{},
        creationParams: params,
        creationParamsCodec: const StandardMessageCodec(),
        onPlatformViewCreated: (_) {
          unawaited(_push());
        },
      );
    }
    return AndroidView(
      key: const ValueKey<String>('lani-native-glass'),
      viewType: _kViewType,
      hitTestBehavior: PlatformViewHitTestBehavior.transparent,
      layoutDirection: direction,
      gestureRecognizers: const <Factory<OneSequenceGestureRecognizer>>{},
      creationParams: params,
      creationParamsCodec: const StandardMessageCodec(),
      onPlatformViewCreated: (_) {
        unawaited(_push());
      },
    );
  }
}
