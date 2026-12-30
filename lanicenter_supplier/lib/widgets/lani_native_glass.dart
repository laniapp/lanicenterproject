import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:lani_design/lani_design.dart';

const _glassViewType = 'lani/native_glass';

class LaniNativeGlassChannel {
  LaniNativeGlassChannel._();

  static const MethodChannel _channel = MethodChannel(_glassViewType);

  static bool get supported {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android;
  }

  static Future<void> sync({
    required double brightness,
    required String locale,
    required bool rtl,
  }) async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('setBrightness', <String, Object>{
        'brightness': brightness.clamp(0, 1).toDouble(),
      });
      await _channel.invokeMethod<void>('setDirection', <String, Object>{
        'locale': locale,
        'direction': rtl ? 'rtl' : 'ltr',
      });
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  static Future<void> haptic() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('haptic');
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }
}

class LaniNativeGlassPlate extends StatelessWidget {
  const LaniNativeGlassPlate({
    super.key,
    required this.brightness,
    required this.localeCode,
    required this.rtl,
    this.borderRadius = 26,
  });

  final double brightness;
  final String localeCode;
  final bool rtl;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final params = <String, Object>{
      'brightness': brightness.clamp(0, 1).toDouble(),
      'locale': localeCode,
      'direction': rtl ? 'rtl' : 'ltr',
      'radius': borderRadius,
    };
    if (defaultTargetPlatform == TargetPlatform.iOS && !kIsWeb) {
      return UiKitView(
        key: const ValueKey('lani-native-glass'),
        viewType: _glassViewType,
        creationParams: params,
        creationParamsCodec: const StandardMessageCodec(),
        hitTestBehavior: PlatformViewHitTestBehavior.transparent,
      );
    }
    if (defaultTargetPlatform == TargetPlatform.android && !kIsWeb) {
      return AndroidView(
        key: const ValueKey('lani-native-glass'),
        viewType: _glassViewType,
        creationParams: params,
        creationParamsCodec: const StandardMessageCodec(),
        hitTestBehavior: PlatformViewHitTestBehavior.transparent,
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: LaniOcean.fieldFill,
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: LaniSurfaces.elevationSoft,
      ),
    );
  }
}

/// Counter search field. The capsule is native glass; typing stays in Flutter.
class SupplierGlassSearchField extends StatefulWidget {
  const SupplierGlassSearchField({
    super.key,
    required this.label,
    required this.localeCode,
    required this.onChanged,
  });

  final String label;
  final String localeCode;
  final ValueChanged<String> onChanged;

  @override
  State<SupplierGlassSearchField> createState() => _SupplierGlassSearchFieldState();
}

class _SupplierGlassSearchFieldState extends State<SupplierGlassSearchField> {
  var _brightness = 0.92;
  var _rtl = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final brightness = Theme.of(context).brightness == Brightness.dark ? 0.4 : 0.92;
    final changed = rtl != _rtl || brightness != _brightness;
    _rtl = rtl;
    _brightness = brightness;
    if (changed) {
      LaniNativeGlassChannel.sync(
        brightness: _brightness,
        locale: widget.localeCode,
        rtl: _rtl,
      );
    }
  }

  @override
  void didUpdateWidget(covariant SupplierGlassSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.localeCode != widget.localeCode) {
      LaniNativeGlassChannel.sync(
        brightness: _brightness,
        locale: widget.localeCode,
        rtl: _rtl,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 14,
            color: LaniOcean.ink2,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 48,
          width: double.infinity,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: LaniNativeGlassPlate(
                    brightness: _brightness,
                    localeCode: widget.localeCode,
                    rtl: _rtl,
                  ),
                ),
              ),
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
                  child: TextField(
                    onChanged: widget.onChanged,
                    onTap: () {
                      LaniNativeGlassChannel.haptic();
                    },
                    textInputAction: TextInputAction.search,
                    textAlignVertical: TextAlignVertical.center,
                    cursorColor: LaniSupplier.primary,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      color: LaniOcean.ink2,
                      height: 1.35,
                    ),
                    decoration: InputDecoration(
                      hintText: widget.label,
                      hintStyle: const TextStyle(
                        color: LaniOcean.muted,
                        fontWeight: FontWeight.w500,
                        fontSize: 14.5,
                      ),
                      filled: false,
                      fillColor: Colors.transparent,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
