import 'package:flutter/material.dart';

class Category {
  final String id;
  final String name;
  final IconData icon;
  final Color color;
  final String description;
  final int orderIndex;

  Category({
    required this.id,
    required this.name,
    this.icon = Icons.category_outlined,
    this.color = Colors.blue,
    this.description = '',
    this.orderIndex = 0,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'iconCodePoint': icon.codePoint,
      'colorValue': color.toARGB32(),
      'description': description,
      'orderIndex': orderIndex,
    };
  }

  factory Category.fromMap(Map<String, dynamic> map) {
    final rawCode = map['iconCodePoint'];
    final codePoint = rawCode is int
        ? rawCode
        : (rawCode is num ? rawCode.toInt() : null);
    return Category(
      id: map['id'],
      name: map['name'],
      icon: CategoryIcons.iconFromCodePoint(codePoint),
      color: map['colorValue'] != null ? Color(map['colorValue'] as int) : Colors.blue,
      description: map['description'] ?? '',
      orderIndex: (map['orderIndex'] as int?) ?? 0,
    );
  }

  Category copyWith({
    String? name,
    IconData? icon,
    Color? color,
    String? description,
    int? orderIndex,
  }) {
    return Category(
      id: id,
      name: name ?? this.name,
      icon: icon ?? this.icon,
      color: color ?? this.color,
      description: description ?? this.description,
      orderIndex: orderIndex ?? this.orderIndex,
    );
  }
}

/// Advanced category icon collection for Lani POS system
class CategoryIcons {
  static const Map<String, IconData> businessIcons = {
    // Market & item categories
    'General Items': Icons.inventory_2_outlined,
    'Items': Icons.inventory_2_outlined,
    'Merchandise': Icons.storefront,
    'Stationery': Icons.edit,
    'Office Supplies': Icons.print_rounded,
    'Education': Icons.school,
    'Academic': Icons.auto_stories,
    'Writing': Icons.create,
    
    // Food & Beverages
    'Food': Icons.restaurant,
    'Beverages': Icons.local_drink,
    'Coffee': Icons.local_cafe,
    'Bakery': Icons.cake,
    'Fast Food': Icons.fastfood,
    'Grocery': Icons.local_grocery_store,
    'Dairy': Icons.breakfast_dining,
    'Fruits': Icons.apple,
    'Vegetables': Icons.eco,
    'Meat': Icons.lunch_dining,
    'Snacks': Icons.cookie,
    
    // Electronics & Technology
    'Electronics': Icons.electrical_services,
    'Computers': Icons.computer,
    'Mobile': Icons.smartphone,
    'Gaming': Icons.videogame_asset,
    'Audio': Icons.headphones,
    'Video': Icons.video_camera_back,
    'Accessories': Icons.cable,
    'Software': Icons.apps,
    'Hardware': Icons.memory,
    'Tablets': Icons.tablet,
    'Cameras': Icons.camera_alt,
    
    // Clothing & Fashion
    'Clothing': Icons.checkroom,
    'Men Fashion': Icons.man,
    'Women Fashion': Icons.woman,
    'Kids Fashion': Icons.child_care,
    'Shoes': Icons.person_pin,
    'Bags': Icons.work,
    'Accessories Fashion': Icons.watch,
    'Jewelry': Icons.diamond,
    'Watches': Icons.access_time,
    'Sunglasses': Icons.remove_red_eye,
    
    // Health & Beauty
    'Health': Icons.health_and_safety,
    'Beauty': Icons.face_retouching_natural,
    'Pharmacy': Icons.local_pharmacy,
    'Cosmetics': Icons.palette,
    'Skincare': Icons.spa,
    'Fitness': Icons.fitness_center,
    'Medical': Icons.medical_services,
    'Dental': Icons.emoji_emotions,
    'Vision': Icons.visibility,
    
    // Home & Garden
    'Home': Icons.home,
    'Furniture': Icons.chair,
    'Kitchen': Icons.kitchen,
    'Garden': Icons.yard,
    'Tools': Icons.build,
    'Cleaning': Icons.cleaning_services,
    'Decor': Icons.palette,
    'Lighting': Icons.lightbulb,
    'Security': Icons.security,
    'Appliances': Icons.kitchen,
    
    // Sports & Outdoors
    'Sports': Icons.sports,
    'Outdoor': Icons.terrain,
    'Fitness Equipment': Icons.fitness_center,
    'Ball Sports': Icons.sports_soccer,
    'Water Sports': Icons.pool,
    'Winter Sports': Icons.downhill_skiing,
    'Cycling': Icons.directions_bike,
    'Running': Icons.directions_run,
    'Camping': Icons.cabin,
    'Hunting': Icons.nature,
    
    // Automotive
    'Automotive': Icons.directions_car,
    'Car Parts': Icons.build_circle,
    'Motorcycles': Icons.motorcycle,
    'Tires': Icons.trip_origin,
    'Car Care': Icons.local_car_wash,
    'Auto Tools': Icons.construction,
    'Fuel': Icons.local_gas_station,
    
    // Arts & Crafts
    'Arts': Icons.palette,
    'Crafts': Icons.handyman,
    'Music': Icons.music_note,
    'Photography': Icons.camera,
    'Painting': Icons.brush,
    'Drawing': Icons.gesture,
    'Sculpture': Icons.architecture,
    'DIY': Icons.build_circle,
    
    // Business & Office
    'Office': Icons.business,
    'Business': Icons.work,
    'Finance': Icons.account_balance,
    'Legal': Icons.gavel,
    'Real Estate': Icons.apartment,
    'Insurance': Icons.security,
    'Consulting': Icons.psychology,
    'Marketing': Icons.campaign,
    
    // Travel & Tourism
    'Travel': Icons.flight,
    'Hotels': Icons.hotel,
    'Tourism': Icons.map,
    'Transportation': Icons.directions_transit,
    'Luggage': Icons.luggage,
    'Vacation': Icons.beach_access,
    
    // Entertainment
    'Entertainment': Icons.theater_comedy,
    'Movies': Icons.movie,
    'Games': Icons.sports_esports,
    'Toys': Icons.toys,
    'Parties': Icons.celebration,
    'Events': Icons.event,
    
    // Services
    'Services': Icons.room_service,
    'Repair': Icons.build,
    'Maintenance': Icons.handyman,
    'Delivery': Icons.local_shipping,
    'Communication': Icons.phone,
    'Internet': Icons.wifi,
    
    // Miscellaneous
    'General': Icons.category,
    'Others': Icons.more_horiz,
    'New': Icons.new_releases,
    'Popular': Icons.trending_up,
    'Sale': Icons.local_offer,
    'Premium': Icons.star,
    'Limited': Icons.access_time_filled,
    'Seasonal': Icons.ac_unit,
  // Islamic
  'Tasbih': Icons.brightness_low, // Placeholder for prayer beads
  'Zamzam Water': Icons.local_drink, // Placeholder for Zamzam water

  // Kurdish names used in preset categories
  'ئەحرام': Icons.checkroom,
  'کەمەربەند': Icons.straighten,
  'ئاوی زەمزەم': Icons.local_drink,
  'خورمای عەجوە': Icons.lunch_dining,
  'تەسبیح': Icons.brightness_low,
  'جلی نوێژ': Icons.checkroom,
  'دیاری منداڵان': Icons.toys,
  'قورئان': Icons.menu_book,
  'سەرپۆش': Icons.checkroom,
  'بۆن': Icons.spa,
  'کراسی پیاوان': Icons.man,
  'دشداشە': Icons.checkroom,
  'کوپ و سینی': Icons.kitchen,
  'گەڵۆبژێن': Icons.back_hand,
  'سیواک': Icons.clean_hands,
  };

