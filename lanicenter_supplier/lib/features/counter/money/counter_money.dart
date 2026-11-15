import 'package:intl/intl.dart';

/// IQD phrases. Digits stay in an LTR isolate. The scale word stays beside دینار.
class CounterMoney {
  CounterMoney._();

  static final _full = NumberFormat('#,##0', 'en_US');

  static String phrase(num iqd, String lang) {
    final n = iqd.round().abs();
    final sign = iqd < 0 ? '\u2212' : '';
    if (n >= 1000000) {
      return _join(sign, _trim(n / 1000000, 2), lang: lang, million: true);
    }
    if (n >= 100000) {
      return _join(sign, _trim(n / 1000, 1), lang: lang, million: false);
    }
    return _join(sign, _full.format(n), lang: lang, million: null);
  }

  static String _join(
    String sign,
    String digits, {
    required String lang,
    required bool? million,
  }) {
    final number = '\u2066$sign$digits\u2069';
    if (lang == 'en') {
      if (million == null) return '$number IQD';
      return '$number${million ? 'M' : 'K'} IQD';
    }
    final unit = million == null
        ? _dinar(lang)
        : '${_scale(lang, million: million)} ${_dinar(lang)}';
    return '$number \u2067$unit\u2069';
  }

  static String _scale(String lang, {required bool million}) {
    if (lang == 'ar') return million ? 'مليون' : 'الف';
    return million ? 'ملیۆن' : 'ھەزار';
  }

  static String _dinar(String lang) => lang == 'ar' ? 'دينار' : 'دینار';

  static String _trim(double value, int places) {
    final fixed = value.toStringAsFixed(places);
    return fixed.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }
}
