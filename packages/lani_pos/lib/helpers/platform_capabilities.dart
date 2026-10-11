import 'dart:io';

import 'package:flutter/foundation.dart';

/// Single source of truth for phone ↔ PC POS capabilities.
///
/// Hardware-only features stay gated; product features should work on both.
class PosPlatform {
  PosPlatform._();

  static bool get isMobile =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  static bool get isDesktop =>
      !kIsWeb &&
      (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  static bool get isWindows => !kIsWeb && Platform.isWindows;

  static bool get isLinux => !kIsWeb && Platform.isLinux;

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
