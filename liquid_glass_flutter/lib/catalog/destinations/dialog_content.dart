import 'package:flutter/material.dart';
import 'package:liquid_glass_flutter/catalog/backdrop_demo_scaffold.dart';
import 'package:liquid_glass_flutter/catalog/liquid_glass_settings.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

/// Dialog demo matching Kyant `DialogContent` labels/actions.
class DialogContent extends StatelessWidget {
  const DialogContent({super.key});

  static const _lorem =
      'Lorem ipsum dolor sit amet, consectetur adipiscing elit. '
      'Sed do eiusmod tempor incididunt ut labore et dolore magna aliqua.';

  @override
  Widget build(BuildContext context) {
    final isLight = catalogIsLight(context);
    final dim = isLight
        ? const Color(0xFF29293A).withValues(alpha: 0.23)
        : const Color(0xFF121212).withValues(alpha: 0.56);

    return BackdropDemoScaffold(
      dimOverlay: dim,
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(40),
          child: GlassContainer(
            useOwnLayer: true,
            shape: const LiquidRoundedSuperellipse(borderRadius: 48),
            settings: LiquidGlassSettings(
              blur: isLight ? 16 : 8,
              thickness: 24,
              glassColor: isLight
                  ? const Color(0xFFFAFAFA).withValues(alpha: 0.6)
                  : const Color(0xFF121212).withValues(alpha: 0.4),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 24, 28, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Dialog Title',
                    style: TextStyle(
                      color: catalogContentColor(context),
                      fontSize: 24,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _lorem,
                    style: TextStyle(
                      color: catalogContentColor(context).withValues(alpha: 0.7),
                      fontSize: 15,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          onPressed: () {},
                          child: Text(
                            'Cancel',
                            style: TextStyle(
                              color: isLight
                                  ? const Color(0xFF0088FF)
                                  : const Color(0xFF0091FF),
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: TextButton(
                          onPressed: () {},
                          child: Text(
                            'OK',
                            style: TextStyle(
                              color: isLight
                                  ? const Color(0xFF0088FF)
                                  : const Color(0xFF0091FF),
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
