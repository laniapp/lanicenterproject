import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

const _kMode = 'desktop_window_mode';
const _kW = 'desktop_win_w';
const _kH = 'desktop_win_h';
const _kX = 'desktop_win_x';
const _kY = 'desktop_win_y';

const desktopModeWindowed = 'windowed';
const desktopModeBorderless = 'borderless_fullscreen';

bool get isDesktopOs =>
    !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

/// Desktop window bootstrap + F11 borderless fullscreen toggle.
class DesktopWindow {
  DesktopWindow._();

  static Future<void> init({required String title}) async {
    if (!isDesktopOs) return;
    await windowManager.ensureInitialized();

    const min = Size(1024, 640);
    final prefs = await SharedPreferences.getInstance();
    final mode = prefs.getString(_kMode) ?? desktopModeWindowed;
    final w = prefs.getDouble(_kW);
    final h = prefs.getDouble(_kH);
    final x = prefs.getDouble(_kX);
    final y = prefs.getDouble(_kY);
    final hasSize = w != null && h != null && w >= min.width && h >= min.height;
    final hasPos = x != null && y != null;

    final opts = WindowOptions(
      title: title,
      minimumSize: min,
      size: hasSize ? Size(w, h) : const Size(1280, 800),
      center: !hasPos,
      // Always hide OS caption — LaniDesktopTitleBar owns chrome.
      titleBarStyle: TitleBarStyle.hidden,
      // Opaque canvas avoids black/transparent DWM flashes on resize.
      backgroundColor: const Color(0xFFF2F2F7),
      windowButtonVisibility: false,
    );

    await windowManager.waitUntilReadyToShow(opts, () async {
      if (hasPos) {
        await windowManager.setPosition(Offset(x, y));
      }
      await _enforceLaniChrome();
      await applyMode(mode, persist: false);
      await windowManager.show();
      await windowManager.focus();
      // Re-assert after show — Windows sometimes restores the caption.
      await _enforceLaniChrome();
    });
  }

  static Future<void> _enforceLaniChrome() async {
    await windowManager.setTitleBarStyle(TitleBarStyle.hidden);
    await windowManager.setBackgroundColor(const Color(0xFFF2F2F7));
    try {
      // Removes the native caption completely; LaniDesktopTitleBar owns chrome.
      await windowManager.setAsFrameless();
      await windowManager.setResizable(true);
      await windowManager.setHasShadow(true);
    } catch (_) {}
  }

  static Future<void> applyMode(String mode, {bool persist = true}) async {
    if (!isDesktopOs) return;
    // Never restore OS title bar — custom Lani chrome only.
    await _enforceLaniChrome();
    if (mode == desktopModeBorderless) {
      await windowManager.setFullScreen(true);
    } else {
      await windowManager.setFullScreen(false);
    }
    if (persist) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kMode, mode);
    }
  }

  static Future<void> toggleMode() async {
    if (!isDesktopOs) return;
    final prefs = await SharedPreferences.getInstance();
    final current = prefs.getString(_kMode) ?? desktopModeWindowed;
    await persistBounds();
    if (current == desktopModeBorderless) {
      await applyMode(desktopModeWindowed);
    } else {
      await applyMode(desktopModeBorderless);
    }
  }

  static Future<void> persistBounds() async {
    if (!isDesktopOs) return;
    try {
      final fullscreen = await windowManager.isFullScreen();
      if (fullscreen) return;
      final size = await windowManager.getSize();
      final pos = await windowManager.getPosition();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_kW, size.width);
      await prefs.setDouble(_kH, size.height);
      await prefs.setDouble(_kX, pos.dx);
      await prefs.setDouble(_kY, pos.dy);
    } catch (_) {}
  }
}

/// F11 toggles `windowed` ↔ `borderless_fullscreen` and persists the mode.
class DesktopWindowScope extends StatefulWidget {
  const DesktopWindowScope({super.key, required this.child});

  final Widget child;

  @override
  State<DesktopWindowScope> createState() => _DesktopWindowScopeState();
}

class _DesktopWindowScopeState extends State<DesktopWindowScope>
    with WindowListener {
  final _focus = FocusNode();
  bool _f11Down = false;
  bool _toggling = false;

  @override
  void initState() {
    super.initState();
    if (isDesktopOs) {
      windowManager.addListener(this);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    if (isDesktopOs) windowManager.removeListener(this);
    _focus.dispose();
    super.dispose();
  }

  @override
  void onWindowMoved() {
    DesktopWindow.persistBounds();
  }

  @override
  void onWindowResized() {
    DesktopWindow.persistBounds();
  }

  Future<void> _toggle() async {
    if (_toggling) return;
    _toggling = true;
    try {
      await DesktopWindow.toggleMode();
    } finally {
      _toggling = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!isDesktopOs) return widget.child;
    return KeyboardListener(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: (event) {
        if (event.logicalKey != LogicalKeyboardKey.f11) return;
        if (event is KeyDownEvent) {
          if (!_f11Down) {
            _f11Down = true;
            _toggle();
          }
        } else if (event is KeyUpEvent) {
          _f11Down = false;
        }
      },
      child: widget.child,
    );
  }
}
