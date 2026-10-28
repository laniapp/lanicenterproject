import 'package:lanicenter_supplier/features/id_scan/id_scan_result.dart';

/// ICAO 9303 MRZ + strict visual-zone extraction.
/// Prefers verified MRZ; never invents names from document titles.
class IdOcrParser {
  const IdOcrParser._();

  static final _nameJunkExact = {
    'PASSPORT',
    'PASYAPORT',
    'PASAPORTE',
    'PASSPORTS',
    'PASS',
    'PASSAPORTO',
    'REISEPASS',
    'IDENTITY',
    'IDENTITE',
    'IDENTIDAD',
    'CARD',
    'CARTE',
    'NATIONAL',
    'REPUBLIC',
    'REPUBLIQUE',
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
    'ISSUING',
    'STATE',
    'PERSONAL',
    'NUMBER',
    'SIGNATURE',
    'PHOTO',
    'SEE',
    'PAGE',
    'UNITED',
    'KINGDOM',
    'FEDERAL',
    'MINISTRY',
    'INTERIOR',
  };

  static final _passportTitle = RegExp(
    r'PAS[SY]?[AÁÀ]?P[OÓ]?RT[ES]?',
    caseSensitive: false,
  );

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
    if (mrz != null) {
      if (mrz.mrzValid) {
        return mrz.copyWith(
          rawText: text,
          confidence: 94,
          qualityNotes: const ['id_scan_quality_mrz_ok'],
        );
      }
      // Partial MRZ (check digit fail) still beats visual junk.
      if (mrz.hasUsableIdentity) {
        return mrz.copyWith(
          rawText: text,
          confidence: 68,
          qualityNotes: const [
            'id_scan_quality_mrz_partial',
            'id_scan_quality_visual',
          ],
        );
      }
    }

