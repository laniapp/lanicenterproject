import 'dart:ui' show FragmentProgram;

import 'package:flutter/material.dart';
import 'package:liquid_glass_flutter/catalog/catalog_destination.dart';
import 'package:liquid_glass_flutter/catalog/main_content.dart';
import 'package:liquid_glass_flutter/kyant/kyant_highlight.dart';
import 'package:liquid_glass_flutter/kyant/kyant_liquid_glass.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LiquidGlassWidgets.initialize(enablePerformanceMonitor: false);
  await KyantRefractionShader.preload();
  await KyantHighlightShader.preload();
  try {
    await FragmentProgram.fromAsset('shaders/kyant_sdf.frag');
  } catch (_) {}
  runApp(const LiquidGlassCatalogApp());
}

/// Exact Flutter port of Kyant [LiquidGlassApp] catalog.
class LiquidGlassCatalogApp extends StatelessWidget {
  const LiquidGlassCatalogApp({super.key});

  @override
  Widget build(BuildContext context) {
    return LiquidGlassWidgets.wrap(
      child: MaterialApp(
        title: 'Liquid Glass',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.light,
          scaffoldBackgroundColor: Colors.white,
          useMaterial3: true,
        ),
        darkTheme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: const Color(0xFF121212),
          useMaterial3: true,
        ),
        home: const MainContent(initial: CatalogDestination.home),
      ),
    );
  }
}
