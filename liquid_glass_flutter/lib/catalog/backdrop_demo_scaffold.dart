import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:liquid_glass_flutter/catalog/components/liquid_button.dart';
import 'package:liquid_glass_flutter/catalog/liquid_glass_settings.dart';

/// Flutter port of Kyant `BackdropDemoScaffold`.
class BackdropDemoScaffold extends StatelessWidget {
  const BackdropDemoScaffold({
    super.key,
    required this.builder,
    this.dimOverlay,
  });

  final Widget Function(BuildContext context) builder;
  final Color? dimOverlay;

  @override
  Widget build(BuildContext context) {
    final wallpaper = CustomWallpaperScope.of(context);

    return ListenableBuilder(
      listenable: wallpaper,
      builder: (context, _) {
        final provider = wallpaper.value ??
            const AssetImage('assets/wallpaper_light.webp');
        return Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: Image(
                image: provider,
                fit: BoxFit.cover,
                gaplessPlayback: true,
              ),
            ),
            if (dimOverlay != null)
              Positioned.fill(child: ColoredBox(color: dimOverlay!)),
            Center(child: builder(context)),
            Positioned(
              left: 16,
              right: 16,
              bottom: MediaQuery.paddingOf(context).bottom + 16,
              child: Center(
                child: LiquidButton(
                  onClick: () async {
                    final picked = await ImagePicker().pickImage(
                      source: ImageSource.gallery,
                    );
                    if (picked == null) return;
                    wallpaper.value = FileImage(File(picked.path));
                  },
                  surfaceColor: Colors.white.withValues(alpha: 0.28),
                  child: const Text(
                    'Choose Wallpaper',
                    style: TextStyle(
                      color: Colors.black,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
