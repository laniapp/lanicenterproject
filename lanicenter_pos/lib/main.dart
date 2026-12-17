import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';
import 'package:lani_pos/main.dart' as pos;

import 'lani_native_glass.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  PaintingBinding.instance.imageCache.maximumSize = 120;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 80 << 20;
  LaniBrandTokens.install(LaniAppBrand.pos);
  LaniNativeGlass.install();
  await pos.main(args);
}
