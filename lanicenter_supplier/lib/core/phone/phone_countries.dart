/// Country dial list matching `server/public/seller/js/auth-ui.js` COUNTRIES.
class PhoneCountry {
  const PhoneCountry({
    required this.iso,
    required this.dial,
    required this.min,
    required this.max,
    required this.en,
    required this.ar,
    required this.ckb,
  });

  final String iso;
  final String dial;
  final int min;
  final int max;
  final String en;
  final String ar;
  final String ckb;

  String nameFor(String lang) {
    switch (lang) {
      case 'ar':
        return ar.isNotEmpty ? ar : en;
      case 'ckb':
      case 'bad':
      case 'badini':
      case 'bahdini':
        return ckb.isNotEmpty ? ckb : en;
      default:
        return en;
    }
  }
}

const List<PhoneCountry> kPhoneCountries = [
  PhoneCountry(iso: 'IQ', dial: '964', min: 10, max: 10, en: 'Iraq', ar: 'العراق', ckb: 'عێراق'),
  PhoneCountry(iso: 'SA', dial: '966', min: 9, max: 9, en: 'Saudi Arabia', ar: 'السعودية', ckb: 'عەرەبستانی سعودی'),
  PhoneCountry(iso: 'AE', dial: '971', min: 9, max: 9, en: 'United Arab Emirates', ar: 'الإمارات', ckb: 'ئیمارات'),
  PhoneCountry(iso: 'KW', dial: '965', min: 8, max: 8, en: 'Kuwait', ar: 'الكويت', ckb: 'کوەیت'),
  PhoneCountry(iso: 'QA', dial: '974', min: 8, max: 8, en: 'Qatar', ar: 'قطر', ckb: 'قەتەر'),
  PhoneCountry(iso: 'BH', dial: '973', min: 8, max: 8, en: 'Bahrain', ar: 'البحرين', ckb: 'بەحرەین'),
  PhoneCountry(iso: 'OM', dial: '968', min: 8, max: 8, en: 'Oman', ar: 'عُمان', ckb: 'عومان'),
  PhoneCountry(iso: 'JO', dial: '962', min: 8, max: 9, en: 'Jordan', ar: 'الأردن', ckb: 'ئوردن'),
  PhoneCountry(iso: 'LB', dial: '961', min: 7, max: 8, en: 'Lebanon', ar: 'لبنان', ckb: 'لوبنان'),
  PhoneCountry(iso: 'SY', dial: '963', min: 8, max: 9, en: 'Syria', ar: 'سوريا', ckb: 'سوریا'),
  PhoneCountry(iso: 'TR', dial: '90', min: 10, max: 10, en: 'Turkey', ar: 'تركيا', ckb: 'تورکیا'),
  PhoneCountry(iso: 'IR', dial: '98', min: 10, max: 10, en: 'Iran', ar: 'إيران', ckb: 'ئێران'),
  PhoneCountry(iso: 'EG', dial: '20', min: 10, max: 10, en: 'Egypt', ar: 'مصر', ckb: 'میسر'),
  PhoneCountry(iso: 'US', dial: '1', min: 10, max: 10, en: 'United States', ar: 'الولايات المتحدة', ckb: 'ئەمریکا'),
  PhoneCountry(iso: 'CA', dial: '1', min: 10, max: 10, en: 'Canada', ar: 'كندا', ckb: 'کەنەدا'),
  PhoneCountry(iso: 'GB', dial: '44', min: 10, max: 10, en: 'United Kingdom', ar: 'المملكة المتحدة', ckb: 'بەریتانیا'),
  PhoneCountry(iso: 'DE', dial: '49', min: 10, max: 11, en: 'Germany', ar: 'ألمانيا', ckb: 'ئەڵمانیا'),
  PhoneCountry(iso: 'FR', dial: '33', min: 9, max: 9, en: 'France', ar: 'فرنسا', ckb: 'فەڕەنسا'),
  PhoneCountry(iso: 'NL', dial: '31', min: 9, max: 9, en: 'Netherlands', ar: 'هولندا', ckb: 'هۆڵەندا'),
  PhoneCountry(iso: 'SE', dial: '46', min: 7, max: 10, en: 'Sweden', ar: 'السويد', ckb: 'سوید'),
  PhoneCountry(iso: 'NO', dial: '47', min: 8, max: 8, en: 'Norway', ar: 'النرويج', ckb: 'نەرویج'),
  PhoneCountry(iso: 'DK', dial: '45', min: 8, max: 8, en: 'Denmark', ar: 'الدنمارك', ckb: 'دانیمارک'),
  PhoneCountry(iso: 'FI', dial: '358', min: 6, max: 10, en: 'Finland', ar: 'فنلندا', ckb: 'فینلاند'),
  PhoneCountry(iso: 'IT', dial: '39', min: 9, max: 10, en: 'Italy', ar: 'إيطاليا', ckb: 'ئیتالیا'),
  PhoneCountry(iso: 'ES', dial: '34', min: 9, max: 9, en: 'Spain', ar: 'إسبانيا', ckb: 'ئیسپانیا'),
  PhoneCountry(iso: 'PT', dial: '351', min: 9, max: 9, en: 'Portugal', ar: 'البرتغال', ckb: 'پورتوگال'),
  PhoneCountry(iso: 'PL', dial: '48', min: 9, max: 9, en: 'Poland', ar: 'بولندا', ckb: 'پۆڵەندا'),
  PhoneCountry(iso: 'RU', dial: '7', min: 10, max: 10, en: 'Russia', ar: 'روسيا', ckb: 'ڕووسیا'),
  PhoneCountry(iso: 'UA', dial: '380', min: 9, max: 9, en: 'Ukraine', ar: 'أوكرانيا', ckb: 'ئۆکراینا'),
  PhoneCountry(iso: 'IN', dial: '91', min: 10, max: 10, en: 'India', ar: 'الهند', ckb: 'هیندستان'),
  PhoneCountry(iso: 'PK', dial: '92', min: 10, max: 10, en: 'Pakistan', ar: 'باكستان', ckb: 'پاکستان'),
  PhoneCountry(iso: 'BD', dial: '880', min: 10, max: 10, en: 'Bangladesh', ar: 'بنغلاديش', ckb: 'بەنگلادیش'),
  PhoneCountry(iso: 'CN', dial: '86', min: 11, max: 11, en: 'China', ar: 'الصين', ckb: 'چین'),
  PhoneCountry(iso: 'JP', dial: '81', min: 10, max: 10, en: 'Japan', ar: 'اليابان', ckb: 'ژاپۆن'),
  PhoneCountry(iso: 'KR', dial: '82', min: 9, max: 10, en: 'South Korea', ar: 'كوريا الجنوبية', ckb: 'کۆریای باشوور'),
  PhoneCountry(iso: 'AU', dial: '61', min: 9, max: 9, en: 'Australia', ar: 'أستراليا', ckb: 'ئوسترالیا'),
  PhoneCountry(iso: 'NZ', dial: '64', min: 8, max: 10, en: 'New Zealand', ar: 'نيوزيلندا', ckb: 'نیوزیلاند'),
  PhoneCountry(iso: 'BR', dial: '55', min: 10, max: 11, en: 'Brazil', ar: 'البرازيل', ckb: 'بەڕازیل'),
  PhoneCountry(iso: 'MX', dial: '52', min: 10, max: 10, en: 'Mexico', ar: 'المكسيك', ckb: 'مەکسیک'),
  PhoneCountry(iso: 'ZA', dial: '27', min: 9, max: 9, en: 'South Africa', ar: 'جنوب أفريقيا', ckb: 'ئەفریقای باشوور'),
  PhoneCountry(iso: 'NG', dial: '234', min: 8, max: 10, en: 'Nigeria', ar: 'نيجيريا', ckb: 'نیجیریا'),
  PhoneCountry(iso: 'KE', dial: '254', min: 9, max: 9, en: 'Kenya', ar: 'كينيا', ckb: 'کینیا'),
  PhoneCountry(iso: 'MA', dial: '212', min: 9, max: 9, en: 'Morocco', ar: 'المغرب', ckb: 'مەغریب'),
  PhoneCountry(iso: 'DZ', dial: '213', min: 9, max: 9, en: 'Algeria', ar: 'الجزائر', ckb: 'جەزائیر'),
  PhoneCountry(iso: 'TN', dial: '216', min: 8, max: 8, en: 'Tunisia', ar: 'تونس', ckb: 'توونس'),
  PhoneCountry(iso: 'LY', dial: '218', min: 9, max: 9, en: 'Libya', ar: 'ليبيا', ckb: 'لیبیا'),
  PhoneCountry(iso: 'SD', dial: '249', min: 9, max: 9, en: 'Sudan', ar: 'السودان', ckb: 'سوودان'),
  PhoneCountry(iso: 'YE', dial: '967', min: 9, max: 9, en: 'Yemen', ar: 'اليمن', ckb: 'یەمەن'),
  PhoneCountry(iso: 'AF', dial: '93', min: 9, max: 9, en: 'Afghanistan', ar: 'أفغانستان', ckb: 'ئەفغانستان'),
  PhoneCountry(iso: 'MY', dial: '60', min: 9, max: 10, en: 'Malaysia', ar: 'ماليزيا', ckb: 'مالیزیا'),
  PhoneCountry(iso: 'ID', dial: '62', min: 9, max: 12, en: 'Indonesia', ar: 'إندونيسيا', ckb: 'ئیندۆنیزیا'),
  PhoneCountry(iso: 'PH', dial: '63', min: 10, max: 10, en: 'Philippines', ar: 'الفلبين', ckb: 'فلیپین'),
  PhoneCountry(iso: 'SG', dial: '65', min: 8, max: 8, en: 'Singapore', ar: 'سنغافورة', ckb: 'سینگاپور'),
  PhoneCountry(iso: 'TH', dial: '66', min: 9, max: 9, en: 'Thailand', ar: 'تايلاند', ckb: 'تایلەند'),
  PhoneCountry(iso: 'VN', dial: '84', min: 9, max: 10, en: 'Vietnam', ar: 'فيتنام', ckb: 'ڤیەتنام'),
  PhoneCountry(iso: 'CH', dial: '41', min: 9, max: 9, en: 'Switzerland', ar: 'سويسرا', ckb: 'سویسرا'),
  PhoneCountry(iso: 'AT', dial: '43', min: 10, max: 11, en: 'Austria', ar: 'النمسا', ckb: 'نەمسا'),
  PhoneCountry(iso: 'BE', dial: '32', min: 8, max: 9, en: 'Belgium', ar: 'بلجيكا', ckb: 'بەلژیک'),
  PhoneCountry(iso: 'IE', dial: '353', min: 9, max: 9, en: 'Ireland', ar: 'أيرلندا', ckb: 'ئیرلەندا'),
  PhoneCountry(iso: 'GR', dial: '30', min: 10, max: 10, en: 'Greece', ar: 'اليونان', ckb: 'یۆنان'),
  PhoneCountry(iso: 'CZ', dial: '420', min: 9, max: 9, en: 'Czechia', ar: 'التشيك', ckb: 'کۆماری چیک'),
  PhoneCountry(iso: 'RO', dial: '40', min: 9, max: 9, en: 'Romania', ar: 'رومانيا', ckb: 'ڕۆمانیا'),
  PhoneCountry(iso: 'HU', dial: '36', min: 8, max: 9, en: 'Hungary', ar: 'المجر', ckb: 'مەجارستان'),
  PhoneCountry(iso: 'PS', dial: '970', min: 9, max: 9, en: 'Palestine', ar: 'فلسطين', ckb: 'فەلەستین'),
];

