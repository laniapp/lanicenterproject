// File: lib/l10n/localized_text.dart
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/models/category.dart';
import 'package:lanicenter/models/discovery.dart';
import 'package:lanicenter/models/product.dart';

const _categoryI18n = <String, Map<String, String>>{
  'furniture': {'en': 'Furniture', 'ckb': 'کەلوپەلی ماڵ', 'ar': 'أثاث'},
  'lighting': {'en': 'Lighting', 'ckb': 'ڕووناکی', 'ar': 'إضاءة'},
  'bedroom': {'en': 'Bedroom', 'ckb': 'ژووری خەوتن', 'ar': 'غرفة نوم'},
  'storage': {'en': 'Storage', 'ckb': 'کۆگا', 'ar': 'تخزين'},
  'decor': {'en': 'Decor', 'ckb': 'ڕازاندنەوە', 'ar': 'ديكور'},
  'office': {'en': 'Office', 'ckb': 'ئۆفیس', 'ar': 'مكتب'},
  'general': {'en': 'General', 'ckb': 'گشتی', 'ar': 'عام'},
};

/// Strip QA/seed suffixes and marketplace import cruft (Amazon og:title tails, color seeds).
String cleanSeedDisplayName(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return s;
  s = s.replaceAll(RegExp(r'\s*[—–-]\s*[A-Za-z][A-Za-z\s/-]*#\d+\s*$'), '');
  s = s.replaceAll(RegExp(r'\s*#\d+\s*$'), '');
  s = s.replaceAll(
    RegExp(
      r'^(Green|Brown|Terracotta|Emerald|White|Black|Grey|Gray|Pink|Navy|Gold|Silver|Amber|Rose|Multicolor|Floral)\s+',
      caseSensitive: false,
    ),
    '',
  );
  // Amazon / dropship import tails (keep brand names in title body).
  s = s.replaceAll(RegExp(r'\s*:\s*Cell Phones[^:]*$', caseSensitive: false), '');
  s = s.replaceAll(RegExp(r'\s*:\s*Electronics\s*$', caseSensitive: false), '');
  s = s.replaceAll(RegExp(r'\s*[|]\s*Amazon[^|]*$', caseSensitive: false), '');
  s = s.replaceAll(RegExp(r'\s*-\s*Amazon\.com[^|]*$', caseSensitive: false), '');
  s = s.replaceAll(RegExp(r'\s*:\s*Amazon\.com[^|]*$', caseSensitive: false), '');
  s = s.replaceAll(RegExp(r'[\u2026.]{2,}\s*$'), '…');
  s = s.replaceAll(RegExp(r'\s+'), ' ');
  final cleaned = s.trim();
  return cleaned.isNotEmpty ? cleaned : raw.trim();
}

extension ProductL10n on Product {
  String localizedName(AppLang lang) {
    final raw = switch (lang) {
      AppLang.en || AppLang.kmr => nameEn.isNotEmpty ? nameEn : name,
      AppLang.ar => (nameAr != null && nameAr!.trim().isNotEmpty)
          ? nameAr!
          : (nameEn.isNotEmpty ? nameEn : name),
      AppLang.ckb || AppLang.bad || AppLang.hac => nameCkb.isNotEmpty
          ? nameCkb
          : (nameEn.isNotEmpty ? nameEn : name),
    };
    return cleanSeedDisplayName(raw);
  }

  String localizedSummary(AppLang lang) {
    String? pick(String? v) {
      final t = v?.trim();
      return (t != null && t.isNotEmpty) ? t : null;
    }

    switch (lang) {
      case AppLang.en:
      case AppLang.kmr:
        return pick(summaryEn) ??
            pick(summary) ??
            pick(summaryCkb) ??
            pick(summaryAr) ??
            '';
      case AppLang.ar:
        return pick(summaryAr) ??
            pick(summary) ??
            pick(summaryCkb) ??
            pick(summaryEn) ??
            '';
      case AppLang.ckb:
      case AppLang.bad:
      case AppLang.hac:
        return pick(summaryCkb) ??
            pick(summary) ??
            pick(summaryEn) ??
            pick(summaryAr) ??
            '';
    }
  }

  String localizedCategory(AppLang lang, {List<CategoryModel>? categories}) {
    final raw = category.trim();
    if (raw.isEmpty) return raw;

    if (categories != null && categories.isNotEmpty) {
      final needle = raw.toLowerCase();
      for (final c in categories) {
        final names = [
          c.name,
          c.nameEn,
          c.nameCkb,
          if (c.nameAr != null) c.nameAr!,
        ];
        if (names.any((n) => n.trim().toLowerCase() == needle)) {
          return c.localizedName(lang);
        }
      }
    }

    final key = raw.toLowerCase();
    final map = _categoryI18n[key];
    final translated = map == null
        ? category
        : switch (lang) {
            AppLang.en || AppLang.kmr => map['en'] ?? category,
            AppLang.ckb || AppLang.bad || AppLang.hac => map['ckb'] ?? category,
            AppLang.ar => map['ar'] ?? category,
          };
    return _localizeGenericCategory(translated, lang);
  }
}

extension CategoryL10n on CategoryModel {
  String localizedName(AppLang lang) {
    final raw = switch (lang) {
      AppLang.en || AppLang.kmr => nameEn.isNotEmpty ? nameEn : name,
      AppLang.ar => (nameAr != null && nameAr!.trim().isNotEmpty)
          ? nameAr!
          : (nameEn.isNotEmpty ? nameEn : name),
      AppLang.ckb || AppLang.bad || AppLang.hac =>
        nameCkb.isNotEmpty ? nameCkb : name,
    };
    return _localizeGenericCategory(raw, lang);
  }
}

String _localizeGenericCategory(String raw, AppLang lang) {
  final k = raw.trim().toLowerCase();
  if (k == 'general' || k == 'عام' || k == 'گشتی') {
    return switch (lang) {
      AppLang.ckb || AppLang.bad || AppLang.hac => 'گشتی',
      AppLang.ar => 'عام',
      AppLang.en || AppLang.kmr => 'General',
    };
  }
  return raw;
}

extension CollectionL10n on CollectionCard {
  String localizedTitle(AppLang lang) {
    switch (lang) {
      case AppLang.ckb:
      case AppLang.bad:
      case AppLang.hac:
        return titleCkb.isNotEmpty ? titleCkb : title;
      case AppLang.ar:
        if (titleAr != null && titleAr!.trim().isNotEmpty) return titleAr!;
        return title.isNotEmpty ? title : titleCkb;
      case AppLang.en:
      case AppLang.kmr:
        return title.isNotEmpty ? title : titleCkb;
    }
  }
}

extension SupplierCardL10n on SupplierCard {
  String localizedName(AppLang lang) {
    switch (lang) {
      case AppLang.en:
      case AppLang.kmr:
        return nameEn.isNotEmpty ? nameEn : name;
      case AppLang.ar:
        return nameAr.isNotEmpty
            ? nameAr
            : (nameEn.isNotEmpty ? nameEn : name);
      case AppLang.ckb:
      case AppLang.bad:
      case AppLang.hac:
        return nameCkb.isNotEmpty ? nameCkb : name;
    }
  }
}

extension StoreL10n on StoreBranch {
  String localizedName(AppLang lang) {
    switch (lang) {
      case AppLang.ckb:
      case AppLang.bad:
      case AppLang.hac:
        return nameCkb.isNotEmpty ? nameCkb : name;
      case AppLang.ar:
        return name.isNotEmpty ? name : nameCkb;
      case AppLang.en:
      case AppLang.kmr:
        return name.isNotEmpty ? name : nameCkb;
    }
  }
}
