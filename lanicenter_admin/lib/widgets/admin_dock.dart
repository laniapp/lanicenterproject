import 'package:flutter/material.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';

/// One tab on the phone dock. Same floating well as the buyer app.
class AdminDockTab {
  const AdminDockTab({required this.icon, required this.label});

  final IconData icon;
  final String label;
}

/// Floating dock. Selected tab sits in a soft brand well.
class AdminDock extends StatelessWidget {
  const AdminDock({
    super.key,
    required this.selectedIndex,
    required this.tabs,
    required this.onSelect,
    this.accentColor = LaniStaff.primary,
  });

  final int selectedIndex;
  final List<AdminDockTab> tabs;
  final ValueChanged<int> onSelect;
  final Color accentColor;

  static const double barHeight = 64;

  @override
  Widget build(BuildContext context) {
    if (tabs.isEmpty) return const SizedBox.shrink();
    final index = selectedIndex.clamp(0, tabs.length - 1);
    final scheme = Theme.of(context).colorScheme;
    final bottom = MediaQuery.viewPaddingOf(context).bottom.clamp(0.0, 34.0);
    final gap = bottom > 0 ? 8.0 : 12.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(14, 0, 14, bottom + gap),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(34),
          boxShadow: LaniSurfaces.elevationSoft,
        ),
        child: SizedBox(
          height: barHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Row(
              children: [
                for (var i = 0; i < tabs.length; i++)
                  Expanded(
                    child: _DockTab(
                      tab: tabs[i],
                      selected: i == index,
                      accent: accentColor,
                      muted: scheme.onSurfaceVariant,
                      onTap: () => onSelect(i),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DockTab extends StatelessWidget {
  const _DockTab({
    required this.tab,
    required this.selected,
    required this.accent,
    required this.muted,
    required this.onTap,
  });

  final AdminDockTab tab;
  final bool selected;
  final Color accent;
  final Color muted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? accent : muted;
    return Semantics(
      button: true,
      selected: selected,
      label: tab.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: LaniMotion.pressRelease,
          curve: LaniMotion.emphasized,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(
            color: selected ? accent.withValues(alpha: 0.14) : Colors.transparent,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(tab.icon, size: 22, color: color),
              const SizedBox(height: 2),
              Text(
                tab.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