String digitsOnly(String? value) =>
    (value ?? '').replaceAll(RegExp(r'\D+'), '');

PhoneCountry findCountryByIso(String? iso) {
  final key = (iso ?? '').toUpperCase();
  for (final c in kPhoneCountries) {
    if (c.iso == key) return c;
  }
  return kPhoneCountries.first;
}

({PhoneCountry country, String national}) parseFullPhone(String? raw) {
  var digits = digitsOnly(raw);
  if (digits.startsWith('00')) digits = digits.substring(2);

  final sorted = List<PhoneCountry>.from(kPhoneCountries)
    ..sort((a, b) => b.dial.length.compareTo(a.dial.length));
  for (final c in sorted) {
    if (digits.startsWith(c.dial)) {
      var national = digits.substring(c.dial.length);
      if (national.startsWith('0')) national = national.substring(1);
      return (country: c, national: national);
    }
  }

  // Iraq local 07XXXXXXXX
  if (digits.startsWith('07') && digits.length >= 10) {
    return (
      country: findCountryByIso('IQ'),
      national: digits.replaceFirst(RegExp(r'^0'), ''),
    );
  }

  return (
    country: findCountryByIso('IQ'),
    national: digits.replaceFirst(RegExp(r'^0'), ''),
  );
}

String flagEmoji(String? iso) {
  final code = (iso ?? '').toUpperCase();
  if (!RegExp(r'^[A-Z]{2}$').hasMatch(code)) return '🌐';
  return String.fromCharCodes(
    code.codeUnits.map((ch) => 0x1F1E6 - 0x41 + ch),
  );
}

String fullE164Digits(String dial, String national) =>
    '${digitsOnly(dial)}${digitsOnly(national)}';

/// Iraq national digits: strip trunk `0`, max 10 (`7XXXXXXXXX`).
String normalizeIqNationalDigits(String? raw) {
  var d = digitsOnly(raw);
  d = d.replaceFirst(RegExp(r'^0+'), '');
  if (d.length > 10) d = d.substring(0, 10);
  return d;
}

/// Display grouping for IQ mobiles: `770 123 4567`.
String formatIqNationalGrouped(String? raw) {
  final d = normalizeIqNationalDigits(raw);
  if (d.isEmpty) return '';
  final buf = StringBuffer();
  for (var i = 0; i < d.length; i++) {
    if (i == 3 || i == 6) buf.write(' ');
    buf.write(d[i]);
  }
  return buf.toString();
}
