// File: lib/l10n/app_locale.dart
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Eastern Arabic-Indic (١٢٣) and Persian (۱۲۳) → Western digits (123).
String latinDigits(String input) {
  if (input.isEmpty) return input;
  final out = StringBuffer();
  for (final rune in input.runes) {
    if (rune >= 0x0660 && rune <= 0x0669) {
      out.writeCharCode(0x30 + (rune - 0x0660));
    } else if (rune >= 0x06F0 && rune <= 0x06F9) {
      out.writeCharCode(0x30 + (rune - 0x06F0));
    } else if (rune == 0x066C) {
      out.write(',');
    } else if (rune == 0x066B) {
      out.write('.');
    } else {
      out.writeCharCode(rune);
    }
  }
  return out.toString();
}

/// Buyer UI locales:
/// en | ar | ckb (Sorani) | kmr (Kurmanji Hawar Latin) | bad (Badînî) | hac (Hawrami)
enum AppLang {
  en('en', TextDirection.ltr),
  ckb('ckb', TextDirection.rtl),
  kmr('kmr', TextDirection.ltr),
  bad('bad', TextDirection.rtl),
  hac('hac', TextDirection.rtl),
  ar('ar', TextDirection.rtl);

  const AppLang(this.code, this.direction);
  final String code;
  final TextDirection direction;

  bool get isRtl => direction == TextDirection.rtl;

  /// Sorani / Badînî / Hawrami share Arabic-script product fields.
  bool get usesSoraniProductFields =>
      this == AppLang.ckb || this == AppLang.bad || this == AppLang.hac;

  /// Kurmanji Latin UI — fall back to EN product names when no kmr field.
  bool get prefersLatinCatalog => this == AppLang.kmr || this == AppLang.en;

  String get nativeLabel {
    switch (this) {
      case AppLang.en:
        return 'English';
      case AppLang.ckb:
        return 'کوردی سۆرانی';
      case AppLang.kmr:
        return 'Kurmancî';
      case AppLang.bad:
        return 'بادینی';
      case AppLang.hac:
        return 'ھەورامی';
      case AppLang.ar:
        return 'العربية';
    }
  }

  static AppLang fromCode(String? raw) {
    final t = (raw ?? '').toLowerCase().trim();
    switch (t) {
      case 'en':
        return AppLang.en;
      case 'ar':
        return AppLang.ar;
      case 'bad':
      case 'badini':
      case 'bahdini':
        return AppLang.bad;
      // Retired buyer langs → nearest supported.
      case 'kmr':
      case 'ku-latn':
      case 'ku-tr':
      case 'hac':
      case 'hawrami':
      case 'hewrami':
      case 'ckb':
      case 'ku':
      case 'ckb-iq':
      default:
        return AppLang.ckb;
    }
  }

  /// Locales shown in the language picker.
  static const List<AppLang> buyerPicker = [
    AppLang.ckb,
    AppLang.bad,
    AppLang.ar,
    AppLang.en,
  ];

  String get flagEmoji => switch (this) {
        // UI uses painted [LanguageFlag] / [NationFlag] — keep placeholders only.
        AppLang.ckb || AppLang.bad || AppLang.kmr || AppLang.hac => 'KR',
        AppLang.ar => 'IQ',
        AppLang.en => 'GB',
      };

  Locale get locale {
    switch (this) {
      case AppLang.en:
        return const Locale('en');
      case AppLang.ckb:
      case AppLang.bad:
      case AppLang.hac:
        return const Locale('ckb');
      case AppLang.kmr:
        return const Locale('en'); // Material widgets; app strings still kmr.json
      case AppLang.ar:
        return const Locale('ar');
    }
  }
}

class AppStrings {
  AppStrings(this._map, this.lang, [this._fallback]);

  final Map<String, String> _map;
  final Map<String, String>? _fallback;
  final AppLang lang;

  String t(String key, [Map<String, String>? vars]) {
    var value = _map[key] ?? _fallback?[key] ?? key;
    if (vars != null) {
      vars.forEach((k, v) {
        value = value.replaceAll('{$k}', v);
      });
    }
    return latinDigits(value);
  }

  static final Map<String, Future<Map<String, String>>> _maps = {};

  static Future<Map<String, String>> _loadMap(String code) {
    return _maps.putIfAbsent(code, () async {
      final raw = await rootBundle.loadString('assets/l10n/$code.json');
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final map = <String, String>{};
      decoded.forEach((k, v) => map[k] = v.toString());
      return map;
    });
  }

  static Future<AppStrings> load(AppLang lang) async {
    final map = await _loadMap(lang.code);
    Map<String, String>? fallback;
    // Badini and the Hawrami file (still Sorani until a Hawrami rewrite)
    // fall back to ckb. Latin Kurmanji falls back to English.
    if (lang == AppLang.bad || lang == AppLang.hac) {
      fallback = await _loadMap(AppLang.ckb.code);
    } else if (lang == AppLang.kmr) {
      fallback = await _loadMap(AppLang.en.code);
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
    final raw = prefs.getString(_prefsKey);
    // First launch / empty → Kurdish (ckb); never fall back to device English.
    if (raw == null || raw.trim().isEmpty) {
      state = AppLang.ckb;
      await prefs.setString(_prefsKey, AppLang.ckb.code);
      return;
    }
    state = AppLang.fromCode(raw);
    // Migrate retired langs off device prefs.
    if (state == AppLang.kmr || state == AppLang.hac) {
      state = AppLang.ckb;
      await prefs.setString(_prefsKey, AppLang.ckb.code);
    }
  }

  Future<void> setLang(AppLang lang) async {
    final next = (lang == AppLang.kmr || lang == AppLang.hac) ? AppLang.ckb : lang;
    state = next;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, next.code);
  }
}

final localeProvider = StateNotifierProvider<LocaleNotifier, AppLang>((ref) {
  return LocaleNotifier();
});

final stringsProvider = FutureProvider<AppStrings>((ref) async {
  final lang = ref.watch(localeProvider);
  return AppStrings.load(lang);
});

/// Sync helper — use after stringsProvider has loaded; falls back to keys.
extension StringsX on AsyncValue<AppStrings> {
  String tr(String key, [Map<String, String>? vars]) {
    return maybeWhen(
      data: (s) => s.t(key, vars),
      orElse: () => key,
    );
  }

  /// Prefer translated [key]; if missing (or strings not loaded), use [fallback].
  String softMin(String key, String fallback, [Map<String, String>? vars]) {
    String apply(String value) {
      if (vars == null) return latinDigits(value);
      var out = value;
      vars.forEach((k, v) {
        out = out.replaceAll('{$k}', v);
      });
      return latinDigits(out);
    }

    return maybeWhen(
      data: (s) {
        final v = s.t(key, vars);
        return v == key ? apply(fallback) : v;
      },
      orElse: () => apply(fallback),
    );
  }
}
