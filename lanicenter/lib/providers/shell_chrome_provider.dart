import 'package:flutter_riverpod/flutter_riverpod.dart';

/// When true, shell bottom dock (Flutter + native glass overlay) is hidden.
/// Use for auth sheets / fullscreen overlays that still sit on a tab route.
final shellDockSuppressedProvider = StateProvider<bool>((ref) => false);

/// Tab roots that own the bottom dock. Everything else (product, search, …)
/// must not show the dock — especially the native UIWindow overlay.
bool shellPathShowsDock(String path) {
  final p = path.split('?').first;
  const tabs = <String>{
    '/',
    '/categories',
    '/cart',
    '/deals',
    '/wishlist',
    '/profile',
  };
  return tabs.contains(p);
}
