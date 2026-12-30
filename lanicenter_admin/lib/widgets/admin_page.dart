import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';
import 'package:lanicenter_admin/widgets/admin_hover.dart';

/// Kit buttons use [Flexible] and throw when a [Row] gives them infinite width.
/// Cap the width so a toolbar action stays a desktop control.
class AdminActionSlot extends StatelessWidget {
  const AdminActionSlot({super.key, required this.child, this.maxWidth = 280});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    );
  }
}

/// Header icon for [AdminPage] — never [FHeaderAction] (no FHeader ancestor).
class AdminHeaderAction extends StatelessWidget {
  const AdminHeaderAction({
    super.key,
    required this.icon,
    required this.onPress,
    this.tooltip,
  });

  final Widget icon;
  final VoidCallback? onPress;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final child = LaniSpringTap(
      enabled: onPress != null,
      onTap: onPress == null
          ? null
          : () {
              LaniMotion.lightHaptic();
              onPress!();
            },
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: IconTheme(
          data: IconThemeData(
            size: 22,
            color: Theme.of(context).colorScheme.onSurface,
          ),
          child: icon,
        ),
      ),
    );
    if (tooltip == null || tooltip!.trim().isEmpty) return child;
    return Semantics(button: true, label: tooltip, child: child);
  }
}

/// Opens the phone shell drawer from nested page chrome.
class AdminShellScope extends InheritedWidget {
  const AdminShellScope({
    super.key,
    required this.openDrawer,
    required super.child,
  });

  final VoidCallback? openDrawer;

  static AdminShellScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AdminShellScope>();

  static void openDrawerOf(BuildContext context) {
    maybeOf(context)?.openDrawer?.call();
  }

  @override
  bool updateShouldNotify(AdminShellScope oldWidget) =>
      openDrawer != oldWidget.openDrawer;
}

/// Menu button for phone shell drawer; empty on tablet/desktop.
class AdminMenuButton extends StatelessWidget {
  const AdminMenuButton({super.key});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (!LaniBreakpoints.isPhone(width)) return const SizedBox.shrink();
    final scope = AdminShellScope.maybeOf(context);
    if (scope?.openDrawer == null) return const SizedBox.shrink();
    return LaniSpringTap(
      onTap: scope!.openDrawer!,
      child: const Padding(
        padding: EdgeInsets.all(8),
        child: Icon(FLucideIcons.menu),
      ),
    );
  }
}

String? _titleAsString(Widget title) {
  if (title is! Text) return null;
  final t = title;
  if (t.data != null && t.data!.isNotEmpty) return t.data;
  if (t.textSpan != null) {
    final buffer = StringBuffer();
    t.textSpan!.visitChildren((span) {
      if (span is TextSpan && span.text != null) buffer.write(span.text);
      return true;
    });
    final s = buffer.toString();
    return s.isEmpty ? null : s;
  }
  return null;
}

/// LaniCompactBar row with phone drawer menu instead of back.
class _AdminDrawerCompactBar extends StatelessWidget
    implements PreferredSizeWidget {
  const _AdminDrawerCompactBar({
    required this.title,
    this.actions = const [],
  });

  final String title;
  final List<Widget> actions;

  @override
  Size get preferredSize => const Size.fromHeight(52);

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return LaniGlassBar(
      bottomBorder: false,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 56,
          child: Row(
            children: [
              const AdminMenuButton(),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 18,
                    letterSpacing: -0.3,
                    color: onSurface,
                  ),
                ),
              ),
              ...actions,
              const SizedBox(width: 4),
            ],
          ),
        ),
      ),
    );
  }
}

/// AppBar that shows the phone drawer menu when inside [AdminShellScope].
class AdminAppBar extends StatelessWidget implements PreferredSizeWidget {
  const AdminAppBar({
    super.key,
    required this.title,
    this.actions,
    this.bottom,
  });

  final Widget title;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;

  static const _compactHeight = 56.0;

  @override
  Size get preferredSize => Size.fromHeight(
        _compactHeight + (bottom?.preferredSize.height ?? 0),
      );

  @override
  Widget build(BuildContext context) {
    final phone = LaniBreakpoints.isPhone(MediaQuery.sizeOf(context).width);
    final hasDrawer = AdminShellScope.maybeOf(context)?.openDrawer != null;
    final titleStr = _titleAsString(title);
    final barActions = actions ?? const <Widget>[];

    if (titleStr == null || bottom != null) {
      return AppBar(
        automaticallyImplyLeading: !(phone && hasDrawer),
        leading: phone && hasDrawer ? const AdminMenuButton() : null,
        title: title,
        actions: actions,
        bottom: bottom,
      );
    }

    final PreferredSizeWidget bar = phone && hasDrawer
        ? _AdminDrawerCompactBar(title: titleStr, actions: barActions)
        : LaniCompactBar(title: titleStr, actions: barActions);

    if (bottom == null) return bar;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [bar, bottom!],
    );
  }
}

