import 'package:flutter/material.dart';
import 'package:liquid_glass_flutter/catalog/backdrop_demo_scaffold.dart';
import 'package:liquid_glass_flutter/catalog/liquid_glass_settings.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

/// Progressive blur demo.
class ProgressiveBlurContent extends StatelessWidget {
  const ProgressiveBlurContent({super.key});

  @override
  Widget build(BuildContext context) {
    return BackdropDemoScaffold(
      builder: (context) {
        return SizedBox(
          width: 280,
          height: 360,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: Stack(
              fit: StackFit.expand,
              children: [
                const ProgressiveBlur(
                  maxSigma: 24,
                  direction: ProgressiveBlurDirection.bottomToTop,
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      'Progressive blur',
                      style: TextStyle(
                        color: catalogContentColor(context),
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
