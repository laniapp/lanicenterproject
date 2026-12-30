import 'package:flutter/painting.dart';

/// POS Settings text size, multiplied on top of the platform scaler.
class PosTextScaler extends TextScaler {
  const PosTextScaler(this.system, this.factor);

  final TextScaler system;
  final double factor;

  static const minFactor = 0.8;
  static const maxFactor = 1.5;

  static double clampFactor(double value) =>
      value.clamp(minFactor, maxFactor).toDouble();

  @override
  double scale(double fontSize) => system.scale(fontSize) * factor;

  @override
  double get textScaleFactor => system.textScaleFactor * factor;

  @override
  bool operator ==(Object other) {
    return other is PosTextScaler &&
        other.system == system &&
        other.factor == factor;
  }

  @override
  int get hashCode => Object.hash(system, factor);
}