/// Page chrome. One skeleton for every desk: title, optional toolbar, body.
class AdminPage extends ConsumerWidget {
  const AdminPage({
    super.key,
    required this.title,
    required this.child,
    this.toolbar,
    this.actions = const [],
    this.onRefresh,
    this.footer,
    this.nested = false,
    this.onBack,
  });

  final String title;
  final Widget child;

  /// Optional filter row under the title (search + chips + pills).
  final Widget? toolbar;
  final List<Widget> actions;
  final Future<void> Function()? onRefresh;
  final Widget? footer;

  /// Use nested header (back / detail routes). Also implied when [onBack] is set.
  final bool nested;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final width = MediaQuery.sizeOf(context).width;
    final phone = LaniBreakpoints.isPhone(width);
    final desktop = LaniBreakpoints.isDesktop(width);
    final pad = LaniBreakpoints.ofWidth(width).pagePadding;
    final scope = AdminShellScope.maybeOf(context);
    final showMenu = phone && scope?.openDrawer != null;
    final VoidCallback? backAction = onBack ??
        (nested ? () => Navigator.of(context).maybePop() : null);
    final showDesktopBack = desktop && backAction != null;
    final useNested = nested || onBack != null || showMenu;

    final suffixes = <Widget>[
      if (onRefresh != null)
        _AdminRefreshButton(onRefresh: onRefresh!, desktop: desktop),
      ...actions,
    ];

    final showBack = !showMenu && useNested && !showDesktopBack;
    final scheme = Theme.of(context).colorScheme;
    final backLabel = ref.watch(stringsProvider).tr('back');
    final header = desktop
        ? Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 16, 0),
            child: Row(
              children: [
                if (showDesktopBack)
                  LaniSpringTap(
                    onTap: () {
                      LaniMotion.lightHaptic();
                      backAction();
                    },
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(end: 12),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          LaniDirectionalIcons.arrowBack(
                            color: LaniStaff.primary,
                            size: 18,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            backLabel,
                            style: const TextStyle(
                              color: LaniStaff.primary,
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 28,
                      letterSpacing: -0.4,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                ...suffixes,
              ],
            ),
          )
        : LaniGlassBar(
            bottomBorder: false,
            child: SafeArea(
              bottom: false,
              child: SizedBox(
                height: 56,
                child: Row(
                  children: [
                    if (showMenu)
                      const AdminMenuButton()
                    else if (showBack)
                      LaniSpringTap(
                        onTap: backAction ??
                            () => Navigator.of(context).maybePop(),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: LaniDirectionalIcons.arrowBack(
                            color: LaniStaff.primary,
                            size: 22,
                          ),
                        ),
                      )
                    else
                      const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 18,
                          letterSpacing: -0.3,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    ...suffixes,
                    const SizedBox(width: 4),
                  ],
                ),
              ),
            ),
          );
    final bodyPad = EdgeInsets.fromLTRB(
      desktop ? 28 : pad,
      desktop ? 16 : (phone ? 12 : 16),
      desktop ? 28 : pad,
      desktop ? 28 : (phone ? 12 : 16),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (desktop)
          ColoredBox(color: LaniColors.canvas, child: header)
        else
          ColoredBox(color: scheme.surface, child: header),
        Expanded(
          child: ColoredBox(
            color: desktop ? LaniColors.canvas : scheme.surface,
            child: Padding(
              padding: bodyPad,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (toolbar != null) ...[
                    toolbar!,
                    SizedBox(height: desktop ? 16 : 12),
                  ],
                  Expanded(
                    child: LaniFadeRise(
                      duration: LaniMotion.normal,
                      child: child,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        ?footer,
      ],
    );
  }
}

/// Shared search + filter + pill row for every list desk.
class AdminToolbar extends StatelessWidget {
  const AdminToolbar({
    super.key,
    this.search,
    this.filters = const [],
    this.actions = const [],
  });

  final Widget? search;
  final List<Widget> filters;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (search != null)
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 220, maxWidth: 420),
            child: search!,
          ),
        ...filters,
        ...actions,
      ],
    );
  }
}

class _AdminRefreshButton extends StatelessWidget {
  const _AdminRefreshButton({
    required this.onRefresh,
    required this.desktop,
  });

  final Future<void> Function() onRefresh;
  final bool desktop;

