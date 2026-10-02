import 'package:flutter/material.dart';
import 'package:liquid_glass_flutter/catalog/backdrop_demo_scaffold.dart';
import 'package:liquid_glass_flutter/catalog/liquid_glass_settings.dart';
import 'package:liquid_glass_flutter/kyant/kyant_liquid_glass.dart';

/// Music library — Kyant `MusicContent` (sidebar + album grid).
class MusicContent extends StatefulWidget {
  const MusicContent({super.key});

  @override
  State<MusicContent> createState() => _MusicContentState();
}

class _MusicContentState extends State<MusicContent> {
  static const _items = [
    'Search',
    'Home',
    'New',
    'Radio',
    'Recently Added',
    'Artists',
    'Albums',
    'Favourite Songs',
  ];

  static const _albums = [
    Color(0xFF7C3AED),
    Color(0xFF06B6D4),
    Color(0xFFEC4899),
    Color(0xFF22C55E),
    Color(0xFFF59E0B),
    Color(0xFF3B82F6),
    Color(0xFFF43F5E),
    Color(0xFF14B8A6),
  ];

  int _selected = 1;

  @override
  Widget build(BuildContext context) {
    final glass = LiquidGlassSettingsScope.of(context);

    return BackdropDemoScaffold(
      builder: (context) {
        return SizedBox(
          height: 420,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                KyantLiquidGlass(
                  width: 160,
                  borderRadius: BorderRadius.circular(28),
                  surfaceColor: Colors.black.withValues(alpha: 0.38),
                  baseBlurDp: glass.blurRadiusDp.clamp(8, 32),
                  baseRefractionHeightDp: 14,
                  baseRefractionAmountDp: 24,
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Padding(
                        padding: EdgeInsets.fromLTRB(10, 6, 0, 8),
                        child: Text(
                          'Library',
                          style: TextStyle(
                            color: Color(0x80FFFFFF),
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                      Expanded(
                        child: ListView.builder(
                          itemCount: _items.length,
                          itemBuilder: (context, i) {
                            final active = i == _selected;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 2),
                              child: GestureDetector(
                                onTap: () => setState(() => _selected = i),
                                child: active
                                    ? KyantLiquidGlass(
                                        height: 40,
                                        surfaceColor: const Color(0xFFFF2D55)
                                            .withValues(alpha: 0.4),
                                        baseBlurDp: 4,
                                        baseRefractionHeightDp: 8,
                                        baseRefractionAmountDp: 12,
                                        chromaticAberration: 0.2,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 10,
                                        ),
                                        child: Text(
                                          _items[i],
                                          style: const TextStyle(
                                            color: Color(0xFFFF8FAB),
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            decoration: TextDecoration.none,
                                          ),
                                        ),
                                      )
                                    : Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 10,
                                        ),
                                        child: Text(
                                          _items[i],
                                          style: TextStyle(
                                            color: Colors.white
                                                .withValues(alpha: 0.88),
                                            fontSize: 14,
                                            fontWeight: FontWeight.w500,
                                            decoration: TextDecoration.none,
                                          ),
                                        ),
                                      ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Listen Now',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          decoration: TextDecoration.none,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: Row(
                          children: [
                            for (var col = 0; col < 2; col++) ...[
                              if (col > 0) const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  children: [
                                    for (var row = 0; row < 4; row++) ...[
                                      if (row > 0) const SizedBox(height: 8),
                                      Expanded(
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: _albums[col * 4 + row],
                                            borderRadius:
                                                BorderRadius.circular(18),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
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
