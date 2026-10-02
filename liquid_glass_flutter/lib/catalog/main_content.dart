import 'package:flutter/material.dart';
import 'package:liquid_glass_flutter/catalog/catalog_destination.dart';
import 'package:liquid_glass_flutter/catalog/destinations/adaptive_luminance_content.dart';
import 'package:liquid_glass_flutter/catalog/destinations/bottom_tabs_content.dart';
import 'package:liquid_glass_flutter/catalog/destinations/buttons_content.dart';
import 'package:liquid_glass_flutter/catalog/destinations/control_center_content.dart';
import 'package:liquid_glass_flutter/catalog/destinations/dialog_content.dart';
import 'package:liquid_glass_flutter/catalog/destinations/glass_playground_content.dart';
import 'package:liquid_glass_flutter/catalog/destinations/home_content.dart';
import 'package:liquid_glass_flutter/catalog/destinations/lazy_scroll_content.dart';
import 'package:liquid_glass_flutter/catalog/destinations/lock_screen_content.dart';
import 'package:liquid_glass_flutter/catalog/destinations/magnifier_content.dart';
import 'package:liquid_glass_flutter/catalog/destinations/music_content.dart';
import 'package:liquid_glass_flutter/catalog/destinations/progressive_blur_content.dart';
import 'package:liquid_glass_flutter/catalog/destinations/scroll_container_content.dart';
import 'package:liquid_glass_flutter/catalog/destinations/slider_content.dart';
import 'package:liquid_glass_flutter/catalog/destinations/toggle_content.dart';
import 'package:liquid_glass_flutter/catalog/liquid_glass_settings.dart';

/// Exact Flutter port of Kyant `MainContent`.
class MainContent extends StatefulWidget {
  const MainContent({super.key, this.initial = CatalogDestination.home});

  final CatalogDestination initial;

  @override
  State<MainContent> createState() => _MainContentState();
}

class _MainContentState extends State<MainContent> {
  late CatalogDestination _destination = widget.initial;
  final _glass = LiquidGlassSettingsController();
  final _wallpaper = ValueNotifier<ImageProvider?>(null);

  @override
  void dispose() {
    _glass.dispose();
    _wallpaper.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LiquidGlassSettingsScope(
      controller: _glass,
      child: CustomWallpaperScope(
        notifier: _wallpaper,
        child: PopScope(
          canPop: _destination == CatalogDestination.home,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (_destination != CatalogDestination.home) {
              setState(() => _destination = CatalogDestination.home);
            }
          },
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: KeyedSubtree(
              key: ValueKey(_destination),
              child: switch (_destination) {
                CatalogDestination.home => HomeContent(
                    onNavigate: (d) => setState(() => _destination = d),
                  ),
                CatalogDestination.buttons => const ButtonsContent(),
                CatalogDestination.toggle => const ToggleContent(),
                CatalogDestination.slider => const SliderContent(),
                CatalogDestination.bottomTabs => const BottomTabsContent(),
                CatalogDestination.dialog => const DialogContent(),
                CatalogDestination.lockScreen => const LockScreenContent(),
                CatalogDestination.controlCenter =>
                  const ControlCenterContent(),
                CatalogDestination.magnifier => const MagnifierContent(),
                CatalogDestination.music => const MusicContent(),
                CatalogDestination.glassPlayground =>
                  const GlassPlaygroundContent(),
                CatalogDestination.adaptiveLuminanceGlass =>
                  const AdaptiveLuminanceContent(),
                CatalogDestination.progressiveBlur =>
                  const ProgressiveBlurContent(),
                CatalogDestination.scrollContainer =>
                  const ScrollContainerContent(),
                CatalogDestination.lazyScrollContainer =>
                  const LazyScrollContent(),
              },
            ),
          ),
        ),
      ),
    );
  }
}
