// File: lib/providers/vertical_provider.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/models/app_vertical.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kVerticalKey = 'lani_app_vertical';

class AppVerticalNotifier extends StateNotifier<AppVertical> {
  AppVerticalNotifier() : super(AppVertical.shop) {
    _hydrate();
  }

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final v = AppVerticalXParse.fromStorage(prefs.getString(_kVerticalKey));
      if (mounted) state = v;
    } catch (_) {}
  }

  Future<void> setVertical(AppVertical v) async {
    if (state == v) return;
    state = v;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kVerticalKey, v.storageKey);
    } catch (_) {}
  }
}

final appVerticalProvider =
    StateNotifierProvider<AppVerticalNotifier, AppVertical>(
  (ref) => AppVerticalNotifier(),
);
