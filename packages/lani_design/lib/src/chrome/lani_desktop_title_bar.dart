import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:lani_design/src/brand/lani_brand_mark.dart';
import 'package:lani_design/src/motion/lani_motion.dart';
import 'package:lani_design/src/tokens.dart';

/// Height of [LaniDesktopTitleBar] — keep in sync with desktop shell padding.
const double kLaniDesktopTitleBarHeight = 40;

/// Shared Lani desktop window chrome (replaces OS title bar).
///
/// Apps wire [onDragStart], [onMinimize], [onToggleMaximize], [onClose] via
/// `window_manager` (or platform channel). The bar itself stays in the kit so
/// buyer / supplier / staff / POS share one look.
class LaniDesktopTitleBar extends StatelessWidget {
  const LaniDesktopTitleBar({
    super.key,
    required this.title,
    this.brand = LaniAppBrand.buyer,
    this.subtitle,
    this.trailing = const [],
    this.isMaximized = false,
    this.showBrandMark = true,
    this.onDragStart,
    this.onDoubleTap,
    this.onMinimize,
    this.onToggleMaximize,
    this.onClose,
  });

  final String title;
  final LaniAppBrand brand;
  final String? subtitle;
  final List<Widget> trailing;
  final bool isMaximized;
  final bool showBrandMark;
  final VoidCallback? onDragStart;
  final VoidCallback? onDoubleTap;
  final VoidCallback? onMinimize;
  final VoidCallback? onToggleMaximize;
  final VoidCallback? onClose;

  Color get _accent => switch (brand) {
        LaniAppBrand.buyer => LaniOcean.primary,
        LaniAppBrand.supplier => LaniSupplier.primary,
        LaniAppBrand.staff => LaniStaff.primary,
        LaniAppBrand.pos => LaniPos.primary,
      };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: LaniOcean.surface,
      elevation: 0,
      child: SizedBox(
        height: kLaniDesktopTitleBarHeight,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: LaniOcean.surface,
            border: Border(
              bottom: BorderSide(color: LaniOcean.line.withValues(alpha: 0.65)),
            ),
          ),
          child: Row(
            children: [
              // Brand accent strip — Lani, not OS.
              ColoredBox(
                color: _accent,
                child: const SizedBox(width: 3, height: double.infinity),
              ),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanStart: onDragStart == null ? null : (_) => onDragStart!(),
                  onDoubleTap: onDoubleTap ?? onToggleMaximize,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(start: 10, end: 8),
                    child: Row(
                      children: [
                        if (showBrandMark) ...[
                          LaniBrandMark(
                            size: 18,
                            brand: brand,
                            color: _accent,
                            radius: 5,
                          ),
                          const SizedBox(width: 8),
                        ],
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.15,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                        if (subtitle != null && subtitle!.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: _accent,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              ...trailing,
              _WindowChromeButton(
                tooltip: 'Minimize',
                icon: FLucideIcons.minus,
                onPressed: onMinimize,
              ),
              _WindowChromeButton(
                tooltip: isMaximized ? 'Restore' : 'Maximize',
                icon: isMaximized
                    ? FLucideIcons.copyMinus
                    : FLucideIcons.square,
                onPressed: onToggleMaximize,
              ),
              _WindowChromeButton(
                tooltip: 'Close',
                icon: FLucideIcons.x,
                danger: true,
                onPressed: onClose,
              ),
              const SizedBox(width: 4),
            ],
          ),
        ),
      ),
    );
  }
}

/// Wraps [child] under a fixed Lani title bar for desktop shells.
class LaniDesktopShell extends StatelessWidget {
  const LaniDesktopShell({
    super.key,
    required this.titleBar,
    required this.child,
  });

  final Widget titleBar;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        titleBar,
        Expanded(child: child),
      ],
    );
  }
}

class _WindowChromeButton extends StatelessWidget {
  const _WindowChromeButton({
    required this.icon,
    required this.tooltip,
    this.onPressed,
    this.danger = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final idle = LaniOcean.ink2.withValues(alpha: 0.72);
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 400),
      child: LaniTapScale(
        enabled: onPressed != null,
        onTap: onPressed,
        child: SizedBox(
          width: 40,
          height: kLaniDesktopTitleBarHeight,
          child: Center(
            child: Icon(
              icon,
              size: 14,
              color: danger ? LaniOcean.danger : idle,
            ),
          ),
        ),
      ),
    );
  }
}
