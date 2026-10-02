// File: lib/models/category.dart
class CategoryModel {
  const CategoryModel({
    required this.id,
    required this.name,
    required this.nameEn,
    required this.nameCkb,
    this.nameAr,
    this.parentId,
    this.slug = '',
    this.level = 1,
    this.isLeaf = true,
    this.children = const [],
  });

  final String id;
  final String name;
  final String nameEn;
  final String nameCkb;
  final String? nameAr;
  final String? parentId;
  final String slug;
  final int level;
  final bool isLeaf;
  final List<CategoryModel> children;

  factory CategoryModel.fromJson(Map<String, dynamic> json) {
    final rawChildren = json['children'];
    final kids = <CategoryModel>[];
    if (rawChildren is List) {
      for (final item in rawChildren) {
        if (item is! Map) continue;
        kids.add(CategoryModel.fromJson(Map<String, dynamic>.from(item)));
      }
    }
    final leafFlag = json['isLeaf'];
    return CategoryModel(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ??
          json['nameCkb']?.toString() ??
          json['nameEn']?.toString() ??
          '',
      nameEn: json['nameEn']?.toString() ?? '',
      nameCkb: json['nameCkb']?.toString() ?? '',
      nameAr: json['nameAr']?.toString(),
      parentId: json['parentId']?.toString(),
      slug: json['slug']?.toString() ?? '',
      level: () {
        final n = json['level'];
        if (n is num) return n.toInt();
        return int.tryParse('${n ?? 1}') ?? 1;
      }(),
      isLeaf: leafFlag == null ? kids.isEmpty : leafFlag == true,
      children: kids,
    );
  }

  /// Platform catch-all SPU bucket — hide from buyer rails.
  bool get isCatchAll {
    final slug = this.slug.trim().toLowerCase();
    final en = nameEn.trim().toLowerCase();
    return slug == 'general' || en == 'general';
  }
}

List<CategoryModel> flattenLeafCategories(List<CategoryModel> roots) {
  final out = <CategoryModel>[];
  final seenIds = <String>{};
  final seenNames = <String>{};
  void walk(CategoryModel c) {
    if (c.children.isNotEmpty) {
      for (final k in c.children) {
        walk(k);
      }
      return;
    }
    if (c.isCatchAll) return;
    final id = c.id.trim();
    if (id.isNotEmpty && !seenIds.add(id)) return;
    final key = (c.nameEn.isNotEmpty ? c.nameEn : c.name)
        .trim()
        .toLowerCase();
    if (key.isNotEmpty && !seenNames.add(key)) return;
    out.add(c);
  }

  for (final r in roots) {
    walk(r);
  }
  return out;
}

/// Dynamic attribute definition on a leaf category (buyer facets).
class CategoryAttributeDef {
  const CategoryAttributeDef({
    required this.id,
    required this.categoryId,
    required this.attributeName,
    required this.attributeType,
    this.isRequired = false,
    this.options = const [],
  });

  final String id;
  final String categoryId;
  final String attributeName;
  final String attributeType;
  final bool isRequired;
  final List<String> options;

  factory CategoryAttributeDef.fromJson(Map<String, dynamic> json) {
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
    return CategoryAttributeDef(
      id: '${json['id'] ?? ''}',
      categoryId: '${json['categoryId'] ?? ''}',
      attributeName: '${json['attributeName'] ?? json['name'] ?? ''}',
      attributeType:
          '${json['attributeType'] ?? json['type'] ?? 'text'}'.toLowerCase(),
      isRequired: json['isRequired'] == true,
      options: opts,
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

  String get displayValue {
    final v = value;
    if (v == null) return '';
    if (v is List) return v.map((e) => '$e').join(', ');
    return '$v';
  }

  factory ProductAttributeValue.fromJson(Map<String, dynamic> json) {
    return ProductAttributeValue(
      attributeId: '${json['attributeId'] ?? json['attribute_id'] ?? ''}',
      attributeName: '${json['attributeName'] ?? ''}',
      attributeType: '${json['attributeType'] ?? ''}',
      value: json['value'],
    );
  }
}
