import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:lanicenter/core/theme/app_theme.dart';

const String _kNativeGlassViewType = 'lani/native_glass';
const MethodChannel _kNativeGlassChannel = MethodChannel('lani/native_glass');

bool get _hostCanBuildNativeGlass {
  if (kIsWeb) return false;
  return defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.android;
}

/// Visible native glass (`UiKitView` / `AndroidView`) with the Flutter child
/// painted on top so the label and tap still work.
class LaniNativeGlass extends StatefulWidget {
  const LaniNativeGlass({
    super.key,
    required this.child,
    required this.onTap,
    this.cornerRadius = 24,
    this.width,
    this.height = 48,
  });

  final Widget child;
  final VoidCallback onTap;
  final double cornerRadius;
  final double? width;
  final double height;

  @override
  State<LaniNativeGlass> createState() => _LaniNativeGlassState();
}

class _LaniNativeGlassState extends State<LaniNativeGlass> {
  int? _viewId;
  String? _sentBrightness;
  String? _sentDirection;

  Map<String, Object> _params(BuildContext context) {
    return <String, Object>{
      'cornerRadius': widget.cornerRadius,
      'brightness': _brightness(context),
      'direction': _direction(context),
    };
  }

  String _brightness(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark ? 'dark' : 'light';
  }

  String _direction(BuildContext context) {
    return Directionality.of(context) == TextDirection.rtl ? 'rtl' : 'ltr';
  }

  void _onCreated(int id) {
    _viewId = id;
    _sentBrightness = null;
    _sentDirection = null;
    if (!mounted) return;
    _pushChrome(context);
  }

  void _pushChrome(BuildContext context) {
    final brightness = _brightness(context);
    final direction = _direction(context);
    if (_sentBrightness != brightness) {
      _sentBrightness = brightness;
      _kNativeGlassChannel.invokeMethod<void>('setBrightness', brightness);
    }
    if (_sentDirection != direction) {
      _sentDirection = direction;
      _kNativeGlassChannel.invokeMethod<void>('setDirection', direction);
    }
  }

  void _haptic() {
    final id = _viewId;
    _kNativeGlassChannel.invokeMethod<void>(
      'haptic',
      id == null ? null : <String, Object>{'viewId': id},
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hostCanBuildNativeGlass && _viewId != null) {
      _pushChrome(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final Widget surface;
    if (_hostCanBuildNativeGlass) {
      surface = _LaniNativeGlassPlatform(
        params: _params(context),
        onCreated: _onCreated,
      );
    } else {
      // This host has no iOS or Android factory (web, desktop, tests).
      surface = LaniNativeGlassDartFallback(
        cornerRadius: widget.cornerRadius,
      );
    }
    // No clip, opacity, or scale around the UiKitView. Those snapshot
    // UIGlassEffect into a flat white pill. The native view clips itself.
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (_hostCanBuildNativeGlass) _haptic();
          widget.onTap();
        },
        child: SizedBox(
          width: widget.width,
          height: widget.height,
          child: Stack(
            fit: StackFit.expand,
            alignment: Alignment.center,
            children: [
              surface,
              widget.child,
            ],
          ),
        ),
      ),
    );
  }
}

class _LaniNativeGlassPlatform extends StatelessWidget {
  const _LaniNativeGlassPlatform({
    required this.params,
    required this.onCreated,
  });

  final Map<String, Object> params;
  final ValueChanged<int> onCreated;

  @override
  Widget build(BuildContext context) {
    final direction = Directionality.of(context);
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return UiKitView(
        viewType: _kNativeGlassViewType,
        creationParams: params,
        creationParamsCodec: const StandardMessageCodec(),
        layoutDirection: direction,
        hitTestBehavior: PlatformViewHitTestBehavior.transparent,
        onPlatformViewCreated: onCreated,
      );
    }
    return AndroidView(
      viewType: _kNativeGlassViewType,
      creationParams: params,
      creationParamsCodec: const StandardMessageCodec(),
      layoutDirection: direction,
      hitTestBehavior: PlatformViewHitTestBehavior.transparent,
      onPlatformViewCreated: onCreated,
    );
  }
}

/// White fill used only when `lani/native_glass` cannot be built on this host.
class LaniNativeGlassDartFallback extends StatelessWidget {
  const LaniNativeGlassDartFallback({
    super.key,
    required this.cornerRadius,
  });

  final double cornerRadius;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: dark ? LaniOcean.darkSurface : LaniOcean.surface,
        borderRadius: BorderRadius.circular(cornerRadius),
        boxShadow: LaniSurfaces.elevationSoft,
      ),
    );
  }
}
