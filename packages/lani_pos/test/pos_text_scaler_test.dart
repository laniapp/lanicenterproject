import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lani_pos/helpers/pos_text_scaler.dart';

void main() {
  test('POS text scale multiplies the platform scaler', () {
    const scaler = PosTextScaler(TextScaler.linear(1.0), 1.5);
    expect(scaler.scale(14), 21);
    expect(scaler.scale(10), 15);
  });

  test('POS text scale stays inside the settings slider range', () {
    expect(PosTextScaler.clampFactor(0.5), 0.8);
    expect(PosTextScaler.clampFactor(2.0), 1.5);
    expect(PosTextScaler.clampFactor(1.2), 1.2);
  });
}
