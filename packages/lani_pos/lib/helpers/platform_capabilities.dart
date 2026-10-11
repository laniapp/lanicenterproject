import 'dart:io';

import 'package:flutter/foundation.dart';

/// Test-only host class override for phone-shell / Windows capability proofs.
enum PosHostClass {
  /// Use real [Platform] / [kIsWeb] detection.
  auto,

  /// Android/iOS phone capabilities (no Server Manager, camera yes, no stickers).
  phone,

  /// Windows POS desktop (no Server Manager, stickers yes).
  windowsPc,

  /// Linux desktop (Server Manager yes, no stickers).
  linuxPc,
}

/// Single source of truth for phone ↔ PC POS capabilities.
///
/// Hardware-only features stay gated; product features should work on both.
class PosPlatform {
  PosPlatform._();

  static PosHostClass _debugHost = PosHostClass.auto;

  /// Override host class for widget/contract tests. Always clear in tearDown.
  @visibleForTesting
  static void debugSetHostClass(PosHostClass host) {
    _debugHost = host;
  }

  /// Clear [debugSetHostClass] override (restore real platform detection).
  @visibleForTesting
  static void debugClearHostClass() {
    _debugHost = PosHostClass.auto;
  }

  static bool get isMobile {
    switch (_debugHost) {
      case PosHostClass.phone:
        return true;
      case PosHostClass.windowsPc:
      case PosHostClass.linuxPc:
        return false;
      case PosHostClass.auto:
        return !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    }
  }

  static bool get isDesktop {
    switch (_debugHost) {
      case PosHostClass.phone:
        return false;
      case PosHostClass.windowsPc:
      case PosHostClass.linuxPc:
        return true;
      case PosHostClass.auto:
        return !kIsWeb &&
            (Platform.isWindows || Platform.isLinux || Platform.isMacOS);
    }
  }

  static bool get isWindows {
    switch (_debugHost) {
      case PosHostClass.windowsPc:
        return true;
      case PosHostClass.phone:
      case PosHostClass.linuxPc:
        return false;
      case PosHostClass.auto:
        return !kIsWeb && Platform.isWindows;
    }
  }

  static bool get isLinux {
    switch (_debugHost) {
      case PosHostClass.linuxPc:
        return true;
      case PosHostClass.phone:
      case PosHostClass.windowsPc:
        return false;
      case PosHostClass.auto:
        return !kIsWeb && Platform.isLinux;
    }
  }

  /// Display name for cloud device registration / sync heartbeat.
  static String get deviceDisplayName =>
      isMobile ? 'Lani POS Phone' : 'Lani POS PC';

  /// Camera capture for product photos (gallery works on both).
  static bool get supportsCameraCapture => isMobile;

  /// Win32 / TSPL sticker printers (Windows only — not Linux/macOS desktop).
  static bool get supportsStickerPrinters => isWindows;

  /// PDF preview / system print / share (phone + PC).
  static bool get supportsPdfPrint => true;

  /// Nest API Server Manager (`systemctl` host control) — Linux desktop only.
  /// Windows POS does not ship systemctl; hide the drawer entry there.
  static bool get supportsServerManager => isLinux;

  /// window_manager fullscreen / F11 chrome.
  static bool get supportsWindowChrome => isDesktop;
}
