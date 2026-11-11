import 'package:intl/intl.dart';

/// Compact IQD with the scale word beside the currency word.
class CounterMoney {
  CounterMoney._();

  static final _full = NumberFormat('#,##0', 'en_US');

  static String phrase(num iqd, String lang) {
    final n = iqd.round().abs();
    final sign = iqd < 0 ? '-' : '';
    if (n >= 1000000) {
      return '$sign${_scaled(n / 1000000, 2, million: true, lang: lang)}';
    }
    if (n >= 100000) {
      return '$sign${_scaled(n / 1000, 1, million: false, lang: lang)}';
    }
    return '$sign${_isolate(_full.format(n))} ${_dinar(lang)}';
  }

  static String _scaled(
    double value,
    int places, {
    required bool million,
    required String lang,
  }) {
    final text = _trim(value, places);
    final word = _word(lang, million: million);
    if (lang == 'en') return '${_isolate(text)}$word IQD';
    return '${_isolate(text)} $word ${_dinar(lang)}';
  }

  static String _word(String lang, {required bool million}) {
    switch (lang) {
      case 'ar':
        return million ? 'مليون' : 'الف';
      case 'bad':
      case 'ckb':
        return million ? 'ملیۆن' : 'هەزار';
      default:
        return million ? 'M' : 'K';
    }
  }

  static String _dinar(String lang) {
    if (lang == 'ar') return 'دينار';
    if (lang == 'en') return 'IQD';
    return 'دینار';
  }

  static String _isolate(String text) => '\u2066$text\u2069';

  static String _trim(double value, int places) {
    final fixed = value.toStringAsFixed(places);
    return fixed.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }
}
