// File: lib/core/utils/input_validators.dart
/// Shared form validators for auth / address (Iraq-focused phone).
class InputValidators {
  InputValidators._();

  /// Digits only from any phone string.
  static String phoneDigits(String? raw) =>
      (raw ?? '').replaceAll(RegExp(r'\D'), '');

  /// Normalize to E.164 digits without `+` for Iraq mobiles: `9647XXXXXXXX`.
  static String normalizeIraqPhone(String? raw) {
    var digits = phoneDigits(raw);
    if (digits.startsWith('00')) digits = digits.substring(2);
    if (digits.startsWith('964')) {
      var national = digits.substring(3);
      if (national.startsWith('0')) national = national.substring(1);
      return '964$national';
    }
    if (digits.startsWith('0')) digits = digits.substring(1);
    if (digits.startsWith('7')) return '964$digits';
    return digits;
  }

  /// Iraqi mobile only: `07XXXXXXXXX` / `7XXXXXXXXX` / `+9647XXXXXXXX`.
  /// Rejects other countries and landlines.
  static String? iraqPhone(String? raw, String message) {
    final digits = normalizeIraqPhone(raw);
    if (digits.isEmpty) return message;
    if (!digits.startsWith('964') || digits.length != 13) return message;
    final national = digits.substring(3);
    // Iraqi GSM: 73–79 + 8 more digits.
    final ok = RegExp(r'^7[3-9]\d{8}$').hasMatch(national);
    return ok ? null : message;
  }

  static String? requiredMin(String? raw, int min, String message) {
    final v = (raw ?? '').trim();
    if (v.length < min) return message;
    return null;
  }

  static String? optionalEmail(String? raw, String message) {
    final v = (raw ?? '').trim();
    if (v.isEmpty) return null;
    final ok = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v);
    return ok ? null : message;
  }

  static String? otpCode(String? raw, String message) {
    final v = (raw ?? '').trim();
    if (v.length < 4 || v.length > 8 || !RegExp(r'^\d+$').hasMatch(v)) {
      return message;
    }
    return null;
  }

  /// Pretty Iraq display: `+964 771 109 5000` (keeps other numbers readable).
  static String displayPhone(String? raw) {
    final digits = phoneDigits(raw);
    if (digits.isEmpty) return (raw ?? '').trim();

    String national;
    String dial = '';
    if (digits.startsWith('964') && digits.length >= 12) {
      dial = '+964';
      national = digits.substring(3);
      if (national.startsWith('0')) national = national.substring(1);
    } else if (digits.startsWith('0') && digits.length >= 10) {
      dial = '+964';
      national = digits.substring(1);
    } else if (digits.startsWith('7') && digits.length == 10) {
      dial = '+964';
      national = digits;
    } else if (digits.length > 10) {
      // Generic international: last 10 as national, rest as country code.
      dial = '+${digits.substring(0, digits.length - 10)}';
      national = digits.substring(digits.length - 10);
    } else {
      return digits;
    }

    final buf = StringBuffer(dial);
    buf.write(' ');
    for (var i = 0; i < national.length; i++) {
      if (i == 3 || i == 6) buf.write(' ');
      buf.write(national[i]);
    }
    return buf.toString();
  }
}
