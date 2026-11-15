// File: lib/core/utils/formatters.dart
import 'package:intl/intl.dart';
import 'package:lanicenter/l10n/app_locale.dart';

class Money {
  Money._();

  static final _full = NumberFormat('#,##0', 'en_US');
  static final _fx = NumberFormat('#,##0.00', 'en_US');

  /// Catalog amounts are stored as IQD. Display currency is local preference.
  static String displayCurrency = 'IQD';
  static double usdToIqd = 1475;
  static double eurToIqd = 1590;

  /// Localizable IQD label — settings/onboarding sets this from the current
  /// locale's `currency_iqd` translation so amounts read as "دینار" / "دينار"
  /// in RTL locales while staying "IQD" in English.
  static String iqdLabel = 'IQD';

  /// Current buyer language. The app sets this when the locale changes.
  static String uiLang = 'ckb';

  static String get code => displayCurrency.toUpperCase();

  static bool get _isUsd => code == 'USD';
  static bool get _isEur => code == 'EUR';

  static double toDisplay(num iqdStored) {
    final n = iqdStored.toDouble();
    if (_isUsd) {
      final rate = usdToIqd > 0 ? usdToIqd : 1475;
      return n / rate;
    }
    if (_isEur) {
      final rate = eurToIqd > 0 ? eurToIqd : 1590;
      return n / rate;
    }
    return n;
  }

  static String iqd(num value) => display(value);

  /// Full format used on detail/checkout.
  static String display(num value, {bool tight = false}) {
    final n = value.round().abs();
    if (tight && !_isUsd && !_isEur && n >= 100000) return compactIqd(value);
    return format(value);
  }

  static String formatIqd(num value, {bool tight = false}) {
    final n = value.round().abs();
    if (tight && n >= 100000) return latinDigits(compactIqd(value));
    return latinDigits('${_full.format(value.round())} $iqdLabel');
  }

  static String format(num value) {
    if (_isUsd) {
      return latinDigits('\$${_fx.format(toDisplay(value))}');
    }
    if (_isEur) {
      return latinDigits('€${_fx.format(toDisplay(value))}');
    }
    return formatIqd(value);
  }

  /// Compact for narrow cards / cart rows when amount is large:
  /// `≥ 1,000,000` → `1.25M IQD` (common mobile storefront pattern).
  static String compactIqd(num value) {
    if (_isUsd || _isEur) return format(value);
    final n = value.round().abs();
    if (n >= 1000000) {
      final text = _trimDecimals(n / 1000000, 2);
      return _scaled(text, million: true);
    }
    if (n >= 100000) {
      final text = _trimDecimals(n / 1000, 1);
      return _scaled(text, million: false);
    }
    return format(value);
  }

  /// English stays `100K`. Kurdish keeps the word beside دینار: `ملیۆن دینار`.
  static String _scaled(String text, {required bool million}) {
    final lang = uiLang.toLowerCase();
    final String word;
    final String dinar;
    switch (lang) {
      case 'ar':
        word = million ? 'مليون' : 'الف';
        dinar = 'دينار';
        break;
      case 'ckb':
      case 'bad':
      case 'hac':
        word = million ? 'ملیۆن' : 'هەزار';
        dinar = 'دینار';
        break;
      case 'kmr':
        word = million ? 'milyon' : 'hezar';
        dinar = 'dînar';
        break;
      default:
        return '$text${million ? 'M' : 'K'} $iqdLabel';
    }
    // Isolate the digits so the scale word stays beside the currency word.
    return '\u2066$text\u2069 $word $dinar';
  }

  static String _trimDecimals(double v, int maxFrac) {
    final fixed = v.toStringAsFixed(maxFrac);
    return fixed
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  static String compact(num value) {
    final n = value.round().abs();
    if (n >= 1000000) {
      return _scaled((n / 1000000).toStringAsFixed(1), million: true)
          .replaceFirst(RegExp(r' (?:دینار|دينار|dînar|IQD)$'), '');
    }
    if (n >= 1000) {
      return _scaled((n / 1000).toStringAsFixed(0), million: false)
          .replaceFirst(RegExp(r' (?:دینار|دينار|dînar|IQD)$'), '');
    }
    return '$n';
  }
}
