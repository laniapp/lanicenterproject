import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Supplier app is light-only (ocean). No appearance / dark switching.
@immutable
class AppThemeState {
  const AppThemeState();

  ThemeMode get themeMode => ThemeMode.light;
}

class AppThemeNotifier extends StateNotifier<AppThemeState> {
  AppThemeNotifier() : super(const AppThemeState());

  Future<void> applyFromApi(String? _) async {
    state = const AppThemeState();
  }
}

final appThemeProvider =
    StateNotifierProvider<AppThemeNotifier, AppThemeState>((ref) {
  return AppThemeNotifier();
});

final themeModeProvider = Provider<ThemeMode>((ref) => ThemeMode.light);

@immutable
class UiFontPrefs {
  const UiFontPrefs({
    this.en = LaniUiFont.ubuntu,
    this.ar = LaniUiFont.nrt,
    this.ckb = LaniUiFont.nrt,
  });

  final LaniUiFont en;
  final LaniUiFont ar;
  final LaniUiFont ckb;

  LaniUiFont forLang(String code) => switch (code) {
        'en' => en,
        'ar' => ar,
        _ => ckb,
      };

  UiFontPrefs copyWith({LaniUiFont? en, LaniUiFont? ar, LaniUiFont? ckb}) {
    return UiFontPrefs(
      en: en ?? this.en,
      ar: ar ?? this.ar,
      ckb: ckb ?? this.ckb,
    );
  }
}

/// Device font prefs are source of truth. API may seed only unset keys.
class UiFontNotifier extends StateNotifier<UiFontPrefs> {
  UiFontNotifier() : super(const UiFontPrefs()) {
    _restore();
  }

  static const _enKey = 'sysFontEn';
  static const _arKey = 'sysFontAr';
  static const _ckbKey = 'sysFontCkb';
  bool _restored = false;

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    state = UiFontPrefs(
      en: prefs.containsKey(_enKey)
          ? LaniUiFont.fromSetting(prefs.getString(_enKey), lang: 'en')
          : LaniUiFont.defaultForLang('en'),
      ar: prefs.containsKey(_arKey)
          ? LaniUiFont.fromSetting(prefs.getString(_arKey), lang: 'ar')
          : LaniUiFont.defaultForLang('ar'),
      ckb: prefs.containsKey(_ckbKey)
          ? LaniUiFont.fromSetting(prefs.getString(_ckbKey), lang: 'ckb')
          : LaniUiFont.defaultForLang('ckb'),
    );
    _restored = true;
  }

  Future<void> setForLang(String lang, LaniUiFont font) async {
    if (!_restored) await _restore();
    final next = switch (lang) {
      'en' => state.copyWith(en: font),
      'ar' => state.copyWith(ar: font),
      _ => state.copyWith(ckb: font),
    };
    await _persist(next);
  }

  /// Fill only languages that have no local prefs yet — never wipe a saved pick.
  Future<void> seedFromApiIfUnset({
    String? en,
    String? ar,
    String? ckb,
  }) async {
    if (!_restored) await _restore();
    final prefs = await SharedPreferences.getInstance();
    var next = state;
    var changed = false;

    String? nonempty(String? raw) {
      final v = (raw ?? '').trim();
      return v.isEmpty ? null : v;
    }

    final apiEn = nonempty(en);
    final apiAr = nonempty(ar);
    final apiCkb = nonempty(ckb);

    if (!prefs.containsKey(_enKey) && apiEn != null) {
      next = next.copyWith(en: LaniUiFont.fromSetting(apiEn, lang: 'en'));
      changed = true;
    }
    if (!prefs.containsKey(_arKey) && apiAr != null) {
      next = next.copyWith(ar: LaniUiFont.fromSetting(apiAr, lang: 'ar'));
      changed = true;
    }
    if (!prefs.containsKey(_ckbKey) && apiCkb != null) {
      next = next.copyWith(ckb: LaniUiFont.fromSetting(apiCkb, lang: 'ckb'));
      changed = true;
    }
    if (changed) await _persist(next);
  }

  Future<void> _persist(UiFontPrefs next) async {
    state = next;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_enKey, next.en.id);
    await prefs.setString(_arKey, next.ar.id);
    await prefs.setString(_ckbKey, next.ckb.id);
  }
}

final uiFontProvider =
    StateNotifierProvider<UiFontNotifier, UiFontPrefs>((ref) {
  return UiFontNotifier();
});
