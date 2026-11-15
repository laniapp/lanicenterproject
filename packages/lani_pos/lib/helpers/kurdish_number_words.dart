/// Central Kurdish (Sorani) amount → words for receipts (ditkrg / DIT-aligned).
/// Converts whole IQD amounts; fractional fils are rounded to nearest dinar.
class KurdishNumberWords {
  KurdishNumberWords._();

  static const _ones = <String>[
    'سفر',
    'یەک',
    'دوو',
    'سێ',
    'چوار',
    'پێنج',
    'شەش',
    'حەوت',
    'ھەشت',
    'نۆ',
  ];
  static const _teens = <String>[
    'دە',
    'یانزە',
    'دوازدە',
    'سێزدە',
    'چواردە',
    'پازدە',
    'شازدە',
    'حەڤدە',
    'ھەژدە',
    'نۆزدە',
  ];
  static const _tens = <String>[
    '',
    '',
    'بیست',
    'سی',
    'چل',
    'پەنجا',
    'شەست',
    'حەفتا',
    'ھەشتا',
    'نەوەد',
  ];
  static const _hundreds = <String>[
    '',
    'سەد',
    'دوو سەد',
    'سێ سەد',
    'چوار سەد',
    'پێنج سەد',
    'شەش سەد',
    'حەوت سەد',
    'ھەشت سەد',
    'نۆ سەد',
  ];

  /// e.g. `iqdCurrency(1250)` → `یەک هەزار و دوو سەد و پەنجا دینار`
  static String iqdCurrency(num amount) {
    final n = amount.round();
    final words = convert(n);
    if (words.isEmpty) return '';
    return '$words دینار';
  }

  static String convert(int value) {
    if (value < 0) return 'سالب ${convert(-value)}';
    if (value == 0) return _ones[0];
    if (value < 1000) return _underThousand(value);

    final parts = <String>[];
    var n = value;

    final billions = n ~/ 1000000000;
    if (billions > 0) {
      parts.add(billions == 1 ? 'یەک ملیار' : '${_underThousand(billions)} ملیار');
      n %= 1000000000;
    }
    final millions = n ~/ 1000000;
    if (millions > 0) {
      parts.add(millions == 1 ? 'یەک ملیۆن' : '${_underThousand(millions)} ملیۆن');
      n %= 1000000;
    }
    final thousands = n ~/ 1000;
    if (thousands > 0) {
      parts.add(thousands == 1 ? 'یەک ھەزار' : '${_underThousand(thousands)} ھەزار');
      n %= 1000;
    }
    if (n > 0) parts.add(_underThousand(n));
    return parts.join(' و ');
  }

  static String _underThousand(int value) {
    if (value < 20) {
      return value < 10 ? _ones[value] : _teens[value - 10];
    }
    if (value < 100) {
      final t = value ~/ 10;
      final o = value % 10;
      if (o == 0) return _tens[t];
      return '${_tens[t]} و ${_ones[o]}';
    }
    final h = value ~/ 100;
    final rest = value % 100;
    if (rest == 0) return _hundreds[h];
    return '${_hundreds[h]} و ${_underThousand(rest)}';
  }
}
