import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lanicenter_admin/core/theme/app_theme.dart';

/// Edge panel that slides on [LaniMotion.fast] with [LaniMotion.easeOut].
///
/// Material [Drawer] reveals with a width factor, which clips and reflows the
/// panel. This keeps the panel's width and eases it in from the start or end
/// edge so Kurdish and Arabic layouts move with the locale.
class AdminEaseDrawer extends StatefulWidget {
  const AdminEaseDrawer({
    super.key,
    required this.open,
    required this.onClose,
    required this.child,
    required this.panelWidth,
    this.fromEnd = false,
    this.background,
  });

  final bool open;
  final VoidCallback onClose;
  final Widget child;
  final double panelWidth;
  final bool fromEnd;
  final Color? background;

  @override
  State<AdminEaseDrawer> createState() => _AdminEaseDrawerState();
}

class _AdminEaseDrawerState extends State<AdminEaseDrawer>
    with SingleTickerProviderStateMixin {
  final FocusNode _focus = FocusNode(debugLabel: 'adminEaseDrawer');
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: LaniMotion.fast,
    reverseDuration: LaniMotion.fast,
    value: widget.open ? 1 : 0,
  );
  late final CurvedAnimation _motion = CurvedAnimation(
    parent: _controller,
    curve: LaniMotion.easeOut,
    reverseCurve: LaniMotion.easeOut,
  );

  @override
  void didUpdateWidget(covariant AdminEaseDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.open == widget.open) return;
    _syncOpen();
    if (widget.open) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.open) _focus.requestFocus();
      });
    } else {
      _focus.unfocus();
    }
  }

  void _syncOpen() {
    final reduce = LaniMotion.reduced(context);
    final duration = reduce ? LaniMotion.instant : LaniMotion.fast;
    _controller.duration = duration;
    _controller.reverseDuration = duration;
    if (widget.open) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = widget.panelWidth;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final sign = widget.fromEnd
        ? (rtl ? -1.0 : 1.0)
        : (rtl ? 1.0 : -1.0);
    final radius = (widget.fromEnd
            ? const BorderRadiusDirectional.horizontal(
                start: Radius.circular(16),
              )
            : const BorderRadiusDirectional.horizontal(
                end: Radius.circular(16),
              ))
        .resolve(Directionality.of(context));
    final background =
        widget.background ?? Theme.of(context).colorScheme.surface;

    return AnimatedBuilder(
      animation: _motion,
      builder: (context, child) {
        final t = _motion.value;
        final interactive = widget.open || _controller.value > 0.001;
        return IgnorePointer(
          ignoring: !interactive,
          child: ExcludeSemantics(
            excluding: !interactive,
            child: ExcludeFocus(
              excluding: !interactive,
              child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.escape): () {
                    if (widget.open) widget.onClose();
                  },
                },
                child: Focus(
                  focusNode: _focus,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Positioned.fill(
                        child: GestureDetector(
                          onTap: interactive ? widget.onClose : null,
                          behavior: interactive
                              ? HitTestBehavior.opaque
                              : HitTestBehavior.deferToChild,
                          child: ColoredBox(
                            color: Colors.black.withValues(alpha: 0.32 * t),
                          ),
                        ),
                      ),
                      Align(
                        alignment: widget.fromEnd
                            ? AlignmentDirectional.centerEnd
                            : AlignmentDirectional.centerStart,
                        child: Transform.translate(
                          offset: Offset(sign * (1 - t) * (width + 12), 0),
                          child: child,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
      child: SizedBox(
        width: width,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: background,
            borderRadius: radius,
            boxShadow: LaniSurfaces.elevationSoft,
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
