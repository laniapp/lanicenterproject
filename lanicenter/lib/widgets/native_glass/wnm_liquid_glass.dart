import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';

/// Trial: [liquid_glass_renderer] (whynotmake-it) — Impeller + Flutter GPU.
///
/// Prefer this over Fresnel for jelly chrome when Impeller is on. Falls back
/// to the package's FakeGlass automatically without Flutter GPU.
abstract final class WnmLiquidGlass {
  WnmLiquidGlass._();

  static bool get enabled {
    if (kIsWeb) return false;
    try {
      return Platform.isIOS || Platform.isAndroid || Platform.isMacOS;
    } catch (_) {
      return false;
    }
  }

  static const List<BoxShadow> dockShadows = [
    BoxShadow(color: Color(0x1F000000), blurRadius: 24, offset: Offset(0, 8)),
  ];

  static LiquidGlassSettings settings(Brightness brightness, {double tint = 0.35}) =>
      LiquidGlassSettings.ios27Regular(
        brightness: brightness,
        tintAmount: tint,
      );

  static LiquidGlassAppearance appearance(
    Brightness brightness, {
    Color tint = LaniOcean.primary,
  }) =>
      LiquidGlassAppearance.ios27Regular(
        brightness: brightness,
        // Alpha drives mix; keep Ocean hue.
        tint: tint.withValues(alpha: 0.22),
      );

  /// Capsule / rounded pane that samples the backdrop (own layer if needed).
  static Widget pane({
    required Widget child,
    required LiquidShape shape,
    Color? tint,
    List<BoxShadow> shadows = dockShadows,
    bool interactiveStretch = false,
  }) {
    if (!enabled) return child;
    Widget glass = Builder(
      builder: (context) {
        final brightness = Theme.of(context).brightness;
        return LiquidGlass.auto(
          settings: settings(brightness),
          appearance: appearance(brightness, tint: tint ?? LaniOcean.primary),
          shape: shape,
          shadows: shadows,
          child: child,
        );
      },
    );
    if (interactiveStretch) {
      glass = LiquidStretch(interactionScale: 1.04, child: glass);
    }
    return glass;
  }

  static Widget capsule({
    required Widget child,
    double radius = 28,
    Color? tint,
    bool interactiveStretch = false,
  }) =>
      pane(
        child: child,
        shape: LiquidRoundedSuperellipse(borderRadius: radius),
        tint: tint,
        interactiveStretch: interactiveStretch,
      );

  static Widget circle({
    required Widget child,
    Color? tint,
    bool interactiveStretch = false,
  }) =>
      pane(
        child: child,
        shape: const LiquidOval(),
        tint: tint,
        interactiveStretch: interactiveStretch,
      );

  static Widget rounded({
    required Widget child,
    double radius = 20,
    Color? tint,
  }) =>
      pane(
        child: child,
        shape: LiquidRoundedSuperellipse(borderRadius: radius),
        tint: tint,
      );
}
