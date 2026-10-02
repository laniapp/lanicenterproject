import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:io';
import 'package:window_manager/window_manager.dart';

/// A widget that handles full screen toggling with F11 key on desktop platforms
class FullScreenToggleWrapper extends StatefulWidget {
  final Widget child;

  const FullScreenToggleWrapper({
    super.key,
    required this.child,
  });

  @override
  State<FullScreenToggleWrapper> createState() => _FullScreenToggleWrapperState();
}

class _FullScreenToggleWrapperState extends State<FullScreenToggleWrapper> with WindowListener {
  bool? _isFullScreen;
  // Keep a single focus node to avoid recreating each build
  final FocusNode _focusNode = FocusNode();
  // Track key-down state to ignore key auto-repeat
  bool _f11Down = false;
  bool _escDown = false;

  @override
  void initState() {
    super.initState();
    // Ensure our listener can receive keyboard focus
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
    // Only add window listener on desktop platforms
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      // Delay initialization slightly to ensure context is ready
      Future.microtask(() {
        if (mounted) {
          windowManager.addListener(this);
          _initWindowManager();
        }
      });
    }
  }

  @override
  void dispose() {
    // Remove window listener when widget is disposed
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      windowManager.removeListener(this);
    }
  _focusNode.dispose();
    super.dispose();
  }

  // Initialize window manager with focus on taskbar visibility
  Future<void> _initWindowManager() async {
    try {
      // Check if already in fullscreen
      final isFullScreen = await windowManager.isFullScreen();
      setState(() {
        _isFullScreen = isFullScreen;
      });
      // Always ensure the window is visible in taskbar regardless of mode
      await windowManager.setSkipTaskbar(false);
      await windowManager.setTitle("Lani POS");
      // Set proper window state based on fullscreen status
      if (isFullScreen) {
        // If we're meant to be in full screen, ensure that's the case
        await windowManager.setFullScreen(true);
      } else {
        // Configure window mode properties
        await windowManager.setTitleBarStyle(TitleBarStyle.normal);
        await windowManager.setAlwaysOnTop(false);
        await windowManager.setSize(const Size(1280, 800));
        await windowManager.center();
      }
    } catch (e) {
      // Fallback if there's any error
      debugPrint('Error initializing window manager: $e');
      setState(() {
        _isFullScreen = true;
      });
      await windowManager.setFullScreen(true);
    }
  }

  // Track if we're currently handling a toggle operation
  bool _isToggling = false;
  
  // Toggle full screen mode with improved taskbar handling
  Future<void> _toggleFullScreen() async {
    // If we're already toggling, don't allow another toggle
    if (_isToggling || !mounted) return;
    _isToggling = true;
    try {
      if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
        // Default to false if null
        final wasFullScreen = _isFullScreen ?? false;
        _isFullScreen = !wasFullScreen;
        if (_isFullScreen == true) {
          // Going to full screen
          await windowManager.setSkipTaskbar(false);
          await windowManager.setFullScreen(true);
          _focusNode.requestFocus();
        } else {
          // Exiting full screen - proper window mode restoration sequence
          await windowManager.setFullScreen(false);
          await Future.delayed(const Duration(milliseconds: 150));
          if (!mounted) return;
          await windowManager.setSkipTaskbar(false);
          await windowManager.setTitle("Lani POS");
          await windowManager.setTitleBarStyle(TitleBarStyle.normal);
          await windowManager.setResizable(true);
          await windowManager.setSize(const Size(1280, 800));
          await windowManager.center();
          await windowManager.focus();
          await windowManager.show();
          _focusNode.requestFocus();
        }
      }
    } finally {
      if (mounted) {
        _isToggling = false;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Use KeyboardListener and a persistent FocusNode
    return KeyboardListener(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: (KeyEvent event) {
        // If not initialized, ignore key events
        if (_isFullScreen == null) return;
        // Handle F11 press/release without repeat
        if (event.logicalKey == LogicalKeyboardKey.f11) {
          if (event is KeyDownEvent) {
            if (!_f11Down) {
              _f11Down = true;
              Future.microtask(() => _toggleFullScreen());
            }
          } else if (event is KeyUpEvent) {
            _f11Down = false;
          }
          return; // handled
        }

        // Handle ESC press/release without repeat (only active in fullscreen)
        if (event.logicalKey == LogicalKeyboardKey.escape && _isFullScreen == true) {
          if (event is KeyDownEvent) {
            if (!_escDown) {
              _escDown = true;
              Future.microtask(() => _toggleFullScreen());
            }
          } else if (event is KeyUpEvent) {
            _escDown = false;
          }
          return; // handled
        }
      },
      child: widget.child,
    );
  }

  // WindowListener methods
  @override
  void onWindowEnterFullScreen() {
    setState(() => _isFullScreen = true);
  }

  @override
  void onWindowLeaveFullScreen() {
    if (!mounted) return;
    
    setState(() => _isFullScreen = false);
    
    // Complete window restoration process
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      
      try {
        // Ensure taskbar registration first - this is critical
        await windowManager.setSkipTaskbar(false);
        
        // Wait briefly for the window to properly register
        await Future.delayed(const Duration(milliseconds: 100));
        
        // Configure window properties for normal mode
        await windowManager.setTitle("Lani POS");
        await windowManager.setTitleBarStyle(TitleBarStyle.normal);
        await windowManager.setSize(const Size(1280, 800));
        await windowManager.center();
        
        // Ensure the window is visible and focused
        await windowManager.show();
        await windowManager.focus();
      } catch (e) {
        debugPrint('Error during onWindowLeaveFullScreen: $e');
      }
    });
  }
}
