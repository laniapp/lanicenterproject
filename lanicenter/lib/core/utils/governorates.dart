import 'package:lanicenter/l10n/app_locale.dart';

class IraqGovernorate {
  const IraqGovernorate({
    required this.en,
    required this.ckb,
    required this.ar,
    this.aliases = const [],
  });

  final String en;
  final String ckb;
  final String ar;
  final List<String> aliases;

  String label(AppLang lang) => switch (lang) {
        AppLang.ckb || AppLang.bad || AppLang.hac => ckb,
        AppLang.ar => ar,
        AppLang.en || AppLang.kmr => en,
      };
}

const iraqGovernorates = <IraqGovernorate>[
  IraqGovernorate(
    en: 'Erbil',
    ckb: 'ھەولێر',
    ar: 'أربيل',
    aliases: ['hawler', 'hewlêr', 'irbil', 'arbil'],
  ),
  IraqGovernorate(
    en: 'Sulaymaniyah',
    ckb: 'سلێمانی',
    ar: 'السليمانية',
    aliases: ['as-sulaymaniyah', 'slemani', 'sulaimani', 'sulaymaniyah governorate'],
  ),
  IraqGovernorate(
    en: 'Duhok',
    ckb: 'دھۆک',
    ar: 'دهوك',
    aliases: ['dahuk', 'dihok'],
  ),
  IraqGovernorate(
    en: 'Halabja',
    ckb: 'ھەڵەبجە',
    ar: 'حلبجة',
    aliases: ['halabjah'],
  ),
  IraqGovernorate(
    en: 'Baghdad',
    ckb: 'بەغدا',
    ar: 'بغداد',
  ),
  IraqGovernorate(
    en: 'Basra',
    ckb: 'بەسرە',
    ar: 'البصرة',
    aliases: ['al-basrah', 'basrah'],
  ),
  IraqGovernorate(
    en: 'Najaf',
    ckb: 'نەجەف',
    ar: 'النجف',
    aliases: ['an-najaf'],
  ),
  IraqGovernorate(
    en: 'Karbala',
    ckb: 'کەربەلا',
    ar: 'كربلاء',
    aliases: ['karbalaa'],
  ),
  IraqGovernorate(
    en: 'Kirkuk',
    ckb: 'کەرکووک',
    ar: 'كركوك',
  ),
  IraqGovernorate(
    en: 'Mosul',
    ckb: 'مووسڵ',
    ar: 'الموصل',
    aliases: ['ninawa', 'nineveh'],
  ),
];

String localizeGovernorate(String raw, AppLang lang) {
  // Map labels and older saved addresses use both Kurdish heh forms.
  // Normalize for display only; keep the shipping-zone lookup independent.
  String displayKey(String value) => _norm(value).replaceAll('\u0647', '\u06be');
  final key = displayKey(raw);
  if (key.isEmpty) return raw;
  for (final g in iraqGovernorates) {
    final names = [g.en, g.ckb, g.ar, ...g.aliases].map(displayKey);
    if (names.contains(key) || names.any((n) => key.contains(n) || n.contains(key))) {
      return g.label(lang);
    }
  }
  return raw;
}

/// English / zone key for shipping-quote APIs (matches server zone lookup).
String canonicalGovernorate(String raw) {
  final key = _norm(raw);
  if (key.isEmpty) return raw.trim();
  for (final g in iraqGovernorates) {
    final names = [g.en, g.ckb, g.ar, ...g.aliases].map(_norm);
    if (names.contains(key) ||
        names.any((n) => key.contains(n) || n.contains(key))) {
      return g.en;
    }
  }
  return raw.trim();
}

String nominatimAcceptLanguage(AppLang lang) => switch (lang) {
      AppLang.ckb || AppLang.bad || AppLang.hac => 'ckb,ku,ar,en',
      AppLang.ar => 'ar,ckb,en',
      AppLang.en || AppLang.kmr => 'en,ar,ckb,kmr',
    };

String _norm(String raw) => raw
    .trim()
    .toLowerCase()
    .replaceAll('governorate', '')
    .replaceAll('province', '')
    .replaceAll('محافظة', '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();
