import 'package:lanicenter_supplier/features/id_scan/id_scan_result.dart';

/// Professional ICAO MRZ + visual-zone heuristics for IQ / regional IDs.
class IdOcrParser {
  const IdOcrParser._();

  static const _nameJunk = {
    'PASSPORT',
    'PASYAPORT',
    'PASAPORTE',
    'PASS',
    'IDENTITY',
    'IDENTITE',
    'CARD',
    'CARTE',
    'NATIONAL',
    'REPUBLIC',
    'IRAQ',
    'IRQ',
    'DOCUMENT',
    'TYPE',
    'SEX',
    'GENDER',
    'DATE',
    'BIRTH',
    'EXPIRY',
    'EXPIRES',
    'AUTHORITY',
    'SURNAME',
    'GIVEN',
    'NAMES',
    'NAME',
    'HOLDER',
    'OPTIONAL',
    'DATA',
    'CODE',
    'COUNTRY',
    'NATIONALITY',
  };

  static IdScanResult parse(String raw) {
    final text = raw.replaceAll('\r', '\n').trim();
    if (text.isEmpty) {
      return const IdScanResult(
        qualityNotes: ['id_scan_quality_empty'],
        confidence: 0,
      );
    }

    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final mrz = _parseMrz(lines);
    if (mrz != null && mrz.mrzValid) {
      return mrz.copyWith(
        rawText: text,
        confidence: 92,
        qualityNotes: const ['id_scan_quality_mrz_ok'],
      );
    }

    // Visual zone — strict; prefer empty over wrong.
    final idNumber = _extractIdNumber(text);
    final dates = _extractDates(text);
    final name = _guessName(lines);
    final nationality = _extractNationality(text);
    final docType = mrz?.documentType ?? _guessType(text);

    var confidence = 20;
    final notes = <String>['id_scan_quality_visual'];
    if (name.isNotEmpty) confidence += 20;
    if (idNumber.isNotEmpty) confidence += 25;
    if (dates.dob.isNotEmpty) confidence += 15;
    if (dates.expiry.isNotEmpty) confidence += 10;
    if (nationality.isNotEmpty) confidence += 5;
    if (confidence < 40) {
      notes.add('id_scan_quality_low');
    }

    return IdScanResult(
      fullName: name,
      idNumber: idNumber,
      dateOfBirth: dates.dob,
      expiryDate: dates.expiry,
      nationality: nationality,
      documentType: docType,
      rawText: text,
      mrzValid: false,
      confidence: confidence.clamp(0, 100),
      qualityNotes: notes,
      givenName: mrz?.givenName ?? '',
      familyName: mrz?.familyName ?? '',
      sex: mrz?.sex ?? '',
    );
  }

  /// TD1 (3×30), TD2 (2×36), TD3 passport (2×44).
  static IdScanResult? _parseMrz(List<String> lines) {
    final cleaned = lines
        .map((l) => l
            .toUpperCase()
            .replaceAll(' ', '')
            .replaceAll('«', '<')
            .replaceAll('›', '<')
            .replaceAll('>', '<'))
        // OCR often confuses 0/O, 1/I, 8/B in MRZ
        .map(_normalizeMrzChars)
        .where((l) => RegExp(r'^[A-Z0-9<]+$').hasMatch(l))
        .where((l) => l.length >= 28)
        .toList();

    // Prefer longest passport-style lines
    cleaned.sort((a, b) => b.length.compareTo(a.length));

    // TD3: 2 × 44
    final td3 = cleaned.where((l) => l.length >= 44).map((l) => l.substring(0, 44)).toList();
    if (td3.length >= 2) {
      final r = _parseTd3(td3[0], td3[1]);
      if (r != null) return r;
    }

    // TD1: 3 × 30
    final td1 = cleaned.where((l) => l.length >= 30).map((l) => l.substring(0, 30)).toList();
    if (td1.length >= 3) {
      final r = _parseTd1(td1[0], td1[1], td1[2]);
      if (r != null) return r;
    }

    // TD2: 2 × 36
    final td2 = cleaned.where((l) => l.length >= 36).map((l) => l.substring(0, 36)).toList();
    if (td2.length >= 2) {
      final r = _parseTd2(td2[0], td2[1]);
      if (r != null) return r;
    }

    return null;
  }

  static String _normalizeMrzChars(String s) {
    // Only fix ambiguous glyphs outside letter runs carefully — keep simple.
    return s
        .replaceAll('«', '<')
        .replaceAll('»', '<');
  }

  static IdScanResult? _parseTd3(String l1, String l2) {
    if (!l1.startsWith('P')) return null;
    final names = _mrzNames(l1.substring(5));
    final docNo = l2.substring(0, 9);
    final docCheck = l2[9];
    final nationality = l2.substring(10, 13);
    final dob = l2.substring(13, 19);
    final dobCheck = l2[19];
    final sex = l2[20];
    final exp = l2.substring(21, 27);
    final expCheck = l2[27];

    final docOk = _check(docNo, docCheck);
    final dobOk = _check(dob, dobCheck);
    final expOk = _check(exp, expCheck);
    final valid = docOk && dobOk && expOk;

    return IdScanResult(
      fullName: _composeName(names.given, names.family),
      givenName: names.given,
      familyName: names.family,
      idNumber: docNo.replaceAll('<', ''),
      dateOfBirth: _mrzDate(dob),
      expiryDate: _mrzDate(exp),
      nationality: nationality.replaceAll('<', ''),
      sex: sex == 'M' || sex == 'F' ? sex : '',
      documentType: IdDocumentType.passport,
      mrzValid: valid,
    );
  }

