import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/core/constants/api_constants.dart';
import 'package:lanicenter/core/utils/formatters.dart';
import 'package:lanicenter/providers/core_providers.dart';
import 'package:lani_design/lani_design.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DisplayCurrencyNotifier extends StateNotifier<String> {
  DisplayCurrencyNotifier(this._ref) : super('IQD') {
    _restore();
  }

  final Ref _ref;
  static const prefsKey = 'buyer_display_currency';

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = (prefs.getString(prefsKey) ?? 'IQD').toUpperCase();
    state = _normalize(saved);
    Money.displayCurrency = state;
    await refreshRates();
  }

  Future<void> setCurrency(String code) async {
    state = _normalize(code);
    Money.displayCurrency = state;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefsKey, state);
  }

  Future<void> refreshRates() async {
    try {
      final res = await _ref.read(apiClientProvider).dio.get(ApiConstants.chrome);
      final data = res.data;
      if (data is! Map) return;
      final ex = data['exchange'];
      if (ex is Map) {
        final usd = num.tryParse('${ex['usdToIqd']}')?.toDouble();
        final eur = num.tryParse('${ex['eurToIqd']}')?.toDouble();
        if (usd != null && usd > 0) Money.usdToIqd = usd;
        if (eur != null && eur > 0) Money.eurToIqd = eur;
      }
    } catch (_) {
      /* keep last known rates */
    }
  }

  static String _normalize(String raw) {
    final c = raw.trim().toUpperCase();
    if (c == 'USD' || c == 'EUR' || c == 'IQD') return c;
    return 'IQD';
  }
}

class UiFontNotifier extends StateNotifier<String?> {
  UiFontNotifier() : super(null) {
    _restore();
  }

  static const prefsKey = 'buyer_ui_font';

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(prefsKey);
    if (saved != null && saved.trim().isNotEmpty) {
      state = saved.trim();
    }
  }

  Future<void> setFont(LaniUiFont? font, {required String lang}) async {
    if (font == null) {
      state = null;
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(prefsKey);
      return;
    }
    state = font.id;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefsKey, font.id);
  }

  LaniUiFont resolved(String lang) =>
      LaniUiFont.fromSetting(state, lang: lang);
}

final displayCurrencyProvider =
    StateNotifierProvider<DisplayCurrencyNotifier, String>((ref) {
  return DisplayCurrencyNotifier(ref);
});

final uiFontProvider = StateNotifierProvider<UiFontNotifier, String?>((ref) {
  return UiFontNotifier();
});
