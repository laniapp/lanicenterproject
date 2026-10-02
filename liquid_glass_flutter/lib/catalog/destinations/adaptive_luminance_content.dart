import 'package:flutter/material.dart';
import 'package:liquid_glass_flutter/catalog/backdrop_demo_scaffold.dart';
import 'package:liquid_glass_flutter/catalog/liquid_glass_settings.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

/// Adaptive luminance glass — content-aware brightness sample.
class AdaptiveLuminanceContent extends StatelessWidget {
  const AdaptiveLuminanceContent({super.key});

  @override
  Widget build(BuildContext context) {
    final glass = LiquidGlassSettingsScope.of(context);
    return BackdropDemoScaffold(
      builder: (context) {
        return GlassContentAwareScope(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GlassContainer(
                width: 260,
                height: 120,
                useOwnLayer: true,
                settings: glass.toRendererSettings(),
                shape: const LiquidRoundedSuperellipse(borderRadius: 28),
                child: Center(
                  child: Text(
                    'Adaptive luminance glass',
                    style: TextStyle(
                      color: catalogContentColor(context),
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Glass adapts to wallpaper luminance',
                style: TextStyle(
                  color: catalogContentColor(context).withValues(alpha: 0.6),
                  fontSize: 13,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
