/// Parse and print label prices with Western or Kurdish / Arabic digits.
class PriceLabelDigits {
  static const _eastern = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
  static const _persian = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];

  /// Accept 2500, 2,500, ٢٥٠٠, and ۲۵۰۰.
  static String toWestern(String raw) {
    final buf = StringBuffer();
    for (final rune in raw.runes) {
      final ch = String.fromCharCode(rune);
      final eastern = _eastern.indexOf(ch);
      if (eastern >= 0) {
        buf.write(eastern);
        continue;
      }
      final persian = _persian.indexOf(ch);
      if (persian >= 0) {
        buf.write(persian);
        continue;
      }
      if (ch == ',' || ch == '٬' || ch == ' ' || ch == '،') continue;
      buf.write(ch);
    }
    return buf.toString().trim();
  }

  static double? parsePrice(String raw) {
    final western = toWestern(raw);
    if (western.isEmpty) return null;
    return double.tryParse(western);
  }

  static int? parseInt(String raw) {
    final western = toWestern(raw);
    if (western.isEmpty) return null;
    return int.tryParse(western);
  }

  static String toKurdish(String western) {
    final buf = StringBuffer();
    for (final rune in western.runes) {
      final ch = String.fromCharCode(rune);
      final n = int.tryParse(ch);
      buf.write(n == null ? ch : _eastern[n]);
    }
    return buf.toString();
  }

  static String formatPrice(
    double price, {
    required bool kurdishDigits,
    required bool showCurrency,
    required String currencySuffix,
  }) {
    final digits = price.round().toString();
    final buf = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buf.write(',');
      buf.write(digits[i]);
    }
    var text = buf.toString();
    if (kurdishDigits) text = toKurdish(text);
    if (showCurrency && currencySuffix.isNotEmpty) {
      return '$text $currencySuffix';
    }
    return text;
  }
}
