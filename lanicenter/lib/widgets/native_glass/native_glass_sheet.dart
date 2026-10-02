import 'package:lanicenter/widgets/native_glass/liquid_glass_channel.dart';

/// Native Liquid Glass sheet for short pickers (language, etc.).
abstract final class NativeGlassSheet {
  /// Shows a native sheet when on iOS.
  /// Returns selected index, or null if cancelled / unavailable.
  static Future<int?> pickIndex({
    required String title,
    required List<String> items,
    int selectedIndex = 0,
  }) async {
    final r = await LiquidGlassChannel.presentSheetResult(
      title: title,
      items: items,
      selectedIndex: selectedIndex,
    );
    if (!r.available) return null;
    if (r.cancelled) return null;
    return r.index;
  }

  /// Like [pickIndex] but reports whether the native path was used.
  static Future<({int? index, bool usedNative, bool cancelled})> pickIndexDetailed({
    required String title,
    required List<String> items,
    int selectedIndex = 0,
  }) async {
    final r = await LiquidGlassChannel.presentSheetResult(
      title: title,
      items: items,
      selectedIndex: selectedIndex,
    );
    return (
      index: r.index,
      usedNative: r.available,
      cancelled: r.cancelled,
    );
  }
}
