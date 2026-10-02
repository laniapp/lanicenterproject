import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

/// Mirrors `LiquidGlassSettingsState` defaults from Kyant catalog.
class LiquidGlassSettingsController extends ChangeNotifier {
  LiquidGlassSettingsController({
    this.blurRadiusDp = 2,
    this.refractionHeightScale = 1,
    this.refractionAmountScale = 1,
    this.chromaticAberration = 0.35,
    this.noise = 0.08,
  });

  double blurRadiusDp;
  double refractionHeightScale;
  double refractionAmountScale;
  double chromaticAberration;
  double noise;

  void reset() {
    blurRadiusDp = 2;
    refractionHeightScale = 1;
    refractionAmountScale = 1;
    chromaticAberration = 0.35;
    noise = 0.08;
    notifyListeners();
  }

  void update({
    double? blurRadiusDp,
    double? refractionHeightScale,
    double? refractionAmountScale,
    double? chromaticAberration,
    double? noise,
  }) {
    this.blurRadiusDp = blurRadiusDp ?? this.blurRadiusDp;
    this.refractionHeightScale =
        refractionHeightScale ?? this.refractionHeightScale;
    this.refractionAmountScale =
        refractionAmountScale ?? this.refractionAmountScale;
    this.chromaticAberration = chromaticAberration ?? this.chromaticAberration;
    this.noise = noise ?? this.noise;
    notifyListeners();
  }

  LiquidGlassSettings toRendererSettings({
    double baseRefractionHeightDp = 12,
    double baseRefractionAmountDp = 24,
    Color? glassColor,
  }) {
    return LiquidGlassSettings(
      blur: blurRadiusDp,
      thickness: (baseRefractionHeightDp * refractionHeightScale) / 40,
      refractiveIndex: 1.5 + (refractionAmountScale - 1) * 0.2,
      chromaticAberration: chromaticAberration,
      lightIntensity: 0.85 + noise * 0.5,
      saturation: 1 + noise * 0.12,
      glassColor: glassColor ?? Colors.white.withValues(alpha: 0.12),
    );
  }
}

class LiquidGlassSettingsScope extends InheritedNotifier<LiquidGlassSettingsController> {
  const LiquidGlassSettingsScope({
    super.key,
    required LiquidGlassSettingsController controller,
    required super.child,
  }) : super(notifier: controller);

  static LiquidGlassSettingsController of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<LiquidGlassSettingsScope>();
    assert(scope != null, 'LiquidGlassSettingsScope missing');
    return scope!.notifier!;
  }
}

class CustomWallpaperScope extends InheritedNotifier<ValueNotifier<ImageProvider?>> {
  const CustomWallpaperScope({
    super.key,
    required ValueNotifier<ImageProvider?> notifier,
    required super.child,
  }) : super(notifier: notifier);

  static ValueNotifier<ImageProvider?> of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<CustomWallpaperScope>();
    assert(scope != null, 'CustomWallpaperScope missing');
    return scope!.notifier!;
  }
}

bool catalogIsLight(BuildContext context) =>
    MediaQuery.platformBrightnessOf(context) != Brightness.dark;

Color catalogContentColor(BuildContext context) =>
    catalogIsLight(context) ? Colors.black : Colors.white;
