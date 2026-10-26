// Client defense for test-lane fixtures.
//
// Server `dataLane` on storefront queries is authoritative. These checks only
// strip the known guest-visible fixtures when a PUBLIC buyer or guest still
// receives a stale payload (brand `LaniTest`, category name/slug `Test`).

import 'package:lanicenter/models/category.dart';
import 'package:lanicenter/models/discovery.dart';
import 'package:lanicenter/models/product.dart';

bool isTestFixtureBrand(String? brand) =>
    (brand ?? '').trim().toLowerCase() == 'lanitest';

bool isTestFixtureCategory({
  String? name,
  String? nameEn,
  String? slug,
}) {
  bool exact(String? value) => (value ?? '').trim().toLowerCase() == 'test';
  return exact(name) || exact(nameEn) || exact(slug);
}

List<Product> omitTestProducts(List<Product> items) =>
    items.where((p) => !isTestFixtureBrand(p.brand)).toList(growable: false);

List<CategoryModel> omitTestCategories(List<CategoryModel> cats) {
  final out = <CategoryModel>[];
  for (final c in cats) {
    if (isTestFixtureCategory(name: c.name, nameEn: c.nameEn, slug: c.slug)) {
      continue;
    }
    final kids = omitTestCategories(c.children);
    if (kids.length == c.children.length) {
      out.add(c);
    } else {
      out.add(
        CategoryModel(
          id: c.id,
          name: c.name,
          nameEn: c.nameEn,
          nameCkb: c.nameCkb,
          nameAr: c.nameAr,
          parentId: c.parentId,
          slug: c.slug,
          level: c.level,
          isLeaf: c.isLeaf,
          children: kids,
        ),
      );
    }
  }
  return out;
}

DiscoveryData omitTestDiscovery(DiscoveryData data) {
  final collections = data.collections.where((c) {
    final category = c.filter['category']?.toString();
    return !isTestFixtureCategory(
      name: c.title,
      nameEn: category ?? c.title,
      slug: category,
    );
  }).toList(growable: false);
  return DiscoveryData(
    brand: data.brand,
    materials: data.materials,
    suppliers: data.suppliers,
    vip: omitTestProducts(data.vip),
    collections: collections,
    stores: data.stores,
    priceHints: data.priceHints,
    featured: omitTestProducts(data.featured),
  );
}

ProductPage omitTestProductPage(ProductPage page) {
  final items = omitTestProducts(page.items);
  if (items.length == page.items.length) return page;
  final removed = page.items.length - items.length;
  final total = page.total - removed;
  return ProductPage(
    items: items,
    total: total < items.length ? items.length : total,
    page: page.page,
    pageSize: page.pageSize,
    totalPages: page.totalPages,
  );
}
