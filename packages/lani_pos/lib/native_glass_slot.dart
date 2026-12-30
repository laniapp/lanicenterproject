import 'package:flutter/material.dart';

/// Spec the POS app uses to paint native glass behind a till field.
class PosNativeGlassSpec {
  const PosNativeGlassSpec({
    required this.child,
    required this.brightness,
    required this.locale,
  });

  final Widget child;
  final double brightness;
  final String locale;
}

typedef PosNativeGlassBuilder = Widget Function(PosNativeGlassSpec spec);

/// Installed by lanicenter_pos before the till builds.
abstract final class PosNativeGlassSlot {
  static PosNativeGlassBuilder? builder;
  static void Function()? haptic;
}

/// Native glass when the app installed it. Otherwise [fallback].
Widget posTillGlass({
  required BuildContext context,
  required Widget child,
  required Widget fallback,
}) {
  final builder = PosNativeGlassSlot.builder;
  if (builder == null) {
    return fallback;
  }
  final light = Theme.of(context).brightness == Brightness.light;
  return builder(
    PosNativeGlassSpec(
      child: child,
      brightness: light ? 1 : 0.35,
      locale: Localizations.localeOf(context).languageCode,
    ),
  );
}
