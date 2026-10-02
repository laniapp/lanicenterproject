import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lani_kyant_glass/lani_kyant_glass.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('gate exposes a debug label', (WidgetTester tester) async {
    expect(LaniLiquidGlassGate.debugLabel, isNotEmpty);
  });
}
