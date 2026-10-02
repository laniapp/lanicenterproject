import 'package:flutter/widgets.dart';

/// Directional icons that do **not** use Lucide's [matchTextDirection].
/// Stock FLucideIcons.chevron*/arrow* auto-mirror and fight manual RTL logic.
abstract final class LaniDirectionalIcons {
  static const IconData _chevronLeft = IconData(
    57454,
    fontFamily: 'ForuiLucideIcons',
    fontPackage: 'forui_assets',
    matchTextDirection: false,
  );

  static const IconData _chevronRight = IconData(
    57455,
    fontFamily: 'ForuiLucideIcons',
    fontPackage: 'forui_assets',
    matchTextDirection: false,
  );

  static const IconData _arrowLeft = IconData(
    57416,
    fontFamily: 'ForuiLucideIcons',
    fontPackage: 'forui_assets',
    matchTextDirection: false,
  );

  static const IconData _arrowRight = IconData(
    57417,
    fontFamily: 'ForuiLucideIcons',
    fontPackage: 'forui_assets',
    matchTextDirection: false,
  );

  /// Forward / disclosure — points to reading end (`<` in RTL, `>` in LTR).
  static Widget chevronForward({double size = 18, Color? color}) {
    return Builder(
      builder: (context) {
        final rtl = Directionality.of(context) == TextDirection.rtl;
        return Icon(rtl ? _chevronLeft : _chevronRight, size: size, color: color);
      },
    );
  }

  /// Back — points to reading start (`>` in RTL, `<` in LTR).
  static Widget arrowBack({double size = 22, Color? color}) {
    return Builder(
      builder: (context) {
        final rtl = Directionality.of(context) == TextDirection.rtl;
        return Icon(rtl ? _arrowRight : _arrowLeft, size: size, color: color);
      },
    );
  }

  /// Back glyph IconData for the current directionality.
  static IconData arrowBackDataOf(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return rtl ? _arrowRight : _arrowLeft;
  }

  /// Legacy constant — prefer [arrowBackDataOf] / [arrowBack].
  static const IconData arrowBackData = _arrowLeft;
  static const IconData chevronForwardData = _chevronRight;
}
