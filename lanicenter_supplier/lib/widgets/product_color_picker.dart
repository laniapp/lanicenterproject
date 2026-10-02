import 'package:flutter/material.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';

/// Named product color (English id stored; labels localized).
class ProductColorOption {
  const ProductColorOption({
    required this.id,
    required this.swatch,
    this.nameCkb,
    this.nameAr,
  });

  final String id;
  final Color swatch;
  final String? nameCkb;
  final String? nameAr;

  String labelFor(String lang) {
    final mapped = kProductColorI18n[id.toLowerCase()];
    if (lang == 'ckb') {
      final n = nameCkb?.trim();
      if (n != null && n.isNotEmpty && n.toLowerCase() != id.toLowerCase()) {
        return n;
      }
      if (mapped != null) return mapped.$1;
    } else if (lang == 'ar') {
      final n = nameAr?.trim();
      if (n != null && n.isNotEmpty && n.toLowerCase() != id.toLowerCase()) {
        return n;
      }
      if (mapped != null) return mapped.$2;
    }
    return id;
  }
}

/// (ckb, ar) for catalog English ids.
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
};

const kProductColorOptions = <ProductColorOption>[
  ProductColorOption(id: 'Aqua', swatch: Color(0xFF22D3EE)),
  ProductColorOption(id: 'Beige', swatch: Color(0xFFD6C6A8)),
  ProductColorOption(id: 'Black', swatch: Color(0xFF111827)),
  ProductColorOption(id: 'Blue', swatch: Color(0xFF2563EB)),
  ProductColorOption(id: 'Bronze', swatch: Color(0xFFCD7F32)),
  ProductColorOption(id: 'Brown', swatch: Color(0xFF92400E)),
  ProductColorOption(id: 'Burgundy', swatch: Color(0xFF800020)),
  ProductColorOption(id: 'Charcoal', swatch: Color(0xFF36454F)),
  ProductColorOption(id: 'Chocolate', swatch: Color(0xFF7B3F00)),
  ProductColorOption(id: 'Copper', swatch: Color(0xFFB87333)),
  ProductColorOption(id: 'Coral', swatch: Color(0xFFFF7F50)),
  ProductColorOption(id: 'Cream', swatch: Color(0xFFFFFDD0)),
  ProductColorOption(id: 'Cyan', swatch: Color(0xFF06B6D4)),
  ProductColorOption(id: 'Forest', swatch: Color(0xFF166534)),
  ProductColorOption(id: 'Gold', swatch: Color(0xFFD4A017)),
  ProductColorOption(id: 'Gray', swatch: Color(0xFF6B7280)),
  ProductColorOption(id: 'Green', swatch: Color(0xFF16A34A)),
  ProductColorOption(id: 'Hot Pink', swatch: Color(0xFFFF69B4)),
  ProductColorOption(id: 'Indigo', swatch: Color(0xFF4338CA)),
  ProductColorOption(id: 'Ivory', swatch: Color(0xFFFFFFF0)),
  ProductColorOption(id: 'Khaki', swatch: Color(0xFFC3B091)),
  ProductColorOption(id: 'Lavender', swatch: Color(0xFFC4B5FD)),
  ProductColorOption(id: 'Lime', swatch: Color(0xFF84CC16)),
  ProductColorOption(id: 'Magenta', swatch: Color(0xFFD946EF)),
  ProductColorOption(id: 'Maroon', swatch: Color(0xFF800000)),
  ProductColorOption(id: 'Mint', swatch: Color(0xFF6EE7B7)),
  ProductColorOption(id: 'Multicolor', swatch: Color(0xFF6366F1)),
  ProductColorOption(id: 'Mustard', swatch: Color(0xFFEAB308)),
  ProductColorOption(id: 'Navy', swatch: Color(0xFF1E3A8A)),
  ProductColorOption(id: 'Off White', swatch: Color(0xFFFAF9F6)),
  ProductColorOption(id: 'Olive', swatch: Color(0xFF808000)),
  ProductColorOption(id: 'Orange', swatch: Color(0xFFF97316)),
  ProductColorOption(id: 'Pink', swatch: Color(0xFFEC4899)),
  ProductColorOption(id: 'Purple', swatch: Color(0xFF7C3AED)),
  ProductColorOption(id: 'Red', swatch: Color(0xFFDC2626)),
  ProductColorOption(id: 'Silver', swatch: Color(0xFFC0C0C0)),
  ProductColorOption(id: 'Teal', swatch: Color(0xFF0D9488)),
  ProductColorOption(id: 'White', swatch: Color(0xFFF8FAFC)),
  ProductColorOption(id: 'Yellow', swatch: Color(0xFFEAB308)),
];

Color _colorFromHex(String? hex, {Color fallback = const Color(0xFF6B7280)}) {
  final raw = (hex ?? '').trim().replaceFirst('#', '');
  if (raw.length != 6) return fallback;
  final v = int.tryParse(raw, radix: 16);
  if (v == null) return fallback;
  return Color(0xFF000000 | v);
}

String colorLabel(
  String id, {
  required String lang,
  List<ProductColorOption> options = kProductColorOptions,
}) {
  for (final o in options) {
    if (o.id.toLowerCase() == id.toLowerCase()) return o.labelFor(lang);
  }
  return ProductColorOption(id: id, swatch: const Color(0xFF6B7280)).labelFor(lang);
}

