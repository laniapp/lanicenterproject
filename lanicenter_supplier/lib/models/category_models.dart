import 'package:lanicenter_supplier/core/i18n/localized_name.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';

/// Category node — flat list or nested tree (`children`).
class CategoryModel {
  const CategoryModel({
    required this.id,
    required this.name,
    required this.nameEn,
    required this.nameCkb,
    this.nameAr = '',
    this.slug = '',
    this.level = 1,
    this.isLeaf = true,
    this.parentId,
    this.children = const [],
  });

  final String id;
  final String name;
  final String nameEn;
  final String nameCkb;
  final String nameAr;
  final String slug;
  final int level;
  final bool isLeaf;
  final String? parentId;
  final List<CategoryModel> children;

  /// Prefer Kurdish when no lang is provided (legacy callers).
  String get displayName => nameFor(AppLang.ckb);

  String nameFor(AppLang lang) => localizedTriple(
        lang: lang,
        nameEn: nameEn,
        nameCkb: nameCkb.isNotEmpty ? nameCkb : name,
        nameAr: nameAr,
        fallback: name,
      );

  /// Back-compat alias used across the supplier app.
  static CategoryModel fromJson(Map<String, dynamic> json) {
    final rawChildren = json['children'];
    final kids = <CategoryModel>[];
    if (rawChildren is List) {
      for (final item in rawChildren) {
        if (item is! Map) continue;
        kids.add(CategoryModel.fromJson(Map<String, dynamic>.from(item)));
      }
    }
    final leafFlag = json['isLeaf'];
    final inferredLeaf = kids.isEmpty && leafFlag != false;
    return CategoryModel(
      id: '${json['id'] ?? ''}',
      name: '${json['name'] ?? json['nameCkb'] ?? json['nameEn'] ?? ''}',
      nameEn: '${json['nameEn'] ?? ''}',
      nameCkb: '${json['nameCkb'] ?? ''}',
      nameAr: '${json['nameAr'] ?? ''}',
      slug: '${json['slug'] ?? ''}',
      level: () {
        final n = json['level'];
        if (n is num) return n.toInt();
        return int.tryParse('${n ?? 1}') ?? 1;
      }(),
      isLeaf: leafFlag == null ? inferredLeaf : leafFlag == true,
      parentId: json['parentId']?.toString(),
      children: kids,
    );
  }

  /// Flatten nested tree into a list (depth-first).
  static List<CategoryModel> flatten(List<CategoryModel> roots) {
    final out = <CategoryModel>[];
    void walk(CategoryModel n) {
      out.add(n);
      for (final c in n.children) {
        walk(c);
      }
    }

    for (final r in roots) {
      walk(r);
    }
    return out;
  }
}

/// Legacy name kept for existing imports.
typedef CategoryItem = CategoryModel;

class CategoryAttribute {
  const CategoryAttribute({
    required this.id,
    required this.categoryId,
    required this.attributeName,
    required this.attributeType,
    this.isRequired = false,
    this.options = const [],
    this.sortOrder = 0,
  });

  final String id;
  final String categoryId;
  final String attributeName;

  /// select | multiselect | number | text
  final String attributeType;
  final bool isRequired;
  final List<String> options;
  final int sortOrder;

  factory CategoryAttribute.fromJson(Map<String, dynamic> json) {
    final opts = <String>[];
    final raw = json['options'];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map) {
          final v = '${item['value'] ?? item['label'] ?? item['name'] ?? ''}'
              .trim();
          if (v.isNotEmpty) opts.add(v);
        } else {
          final v = '$item'.trim();
          if (v.isNotEmpty) opts.add(v);
        }
      }
    }
    return CategoryAttribute(
      id: '${json['id'] ?? ''}',
      categoryId: '${json['categoryId'] ?? ''}',
      attributeName: '${json['attributeName'] ?? json['name'] ?? ''}',
      attributeType:
          '${json['attributeType'] ?? json['type'] ?? 'text'}'.toLowerCase(),
      isRequired: json['isRequired'] == true,
      options: opts,
      sortOrder: () {
        final n = json['sortOrder'];
        if (n is num) return n.toInt();
        return int.tryParse('${n ?? 0}') ?? 0;
      }(),
    );
  }
}

class ProductAttributeValue {
  const ProductAttributeValue({
    required this.attributeId,
    this.attributeName = '',
    this.attributeType = '',
    this.value,
  });

  final String attributeId;
  final String attributeName;
  final String attributeType;
  final dynamic value;

  factory ProductAttributeValue.fromJson(Map<String, dynamic> json) {
    return ProductAttributeValue(
      attributeId: '${json['attributeId'] ?? json['attribute_id'] ?? ''}',
      attributeName: '${json['attributeName'] ?? ''}',
      attributeType: '${json['attributeType'] ?? ''}',
      value: json['value'],
    );
  }

  Map<String, dynamic> toApiJson() => {
        'attribute_id': attributeId,
        'attributeId': attributeId,
        'value': value,
      };
}