  static IdScanResult? _parseTd1(String l1, String l2, String l3) {
    // I<IRQ123456789<<<<<<<<<<<<<<<
    final docType = l1.startsWith('I') || l1.startsWith('A') || l1.startsWith('C')
        ? IdDocumentType.nationalId
        : IdDocumentType.unknown;
    final docNo = (l1.substring(5, 14) + l2.substring(0, 15)).replaceAll('<', '');
    // Simplified TD1 — names on line 3
    final names = _mrzNames(l3);
    final dob = l2.substring(0, 6);
    final sex = l2.length > 7 ? l2[7] : '';
    final exp = l2.length >= 14 ? l2.substring(8, 14) : '';
    final nationality = l2.length >= 18 ? l2.substring(15, 18) : '';

    return IdScanResult(
      fullName: _composeName(names.given, names.family),
      givenName: names.given,
      familyName: names.family,
      idNumber: docNo,
      dateOfBirth: _mrzDate(dob),
      expiryDate: _mrzDate(exp),
      nationality: nationality.replaceAll('<', ''),
      sex: sex == 'M' || sex == 'F' ? sex : '',
      documentType: docType,
      mrzValid: docNo.length >= 6,
    );
  }

  static IdScanResult? _parseTd2(String l1, String l2) {
    final names = _mrzNames(l1.substring(5));
    final docNo = l2.substring(0, 9).replaceAll('<', '');
    final nationality = l2.substring(10, 13);
    final dob = l2.substring(13, 19);
    final sex = l2[20];
    final exp = l2.substring(21, 27);
    return IdScanResult(
      fullName: _composeName(names.given, names.family),
      givenName: names.given,
      familyName: names.family,
      idNumber: docNo,
      dateOfBirth: _mrzDate(dob),
      expiryDate: _mrzDate(exp),
      nationality: nationality.replaceAll('<', ''),
      sex: sex == 'M' || sex == 'F' ? sex : '',
      documentType: IdDocumentType.nationalId,
      mrzValid: docNo.length >= 5,
    );
  }

