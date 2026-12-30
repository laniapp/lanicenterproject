import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lani_design/lani_design.dart';
import 'package:lani_pos/widgets/pos_register_motion.dart';

void main() {
  testWidgets('receipt rows ease in and out without dropping the id early', (tester) async {
    var items = <String>['Milk'];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return Column(
                children: [
                  Expanded(
                    child: PosReceiptMotionList<String>(
                      items: items,
                      idOf: (item) => item,
                      empty: const Text('Cart is empty'),
                      itemBuilder: (context, item) => Text(item),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => items = <String>[]),
                    child: const Text('clear'),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );

    await tester.pump();
    expect(find.text('Milk'), findsOneWidget);
    expect(find.text('Cart is empty'), findsNothing);

    await tester.pump(LaniMotion.fast);
    await tester.tap(find.text('clear'));
    await tester.pump();
    expect(find.text('Milk'), findsOneWidget);
    expect(find.text('Cart is empty'), findsOneWidget);

    await tester.pump(LaniMotion.fast);
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('Milk'), findsNothing);
    expect(find.text('Cart is empty'), findsOneWidget);
  });

  testWidgets('charge dialog eases instead of appearing in one frame', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            return Scaffold(
              body: TextButton(
                onPressed: () {
                  showPosEaseDialog<void>(
                    context: context,
                    builder: (ctx) => const AlertDialog(
                      title: Text('Payment'),
                      content: Text('12000'),
                    ),
                  );
                },
                child: const Text('open'),
              ),
            );
          },
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pump();
    expect(find.text('12000'), findsOneWidget);
    final settling = tester.widgetList<Opacity>(find.byType(Opacity));
    expect(settling.any((fade) => fade.opacity < 1), isTrue);

    await tester.pump(LaniMotion.fast);
    expect(find.text('Payment'), findsOneWidget);
    final settled = tester.widgetList<Opacity>(find.byType(Opacity));
    expect(settled.any((fade) => fade.opacity == 1), isTrue);
  });
}