    final visual = _parseVisual(text, lines, mrz);
    return visual.copyWith(rawText: text);
  }

  /// Merge two OCR passes — keep the higher-confidence / MRZ-valid result.
  static IdScanResult mergeBest(IdScanResult a, IdScanResult b) {
    if (a.mrzValid && !b.mrzValid) return a;
    if (b.mrzValid && !a.mrzValid) return b;
    if (a.confidence != b.confidence) {
      return a.confidence >= b.confidence ? a : b;
    }
    final aScore = _fieldScore(a);
    final bScore = _fieldScore(b);
    return aScore >= bScore ? a : b;
  }

  static int _fieldScore(IdScanResult r) {
    var s = 0;
    if (r.preferredName.isNotEmpty) s += 3;
    if (r.idNumber.isNotEmpty) s += 4;
    if (r.dateOfBirth.isNotEmpty) s += 2;
    if (r.expiryDate.isNotEmpty) s += 1;
    if (r.nationality.isNotEmpty) s += 1;
    if (r.mrzValid) s += 10;
    return s;
  }

  static IdScanResult _parseVisual(
    String text,
    List<String> lines,
    IdScanResult? weakMrz,
  ) {
    final idNumber = _extractIdNumber(text);
    final dates = _extractDates(text);
    final name = _guessName(lines);
    final nationality = _extractNationality(text);
    final docType = weakMrz?.documentType ?? _guessType(text);
    final sex = weakMrz?.sex ?? '';

    // Prefer weak-MRZ fields when visual is empty / junk.
    final resolvedName = name.isNotEmpty
        ? name
        : (weakMrz?.preferredName ?? '');
    final resolvedId = idNumber.isNotEmpty
        ? idNumber
        : (weakMrz?.idNumber ?? '');
    final resolvedDob = dates.dob.isNotEmpty
        ? dates.dob
        : (weakMrz?.dateOfBirth ?? '');
    final resolvedExp = dates.expiry.isNotEmpty
        ? dates.expiry
        : (weakMrz?.expiryDate ?? '');
    final resolvedNat = nationality.isNotEmpty
        ? nationality
        : (weakMrz?.nationality ?? '');

    var confidence = 15;
    final notes = <String>['id_scan_quality_visual'];
    if (resolvedName.isNotEmpty) confidence += 18;
    if (resolvedId.isNotEmpty) confidence += 28;
    if (resolvedDob.isNotEmpty) confidence += 14;
    if (resolvedExp.isNotEmpty) confidence += 10;
    if (resolvedNat.isNotEmpty) confidence += 5;
    if (confidence < 40) notes.add('id_scan_quality_low');
    if (!resolvedName.isNotEmpty && !resolvedId.isNotEmpty) {
      notes.add('id_scan_quality_retry');
    }

    return IdScanResult(
      fullName: resolvedName,
      givenName: weakMrz?.givenName ?? '',
      familyName: weakMrz?.familyName ?? '',
      idNumber: resolvedId,
      dateOfBirth: resolvedDob,
      expiryDate: resolvedExp,
      nationality: resolvedNat,
      sex: sex,
      documentType: docType,
      mrzValid: false,
      confidence: confidence.clamp(0, 100),
      qualityNotes: notes,
    );
  }

  // ─── MRZ ─────────────────────────────────────────────────────────────

  static IdScanResult? _parseMrz(List<String> lines) {
    final candidates = _collectMrzCandidates(lines);
    if (candidates.isEmpty) return null;

    // TD3 passport: 2 × 44
    for (var i = 0; i + 1 < candidates.length; i++) {
      final a = _padOrTrim(candidates[i], 44);
      final b = _padOrTrim(candidates[i + 1], 44);
      if (a.startsWith('P') && a.length == 44 && b.length == 44) {
        final r = _parseTd3(a, b);
        if (r != null) return r;
      }
    }

    // TD1 ID card: 3 × 30
    for (var i = 0; i + 2 < candidates.length; i++) {
      final a = _padOrTrim(candidates[i], 30);
      final b = _padOrTrim(candidates[i + 1], 30);
      final c = _padOrTrim(candidates[i + 2], 30);
      if (_looksTd1Start(a) && a.length == 30 && b.length == 30 && c.length == 30) {
        final r = _parseTd1(a, b, c);
        if (r != null) return r;
      }
    }

    // TD2: 2 × 36
    for (var i = 0; i + 1 < candidates.length; i++) {
      final a = _padOrTrim(candidates[i], 36);
      final b = _padOrTrim(candidates[i + 1], 36);
      if ((a.startsWith('I') || a.startsWith('A') || a.startsWith('C') || a.startsWith('P')) &&
          a.length == 36 &&
          b.length == 36) {
        final r = _parseTd2(a, b);
        if (r != null) return r;
      }
    }

    return null;
  }

  /// Normalize OCR noise and stitch fragmented MRZ lines.
  static List<String> _collectMrzCandidates(List<String> lines) {
    final normalized = <String>[];
    for (final raw in lines) {
      var s = raw
          .toUpperCase()
          .replaceAll(' ', '')
          .replaceAll('«', '<')
          .replaceAll('»', '<')
          .replaceAll('‹', '<')
          .replaceAll('›', '<')
          .replaceAll('>', '<')
          .replaceAll('—', '<')
          .replaceAll('_', '<')
          .replaceAll(RegExp(r'[^A-Z0-9<]'), '');
      s = _fixAmbiguousMrz(s);
      if (s.length >= 20 && RegExp(r'^[A-Z0-9<]+$').hasMatch(s)) {
        normalized.add(s);
      }
    }

    // Stitch adjacent short fragments into 30/36/44 lengths.
    final stitched = <String>[...normalized];
    for (var i = 0; i + 1 < normalized.length; i++) {
      final joined = normalized[i] + normalized[i + 1];
      if (joined.length >= 28 && joined.length <= 50) {
        stitched.add(joined);
      }
      if (i + 2 < normalized.length) {
        final triple = normalized[i] + normalized[i + 1] + normalized[i + 2];
        if (triple.length >= 28 && triple.length <= 50) {
          stitched.add(triple);
        }
      }
    }

    // Prefer lines with many fillers (classic MRZ signal).
    stitched.sort((a, b) {
      final fill = b.split('<').length.compareTo(a.split('<').length);
      if (fill != 0) return fill;
      return b.length.compareTo(a.length);
    });
    return stitched;
  }

  static String _fixAmbiguousMrz(String s) {
    // Only rewrite glyphs trapped inside digit runs (both neighbors digits).
    // Never turn a leading doc letter (L8989…) into 1.
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final c = s[i];
      final prevDigit = i > 0 && _isDigit(s[i - 1]);
      final nextDigit = i + 1 < s.length && _isDigit(s[i + 1]);
      final inDigitRun = prevDigit && nextDigit;
      if (inDigitRun && c == 'O') {
        buf.write('0');
      } else if (inDigitRun && (c == 'I' || c == 'L')) {
        buf.write('1');
      } else if (inDigitRun && c == 'B') {
        buf.write('8');
      } else if (inDigitRun && c == 'S') {
        buf.write('5');
      } else if (inDigitRun && c == 'Z') {
        buf.write('2');
      } else {
        buf.write(c);
      }
    }
    return buf.toString();
  }

  static bool _isDigit(String c) => c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57;

  static String _padOrTrim(String s, int len) {
    if (s.length == len) return s;
    if (s.length > len) return s.substring(0, len);
    return s.padRight(len, '<');
  }

  static bool _looksTd1Start(String l1) =>
      l1.startsWith('I') ||
      l1.startsWith('A') ||
      l1.startsWith('C') ||
      l1.startsWith('ID');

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

    final id = docNo.replaceAll('<', '');
    if (id.length < 5 && names.given.isEmpty && names.family.isEmpty) {
      return null;
    }

    return IdScanResult(
      fullName: _composeName(names.given, names.family),
      givenName: names.given,
      familyName: names.family,
      idNumber: id,
      dateOfBirth: _mrzDate(dob, birth: true),
      expiryDate: _mrzDate(exp, birth: false),
      nationality: nationality.replaceAll('<', ''),
      sex: sex == 'M' || sex == 'F' ? sex : '',
      documentType: IdDocumentType.passport,
      mrzValid: valid,
    );
  }

  static IdScanResult? _parseTd1(String l1, String l2, String l3) {
    // L1: doc(2) + issuer(3) + number(9) + check(1) + optional(15)
    final docNumber = l1.substring(5, 14);
    final docCheck = l1[14];
    final docOk = _check(docNumber, docCheck);

    // L2: dob(6)+check(1)+sex(1)+exp(6)+check(1)+nat(3)+optional(11)+overall(1)
    final dob = l2.substring(0, 6);
    final dobCheck = l2[6];
    final sex = l2[7];
    final exp = l2.substring(8, 14);
    final expCheck = l2[14];
    final nationality = l2.substring(15, 18);

    final dobOk = _check(dob, dobCheck);
    final expOk = _check(exp, expCheck);
    final valid = docOk && dobOk && expOk;

    final names = _mrzNames(l3);
    final id = docNumber.replaceAll('<', '');
    if (id.length < 4 && names.given.isEmpty && names.family.isEmpty) {
      return null;
    }

    final typeCode = l1.substring(0, 2);
    final docType = typeCode.startsWith('P')
        ? IdDocumentType.passport
        : IdDocumentType.nationalId;

    return IdScanResult(
      fullName: _composeName(names.given, names.family),
      givenName: names.given,
      familyName: names.family,
      idNumber: id,
      dateOfBirth: _mrzDate(dob, birth: true),
      expiryDate: _mrzDate(exp, birth: false),
      nationality: nationality.replaceAll('<', ''),
      sex: sex == 'M' || sex == 'F' ? sex : '',
      documentType: docType,
      mrzValid: valid,
    );
  }

  static IdScanResult? _parseTd2(String l1, String l2) {
    final names = _mrzNames(l1.substring(5));
    final docNo = l2.substring(0, 9);
    final docCheck = l2[9];
    final nationality = l2.substring(10, 13);
    final dob = l2.substring(13, 19);
    final dobCheck = l2[19];
    final sex = l2[20];
    final exp = l2.substring(21, 27);
    final expCheck = l2[27];
    final valid =
        _check(docNo, docCheck) && _check(dob, dobCheck) && _check(exp, expCheck);

    return IdScanResult(
      fullName: _composeName(names.given, names.family),
      givenName: names.given,
      familyName: names.family,
      idNumber: docNo.replaceAll('<', ''),
      dateOfBirth: _mrzDate(dob, birth: true),
      expiryDate: _mrzDate(exp, birth: false),
      nationality: nationality.replaceAll('<', ''),
      sex: sex == 'M' || sex == 'F' ? sex : '',
      documentType: IdDocumentType.nationalId,
      mrzValid: valid,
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
    return _mrzCheckDigit(data) == checkChar;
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
    if (code >= 48 && code <= 57) return code - 48;
    if (code >= 65 && code <= 90) return code - 55;
    return 0;
  }

  static String _mrzDate(String yymmdd, {required bool birth}) {
    if (yymmdd.length != 6 || !RegExp(r'^\d{6}$').hasMatch(yymmdd)) {
      return '';
    }
    final yy = int.parse(yymmdd.substring(0, 2));
    final mm = int.parse(yymmdd.substring(2, 4));
    final dd = int.parse(yymmdd.substring(4, 6));
    if (mm < 1 || mm > 12 || dd < 1 || dd > 31) return '';
    final nowYy = DateTime.now().year % 100;
    final int year;
    if (birth) {
      // Birth dates: years slightly in the future → 19xx
      year = yy > nowYy + 1 ? 1900 + yy : 2000 + yy;
    } else {
      // Expiry: prefer 20xx
      year = yy < nowYy - 20 ? 2000 + yy : (yy >= 70 ? 1900 + yy : 2000 + yy);
      if (year < DateTime.now().year - 30) {
        // Still prefer 20xx for near-past expiries misread
      }
    }
    return '${dd.toString().padLeft(2, '0')}/${mm.toString().padLeft(2, '0')}/$year';
  }

  // ─── Visual zone ─────────────────────────────────────────────────────

  static String _extractIdNumber(String text) {
    final patterns = [
      RegExp(
        r'(?:Passport\s*No\.?|Document\s*No\.?|Doc(?:ument)?\s*No\.?|رقم\s*الجواز|ژمارەی\s*پاسپۆرت)[:\s#]*([A-Z0-9]{6,12})',
        caseSensitive: false,
      ),
      RegExp(
        r'(?:National\s*ID|ID\s*No\.?|رقم\s*الهوية|ژمارەی\s*ناسنامە)[:\s#]*([A-Z0-9\-]{6,20})',
        caseSensitive: false,
      ),
      // Iraqi / regional passport: letter + 7–9 digits
      RegExp(r'\b([A-Z]\d{7,9})\b'),
      // Pure digit national IDs (Iraq civil: often 12 digits)
      RegExp(r'\b(\d{10,14})\b'),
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
    if (RegExp(r'^(19|20)\d{2}$').hasMatch(v)) return false;
    if (RegExp(r'^\d{1,5}$').hasMatch(v)) return false;
    // Reject strings that look like mangled "PASSPORT"
    if (_passportTitle.hasMatch(v)) return false;
    return RegExp(r'^[A-Z0-9\-]+$').hasMatch(v);
  }

  static ({String dob, String expiry}) _extractDates(String text) {
    String dob = '';
    String expiry = '';

    final labeledDob = RegExp(
      r'(?:Date of birth|DOB|Birth(?:date)?|تاريخ الميلاد|لەدایکبوون)[:\s]*(\d{1,2}[./\-]\d{1,2}[./\-]\d{2,4})',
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
    // Handle MM/DD/YYYY vs DD/MM/YYYY: if first > 12, it's day-first.
    if (d > 12 && m <= 12) {
      // already day-first
    } else if (m > 12 && d <= 12) {
      final t = d;
      d = m;
      m = t;
    }
    if (y < 100) y += y > 50 ? 1900 : 2000;
    if (d < 1 || d > 31 || m < 1 || m > 12 || y < 1900 || y > 2100) return '';
    return '${d.toString().padLeft(2, '0')}/${m.toString().padLeft(2, '0')}/$y';
  }

  static String _extractNationality(String text) {
    final m = RegExp(
      r'(?:Nationality|Nation|الجنسية|ڕەگەزنامە)[:\s]*([A-Z]{3}|[A-Za-z\u0600-\u06FF ]{3,24})',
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
    String surname = '';
    String given = '';
    for (final line in lines) {
      final lower = line.toLowerCase();
      final after = line.split(RegExp(r'[:：]')).skip(1).join(':').trim();
      if (after.isEmpty) continue;
      final cleaned = _cleanPersonName(after);
      if (cleaned.length < 2) continue;
      if (lower.contains('surname') ||
          lower.contains('family') ||
          lower.contains('last name') ||
          lower.contains('اللقب')) {
        surname = cleaned;
      } else if (lower.contains('given') ||
          lower.contains('first name') ||
          lower.contains('الاسم') ||
          lower.contains('ناو')) {
        given = cleaned;
      }
    }
    final composed = _composeName(given, surname);
    if (composed.split(' ').where((w) => w.length > 1).length >= 2) {
      return composed;
    }
    if (composed.length >= 3) return composed;

    String best = '';
    for (final line in lines) {
      if (line.contains('<')) continue;
      if (RegExp(r'^\d').hasMatch(line)) continue;
      if (_passportTitle.hasMatch(line)) continue;
      final letters = RegExp(
        r"[A-Za-z\u0600-\u06FF\u0750-\u077F][A-Za-z\u0600-\u06FF\u0750-\u077F\s\-']{2,}",
      ).firstMatch(line);
      if (letters == null) continue;
      final v = _cleanPersonName(letters.group(0)!);
      if (v.isEmpty) continue;
      final words = v.split(' ').where((w) => w.length > 1).length;
      if (words >= 2 && v.length > best.length && words <= 6) {
        best = v;
      }
    }
    return best;
  }

  static String _cleanPersonName(String raw) {
    var s = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (s.isEmpty) return '';
    final upper = s.toUpperCase();

    if (_passportTitle.hasMatch(s) && s.split(' ').length <= 2) return '';

    for (final junk in _nameJunkExact) {
      if (upper == junk) return '';
      if (upper.split(' ').every((w) => _nameJunkExact.contains(w))) return '';
    }

    // Strip leading junk tokens
    final parts = s
        .split(' ')
        .where((w) => !_nameJunkExact.contains(w.toUpperCase()))
        .where((w) => !_passportTitle.hasMatch(w))
        .toList();
    s = parts.join(' ').trim();
    if (s.length < 3) return '';
    // Need at least one letter that isn't a document keyword
    if (!RegExp(r'[A-Za-z\u0600-\u06FF]{2,}').hasMatch(s)) return '';
    return s;
  }

  static IdDocumentType _guessType(String text) {
    final t = text.toLowerCase();
    if (t.contains('passport') ||
        t.contains('جواز') ||
        t.contains('پاسپۆرت') ||
        _passportTitle.hasMatch(text)) {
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
