import 'package:flutter/material.dart';
import '../models/category.dart';
import '../helpers/app_localizations.dart';

class CategoryIconPicker extends StatefulWidget {
  final Function(IconData, Color) onIconSelected;
  final IconData? initialIcon;
  final Color? initialColor;

  const CategoryIconPicker({
    super.key,
    required this.onIconSelected,
    this.initialIcon,
    this.initialColor,
  });

  @override
  State<CategoryIconPicker> createState() => _CategoryIconPickerState();
}

class _CategoryIconPickerState extends State<CategoryIconPicker> {
  String _searchQuery = '';
  String _selectedCategory = '';
  IconData? _selectedIcon;
  Color _selectedColor = Colors.blue;

  @override
  void initState() {
    super.initState();
    _selectedIcon = widget.initialIcon;
    _selectedColor = widget.initialColor ?? Colors.blue;
    // Do not use context here! _selectedCategory will be set in didChangeDependencies
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Only set _selectedCategory if it is still empty (first build)
    if (_selectedCategory.isEmpty) {
      final cats = _categories;
      _selectedCategory = cats.isNotEmpty ? cats[0] : '';
    }
  }

  List<String> get _categories {
    final loc = Localizations.of(context, AppLocalizations) ?? AppLocalizations.of(context);
    final cats = [
      loc?.translate('all') ?? 'All',
      loc?.translate('books_education') ?? 'Items & Market Goods',
      loc?.translate('food_beverages') ?? 'Food & Beverages',
      loc?.translate('electronics') ?? 'Electronics',
      loc?.translate('clothing_fashion') ?? 'Clothing & Fashion',
      loc?.translate('health_beauty') ?? 'Health & Beauty',
      loc?.translate('home_garden') ?? 'Home & Garden',
      loc?.translate('sports_outdoors') ?? 'Sports & Outdoors',
      loc?.translate('business_office') ?? 'Business & Office',
      loc?.translate('arts_crafts') ?? 'Arts & Crafts',
      loc?.translate('travel_tourism') ?? 'Travel & Tourism',
      loc?.translate('entertainment') ?? 'Entertainment',
      loc?.translate('services') ?? 'Services',
      loc?.translate('miscellaneous') ?? 'Miscellaneous',
    ];
    // Remove duplicates, keep first occurrence
    return cats.toSet().toList().cast<String>();
  }