/// Merge server catalog with built-in swatches (server names win when present).
List<ProductColorOption> mergeProductColorCatalog(
  Iterable<Map<String, dynamic>> rows,
) {
  final byId = <String, ProductColorOption>{
    for (final o in kProductColorOptions) o.id.toLowerCase(): o,
  };
  for (final row in rows) {
    final nameEn = '${row['nameEn'] ?? row['slug'] ?? ''}'.trim();
    if (nameEn.isEmpty) continue;
    final key = nameEn.toLowerCase();
    final prev = byId[key];
    byId[key] = ProductColorOption(
      id: nameEn,
      swatch: _colorFromHex(
        row['hex']?.toString(),
        fallback: prev?.swatch ?? const Color(0xFF6B7280),
      ),
      nameCkb: '${row['nameCkb'] ?? ''}'.trim().isEmpty
          ? prev?.nameCkb
          : '${row['nameCkb']}'.trim(),
      nameAr: '${row['nameAr'] ?? ''}'.trim().isEmpty
          ? prev?.nameAr
          : '${row['nameAr']}'.trim(),
    );
  }
  final out = byId.values.toList()
    ..sort((a, b) => a.id.toLowerCase().compareTo(b.id.toLowerCase()));
  return out;
}

Set<String> parseProductColors(String raw) {
  final out = <String>{};
  for (final part in raw.split(RegExp(r'[,;/|]'))) {
    final t = part.trim();
    if (t.isEmpty) continue;
    String? matched;
    for (final o in kProductColorOptions) {
      if (o.id.toLowerCase() == t.toLowerCase()) {
        matched = o.id;
        break;
      }
    }
    out.add(matched ?? t);
  }
  return out;
}

String encodeProductColors(Iterable<String> selected) =>
    selected.map((e) => e.trim()).where((e) => e.isNotEmpty).join(', ');

String _slugifyColorName(String raw) {
  final s = raw
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return s.isEmpty ? 'custom' : (s.length > 48 ? s.substring(0, 48) : s);
}

String _hexForColorName(String name, [List<ProductColorOption>? options]) {
  final list = options ?? kProductColorOptions;
  for (final o in list) {
    if (o.id.toLowerCase() == name.toLowerCase()) {
      final v = o.swatch.toARGB32() & 0xFFFFFF;
      return '#${v.toRadixString(16).padLeft(6, '0').toUpperCase()}';
    }
  }
  return '#6B7280';
}

/// Storefront-compatible colorOptions from selected names (+ item colors).
///
/// Pass [imageUrlByColor] (color name → variant/image URL) so each color chip
/// can resolve a distinct thumbnail on the buyer PDP.
List<Map<String, dynamic>> buildColorOptionsPayload(
  Iterable<String> selected, {
  Iterable<String> extraNames = const [],
  List<ProductColorOption> options = kProductColorOptions,
  Map<String, String> imageUrlByColor = const {},
}) {
  final seen = <String>{};
  final out = <Map<String, dynamic>>[];
  String? imageFor(String name) {
    final direct = imageUrlByColor[name]?.trim();
    if (direct != null && direct.isNotEmpty) return direct;
    final lower = name.toLowerCase();
    for (final e in imageUrlByColor.entries) {
      if (e.key.trim().toLowerCase() == lower && e.value.trim().isNotEmpty) {
        return e.value.trim();
      }
    }
    return null;
  }

  for (final raw in [...selected, ...extraNames]) {
    final name = raw.trim();
    if (name.isEmpty) continue;
    final slug = _slugifyColorName(name);
    if (seen.contains(slug)) continue;
    seen.add(slug);
    final img = imageFor(name);
    out.add({
      'slug': slug,
      'nameEn': name,
      'nameCkb': colorLabel(name, lang: 'ckb', options: options),
      'nameAr': colorLabel(name, lang: 'ar', options: options),
      'hex': _hexForColorName(name, options),
      'imageUrl': ?img,
    });
    if (out.length >= 24) break;
  }
  return out;
}

/// Multi-select dropdown of catalog colors (localized labels + swatch tags).
class ProductColorPicker extends StatelessWidget {
  const ProductColorPicker({
    super.key,
    required this.selected,
    required this.onChanged,
    required this.lang,
    this.title = 'colors',
    this.hint,
    this.options = kProductColorOptions,
    this.labelOf,
  });

  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;
  final String lang;
  final String title;
  final String? hint;
  final List<ProductColorOption> options;
  final String Function(String id)? labelOf;

  String _label(ProductColorOption opt) =>
      labelOf?.call(opt.id) ?? opt.labelFor(lang);

  @override
  Widget build(BuildContext context) {
    final opts = options.isEmpty ? kProductColorOptions : options;
    final byId = {for (final o in opts) o.id: o};
    final items = <String, String>{};
    void put(String label, String id) {
      var key = label;
      if (items.containsKey(key) && items[key] != id) {
        key = '$label ($id)';
      }
      items[key] = id;
    }

    for (final opt in opts) {
      put(_label(opt), opt.id);
    }
    for (final id in selected) {
      if (!items.containsValue(id)) {
        put(colorLabel(id, lang: lang, options: opts), id);
      }
    }

    return FMultiSelect<String>.search(
      items,
      control: FMultiValueControl.lifted(
        value: selected,
        onChange: onChanged,
      ),
      label: Text(title),
      hint: Text(hint ?? title),
      clearable: true,
      tagBuilder: (context, enabled, controller, style, value, label) {
        final opt = byId[value];
        return FMultiSelectTag(
          style: style.tagStyle,
          onPress: enabled ? () => controller.update(value, add: false) : null,
          label: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (opt != null) ...[
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: opt.swatch,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: opt.swatch.computeLuminance() > 0.85
                          ? LaniColors.border
                          : Colors.black26,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              label,
            ],
          ),
        );
      },
    );
  }
}
