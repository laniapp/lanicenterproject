import 'package:lanicenter_supplier/features/id_scan/id_scan_result.dart';

/// Heuristic OCR parse for IQ / regional IDs, passports (MRZ), and generic cards.
class IdOcrParser {
  const IdOcrParser._();

  static IdScanResult parse(String raw) {
    final text = raw.replaceAll('\r', '\n').trim();
    if (text.isEmpty) {
      return const IdScanResult();
    }

    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final mrz = _parseMrz(lines);
    if (mrz != null) return mrz.copyWith(rawText: text);

    final idNumber = _firstMatch(text, [
      RegExp(r'\b(?:ID|No|Number|رقم|ژمارە)[:\s]*([A-Z0-9\-]{6,20})\b',
          caseSensitive: false),
      RegExp(r'\b([A-Z]{1,3}\d{6,12})\b'),
      RegExp(r'\b(\d{8,14})\b'),
    ]);

    final dob = _firstMatch(text, [
      RegExp(
        r'(?:DOB|Date of birth|Birth|تاريخ|لەدایک)[:\s]*(\d{1,2}[./\-]\d{1,2}[./\-]\d{2,4})',
        caseSensitive: false,
      ),
      RegExp(r'\b(\d{1,2}[./\-]\d{1,2}[./\-]\d{4})\b'),
    ]);

    final expiry = _firstMatch(text, [
      RegExp(
        r'(?:Exp|Expiry|Valid|انتها|بەسەرچوون)[:\s]*(\d{1,2}[./\-]\d{1,2}[./\-]\d{2,4})',
        caseSensitive: false,
      ),
    ]);

    final name = _guessName(lines);
    final docType = _guessType(text);

    return IdScanResult(
      fullName: name,
      idNumber: idNumber,
      dateOfBirth: dob,
      expiryDate: expiry,
      documentType: docType,
      rawText: text,
    );
  }

  static IdScanResult? _parseMrz(List<String> lines) {
    final mrzLines = lines
        .map((l) => l.replaceAll(' ', '').toUpperCase())
        .where((l) => RegExp(r'^[A-Z0-9<]{28,}$').hasMatch(l))
        .toList();
    if (mrzLines.length < 2) return null;

    final l0 = mrzLines[0];
    final l1 = mrzLines[1];
    IdDocumentType type = IdDocumentType.unknown;
    if (l0.startsWith('P')) {
      type = IdDocumentType.passport;
    } else if (l0.startsWith('I') || l0.startsWith('A') || l0.startsWith('C')) {
      type = IdDocumentType.nationalId;
    }

    String family = '';
    String given = '';
    final namePart = l0.length > 5 ? l0.substring(5) : '';
    final nameSplit = namePart.split('<<');
    if (nameSplit.isNotEmpty) {
      family = nameSplit[0].replaceAll('<', ' ').trim();
      if (nameSplit.length > 1) {
        given = nameSplit[1].replaceAll('<', ' ').trim();
      }
    }

    String idNumber = '';
    String dob = '';
    String expiry = '';
    String nationality = '';
    if (l1.length >= 28) {
      idNumber = l1.substring(0, 9).replaceAll('<', '').trim();
      nationality = l1.length >= 15 ? l1.substring(10, 13) : '';
      dob = _mrzDate(l1.substring(13, 19));
      expiry = l1.length >= 27 ? _mrzDate(l1.substring(21, 27)) : '';
    }

    final full = [given, family].where((s) => s.isNotEmpty).join(' ');
    return IdScanResult(
      fullName: full,
      givenName: given,
      familyName: family,
      idNumber: idNumber,
      dateOfBirth: dob,
      expiryDate: expiry,
      nationality: nationality,
      documentType: type,
    );
  }

  static String _mrzDate(String yymmdd) {
    if (yymmdd.length != 6 || !RegExp(r'^\d{6}$').hasMatch(yymmdd)) {
      return '';
    }
    final yy = int.parse(yymmdd.substring(0, 2));
    final mm = yymmdd.substring(2, 4);
    final dd = yymmdd.substring(4, 6);
    final year = yy >= 50 ? 1900 + yy : 2000 + yy;
    return '$dd/$mm/$year';
  }

  static String _guessName(List<String> lines) {
    for (final line in lines) {
      final lower = line.toLowerCase();
      if (lower.contains('name') ||
          lower.contains('اسم') ||
          lower.contains('ناو')) {
        final after = line.split(RegExp(r'[:：]')).skip(1).join(':').trim();
        if (after.length >= 3) return after;
      }
    }
    // Longest alpha line that is not all digits / MRZ.
    String best = '';
    for (final line in lines) {
      if (line.contains('<')) continue;
      if (RegExp(r'^\d+$').hasMatch(line)) continue;
      // Letters (Latin + Arabic / Kurdish blocks) — avoid MRZ / pure digits.
      final letters = RegExp(
        r"[A-Za-z\u0600-\u06FF\u0750-\u077F\s\-']{4,}",
      ).firstMatch(line);
      if (letters != null) {
        final v = letters.group(0)!.trim();
        if (v.length > best.length && v.split(' ').length <= 6) best = v;
      }
    }
    return best;
  }

  static IdDocumentType _guessType(String text) {
    final t = text.toLowerCase();
    if (t.contains('passport') || t.contains('جواز')) {
      return IdDocumentType.passport;
    }
    if (t.contains('driver') || t.contains('قيادة') || t.contains('شۆفێر')) {
      return IdDocumentType.driverLicense;
    }
    if (t.contains('residence') || t.contains('اقامة')) {
      return IdDocumentType.residenceCard;
    }
    if (t.contains('national') ||
        t.contains('هوية') ||
        t.contains('ناسنامە') ||
        t.contains('بطاقة')) {
      return IdDocumentType.nationalId;
    }
    return IdDocumentType.unknown;
  }

  static String _firstMatch(String text, List<RegExp> patterns) {
    for (final re in patterns) {
      final m = re.firstMatch(text);
      if (m != null) {
        final g = (m.groupCount >= 1 ? m.group(1) : m.group(0))?.trim() ?? '';
        if (g.isNotEmpty) return g;
      }
    }
    return '';
  }
}
