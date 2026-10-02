// File: lib/widgets/home/category_tile_palette.dart
import 'package:flutter/material.dart';
import 'package:lanicenter/core/theme/app_theme.dart';

/// Shared Ocean-tinted tile colors for home category rail + categories grid.
abstract final class LaniCategoryTilePalette {
  static const colors = <Color>[
    LaniOcean.primary,
    LaniOcean.primaryDeep,
    LaniOcean.sky,
    LaniOcean.primaryPressed,
    LaniOcean.railActive,
    LaniOcean.info,
  ];

  /// Icon for a category tile — slug/keyword match first; never rotate shirt/armchair/paw.
  static IconData iconFor({
    required int index,
    String? name,
    String? nameEn,
    String? slug,
    String? id,
  }) {
    final slugKey = (slug ?? '').trim().toLowerCase();
    final idKey = (id ?? '').trim().toLowerCase();
    final nameKeys = <String>[
      nameEn ?? '',
      name ?? '',
    ].map((s) => s.trim().toLowerCase()).where((s) => s.isNotEmpty);

    // Exact / prefix slug wins (platform taxonomy).
    final slugHit = _iconForSlug(slugKey) ?? _iconForSlug(idKey);
    if (slugHit != null) return slugHit;

    for (final key in <String>[slugKey, idKey, ...nameKeys]) {
      if (key.isEmpty) continue;
      final hit = _iconForKeyword(key);
      if (hit != null) return hit;
    }

    // Stable neutral fallback — do not cycle decorative icons by index.
    return FLucideIcons.layoutGrid;
  }

  static IconData? _iconForSlug(String slug) {
    if (slug.isEmpty) return null;
    switch (slug) {
      case 'general':
      case 'all':
        return FLucideIcons.layoutGrid;
      case 'tablets':
        return FLucideIcons.tablet;
      case 'phones-tablets':
      case 'smartphones':
      case 'phone-accessories':
        return FLucideIcons.smartphone;
      case 'computers':
      case 'laptops':
      case 'desktops':
      case 'computer-parts':
        return FLucideIcons.laptop;
      case 'tv-audio':
      case 'televisions':
        return FLucideIcons.tv;
      case 'speakers-headphones':
        return FLucideIcons.headphones;
      case 'wearables':
      case 'smartwatches':
        return FLucideIcons.watch;
      case 'fashion':
        return FLucideIcons.shirt;
      case 'men-clothing':
        return FLucideIcons.user;
      case 'women-clothing':
        return FLucideIcons.sparkles;
      case 'kids-clothing':
        return FLucideIcons.baby;
      case 'men-shoes':
      case 'women-shoes':
      case 'kids-shoes':
      case 'shoes':
        return FLucideIcons.footprints;
      case 'bags':
      case 'handbags':
      case 'backpacks':
        return FLucideIcons.shoppingBag;
      case 'home-garden':
      case 'home':
        return FLucideIcons.house;
      case 'furniture':
      case 'bedroom-furniture':
        return FLucideIcons.sofa;
      case 'pets':
      case 'pet-supplies':
        return FLucideIcons.pawPrint;
      case 'beauty':
      case 'personal-care':
        return FLucideIcons.flower2;
      case 'sports':
      case 'fitness':
        return FLucideIcons.trophy;
      case 'grocery':
      case 'food':
      case 'kitchen':
        return FLucideIcons.chefHat;
      case 'auto':
      case 'tools':
      case 'automotive':
        return FLucideIcons.wrench;
      case 'electronics':
        return FLucideIcons.cpu;
      case 'games':
      case 'gaming':
      case 'consoles':
        return FLucideIcons.gamepad2;
      case 'keyboards':
      case 'mice':
      case 'mouse-keyboard':
        return FLucideIcons.keyboard;
    }

    // Prefix / contains on slug fragments (phones-tablets, tv-audio, …).
    if (slug.contains('phone') ||
        slug.contains('mobile') ||
        slug.contains('tablet') ||
        slug.contains('مۆبایل')) {
      return FLucideIcons.smartphone;
    }
    if (slug.contains('laptop') ||
        slug.contains('computer') ||
        slug.contains('desktop') ||
        slug.contains('کۆمپیوتەر')) {
      return FLucideIcons.monitor;
    }
    if (slug.contains('tv') ||
        slug.contains('audio') ||
        slug.contains('speaker') ||
        slug.contains('headphone') ||
        slug.contains('تیڤی') ||
        slug.contains('تەلەفزیۆن')) {
      return FLucideIcons.tv;
    }
    if (slug.contains('shoe') || slug.contains('footwear')) {
      return FLucideIcons.footprints;
    }
    if (slug.contains('bag') || slug.contains('handbag')) {
      return FLucideIcons.shoppingBag;
    }
    return null;
  }

