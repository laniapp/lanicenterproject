import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';
import 'package:lani_pos/main.dart' as pos;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  PaintingBinding.instance.imageCache.maximumSize = 120;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 80 << 20;
  await LiquidGlassWidgets.initialize(enablePerformanceMonitor: false);
  LaniBrandTokens.install(LaniAppBrand.pos);
  await pos.main(args);
}