  static const Map<String, Color> categoryColors = {
    // Warm colors
    'Red': Colors.red,
    'Orange': Colors.orange,
    'Yellow': Colors.yellow,
    'Pink': Colors.pink,
    'Deep Orange': Colors.deepOrange,
    'Amber': Colors.amber,
    
    // Cool colors
    'Blue': Colors.blue,
    'Green': Colors.green,
    'Teal': Colors.teal,
    'Cyan': Colors.cyan,
    'Light Blue': Colors.lightBlue,
    'Light Green': Colors.lightGreen,
    
    // Neutral colors
    'Purple': Colors.purple,
    'Indigo': Colors.indigo,
    'Brown': Colors.brown,
    'Grey': Colors.grey,
    'Blue Grey': Colors.blueGrey,
    
    // Professional colors
    'Deep Purple': Colors.deepPurple,
    'Lime': Colors.lime,
    'Black': Colors.black87,
  };

  static List<String> get iconNames => businessIcons.keys.toList()..sort();
  static List<String> get colorNames => categoryColors.keys.toList();
  
  static IconData getIcon(String name) => businessIcons[name] ?? Icons.category_outlined;
  static Color getColor(String name) => categoryColors[name] ?? Colors.blue;

  /// Resolve a stored code point to a *const* [IconData] so release icon
  /// tree-shaking succeeds (never construct runtime `IconData(...)`).
  static IconData iconFromCodePoint(int? codePoint) {
    if (codePoint == null) return Icons.category_outlined;
    for (final icon in businessIcons.values) {
      if (icon.codePoint == codePoint) return icon;
    }
    // Common defaults used across the app
    const fallbacks = <IconData>[
      Icons.category_outlined,
      Icons.category,
      Icons.inventory_2_outlined,
    ];
    for (final icon in fallbacks) {
      if (icon.codePoint == codePoint) return icon;
    }
    return Icons.category_outlined;
  }
  
  static List<MapEntry<String, IconData>> getIconsForCategory(String categoryType) {
    final icons = <MapEntry<String, IconData>>[];
    
    switch (categoryType.toLowerCase()) {
      case 'items':
      case 'market':
      case 'general':
        icons.addAll(businessIcons.entries.where((e) => 
          e.key.toLowerCase().contains('item') || 
          e.key.toLowerCase().contains('market') || 
          e.key.toLowerCase().contains('merch') ||
          e.key.toLowerCase().contains('general')));
        break;
      case 'food':
        icons.addAll(businessIcons.entries.where((e) => 
          e.key.toLowerCase().contains('food') || 
          e.key.toLowerCase().contains('drink') ||
          e.key.toLowerCase().contains('coffee') ||
          e.key.toLowerCase().contains('restaurant')));
        break;
      case 'electronics':
        icons.addAll(businessIcons.entries.where((e) => 
          e.key.toLowerCase().contains('electronic') || 
          e.key.toLowerCase().contains('computer') ||
          e.key.toLowerCase().contains('mobile') ||
          e.key.toLowerCase().contains('gaming')));
        break;
      default:
        icons.addAll(businessIcons.entries);
    }
    
    return icons.isEmpty ? businessIcons.entries.toList() : icons;
  }
}