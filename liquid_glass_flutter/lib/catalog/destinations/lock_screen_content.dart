import 'package:flutter/material.dart';
import 'package:liquid_glass_flutter/catalog/backdrop_demo_scaffold.dart';
import 'package:liquid_glass_flutter/kyant/kyant_sdf_glass.dart';

/// Lock screen — Kyant SDF clock glass (draggable).
class LockScreenContent extends StatefulWidget {
  const LockScreenContent({super.key});

  @override
  State<LockScreenContent> createState() => _LockScreenContentState();
}

class _LockScreenContentState extends State<LockScreenContent> {
  Offset _offset = Offset.zero;

  @override
  Widget build(BuildContext context) {
    return BackdropDemoScaffold(
      builder: (context) {
        return ColoredBox(
          color: Colors.black.withValues(alpha: 0.3),
          child: SizedBox.expand(
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: GestureDetector(
                      onPanUpdate: (d) => setState(() => _offset += d.delta),
                      child: Transform.translate(
                        offset: _offset,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 400),
                          child: const AspectRatio(
                            aspectRatio: 1.75,
                            child: Padding(
                              padding: EdgeInsets.symmetric(horizontal: 48),
                              child: KyantSdfGlass(
                                sdfAsset: 'assets/clock_sdf.webp',
                                refractionHeightDp: 48,
                                lightAngleDeg: 45,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const Expanded(child: SizedBox.shrink()),
              ],
            ),
          ),
        );
      },
    );
  }
}
