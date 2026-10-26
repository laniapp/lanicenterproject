import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lanicenter/widgets/native_glass/lani_liquid_glass_gate.dart';

/// iOS: SwiftUI Liquid Glass search capsule. Else: [fallback].
class NativeGlassSearchField extends StatelessWidget {
  const NativeGlassSearchField({
    super.key,
    required this.placeholder,
    required this.onTap,
    required this.fallback,
    this.height = 48,
  });

  final String placeholder;
  final VoidCallback onTap;
  final Widget fallback;
  final double height;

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
    if (!_iosNative) return fallback;
    return SizedBox(
      height: height,
      child: _IosNativeGlassSearch(
        placeholder: placeholder,
        onTap: onTap,
      ),
    );
  }
}

class _IosNativeGlassSearch extends StatefulWidget {
  const _IosNativeGlassSearch({
    required this.placeholder,
    required this.onTap,
  });

  final String placeholder;
  final VoidCallback onTap;

  @override
  State<_IosNativeGlassSearch> createState() => _IosNativeGlassSearchState();
}

class _IosNativeGlassSearchState extends State<_IosNativeGlassSearch> {
  MethodChannel? _channel;

  Map<String, Object?> _params(BuildContext context) => {
        'placeholder': widget.placeholder,
        'rtl': Directionality.of(context) == TextDirection.rtl,
      };

  @override
  void didUpdateWidget(covariant _IosNativeGlassSearch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.placeholder != widget.placeholder) {
      _channel?.invokeMethod<void>('update', _params(context));
    }
  }

  @override
  Widget build(BuildContext context) {
    return UiKitView(
      viewType: 'com.lanicenter.app/glass_search',
      creationParams: _params(context),
      creationParamsCodec: const StandardMessageCodec(),
      onPlatformViewCreated: (id) {
        _channel = MethodChannel('com.lanicenter.app/liquid_glass_search_$id');
        _channel!.setMethodCallHandler((call) async {
          if (call.method == 'onTap') widget.onTap();
        });
      },
    );
  }
}
