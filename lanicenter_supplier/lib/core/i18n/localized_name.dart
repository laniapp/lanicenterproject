import 'package:lanicenter_supplier/l10n/app_strings.dart';

/// Pick EN / CKB / AR copy for the active UI language (with fallbacks).
String localizedTriple({
  required AppLang lang,
  required String nameEn,
  required String nameCkb,
  required String nameAr,
  String fallback = '',
}) {
  String pick(String primary, String a, String b, String c) {
    for (final v in [primary, a, b, c, fallback]) {
      final t = v.trim();
      if (t.isNotEmpty) return t;
    }
    return '';
  }

  switch (lang) {
    case AppLang.en:
      return pick(nameEn, nameCkb, nameAr, fallback);
    case AppLang.ar:
      return pick(nameAr, nameEn, nameCkb, fallback);
    case AppLang.ckb:
    case AppLang.bad:
      return pick(nameCkb, nameEn, nameAr, fallback);
  }
}
