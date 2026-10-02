import 'package:flutter/material.dart';
import 'package:lani_kyant_glass/lani_kyant_glass.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('lani_kyant_glass')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Gate: ${LaniLiquidGlassGate.debugLabel}'),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => LaniGlassLabLauncher.open(),
                child: const Text('Open lab'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
