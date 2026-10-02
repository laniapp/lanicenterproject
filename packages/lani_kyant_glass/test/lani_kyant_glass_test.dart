import 'package:flutter_test/flutter_test.dart';
import 'package:lani_kyant_glass/lani_kyant_glass.dart';

void main() {
  test('gate debug label is non-empty', () {
    expect(LaniLiquidGlassGate.debugLabel, isNotEmpty);
  });
}
