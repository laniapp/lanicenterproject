import 'package:flutter/material.dart';
import 'package:lani_design/lani_design.dart';
import 'package:provider/provider.dart';
import 'package:lani_pos/helpers/app_localizations.dart';
import '../helpers/responsive.dart';
import '../providers/category_provider.dart';
import '../providers/product_provider.dart';
import '../models/category.dart';
import '../widgets/category_icon_picker.dart';

class CategoryManagementScreen extends StatelessWidget {
  static const String routeName = 'categories';

  final bool embedded;
  const CategoryManagementScreen({super.key, this.embedded = false});

  void _showAddEditDialog(BuildContext context, {Category? category}) {
    final nameController = TextEditingController(text: category?.name);
    final descriptionController = TextEditingController(text: category?.description);
    IconData selectedIcon = category?.icon ?? Icons.category;
    Color selectedColor = category?.color ?? LaniPos.primary;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(category == null
              ? (AppLocalizations.of(context)?.translate('add_new_category') ?? 'Add New Category')
              : (AppLocalizations.of(context)?.translate('edit_category_name') ?? 'Edit Category Name')),
          content: SizedBox(
            width: AppResponsive.dialogWidth(context),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context)?.translate('category_name') ?? 'Category Name',
                    border: const OutlineInputBorder(),
                  ),
                  autofocus: true,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: descriptionController,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context)?.translate('description_optional') ?? 'Description (Optional)',
                    border: const OutlineInputBorder(),
                  ),
                  maxLines: 2,
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    border: Border.all(color: LaniOcean.line),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: selectedColor,
                        radius: 30,
                        child: Icon(selectedIcon, color: Colors.white, size: 30),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(AppLocalizations.of(context)?.translate('category_preview') ?? 'Category Preview', style: const TextStyle(fontWeight: FontWeight.bold)),
                            Text(AppLocalizations.of(context)?.translate('icon_and_color') ?? 'Icon & Color', style: TextStyle(color: LaniOcean.muted)),
                          ],
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: () {
                          showDialog(
                            context: context,
                            builder: (context) => CategoryIconPicker(
                              initialIcon: selectedIcon,
                              initialColor: selectedColor,
                              onIconSelected: (icon, color) {
                                setState(() {
                                  selectedIcon = icon;
                                  selectedColor = color;
                                });
                              },
                            ),
                          );
                        },
                        icon: const Icon(Icons.palette),
                        label: Text(AppLocalizations.of(context)?.translate('change') ?? 'Change'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              child: Text(AppLocalizations.of(context)?.translate('cancel') ?? 'Cancel'),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
            ElevatedButton(
              child: Text(AppLocalizations.of(context)?.translate('save') ?? 'Save'),
              onPressed: () async {
                final name = nameController.text.trim();
                final description = descriptionController.text.trim();
                if (name.isEmpty) return;

                final categoryProvider = Provider.of<CategoryProvider>(context, listen: false);
                try {
                  if (category == null) {
                    await categoryProvider.addCategory(
                      name,
                      selectedIcon,
                      color: selectedColor,
                      description: description,
                    );
                  } else {
                    await categoryProvider.updateCategory(
                      category.id,
                      name,
                      selectedIcon,
                      newColor: selectedColor,
                      newDescription: description,
                    );
                  }
                  if (ctx.mounted) Navigator.of(ctx).pop();
                } catch (e) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('${AppLocalizations.of(ctx)?.translate('error_with_details') ?? 'Error'}: $e')));
                  }
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmAndDeleteCategory(BuildContext context, Category category) async {
    final loc = AppLocalizations.of(context);
    final productProv = Provider.of<ProductProvider>(context, listen: false);
    final inUse = productProv.items.any((p) {
      final c = p.categoryName.toString();
      return c == category.id || c.toLowerCase() == category.name.toLowerCase();
    });

    if (inUse) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(loc?.translate('category_in_use_cannot_delete') ?? 'Cannot delete category because it is used by a product')));
      }
      return;
    }

    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(loc?.translate('delete_category') ?? 'Delete Category'),
        content: Text((loc?.translate('confirm_delete_category') ?? 'Are you sure you want to delete "{name}"?').replaceFirst('{name}', category.name)),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(loc?.translate('cancel') ?? 'Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(loc?.translate('delete') ?? 'Delete'),
          ),
        ],
      ),
    );

    if (!context.mounted) return;
    if (shouldDelete == true) {
      await Provider.of<CategoryProvider>(context, listen: false).deleteCategory(category.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);

    Future<void> clearUnusedCategories() async {
      final categoryProvider = Provider.of<CategoryProvider>(context, listen: false);

      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(loc?.translate('clear_unused_categories') ?? 'Clear unused categories'),
          content: Text(loc?.translate('confirm_clear_unused_categories') ?? 'Are you sure you want to remove all unused categories?'),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(loc?.translate('cancel') ?? 'Cancel')),
            ElevatedButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(loc?.translate('delete') ?? 'Delete')),
          ],
        ),
      );

      if (confirm != true) return;
      final deletedCount = await categoryProvider.clearUnusedCategoriesFast();
      if (!context.mounted) return;
      if (deletedCount == 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(loc?.translate('no_unused_categories') ?? 'No unused categories found')),
        );
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(loc?.translate('unused_categories_cleared') ?? 'Unused categories cleared')),
      );
    }

    final clearUnusedButton = IconButton(
      tooltip: loc?.translate('clear_unused_categories') ?? 'Clear unused categories',
      icon: const Icon(Icons.cleaning_services_outlined),
      onPressed: clearUnusedCategories,
    );

    final listBody = Consumer<CategoryProvider>(
      builder: (ctx, categoryProvider, _) => categoryProvider.categories.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.category_outlined, size: 64, color: LaniOcean.muted),
                  const SizedBox(height: 16),
                  Text(loc?.translate('no_categories_yet') ?? 'No categories yet', style: TextStyle(fontSize: 18, color: LaniOcean.muted)),
                  const SizedBox(height: 8),
                  Text(loc?.translate('add_first_category_hint') ?? 'Add your first category using the + button', style: TextStyle(color: LaniOcean.muted)),
                ],
              ),
            )
          : LaniFadeRise(
              child: ReorderableListView.builder(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 88),
              itemCount: categoryProvider.categories.length,
              onReorder: (oldIndex, newIndex) {
                // Apply reorder immediately in-memory for stable UI
                categoryProvider.reorderInMemory(oldIndex, newIndex);
                // Persist asynchronously
                categoryProvider.persistOrderIndices();
              },
              itemBuilder: (ctx, i) {
                final category = categoryProvider.categories[i];
                return LaniPanel(
                  key: ObjectKey(category),
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: category.color.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        category.icon,
                        color: category.color,
                        size: 28,
                      ),
                    ),
                    title: Text(
                      category.name,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: category.description.isNotEmpty
                        ? Text(
                            category.description,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          )
                        : null,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: Icon(Icons.edit_outlined, color: Theme.of(context).colorScheme.primary),
                          tooltip: AppLocalizations.of(context)?.translate('edit') ?? 'Edit',
                          onPressed: () => _showAddEditDialog(context, category: category),
                        ),
                        IconButton(
                          icon: Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.error),
                          tooltip: AppLocalizations.of(context)?.translate('delete') ?? 'Delete',
                          onPressed: () async {
                            await _confirmAndDeleteCategory(context, category);
                          },
                        ),
                        const SizedBox(width: 8),
                        Icon(Icons.drag_handle, color: LaniOcean.muted),
                      ],
                    ),
                  ),
                );
              },
            ),
            ),
    );

    final body = Column(
      children: [
        if (embedded)
          Align(
            alignment: Alignment.centerRight,
            child: clearUnusedButton,
          ),
        Expanded(child: listBody),
      ],
    );

    final fab = FloatingActionButton.extended(
      backgroundColor: Theme.of(context).colorScheme.primary,
      foregroundColor: LaniPos.onPrimary,
      tooltip: AppLocalizations.of(context)?.translate('add') ?? 'Add',
      icon: const Icon(Icons.add),
      label: Text(AppLocalizations.of(context)?.translate('add_category') ?? 'Add Category'),
      onPressed: () => _showAddEditDialog(context),
    );

    if (embedded) {
      return Scaffold(body: body, floatingActionButton: fab);
    }
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: LaniPos.onPrimary,
        title: Text(loc?.translate('category_management') ?? 'Category Management'),
        actions: [clearUnusedButton],
      ),
      body: body,
      floatingActionButton: fab,
    );
  }
}