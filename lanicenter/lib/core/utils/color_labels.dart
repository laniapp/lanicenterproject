/// Built-in catalog color names → (ckb, ar). English id stays the storage key.
const kProductColorI18n = <String, (String, String)>{
  'black': ('ڕەش', 'أسود'),
  'white': ('سپی', 'أبيض'),
  'gray': ('خۆڵەمێشی', 'رمادي'),
  'grey': ('خۆڵەمێشی', 'رمادي'),
  'silver': ('زیو', 'فضي'),
  'red': ('سوور', 'أحمر'),
  'pink': ('پەمەیی', 'وردي'),
  'orange': ('پرتەقاڵی', 'برتقالي'),
  'yellow': ('زەرد', 'أصفر'),
  'green': ('سەوز', 'أخضر'),
  'teal': ('شین-سەوز', 'أخضر مزرق'),
  'blue': ('شین', 'أزرق'),
  'navy': ('شینی تۆخ', 'كحلي'),
  'purple': ('مۆر', 'بنفسجي'),
  'brown': ('قاوەیی', 'بني'),
  'beige': ('بێژ', 'بيج'),
  'gold': ('زێڕین', 'ذهبي'),
  'aqua': ('ئاوی', 'أكوا'),
  'bronze': ('برۆنز', 'برونزي'),
  'charcoal': ('خەڵووزی', 'فحمي'),
  'burgundy': ('بۆرجەندی', 'بورغندي'),
  'coral': ('مەرجانی', 'مرجاني'),
  'copper': ('مس', 'نحاسي'),
  'chocolate': ('شوکۆلاتە', 'شوكولاتة'),
  'forest': ('دارستانی', 'أخضر غابي'),
  'cyan': ('شینی کاڵ', 'سماوي'),
  'cream': ('کرێم', 'كريمي'),
  'ivory': ('عاجی', 'عاجي'),
  'indigo': ('نیلەیی', 'نيلي'),
  'hot pink': ('پەمەیی گەش', 'وردي فاقع'),
  'lime': ('لیمۆیی', 'ليموني'),
  'lavender': ('لاڤەندەر', 'لافندر'),
  'khaki': ('خاکی', 'كاكي'),
  'mint': ('نانە', 'نعناعي'),
  'maroon': ('مەڕوون', 'كستنائي'),
  'magenta': ('مەجێنتا', 'ماجنتا'),
  'mustard': ('خەردەل', 'خردلي'),
  'multicolor': ('فرەڕەنگ', 'متعدد الألوان'),
  'olive': ('زەیتوونی', 'زيتوني'),
  'off white': ('سپی کاڵ', 'أبيض مائل'),
  'royal blue': ('شینی شاھانە', 'أزرق ملكي'),
};

String localizeColorName(String raw, String langCode) {
  final id = raw.trim();
  if (id.isEmpty) return id;
  final mapped = kProductColorI18n[id.toLowerCase()];
  if (mapped == null) return id;
  switch (langCode) {
    case 'ar':
      return mapped.$2;
    case 'en':
      return id;
    default:
      return mapped.$1;
  }
}
