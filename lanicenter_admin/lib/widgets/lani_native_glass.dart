import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';

/// iOS `UiKitView` and Android `AndroidView` for the OPS search bar.
///
/// The native view is the field itself (48px capsule), so the search stays
/// usable. Desktop keeps [LaniSearchField].
class LaniOpsGlassSearch extends StatefulWidget {
  const LaniOpsGlassSearch({
    super.key,
    required this.controller,
    required this.hint,
    required this.localeCode,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final String hint;
  final String localeCode;
  final ValueChanged<String> onSubmitted;

  @override
  State<LaniOpsGlassSearch> createState() => _LaniOpsGlassSearchState();
}

abstract final class LaniNativeGlass {
  static const MethodChannel channel = MethodChannel('lani/native_glass');

  static bool get isHost {
    if (kIsWeb) return false;
    return Platform.isIOS || Platform.isAndroid;
  }

  static Future<void> haptic() async {
    if (!isHost) return;
    try {
      await channel.invokeMethod<void>('haptic');
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }
}

bool laniGlassRtl(String code) {
  switch (code.toLowerCase()) {
    case 'rtl':
    case 'ckb':
    case 'ar':
    case 'bad':
    case 'ku':
      return true;
    default:
      return false;
  }
}

class _LaniOpsGlassSearchState extends State<LaniOpsGlassSearch> {
  static const MethodChannel _channel = LaniNativeGlass.channel;
  static final Set<Factory<OneSequenceGestureRecognizer>> _gestures = {
    Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()),
  };

  bool _viewReady = false;
  bool _fromNative = false;
  String _lastPushed = '';
  double _brightness = 1;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onController);
    if (LaniNativeGlass.isHost) {
      _channel.setMethodCallHandler(_onCall);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = Theme.of(context).brightness == Brightness.light ? 1.0 : 0.4;
    if (next == _brightness) return;
    _brightness = next;
    if (_viewReady) {
      unawaited(_channel.invokeMethod<void>('setBrightness', _brightness));
    }
  }

  @override
  void didUpdateWidget(covariant LaniOpsGlassSearch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onController);
      widget.controller.addListener(_onController);
    }
    if (!_viewReady) return;
    if (oldWidget.hint != widget.hint) {
      unawaited(_channel.invokeMethod<void>('setHint', widget.hint));
    }
    if (oldWidget.localeCode != widget.localeCode) {
      unawaited(_channel.invokeMethod<void>('setDirection', widget.localeCode));
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onController);
    if (LaniNativeGlass.isHost) {
      _channel.setMethodCallHandler(null);
    }
    super.dispose();
  }

  void _onController() {
    if (_fromNative || !_viewReady) return;
    final text = widget.controller.text;
    if (text == _lastPushed) return;
    _lastPushed = text;
    unawaited(_channel.invokeMethod<void>('setText', text));
  }

  Future<void> _onCall(MethodCall call) async {
    if (!mounted) return;
    if (call.method != 'onChanged' && call.method != 'onSubmitted') return;
    final raw = call.arguments;
    var text = '';
    if (raw is Map<Object?, Object?>) {
      final Object? value = raw['text'];
      if (value is String) text = value;
    }
    _lastPushed = text;
    if (widget.controller.text != text) {
      _fromNative = true;
      widget.controller.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
      _fromNative = false;
    }
    if (call.method == 'onSubmitted') {
      widget.onSubmitted(text);
    }
  }

  void _onViewCreated(int _) {
    _viewReady = true;
    _lastPushed = widget.controller.text;
    unawaited(_channel.invokeMethod<void>('setDirection', widget.localeCode));
    unawaited(_channel.invokeMethod<void>('setBrightness', _brightness));
    unawaited(_channel.invokeMethod<void>('setHint', widget.hint));
  }

  @override
  Widget build(BuildContext context) {
    if (!LaniNativeGlass.isHost) {
      return LaniSearchField(
        controller: widget.controller,
        hint: widget.hint,
        onChanged: (_) {},
        onSubmitted: widget.onSubmitted,
      );
    }
    final rtl = laniGlassRtl(widget.localeCode);
    final direction = rtl ? TextDirection.rtl : TextDirection.ltr;
    final params = <String, Object?>{
      'hint': widget.hint,
      'text': widget.controller.text,
      'locale': widget.localeCode,
      'brightness': _brightness,
    };
    final Widget glass = Platform.isIOS
        ? UiKitView(
            viewType: 'lani/native_glass',
            creationParams: params,
            creationParamsCodec: const StandardMessageCodec(),
            layoutDirection: direction,
            gestureRecognizers: _gestures,
            hitTestBehavior: PlatformViewHitTestBehavior.opaque,
            onPlatformViewCreated: _onViewCreated,
          )
        : AndroidView(
            viewType: 'lani/native_glass',
            creationParams: params,
            creationParamsCodec: const StandardMessageCodec(),
            layoutDirection: direction,
            gestureRecognizers: _gestures,
            hitTestBehavior: PlatformViewHitTestBehavior.opaque,
            onPlatformViewCreated: _onViewCreated,
          );
    return SizedBox(
      height: 48,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              color: Color(0xFFFFFFFF),
              borderRadius: BorderRadius.all(Radius.circular(999)),
              boxShadow: LaniSurfaces.elevationSoft,
            ),
          ),
          glass,
        ],
      ),
    );
  }
}