  List<MapEntry<String, IconData>> get _filteredIcons {
    var icons = CategoryIcons.businessIcons.entries.toList();

    // Filter by category (use untranslated keys for logic)
    final loc = Localizations.of(context, AppLocalizations) ?? AppLocalizations.of(context);
    final categoryKeyMap = {
      loc?.translate('all') ?? 'All': 'all',
      loc?.translate('books_education') ?? 'Books & Education': 'books_education',
      loc?.translate('food_beverages') ?? 'Food & Beverages': 'food_beverages',
      loc?.translate('electronics') ?? 'Electronics': 'electronics',
      loc?.translate('clothing_fashion') ?? 'Clothing & Fashion': 'clothing_fashion',
      loc?.translate('health_beauty') ?? 'Health & Beauty': 'health_beauty',
      loc?.translate('home_garden') ?? 'Home & Garden': 'home_garden',
      loc?.translate('sports_outdoors') ?? 'Sports & Outdoors': 'sports_outdoors',
      loc?.translate('business_office') ?? 'Business & Office': 'business_office',
      loc?.translate('arts_crafts') ?? 'Arts & Crafts': 'arts_crafts',
      loc?.translate('travel_tourism') ?? 'Travel & Tourism': 'travel_tourism',
      loc?.translate('entertainment') ?? 'Entertainment': 'entertainment',
      loc?.translate('services') ?? 'Services': 'services',
      loc?.translate('miscellaneous') ?? 'Miscellaneous': 'miscellaneous',
    };
    final selectedKey = categoryKeyMap[_selectedCategory] ?? 'all';
    if (selectedKey != 'all') {
      icons = icons.where((entry) {
        final name = entry.key.toLowerCase();
        switch (selectedKey) {
          case 'books_education':
            return name.contains('item') || name.contains('market') ||
                   name.contains('merch') || name.contains('general') ||
                   name.contains('stationery') || name.contains('office');
          case 'food_beverages':
            return name.contains('food') || name.contains('drink') || 
                   name.contains('coffee') || name.contains('restaurant') ||
                   name.contains('bakery') || name.contains('grocery');
          case 'electronics':
            return name.contains('electronic') || name.contains('computer') ||
                   name.contains('mobile') || name.contains('gaming') ||
                   name.contains('audio') || name.contains('video');
          case 'clothing_fashion':
            return name.contains('clothing') || name.contains('fashion') ||
                   name.contains('shoes') || name.contains('bags') ||
                   name.contains('jewelry') || name.contains('watch');
          case 'health_beauty':
            return name.contains('health') || name.contains('beauty') ||
                   name.contains('pharmacy') || name.contains('cosmetics') ||
                   name.contains('fitness') || name.contains('medical');
          case 'home_garden':
            return name.contains('home') || name.contains('garden') ||
                   name.contains('furniture') || name.contains('kitchen') ||
                   name.contains('cleaning') || name.contains('decor');
          case 'sports_outdoors':
            return name.contains('sports') || name.contains('outdoor') ||
                   name.contains('fitness') || name.contains('ball') ||
                   name.contains('water') || name.contains('cycling');
          case 'business_office':
            return name.contains('business') || name.contains('office') ||
                   name.contains('finance') || name.contains('legal') ||
                   name.contains('real estate') || name.contains('consulting');
          case 'arts_crafts':
            return name.contains('arts') || name.contains('crafts') ||
                   name.contains('music') || name.contains('photography') ||
                   name.contains('painting') || name.contains('drawing');
          case 'travel_tourism':
            return name.contains('travel') || name.contains('tourism') ||
                   name.contains('hotel') || name.contains('transportation') ||
                   name.contains('vacation') || name.contains('luggage');
          case 'entertainment':
            return name.contains('entertainment') || name.contains('movies') ||
                   name.contains('games') || name.contains('toys') ||
                   name.contains('parties') || name.contains('events');
          case 'services':
            return name.contains('services') || name.contains('repair') ||
                   name.contains('maintenance') || name.contains('delivery') ||
                   name.contains('communication') || name.contains('internet');
          default:
            return name.contains('general') || name.contains('others') ||
                   name.contains('new') || name.contains('popular') ||
                   name.contains('sale') || name.contains('premium');
        }
      }).toList();
    }

    // Filter by search query
    if (_searchQuery.isNotEmpty) {
      icons = icons.where((entry) =>
          entry.key.toLowerCase().contains(_searchQuery.toLowerCase())).toList();
    }

    return icons;
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: Container(
        width: MediaQuery.of(context).size.width * 0.9,
        height: MediaQuery.of(context).size.height * 0.8,
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // Header
            Row(
              children: [
                Text(
                  AppLocalizations.of(context)?.translate('select_category_icon_color') ?? 'Select Category Icon & Color',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Search and Category Filter
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: AppLocalizations.of(context)?.translate('search_icons') ?? 'Search icons...',
                      prefixIcon: const Icon(Icons.search),
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (value) {
                      setState(() {
                        _searchQuery = value;
                      });
                    },
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _selectedCategory,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                    ),
                    items: _categories.map((category) => DropdownMenuItem(
                      value: category,
                      child: Text(category, overflow: TextOverflow.ellipsis),
                    )).toList(),
                    onChanged: (value) {
                      setState(() {
                        _selectedCategory = value!;
                      });
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Color Picker
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey.shade300),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(AppLocalizations.of(context)?.translate('select_color') ?? 'Select Color', style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: CategoryIcons.categoryColors.entries.map((entry) {
                      final isSelected = _selectedColor.toARGB32() == entry.value.toARGB32();
                      return GestureDetector(
                        onTap: () {
                          setState(() {
                            _selectedColor = entry.value;
                          });
                        },
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: entry.value,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isSelected ? Colors.black : Colors.grey.shade300,
                              width: isSelected ? 3 : 1,
                            ),
                          ),
                          child: isSelected
                              ? const Icon(Icons.check, color: Colors.white, size: 20)
                              : null,
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Icons Grid
            Expanded(
              child: GridView.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 6,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                ),
                itemCount: _filteredIcons.length,
                itemBuilder: (context, index) {
                  final iconEntry = _filteredIcons[index];
                  final isSelected = _selectedIcon?.codePoint == iconEntry.value.codePoint;
                  
                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        _selectedIcon = iconEntry.value;
                      });
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        color: isSelected ? _selectedColor.withValues(alpha: 0.2) : Colors.grey.shade100,
                        border: Border.all(
                          color: isSelected ? _selectedColor : Colors.grey.shade300,
                          width: isSelected ? 2 : 1,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            iconEntry.value,
                            size: 32,
                            color: isSelected ? _selectedColor : Colors.grey.shade700,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            iconEntry.key,
                            style: TextStyle(
                              fontSize: 10,
                              color: isSelected ? _selectedColor : Colors.grey.shade600,
                            ),
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),

            // Action Buttons
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(AppLocalizations.of(context)?.cancel ?? 'Cancel'),
                ),
                const SizedBox(width: 16),
                ElevatedButton(
                  onPressed: _selectedIcon != null
                      ? () {
                          widget.onIconSelected(_selectedIcon!, _selectedColor);
                          Navigator.of(context).pop();
                        }
                      : null,
                  child: Text(AppLocalizations.of(context)?.translate('select') ?? 'Select'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