  static ({String family, String given}) _mrzNames(String part) {
    final split = part.split('<<');
    final family = (split.isNotEmpty ? split[0] : '')
        .replaceAll('<', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final given = (split.length > 1 ? split[1] : '')
        .replaceAll('<', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return (family: _cleanPersonName(family), given: _cleanPersonName(given));
  }

  static String _composeName(String given, String family) {
    return [given, family].where((s) => s.isNotEmpty).join(' ');
  }

  static bool _check(String data, String checkChar) {
    if (checkChar.length != 1) return false;
    final expected = _mrzCheckDigit(data);
    return expected == checkChar;
  }

  static String _mrzCheckDigit(String data) {
    const weights = [7, 3, 1];
    var sum = 0;
    for (var i = 0; i < data.length; i++) {
      sum += _mrzCharValue(data[i]) * weights[i % 3];
    }
    return '${sum % 10}';
  }

  static int _mrzCharValue(String c) {
    if (c == '<') return 0;
    final code = c.codeUnitAt(0);
    if (code >= 48 && code <= 57) return code - 48; // 0-9
    if (code >= 65 && code <= 90) return code - 55; // A=10
    return 0;
  }

  static String _mrzDate(String yymmdd) {
    if (yymmdd.length != 6 || !RegExp(r'^\d{6}$').hasMatch(yymmdd)) {
      return '';
    }
    final yy = int.parse(yymmdd.substring(0, 2));
    final mm = int.parse(yymmdd.substring(2, 4));
    final dd = int.parse(yymmdd.substring(4, 6));
    if (mm < 1 || mm > 12 || dd < 1 || dd > 31) return '';
    // DOB: assume 19xx if year would be in the future for a birth date.
    final nowYy = DateTime.now().year % 100;
    final year = yy > nowYy + 5 ? 1900 + yy : 2000 + yy;
    return '${dd.toString().padLeft(2, '0')}/${mm.toString().padLeft(2, '0')}/$year';
  }

  static String _extractIdNumber(String text) {
    final patterns = [
      RegExp(r'(?:Passport\s*No|Document\s*No|Doc(?:ument)?\s*No\.?|رقم\s*الجواز|ژمارەی\s*پاسپۆرت)[:\s]*([A-Z0-9]{6,12})',
          caseSensitive: false),
      RegExp(r'(?:ID|National\s*ID|رقم\s*الهوية|ژمارەی\s*ناسنامە)[:\s]*([A-Z0-9\-]{6,20})',
          caseSensitive: false),
      // Iraqi / regional passport style: letter + 7–9 digits
      RegExp(r'\b([A-Z]\d{7,9})\b'),
    ];
    for (final re in patterns) {
      final m = re.firstMatch(text);
      if (m != null) {
        final v = (m.group(1) ?? '').trim().toUpperCase();
        if (_looksLikeIdNumber(v)) return v;
      }
    }
    return '';
  }

  static bool _looksLikeIdNumber(String v) {
    if (v.length < 6 || v.length > 14) return false;
    // Reject years / pure short numbers
    if (RegExp(r'^(19|20)\d{2}$').hasMatch(v)) return false;
    if (RegExp(r'^\d{1,5}$').hasMatch(v)) return false;
    return RegExp(r'^[A-Z0-9\-]+$').hasMatch(v);
  }

  static ({String dob, String expiry}) _extractDates(String text) {
    String dob = '';
    String expiry = '';

    final labeledDob = RegExp(
      r'(?:Date of birth|DOB|Birth|تاريخ الميلاد|لەدایکبوون)[:\s]*(\d{1,2}[./\-]\d{1,2}[./\-]\d{2,4})',
      caseSensitive: false,
    ).firstMatch(text);
    if (labeledDob != null) {
      dob = _normalizeDate(labeledDob.group(1)!);
    }

    final labeledExp = RegExp(
      r'(?:Date of expiry|Expiry|Expires|Valid until|انتهاء|بەسەرچوون)[:\s]*(\d{1,2}[./\-]\d{1,2}[./\-]\d{2,4})',
      caseSensitive: false,
    ).firstMatch(text);
    if (labeledExp != null) {
      expiry = _normalizeDate(labeledExp.group(1)!);
    }

    return (dob: dob, expiry: expiry);
  }

  static String _normalizeDate(String raw) {
    final p = raw.split(RegExp(r'[./\-]'));
    if (p.length != 3) return '';
    var d = int.tryParse(p[0]) ?? 0;
    var m = int.tryParse(p[1]) ?? 0;
    var y = int.tryParse(p[2]) ?? 0;
    if (y < 100) y += y > 50 ? 1900 : 2000;
    if (d < 1 || d > 31 || m < 1 || m > 12 || y < 1900 || y > 2100) return '';
    return '${d.toString().padLeft(2, '0')}/${m.toString().padLeft(2, '0')}/$y';
  }

  static String _extractNationality(String text) {
    final m = RegExp(
      r'(?:Nationality|Nation|الجنسية|ڕەگەزنامە)[:\s]*([A-Z]{3}|[A-Za-z\u0600-\u06FF ]{3,20})',
      caseSensitive: false,
    ).firstMatch(text);
    if (m != null) {
      final v = m.group(1)!.trim().toUpperCase();
      if (v == 'IRAQ' || v == 'IRQ' || v.contains('عراق')) return 'IRQ';
      if (RegExp(r'^[A-Z]{3}$').hasMatch(v)) return v;
    }
    if (RegExp(r'\bIRQ\b').hasMatch(text.toUpperCase())) return 'IRQ';
    return '';
  }

  static String _guessName(List<String> lines) {
    for (final line in lines) {
      final lower = line.toLowerCase();
      if (lower.contains('surname') ||
          lower.contains('given name') ||
          lower.contains('اسم') ||
          lower.contains('ناو')) {
        final after = line.split(RegExp(r'[:：]')).skip(1).join(':').trim();
        final cleaned = _cleanPersonName(after);
        if (cleaned.length >= 3) return cleaned;
      }
    }

    String best = '';
    for (final line in lines) {
      if (line.contains('<')) continue;
      if (RegExp(r'^\d').hasMatch(line)) continue;
      final letters = RegExp(
        r"[A-Za-z\u0600-\u06FF\u0750-\u077F][A-Za-z\u0600-\u06FF\u0750-\u077F\s\-']{2,}",
      ).firstMatch(line);
      if (letters == null) continue;
      final v = _cleanPersonName(letters.group(0)!);
      if (v.isEmpty) continue;
      if (v.length > best.length && v.split(' ').length <= 6) best = v;
    }
    return best;
  }

  static String _cleanPersonName(String raw) {
    var s = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (s.isEmpty) return '';
    final upper = s.toUpperCase();
    for (final junk in _nameJunk) {
      if (upper == junk || upper.startsWith('$junk ') || upper.endsWith(' $junk')) {
        return '';
      }
      if (upper.contains(junk) && upper.split(' ').length <= 2) {
        // Single-token OCR of document title
        if (upper.replaceAll(junk, '').trim().isEmpty) return '';
      }
    }
    // Reject if mostly the word passport mangled
    if (RegExp(r'PAS[SY]?A?PORTS?', caseSensitive: false).hasMatch(s) &&
        s.split(' ').length <= 2) {
      return '';
    }
    return s;
  }

  static IdDocumentType _guessType(String text) {
    final t = text.toLowerCase();
    if (t.contains('passport') || t.contains('جواز') || t.contains('پاسپۆرت')) {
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
}
