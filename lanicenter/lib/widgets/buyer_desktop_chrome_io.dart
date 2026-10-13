import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/services/desktop_window.dart';
import 'package:window_manager/window_manager.dart';

/// Buyer desktop shell: Lani title bar + no OS caption.
class BuyerDesktopChrome extends StatefulWidget {
  const BuyerDesktopChrome({
    super.key,
    required this.title,
    required this.child,
    this.subtitle = 'Buyer',
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  State<BuyerDesktopChrome> createState() => _BuyerDesktopChromeState();
}

class _BuyerDesktopChromeState extends State<BuyerDesktopChrome>
    with WindowListener {
  bool _maximized = false;

  @override
  void initState() {
    super.initState();
    if (!isDesktopOs) return;
    windowManager.addListener(this);
    _refreshMaximized();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await windowManager.setTitleBarStyle(TitleBarStyle.hidden);
        await windowManager.setAsFrameless();
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    if (isDesktopOs) windowManager.removeListener(this);
    super.dispose();
  }

  Future<void> _refreshMaximized() async {
    if (!isDesktopOs) return;
    try {
      final m = await windowManager.isMaximized();
      if (mounted && m != _maximized) setState(() => _maximized = m);
    } catch (_) {}
  }

  @override
  void onWindowMaximize() => _refreshMaximized();

  @override
  void onWindowUnmaximize() => _refreshMaximized();

  @override
  void onWindowRestore() => _refreshMaximized();

  Future<void> _toggleMaximize() async {
    if (!isDesktopOs) return;
    if (await windowManager.isMaximized()) {
      await windowManager.unmaximize();
    } else {
      await windowManager.maximize();
    }
    await _refreshMaximized();
  }

  @override
  Widget build(BuildContext context) {
    if (!isDesktopOs || kIsWeb) return widget.child;
    return LaniDesktopShell(
      titleBar: LaniDesktopTitleBar(
        title: widget.title,
        brand: LaniAppBrand.buyer,
        subtitle: widget.subtitle,
        isMaximized: _maximized,
        onDragStart: () {
          windowManager.startDragging();
        },
        onDoubleTap: _toggleMaximize,
        onMinimize: () => windowManager.minimize(),
        onToggleMaximize: _toggleMaximize,
        onClose: () => windowManager.close(),
      ),
      child: widget.child,
    );
  }
}