  @override
  Widget build(BuildContext context) {
    final button = LaniSpringTap(
      onTap: () {
        LaniMotion.lightHaptic();
        onRefresh();
      },
      child: desktop
          ? DecoratedBox(
              decoration: BoxDecoration(
                color: LaniSurfaces.fillOf(context),
                borderRadius: BorderRadius.circular(999),
                boxShadow: LaniSurfaces.elevationSoft,
              ),
              child: const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(FLucideIcons.refreshCw, size: 16),
              ),
            )
          : const Padding(
              padding: EdgeInsets.all(12),
              child: Icon(FLucideIcons.refreshCw, size: 22),
            ),
    );
    if (!desktop) return button;
    return AdminHover(
      borderRadius: BorderRadius.circular(999),
      idleColor: Colors.transparent,
      hoverColor: LaniStaff.primarySoft.withValues(alpha: 0.65),
      scaleOnHover: 1.06,
      child: button,
    );
  }
}

/// Hug-width action. Kit buttons contain [Flexible] and stretch to the
/// full row when they sit in a [Wrap].
class AdminPillButton extends StatefulWidget {
  const AdminPillButton({
    super.key,
    required this.label,
    required this.onPress,
    this.filled = false,
  });

  final String label;
  final VoidCallback? onPress;
  final bool filled;

  @override
  State<AdminPillButton> createState() => _AdminPillButtonState();
}

class _AdminPillButtonState extends State<AdminPillButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPress != null;
    const softFill = Color(0xFFFFE4E8);
    final base = widget.filled ? LaniStaff.primary : softFill;
    final background = !enabled
        ? base.withValues(alpha: 0.45)
        : _hover
            ? (widget.filled
                ? Color.lerp(LaniStaff.primary, Colors.black, 0.06)!
                : const Color(0xFFFFD6DC))
            : base;
    final foreground = widget.filled ? Colors.white : LaniStaff.primary;
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      child: MouseRegion(
        cursor:
            enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: enabled ? (_) => setState(() => _hover = true) : null,
        onExit: enabled ? (_) => setState(() => _hover = false) : null,
        child: AnimatedScale(
          scale: enabled && _hover ? 1.03 : 1,
          duration: LaniMotion.fast,
          curve: LaniMotion.easeOut,
          child: LaniSpringTap(
            enabled: enabled,
            onTap: widget.onPress == null
                ? null
                : () {
                    LaniMotion.lightHaptic();
                    widget.onPress!();
                  },
            child: AnimatedContainer(
              duration: LaniMotion.fast,
              curve: LaniMotion.easeOut,
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(999),
                boxShadow: enabled
                    ? (_hover
                        ? [
                            ...LaniSurfaces.elevationSoft,
                            BoxShadow(
                              color: LaniStaff.primary.withValues(alpha: 0.12),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ]
                        : LaniSurfaces.elevationSoft)
                    : null,
              ),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: AnimatedDefaultTextStyle(
                  duration: LaniMotion.fast,
                  curve: LaniMotion.easeOut,
                  style: TextStyle(
                    color: foreground,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                  child: Text(widget.label),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Destructive hug-width pill — same padding as [AdminPillButton].
class AdminDestructivePill extends StatefulWidget {
  const AdminDestructivePill({
    super.key,
    required this.label,
    required this.onPress,
  });

  final String label;
  final VoidCallback? onPress;

  @override
  State<AdminDestructivePill> createState() => _AdminDestructivePillState();
}

class _AdminDestructivePillState extends State<AdminDestructivePill> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPress != null;
    const base = LaniStaff.primary;
    final background = !enabled
        ? base.withValues(alpha: 0.45)
        : _hover
            ? Color.lerp(base, Colors.black, 0.08)!
            : base;
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      child: MouseRegion(
        cursor:
            enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: enabled ? (_) => setState(() => _hover = true) : null,
        onExit: enabled ? (_) => setState(() => _hover = false) : null,
        child: AnimatedScale(
          scale: enabled && _hover ? 1.03 : 1,
          duration: LaniMotion.fast,
          curve: LaniMotion.easeOut,
          child: LaniSpringTap(
            enabled: enabled,
            onTap: widget.onPress == null
                ? null
                : () {
                    LaniMotion.lightHaptic();
                    widget.onPress!();
                  },
            child: AnimatedContainer(
              duration: LaniMotion.fast,
              curve: LaniMotion.easeOut,
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(999),
                boxShadow: enabled ? LaniSurfaces.elevationSoft : null,
              ),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Text(
                  widget.label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Responsive card grid — 2 or 4 columns so a set of four stays even.
class AdminStatGrid extends StatelessWidget {
  const AdminStatGrid({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final cols = w >= 880
            ? 4
            : w >= 520
                ? 2
                : 1;
        const gap = 12.0;
        // Floor so Wrap never overflows by a sub-pixel and clips the last tile.
        final tileW =
            ((w - gap * (cols - 1)) / cols).floorToDouble().clamp(0.0, w);
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final c in children) SizedBox(width: tileW, child: c),
          ],
        );
      },
    );
  }
}
