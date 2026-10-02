import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Supplier UI locales: en | ckb (Sorani) | bad (Badînî) | ar — default ckb.
enum AppLang {
  en('en', TextDirection.ltr),
  ckb('ckb', TextDirection.rtl),
  bad('bad', TextDirection.rtl),
  ar('ar', TextDirection.rtl);

  const AppLang(this.code, this.direction);
  final String code;
  final TextDirection direction;

  bool get isRtl => direction == TextDirection.rtl;

  /// Sorani product/catalog fields also serve Badini UI.
  bool get usesSoraniFields => this == AppLang.ckb || this == AppLang.bad;

  String get nativeLabel => switch (this) {
        AppLang.en => 'English',
        AppLang.ckb => 'کوردی سۆرانی',
        AppLang.bad => 'بادینی',
        AppLang.ar => 'العربية',
      };

  Locale get locale => switch (this) {
        AppLang.en => const Locale('en'),
        AppLang.ar => const Locale('ar'),
        AppLang.ckb || AppLang.bad => const Locale('ckb'),
      };

  static const List<AppLang> picker = [
    AppLang.ckb,
    AppLang.bad,
    AppLang.ar,
    AppLang.en,
  ];

  static AppLang fromCode(String? raw) {
    switch ((raw ?? '').toLowerCase().trim()) {
      case 'en':
        return AppLang.en;
      case 'ar':
        return AppLang.ar;
      case 'bad':
      case 'badini':
      case 'bahdini':
        return AppLang.bad;
      case 'ckb':
      case 'ku':
      case 'ckb-iq':
      default:
        return AppLang.ckb;
    }
  }
}

class AppStrings {
  AppStrings(this._map, this.lang, [this._fallback]);

  final Map<String, String> _map;
  final Map<String, String>? _fallback;
  final AppLang lang;

  String tr(String key, [Map<String, String>? vars]) {
    var value = _map[key] ?? _fallback?[key] ?? key;
    if (vars != null) {
      vars.forEach((k, v) {
        value = value.replaceAll('{$k}', v);
      });
    }
    return value;
  }

  /// Alias used by ApiErrors (customer-app parity).
  String t(String key, [Map<String, String>? vars]) => tr(key, vars);

  /// Prefer translated [key]; if missing, use [fallback].
  String softMin(String key, String fallback, [Map<String, String>? vars]) {
    final v = tr(key, vars);
    return v == key ? fallback : v;
  }

  static Future<Map<String, String>> _loadMap(String code) async {
    final raw = await rootBundle.loadString('assets/l10n/$code.json');
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final map = <String, String>{};
    decoded.forEach((k, v) => map[k] = '$v');
    return map;
  }

  static Future<AppStrings> load(AppLang lang) async {
    final map = await _loadMap(lang.code);
    Map<String, String>? fallback;
    if (lang == AppLang.bad) {
      fallback = await _loadMap(AppLang.ckb.code);
    }
    return AppStrings(map, lang, fallback);
  }
}

class LocaleNotifier extends StateNotifier<AppLang> {
  LocaleNotifier() : super(AppLang.ckb) {
    _restore();
  }

  static const _prefsKey = 'sysLang';

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    state = AppLang.fromCode(prefs.getString(_prefsKey));
  }

  Future<void> setLang(AppLang lang) async {
    state = lang;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, lang.code);
  }
}

final localeProvider = StateNotifierProvider<LocaleNotifier, AppLang>((ref) {
  return LocaleNotifier();
});

final stringsProvider = FutureProvider<AppStrings>((ref) async {
  final lang = ref.watch(localeProvider);
  return AppStrings.load(lang);
});

extension StringsX on AsyncValue<AppStrings> {
  String tr(String key, [Map<String, String>? vars]) {
    return maybeWhen(
      data: (s) => s.tr(key, vars),
      orElse: () => key,
    );
  }

  /// Prefer translated [key]; if missing (or strings not loaded), use [fallback].
  String softMin(String key, String fallback, [Map<String, String>? vars]) {
    return maybeWhen(
      data: (s) => s.softMin(key, fallback, vars),
      orElse: () => fallback,
    );
  }
}
