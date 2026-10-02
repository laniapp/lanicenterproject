import 'package:flutter/cupertino.dart';
import 'package:liquid_glass_flutter/catalog.dart';

/// Opens the exact Flutter recreation of Kyant LiquidGlassApp catalog.
class LiquidGlassLabLauncher {
  static Future<void> open(BuildContext context) async {
    if (!context.mounted) return;
    await Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => const MainContent(),
      ),
    );
  }
}

/// Kept for older call sites — same as [LiquidGlassLabLauncher.open] destination.
class GlassLabScreen extends StatelessWidget {
  const GlassLabScreen({super.key});

  @override
  Widget build(BuildContext context) => const MainContent();
}
