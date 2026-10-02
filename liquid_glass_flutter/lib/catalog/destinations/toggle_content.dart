import 'package:flutter/material.dart';
import 'package:liquid_glass_flutter/catalog/backdrop_demo_scaffold.dart';
import 'package:liquid_glass_flutter/catalog/liquid_glass_settings.dart';
import 'package:liquid_glass_flutter/kyant/kyant_liquid_glass.dart';

/// Toggle demo — Kyant `ToggleContent` layout with Kyant lens track/thumb.
class ToggleContent extends StatefulWidget {
  const ToggleContent({super.key});

  @override
  State<ToggleContent> createState() => _ToggleContentState();
}

class _ToggleContentState extends State<ToggleContent> {
  bool _selected = false;

  @override
  Widget build(BuildContext context) {
    final isLight = catalogIsLight(context);
    final bg = isLight ? Colors.white : const Color(0xFF121212);
    final accent = isLight ? const Color(0xFF34C759) : const Color(0xFF30D158);

    return BackdropDemoScaffold(
      builder: (context) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: _LiquidToggle(
                selected: _selected,
                onSelect: (v) => setState(() => _selected = v),
                accent: accent,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              margin: const EdgeInsets.all(24),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(32),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: _LiquidToggle(
                  selected: _selected,
                  onSelect: (v) => setState(() => _selected = v),
                  accent: accent,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _LiquidToggle extends StatelessWidget {
  const _LiquidToggle({
    required this.selected,
    required this.onSelect,
    required this.accent,
  });

  final bool selected;
  final ValueChanged<bool> onSelect;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final isLight = catalogIsLight(context);
    final track = isLight
        ? const Color(0xFF787878).withValues(alpha: 0.2)
        : const Color(0xFF787880).withValues(alpha: 0.36);

    return GestureDetector(
      onTap: () => onSelect(!selected),
      child: KyantLiquidGlass(
        width: 64,
        height: 28,
        surfaceColor: selected ? accent.withValues(alpha: 0.85) : track,
        baseRefractionHeightDp: 10,
        baseRefractionAmountDp: 18,
        padding: const EdgeInsets.all(2),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: selected ? Alignment.centerRight : Alignment.centerLeft,
          child: KyantLiquidGlass(
            width: 24,
            height: 24,
            surfaceColor: Colors.white.withValues(alpha: 0.92),
            baseBlurDp: 1,
            baseRefractionHeightDp: 6,
            baseRefractionAmountDp: 10,
            padding: EdgeInsets.zero,
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}
