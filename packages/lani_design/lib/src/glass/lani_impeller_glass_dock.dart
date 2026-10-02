import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/scheduler.dart';
import 'package:lani_design/src/kit/lani_kit.dart';
import 'package:lani_design/src/surfaces.dart';
import 'package:lani_design/src/tokens.dart';

/// One tab for [LaniImpellerGlassDock].
class LaniGlassDockTab {
  const LaniGlassDockTab({
    required this.label,
    required this.icon,
    this.activeIcon,
    this.badge = 0,
  });

  final String label;
  final IconData icon;
  final IconData? activeIcon;
  final int badge;

  String get semanticLabel => badge > 0 ? '$label, $badge' : label;
}

/// Floating solid Lani dock (selection lens). Not Apple Liquid Glass —
/// real glass is iOS UiKitView only.
class LaniImpellerGlassDock extends StatefulWidget {
  const LaniImpellerGlassDock({
    super.key,
    required this.selectedIndex,
    required this.tabs,
    required this.onSelect,
    this.accentColor = const Color(0xFF2563EB),
  });

  final int selectedIndex;
  final List<LaniGlassDockTab> tabs;
  final ValueChanged<int> onSelect;
  final Color accentColor;

  static const double barHeight = 66;
  static const double sideInset = 18;

  static double systemBottomInset(BuildContext context) {
    final view = View.maybeOf(context);
    if (view != null) {
      return view.viewPadding.bottom / view.devicePixelRatio;
    }
    return MediaQuery.viewPaddingOf(context).bottom;
  }

  static double bottomGap(BuildContext context) {
    return math.max(systemBottomInset(context), 10.0) + 14.0;
  }

  static double reservedHeight(BuildContext context) {
    return barHeight + bottomGap(context) + 8;
  }

  @override
  State<LaniImpellerGlassDock> createState() => _LaniImpellerGlassDockState();
}

class _LaniImpellerGlassDockState extends State<LaniImpellerGlassDock> {
  final List<GlobalKey> _tabKeys = [];

  @override
  void didUpdateWidget(covariant LaniImpellerGlassDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    _ensureKeys();
  }

  @override
  void initState() {
    super.initState();
    _ensureKeys();
  }

  void _ensureKeys() {
    while (_tabKeys.length < widget.tabs.length) {
      _tabKeys.add(GlobalKey());
    }
    if (_tabKeys.length > widget.tabs.length) {
      _tabKeys.removeRange(widget.tabs.length, _tabKeys.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomPad = LaniImpellerGlassDock.bottomGap(context);
    // Product policy: no Flutter BackdropFilter "Liquid Glass". Real glass is
    // iOS UiKitView only. This dock is a solid floating Lani capsule when used.
    if (widget.tabs.isEmpty) {
      return const SizedBox.shrink();
    }

    final index = widget.selectedIndex.clamp(0, widget.tabs.length - 1);
    final radius = BorderRadius.circular(LaniImpellerGlassDock.barHeight / 2);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        LaniImpellerGlassDock.sideInset,
        8,
        LaniImpellerGlassDock.sideInset,
        bottomPad,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          color: LaniOcean.surface,
          boxShadow: LaniSurfaces.elevationSoft,
        ),
        child: SizedBox(
          height: LaniImpellerGlassDock.barHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
            child: LayoutBuilder(
              builder: (context, constraints) {
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    _LiquidIndicator(
                      tabCount: widget.tabs.length,
                      selectedIndex: index,
                      tabKeys: _tabKeys,
                      barWidth: constraints.maxWidth,
                      barHeight: constraints.maxHeight,
                    ),
                    Row(
                      children: [
                        for (var i = 0; i < widget.tabs.length; i++)
                          Expanded(
                            child: KeyedSubtree(
                              key: _tabKeys[i],
                              child: _DockTab(
                                tab: widget.tabs[i],
                                selected: i == index,
                                accent: widget.accentColor,
                                onTap: () => widget.onSelect(i),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Soft white refractive-style blob that tracks the selected tab.
class _LiquidIndicator extends StatefulWidget {
  const _LiquidIndicator({
    required this.tabCount,
    required this.selectedIndex,
    required this.tabKeys,
    required this.barWidth,
    required this.barHeight,
  });

  final int tabCount;
  final int selectedIndex;
  final List<GlobalKey> tabKeys;
  final double barWidth;
  final double barHeight;

  @override
  State<_LiquidIndicator> createState() => _LiquidIndicatorState();
}

class _LiquidIndicatorState extends State<_LiquidIndicator> {
  double _left = 0;
  double _width = 48;

  @override
  void initState() {
    super.initState();
    _scheduleMeasure();
  }

  @override
  void didUpdateWidget(covariant _LiquidIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex ||
        oldWidget.barWidth != widget.barWidth) {
      _scheduleMeasure();
    }
  }

  void _scheduleMeasure() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _measure();
    });
  }

  void _measure() {
    final i = widget.selectedIndex.clamp(0, widget.tabKeys.length - 1);
    final ctx = widget.tabKeys[i].currentContext;
    final stackBox = context.findRenderObject() as RenderBox?;
    if (ctx == null || stackBox == null || !stackBox.hasSize) {
      // Fallback: equal slots.
      final slot = widget.barWidth / widget.tabCount;
      setState(() {
        _width = slot * 0.72;
        _left = slot * i + (slot - _width) / 2;
      });
      return;
    }
    final tabBox = ctx.findRenderObject() as RenderBox?;
    if (tabBox == null || !tabBox.hasSize) return;
    final origin = tabBox.localToGlobal(Offset.zero, ancestor: stackBox);
    final w = tabBox.size.width * 0.78;
    final left = origin.dx + (tabBox.size.width - w) / 2;
    setState(() {
      _width = w;
      _left = left;
    });
  }

  @override
  Widget build(BuildContext context) {
    final h = (widget.barHeight - 4).clamp(36.0, 56.0);
    return IgnorePointer(
      child: AnimatedPositioned(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        left: _left,
        top: (widget.barHeight - h) / 2,
        width: _width,
        height: h,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(h / 2),
            // Soft white selected lens — fill + shadow only (no rim).
            boxShadow: LaniSurfaces.elevationSoft,
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFFFFFFFF),
                Color(0xFFF2F2F7),
                Color(0xFFE8E8ED),
              ],
              stops: [0.0, 0.45, 1.0],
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
    required this.onTap,
  });

  final LaniGlassDockTab tab;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected
        ? accent
        : const Color(0xFF3C3C43).withValues(alpha: 0.72);
    final iconData = selected ? (tab.activeIcon ?? tab.icon) : tab.icon;

    return Semantics(
      button: true,
      selected: selected,
      label: tab.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              height: 28,
              width: 44,
              child: LaniCountBadge(
                count: tab.badge,
                child: Icon(iconData, size: 22, color: color),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              tab.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: color,
                height: 1.05,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
