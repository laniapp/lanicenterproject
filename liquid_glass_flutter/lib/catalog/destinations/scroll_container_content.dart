import 'package:flutter/material.dart';
import 'package:liquid_glass_flutter/catalog/backdrop_demo_scaffold.dart';
import 'package:liquid_glass_flutter/catalog/liquid_glass_settings.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

/// Scroll container with floating glass chrome.
class ScrollContainerContent extends StatelessWidget {
  const ScrollContainerContent({super.key});

  @override
  Widget build(BuildContext context) {
    final glass = LiquidGlassSettingsScope.of(context);
    final ink = catalogContentColor(context);

    return BackdropDemoScaffold(
      builder: (context) {
        return SizedBox(
          width: MediaQuery.sizeOf(context).width * 0.88,
          height: MediaQuery.sizeOf(context).height * 0.55,
          child: GlassContainer(
            useOwnLayer: true,
            settings: glass.toRendererSettings(
              glassColor: Colors.white.withValues(alpha: 0.18),
            ),
            shape: const LiquidRoundedSuperellipse(borderRadius: 28),
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: 40,
              itemBuilder: (context, i) => ListTile(
                title: Text(
                  'Row ${i + 1}',
                  style: TextStyle(color: ink, fontSize: 17),
                ),
                subtitle: Text(
                  'Scroll container sample',
                  style: TextStyle(color: ink.withValues(alpha: 0.5)),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
