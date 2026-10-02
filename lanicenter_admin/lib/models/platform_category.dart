class PlatformCategory {
  const PlatformCategory({
    required this.id,
    required this.name,
    required this.nameEn,
    required this.nameCkb,
    this.nameAr = '',
    this.slug = '',
    this.level = 1,
    this.isLeaf = true,
    this.parentId,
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

  String label(String langCode) {
    switch (langCode) {
      case 'ar':
        return nameAr.isNotEmpty
            ? nameAr
            : (nameEn.isNotEmpty ? nameEn : name);
      case 'ckb':
      case 'bad':
      case 'badini':
      case 'bahdini':
        return nameCkb.isNotEmpty
            ? nameCkb
            : (nameEn.isNotEmpty ? nameEn : name);
      default:
        return nameEn.isNotEmpty
            ? nameEn
            : (nameCkb.isNotEmpty ? nameCkb : name);
    }
  }

  factory PlatformCategory.fromJson(Map<String, dynamic> json) {
    return PlatformCategory(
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
      isLeaf: json['isLeaf'] != false,
      parentId: json['parentId']?.toString(),
    );
  }
}

class PlatformCategoryAttribute {
  const PlatformCategoryAttribute({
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
  final String attributeType;
  final bool isRequired;
  final List<String> options;
  final int sortOrder;

  factory PlatformCategoryAttribute.fromJson(Map<String, dynamic> json) {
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
    return PlatformCategoryAttribute(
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