  static IconData? _iconForKeyword(String key) {
    if (key == 'general' || key.contains('general') || key.contains('هەموو')) {
      return FLucideIcons.layoutGrid;
    }
    // Phones / tablets — check tablet before generic phone/electronics.
    if (key.contains('tablet') ||
        key.contains('تابلێت') ||
        key.contains('تابلت') ||
        key.contains('ipad')) {
      return FLucideIcons.tablet;
    }
    if (key.contains('phone') ||
        key.contains('mobile') ||
        key.contains('مۆبایل') ||
        key.contains('ئایفۆن')) {
      return FLucideIcons.smartphone;
    }
    if (key.contains('electronics') ||
        key.contains('electronic') ||
        key.contains('ئەلیکترۆن') ||
        key.contains('ئەلەکترۆن')) {
      return FLucideIcons.cpu;
    }
    if (key.contains('headphone') ||
        key.contains('headset') ||
        key.contains('هێدفۆن') ||
        key.contains('هێدسێت')) {
      return FLucideIcons.headphones;
    }
    if (key.contains('console') ||
        key.contains('game') ||
        key.contains('کۆنسووڵ') ||
        key.contains('یاری')) {
      return FLucideIcons.gamepad2;
    }
    if (key.contains('keyboard') || key.contains('کیبۆرد')) {
      return FLucideIcons.keyboard;
    }
    if (key.contains('mouse') || key.contains('ماوس')) {
      return FLucideIcons.mouse;
    }
    if (key.contains('laptop') ||
        key.contains('computer') ||
        key.contains('desktop') ||
        key.contains('pc') ||
        key.contains('کۆمپیوتەر') ||
        key.contains('لابتۆپ')) {
      return FLucideIcons.laptop;
    }
    if (key.contains('tv') ||
        key.contains('television') ||
        key.contains('audio') ||
        key.contains('sound') ||
        key.contains('speaker') ||
        key.contains('تیڤی') ||
        key.contains('دەنگ')) {
      return FLucideIcons.tv;
    }
    if (key.contains('watch') || key.contains('wearable') || key.contains('کاتژمێر')) {
      return FLucideIcons.watch;
    }
    if (key.contains('shoe') || key.contains('footwear') || key.contains('پێڵاو')) {
      return FLucideIcons.footprints;
    }
    if (key.contains('bag') || key.contains('handbag') || key.contains('جنە')) {
      return FLucideIcons.shoppingBag;
    }
    if (key.contains('women') ||
        key.contains('woman') ||
        key.contains('ئافرەت') ||
        key.contains('ژن')) {
      return FLucideIcons.sparkles;
    }
    if (key.contains('men') ||
        key.contains('man') ||
        key.contains('پیاو')) {
      return FLucideIcons.user;
    }
    if (key.contains('fashion') ||
        key.contains('clothing') ||
        key.contains('فاشن') ||
        key.contains('جل')) {
      return FLucideIcons.shirt;
    }
    if (key.contains('home') || key.contains('garden') || key.contains('ماڵ')) {
      return FLucideIcons.house;
    }
    // Electronics parent (not fashion).
    if (key.contains('electron') || key.contains('device') || key.contains('ئەلیکتر')) {
      return FLucideIcons.smartphone;
    }
    // Fashion clothing — avoid bare "wear" (matches wearables incorrectly).
    if (key.contains('fashion') ||
        key.contains('cloth') ||
        key.contains('apparel') ||
        key.contains('جل') ||
        key.contains('فاشن')) {
      return FLucideIcons.shirt;
    }
    if (key.contains('furniture') || key.contains('sofa') || key.contains('armchair')) {
      return FLucideIcons.sofa;
    }
    if (key.contains('pet') || key.contains('animal') || key.contains('ئاژەڵ')) {
      return FLucideIcons.pawPrint;
    }
    if (key.contains('beauty') ||
        key.contains('spa') ||
        key.contains('personal-care') ||
        key.contains('جوانکاری')) {
      return FLucideIcons.flower2;
    }
    if (key.contains('sport') || key.contains('fitness') || key.contains('وەرزش')) {
      return FLucideIcons.trophy;
    }
    if (key.contains('kitchen') ||
        key.contains('food') ||
        key.contains('grocery') ||
        key.contains('چێشتخانە')) {
      return FLucideIcons.chefHat;
    }
    if (key.contains('auto') ||
        key.contains('tool') ||
        key.contains('car') ||
        key.contains('ئۆتۆ')) {
      return FLucideIcons.wrench;
    }
    return null;
  }
}
