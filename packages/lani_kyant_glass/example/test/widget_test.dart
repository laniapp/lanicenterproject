import 'package:flutter_test/flutter_test.dart';
import 'package:lani_kyant_glass_example/main.dart';

void main() {
  testWidgets('shows gate label and open lab button', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());
    expect(find.textContaining('Gate:'), findsOneWidget);
    expect(find.text('Open lab'), findsOneWidget);
  });
}
